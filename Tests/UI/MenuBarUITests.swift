import XCTest

@MainActor
final class MenuBarUITests: XCTestCase {
    private var app: XCUIApplication!
    private var suite: String!
    private var guiAccess: GUIExclusiveAccess?
    private var didLaunch = false

    override func setUp() async throws {
        try await MainActor.run {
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
            didLaunch = true
        }
    }

    override func tearDown() async throws {
        await MainActor.run {
            defer {
                app?.terminate()
                if let suite { UserDefaults.standard.removePersistentDomain(forName: suite) }
                guiAccess = nil
            }
            guard (testRun?.totalFailureCount ?? 0) > 0 else { return }
            let bundle = Bundle(for: Self.self)
            let environment = XCTAttachment(string: """
                macOS: \(ProcessInfo.processInfo.operatingSystemVersionString)
                測試建置 Xcode: \(bundle.object(forInfoDictionaryKey: "DTXcode") as? String ?? "不可取得")
                測試建置 Xcode build: \(bundle.object(forInfoDictionaryKey: "DTXcodeBuild") as? String ?? "不可取得")
                XCTest: \(Bundle(for: XCTestCase.self).object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "不可取得")
                測試 App launch 已返回: \(didLaunch)
                """)
            environment.name = "UI 失敗環境"
            environment.lifetime = .keepAlways
            add(environment)
            // 不對未啟動或已退出的 App 解析 AX，也不另建其他 App 查詢
            guard didLaunch, let app,
                  app.state == .runningBackground || app.state == .runningForeground else { return }
            let hierarchy = XCTAttachment(string: app.debugDescription)
            hierarchy.name = "測試 App AX"
            hierarchy.lifetime = .keepAlways
            add(hierarchy)
        }
    }

    func testEmptyMenuAndQuit() {
        let status = app.menuBars.menuBarItems["ScreenSylph"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        status.click()
        let choose = app.menuItems["選擇 MP4…"].firstMatch
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        XCTAssertTrue(choose.isEnabled)
        XCTAssertFalse(app.menuItems["完整顯示（不裁切）"].firstMatch.isEnabled)
        let remove = app.menuItems["移除動態桌布"].firstMatch
        XCTAssertFalse(remove.isEnabled)
        app.menuItems["結束 ScreenSylph"].click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    func testSettingsKeyboardShortcuts() {
        let status = app.menuBars.menuBarItems["ScreenSylph"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        let window = app.windows["ScreenSylph 設定"]
        let pause = window.buttons["settings.pause"]
        for closeWithEscape in [false, true] {
            status.click()
            app.menuItems["設定…"].click()
            XCTAssertTrue(pause.waitForExistence(timeout: 5))
            window.typeKey("p", modifierFlags: .command)
            let label = closeWithEscape ? "暫停全部播放" : "繼續全部播放"
            expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: pause)
            waitForExpectations(timeout: 5)
            if closeWithEscape {
                window.typeKey(.escape, modifierFlags: [])
            } else {
                window.typeKey("w", modifierFlags: .command)
            }
            XCTAssertTrue(window.waitForNonExistence(timeout: 5))
        }
    }

    func testSettingsWindowAndSharedPauseState() {
        let status = app.menuBars.menuBarItems["ScreenSylph"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        status.click()
        app.menuItems["設定…"].click()
        let window = app.windows["ScreenSylph 設定"]
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        XCTAssertTrue(window.staticTexts["尚未設定影片"].firstMatch.exists)
        let pause = window.buttons["settings.pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 5))
        pause.click()
        XCTAssertEqual(pause.label, "繼續全部播放")
        status.click()
        XCTAssertTrue(app.menuItems["繼續全部播放"].exists)
        app.menuItems["設定…"].click()
        XCTAssertEqual(app.windows.matching(identifier: "ScreenSylph 設定").count, 1)
        window.buttons[XCUIIdentifierCloseWindow].click()
        status.click()
        app.menuItems["設定…"].click()
        XCTAssertTrue(window.waitForExistence(timeout: 5))
        XCTAssertEqual(window.buttons["settings.pause"].label, "繼續全部播放")
        status.click()
        app.menuItems["繼續全部播放"].click()
        let resumed = NSPredicate(format: "label == %@", "暫停全部播放")
        expectation(for: resumed, evaluatedWith: window.buttons["settings.pause"])
        waitForExpectations(timeout: 5)
        status.click()
        XCTAssertTrue(app.menuItems["暫停全部播放"].exists)
    }

    private struct Environment: Decodable { let kind: String; let hostname: String }
    private enum EnvironmentError: Error { case notIsolated }
}
