import Foundation
import Testing

@MainActor
struct VideoPreviewTests {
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
