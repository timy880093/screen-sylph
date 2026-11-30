import Foundation

final class TestSettings {
    let name = "ScreenSylphTests.\(UUID().uuidString)"
    let defaults: UserDefaults
    let store: SettingsStore

    init() {
        defaults = UserDefaults(suiteName: name)!
        store = SettingsStore(defaults: defaults)
    }

    deinit { defaults.removePersistentDomain(forName: name) }
}
