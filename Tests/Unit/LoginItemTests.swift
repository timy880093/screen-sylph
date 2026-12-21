import Observation
import ServiceManagement
import Synchronization
import Testing

// 替身只在記憶體改狀態，確保測試不寫入真實登入項目
@MainActor
private final class FakeService {
    var status: SMAppService.Status
    var failure: Error?
    var nextStatusAfterRegister = SMAppService.Status.enabled

    init(_ status: SMAppService.Status) { self.status = status }

    func makeItem() -> LoginItem {
        LoginItem(status: { self.status },
                  register: {
                      if let failure = self.failure { throw failure }
                      self.status = self.nextStatusAfterRegister
                  },
                  unregister: {
                      if let failure = self.failure { throw failure }
                      self.status = .notRegistered
                  })
    }
}

private final class Flag: Sendable {
    let value = Mutex(false)
}

private struct ServiceError: LocalizedError {
    var errorDescription: String? { "無法變更登入項目" }
}

@MainActor
struct LoginItemTests {
    @Test func enableThenDisableFollowsSystemStatus() {
        let service = FakeService(.notRegistered)
        let item = service.makeItem()
        #expect(!item.isOn)
        item.setEnabled(true)
        #expect(item.status == .enabled && item.isOn && item.error == nil)
        item.setEnabled(false)
        #expect(item.status == .notRegistered && !item.isOn)
    }

    @Test func failureKeepsActualStatusAndShowsError() {
        let service = FakeService(.notRegistered)
        let item = service.makeItem()
        service.failure = ServiceError()
        item.setEnabled(true)
        #expect(item.status == .notRegistered && !item.isOn)
        #expect(item.error == "無法變更登入項目")
        service.failure = nil
        item.setEnabled(true)
        #expect(item.isOn && item.error == nil)
    }

    @Test func repeatedSameFailureStillNotifiesSoToggleSnapsBack() {
        let service = FakeService(.notRegistered)
        let item = service.makeItem()
        service.failure = ServiceError()
        item.setEnabled(true)
        let notified = Flag()
        withObservationTracking { _ = item.isOn; _ = item.error } onChange: { notified.value.withLock { $0 = true } }
        item.setEnabled(true)
        #expect(notified.value.withLock { $0 } && !item.isOn && item.error == "無法變更登入項目")
    }

    @Test func requiresApprovalCountsAsOnAndCanBeWithdrawn() {
        let service = FakeService(.notRegistered)
        service.nextStatusAfterRegister = .requiresApproval
        let item = service.makeItem()
        item.setEnabled(true)
        #expect(item.status == .requiresApproval && item.isOn)
        item.setEnabled(false)
        #expect(item.status == .notRegistered && !item.isOn)
    }

    @Test(arguments: [SMAppService.Status.enabled, .notRegistered, .requiresApproval, .notFound])
    func refreshReadsChangesMadeInSystemSettings(_ external: SMAppService.Status) {
        let service = FakeService(.notRegistered)
        let item = service.makeItem()
        service.status = external
        item.refresh()
        #expect(item.status == external)
        #expect(item.isOn == (external == .enabled || external == .requiresApproval))
    }
}
