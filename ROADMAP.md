# 開發計畫

以下階段尚未完成，測試機制提前導入以支援結構與功能驗收

| 階段 | 狀態／完成條件 |
|---|---|
| 0. 公開發布 | Universal／DMG 工具已交付；待簽章、公證及最終下載產物通過[發布矩陣](docs/RELEASE.md#發布驗收矩陣) |
| 1. 專案結構 | Xcode 專案與拆檔已完成，保留 CLI；待下方實機驗收 |
| 2. 設定介面 | SwiftUI／Observation 卡片、縮圖及共用控制已實作；待[設定介面驗收](docs/qa/settings-interface.md) |
| 3. 穩定性與效能 | Swift 6 已導入；待硬體情境驗收、雙螢幕播放／暫停的 CPU、記憶體、耗電基準及無持續資源累積證據 |

## 專案結構驗收

- 自動檢查：CLI、設定相容、過期選片、暫停／睡眠組合與 Xcode Debug／Release，由 CI 執行
- 實機：Xcode Run、有效／無效換片、完整顯示、暫停／繼續、移除／結束還原桌布、重啟保留選片
- 系統：拔插（含選片檢查中斷線）、睡眠喚醒、Spaces、Stage Manager、滑鼠穿透

完成以上實機驗收才結束第 1 階段，編譯與狀態測試不能替代

## 下一步

依[測試計畫](docs/plans/testing-adoption.md#定案後收尾順序)接續 V1 與隔離 GUI／硬體驗收；任務、依賴、完成狀態只在該計畫維護，不擴入 BACKLOG
架構依 [ARCHITECTURE](ARCHITECTURE.md#已採用的開發決策)，測試入口與責任依 [Tests/README](Tests/README.md)；缺少隔離環境的項目維持阻擋
