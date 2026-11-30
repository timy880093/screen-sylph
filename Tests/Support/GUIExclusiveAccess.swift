import Darwin
import Foundation

// 測試程序自己持鎖，直接 Xcode Test 與不同 DerivedData 也共用同一入口
final class GUIExclusiveAccess {
    private let path: String

    init(path: String = "/tmp/ScreenSylph-GUI-tests.lock") throws {
        guard mkdir(path, 0o700) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [
                NSLocalizedDescriptionKey: "GUI 環境已被占用或鎖無法建立；中斷殘留鎖需管理者確認沒有測試程序後清理"
            ])
        }
        self.path = path
    }

    deinit { rmdir(path) }
}
