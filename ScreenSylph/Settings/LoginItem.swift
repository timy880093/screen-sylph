import Observation
import ServiceManagement

// 開關狀態以系統登入項目為準，不另存 UserDefaults，避免與系統設定不一致
@MainActor @Observable
final class LoginItem {
    @ObservationIgnored private let readStatus: () -> SMAppService.Status
    @ObservationIgnored private let register: () throws -> Void
    @ObservationIgnored private let unregister: () throws -> Void
    private(set) var status: SMAppService.Status
    private(set) var error: String?
    // 待核准代表使用者已要求啟用，取消勾選仍可撤回註冊
    // 從未註冊的 App 會回報 notFound，屬正常未啟用，不可當成錯誤提示
    var isOn: Bool { status == .enabled || status == .requiresApproval }

    // 不給預設值，避免測試漏注入時把 xctest 宿主寫進真實登入項目
    init(status: @escaping () -> SMAppService.Status,
         register: @escaping () throws -> Void,
         unregister: @escaping () throws -> Void) {
        readStatus = status
        self.register = register
        self.unregister = unregister
        self.status = status()
    }

    static func system() -> LoginItem {
        LoginItem(status: { SMAppService.mainApp.status },
                  register: { try SMAppService.mainApp.register() },
                  unregister: { try SMAppService.mainApp.unregister() })
    }

    func refresh() { status = readStatus() }

    func setEnabled(_ enabled: Bool) {
        // 先清空再寫入，重複同一錯誤時仍有變更通知，讓勾選框回彈到實際狀態
        error = nil
        do {
            try enabled ? register() : unregister()
        } catch {
            self.error = error.localizedDescription
        }
        refresh()
    }
}
