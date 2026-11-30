# 開發計畫

以下為尚未完成的階段，依序推進

| 階段 | 狀態 | 工作 | 驗收條件 |
|---|---|---|---|
| 0. 公開發布 | 工具已交付，待正式發布驗收 | Universal App、簡單 DMG、簽章與公證；[發布計畫](docs/RELEASE.md) | CI 通過，最終下載產物通過支援環境的安裝、播放、視窗及設定保留驗收 |
| 1. 專案結構 | 實作完成，待實機驗收 | Xcode App 專案與責任拆分，保留命令列建置 | 兩種入口可編譯啟動，既有功能與設定保留；實機驗收見下方 |
| 2. 設定介面 | 實作完成，待 GUI 驗收 | SwiftUI／Observation 螢幕卡片、靜態預覽及共用控制，AppKit 保留系統整合責任；[驗收清單](docs/qa/settings-interface.md) | 可從選單列開啟設定；深淺色、鍵盤、輔助使用與空白／錯誤狀態可用 |
| 3. 穩定性與效能 | Swift 6 已導入，測試與實機量測待收尾 | Swift Testing 驗證設定與播放規則，XCTest 驗證 UI，Instruments 量測資源 | 換片、重啟、螢幕拔插、睡眠喚醒、Spaces 與 Stage Manager 通過實機驗收；雙螢幕播放與暫停有 CPU、記憶體及耗電基準，無持續資源累積 |

## 專案結構驗收

- 自動檢查：命令列建置、設定相容、選片操作過期與暫停／睡眠組合，由 CI 執行；Xcode Debug／Release 也需建置通過
- 待實機驗收：Xcode Run、有效／無效換片、完整顯示切換、暫停／繼續、移除與結束後還原桌布、重啟保留選片
- 待外接螢幕與系統情境驗收：拔插螢幕（含選片檢查中斷線）、睡眠喚醒、Spaces、Stage Manager、桌面滑鼠穿透
- 狀態測試不代表 AVFoundation 解碼、視窗行為或實機效能通過；完成上述驗收後才結束第 1 階段

## 測試導入

- 任務：單元、整合、UI 與實機驗收依[測試導入計畫](docs/plans/testing-adoption.md)執行，task ID、checkbox、依賴與驗收條件只在該文件維護
- 時機：測試機制提前分批導入，以支援專案結構驗收，不等待 Swift 6 或設定介面完成
- 分工：技術選型已定案，開發依 [ARCHITECTURE](ARCHITECTURE.md#已採用的開發決策)，框架、CI 與驗收責任依 [測試規範](Tests/README.md)
- 下一步：依[定案後收尾順序](docs/plans/testing-adoption.md#定案後收尾順序)接續待辦；缺少隔離環境的項目保持阻擋，不擴入 BACKLOG 候選功能
- 執行入口：[GUI 配置檢查](docs/qa/isolated-gui-runner.md)、[發布／效能準備](docs/qa/release-performance-readiness.md)；工具已交付不代表 P3／UI3／H3 或正式發布已驗收
