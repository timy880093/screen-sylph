import AppKit

#if SCREEN_SYLPH_TESTING && !DEBUG
#error("測試 App 僅支援 Debug，不得建置為 Release")
#endif

#if DEBUG && SCREEN_SYLPH_TESTING
let configuration = try TestLaunchConfiguration(bundleID: Bundle.main.bundleIdentifier,
                                              environment: ProcessInfo.processInfo.environment)
#endif

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
#if DEBUG && SCREEN_SYLPH_TESTING
    let delegate = AppDelegate(settings: SettingsStore(defaults: UserDefaults(suiteName: configuration.suite)!))
#else
    let delegate = AppDelegate()
#endif
    app.delegate = delegate
    app.run()
}
