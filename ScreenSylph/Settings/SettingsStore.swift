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

struct DailySchedule: Codable, Equatable {
    struct Rule: Codable, Identifiable, Equatable {
        let minute: Int
        let sceneID: UUID
        var id: Int { minute }
        var time: String { String(format: "%02d:%02d", minute / 60, minute % 60) }
    }

    struct Change: Equatable {
        let date: Date
        let rule: Rule
    }

    var enabled = false
    var rules: [Rule] = []

    func isValid(for scenes: [WallpaperScene]) -> Bool {
        let ids = Set(scenes.map(\.id))
        return (!enabled || !rules.isEmpty) && Set(rules.map(\.minute)).count == rules.count &&
            rules.allSatisfy { (0..<1440).contains($0.minute) && ids.contains($0.sceneID) }
    }

    func changes(at now: Date, calendar: Calendar) -> (current: Change, next: Change)? {
        guard enabled, !rules.isEmpty else { return nil }
        var current: Change?
        var next: Change?
        // 以當地日曆處理跨日及夏令時間。跳過的分鐘順延，重複的分鐘只取第一次
        for offset in -1...1 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) else { continue }
            for rule in rules {
                guard let date = calendar.date(bySettingHour: rule.minute / 60, minute: rule.minute % 60,
                                               second: 0, of: day, matchingPolicy: .nextTime,
                                               repeatedTimePolicy: .first) else { continue }
                let change = Change(date: date, rule: rule)
                if date <= now {
                    if date >= (current?.date ?? .distantPast) { current = change }
                } else if date <= (next?.date ?? .distantFuture) {
                    next = change
                }
            }
        }
        guard let current, let next else { return nil }
        return (current, next)
    }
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

    func loadSchedule(for scenes: [WallpaperScene]) -> DailySchedule {
        guard let data = defaults.data(forKey: "dailySchedule"),
              var schedule = try? JSONDecoder().decode(DailySchedule.self, from: data),
              schedule.isValid(for: scenes) else { return DailySchedule() }
        schedule.rules.sort { $0.minute < $1.minute }
        return schedule
    }

    func saveSchedule(_ schedule: DailySchedule) throws {
        defaults.set(try JSONEncoder().encode(schedule), forKey: "dailySchedule")
    }
}
