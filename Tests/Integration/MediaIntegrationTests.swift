import AVFoundation
import Foundation
import Testing

@MainActor
struct MediaIntegrationTests {
    // 不對應任何 NSScreen，驗證真實媒體與設定而不建立桌布視窗
    private let display = "ScreenSylphTests.disconnected-display"

    @Test func validVideoPersistsAndInvalidReplacementKeepsIt() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let url = try await media.video()
        let controller = WallpaperController(settings: settings.store)
        defer { controller.stop() }
        try await controller.selectVideo(url, for: display)
        #expect(settings.store.load().paths[display] == url.path)
        #expect(controller.state.pending.isEmpty)
        let invalid = media.directory.appendingPathComponent("invalid.mp4")
        try Data("not a video".utf8).write(to: invalid)
        do {
            try await controller.selectVideo(invalid, for: display)
            Issue.record("損壞影片不得通過驗證")
        } catch {
            #expect(controller.state.paths[display] == url.path)
            #expect(settings.store.load().paths[display] == url.path)
            #expect(controller.state.pending.isEmpty)
        }
    }

    @Test func missingVideoPreservesSelection() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        settings.store.save(paths: [display: "/existing.mp4"], fits: [:])
        let controller = WallpaperController(settings: settings.store)
        defer { controller.stop() }
        do {
            try await controller.selectVideo(media.directory.appendingPathComponent("missing.mp4"), for: display)
            Issue.record("遺失影片不得通過驗證")
        } catch {
            #expect(settings.store.load().paths[display] == "/existing.mp4")
            #expect(controller.state.pending.isEmpty)
        }
    }

    @Test func removalAndStopInvalidatePendingOperations() {
        let settings = TestSettings()
        let controller = WallpaperController(settings: settings.store)
        let removed = controller.state.beginSelection(for: display)
        controller.clearVideo(display)
        #expect(!controller.state.acceptSelection(path: "/late.mp4", for: display, token: removed))
        #expect(settings.store.load().paths.isEmpty)
        let stopped = controller.state.beginSelection(for: display)
        controller.stop()
        #expect(!controller.state.acceptSelection(path: "/late.mp4", for: display, token: stopped))
    }

    @Test(arguments: [false, true])
    func supersededValidationCannotSaveOrReportError(fails: Bool) async throws {
        let settings = TestSettings()
        settings.store.save(paths: [display: "/existing.mp4"], fits: [:])
        @MainActor
        final class Selection {
            var state: AppState!
            var current: UUID!
        }
        let selection = Selection()
        let controller = WallpaperController(settings: settings.store, validateVideo: { _ in
            selection.current = selection.state.beginSelection(for: self.display)
            if fails { throw MediaFixture.FixtureError.encoding }
        })
        selection.state = controller.state
        defer { controller.stop() }
        try await controller.selectVideo(URL(fileURLWithPath: "/stale.mp4"), for: display)
        #expect(controller.state.pending[display] == selection.current)
        #expect(controller.state.paths[display] == "/existing.mp4")
        #expect(settings.store.load().paths[display] == "/existing.mp4")
    }

    @Test func disconnectedDisplayInvalidatesPendingOperation() {
        let settings = TestSettings()
        let controller = WallpaperController(settings: settings.store)
        defer { controller.stop() }
        let token = controller.state.beginSelection(for: display)
        // 沒有已存影片，不會為目前工作桌面的螢幕建立視窗
        controller.screensChanged()
        #expect(controller.state.pending.isEmpty)
        #expect(!controller.state.acceptSelection(path: "/late.mp4", for: display, token: token))
        #expect(settings.store.load().paths.isEmpty)
    }

    @Test func generatedVideoCanBeDecoded() async throws {
        let media = try MediaFixture()
        let url = try await media.video(width: 48, height: 64)
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        let result = try await generator.image(at: CMTime(value: 1, timescale: 2))
        #expect(result.image.width == 48)
        #expect(result.image.height == 64)
        let duration = try await asset.load(.duration)
        #expect(duration.seconds > 0)
    }
}
