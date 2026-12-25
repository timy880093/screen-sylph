import Darwin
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
                  config.hostname.caseInsensitiveCompare(Self.localHostName) == .orderedSame,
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
        let status = app.statusItems["ScreenSylph"]
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        status.click()
        let choose = app.menuItems["chooseVideo:"]
        XCTAssertTrue(choose.waitForExistence(timeout: 5))
        XCTAssertTrue(choose.isEnabled)
        XCTAssertFalse(app.menuItems["toggleFit:"].isEnabled)
        let remove = app.menuItems["clearVideo:"]
        XCTAssertFalse(remove.isEnabled)
        app.menuItems["結束 ScreenSylph"].click()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5))
    }

    func testSettingsKeyboardShortcuts() {
        let status = app.statusItems["ScreenSylph"]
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
        let status = app.statusItems["ScreenSylph"]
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

    // MARK: UI1 可行性：選單、原生選檔、有效與無效素材

    func testMenuListsDisplays() {
        openMenu()
        let header = app.menuItems.matching(NSPredicate(format: "title BEGINSWITH %@", "螢幕 1")).firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 5))
        XCTAssertTrue(chooseItem.exists)
        XCTAssertTrue(chooseItem.title.hasPrefix("選擇 MP4…"))
        app.typeKey(.escape, modifierFlags: [])
    }

    func testOpenPanelCancelKeepsEmptySettings() {
        let panel = openChoosePanel()
        panel.buttons["CancelButton"].click()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
        openMenu()
        XCTAssertTrue(chooseItem.waitForExistence(timeout: 5))
        XCTAssertTrue(chooseItem.title.hasPrefix("選擇 MP4…"))
        XCTAssertFalse(app.menuItems["clearVideo:"].isEnabled)
        app.typeKey(.escape, modifierFlags: [])
    }

    func testValidVideoSelectionSucceeds() async throws {
        let fixture = try MediaFixture()
        let valid = try fixture.named("valid-fixture.mp4", from: await fixture.video())
        try choose(valid)
        assertSelected("valid-fixture.mp4")
    }

    func testInvalidFileShowsErrorAndKeepsPreviousVideo() async throws {
        // 兩次原生選檔各約 30 秒：選單與面板每次互動 XCUITest 都等約 5 秒閒置，不是流程卡住
        executionTimeAllowance = 120
        let fixture = try MediaFixture()
        let valid = try fixture.named("valid-fixture.mp4", from: await fixture.video())
        let invalid = fixture.directory.appendingPathComponent("invalid-fixture.mp4")
        try Data("not an mp4".utf8).write(to: invalid)
        try choose(valid)
        assertSelected("valid-fixture.mp4")
        try choose(invalid)
        let message = app.staticTexts["無法使用這支影片"]
        XCTAssertTrue(message.waitForExistence(timeout: 10), app.debugDescription)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(message.waitForNonExistence(timeout: 5))
        assertSelected("valid-fixture.mp4")
    }

    private var status: XCUIElement { app.statusItems["ScreenSylph"] }
    private var chooseItem: XCUIElement { app.menuItems["chooseVideo:"] }

    private func openMenu() {
        XCTAssertTrue(status.waitForExistence(timeout: 5))
        status.click()
    }

    private func openChoosePanel() -> XCUIElement {
        openMenu()
        XCTAssertTrue(chooseItem.waitForExistence(timeout: 5))
        chooseItem.click()
        let panel = app.dialogs["open-panel"]
        XCTAssertTrue(panel.waitForExistence(timeout: 5), app.debugDescription)
        return panel
    }

    // 以「前往檔案夾」輸入完整路徑，不依賴面板目前位置或檔案列表順序
    private func choose(_ url: URL) throws {
        let panel = openChoosePanel()
        panel.typeKey("g", modifierFlags: [.command, .shift])
        let field = panel.textFields["PathTextField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), app.debugDescription)
        field.typeText(url.path)
        field.typeKey(.return, modifierFlags: [])
        let open = panel.buttons["OKButton"]
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: open)
        waitForExpectations(timeout: 5)
        open.click()
        XCTAssertTrue(panel.waitForNonExistence(timeout: 5))
    }

    // 選單的選片項目標題含副標題：成功後為「更換影片…」並列出固定檔名，移除項目可用
    private func assertSelected(_ name: String) {
        openMenu()
        let predicate = NSPredicate(format: "title BEGINSWITH %@ AND title CONTAINS %@", "更換影片…", name)
        expectation(for: predicate, evaluatedWith: chooseItem)
        waitForExpectations(timeout: 10)
        XCTAssertTrue(app.menuItems["clearVideo:"].isEnabled)
        app.typeKey(.escape, modifierFlags: [])
    }

    // ProcessInfo.hostName 會做網路反查，客體內實測卡約 35 秒並吃掉測試時限；gethostname 與 /bin/hostname 同源。主機名稱不分大小寫
    private static var localHostName: String {
        var buffer = [CChar](repeating: 0, count: 256)
        gethostname(&buffer, buffer.count)
        return String(cString: buffer)
    }

    private struct Environment: Decodable { let kind: String; let hostname: String }
    private enum EnvironmentError: Error { case notIsolated }
}
