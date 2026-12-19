import AVFoundation
import AppKit
import Foundation
import Testing

@MainActor
struct MediaIntegrationTests {
    // 不對應任何 NSScreen，驗證真實媒體與設定而不建立桌布視窗
    private let display = "ScreenSylphTests.disconnected-display"

    @Test func audioFixturesUseProductionValidation() async throws {
        let media = try MediaFixture()
        let video = try await media.videoWithAudio()
        let tracks = try await AVURLAsset(url: video).loadTracks(withMediaType: .audio)
        #expect(tracks.count == 1)
        try await WallpaperController.validateVideo(video)
        let audio = try media.audio()
        #expect(try await AVURLAsset(url: audio).loadTracks(withMediaType: .video).isEmpty)
        do {
            try await WallpaperController.validateVideo(audio)
            Issue.record("純音訊不得作為桌布")
        } catch { }
    }

    @Test(arguments: [false, true])
    func delayedSelectionCompletesAfterNewSelection(fails: Bool) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let first = try await media.video()
        let second = try await media.video(width: 48, height: 64)
        let gate = ValidationGate()
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if url == first {
                gate.entered = true
                try await waitFor("釋放舊驗證") { gate.released }
                if fails { throw MediaFixture.FixtureError.encoding }
            }
            try await WallpaperController.validateVideo(url)
        })
        let old = Task { try await controller.selectVideo(first, for: display) }
        defer { gate.released = true; old.cancel(); controller.stop() }
        try await waitFor("舊驗證已進入") { gate.entered }
        try await controller.selectVideo(second, for: display)
        gate.released = true
        try await old.value
        #expect(settings.store.load().paths[display] == second.path)
        #expect(controller.state.paths[display] == second.path)
        #expect(controller.state.pending.isEmpty)
    }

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

    @Test(arguments: ["remove", "stop", "disconnect"])
    func lifecycleInvalidatesRealPendingSelection(action: String) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let url = try await media.video()
        let gate = ValidationGate()
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            gate.entered = true
            try await waitFor("釋放生命週期驗證") { gate.released }
            try await WallpaperController.validateVideo(url)
        })
        let pending = Task { try await controller.selectVideo(url, for: display) }
        defer { gate.released = true; pending.cancel(); controller.stop() }
        try await waitFor("生命週期驗證已進入") { gate.entered }
        switch action {
        case "remove": controller.clearVideo(display)
        case "stop": controller.stop()
        default: controller.screensChanged()
        }
        gate.released = true
        try await pending.value
        #expect(controller.state.pending.isEmpty)
        #expect(controller.state.paths.isEmpty)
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

    @Test func wakeRestoresDisconnectedDisplayWithoutReplacingHealthyPlayer() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let first = try await media.video()
        let second = try await media.video(width: 48, height: 64)
        let displays = TestDisplayFrames()
        settings.store.save(paths: ["first": first.path, "second": second.path], fits: ["second": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createsWindows: false)
        defer { controller.stop() }
        controller.screensChanged()
        let left = try #require(controller.wallpaper(for: "first"))
        let right = try #require(controller.wallpaper(for: "second"))
        try await expectAdvancingPlayback(left)
        try await expectAdvancingPlayback(right)
        controller.togglePause()
        controller.sleepNow()
        let pausedTime = left.player.currentTime()

        displays.connected["second"] = nil
        controller.screensChanged()
        #expect(right.player.items().isEmpty)
        #expect(controller.wallpaper(for: "second") == nil)
        #expect(settings.store.load().paths["second"] == second.path)
        displays.connected["second"] = NSRect(x: 100, y: 0, width: 100, height: 100)
        controller.wakeNow()
        let restored = try #require(controller.wallpaper(for: "second"))
        #expect(restored !== right)
        #expect(controller.wallpaper(for: "first") === left)
        #expect(restored.view.video.videoGravity == .resizeAspect)
        try await waitFor("重新接上時以暫停狀態載入影片") { restored.player.currentItem?.status == .readyToPlay }
        let restoredItem = try #require(restored.player.currentItem)
        #expect((restoredItem.asset as? AVURLAsset)?.url == second)
        #expect(restored.player.currentTime() == .zero)
        #expect(left.player.rate == 0)
        #expect(abs(left.player.currentTime().seconds - pausedTime.seconds) < 0.01)

        controller.togglePause()
        try await expectAdvancingPlayback(left)
        try await expectAdvancingPlayback(restored)
        controller.sleepNow()
        #expect(left.player.rate == 0)
        #expect(restored.player.rate == 0)
        controller.wakeNow()
        #expect(controller.wallpaper(for: "second") === restored)
        try await expectAdvancingPlayback(restored)

        controller.stop()
        let relaunched = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createsWindows: false)
        defer { relaunched.stop() }
        relaunched.screensChanged()
        let relaunchedLeft = try #require(relaunched.wallpaper(for: "first"))
        #expect(relaunchedLeft.view.video.videoGravity == .resizeAspectFill)
        try await expectAdvancingPlayback(relaunchedLeft)
        #expect((relaunchedLeft.player.currentItem?.asset as? AVURLAsset)?.url == first)
    }

    @Test func wakeRebuildsFailedLooperAfterFileIsReplaced() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let source = media.directory.appendingPathComponent("source.mp4")
        try Data("invalid".utf8).write(to: source)
        let replacement = try await media.video()
        let displays = TestDisplayFrames()
        settings.store.save(paths: ["first": source.path], fits: ["first": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createsWindows: false)
        defer { controller.stop() }
        controller.screensChanged()
        let failed = try #require(controller.wallpaper(for: "first"))
        try await waitFor("循環器辨認損壞的影片") { failed.looper?.status == .failed }
        try FileManager.default.removeItem(at: source)
        try FileManager.default.moveItem(at: replacement, to: source)
        controller.sleepNow()
        controller.wakeNow()
        let restored = try #require(controller.wallpaper(for: "first"))
        #expect(restored !== failed)
        #expect(failed.player.items().isEmpty)
        #expect(restored.view.video.videoGravity == .resizeAspect)
        try await expectAdvancingPlayback(restored)
        #expect(settings.store.load().paths["first"] == source.path)
    }
}

