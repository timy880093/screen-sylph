import Foundation

final class SettingsStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load() -> (paths: [String: String], fits: [String: Bool]) {
        (defaults.dictionary(forKey: "videos") as? [String: String] ?? [:],
         defaults.dictionary(forKey: "fits") as? [String: Bool] ?? [:])
    }

    func save(paths: [String: String], fits: [String: Bool]) {
        defaults.set(paths, forKey: "videos")
        defaults.set(fits, forKey: "fits")
    }
}
