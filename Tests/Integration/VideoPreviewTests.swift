import AVFoundation
import Foundation
import Synchronization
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

    @Test func cancellationAfterFrameProcessingStartsRejectsThumbnail() async throws {
        let media = try MediaFixture()
        let url = try await media.video()
        // 控制組先走相同素材、composition 與產品函式，排除測試接點本身無法生成影格
        for cancel in [false, true] {
            let gate = PreviewFrameGate()
            defer { gate.release() }
            let asset = AVURLAsset(url: url)
            let composition = try await AVVideoComposition.videoComposition(
                with: asset, applyingCIFiltersWithHandler: { request in
                    gate.process(request)
                })
            var completed = false
            let task = Task { @MainActor in
                defer { completed = true }
                return try await VideoPreview.thumbnail(url: url, composition: composition)
            }
            defer {
                task.cancel()
                gate.release()
            }
            try await waitForPreview("影格處理開始") { gate.started }
            try #require(!completed, "取消前生成必須仍在進行")
            if cancel { task.cancel() }
            gate.release()
            try await waitForPreview("放行影格後生成結束") { completed }
            if cancel {
                await #expect(throws: CancellationError.self) { _ = try await task.value }
            } else {
                let image = try await task.value
                try #require(image.width == 64 && image.height == 48)
            }
        }
    }
}

// callback 由 AVFoundation 呼叫；僅在解出真實影格後設閘，不阻塞 MainActor
private final class PreviewFrameGate: Sendable {
    private let state = Mutex((started: false, released: false))
    private let group = DispatchGroup()

    init() { group.enter() }
    var started: Bool { state.withLock { $0.started } }

    func process(_ request: AVAsynchronousCIImageFilteringRequest) {
        state.withLock { $0.started = true }
        // 有限等待讓測試失敗或取消時也不會永久佔住 AVFoundation callback
        guard group.wait(timeout: .now() + 15) == .success else {
            request.finish(with: MediaFixture.FixtureError.timeout)
            return
        }
        request.finish(with: request.sourceImage, context: nil)
    }

    func release() {
        state.withLock {
            guard !$0.released else { return }
            $0.released = true
            group.leave()
        }
    }
}

@MainActor
private func waitForPreview(_ description: String, _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(5))
    while !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("逾時：\(description)")
            throw MediaFixture.FixtureError.timeout
        }
        try await Task.sleep(for: .milliseconds(10))
    }
}
