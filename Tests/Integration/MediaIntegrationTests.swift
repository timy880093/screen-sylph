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
        let first = try await media.video(frameCount: 90)
        let second = try await media.video(width: 48, height: 64, frameCount: 90)
        let displays = TestDisplayFrames()
        settings.store.save(paths: ["first": first.path, "second": second.path], fits: ["second": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        controller.screensChanged()
        let left = try #require(controller.wallpaper(for: "first"))
        let right = try #require(controller.wallpaper(for: "second"))
        try await expectAdvancingFrames(left)
        try await expectAdvancingFrames(right)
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
        try await expectAdvancingFrames(left)
        try await expectAdvancingFrames(restored)
        controller.sleepNow()
        #expect(left.player.rate == 0)
        #expect(restored.player.rate == 0)
        controller.wakeNow()
        #expect(controller.wallpaper(for: "second") === restored)
        try await expectAdvancingFrames(restored)

        controller.stop()
        let relaunched = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { relaunched.stop() }
        relaunched.screensChanged()
        let relaunchedLeft = try #require(relaunched.wallpaper(for: "first"))
        #expect(relaunchedLeft.view.video.videoGravity == .resizeAspectFill)
        try await expectAdvancingFrames(relaunchedLeft)
        #expect((relaunchedLeft.player.currentItem?.asset as? AVURLAsset)?.url == first)
    }

    @Test(arguments: ["wake", "mount"])
    func failedLooperRebuildsAfterFileIsReplaced(event: String) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let source = media.directory.appendingPathComponent("source.mp4")
        try Data("invalid".utf8).write(to: source)
        let replacement = try await media.video(frameCount: 60)
        let displays = TestDisplayFrames()
        settings.store.save(paths: ["first": source.path], fits: ["first": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        controller.screensChanged()
        let failed = try #require(controller.wallpaper(for: "first"))
        try await waitFor("循環器辨認損壞的影片") { failed.looper?.status == .failed }
        try FileManager.default.removeItem(at: source)
        try FileManager.default.moveItem(at: replacement, to: source)
        if event == "wake" {
            controller.sleepNow()
            controller.wakeNow()
        } else {
            controller.sourcesChanged()
        }
        try await waitFor("\(event) 後驗證並還原播放器") { controller.wallpaper(for: "first") != nil }
        let restored = try #require(controller.wallpaper(for: "first"))
        #expect(restored !== failed)
        #expect(failed.player.items().isEmpty)
        #expect(restored.view.video.videoGravity == .resizeAspect)
        try await expectAdvancingFrames(restored)
        #expect(settings.store.load().paths["first"] == source.path)
    }

    @Test func sourceMountRestoresOriginalPathOnceWhilePaused() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let original = media.directory.appendingPathComponent("original.mp4")
        let video = try await media.video(frameCount: 60)
        settings.store.save(paths: ["first": original.path], fits: ["first": true])
        let displays = TestDisplayFrames()
        let validation = RecoveryValidation()
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            try await validation.verify(url)
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        defer { validation.release(); controller.stop() }
        controller.screensChanged()
        controller.sourcesChanged()
        #expect(controller.state.sourceStatus["first"] == .waiting)
        #expect(controller.wallpaper(for: "first") == nil)
        #expect(validation.count == 0)

        try FileManager.default.moveItem(at: video, to: original)
        controller.togglePause()
        controller.sourcesChanged()
        try await waitFor("來源恢復後開始驗證") { validation.count == 1 }
        controller.sourcesChanged()
        controller.sourcesChanged()
        controller.wakeNow()
        #expect(controller.state.pending.isEmpty)
        #expect(controller.state.previewRevisions["first"] == nil)
        validation.release()
        try await waitFor("載入原本來源") { controller.wallpaper(for: "first")?.player.currentItem?.status == .readyToPlay }
        let restored = try #require(controller.wallpaper(for: "first"))
        #expect(validation.count == 1)
        #expect(restored.player.rate == 0 && restored.player.currentTime() == .zero)
        #expect(restored.view.video.videoGravity == .resizeAspect)
        #expect(controller.state.sourceStatus["first"] == nil)
        #expect(controller.state.previewRevisions["first"] != nil)
        #expect(settings.store.load().paths == ["first": original.path])
        #expect(settings.store.load().fits == ["first": true])
        let thumbnail = try await VideoPreview.thumbnail(url: original)
        #expect(thumbnail.width == 64)
        controller.togglePause()
        try await expectAdvancingFrames(restored)
    }

    @Test func addingFirstVideoDuringSlotKeepsManualSelectionOnReconnect() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let manual = try await media.video()
        let target = try await media.video()
        let displays = TestDisplayFrames()
        let scene = WallpaperScene(id: UUID(), name: "早", displays: [
            "first": .init(path: target.path, fit: false), "second": .init(path: target.path, fit: false)
        ])
        try settings.store.saveScenes([scene])
        settings.store.save(paths: ["second": manual.path], fits: [:])
        let second = displays.connected.removeValue(forKey: "second")
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        try controller.setSchedule(.init(enabled: true, rules: [.init(minute: 0, sceneID: scene.id)]))
        try await controller.selectVideo(manual, for: "first")
        displays.connected["second"] = second
        controller.screensChanged()
        try await waitFor("補套用後接上的螢幕") { controller.state.paths["second"] == target.path }
        #expect(controller.state.paths["first"] == manual.path)
    }

    @Test func disconnectedScheduleRetriesWhenDisplayReturnsDuringValidation() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let old = try await media.video()
        let target = try await media.video()
        let displays = TestDisplayFrames()
        let gate = RecoveryValidation()
        settings.store.save(paths: ["first": target.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if url == target { try await gate.verify(url) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        defer { gate.release(); controller.stop() }
        try controller.saveScene(named: "工作")
        try await controller.selectVideo(old, for: "first")
        let scene = try #require(controller.state.scenes.first)
        try controller.setSchedule(.init(enabled: true, rules: [.init(minute: 0, sceneID: scene.id)]))
        try await waitFor("開始驗證情境") { gate.count == 1 }
        let frame = displays.connected.removeValue(forKey: "first")
        controller.screensChanged()
        displays.connected["first"] = frame
        controller.screensChanged()
        #expect(controller.state.paths["first"] == old.path)
        gate.release()
        try await waitFor("重新驗證同時段的情境") { gate.count == 2 && controller.state.paths["first"] == target.path }
        #expect(settings.store.load().paths["first"] == target.path)
    }

    @Test func scheduledChangeWaitsForManualSelectionAcrossBoundary() async throws {
        let media = try MediaFixture()
        let settings = TestSettings()
        let old = try await media.video()
        let manual = try await media.video()
        let target = try await media.video()
        let displays = TestDisplayFrames()
        let gate = RecoveryValidation()
        var now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 10)))
        settings.store.save(paths: ["first": old.path, "second": old.path], fits: [:])
        let scenes = [old, target].map { url in
            WallpaperScene(id: UUID(), name: url.lastPathComponent, displays: [
                "first": .init(path: url.path, fit: false), "second": .init(path: url.path, fit: false)
            ])
        }
        try settings.store.saveScenes(scenes)
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if url == manual { try await gate.verify(url) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, scheduleNow: { now }, createWallpaper: headlessWallpaper)
        defer { gate.release(); controller.stop() }
        try controller.setSchedule(.init(enabled: true, rules: [
            .init(minute: 540, sceneID: scenes[0].id), .init(minute: 1080, sceneID: scenes[1].id)
        ]))
        try await waitFor("早上情境完成") { controller.state.previewRevisions["second"] != nil }
        let task = Task { try await controller.selectVideo(manual, for: "first") }
        try await waitFor("第一台選片驗證中") { gate.count == 1 }
        now = now.addingTimeInterval(9 * 3600)
        controller.refreshSchedule()
        gate.release()
        try await task.value
        try await waitFor("補套用第二台") { controller.state.paths["second"] == target.path }
        #expect(controller.state.paths["first"] == manual.path)
        #expect(controller.state.scheduleError == nil)
    }

    @Test func dailyScheduleSwitchesOnLaunchTimerWakeAndReconnect() async throws {
        let media = try MediaFixture()
        let settings = TestSettings()
        let morning = try await media.video()
        let evening = try await media.video()
        let displays = TestDisplayFrames()
        let calendar = Calendar.current
        var now = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 10)))
        let scenes = [morning, evening].map { url in
            WallpaperScene(id: UUID(), name: url.lastPathComponent, displays: [
                "first": .init(path: url.path, fit: false), "second": .init(path: url.path, fit: true)
            ])
        }
        try settings.store.saveScenes(scenes)
        settings.store.save(paths: ["first": evening.path, "second": evening.path], fits: [:])
        let rules = [DailySchedule.Rule(minute: 540, sceneID: scenes[0].id),
                     DailySchedule.Rule(minute: 1080, sceneID: scenes[1].id)]
        try settings.store.saveSchedule(.init(enabled: true, rules: rules))
        var ticks: [CheckedContinuation<Void, Never>] = []
        var delays: [Duration] = []
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             scheduleDelay: { duration in
            delays.append(duration)
            await withCheckedContinuation { ticks.append($0) }
        }, scheduleNow: { now }, createWallpaper: headlessWallpaper)
        defer {
            controller.stop()
            for tick in ticks { tick.resume() }
        }
        let frame = displays.connected.removeValue(forKey: "second")
        controller.screensChanged()
        try await waitFor("啟動套用目前時段") { controller.state.paths["first"] == morning.path && ticks.count == 1 }
        #expect(delays == [.seconds(8 * 3600)])
        #expect(throws: WallpaperController.SceneError.inUse) { try controller.deleteScene(scenes[0].id) }
        try await controller.selectVideo(evening, for: "first")
        displays.connected["second"] = frame
        controller.screensChanged()
        try await waitFor("只補上重接螢幕") { controller.state.paths["second"] == morning.path && ticks.count == 2 }
        #expect(controller.state.paths["first"] == evening.path)
        controller.togglePause()
        now = try #require(calendar.date(byAdding: .hour, value: 8, to: now))
        ticks.removeLast().resume()
        try await waitFor("到點切換") { controller.state.paths["second"] == evening.path }
        #expect(controller.wallpaper(for: "second")?.player.rate == 0)
        controller.clearVideo("first")
        controller.sleepNow()
        now = try #require(calendar.date(byAdding: .hour, value: 16, to: now))
        controller.wakeNow()
        try await waitFor("跨時段喚醒") { controller.state.paths["second"] == morning.path }
        #expect(controller.state.paths["first"] == nil)
        #expect(controller.state.paused)
        #expect(throws: WallpaperController.SceneError.schedule) {
            try controller.setSchedule(.init(enabled: true, rules: [rules[0], rules[0]]))
        }
        #expect(settings.store.loadSchedule(for: scenes).rules == rules)
    }

    @Test(arguments: ["disable", "sleep", "clock", "stop"])
    func cancelledDailySelectionCannotPublish(action: String) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let old = try await media.video()
        let target = try await media.video()
        let displays = TestDisplayFrames()
        let gate = RecoveryValidation()
        var now = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 12, hour: 10)))
        settings.store.save(paths: ["first": target.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if url == target { try await gate.verify(url) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, scheduleNow: { now }, createWallpaper: headlessWallpaper)
        defer { gate.release(); controller.stop() }
        try controller.saveScene(named: "早")
        try await controller.selectVideo(old, for: "first")
        try controller.saveScene(named: "晚")
        let scenes = controller.state.scenes
        let rules = [DailySchedule.Rule(minute: 540, sceneID: scenes[0].id),
                     DailySchedule.Rule(minute: 1080, sceneID: scenes[1].id)]
        try controller.setSchedule(.init(enabled: true, rules: rules))
        try await waitFor("排程驗證中") { gate.count == 1 }
        let previous = controller.state.previewRevisions["first"]
        switch action {
        case "disable": try controller.setSchedule(.init(enabled: false, rules: rules))
        case "sleep": controller.sleepNow()
        case "clock":
            now = now.addingTimeInterval(9 * 3600)
            controller.refreshSchedule()
        default: controller.stop()
        }
        gate.release()
        try await waitFor("舊時段驗證退出") { gate.completed == 1 && controller.state.pending.isEmpty }
        if action == "clock" {
            try await waitFor("新時段取代舊時段") { controller.state.previewRevisions["first"] != previous }
        } else {
            #expect(controller.state.previewRevisions["first"] == previous)
        }
        #expect(settings.store.load().paths["first"] == old.path)
    }

    @Test func sceneRestoresConnectedDisplaysAndKeepsPause() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let first = try await media.video()
        let second = try await media.video(width: 48, height: 64)
        let displays = TestDisplayFrames()
        let original = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                           createWallpaper: headlessWallpaper)
        defer { original.stop() }
        #expect(throws: WallpaperController.SceneError.empty) { try original.saveScene(named: "工作") }
        try await original.selectVideo(first, for: "first")
        try await original.selectVideo(second, for: "second")
        original.toggleFit("second")
        try original.saveScene(named: " 工作 ")
        #expect(throws: WallpaperController.SceneError.name) { try original.saveScene(named: "工作") }
        #expect(throws: WallpaperController.SceneError.name) { try original.saveScene(named: "  ") }
        original.stop()
        settings.store.save(paths: ["first": second.path, "second": first.path, "other": second.path], fits: ["first": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        let scene = try #require(controller.state.scenes.first)
        #expect(scene.name == "工作")
        controller.togglePause()
        try await controller.selectVideos([second, first], for: "first")
        try await controller.applyScene(scene.id)
        #expect(settings.store.load().paths == ["first": first.path, "second": second.path, "other": second.path])
        #expect(settings.store.load().fits == ["first": false, "second": true])
        #expect(controller.state.playlists.isEmpty)
        #expect(controller.wallpaper(for: "first")?.player.rate == 0)
        #expect(controller.wallpaper(for: "second")?.view.video.videoGravity == .resizeAspect)
        try controller.deleteScene(scene.id)
        #expect(settings.store.loadScenes().isEmpty)
        #expect(controller.state.paths["first"] == first.path)
        #expect(FileManager.default.fileExists(atPath: first.path))
    }

    @Test func invalidScenePreservesBothWallpapersAndRotation() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let first = try await media.video()
        let lost = try await media.video()
        let current = try await media.video()
        let displays = TestDisplayFrames()
        settings.store.save(paths: ["first": first.path, "second": lost.path], fits: ["first": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        try controller.saveScene(named: "外接")
        let id = try #require(controller.state.scenes.first?.id)
        controller.toggleFit("first")
        try await controller.selectVideos([current, first], for: "first")
        try await controller.selectVideo(current, for: "second")
        let a = try #require(controller.wallpaper(for: "first"))
        let b = try #require(controller.wallpaper(for: "second"))
        try FileManager.default.removeItem(at: lost)
        await #expect(throws: WallpaperController.SceneError.invalid) { try await controller.applyScene(id) }
        #expect(controller.wallpaper(for: "first") === a && controller.wallpaper(for: "second") === b)
        #expect(controller.state.playlists["first"] != nil)
        #expect(settings.store.load().paths == ["first": current.path, "second": current.path])
        #expect(settings.store.load().fits["first"] == false)
        displays.connected["second"] = nil
        controller.screensChanged()
        try await controller.applyScene(id)
        #expect(settings.store.load().paths == ["first": first.path, "second": current.path])
        displays.connected = [:]
        controller.screensChanged()
        await #expect(throws: WallpaperController.SceneError.disconnected) { try await controller.applyScene(id) }
    }

    @Test(arguments: ["clear", "replace", "disconnect", "stop", "cancel"])
    func staleSceneCannotOverwriteAnotherSelection(action: String) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let next = try await media.video()
        let current = try await media.video()
        let displays = TestDisplayFrames()
        let gate = RecoveryValidation()
        settings.store.save(paths: ["first": next.path, "second": next.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if url == next { try await gate.verify(url) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        defer { gate.release(); controller.stop() }
        try controller.saveScene(named: "工作")
        let id = try #require(controller.state.scenes.first?.id)
        try await controller.selectVideo(current, for: "first")
        try await controller.selectVideo(current, for: "second")
        let task = Task { try await controller.applyScene(id) }
        try await waitFor("情境驗證開始") { gate.count == 1 }
        await #expect(throws: WallpaperController.SceneError.busy) { try await controller.applyScene(id) }
        switch action {
        case "clear": controller.clearVideo("first")
        case "replace": try await controller.selectVideo(current, for: "first")
        case "disconnect":
            displays.connected["first"] = nil
            controller.screensChanged()
        case "stop": controller.stop()
        default: task.cancel()
        }
        gate.release()
        try await task.value
        #expect(settings.store.load().paths["first"] == (action == "clear" ? nil : current.path))
        #expect(settings.store.load().paths["second"] == current.path)
        #expect(controller.state.pending.isEmpty && controller.state.applyingScene == nil)
    }

    @Test func rotationRestartsAfterPauseAndRepeats() async throws {
        let media = try MediaFixture()
        let settings = TestSettings()
        let first = try await media.video()
        let second = try await media.video(width: 48, height: 64)
        let displays = TestDisplayFrames()
        var delays: [Duration] = []
        var ticks: [CheckedContinuation<Void, Never>] = []
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             rotationDelay: { duration in
            delays.append(duration)
            await withCheckedContinuation { ticks.append($0) }
        }, createWallpaper: headlessWallpaper)
        defer {
            controller.stop()
            for tick in ticks { tick.resume() }
        }
        try await controller.selectVideos([first, second], for: "first")
        try await waitFor("預設間隔") { ticks.count == 1 }
        controller.togglePause()
        controller.setRotationInterval(1, for: "first")
        ticks.removeFirst().resume()
        controller.togglePause()
        try await waitFor("繼續後重新計時") { ticks.count == 1 }
        #expect(delays == [.seconds(900), .seconds(60)])
        #expect(controller.state.paths["first"] == first.path)
        for url in [second, first] {
            ticks.removeFirst().resume()
            try await waitFor("換片後再次計時") { ticks.count == 1 && controller.state.paths["first"] == url.path }
            #expect(delays.last == .seconds(60))
        }
    }

    @Test(arguments: [false, true])
    func firstVideoDisappearingDuringPlaylistValidationKeepsSelection(afterValidation: Bool) async throws {
        let media = try MediaFixture()
        let settings = TestSettings()
        let original = try await media.video()
        let first = try await media.video()
        let second = try await media.video()
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if !afterValidation && url == second { try FileManager.default.removeItem(at: first) }
            try await WallpaperController.validateVideo(url)
            if afterValidation && url == first { try FileManager.default.removeItem(at: first) }
        }, screenFrames: { [:] })
        defer { controller.stop() }
        try await controller.selectVideo(original, for: "first")
        await #expect(throws: (any Error).self) {
            try await controller.selectVideos([first, second], for: "first")
        }
        #expect(settings.store.load().paths["first"] == original.path)
        #expect(controller.state.playlists.isEmpty)
    }

    @Test func rotationRecoversAtNextTickAndSupersedesSourceRetry() async throws {
        let media = try MediaFixture()
        let settings = TestSettings()
        let first = try await media.video()
        let second = try await media.video()
        let backup = media.directory.appendingPathComponent("backup.mp4")
        let displays = TestDisplayFrames()
        let validation = RecoveryValidation()
        var hold = false
        var ticks: [CheckedContinuation<Void, Never>] = []
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if hold && url == first { try await validation.verify(url) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, rotationDelay: { _ in
            await withCheckedContinuation { ticks.append($0) }
        }, createWallpaper: headlessWallpaper)
        defer {
            controller.stop()
            validation.release()
            for tick in ticks { tick.resume() }
        }
        try await controller.selectVideos([first, second], for: "first")
        try await waitFor("開始計時") { ticks.count == 1 }
        try FileManager.default.moveItem(at: second, to: backup)
        ticks.removeFirst().resume()
        try await waitFor("缺檔後繼續計時") { ticks.count == 1 && controller.state.playlists["first"]?.unavailable == true }
        try FileManager.default.moveItem(at: backup, to: second)
        let frame = displays.connected.removeValue(forKey: "first")
        controller.screensChanged()
        ticks.removeFirst().resume()
        try FileManager.default.moveItem(at: first, to: backup)
        displays.connected["first"] = frame
        controller.screensChanged()
        try FileManager.default.moveItem(at: backup, to: first)
        hold = true
        controller.retrySource(for: "first")
        try await waitFor("重試與計時並行") { validation.count == 1 && ticks.count == 1 }
        ticks.removeFirst().resume()
        try await waitFor("自動換片成功") { controller.state.paths["first"] == second.path && ticks.count == 1 }
        let wallpaper = try #require(controller.wallpaper(for: "first"))
        validation.release()
        try await waitFor("重試退出") { validation.completed == 1 }
        #expect(controller.wallpaper(for: "first") === wallpaper)
        #expect(controller.state.playlists["first"]?.unavailable == false)
        #expect(controller.state.sourceStatus["first"] == nil)
        #expect(settings.store.load().paths["first"] == second.path)
    }

    @Test func playlistSkipsMissingFilesAndKeepsLastGoodSelection() async throws {
        let media = try MediaFixture()
        let settings = TestSettings()
        let first = try await media.video()
        let second = try await media.video(width: 48, height: 64)
        let third = try await media.video(width: 80, height: 64)
        let displays = TestDisplayFrames()
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        try await controller.selectVideo(second, for: "second")
        let other = try #require(controller.wallpaper(for: "second"))
        try await controller.selectVideos([first, second, third], for: "first")
        controller.setRotationInterval(5, for: "first")
        controller.setRotationInterval(0, for: "first")
        #expect(controller.state.playlists["first"]?.minutes == 5)
        try FileManager.default.removeItem(at: second)
        await #expect(throws: (any Error).self) {
            try await controller.selectVideos([third, second], for: "first")
        }
        #expect(controller.state.playlists["first"]?.urls == [first, second, third])
        #expect(settings.store.load().paths["first"] == first.path)
        controller.nextVideo(for: "first")
        try await waitFor("略過缺檔") { controller.state.paths["first"] == third.path }
        controller.nextVideo(for: "first")
        try await waitFor("回到第一支") { controller.state.paths["first"] == first.path }
        let original = try #require(controller.wallpaper(for: "first"))
        try FileManager.default.removeItem(at: third)
        controller.nextVideo(for: "first")
        try await waitFor("其他影片均不可用") { controller.state.playlists["first"]?.unavailable == true }
        #expect(controller.wallpaper(for: "first") === original)
        #expect(controller.wallpaper(for: "second") === other)
        #expect(settings.store.load().paths == ["first": first.path, "second": second.path])
        controller.stopRotation(for: "first")
        #expect(controller.state.playlists.isEmpty)
        #expect(controller.wallpaper(for: "first") === original)
        let restored = AppState(settings: settings.store)
        #expect(restored.paths["first"] == first.path && restored.playlists.isEmpty)
    }

    @Test(arguments: ["pause", "sleep", "clear", "replace", "disconnect", "stop", "interval", "quit"])
    func interruptedRotationCannotPublish(action: String) async throws {
        let media = try MediaFixture()
        let settings = TestSettings()
        let first = try await media.video()
        let second = try await media.video(width: 48, height: 64)
        let displays = TestDisplayFrames()
        let validation = RecoveryValidation()
        var hold = false
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if hold && url == second { try await validation.verify(url) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        defer { validation.release(); controller.stop() }
        try await controller.selectVideos([first, second], for: "first")
        hold = true
        controller.nextVideo(for: "first")
        try await waitFor("輪播進入驗證") { validation.count == 1 }
        switch action {
        case "pause": controller.togglePause(); controller.togglePause()
        case "sleep": controller.sleepNow(); controller.wakeNow()
        case "clear": controller.clearVideo("first")
        case "replace": try await controller.selectVideo(first, for: "first")
        case "disconnect":
            let frame = displays.connected.removeValue(forKey: "first")
            controller.screensChanged()
            displays.connected["first"] = frame
            controller.screensChanged()
        case "stop": controller.stopRotation(for: "first")
        case "interval": controller.setRotationInterval(1, for: "first")
        default: controller.stop()
        }
        let revision = controller.state.previewRevisions["first"]
        validation.release()
        try await waitFor("舊輪播驗證完成") { validation.completed == 1 }
        #expect(controller.state.previewRevisions["first"] == revision)
        #expect(settings.store.load().paths["first"] == (action == "clear" ? nil : first.path))
        #expect(controller.state.pending.isEmpty)
        if ["replace", "stop", "clear"].contains(action) { #expect(controller.state.playlists.isEmpty) }
    }

    @Test func manualRetryRecoversOnlySelectedDisplayAfterRepair() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let original = media.directory.appendingPathComponent("original.mp4")
        let displays = TestDisplayFrames()
        displays.connected["second"] = NSRect(x: 100, y: 0, width: 100, height: 100)
        let paths = ["first": original.path, "second": original.path]
        settings.store.save(paths: paths, fits: ["first": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        controller.screensChanged()
        controller.retrySource(for: "first")
        #expect(controller.state.sourceStatus["first"] == .stillMissing)
        try Data("invalid".utf8).write(to: original)
        controller.retrySource(for: "first")
        try await waitFor("手動重試辨識損壞檔案") { controller.state.sourceStatus["first"] == .failed }
        #expect(controller.state.previewRevisions["first"] == nil)
        #expect(settings.store.load().paths == paths)
        let video = try await media.video()
        try FileManager.default.removeItem(at: original)
        try FileManager.default.copyItem(at: video, to: original)
        controller.togglePause()
        controller.retrySource(for: "first")
        #expect(controller.state.sourceStatus["first"] == .checking)
        try await waitFor("修復後手動重試") { controller.wallpaper(for: "first")?.player.currentItem?.status == .readyToPlay }
        let wallpaper = try #require(controller.wallpaper(for: "first"))
        #expect(wallpaper.player.rate == 0 && wallpaper.view.video.videoGravity == .resizeAspect)
        #expect(controller.state.sourceStatus["first"] == nil)
        #expect(controller.state.previewRevisions["first"] != nil)
        #expect(controller.state.sourceStatus["second"] == .waiting)
        #expect(controller.wallpaper(for: "second") == nil)
        #expect(settings.store.load().paths == paths)
        #expect(settings.store.load().fits == ["first": true])
    }

    @Test func invalidRestoredSourceKeepsSettingsAndShowsFailure() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let original = media.directory.appendingPathComponent("original.mp4")
        let displays = TestDisplayFrames()
        let validation = RecoveryValidation()
        validation.release()
        settings.store.save(paths: ["first": original.path], fits: ["first": true])
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            try await validation.verify(url)
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        controller.screensChanged()
        try Data("invalid".utf8).write(to: original)
        controller.sourcesChanged()
        try await waitFor("辨認已恢復但損壞的來源") { controller.state.sourceStatus["first"] == .failed }
        controller.sourcesChanged()
        controller.wakeNow()
        #expect(validation.count == 1)
        #expect(controller.wallpaper(for: "first") == nil)
        #expect(controller.state.previewRevisions["first"] == nil)
        #expect(settings.store.load().paths == ["first": original.path])
        #expect(settings.store.load().fits == ["first": true])

        let newVideo = try await media.video()
        try await controller.selectVideo(newVideo, for: "first")
        #expect(controller.state.sourceStatus["first"] == nil)
        #expect(settings.store.load().paths == ["first": newVideo.path])
    }

    @Test(arguments: [false, true], [false, true])
    func lateSourceValidationCannotOverrideNewSelection(fails: Bool, manual: Bool) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let original = media.directory.appendingPathComponent("original.mp4")
        let video = try await media.video()
        let newVideo = try await media.video(width: 48, height: 64)
        let displays = TestDisplayFrames()
        let validation = RecoveryValidation()
        settings.store.save(paths: ["first": original.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if url == original { try await validation.verify(url, fails: fails) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        defer { validation.release(); controller.stop() }
        controller.screensChanged()
        try FileManager.default.moveItem(at: video, to: original)
        if manual {
            controller.retrySource(for: "first")
            controller.retrySource(for: "first")
        }
        controller.sourcesChanged()
        try await waitFor("舊來源已進入驗證") { validation.count == 1 }
        try await controller.selectVideo(newVideo, for: "first")
        let newWallpaper = try #require(controller.wallpaper(for: "first"))
        let previewRevision = try #require(controller.state.previewRevisions["first"])
        validation.release()
        try await waitFor("舊來源驗證結束") { validation.completed == 1 }
        #expect(controller.wallpaper(for: "first") === newWallpaper)
        #expect(controller.state.sourceStatus["first"] == nil)
        #expect(controller.state.previewRevisions["first"] == previewRevision)
        #expect(settings.store.load().paths == ["first": newVideo.path])
    }

    @Test func failedManualSelectionLetsWaitingSourceRecover() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let original = media.directory.appendingPathComponent("original.mp4")
        let invalid = media.directory.appendingPathComponent("invalid.mp4")
        try Data("invalid".utf8).write(to: invalid)
        let video = try await media.video()
        let displays = TestDisplayFrames()
        let validation = RecoveryValidation()
        settings.store.save(paths: ["first": original.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            if url == invalid { try await validation.verify(url) }
            else { try await WallpaperController.validateVideo(url) }
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        let selection = Task { @MainActor in
            do {
                try await controller.selectVideo(invalid, for: "first")
                Issue.record("手動選擇損壞影片不得成功")
            } catch {
                controller.state.errors["first"] = error.localizedDescription
            }
        }
        defer { validation.release(); selection.cancel(); controller.stop() }
        controller.screensChanged()
        try await waitFor("手動選片已進入驗證") { validation.count == 1 }
        try FileManager.default.moveItem(at: video, to: original)
        controller.sourcesChanged()
        #expect(controller.wallpaper(for: "first") == nil)
        validation.release()
        await selection.value
        let error = try #require(controller.state.errors["first"])
        try await waitFor("手動失敗後載入原本來源") { controller.wallpaper(for: "first") != nil }
        #expect(controller.state.errors["first"] == error)
        #expect(controller.state.sourceStatus["first"] == nil)
        #expect(settings.store.load().paths == ["first": original.path])
    }

    @Test(arguments: ["remove", "stop", "disconnect", "reconnect", "sourceLost"])
    func interruptedSourceValidationCannotCreateWallpaper(action: String) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let original = media.directory.appendingPathComponent("original.mp4")
        let video = try await media.video()
        let displays = TestDisplayFrames()
        let validation = RecoveryValidation()
        settings.store.save(paths: ["first": original.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, validateVideo: { url in
            try await validation.verify(url)
        }, screenFrames: { displays.connected }, createWallpaper: headlessWallpaper)
        defer { validation.release(); controller.stop() }
        controller.screensChanged()
        try FileManager.default.copyItem(at: video, to: original)
        controller.sourcesChanged()
        try await waitFor("來源已驗證並等待回傳") { validation.count == 1 }
        switch action {
        case "remove": controller.clearVideo("first")
        case "stop": controller.stop()
        case "sourceLost": try FileManager.default.removeItem(at: original)
        default:
            displays.connected["first"] = nil
            controller.screensChanged()
        }
        if action == "reconnect" {
            displays.connected["first"] = NSRect(x: 0, y: 0, width: 100, height: 100)
            controller.screensChanged()
            #expect(controller.wallpaper(for: "first") == nil)
            validation.release()
            try await waitFor("重接後接續驗證舊來源") { controller.wallpaper(for: "first") != nil }
            #expect(validation.count == 2)
            #expect(settings.store.load().paths["first"] == original.path)
            return
        }
        validation.release()
        try await waitFor("已中斷的來源驗證結束") { validation.completed == 1 }
        #expect(controller.wallpaper(for: "first") == nil)
        #expect(controller.state.previewRevisions["first"] == nil)
        #expect(settings.store.load().paths["first"] == (action == "remove" ? nil : original.path))
        if action == "disconnect" || action == "sourceLost" {
            if action == "sourceLost" { try FileManager.default.copyItem(at: video, to: original) }
            displays.connected["first"] = NSRect(x: 0, y: 0, width: 100, height: 100)
            controller.screensChanged()
            try await waitFor("後續事件可重新驗證") { controller.wallpaper(for: "first") != nil }
            #expect(validation.count == 2)
        }
    }

    @Test(arguments: [false, true])
    func occlusionAffectsOnlyTheCoveredDisplayWhenEnabled(enabled: Bool) async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let first = try await media.video(frameCount: 60)
        let second = try await media.video(width: 48, height: 64, frameCount: 60)
        let displays = TestDisplayFrames()
        settings.store.save(paths: ["first": first.path, "second": second.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             pausesOccludedWallpapers: enabled, createWallpaper: headlessWallpaper)
        defer { controller.stop() }
        controller.screensChanged()
        let left = try #require(controller.wallpaper(for: "first"))
        let right = try #require(controller.wallpaper(for: "second"))
        try await expectAdvancingFrames(left)
        try await expectAdvancingFrames(right)
        let leftItem = try #require(left.player.currentItem)
        let rightItem = try #require(right.player.currentItem)

        left.setOcclusion(.occluded)
        let leftTime = left.player.currentTime()
        try await expectAdvancingFrames(right)
        if !enabled {
            try await expectAdvancingFrames(left)
            return
        }
        #expect(left.player.rate == 0)
        #expect(abs(left.player.currentTime().seconds - leftTime.seconds) < 0.01)
        left.setOcclusion(.visible)
        right.setOcclusion(.occluded)
        let rightTime = right.player.currentTime()
        try await expectAdvancingFrames(left)
        #expect(left.player.currentTime() > leftTime)
        #expect(left.player.currentItem === leftItem)
        #expect(right.player.rate == 0)
        #expect(abs(right.player.currentTime().seconds - rightTime.seconds) < 0.01)
        #expect(right.player.currentItem === rightItem)

        controller.togglePause()
        controller.sleepNow()
        left.setOcclusion(.occluded)
        right.setOcclusion(.unknown)
        controller.wakeNow()
        #expect(left.player.rate == 0 && right.player.rate == 0)
        controller.togglePause()
        try await expectAdvancingFrames(right)
        #expect(left.player.rate == 0)
        left.setOcclusion(.unknown)
        try await expectAdvancingFrames(left)
        #expect(controller.wallpaper(for: "first") === left)
        #expect(controller.wallpaper(for: "second") === right)
    }

    @Test func sourceRecoveryRespectsInitialOcclusion() async throws {
        let settings = TestSettings()
        let media = try MediaFixture()
        let original = media.directory.appendingPathComponent("original.mp4")
        let video = try await media.video(frameCount: 60)
        let displays = TestDisplayFrames()
        settings.store.save(paths: ["first": original.path], fits: ["first": true])
        let controller = WallpaperController(settings: settings.store, screenFrames: { displays.connected },
                                             pausesOccludedWallpapers: true, createWallpaper: { frame, url, fit in
            let wallpaper = headlessWallpaper(frame, url, fit)
            wallpaper.setOcclusion(.occluded)
            return wallpaper
        })
        defer { controller.stop() }
        controller.screensChanged()
        try FileManager.default.moveItem(at: video, to: original)
        controller.sourcesChanged()
        try await waitFor("遮蔽時仍能載入影片") {
            controller.wallpaper(for: "first")?.player.currentItem?.status == .readyToPlay
        }
        let restored = try #require(controller.wallpaper(for: "first"))
        #expect(restored.player.rate == 0 && restored.player.currentTime() == .zero)
        controller.sleepNow()
        controller.wakeNow()
        #expect(restored.player.rate == 0 && restored.player.currentTime() == .zero)
        restored.setOcclusion(.visible)
        try await expectAdvancingFrames(restored)
        #expect(controller.wallpaper(for: "first") === restored)
    }
}

@MainActor
private final class RecoveryValidation {
    private(set) var count = 0
    private(set) var completed = 0
    private var released = false
    private var gates: [CheckedContinuation<Void, Never>] = []

    func verify(_ url: URL, fails: Bool = false) async throws {
        let result: Result<Void, Error>
        do {
            result = .success(try await WallpaperController.validateVideo(url))
        } catch {
            result = .failure(error)
        }
        count += 1
        defer { completed += 1 }
        if !released { await withCheckedContinuation { gates.append($0) } }
        if fails { throw MediaFixture.FixtureError.encoding }
        try result.get()
    }

    func release() {
        released = true
        for gate in gates { gate.resume() }
        gates.removeAll()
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
private func headlessWallpaper(_ frame: NSRect, _ url: URL, _ fit: Bool) -> Wallpaper {
    Wallpaper(frame: frame, url: url, fit: fit, createsWindow: false)
}

@MainActor
private func expectAdvancingFrames(_ wallpaper: Wallpaper) async throws {
    let output = AVPlayerItemVideoOutput(pixelBufferAttributes: [
        kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ])
    var observedItem: AVPlayerItem?
    var firstFrame: (time: CMTime, pixel: UInt8)?
    defer { observedItem?.remove(output) }
    try await waitFor("同一影片項目解碼出兩張不同的影格") {
        guard let item = wallpaper.player.currentItem, item.status == .readyToPlay else { return false }
        if observedItem !== item {
            observedItem?.remove(output)
            item.add(output)
            observedItem = item
            firstFrame = nil
        }
        var frameTime = CMTime.invalid
        guard let buffer = output.copyPixelBuffer(forItemTime: item.currentTime(), itemTimeForDisplay: &frameTime),
              frameTime.isValid else { return false }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let pixel = CVPixelBufferGetBaseAddress(buffer)?.load(as: UInt8.self) else { return false }
        if let firstFrame { return frameTime > firstFrame.time && pixel != firstFrame.pixel }
        firstFrame = (frameTime, pixel)
        return false
    }
}

@MainActor
private func waitFor(_ description: String, timeout: TimeInterval = 10, pumpsAppKitEvents: Bool = false,
                     _ condition: () -> Bool) async throws {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition() {
        guard Date() < deadline else {
            Issue.record("逾時：\(description)")
            throw MediaFixture.FixtureError.timeout
        }
        // 測試程序沒有 NSApplication.run，視窗遮蔽狀態要處理事件才會更新
        while pumpsAppKitEvents, let event = NSApp.nextEvent(matching: .any, until: nil, inMode: .default, dequeue: true) {
            NSApp.sendEvent(event)
        }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
}

@MainActor
@Suite(.serialized)
struct PlaybackWindowIntegrationTests {
    private func requireIsolatedGUI() throws -> GUIExclusiveAccess {
        // 即使繞過腳本直接選到此 suite，也在建立 AppKit 視窗前拒絕工作桌面
        guard ProcessInfo.processInfo.environment["SCREENSYLPH_PLAYBACK_GUI"] == "1",
              let data = try? Data(contentsOf: URL(fileURLWithPath: "/Users/Shared/ScreenSylphUITestEnvironment.json")),
              let marker = try JSONSerialization.jsonObject(with: data) as? [String: String],
              ["macos-vm", "dedicated-mac"].contains(marker["kind"] ?? ""),
              marker["hostname"] == ProcessInfo.processInfo.hostName else {
            throw NSError(domain: "ScreenSylphTests", code: 2, userInfo: [NSLocalizedDescriptionKey: "需要已驗收的隔離 GUI runner"])
        }
        return try GUIExclusiveAccess()
    }

    private func checkDesktopWindow(_ candidate: NSWindow?) throws {
        let window = try #require(candidate)
        #expect(window.isVisible)
        #expect(window.ignoresMouseEvents)
        #expect(!window.canBecomeKey)
        #expect(!window.canBecomeMain)
        #expect(window.level.rawValue == Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        #expect(window.collectionBehavior.contains([.canJoinAllSpaces, .stationary, .ignoresCycle]))
    }

    @Test func playbackAndResourceLifecycle() async throws {
        let guiAccess = try requireIsolatedGUI()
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
        try checkDesktopWindow(wallpaper?.window)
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
            try checkDesktopWindow(current?.window)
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

    @Test func opaqueWindowPausesWallpaperOnlyWhileFullyCovered() async throws {
        let guiAccess = try requireIsolatedGUI()
        defer { withExtendedLifetime(guiAccess) {} }
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        let key = displayKey(screen)
        let settings = TestSettings()
        let media = try MediaFixture()
        let video = try await media.video(frameCount: 90)
        let cover = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        cover.isReleasedWhenClosed = false
        cover.level = .floating
        cover.isOpaque = true
        cover.backgroundColor = .black
        defer { cover.close() }
        cover.orderFrontRegardless()

        settings.store.save(paths: [key: video.path], fits: [:])
        let controller = WallpaperController(settings: settings.store, pausesOccludedWallpapers: true)
        defer { controller.stop() }
        controller.screensChanged()
        let wallpaper = try #require(controller.wallpaper(for: key))
        try await waitFor("初次建立時已被完全遮住", pumpsAppKitEvents: true) {
            wallpaper.occlusion == .occluded && wallpaper.player.currentItem?.status == .readyToPlay
        }
        #expect(wallpaper.player.rate == 0)

        var partialFrame = screen.frame
        partialFrame.size.width /= 2
        cover.setFrame(partialFrame, display: true)
        try await waitFor("部分遮住時仍可見", pumpsAppKitEvents: true) { wallpaper.occlusion == .visible }
        try await expectAdvancingFrames(wallpaper)

        cover.setFrame(screen.frame, display: true)
        try await waitFor("完全遮住時暫停", pumpsAppKitEvents: true) { wallpaper.occlusion == .occluded && wallpaper.player.rate == 0 }
        let pausedTime = wallpaper.player.currentTime()
        cover.orderOut(nil)
        try await waitFor("移開遮蔽視窗後立即重新判斷", pumpsAppKitEvents: true) { wallpaper.occlusion == .visible }
        try await expectAdvancingFrames(wallpaper)
        #expect(wallpaper.player.currentTime() > pausedTime)
        #expect(controller.wallpaper(for: key) === wallpaper)
    }
}

@MainActor
private final class ValidationGate {
    var entered = false
    var released = false
}
