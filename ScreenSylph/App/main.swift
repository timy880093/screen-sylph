import AppKit
import ServiceManagement

#if SCREEN_SYLPH_TESTING && !DEBUG
#error("測試 App 僅支援 Debug，不得建置為 Release")
#endif

#if DEBUG && SCREEN_SYLPH_TESTING
let configuration = try TestLaunchConfiguration(bundleID: Bundle.main.bundleIdentifier,
                                          environment: ProcessInfo.processInfo.environment)
#endif

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
#if DEBUG && SCREEN_SYLPH_TESTING
// 測試 App 只在記憶體模擬登入項目，不寫入系統
var testLoginStatus = SMAppService.Status.notRegistered
let delegate = AppDelegate(settings: SettingsStore(defaults: UserDefaults(suiteName: configuration.suite)!),
                           loginItem: LoginItem(status: { testLoginStatus },
                                                register: { testLoginStatus = .enabled },
                                                unregister: { testLoginStatus = .notRegistered }))
#else
let delegate = AppDelegate(loginItem: .system())
#endif
app.delegate = delegate
app.run()
