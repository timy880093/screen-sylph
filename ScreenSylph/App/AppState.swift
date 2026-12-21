import Foundation
import Observation

@MainActor
@Observable
final class AppState {
    enum SourceStatus {
        case waiting
        case stillMissing
        case checking
        case failed

        var message: String {
            switch self {
            case .waiting: "等待原本的影片來源"
            case .stillMissing: "仍無法讀取原影片，請確認檔案位置或重新選擇 MP4"
            case .checking: "正在檢查原影片…"
            case .failed: "原影片無法播放，請修復後重試或重新選擇 MP4"
            }
        }
    }

    struct Playlist {
        let urls: [URL]
        static let intervals = [1, 5, 15, 30, 60]
        var minutes = 15
        var unavailable = false
    }

    var schedule: DailySchedule
    var nextChange: DailySchedule.Change?
    var scheduleError: String?
    var scenes: [WallpaperScene]
    var applyingScene: UUID?
    var playlists: [String: Playlist] = [:]
    var paths: [String: String]
    var fits: [String: Bool]
    var errors: [String: String] = [:]
    var sourceStatus: [String: SourceStatus] = [:]
    private(set) var pending: [String: UUID] = [:]
    private(set) var previewRevisions: [String: UUID] = [:]
    var paused = false
    var sleeping = false
    var shouldPlay: Bool { !paused && !sleeping }

    init(settings: SettingsStore) {
        (paths, fits) = settings.load()
        let saved = settings.loadScenes()
        scenes = saved
        schedule = settings.loadSchedule(for: saved)
    }

    func beginSelection(for key: String) -> UUID {
        let token = UUID()
        pending[key] = token
        return token
    }

    func finishSelection(for key: String, token: UUID) {
        if pending[key] == token { pending[key] = nil }
    }

    func invalidateSelection(for key: String) {
        pending[key] = nil
    }

    func acceptSelection(path: String, for key: String, token: UUID) -> Bool {
        guard pending[key] == token else { return false }
        paths[key] = path
        // 相同路徑重新選片也可能已更換內容，只有接受成功結果才刷新預覽
        previewRevisions[key] = token
        errors[key] = nil
        return true
    }

    func sourceRecovered(for key: String) {
        sourceStatus[key] = nil
        previewRevisions[key] = UUID()
    }
}
