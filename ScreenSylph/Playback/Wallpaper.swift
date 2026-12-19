import AppKit
import AVFoundation

@MainActor
final class Wallpaper {
    let window: NSWindow?
    let player = AVQueuePlayer()
    let view: VideoView
    var looper: AVPlayerLooper?
    var hasFailed: Bool {
        player.status == .failed || player.currentItem?.status == .failed || looper?.status == .failed
    }

    init(frame: NSRect, url: URL, fit: Bool, createsWindow: Bool) {
        view = VideoView(frame: NSRect(origin: .zero, size: frame.size))
        view.video.player = player
        view.video.videoGravity = fit ? .resizeAspect : .resizeAspectFill
        player.isMuted = true
        looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
        if createsWindow {
            let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
            window.ignoresMouseEvents = true
            window.hasShadow = false
            window.backgroundColor = .black
            window.contentView = view
            self.window = window
            window.orderBack(nil)
        } else {
            window = nil
        }
    }
    func stop() {
        player.pause()
        looper?.disableLooping()
        player.removeAllItems()
        window?.orderOut(nil)
        window?.close()
    }
}
