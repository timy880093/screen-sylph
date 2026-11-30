import Foundation

// 僅測試 target 編入此檔；缺少隔離識別時不可回退正式設定
struct TestLaunchConfiguration {
    static let bundleID = "local.timmy.mp4wallpaper.tests.app"
    let suite: String

    init(bundleID: String?, environment: [String: String]) throws {
        guard bundleID == Self.bundleID,
              let session = environment["SCREENSYLPH_TEST_SESSION"],
              let id = UUID(uuidString: session) else {
            throw ConfigurationError.invalidIsolation
        }
        suite = "ScreenSylphUITests.\(id.uuidString)"
    }

    enum ConfigurationError: Error { case invalidIsolation }
}
