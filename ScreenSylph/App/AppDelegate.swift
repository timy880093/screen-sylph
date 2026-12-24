import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let controller: WallpaperController
    private var menuBar: MenuBarController?
    private var settingsWindow: SettingsWindowController?
    private let loginItem: LoginItem

    init(settings: SettingsStore = SettingsStore(), loginItem: LoginItem) {
        self.loginItem = loginItem
        let pauseWhenOccluded = ProcessInfo.processInfo.arguments.contains("--enable-wallpaper-occlusion-pausing")
        controller = WallpaperController(settings: settings, pausesOccludedWallpapers: pauseWhenOccluded)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let settingsWindow = SettingsWindowController(controller: controller, loginItem: loginItem)
        self.settingsWindow = settingsWindow
        menuBar = MenuBarController(controller: controller, settingsWindow: settingsWindow)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(sleepNow), name: NSWorkspace.screensDidSleepNotification, object: nil)
        nc.addObserver(self, selector: #selector(wakeNow), name: NSWorkspace.screensDidWakeNotification, object: nil)
        nc.addObserver(self, selector: #selector(volumeMounted), name: NSWorkspace.didMountNotification, object: nil)
        for name in [NSNotification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(clockChanged), name: name, object: nil)
        }
        screensChanged()
    }

    @objc nonisolated func clockChanged() {
        Task { @MainActor [weak self] in self?.controller.refreshSchedule() }
    }

    @objc func screensChanged() {
        controller.screensChanged()
        settingsWindow?.screensChanged()
    }
    @objc func sleepNow() { controller.sleepNow() }
    @objc func wakeNow() { controller.wakeNow() }
    @objc nonisolated func volumeMounted() {
        Task { @MainActor [weak self] in self?.controller.sourcesChanged() }
    }

    func applicationWillTerminate(_ notification: Notification) {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        controller.stop()
    }
}
