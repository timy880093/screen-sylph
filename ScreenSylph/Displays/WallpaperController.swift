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
    private let rotationDelay: @MainActor (Duration) async throws -> Void
    private var rotations: [String: Task<Void, Never>] = [:]
    private var timer: Task<Void, Never>?
    private var refreshAfterSelection = false
    private var scheduledSelection: Task<Void, Never>?
    private var handledDisplays: Set<String> = []
    private var lastChange: DailySchedule.Change?
    private let scheduleDelay: @MainActor (Duration) async throws -> Void
    private let scheduleNow: @MainActor () -> Date
    private var stopped = false

    init(settings: SettingsStore = SettingsStore(),
         validateVideo: @escaping @MainActor (URL) async throws -> Void = WallpaperController.validateVideo,
         screenFrames: @escaping @MainActor () -> [String: NSRect] = WallpaperController.connectedScreenFrames,
         pausesOccludedWallpapers: Bool = false,
         scheduleDelay: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         scheduleNow: @escaping @MainActor () -> Date = { Date() },
         rotationDelay: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
         createWallpaper: @escaping @MainActor (NSRect, URL, Bool) -> Wallpaper = {
             Wallpaper(frame: $0, url: $1, fit: $2)
         }) {
        self.scheduleDelay = scheduleDelay
        self.scheduleNow = scheduleNow
        self.rotationDelay = rotationDelay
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
        try await selectVideos([url], for: key)
    }

    func selectVideos(_ urls: [URL], for key: String) async throws {
        guard !stopped, let first = urls.first else { return }
        rotations.removeValue(forKey: key)?.cancel()
        cancelSourceRetry(for: key)
        let token = state.beginSelection(for: key)
        var retrySource = false
        defer {
            if state.pending[key] == token {
                state.finishSelection(for: key, token: token)
                scheduleRotation(for: key)
            }
            if retrySource, screenFrames()[key] != nil { retryWaitingSource(for: key) }
            refreshScheduleIfIdle()
        }
        do {
            // 最後才驗證要立即播放的首支影片，縮短驗證後到套用前的空窗
            for url in urls.reversed() {
                try await validateVideo(url)
                guard state.pending[key] == token else { return }
            }
            if urls.count > 1 && !FileManager.default.isReadableFile(atPath: first.path) {
                throw CocoaError(.fileReadNoSuchFile)
            }
            state.playlists[key] = urls.count > 1 ? AppState.Playlist(urls: urls) : nil
            applySelection(first, for: key, token: token)
        } catch {
            // 過期操作的錯誤也不得干擾目前選片
            guard state.pending[key] == token else { return }
            retrySource = true
            throw error
        }
    }

    private func applySelection(_ url: URL, for key: String, token: UUID) {
        guard acceptSelection(url.path, for: key, token: token) else { return }
        save()
        if let frame = screenFrames()[key] { rebuild(key, frame: frame) }
    }

    private func acceptSelection(_ path: String, for key: String, token: UUID) -> Bool {
        guard state.acceptSelection(path: path, for: key, token: token) else { return false }
        // 手動與排程都在選片成功後才算處理完成，斷線中止仍可在同時段補套用
        if state.schedule.enabled { handledDisplays.insert(key) }
        cancelSourceRetry(for: key)
        state.sourceStatus[key] = nil
        return true
    }

    func setSchedule(_ schedule: DailySchedule) throws {
        guard !stopped, schedule.isValid(for: state.scenes) else { throw SceneError.schedule }
        var sorted = schedule
        sorted.rules.sort { $0.minute < $1.minute }
        try settings.saveSchedule(sorted)
        state.schedule = sorted
        refreshSchedule()
    }

    private func refreshScheduleIfIdle() {
        guard refreshAfterSelection, scheduledSelection == nil,
              state.applyingScene == nil, state.pending.isEmpty else { return }
        refreshSchedule()
    }

    func refreshSchedule() {
        refreshAfterSelection = false
        timer?.cancel()
        timer = nil
        state.nextChange = nil
        guard !stopped, !state.sleeping else { return }
        let now = scheduleNow()
        guard let changes = state.schedule.changes(at: now, calendar: .current) else {
            scheduledSelection?.cancel()
            lastChange = nil
            state.scheduleError = nil
            return
        }
        state.nextChange = changes.next
        let delay = changes.next.date.timeIntervalSince(now)
        timer = Task { [weak self, scheduleDelay] in
            do { try await scheduleDelay(.seconds(delay)) } catch { return }
            if !Task.isCancelled { self?.refreshSchedule() }
        }
        let changed = lastChange != changes.current
        if changed {
            scheduledSelection?.cancel()
            handledDisplays.removeAll()
            state.scheduleError = nil
            lastChange = changes.current
        }
        guard let scene = state.scenes.first(where: { $0.id == changes.current.rule.sceneID }) else { return }
        let frames = screenFrames()
        // 只補上本時段尚未連線的螢幕，不覆蓋其他螢幕後來的手動選片
        let keys = Set(scene.displays.keys.filter { frames[$0] != nil && state.paths[$0] != nil })
            .subtracting(handledDisplays)
        guard !keys.isEmpty else { return }
        guard scheduledSelection == nil, state.pending.isEmpty, state.applyingScene == nil else {
            refreshAfterSelection = true
            return
        }
        scheduledSelection = Task { [weak self] in
            guard let self else { return }
            defer {
                self.scheduledSelection = nil
                self.refreshScheduleIfIdle()
            }
            guard !Task.isCancelled else { return }
            guard self.state.pending.isEmpty, self.state.applyingScene == nil else {
                self.refreshAfterSelection = true
                return
            }
            let remaining = keys.subtracting(self.handledDisplays)
            guard !remaining.isEmpty else { return }
            do {
                try await self.applyScene(scene.id, scheduledKeys: remaining)
                if !Task.isCancelled { self.state.scheduleError = nil }
            } catch {
                if !Task.isCancelled { self.state.scheduleError = error.localizedDescription }
            }
        }
    }

    func saveScene(named input: String) throws {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stopped, state.pending.isEmpty else { throw SceneError.busy }
        guard !name.isEmpty, !state.scenes.contains(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame })
        else { throw SceneError.name }
        var displays: [String: WallpaperScene.Selection] = [:]
        for key in screenFrames().keys {
            guard let path = state.paths[key] else { continue }
            displays[key] = .init(path: path, fit: state.fits[key] == true)
        }
        guard !displays.isEmpty else { throw SceneError.empty }
        let scenes = state.scenes + [WallpaperScene(id: UUID(), name: name, displays: displays)]
        try settings.saveScenes(scenes)
        state.scenes = scenes
    }

    func deleteScene(_ id: UUID) throws {
        guard !stopped, state.applyingScene == nil else { throw SceneError.busy }
        guard !state.schedule.rules.contains(where: { $0.sceneID == id }) else { throw SceneError.inUse }
        let scenes = state.scenes.filter { $0.id != id }
        try settings.saveScenes(scenes)
        state.scenes = scenes
    }

    func applyScene(_ id: UUID, scheduledKeys: Set<String>? = nil) async throws {
        guard !stopped, state.applyingScene == nil, state.pending.isEmpty else { throw SceneError.busy }
        guard let scene = state.scenes.first(where: { $0.id == id }) else { throw SceneError.empty }
        let frames = screenFrames()
        let targets = scene.displays.filter { key, _ in
            guard frames[key] != nil else { return false }
            guard let scheduledKeys else { return true }
            return scheduledKeys.contains(key) && state.paths[key] != nil
        }
        guard !targets.isEmpty else { throw SceneError.disconnected }
        state.applyingScene = id
        var tokens: [String: UUID] = [:]
        for key in targets.keys {
            rotations.removeValue(forKey: key)?.cancel()
            cancelSourceRetry(for: key)
            tokens[key] = state.beginSelection(for: key)
        }
        defer {
            state.applyingScene = nil
            for (key, token) in tokens where state.pending[key] == token {
                state.finishSelection(for: key, token: token)
                scheduleRotation(for: key)
                if screenFrames()[key] != nil { retryWaitingSource(for: key) }
            }
            refreshScheduleIfIdle()
        }
        // 任一螢幕中途被移除或改選，整組作廢，避免只切換部分螢幕
        func current() -> Bool {
            !Task.isCancelled && !stopped && tokens.allSatisfy { state.pending[$0.key] == $0.value }
        }
        for selection in targets.values {
            do { try await validateVideo(URL(fileURLWithPath: selection.path)) }
            catch {
                guard current() else { return }
                throw SceneError.invalid
            }
            guard current() else { return }
        }
        let connected = screenFrames()
        guard targets.keys.allSatisfy({ connected[$0] != nil }) else { throw SceneError.disconnected }
        guard targets.values.allSatisfy({ FileManager.default.isReadableFile(atPath: $0.path) })
        else { throw SceneError.invalid }
        for (key, token) in tokens {
            guard let selection = targets[key] else { continue }
            stopRotation(for: key)
            state.fits[key] = selection.fit
            _ = acceptSelection(selection.path, for: key, token: token)
        }
        save()
        for (key, frame) in connected where targets[key] != nil {
            rebuild(key, frame: frame)
        }
    }

    enum SceneError: LocalizedError {
        case name, empty, busy, disconnected, invalid, inUse, schedule

        var errorDescription: String? {
            switch self {
            case .inUse: "請先移除使用此情境的每日排程"
            case .schedule: "請選擇有效情境，每分鐘只能設定一次切換"
            case .name: "請輸入尚未使用的情境名稱"
            case .empty: "請先為已連線的螢幕選擇影片"
            case .busy: "請等影片檢查完成後再試"
            case .disconnected: "找不到情境對應的螢幕，請確認連線"
            case .invalid: "情境中的影片無法讀取或播放，已保留原設定"
            }
        }
    }

    func setRotationInterval(_ minutes: Int, for key: String) {
        guard AppState.Playlist.intervals.contains(minutes), state.playlists[key] != nil else { return }
        state.playlists[key]?.minutes = minutes
        scheduleRotation(for: key)
    }

    func stopRotation(for key: String) {
        rotations.removeValue(forKey: key)?.cancel()
        state.playlists[key] = nil
    }

    func nextVideo(for key: String) {
        scheduleRotation(for: key, immediately: true)
    }

    private func scheduleRotation(for key: String, immediately: Bool = false) {
        rotations.removeValue(forKey: key)?.cancel()
        guard !stopped, state.shouldPlay, state.pending[key] == nil, screenFrames()[key] != nil,
              let playlist = state.playlists[key] else { return }
        rotations[key] = Task { [weak self, rotationDelay] in
            if !immediately {
                do { try await rotationDelay(.seconds(playlist.minutes * 60)) }
                catch { return }
            }
            guard !Task.isCancelled else { return }
            await self?.advance(playlist, for: key)
            if !Task.isCancelled { self?.scheduleRotation(for: key) }
        }
    }

    private func advance(_ playlist: AppState.Playlist, for key: String) async {
        guard let current = playlist.urls.firstIndex(where: { $0.path == state.paths[key] }) else { return }
        // 輪播驗證不鎖住手動選片，手動操作、暫停及斷線都會取消此工作
        for offset in 1..<playlist.urls.count {
            let url = playlist.urls[(current + offset) % playlist.urls.count]
            guard !Task.isCancelled else { return }
            do { try await validateVideo(url) } catch { continue }
            guard !Task.isCancelled, state.shouldPlay, state.pending[key] == nil,
                  screenFrames()[key] != nil else { return }
            guard FileManager.default.isReadableFile(atPath: url.path) else { continue }
            state.playlists[key]?.unavailable = false
            let token = state.beginSelection(for: key)
            applySelection(url, for: key, token: token)
            state.finishSelection(for: key, token: token)
            return
        }
        if !Task.isCancelled { state.playlists[key]?.unavailable = true }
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
        for key in Array(rotations.keys) where connected[key] == nil {
            rotations.removeValue(forKey: key)?.cancel()
        }
        for key in state.playlists.keys where connected[key] != nil && rotations[key] == nil {
            scheduleRotation(for: key)
        }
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
        if state.schedule.enabled { refreshSchedule() }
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
        guard state.applyingScene == nil || state.pending[key] == nil else { return }
        state.fits[key] = !(state.fits[key] ?? false)
        save()
        wallpapers[key]?.view.video.videoGravity = state.fits[key] == true ? .resizeAspect : .resizeAspectFill
    }
    func clearVideo(_ key: String) {
        stopRotation(for: key)
        state.invalidateSelection(for: key)
        cancelSourceRetry(for: key)
        state.paths[key] = nil
        state.errors[key] = nil
        state.sourceStatus[key] = nil
        wallpapers.removeValue(forKey: key)?.stop()
        save()
        refreshScheduleIfIdle()
    }
    func updatePlayback() {
        for key in state.playlists.keys { scheduleRotation(for: key) }
        for wallpaper in wallpapers.values { updatePlayback(for: wallpaper) }
    }

    private func updatePlayback(for wallpaper: Wallpaper) {
        let shouldPause = pausesOccludedWallpapers && wallpaper.occlusion == .occluded
        wallpaper.setPlaying(state.shouldPlay && !shouldPause)
    }
    func togglePause() { state.paused.toggle(); updatePlayback() }
    func sleepNow() {
        state.sleeping = true
        timer?.cancel()
        scheduledSelection?.cancel()
        updatePlayback()
    }
    func wakeNow() {
        state.sleeping = false
        screensChanged()
        updatePlayback()
    }

    func stop() {
        stopped = true
        timer?.cancel()
        scheduledSelection?.cancel()
        for task in rotations.values { task.cancel() }
        rotations.removeAll()
        for retry in sourceRetries.values { retry.task.cancel() }
        sourceRetries.removeAll()
        for key in Array(state.pending.keys) { state.invalidateSelection(for: key) }
        for wallpaper in wallpapers.values { wallpaper.stop() }
        wallpapers.removeAll()
    }
}