@MainActor
private final class TestDisplayFrames {
    var connected = [
        "first": NSRect(x: 0, y: 0, width: 100, height: 100),
        "second": NSRect(x: 100, y: 0, width: 100, height: 100)
    ]
}

@MainActor
private func expectAdvancingPlayback(_ wallpaper: Wallpaper) async throws {
    var item: AVPlayerItem?
    var start: Double = 0
    try await waitFor("播放器有持續進展") {
        guard let current = wallpaper.player.currentItem, current.status == .readyToPlay else { return false }
        let time = current.currentTime().seconds
        guard time.isFinite else { return false }
        if item !== current || time < start {
            item = current
            start = time
        }
        return time - start > 0.08
    }
}

@MainActor
private func waitFor(_ description: String, timeout: TimeInterval = 10,
                     _ condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        guard Date() < deadline else {
            Issue.record("逾時：\(description)")
            throw MediaFixture.FixtureError.timeout
        }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
}

@MainActor
@Suite(.serialized)
struct PlaybackWindowIntegrationTests {
    @Test func playbackAndResourceLifecycle() async throws {
        // 即使繞過腳本直接選到此 suite，也在建立 AppKit 視窗前拒絕工作桌面
        guard ProcessInfo.processInfo.environment["SCREENSYLPH_PLAYBACK_GUI"] == "1",
              let data = try? Data(contentsOf: URL(fileURLWithPath: "/Users/Shared/ScreenSylphUITestEnvironment.json")),
              let marker = try JSONSerialization.jsonObject(with: data) as? [String: String],
              ["macos-vm", "dedicated-mac"].contains(marker["kind"] ?? ""),
              marker["hostname"] == ProcessInfo.processInfo.hostName else {
            throw NSError(domain: "ScreenSylphTests", code: 2, userInfo: [NSLocalizedDescriptionKey: "需要已驗收的隔離 GUI runner"])
        }
        let guiAccess = try GUIExclusiveAccess()
        defer { withExtendedLifetime(guiAccess) {} }
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let key = displayKey(screen)
        let settings = TestSettings()
        let media = try MediaFixture()
        let first = try await media.videoWithAudio()
        let second = try await media.video(width: 48, height: 64)
        let controller = WallpaperController(settings: settings.store)
        defer { controller.stop() }
        try await controller.selectVideo(first, for: key)
        var wallpaper = try #require(controller.wallpaper(for: key)) as Wallpaper?
        weak var oldWallpaper = wallpaper
        weak var oldPlayer = wallpaper?.player
        weak var oldWindow = wallpaper?.window
        try await waitFor("播放器 readyToPlay") { wallpaper?.player.currentItem?.status == .readyToPlay }
        #expect(wallpaper?.player.isMuted == true)
        #expect(wallpaper?.window?.isVisible == true)
        #expect(wallpaper?.window?.ignoresMouseEvents == true)
        #expect(wallpaper?.view.video.videoGravity == .resizeAspectFill)
        try await waitFor("跨片長至少循環兩次", timeout: 15) { (wallpaper?.looper?.loopCount ?? 0) >= 2 }
        controller.togglePause()
        #expect(wallpaper?.player.rate == 0)
        controller.toggleFit(key)
        #expect(wallpaper?.view.video.videoGravity == .resizeAspect)
        let invalid = media.directory.appendingPathComponent("invalid.mp4")
        try Data("invalid".utf8).write(to: invalid)
        do {
            try await controller.selectVideo(invalid, for: key)
            Issue.record("無效換片不得成功")
        } catch { }
        #expect(controller.wallpaper(for: key) === wallpaper)
        #expect(settings.store.load().paths[key] == first.path)
        weak var oldItem = try #require(wallpaper?.player.currentItem)
        try await controller.selectVideo(second, for: key)
        #expect(wallpaper?.window?.isVisible == false)
        #expect(wallpaper?.player.items().isEmpty == true)
        #expect(wallpaper?.player.rate == 0)
        wallpaper = nil
        try await waitFor("換片釋放舊物件") { oldWallpaper == nil && oldPlayer == nil && oldWindow == nil && oldItem == nil }
        #expect(controller.wallpaper(for: key)?.player.rate == 0)
        #expect(controller.wallpaper(for: key)?.view.video.videoGravity == .resizeAspect)
        controller.togglePause()
        try await waitFor("繼續播放有時間進展") { (controller.wallpaper(for: key)?.player.currentTime().seconds ?? 0) > 0.1 }
        for stop in [false, true] {
            var current = try #require(controller.wallpaper(for: key)) as Wallpaper?
            weak var releasedWallpaper = current
            weak var releasedPlayer = current?.player
            weak var releasedWindow = current?.window
            weak var releasedItem = current?.player.currentItem
            if stop { controller.stop() } else { controller.clearVideo(key) }
            #expect(current?.window?.isVisible == false)
            #expect(current?.player.items().isEmpty == true)
            #expect(current?.player.rate == 0)
            current = nil
            try await waitFor("移除或停止釋放物件") { releasedWallpaper == nil && releasedPlayer == nil && releasedWindow == nil && releasedItem == nil }
            if !stop {
                try await controller.selectVideo(first, for: key)
                try await waitFor("stop 前播放器 ready 且播放有時間進展") {
                    guard let player = controller.wallpaper(for: key)?.player else { return false }
                    return player.currentItem?.status == .readyToPlay && player.currentTime().seconds > 0.1
                }
            }
        }
    }
}

@MainActor
private final class ValidationGate {
    var entered = false
    var released = false
}
