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

    // MARK: UI2 關鍵使用者流程
    // 每個原生選檔約 25–30 秒，流程各自合併成少數有意義的案例；每步以 step 命名，失敗時可在 xcresult 看出步驟

    func testReplacingVideoUpdatesSettingsAndPreviewThenRemoves() async throws {
        executionTimeAllowance = 120
        let fixture = try MediaFixture()
        let first = try await coloredVideo(fixture, "first.mp4", Tone.red.rgb)
        let second = try await coloredVideo(fixture, "second.mp4", Tone.blue.rgb)
        try step("選第一支，設定顯示檔名、預覽與桌布視窗") {
            try choose(first)
            openSettings()
            expectFileName("first.mp4")
            waitForPreview(.red)
            waitForWallpaperWindows(1)
        }
        try step("換成第二支，檔名與預覽跟著換，桌布視窗仍只有一個") {
            try choose(second)
            expectFileName("second.mp4")
            XCTAssertFalse(settingsWindow.staticTexts["first.mp4"].exists)
            waitForPreview(.blue)
            waitForWallpaperWindows(1)
        }
        try step("由設定移除，設定、選單與桌布視窗都回到空白") {
            removeButton.click()
            XCTAssertTrue(settingsWindow.staticTexts["尚未設定影片"].firstMatch.waitForExistence(timeout: 5))
            waitForWallpaperWindows(0)
            openMenu()
            XCTAssertTrue(chooseItem.title.hasPrefix("選擇 MP4…"), chooseItem.title)
            XCTAssertFalse(app.menuItems["clearVideo:"].isEnabled)
            XCTAssertFalse(app.menuItems["toggleFit:"].isEnabled)
            app.typeKey(.escape, modifierFlags: [])
        }
    }

    func testFitToggleSyncsMenuSettingsPreviewAndWallpaper() async throws {
        executionTimeAllowance = 120
        let fixture = try MediaFixture()
        // 桌布用洋紅：原桌面幾乎沒有這個顏色，以前後比例判斷實際畫面；影片 1:2，螢幕寬於它，完整顯示會左右留黑
        let clip = try await coloredVideo(fixture, "fit.mp4", Tone.magenta.rgb)
        let baseline = wallpaperFraction(.magenta)
        XCTAssertLessThan(baseline, 0.02, "選片前桌面不應已有洋紅色")
        try choose(clip)
        openSettings()
        var fill = 0.0
        try step("預設填滿：預覽與桌布左右邊緣都有畫面") {
            waitForPreview(.magenta, atX: 0.05)
            expectPreviewFrameMatchesScreen()
            waitUntil("填滿時桌布出現洋紅色", observed: { "底線 \(baseline) 填滿 \(fill)" }) { fill = wallpaperFraction(.magenta); return fill > baseline + 0.03 }
            XCTAssertEqual(fitToggle.value as? Int, 0)
        }
        var fit = 0.0
        try step("由選單切成完整顯示：設定開關、預覽與桌布同步留黑") {
            openMenu()
            app.menuItems["toggleFit:"].click()
            waitUntil("設定開關變成開啟") { fitToggle.value as? Int == 1 }
            waitForPreview(.black, atX: 0.05)
            waitForPreview(.magenta, atX: 0.5)
            expectPreviewFrameMatchesScreen()
            waitUntil("完整顯示時桌布的洋紅比例降到填滿的一半以下", observed: { "底線 \(baseline) 填滿 \(fill) 完整 \(fit)" }) { fit = wallpaperFraction(.magenta); return fit < fill * 0.5 }
        }
        try step("由設定關回填滿：預覽與桌布恢復") {
            fitToggle.click()
            waitUntil("設定開關變成關閉") { fitToggle.value as? Int == 0 }
            waitForPreview(.magenta, atX: 0.05)
            waitUntil("桌布洋紅比例恢復", observed: { "底線 \(baseline) 填滿 \(fill) 完整 \(fit)" }) { wallpaperFraction(.magenta) > (fill + fit) / 2 }
        }
    }

    func testPauseResumeSyncsMenuAndSettingsThenRemovesFromSettings() async throws {
        executionTimeAllowance = 120
        let fixture = try MediaFixture()
        let clip = try await coloredVideo(fixture, "pause.mp4", Tone.green.rgb)
        try choose(clip)
        openSettings()
        waitForWallpaperWindows(1)
        try step("選單暫停：設定按鈕與選單標題都變成繼續") {
            openMenu()
            app.menuItems["togglePause"].click()
            waitUntil("設定按鈕顯示繼續") { pauseButton.label == "繼續全部播放" }
            openMenu()
            XCTAssertEqual(app.menuItems["togglePause"].title, "繼續全部播放")
            app.typeKey(.escape, modifierFlags: [])
            // 暫停時桌布視窗仍在；是否停止解碼不是黑箱 UI 看得到的訊號，由 IntegrationGUI 覆蓋
            XCTAssertEqual(wallpaperWindows.count, 1)
        }
        try step("設定按鈕繼續：選單標題恢復暫停") {
            pauseButton.click()
            waitUntil("設定按鈕顯示暫停") { pauseButton.label == "暫停全部播放" }
            openMenu()
            XCTAssertEqual(app.menuItems["togglePause"].title, "暫停全部播放")
            app.typeKey(.escape, modifierFlags: [])
        }
        try step("暫停中仍可由設定移除") {
            removeButton.click()
            XCTAssertTrue(settingsWindow.staticTexts["尚未設定影片"].firstMatch.waitForExistence(timeout: 5))
            waitForWallpaperWindows(0)
        }
    }

    func testRelaunchRestoresSelectionAndFitButNotPause() async throws {
        executionTimeAllowance = 120
        let fixture = try MediaFixture()
        let clip = try await coloredVideo(fixture, "restore.mp4", Tone.red.rgb)
        try choose(clip)
        openSettings()
        try step("設定完整顯示並暫停後，由選單結束") {
            waitForPreview(.red, atX: 0.05)
            fitToggle.click()
            waitUntil("完整顯示開啟") { fitToggle.value as? Int == 1 }
            openMenu()
            app.menuItems["togglePause"].click()
            waitUntil("設定按鈕顯示繼續") { pauseButton.label == "繼續全部播放" }
            openMenu()
            app.menuItems["結束 ScreenSylph"].click()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        }
        try step("以同一測試 session 重啟，選片與完整顯示恢復，手動暫停不保留") {
            app.launch()
            waitForWallpaperWindows(1)
            openSettings()
            expectFileName("restore.mp4")
            XCTAssertEqual(fitToggle.value as? Int, 1)
            XCTAssertEqual(pauseButton.label, "暫停全部播放")
            waitForPreview(.black, atX: 0.05)
            waitForPreview(.red, atX: 0.5)
        }
    }

    func testMissingSourceRecoversWithReplacedContentAfterFileReturns() async throws {
        executionTimeAllowance = 120
        let fixture = try MediaFixture()
        let original = try await coloredVideo(fixture, "source.mp4", Tone.red.rgb)
        let replacement = try await fixture.video(width: 48, height: 96, color: Tone.blue.rgb)
        try choose(original)
        openSettings()
        waitForPreview(.red)
        try step("結束後移走檔案再重啟，設定提示等待來源且沒有預覽與桌布視窗") {
            openMenu()
            app.menuItems["結束 ScreenSylph"].click()
            XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
            try FileManager.default.moveItem(at: original, to: fixture.directory.appendingPathComponent("source.away"))
            app.launch()
            openSettings()
            expectFileName("source.mp4")
            XCTAssertTrue(text("等待原本的影片來源").waitForExistence(timeout: 5))
            XCTAssertFalse(preview.exists)
            XCTAssertEqual(wallpaperWindows.count, 0)
        }
        try step("放回原路徑（內容已換成藍色）後重試，預覽與桌布恢復並顯示新內容") {
            try FileManager.default.moveItem(at: replacement, to: original)
            retryButton.click()
            XCTAssertTrue(text("等待原本的影片來源").waitForNonExistence(timeout: 10))
            waitForPreview(.blue)
            waitForWallpaperWindows(1)
        }
    }

    func testSamePathContentReplacementRefreshesPreviewOnReselect() async throws {
        executionTimeAllowance = 120
        let fixture = try MediaFixture()
        let path = try await coloredVideo(fixture, "same.mp4", Tone.red.rgb)
        let replacement = try await fixture.video(width: 48, height: 96, color: Tone.blue.rgb)
        try choose(path)
        openSettings()
        waitForPreview(.red)
        try step("同一路徑內容換成藍色後重新選取，預覽刷新而不是沿用紅色") {
            _ = try FileManager.default.replaceItemAt(path, withItemAt: replacement)
            try choose(path)
            expectFileName("same.mp4")
            waitForPreview(.blue)
        }
    }

    // MARK: UI2 輔助

    private enum Tone: Equatable {
        case red, green, blue, magenta, black, other

        var rgb: (red: UInt8, green: UInt8, blue: UInt8) {
            switch self {
            case .red: (255, 0, 0)
            case .green: (0, 255, 0)
            case .blue: (0, 0, 255)
            case .magenta: (255, 0, 255)
            case .black, .other: (0, 0, 0)
            }
        }

        // 色彩管理會讓純色略偏，以主色相與大小關係判斷，不比對精確值
        init(red: Int, green: Int, blue: Int) {
            if red < 40 && green < 40 && blue < 40 { self = .black }
            else if red > 150 && blue > 150 && green < 110 { self = .magenta }
            else if red > 150 && green < 110 && blue < 110 { self = .red }
            else if green > 150 && red < 110 && blue < 110 { self = .green }
            else if blue > 150 && red < 110 && green < 110 { self = .blue }
            else { self = .other }
        }
    }

    private struct DesktopShot {
        let width: Int
        let height: Int
        let scale: CGFloat
        private let pixels: [UInt8]

        @MainActor init() {
            let screen = XCUIScreen.main.screenshot().image
            let source = screen.cgImage(forProposedRect: nil, context: nil, hints: nil)!
            let width = source.width, height = source.height
            self.width = width
            self.height = height
            var buffer = [UInt8](repeating: 0, count: width * height * 4)
            buffer.withUnsafeMutableBytes { bytes in
                CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                    .draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            pixels = buffer
            scale = CGFloat(width) / (NSScreen.main?.frame.width ?? CGFloat(width))
        }

        func tone(atPoint point: CGPoint) -> Tone {
            let x = min(max(Int(point.x * scale), 0), width - 1)
            let y = min(max(Int(point.y * scale), 0), height - 1)
            let offset = (y * width + x) * 4
            return Tone(red: Int(pixels[offset]), green: Int(pixels[offset + 1]), blue: Int(pixels[offset + 2]))
        }

        var pointSize: CGSize { CGSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale) }
    }

    private func step(_ name: String, _ body: () throws -> Void) throws {
        try XCTContext.runActivity(named: name) { _ in try body() }
    }

    private var settingsWindow: XCUIElement { app.windows["ScreenSylph 設定"] }
    private var preview: XCUIElement { settingsWindow.otherElements["影片靜態預覽"] }
    private var pauseButton: XCUIElement { settingsWindow.buttons["settings.pause"] }
    private var fitToggle: XCUIElement {
        settingsWindow.checkBoxes.matching(NSPredicate(format: "label ENDSWITH %@", "：完整顯示")).firstMatch
    }
    private var removeButton: XCUIElement {
        settingsWindow.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "：移除動態桌布")).firstMatch
    }
    private var retryButton: XCUIElement {
        settingsWindow.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.retry.")).firstMatch
    }
    // 桌布是沒有標題的無邊框視窗；設定與選檔面板都有標題
    private var wallpaperWindows: XCUIElementQuery {
        app.windows.matching(NSPredicate(format: "title == %@", ""))
    }

    private func text(_ message: String) -> XCUIElement {
        settingsWindow.staticTexts.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", message, message)).firstMatch
    }

    private func openSettings() {
        openMenu()
        app.menuItems["設定…"].click()
        XCTAssertTrue(settingsWindow.waitForExistence(timeout: 5))
    }

    private func expectFileName(_ name: String) {
        XCTAssertTrue(settingsWindow.staticTexts[name].firstMatch.waitForExistence(timeout: 10), "設定視窗沒有顯示 \(name)")
    }

    private func waitForWallpaperWindows(_ count: Int) {
        waitUntil("桌布視窗數量為 \(count)") { wallpaperWindows.count == count }
    }

    // 以條件與期限輪詢，逾時才失敗；不用固定 sleep 猜完成。等待期間讓 run loop 繼續處理事件
    private func waitUntil(_ what: String, timeout: TimeInterval = 10, observed: () -> String = { "" },
                           file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else {
                XCTFail("逾時未達成：\(what) \(observed())", file: file, line: line)
                return
            }
            _ = XCTWaiter().wait(for: [XCTestExpectation(description: "輪詢")], timeout: 0.25)
        }
    }

    private func previewTone(atX x: CGFloat) -> Tone {
        let frame = preview.frame
        return DesktopShot().tone(atPoint: CGPoint(x: frame.minX + frame.width * x, y: frame.minY + frame.height * 0.3))
    }

    // 預覽的 AX 範圍須與螢幕同比例，不因填滿時的圖片溢出而變高
    private func expectPreviewFrameMatchesScreen(file: StaticString = #filePath, line: UInt = #line) {
        let frame = preview.frame
        let screen = NSScreen.main?.frame ?? CGRect(x: 0, y: 0, width: 16, height: 10)
        XCTAssertEqual(frame.width / frame.height, screen.width / screen.height, accuracy: 0.05,
                       "預覽 AX 範圍 \(frame) 與螢幕 \(screen.size) 比例不符", file: file, line: line)
    }

    private func waitForPreview(_ expected: Tone, atX x: CGFloat = 0.5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(preview.waitForExistence(timeout: 5), file: file, line: line)
        var last = Tone.other
        waitUntil("設定預覽在 \(x) 處為 \(expected)", observed: { "實際 \(last)" }, file: file, line: line) {
            last = previewTone(atX: x)
            return last == expected
        }
    }

    // 排除設定視窗、選單列與 Dock 後，桌面取樣點中屬於該色的比例
    private func wallpaperFraction(_ tone: Tone) -> Double {
        let shot = DesktopShot()
        let size = shot.pointSize
        let window = settingsWindow.exists ? settingsWindow.frame : .zero
        var total = 0, matched = 0
        for y in stride(from: 40.0, to: size.height - 110, by: 12) {
            for x in stride(from: 0.0, to: size.width, by: 12) {
                let point = CGPoint(x: x, y: y)
                if window.contains(point) { continue }
                total += 1
                if shot.tone(atPoint: point) == tone { matched += 1 }
            }
        }
        return total == 0 ? 0 : Double(matched) / Double(total)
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

// 1:2 的直式影片，在寬於它的螢幕上完整顯示會左右留黑，填滿則鋪滿
private func coloredVideo(_ fixture: MediaFixture, _ name: String,
                          _ color: (red: UInt8, green: UInt8, blue: UInt8)) async throws -> URL {
    try fixture.named(name, from: await fixture.video(width: 48, height: 96, color: color))
}
