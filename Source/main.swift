import AppKit
import AVFoundation
import UniformTypeIdentifiers

func displayKey(_ screen: NSScreen) -> String {
    let id = (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as! NSNumber).uint32Value
    if let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() {
        return CFUUIDCreateString(nil, uuid) as String
    }
    return String(id)
}

final class VideoView: NSView {
    let video = AVPlayerLayer()
    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.addSublayer(video)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        video.frame = bounds
        CATransaction.commit()
    }
}

final class Wallpaper {
    let window: NSWindow
    let player = AVQueuePlayer()
    let view: VideoView
    var looper: AVPlayerLooper?
    init(screen: NSScreen, url: URL, fit: Bool) {
        window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.backgroundColor = .black
        view = VideoView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.video.player = player
        view.video.videoGravity = fit ? .resizeAspect : .resizeAspectFill
        window.contentView = view
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        window.orderBack(nil)
    }
    func stop() {
        player.pause()
        looper?.disableLooping()
        player.removeAllItems()
        window.orderOut(nil)
        window.close()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    var status: NSStatusItem!
    var wallpapers: [String: Wallpaper] = [:]
    var paths = UserDefaults.standard.dictionary(forKey: "videos") as? [String: String] ?? [:]
    var fits = UserDefaults.standard.dictionary(forKey: "fits") as? [String: Bool] ?? [:]
    var errors: [String: String] = [:]
    var pending = Set<String>()
    var paused = false
    var sleeping = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        status.button?.image = NSImage(systemSymbolName: "play.rectangle.on.rectangle", accessibilityDescription: "ScreenSylph")
        status.button?.toolTip = "ScreenSylph"
        let menu = NSMenu()
        menu.delegate = self
        status.menu = menu
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let nc = NSWorkspace.shared.notificationCenter
        nc.addObserver(self, selector: #selector(sleepNow), name: NSWorkspace.screensDidSleepNotification, object: nil)
        nc.addObserver(self, selector: #selector(wakeNow), name: NSWorkspace.screensDidWakeNotification, object: nil)
        screensChanged()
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
        menu.addItem(.separator())
        for (index, screen) in NSScreen.screens.enumerated() {
            let key = displayKey(screen)
            menu.addItem(item("螢幕 \(index + 1) · \(screen.localizedName)"))
            let path = paths[key]
            let name = path.map { URL(fileURLWithPath: $0).lastPathComponent } ?? "尚未設定"
            let label = item(pending.contains(key) ? "正在檢查影片…" : "目前：\(name)")
            label.toolTip = path
            menu.addItem(label)
            if let error = errors[key] { menu.addItem(item(error)) }
            let choose = item("選擇 MP4…", #selector(chooseVideo(_:)), key: key)
            choose.isEnabled = !pending.contains(key)
            menu.addItem(choose)
            let fit = item("完整顯示（取消勾選為填滿）", #selector(toggleFit(_:)), key: key)
            fit.state = fits[key] == true ? .on : .off
            menu.addItem(fit)
            let clear = item("移除動態桌布", #selector(clearVideo(_:)), key: key)
            clear.isEnabled = path != nil && !pending.contains(key)
            menu.addItem(clear)
            menu.addItem(.separator())
        }
        menu.addItem(item(paused ? "繼續全部播放" : "暫停全部播放", #selector(togglePause)))
        menu.addItem(item("結束 ScreenSylph", #selector(quit)))
        menu.autoenablesItems = false
    }

    @objc func chooseVideo(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "選擇這台螢幕的 MP4 桌布"
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        pending.insert(key)
        Task { @MainActor in
            defer { pending.remove(key) }
            do {
                let asset = AVURLAsset(url: url)
                let playable = try await asset.load(.isPlayable)
                let tracks = try await asset.loadTracks(withMediaType: .video)
                let duration = try await asset.load(.duration)
                guard playable, !tracks.isEmpty, duration.seconds.isFinite, duration.seconds > 0 else {
                    throw NSError(domain: "ScreenSylph", code: 1, userInfo: [NSLocalizedDescriptionKey: "這個檔案沒有可播放的影片內容"])
                }
                paths[key] = url.path
                errors[key] = nil
                save()
                rebuild(key)
            } catch {
                let alert = NSAlert()
                alert.messageText = "無法使用這支影片"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    func save() {
        UserDefaults.standard.set(paths, forKey: "videos")
        UserDefaults.standard.set(fits, forKey: "fits")
    }
    func rebuild(_ key: String) {
        wallpapers.removeValue(forKey: key)?.stop()
        guard let path = paths[key], let screen = NSScreen.screens.first(where: { displayKey($0) == key }) else { return }
        guard FileManager.default.isReadableFile(atPath: path) else {
            errors[key] = "找不到影片，請重新選擇 MP4"
            return
        }
        errors[key] = nil
        let wallpaper = Wallpaper(screen: screen, url: URL(fileURLWithPath: path), fit: fits[key] == true)
        wallpapers[key] = wallpaper
        if !paused && !sleeping { wallpaper.player.play() }
    }
    @objc func screensChanged() {
        let connected = Set(NSScreen.screens.map(displayKey))
        for key in Array(wallpapers.keys) where !connected.contains(key) {
            wallpapers.removeValue(forKey: key)?.stop()
        }
        for screen in NSScreen.screens {
            let key = displayKey(screen)
            if let wallpaper = wallpapers[key] {
                wallpaper.window.setFrame(screen.frame, display: true)
            } else { rebuild(key) }
        }
    }
    @objc func toggleFit(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        fits[key] = !(fits[key] ?? false)
        save()
        wallpapers[key]?.view.video.videoGravity = fits[key] == true ? .resizeAspect : .resizeAspectFill
    }
    @objc func clearVideo(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        paths[key] = nil
        errors[key] = nil
        wallpapers.removeValue(forKey: key)?.stop()
        save()
    }
    func updatePlayback() {
        for wallpaper in wallpapers.values {
            if paused || sleeping { wallpaper.player.pause() } else { wallpaper.player.play() }
        }
    }
    @objc func togglePause() { paused.toggle(); updatePlayback() }
    @objc func sleepNow() { sleeping = true; updatePlayback() }
    @objc func wakeNow() { sleeping = false; updatePlayback() }
    @objc func quit() { NSApp.terminate(nil) }
    func applicationWillTerminate(_ notification: Notification) {
        for wallpaper in wallpapers.values { wallpaper.stop() }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = AppDelegate()
app.delegate = delegate
app.run()
