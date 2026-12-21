import Foundation

struct WallpaperScene: Codable, Identifiable, Equatable {
    struct Selection: Codable, Equatable {
        let path: String
        let fit: Bool
    }
    let id: UUID
    let name: String
    let displays: [String: Selection]
}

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

    func loadScenes() -> [WallpaperScene] {
        guard let data = defaults.data(forKey: "wallpaperScenes"),
              let scenes = try? JSONDecoder().decode([WallpaperScene].self, from: data),
              Set(scenes.map(\.id)).count == scenes.count else { return [] }
        return scenes.filter { !$0.name.isEmpty && !$0.displays.isEmpty }
    }

    func saveScenes(_ scenes: [WallpaperScene]) throws {
        defaults.set(try JSONEncoder().encode(scenes), forKey: "wallpaperScenes")
    }
}
