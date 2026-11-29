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

        let old = state.beginSelection(for: "display")
        let current = state.beginSelection(for: "display")
        assert(!state.acceptSelection(path: "/stale.mp4", for: "display", token: old))
        state.finishSelection(for: "display", token: old)
        assert(state.pending["display"] == current)
        assert(state.paths["display"] == "/existing.mp4")
        assert(state.acceptSelection(path: "/new.mp4", for: "display", token: current))
        state.finishSelection(for: "display", token: current)
        assert(state.pending["display"] == nil)
        settings.save(paths: state.paths, fits: state.fits)
        let restored = AppState(settings: settings)
        assert(restored.paths["display"] == "/new.mp4")
        assert(restored.fits["display"] == true)

        let cancelled = state.beginSelection(for: "display")
        state.invalidateSelection(for: "display")
        assert(!state.acceptSelection(path: "/cancelled.mp4", for: "display", token: cancelled))
        let failed = state.beginSelection(for: "display")
        state.finishSelection(for: "display", token: failed)
        assert(state.paths["display"] == "/new.mp4")

        for paused in [false, true] {
            for sleeping in [false, true] {
                state.paused = paused
                state.sleeping = sleeping
                assert(state.shouldPlay == (!paused && !sleeping))
            }
        }
        assert(!restored.paused && !restored.sleeping)
        // 真正走過 AVFoundation 失敗路徑，確認有效設定與等待狀態不被破壞
        let controller = WallpaperController(settings: settings)
        do {
            try await controller.selectVideo(URL(fileURLWithPath: "/missing-\(UUID().uuidString).mp4"), for: "display")
            assertionFailure("不存在的影片不應通過驗證")
        } catch {
            assert(controller.state.paths["display"] == "/new.mp4")
            assert(controller.state.pending["display"] == nil)
            assert(settings.load().paths["display"] == "/new.mp4")
        }
        controller.stop()
        print("設定相容、選片過期、影片驗證失敗與播放狀態檢查通過")
    }
}
