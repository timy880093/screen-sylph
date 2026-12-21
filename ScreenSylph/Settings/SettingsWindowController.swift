import AppKit
import SwiftUI
import Observation
import UniformTypeIdentifiers

private final class SettingsWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(sender)
    }
}

@MainActor @Observable
final class SettingsWindowController: NSObject, NSWindowDelegate {
    let controller: WallpaperController
    let loginItem: LoginItem
    struct Display: Identifiable, Equatable {
        let id: String
        let name: String
        let aspectRatio: CGFloat
    }
    private(set) var screens: [Display] = []
    @ObservationIgnored private var window: NSWindow?

    init(controller: WallpaperController, loginItem: LoginItem) {
        self.controller = controller
        self.loginItem = loginItem
        super.init()
    }

    func screensChanged() {
        screens = NSScreen.screens.enumerated().map { index, screen in
            Display(id: displayKey(screen), name: "螢幕 \(index + 1) · \(screen.localizedName)",
                    aspectRatio: screen.frame.width / screen.frame.height)
        }
    }

    func close() { window?.performClose(nil) }

    func show() {
        screensChanged()
        if window == nil {
            let window = SettingsWindow(contentRect: NSRect(x: 0, y: 0, width: 640, height: 600),
                                  styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                  backing: .buffered, defer: false)
            window.title = "ScreenSylph 設定"
            window.contentMinSize = NSSize(width: 480, height: 360)
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.contentView = NSHostingView(rootView: SettingsView(settings: self))
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    // 使用者可能在系統設定改過登入項目，回到視窗時重讀
    func windowDidBecomeKey(_ notification: Notification) { loginItem.refresh() }

    func windowWillClose(_ notification: Notification) {
        // 移除內容讓縮圖 task 取消，重新開啟時再取得目前影片
        window?.contentView = nil
        window = nil
    }

    func applyScene(_ id: UUID) {
        Task { @MainActor in
            do { try await controller.applyScene(id) }
            catch {
                NSApp.activate(ignoringOtherApps: true)
                let alert = NSAlert()
                alert.messageText = "無法套用桌布情境"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    func chooseVideo(for key: String) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "選擇這台螢幕的 MP4 桌布"
        panel.allowedContentTypes = [.mpeg4Movie]
        panel.allowsMultipleSelection = true
        panel.message = "多選可依檔名輪播，每 15 分鐘換片，可在設定調整。結束 App 後僅保留目前影片。"
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, !panel.urls.isEmpty,
              NSScreen.screens.contains(where: { displayKey($0) == key }) else { return }
        let urls = panel.urls.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        Task { @MainActor in
            do {
                try await controller.selectVideos(urls, for: key)
            } catch {
                controller.state.errors[key] = error.localizedDescription
                let alert = NSAlert()
                alert.messageText = urls.count == 1 ? "無法使用這支影片" : "清單含無法播放的影片，已保留原設定"
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }
}
