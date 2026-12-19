import AppKit
import AVFoundation

@MainActor
final class Wallpaper {
    enum Occlusion {
        case unknown
        case visible
        case occluded
    }

    let window: NSWindow?
    let player = AVQueuePlayer()
    let view: VideoView
    var looper: AVPlayerLooper?
    private(set) var occlusion: Occlusion = .unknown
    private var occlusionObserver: NSObjectProtocol?
    private var occlusionChanged: ((Wallpaper) -> Void)?
    private var playbackRequested = false
    var hasFailed: Bool {
        player.status == .failed || player.currentItem?.status == .failed || looper?.status == .failed
    }

    init(frame: NSRect, url: URL, fit: Bool, createsWindow: Bool = true) {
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
        } else {
            window = nil
        }
    }

    func show() {
        window?.orderBack(nil)
        refreshOcclusion()
    }

    func observeOcclusion(onChange: @escaping (Wallpaper) -> Void) {
        occlusionChanged = onChange
        guard let window else { return }
        occlusionObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.occlusionObserver != nil else { return }
                self.refreshOcclusion()
            }
        }
    }

    func refreshOcclusion() {
        guard occlusionObserver != nil, let window else { return }
        guard window.isVisible, window.screen != nil else {
            setOcclusion(.unknown)
            return
        }
        let state = window.occlusionState
        if state.contains(.visible) {
            setOcclusion(.visible)
        } else if state.isEmpty {
            setOcclusion(.occluded)
        } else {
            setOcclusion(.unknown)
        }
    }

    func setOcclusion(_ value: Occlusion) {
        guard occlusion != value else { return }
        occlusion = value
        occlusionChanged?(self)
    }

    func setPlaying(_ play: Bool) {
        guard playbackRequested != play else { return }
        playbackRequested = play
        if play { player.play() } else { player.pause() }
    }

    func stop() {
        if let occlusionObserver { NotificationCenter.default.removeObserver(occlusionObserver) }
        occlusionObserver = nil
        occlusionChanged = nil
        setPlaying(false)
        looper?.disableLooping()
        player.removeAllItems()
        window?.orderOut(nil)
        window?.close()
    }
}
