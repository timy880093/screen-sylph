import Foundation
import Observation

@Observable
final class AppState {
    var paths: [String: String]
    var fits: [String: Bool]
    var errors: [String: String] = [:]
    private(set) var pending: [String: UUID] = [:]
    var paused = false
    var sleeping = false
    var shouldPlay: Bool { !paused && !sleeping }

    init(settings: SettingsStore) {
        (paths, fits) = settings.load()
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
        errors[key] = nil
        return true
    }
}
