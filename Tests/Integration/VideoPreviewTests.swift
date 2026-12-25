import AVFoundation
import CoreImage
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
        let url = try await media.video(width: 1920, height: 1080)
        // 同素材先成功生成；取消組在真實 callback 內取消，不以人工放行時間充當停止延遲
        for cancel in [false, true] {
            let observation = PreviewFrameObservation()
            let lifetime = PreviewGeneratorLifetime()
            let composition = try await AVVideoComposition.videoComposition(
                with: AVURLAsset(url: url), applyingCIFiltersWithHandler: { request in
                    observation.process(request, cancel: cancel)
                })
            var completedAt: ContinuousClock.Instant?
            let task = Task { @MainActor in
                defer { completedAt = .now }
                return try await VideoPreview.thumbnail(url: url, composition: composition) {
                    lifetime.observe($0)
                }
            }
            // Task 同在 MainActor，尚未 yield；callback 開始前必定已裝入取消 handle
            observation.setTask(task)
            defer {
                task.cancel()
                observation.setTask(nil)
            }
            try await waitForPreview("生成結束") { completedAt != nil }
            let completed = try #require(completedAt)
            if cancel {
                await #expect(throws: CancellationError.self) { _ = try await task.value }
            } else {
                let image = try await task.value
                try #require(image.width == 960 && image.height == 540)
            }
            try #require(lifetime.observed, "必須實際觀察過 generator，不能把未收到參照當作已釋放")
            try await waitForPreview("callback 結束與來源影格、asset、generator 釋放") {
                observation.callbacksFinishedAndFramesReleased && lifetime.generator == nil && lifetime.asset == nil
            }
            if let cancelled = observation.cancelledAt {
                // 僅記錄量測值，不把合成素材單次耗時當成解碼停止或效能門檻
                print("預覽取消：函式結束 \(cancelled.duration(to: completed))；callback 全部結束 \(cancelled.duration(to: observation.lastCallbackEndedAt!))；來源影格、asset、generator 弱參照釋放觀察上界 \(cancelled.duration(to: .now))")
            }
            #expect((observation.cancelledAt != nil) == cancel)
        }
    }

    @Test func repeatedCancellationClosesSourceFile() async throws {
        let media = try MediaFixture()
        let url = try await media.video(width: 1920, height: 1080)
        // 控制組：刻意保留 generator 時素材必須仍開啟，否則這個訊號無法分辨資源未釋放
        var retained: AVAssetImageGenerator?
        _ = try await VideoPreview.thumbnail(url: url) { retained = $0 }
        try #require(retained != nil)
        #expect(try openDescriptors(of: url) > 0)
        retained = nil
        try await waitForPreview("正常完成後關閉素材", timeout: .seconds(1)) { try openDescriptors(of: url) == 0 }

        for round in 1...50 {
            var finished = false
            let task = Task { @MainActor in
                defer { finished = true }
                return try await VideoPreview.thumbnail(url: url)
            }
            defer { task.cancel() }
            // 素材已開啟才取消，確保底層工作真的開始；不經 composition，走正式呼叫路徑
            while try !finished && openDescriptors(of: url) == 0 { await Task.yield() }
            try #require(!finished, "第 \(round) 輪未能在生成中取消")
            task.cancel()
            await #expect(throws: CancellationError.self) { _ = try await task.value }
            // 實測最慢 74 ms（4K），1 秒用來攔截未釋放，不是效能門檻
            try await waitForPreview("第 \(round) 輪取消後關閉素材", timeout: .seconds(1)) { try openDescriptors(of: url) == 0 }
        }
    }

    // 填滿預覽先裁成容器比例；涵蓋寬圖、高圖與比例相同
    @Test(arguments: [
        (960, 540, 1.6, 864, 540), (48, 96, 1.6, 48, 30), (160, 100, 1.6, 160, 100), (960, 540, 0.5, 270, 540)
    ] as [(Int, Int, CGFloat, Int, Int)])
    func fillCropMatchesContainerAspectRatio(width: Int, height: Int, ratio: CGFloat, croppedWidth: Int, croppedHeight: Int) throws {
        let image = try Self.blankImage(width: width, height: height)
        let result = VideoPreview.cropped(image, toAspectRatio: ratio)
        #expect(result.width == croppedWidth && result.height == croppedHeight)
    }

    // 比例無法整除時，裁切後的尺寸與目標比例的差距不超過取整的 1 像素
    @Test func fillCropWithNonDivisibleRatioStaysWithinRounding() throws {
        let ratio: CGFloat = 1512.0 / 982.0
        let image = try Self.blankImage(width: 960, height: 540)
        let result = VideoPreview.cropped(image, toAspectRatio: ratio)
        #expect(result.height == 540)
        #expect(abs(CGFloat(result.width) - CGFloat(result.height) * ratio) <= 1)
    }

    private static func blankImage(width: Int, height: Int) throws -> CGImage {
        let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        return try #require(context.makeImage())
    }
}

// 本程序指向素材的檔案描述符數；以檔名比對，避開暫存目錄的符號連結
private func openDescriptors(of url: URL) throws -> Int {
    try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").filter { name in
        guard let descriptor = Int32(name) else { return false }
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        guard fcntl(descriptor, F_GETPATH, &path) == 0 else { return false }
        return path.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }.hasSuffix(url.lastPathComponent)
    }.count
}

private final class PreviewFrameObservation: Sendable {
    // 每次 callback 都可能收到不同影格，僅保留弱參照以免測試延長其生命週期
    private final class Frame {
        weak var image: CIImage?
        init(_ image: CIImage) { self.image = image }
    }

    private struct State {
        var task: Task<CGImage, any Error>?
        var frames: [Frame] = []
        var ended = 0
        var cancelledAt: ContinuousClock.Instant?
        var lastCallbackEndedAt: ContinuousClock.Instant?
    }
    private let state = Mutex(State())

    func setTask(_ task: Task<CGImage, any Error>?) { state.withLock { $0.task = task } }
    var cancelledAt: ContinuousClock.Instant? { state.withLock { $0.cancelledAt } }
    var lastCallbackEndedAt: ContinuousClock.Instant? { state.withLock { $0.lastCallbackEndedAt } }
    var callbacksFinishedAndFramesReleased: Bool {
        state.withLock { state in
            !state.frames.isEmpty && state.frames.count == state.ended && state.frames.allSatisfy { $0.image == nil }
        }
    }

    func process(_ request: AVAsynchronousCIImageFilteringRequest, cancel: Bool) {
        let image = request.sourceImage
        state.withLock {
            $0.frames.append(Frame(image))
            if cancel, $0.cancelledAt == nil {
                $0.cancelledAt = .now
                $0.task?.cancel()
            }
        }
        request.finish(with: image, context: nil)
        state.withLock {
            $0.ended += 1
            $0.lastCallbackEndedAt = .now
        }
    }
}

@MainActor
private final class PreviewGeneratorLifetime {
    private(set) weak var asset: AVAsset?
    private(set) weak var generator: AVAssetImageGenerator?
    private(set) var observed = false

    func observe(_ generator: AVAssetImageGenerator) {
        asset = generator.asset
        self.generator = generator
        observed = true
    }
}

@MainActor
private func waitForPreview(_ description: String, timeout: Duration = .seconds(5),
                            _ condition: () throws -> Bool) async throws {
    let deadline = ContinuousClock.now.advanced(by: timeout)
    while try !condition() {
        guard ContinuousClock.now < deadline else {
            Issue.record("逾時：\(description)")
            throw MediaFixture.FixtureError.timeout
        }
        try await Task.sleep(for: .milliseconds(10))
    }
}
