import AppKit
import AVFoundation

@MainActor
final class WallpaperController {
    let state: AppState
    private let settings: SettingsStore
    private let validateVideo: @MainActor (URL) async throws -> Void
    private var wallpapers: [String: Wallpaper] = [:]

    init(settings: SettingsStore = SettingsStore(),
         validateVideo: @escaping @MainActor (URL) async throws -> Void = WallpaperController.validateVideo) {
        self.settings = settings
        self.validateVideo = validateVideo
        state = AppState(settings: settings)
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
            rebuild(key)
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
    func rebuild(_ key: String) {
        wallpapers.removeValue(forKey: key)?.stop()
        guard let path = state.paths[key], let screen = NSScreen.screens.first(where: { displayKey($0) == key }) else { return }
        guard FileManager.default.isReadableFile(atPath: path) else {
            state.errors[key] = "找不到影片，請重新選擇 MP4"
            return
        }
        state.errors[key] = nil
        let wallpaper = Wallpaper(screen: screen, url: URL(fileURLWithPath: path), fit: state.fits[key] == true)
        wallpapers[key] = wallpaper
        if state.shouldPlay { wallpaper.player.play() }
    }
    func screensChanged() {
        let connected = Set(NSScreen.screens.map(displayKey))
        for key in Array(state.pending.keys) where !connected.contains(key) {
            state.invalidateSelection(for: key)
        }
        for key in Array(wallpapers.keys) where !connected.contains(key) {
            wallpapers.removeValue(forKey: key)?.stop()
        }
        for screen in NSScreen.screens {
            let key = displayKey(screen)
            if let wallpaper = wallpapers[key] {
                wallpaper.window.setFrame(screen.frame, display: true)
            } else { rebuild(key) }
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
    func wakeNow() { state.sleeping = false; updatePlayback() }

    func stop() {
        for key in Array(state.pending.keys) { state.invalidateSelection(for: key) }
        for wallpaper in wallpapers.values { wallpaper.stop() }
        wallpapers.removeAll()
    }
}
