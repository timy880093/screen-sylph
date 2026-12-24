import Foundation
import Testing

struct SettingsStoreTests {
    @Test func scheduleUsesLocalTimeAndPreviousEvening() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Taipei"))
        let morning = DailySchedule.Rule(minute: 540, sceneID: UUID())
        let evening = DailySchedule.Rule(minute: 1080, sceneID: UUID())
        let daily = DailySchedule(enabled: true, rules: [morning, evening])
        let now = try Date("2026-12-22T00:59:59Z", strategy: .iso8601)
        let before = try #require(daily.changes(at: now, calendar: calendar))
        #expect(before.current.rule == evening)
        #expect(before.next.date == now.addingTimeInterval(1))
        let exact = try #require(daily.changes(at: before.next.date, calendar: calendar))
        #expect(exact.current.rule == morning)
        #expect(exact.next.rule == evening)
        calendar.timeZone = try #require(TimeZone(identifier: "UTC"))
        #expect(daily.changes(at: before.next.date, calendar: calendar)?.current.rule == evening)
    }

    @Test func scheduleHandlesSkippedAndRepeatedMinutes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let early = DailySchedule.Rule(minute: 90, sceneID: UUID())
        let gap = DailySchedule.Rule(minute: 150, sceneID: UUID())
        let later = DailySchedule.Rule(minute: 165, sceneID: UUID())
        let daily = DailySchedule(enabled: true, rules: [early, gap, later])
        let spring = try Date("2026-03-08T09:59:59Z", strategy: .iso8601)
        let before = try #require(daily.changes(at: spring, calendar: calendar))
        #expect(before.next.date == spring.addingTimeInterval(1))
        #expect(before.next.rule == later)
        #expect(daily.changes(at: before.next.date, calendar: calendar)?.current.rule == later)
        let autumn = try Date("2026-11-01T09:15:00Z", strategy: .iso8601)
        let repeated = try #require(daily.changes(at: autumn, calendar: calendar))
        let first = try Date("2026-11-01T08:30:00Z", strategy: .iso8601)
        #expect(repeated.current.date == first)
        #expect(repeated.next.rule == gap)
    }

    @Test func invalidSchedulesDefaultToOff() throws {
        let fixture = TestSettings()
        let scene = WallpaperScene(id: UUID(), name: "工作", displays: ["first": .init(path: "/a.mp4", fit: true)])
        let rule = DailySchedule.Rule(minute: 600, sceneID: scene.id)
        #expect(fixture.store.loadSchedule(for: [scene]) == DailySchedule())
        for rules: [DailySchedule.Rule] in [[], [rule, rule], [.init(minute: -1, sceneID: scene.id)],
                                           [.init(minute: 1440, sceneID: scene.id)], [.init(minute: 60, sceneID: UUID())]] {
            try fixture.store.saveSchedule(DailySchedule(enabled: true, rules: rules))
            #expect(fixture.store.loadSchedule(for: [scene]) == DailySchedule())
        }
    }

    @Test func existingFormatRoundTripsAndRemovalPersists() {
        let fixture = TestSettings()
        fixture.defaults.set(["display": "/existing.mp4"], forKey: "videos")
        fixture.defaults.set(["display": true], forKey: "fits")
        #expect(fixture.store.load().paths == ["display": "/existing.mp4"])
        #expect(fixture.store.load().fits == ["display": true])
        fixture.store.save(paths: [:], fits: ["display": false])
        let restored = SettingsStore(defaults: fixture.defaults)
        #expect(restored.load().paths.isEmpty)
        #expect(restored.load().fits == ["display": false])
    }

    @Test func scenesAreIndependentOfExistingSelections() throws {
        let fixture = TestSettings()
        fixture.store.save(paths: ["first": "/existing.mp4"], fits: ["first": true])
        #expect(fixture.store.loadScenes().isEmpty)
        let scene = WallpaperScene(id: UUID(), name: "工作", displays: ["first": .init(path: "/work.mp4", fit: false)])
        try fixture.store.saveScenes([scene])
        let restored = SettingsStore(defaults: fixture.defaults)
        #expect(restored.loadScenes() == [scene])
        fixture.defaults.set(Data("invalid".utf8), forKey: "wallpaperScenes")
        #expect(restored.loadScenes().isEmpty)
        try fixture.store.saveScenes([scene, scene])
        #expect(restored.loadScenes().isEmpty)
        #expect(restored.load().paths == ["first": "/existing.mp4"])
        #expect(restored.load().fits == ["first": true])
    }

    @Test func malformedOrMissingSettingsAreEmpty() {
        let fixture = TestSettings()
        #expect(fixture.store.load().paths.isEmpty)
        fixture.defaults.set("invalid", forKey: "videos")
        fixture.defaults.set(["display": "invalid"], forKey: "fits")
        #expect(fixture.store.load().paths.isEmpty)
        #expect(fixture.store.load().fits.isEmpty)
    }

    @Test func independentSuitesDoNotOverwriteEachOther() {
        let sentinel = TestSettings()
        let fixture = TestSettings()
        sentinel.store.save(paths: ["display": "/sentinel.mp4"], fits: [:])
        fixture.store.save(paths: ["display": "/test.mp4"], fits: [:])
        #expect(sentinel.store.load().paths == ["display": "/sentinel.mp4"])
    }

    @MainActor
    @Test func testSessionCanRestartWithoutTouchingSentinelAndCanBeCleaned() throws {
        let sentinel = TestSettings()
        sentinel.store.save(paths: ["display": "/sentinel.mp4"], fits: [:])
        let config = try TestLaunchConfiguration(bundleID: TestLaunchConfiguration.bundleID,
                                                environment: ["SCREENSYLPH_TEST_SESSION": UUID().uuidString])
        let defaults = UserDefaults(suiteName: config.suite)!
        defer { defaults.removePersistentDomain(forName: config.suite) }
        SettingsStore(defaults: defaults).save(paths: ["display": "/test.mp4"], fits: [:])
        let restarted = AppState(settings: SettingsStore(defaults: UserDefaults(suiteName: config.suite)!))
        #expect(restarted.paths["display"] == "/test.mp4")
        defaults.removePersistentDomain(forName: config.suite)
        #expect(SettingsStore(defaults: defaults).load().paths.isEmpty)
        #expect(sentinel.store.load().paths["display"] == "/sentinel.mp4")
    }

    @Test func testLaunchFailsClosed() throws {
        #expect(throws: TestLaunchConfiguration.ConfigurationError.self) {
            try TestLaunchConfiguration(bundleID: "local.timmy.mp4wallpaper", environment: [:])
        }
        #expect(throws: TestLaunchConfiguration.ConfigurationError.self) {
            try TestLaunchConfiguration(bundleID: TestLaunchConfiguration.bundleID,
                                        environment: ["SCREENSYLPH_TEST_SESSION": "invalid"])
        }
        #expect(throws: TestLaunchConfiguration.ConfigurationError.self) {
            try TestLaunchConfiguration(bundleID: "local.timmy.mp4wallpaper",
                                        environment: ["SCREENSYLPH_TEST_SESSION": UUID().uuidString])
        }
        #expect(throws: TestLaunchConfiguration.ConfigurationError.self) {
            try TestLaunchConfiguration(bundleID: TestLaunchConfiguration.bundleID, environment: [:])
        }
        let id = UUID()
        let config = try TestLaunchConfiguration(bundleID: TestLaunchConfiguration.bundleID,
                                                environment: ["SCREENSYLPH_TEST_SESSION": id.uuidString])
        #expect(config.suite == "ScreenSylphUITests.\(id.uuidString)")
    }
}
