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

    func item(_ title: String, _ action: Selector, key: String? = nil) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: "")
        result.target = self
        result.representedObject = key
        return result
    }

    // 不放純顯示列：螢幕名稱用系統分組標題，目前影片、檢查中與錯誤併入選片項目的副標題
    // 在 menuWillOpen 重建項目會讓 VoiceOver 讀不到選單內容
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        for (index, screen) in NSScreen.screens.enumerated() {
            let key = displayKey(screen)
            let path = controller.state.paths[key]
            let checking = controller.state.pending[key] != nil
            menu.addItem(.sectionHeader(title: "螢幕 \(index + 1) · \(screen.localizedName)"))
            let choose = item(path == nil ? "選擇 MP4…" : "更換影片…", #selector(chooseVideo(_:)), key: key)
            choose.subtitle = [
                checking ? "正在檢查影片…" : "目前：\(path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "尚未設定")",
                controller.state.sourceStatus[key]?.message,
                controller.state.errors[key],
            ].compactMap { $0 }.joined(separator: "\n")
            choose.toolTip = path
            choose.isEnabled = !checking
            menu.addItem(choose)
            let fit = item("完整顯示（不裁切）", #selector(toggleFit(_:)), key: key)
            fit.state = controller.state.fits[key] == true ? .on : .off
            fit.isEnabled = path != nil && !(checking && controller.state.applyingScene != nil)
            menu.addItem(fit)
            let clear = item("移除動態桌布", #selector(clearVideo(_:)), key: key)
            clear.isEnabled = path != nil && !checking
            menu.addItem(clear)
            menu.addItem(.separator())
        }
        if !controller.state.scenes.isEmpty {
            let scenes = NSMenu()
            for scene in controller.state.scenes {
                scenes.addItem(item(scene.name, #selector(applyScene(_:)), key: scene.id.uuidString))
            }
            let entry = NSMenuItem(title: "套用桌布情境", action: nil, keyEquivalent: "")
            entry.submenu = scenes
            entry.isEnabled = controller.state.pending.isEmpty && controller.state.applyingScene == nil
            menu.addItem(entry)
        }
        menu.addItem(item(controller.state.paused ? "繼續全部播放" : "暫停全部播放", #selector(togglePause)))
        let settings = item("設定…", #selector(openSettings))
        settings.keyEquivalent = ","
        menu.addItem(settings)
        menu.addItem(.separator())
        let quit = item("結束 ScreenSylph", #selector(quit))
        quit.keyEquivalent = "q"
        menu.addItem(quit)
        menu.autoenablesItems = false
    }

    @objc func chooseVideo(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        settingsWindow.chooseVideo(for: key)
    }

    @objc func applyScene(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? String, let id = UUID(uuidString: value) else { return }
        settingsWindow.applyScene(id)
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
