# 開發計畫

以下列出尚未完成的里程碑。畫面測試只在 [Lume macOS VM](Tests/README.md#畫面測試環境) 內執行，客體無法覆蓋的硬體條件（H2 實體拔插、整機睡眠與鎖定，H3 耗電與實機效能）已於 2026-12-25 決定不做，沒有驗證過

| 階段 | 工作 | 驗收條件 |
|---|---|---|
| 0. 公開發布 | [發布計畫與驗收](docs/RELEASE.md)：Universal App、簡單 DMG、簽章與公證。決定先自用，暫不付費取得 Developer ID 與公證 | 靜態與本機檢查通過，最終下載產物通過支援環境的安裝、播放、視窗及設定保留驗收 |
| 1. 專案結構（實作完成，Lume VM 手動驗收已做，實體硬體驗收已於 2026-12-25 決定不做） | Xcode App 專案與責任拆分已完成，保留命令列建置 | 兩種入口可編譯啟動，既有功能與設定保留；剩餘驗收見下方 |
| 2. 設定介面（實作完成，Lume VM 手動驗收已做，UI 自動測試 2026-12-25 已在 Lume VM 三輪通過） | SwiftUI／Observation 螢幕卡片、靜態預覽及共用控制已實作，AppKit 保留系統整合責任；[驗收清單](docs/qa/settings-interface.md) | 可從選單列開啟設定；深淺色、鍵盤、輔助使用與空白／錯誤狀態可用 |
| 3. 穩定性與效能 | Swift 6 並行檢查已導入；以 Swift Testing 驗證設定與播放規則，XCTest 驗證 UI；用 Instruments 量測資源。播放器 GUI 三輪、雙螢幕模擬與桌面整合已在 Lume VM 驗收，實體硬體驗證與耗電、實機效能基準已於 2026-12-25 決定不做 | 換片、重啟、模擬螢幕拔插、螢幕睡眠喚醒、Spaces 與 Stage Manager 在 Lume VM 通過；VM 內雙螢幕播放與暫停無持續資源累積。實體拔插、整機睡眠與鎖定、耗電沒有驗證過，不列入完成條件 |

## 下一輪驗收順序

以主線 `f88bc1f` 為盤點基準，UI 自動測試（UI1–UI3）已在 Lume VM 三輪通過，見[隔離 GUI 紀錄](docs/qa/isolated-gui-runner.md)。單螢幕、鍵盤與 VoiceOver、縮圖取消資源量測、播放器 GUI 三輪，以及虛擬雙螢幕、模擬拔插、遮蔽、螢幕睡眠、Spaces、Stage Manager 與滑鼠穿透的手動驗收，已在 Lume VM 完成，紀錄見[驗收紀錄](docs/qa/lume-vm-acceptance.md)與[播放整合測試](docs/qa/playback-integration.md)。這些結果是 VM 模擬，不替代實機

以下是仍未完成的項目，未通過時保留失敗步驟與版本

| 項目 | 阻擋原因 | 誰能解除 |
|---|---|---|
| P3 基線還原實證 | UI1–UI3、H1 已於 2026-12-25 完成（H1 為 VM 模擬）；還原步驟未實際演練。UI2 的預覽載入中關閉／換片已於同日在 VM 以極多片段的合成 MP4 補驗，見[驗收紀錄](docs/qa/lume-vm-acceptance.md#2026-12-25-進行中操作補驗檢查中載入中) | P3 還原需管理者依核准流程實跑 |
| 實體鍵盤確認 | Control-F8 聚焦選單列後，開啟的視窗偶發收不到鍵盤輸入，原因未定，詳見[已知問題](docs/qa/lume-vm-acceptance.md#已知問題) | 使用者以實體鍵盤重現 |
| 發布候選版 | Developer ID、公證與 Gatekeeper 暫不處理；未簽章 DMG 的 `build-release.sh` 與拖曳安裝已於 2026-12-25 經同意在 Lume VM 通過，見[驗收紀錄](docs/qa/lume-vm-acceptance.md#2026-12-25-dmg-產物測試與拖曳安裝vm-模擬未簽章)；已簽章、公證、瀏覽器下載的最終產物尚未驗收 | 使用者決定付費簽章時程；之後每次執行 `build-release.sh` 仍需先取得同意 |

輪播清單是否跨重啟保存，待[原型試用](docs/research/wallpaper-needs.md#3-只驗證自選-mp4-定時換片的需求)比較手動換片次數、錯片與保留意願後決定。逐螢幕遮蔽暫停維持預設關閉的試用功能，沒有省電數據，不宣稱省電

H2（實體螢幕拔插、整機睡眠與鎖定等實機驗收）與 H3（實機效能與耗電基準）已於 2026-12-25 決定不做。實體拔插、整機睡眠與鎖定、耗電都沒有驗證過，不代表通過；程序保留在[H2 程序](docs/qa/display-power-acceptance.md)與[效能採樣](docs/qa/release-performance-readiness.md)，公開發布前需重新決定是否補做

## 專案結構驗收

- 自動檢查：命令列建置、設定相容、選片操作過期與暫停／睡眠組合，由 `scripts/verify-local` 在本機執行；Xcode Debug／Release 也需建置通過
- 已在 Lume VM 驗收（[紀錄](docs/qa/lume-vm-acceptance.md)）：有效／無效換片、完整顯示切換、暫停／繼續、結束後還原桌布、重啟保留選片、手動暫停後螢幕睡眠喚醒
- 待驗：Xcode Run。2026-12-25 在 Lume VM 實測，預設（含偵錯器）的 Run 因 LLDB 崩潰無法附加，App 停在啟動前、沒有選單列圖示，未通過；停用偵錯器的 Run 可啟動、出現選單列圖示且 Stop 後程序結束。細節見[驗收紀錄](docs/qa/lume-vm-acceptance.md#2026-12-25-階段-1-收尾補驗xcode-run-與選片檢查中移除)
- 已在 Lume VM 補驗（VM 模擬，2026-12-25）：選片檢查中移除桌布、螢幕斷線，以及預覽載入中換片、關閉設定，遲到結果沒有建立桌布、沒有寫入設定或覆蓋預覽。遲到結果的成功或失敗為推定，被拒的遲到失敗與預覽取消後底層是否停止未單獨驗證，見[驗收紀錄](docs/qa/lume-vm-acceptance.md#2026-12-25-進行中操作補驗檢查中載入中)
- 不做（2026-12-25 決定，沒有驗證過）：整機睡眠與鎖定、實體拔插與接回後的螢幕識別
- [歷史實測](docs/qa/local-functional-test.md)已記錄雙螢幕拔插及整機喚醒後兩台正常，不以這次紀錄涵蓋後續版本
- 狀態測試不代表 AVFoundation 解碼、視窗行為或實機效能通過；完成上列待驗項目後才結束第 1 階段，不做的項目不列入

## 測試導入

單元、整合、UI 與實機驗收依[分階段測試導入計畫](docs/plans/testing-adoption.md)執行；task ID、checkbox、依賴與驗收條件以該文件為準
測試基礎、Swift 6 與設定介面均已實作；C1、C2、V1 已完成，I2 已勾選。UI1–UI3 已於 2026-12-25 在 Lume VM 三輪通過，選片檢查中移除／斷線與預覽載入中取消的畫面驗收已於同日在 VM 補驗（遲到結果為推定，見[紀錄](docs/qa/lume-vm-acceptance.md#2026-12-25-進行中操作補驗檢查中載入中)）；H2、H3 2026-12-25 決定不做

開發分工依 [ARCHITECTURE](ARCHITECTURE.md#已採用的開發決策)，框架、檢查位置與驗收責任依 [測試規範](Tests/README.md)；技術選型已定案

已交付的 [GUI 配置檢查](docs/qa/isolated-gui-runner.md) 與 [發布／效能準備](docs/qa/release-performance-readiness.md) 是執行入口；UI1–UI3 與 H1 已於 2026-12-24／25 在 Lume 客體驗收（P3 還原步驟未演練），正式發布仍未驗收，H2／H3 2026-12-25 決定不做
