import AppKit
import AVFoundation

@MainActor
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
