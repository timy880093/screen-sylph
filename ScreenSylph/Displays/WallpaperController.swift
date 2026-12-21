import AppKit
import AVFoundation

@MainActor
final class WallpaperController {
    private struct SourceRetry {
        let token: UUID
        let task: Task<Void, Never>
        var retryWhenFinished = false
    }

    let state: AppState
    private let settings: SettingsStore
    private let validateVideo: @MainActor (URL) async throws -> Void
    private let screenFrames: @MainActor () -> [String: NSRect]
    private let pausesOccludedWallpapers: Bool
    private let createWallpaper: @MainActor (NSRect, URL, Bool) -> Wallpaper
    private var wallpapers: [String: Wallpaper] = [:]
    private var sourceRetries: [String: SourceRetry] = [:]
    private var stopped = false

    init(settings: SettingsStore = SettingsStore(),
         validateVideo: @escaping @MainActor (URL) async throws -> Void = WallpaperController.validateVideo,
         screenFrames: @escaping @MainActor () -> [String: NSRect] = WallpaperController.connectedScreenFrames,
         pausesOccludedWallpapers: Bool = false,
         createWallpaper: @escaping @MainActor (NSRect, URL, Bool) -> Wallpaper = {
             Wallpaper(frame: $0, url: $1, fit: $2)
         }) {
        self.settings = settings
        self.validateVideo = validateVideo
        self.screenFrames = screenFrames
        self.pausesOccludedWallpapers = pausesOccludedWallpapers
        self.createWallpaper = createWallpaper
        state = AppState(settings: settings)
    }

    static func connectedScreenFrames() -> [String: NSRect] {
        NSScreen.screens.reduce(into: [:]) { frames, screen in frames[displayKey(screen)] = screen.frame }
    }

    nonisolated static func validateVideo(_ url: URL) async throws {
        let asset = AVURLAsset(url: url)
        let playable = try await asset.load(.isPlayable)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let duration = try await asset.load(.duration)
        guard playable, !tracks.isEmpty, duration.seconds.isFinite, duration.seconds > 0 else {
            throw NSError(domain: "ScreenSylph", code: 1, userInfo: [NSLocalizedDescriptionKey: "這個檔案沒有可播放的影片內容"])
        }
    }

    func selectVideo(_ url: URL, for key: String) async throws {
        guard !stopped else { return }
        cancelSourceRetry(for: key)
        let token = state.beginSelection(for: key)
        var retrySource = false
        defer {
            state.finishSelection(for: key, token: token)
            if retrySource, screenFrames()[key] != nil { retryWaitingSource(for: key) }
        }
        do {
            try await validateVideo(url)
            guard state.acceptSelection(path: url.path, for: key, token: token) else { return }
            state.sourceStatus[key] = nil
            save()
            if let frame = screenFrames()[key] { rebuild(key, frame: frame) }
        } catch {
            // 過期操作的錯誤也不得干擾目前選片
            guard state.pending[key] == token else { return }
            retrySource = true
            throw error
        }
    }

    func wallpaper(for key: String) -> Wallpaper? { wallpapers[key] }

    private func save() {
        settings.save(paths: state.paths, fits: state.fits)
    }
    private func rebuild(_ key: String, frame: NSRect) {
        wallpapers.removeValue(forKey: key)?.stop()
        guard let path = state.paths[key] else { return }
        guard FileManager.default.isReadableFile(atPath: path) else {
            state.sourceStatus[key] = .waiting
            return
        }
        let wallpaper = createWallpaper(frame, URL(fileURLWithPath: path), state.fits[key] == true)
        wallpapers[key] = wallpaper
        if pausesOccludedWallpapers {
            wallpaper.observeOcclusion { [weak self] wallpaper in self?.updatePlayback(for: wallpaper) }
        }
        wallpaper.show()
        updatePlayback(for: wallpaper)
    }
    func screensChanged() {
        guard !stopped else { return }
        let connected = screenFrames()
        for key in Array(state.pending.keys) where connected[key] == nil {
            state.invalidateSelection(for: key)
        }
        for key in Array(wallpapers.keys) where connected[key] == nil {
            wallpapers.removeValue(forKey: key)?.stop()
        }
        for key in Array(sourceRetries.keys) where connected[key] == nil {
            cancelSourceRetry(for: key)
        }
        for (key, frame) in connected {
            if let wallpaper = wallpapers[key], !wallpaper.hasFailed {
                if wallpaper.window?.frame != frame { wallpaper.window?.setFrame(frame, display: true) }
                wallpaper.refreshOcclusion()
                continue
            }
            if let failed = wallpapers.removeValue(forKey: key) {
                failed.stop()
                state.sourceStatus[key] = .waiting
            }
            if state.sourceStatus[key] == .failed, let path = state.paths[key],
               !FileManager.default.isReadableFile(atPath: path) {
                state.sourceStatus[key] = .waiting
            }
            if state.sourceStatus[key] == nil {
                rebuild(key, frame: frame)
            }
        }
        retryWaitingSources(in: connected)
    }

