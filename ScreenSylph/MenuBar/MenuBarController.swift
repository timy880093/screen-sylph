import AppKit

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let controller: WallpaperController
    private let settingsWindow: SettingsWindowController
    private var status: NSStatusItem!

    init(controller: WallpaperController, settingsWindow: SettingsWindowController) {
        self.controller = controller
        self.settingsWindow = settingsWindow
        super.init()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(named: "MenuBarTemplate")
            ?? NSImage(systemSymbolName: "play.rectangle.on.rectangle", accessibilityDescription: "ScreenSylph")
        image?.size = NSSize(width: 22, height: 22)
        image?.isTemplate = true
        image?.accessibilityDescription = "ScreenSylph"
        status.button?.image = image
        status.button?.toolTip = "ScreenSylph"
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
    }

    func item(_ title: String, _ action: Selector? = nil, key: String? = nil) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: "")
        result.target = self
        result.representedObject = key
        return result
    }

    func menuWillOpen(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(item("ScreenSylph"))
        let settings = item("設定…", #selector(openSettings))
        settings.keyEquivalent = ","
        menu.addItem(settings)
        menu.addItem(.separator())
        for (index, screen) in NSScreen.screens.enumerated() {
            let key = displayKey(screen)
            menu.addItem(item("螢幕 \(index + 1) · \(screen.localizedName)"))
            let path = controller.state.paths[key]
            let name = path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "尚未設定"
            let label = item(controller.state.pending[key] != nil ? "正在檢查影片…" : "目前：\(name)")
            label.toolTip = path
            menu.addItem(label)
            if let error = controller.state.errors[key] { menu.addItem(item(error)) }
            let choose = item("選擇 MP4…", #selector(chooseVideo(_:)), key: key)
            choose.isEnabled = controller.state.pending[key] == nil
            menu.addItem(choose)
            let fit = item("完整顯示（取消勾選為填滿）", #selector(toggleFit(_:)), key: key)
            fit.state = controller.state.fits[key] == true ? .on : .off
            menu.addItem(fit)
            let clear = item("移除動態桌布", #selector(clearVideo(_:)), key: key)
            clear.isEnabled = path != nil && controller.state.pending[key] == nil
            menu.addItem(clear)
            menu.addItem(.separator())
        }
        menu.addItem(item(controller.state.paused ? "繼續全部播放" : "暫停全部播放", #selector(togglePause)))
        menu.addItem(item("結束 ScreenSylph", #selector(quit)))
        menu.autoenablesItems = false
    }

    @objc func chooseVideo(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        settingsWindow.chooseVideo(for: key)
    }

    @objc func openSettings() { settingsWindow.show() }

    @objc func toggleFit(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        controller.toggleFit(key)
    }

    @objc func clearVideo(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        controller.clearVideo(key)
    }

    @objc func togglePause() { controller.togglePause() }
    @objc func quit() { NSApp.terminate(nil) }
}
