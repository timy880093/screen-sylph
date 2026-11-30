import Foundation
import Testing

@MainActor
struct VideoPreviewTests {
    @Test func missingVideoRestoredAtSamePathRefreshesPreview() async throws {
        let media = try MediaFixture()
        let url = media.directory.appendingPathComponent("restored.mp4")
        let settings = TestSettings()
        let display = "ScreenSylphTests.preview-disconnected"
        settings.store.save(paths: [display: url.path], fits: [:])
        let controller = WallpaperController(settings: settings.store)
        defer { controller.stop() }
        await #expect(throws: (any Error).self) {
            _ = try await VideoPreview.thumbnail(url: url)
        }
        await #expect(throws: (any Error).self) {
            try await controller.selectVideo(url, for: display)
        }
        #expect(controller.state.previewRevisions[display] == nil)
        let source = try await media.video()
        try FileManager.default.copyItem(at: source, to: url)
        try await controller.selectVideo(url, for: display)
        #expect(controller.state.paths[display] == url.path)
        #expect(controller.state.previewRevisions[display] != nil)
        let image = try await VideoPreview.thumbnail(url: url)
        #expect(image.width == 64 && image.height == 48)
    }

    @Test func successfulSamePathReselectionRefreshesButFailureDoesNot() async throws {
        let media = try MediaFixture()
        let url = try await media.video()
        let settings = TestSettings()
        let display = "ScreenSylphTests.preview-disconnected"
        let controller = WallpaperController(settings: settings.store)
        defer { controller.stop() }
        try await controller.selectVideo(url, for: display)
        let firstRevision = try #require(controller.state.previewRevisions[display])
        let firstImage = try await VideoPreview.thumbnail(url: url)
        #expect(firstImage.width == 64 && firstImage.height == 48)
        try Data("invalid".utf8).write(to: url)
        await #expect(throws: (any Error).self) {
            try await controller.selectVideo(url, for: display)
        }
        #expect(controller.state.previewRevisions[display] == firstRevision)
        let replacement = try await media.video(width: 48, height: 64)
        try FileManager.default.removeItem(at: url)
        try FileManager.default.copyItem(at: replacement, to: url)
        try await controller.selectVideo(url, for: display)
        #expect(controller.state.paths[display] == url.path)
        #expect(controller.state.previewRevisions[display] != firstRevision)
        let nextImage = try await VideoPreview.thumbnail(url: url)
        #expect(nextImage.width == 48 && nextImage.height == 64)
    }

    @Test func thumbnailUsesGeneratedVideoAndBoundsItsSize() async throws {
        let media = try MediaFixture()
        let url = try await media.video(width: 1080, height: 1920)
        let image = try await VideoPreview.thumbnail(url: url)
        #expect(image.width > 0 && image.width <= 960)
        #expect(image.height > 0 && image.height <= 540)
        #expect(image.height > image.width)
    }

    @Test func invalidVideoCannotProduceThumbnail() async throws {
        let media = try MediaFixture()
        let url = media.directory.appendingPathComponent("invalid.mp4")
        try Data("invalid".utf8).write(to: url)
        await #expect(throws: (any Error).self) {
            _ = try await VideoPreview.thumbnail(url: url)
        }
    }

    @Test func cancelledThumbnailCannotBePublished() async throws {
        let media = try MediaFixture()
        let url = try await media.video()
        let task = Task { @MainActor in
            try await VideoPreview.thumbnail(url: url)
        }
        task.cancel()
        do {
            _ = try await task.value
            Issue.record("取消的預覽不得回傳可套用的縮圖")
        } catch { }
    }
}
