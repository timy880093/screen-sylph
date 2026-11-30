import Darwin
import Foundation

@main
struct GUILockSelfCheck {
    static func main() async throws {
        if CommandLine.arguments.count == 4 {
            let shouldEnter = CommandLine.arguments[2] == "enter"
            do {
                let access = try GUIExclusiveAccess(path: CommandLine.arguments[1])
                defer { withExtendedLifetime(access) {} }
                // 此處代表取得鎖後才允許進入的 GUI 建立區段，測試不載入 AppKit
                guard shouldEnter else { exit(1) }
            } catch {
                guard !shouldEnter, (error as NSError).code == Int(EEXIST) else { throw error }
            }
            return
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ScreenSylph-GUILock-\(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let path = directory.appendingPathComponent("shared.lock").path
        for first in ["UI", "playback"] {
            let second = first == "UI" ? "playback" : "UI"
            do {
                let access = try GUIExclusiveAccess(path: path)
                defer { withExtendedLifetime(access) {} }
                try await contender(path: path, expectation: "deny", entry: second)
                // 第二個入口失敗不能釋放第一個入口的鎖
                try await contender(path: path, expectation: "deny", entry: second)
            }
            try await contender(path: path, expectation: "enter", entry: second)
        }
        enum ExpectedFailure: Error { case cleanup }
        do {
            let access = try GUIExclusiveAccess(path: path)
            defer { withExtendedLifetime(access) {} }
            throw ExpectedFailure.cleanup
        } catch ExpectedFailure.cleanup { }
        try await contender(path: path, expectation: "enter", entry: "after-error")
        print("UI／playback 跨程序競爭、拒絕後持鎖、正常與錯誤釋放通過（無 GUI）")
    }

    static func contender(path: String, expectation: String, entry: String) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = [path, expectation, entry]
        try process.run()
        defer { if process.isRunning { process.terminate() } }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while process.isRunning {
            guard ContinuousClock.now < deadline else { throw NSError(domain: "GUILockSelfCheck.timeout", code: 1) }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        guard process.terminationStatus == 0 else { throw NSError(domain: "GUILockSelfCheck.\(entry)", code: 1) }
    }
}
