import Foundation
import Testing

struct SettingsStoreTests {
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