    // 播放中拔除來源會讓播放器失敗而非進入等待，掛載時需一併重建失敗的播放器
    func sourcesChanged() { screensChanged() }

    private func retryWaitingSources(in connected: [String: NSRect]) {
        for key in connected.keys {
            retryWaitingSource(for: key)
        }
    }

    func retrySource(for key: String) {
        guard !stopped, screenFrames()[key] != nil else { return }
        retryWaitingSource(for: key, manual: true)
    }

    private func retryWaitingSource(for key: String, manual: Bool = false) {
        guard let status = state.sourceStatus[key], status != .checking,
              manual || status != .failed, state.pending[key] == nil,
              let path = state.paths[key] else { return }
        guard FileManager.default.isReadableFile(atPath: path) else {
            if manual { state.sourceStatus[key] = .stillMissing }
            return
        }
        state.sourceStatus[key] = .waiting
        if let retry = sourceRetries[key] {
            // 取消後的 AVFoundation 驗證可能尚未結束，等它退出才開始下一次
            if retry.task.isCancelled { sourceRetries[key]?.retryWhenFinished = true }
            return
        }
        state.sourceStatus[key] = .checking
        let token = UUID()
        let url = URL(fileURLWithPath: path)
        let task = Task { [weak self, validateVideo] in
            let valid: Bool
            do {
                try Task.checkCancellation()
                try await validateVideo(url)
                valid = true
            } catch {
                valid = false
            }
            self?.finishSourceRetry(for: key, path: path, token: token, valid: valid)
        }
        sourceRetries[key] = SourceRetry(token: token, task: task)
    }

    private func finishSourceRetry(for key: String, path: String, token: UUID, valid: Bool) {
        guard let retry = sourceRetries[key], retry.token == token else { return }
        sourceRetries[key] = nil
        if state.sourceStatus[key] == .checking { state.sourceStatus[key] = .waiting }
        guard let frame = screenFrames()[key] else { return }
        if retry.task.isCancelled {
            if retry.retryWhenFinished { retryWaitingSource(for: key) }
            return
        }
        guard state.paths[key] == path, state.pending[key] == nil, state.sourceStatus[key] == .waiting,
              FileManager.default.isReadableFile(atPath: path) else { return }
        guard valid else {
            state.sourceStatus[key] = .failed
            return
        }
        rebuild(key, frame: frame)
        if wallpapers[key] != nil { state.sourceRecovered(for: key) }
    }

    private func cancelSourceRetry(for key: String) {
        if state.sourceStatus[key] == .checking { state.sourceStatus[key] = .waiting }
        sourceRetries[key]?.task.cancel()
        sourceRetries[key]?.retryWhenFinished = false
    }
    func toggleFit(_ key: String) {
        state.fits[key] = !(state.fits[key] ?? false)
        save()
        wallpapers[key]?.view.video.videoGravity = state.fits[key] == true ? .resizeAspect : .resizeAspectFill
    }
    func clearVideo(_ key: String) {
        state.invalidateSelection(for: key)
        cancelSourceRetry(for: key)
        state.paths[key] = nil
        state.errors[key] = nil
        state.sourceStatus[key] = nil
        wallpapers.removeValue(forKey: key)?.stop()
        save()
    }
    func updatePlayback() {
        for wallpaper in wallpapers.values { updatePlayback(for: wallpaper) }
    }

    private func updatePlayback(for wallpaper: Wallpaper) {
        let shouldPause = pausesOccludedWallpapers && wallpaper.occlusion == .occluded
        wallpaper.setPlaying(state.shouldPlay && !shouldPause)
    }
    func togglePause() { state.paused.toggle(); updatePlayback() }
    func sleepNow() { state.sleeping = true; updatePlayback() }
    func wakeNow() {
        state.sleeping = false
        screensChanged()
        updatePlayback()
    }

    func stop() {
        stopped = true
        for retry in sourceRetries.values { retry.task.cancel() }
        sourceRetries.removeAll()
        for key in Array(state.pending.keys) { state.invalidateSelection(for: key) }
        for wallpaper in wallpapers.values { wallpaper.stop() }
        wallpapers.removeAll()
    }
}
