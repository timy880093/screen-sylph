import Foundation

@main
struct ScreenSylphChecks {
    @MainActor
    static func main() async {
        let suite = "ScreenSylphTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        // 使用獨立網域驗證既有設定格式，不碰使用者選片
        defaults.set(["display": "/existing.mp4"], forKey: "videos")
        defaults.set(["display": true], forKey: "fits")
        let settings = SettingsStore(defaults: defaults)
        let state = AppState(settings: settings)
        assert(state.paths["display"] == "/existing.mp4")
        assert(state.fits["display"] == true)

        let controller = WallpaperController(settings: settings)
        controller.stop()
        print("CLT 編譯、連結與隔離設定載入 smoke 通過")
    }
}
