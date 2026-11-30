import XCTest

final class MenuBarUITests: XCTestCase {
    private var app: XCUIApplication!
    private var suite: String!
    private var guiAccess: GUIExclusiveAccess?

    override func setUpWithError() throws {
        continueAfterFailure = false
        // 標記只能由環境建置者在客體／專用 Mac 建立；測試不替使用者開啟權限或建立標記
        let marker = URL(fileURLWithPath: "/Users/Shared/ScreenSylphUITestEnvironment.json")
        let data = try Data(contentsOf: marker)
        let config = try JSONDecoder().decode(Environment.self, from: data)
        guard ["macos-vm", "dedicated-mac"].contains(config.kind),
              config.hostname == ProcessInfo.processInfo.hostName,
              ProcessInfo.processInfo.environment["SCREENSYLPH_UI_TESTS"] == "1" else {
            throw EnvironmentError.notIsolated
        }
        guiAccess = try GUIExclusiveAccess()
        let session = UUID().uuidString
        suite = "ScreenSylphUITests.\(session)"
        app = XCUIApplication(bundleIdentifier: "local.timmy.mp4wallpaper.tests.app")
        app.launchEnvironment["SCREENSYLPH_TEST_SESSION"] = session
        app.launch()
    }

    override func tearDownWithError() throws {
        app?.terminate()
        if let suite { UserDefaults.standard.removePersistentDomain(forName: suite) }
        guiAccess = nil
    }

    func testEmptyMenuAndQuit() {
        let status = app.menuBars.menuBarItems["ScreenSylph"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        status.click()
        let empty = app.menuItems["目前：尚未設定"].firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        let remove = app.menuItems["移除動態桌布"].firstMatch
        XCTAssertFalse(remove.isEnabled)
        app.menuItems["結束 ScreenSylph"].click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    private struct Environment: Decodable { let kind: String; let hostname: String }
    private enum EnvironmentError: Error { case notIsolated }
}
