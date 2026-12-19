import AppKit
import AVFoundation

@MainActor
final class WallpaperController {
    let state: AppState
    private let settings: SettingsStore
    private let validateVideo: @MainActor (URL) async throws -> Void
    private let screenFrames: @MainActor () -> [String: NSRect]
    private let createsWindows: Bool
    private var wallpapers: [String: Wallpaper] = [:]

    init(settings: SettingsStore = SettingsStore(),
         validateVideo: @escaping @MainActor (URL) async throws -> Void = WallpaperController.validateVideo,
         screenFrames: @escaping @MainActor () -> [String: NSRect] = WallpaperController.connectedScreenFrames,
         createsWindows: Bool = true) {
        self.settings = settings
        self.validateVideo = validateVideo
        self.screenFrames = screenFrames
        self.createsWindows = createsWindows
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
        let token = state.beginSelection(for: key)
        defer { state.finishSelection(for: key, token: token) }
        do {
            try await validateVideo(url)
            guard state.acceptSelection(path: url.path, for: key, token: token) else { return }
            save()
            if let frame = screenFrames()[key] { rebuild(key, frame: frame) }
        } catch {
            // 過期操作的錯誤也不得干擾目前選片
            guard state.pending[key] == token else { return }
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
            state.errors[key] = "找不到影片，請重新選擇 MP4"
            return
        }
        state.errors[key] = nil
        let wallpaper = Wallpaper(frame: frame, url: URL(fileURLWithPath: path),
                                  fit: state.fits[key] == true, createsWindow: createsWindows)
        wallpapers[key] = wallpaper
        if state.shouldPlay { wallpaper.player.play() }
    }
    func screensChanged() {
        let connected = screenFrames()
        for key in Array(state.pending.keys) where connected[key] == nil {
            state.invalidateSelection(for: key)
        }
        for key in Array(wallpapers.keys) where connected[key] == nil {
            wallpapers.removeValue(forKey: key)?.stop()
        }
        for (key, frame) in connected {
            if let wallpaper = wallpapers[key], !wallpaper.hasFailed {
                if wallpaper.window?.frame != frame { wallpaper.window?.setFrame(frame, display: true) }
            } else {
                rebuild(key, frame: frame)
            }
        }
    }
    func toggleFit(_ key: String) {
        state.fits[key] = !(state.fits[key] ?? false)
        save()
        wallpapers[key]?.view.video.videoGravity = state.fits[key] == true ? .resizeAspect : .resizeAspectFill
    }
    func clearVideo(_ key: String) {
        state.invalidateSelection(for: key)
        state.paths[key] = nil
        state.errors[key] = nil
        wallpapers.removeValue(forKey: key)?.stop()
        save()
    }
    func updatePlayback() {
        for wallpaper in wallpapers.values {
            if !state.shouldPlay { wallpaper.player.pause() } else { wallpaper.player.play() }
        }
    }
    func togglePause() { state.paused.toggle(); updatePlayback() }
    func sleepNow() { state.sleeping = true; updatePlayback() }
    func wakeNow() {
        state.sleeping = false
        screensChanged()
        updatePlayback()
    }

    func stop() {
        for key in Array(state.pending.keys) { state.invalidateSelection(for: key) }
        for wallpaper in wallpapers.values { wallpaper.stop() }
        wallpapers.removeAll()
    }
}
