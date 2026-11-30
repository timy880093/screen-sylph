# 測試基礎整合驗證

## 基準與範圍

- PR：[#12](https://github.com/timy880093/screen-sylph/pull/12)；owner：核心結構與測試 worker；整合分支 `refactor/integrate-testing-foundation`
- main 基準：`3b8369cbf7a0dde5ccca666dd0d9dc886a95c896`
- 合入 #8 `70cb46daf992067697d2e6c4521d9aa5d9dc8d53`，包含 #6 `6061e51`、#7 `80393be`
- 納入 #10 `351f3ab` 與 #11 `dfea5af` 的前置檢查、自我測試及 CI 語言分類
- 保留發布工具鏈與 `config/build.env`；CLI 改編譯拆分後的原始碼，共用 Info.plist 並由發布設定覆寫版本與最低 OS
- 正式 Bundle ID、`videos`／`fits` 及顯示器識別未變，無設定遷移

## 驗證記錄

本機：macOS 15.7.4（24G517）、arm64、CLT Swift 6.2.3（swiftlang-6.2.3.3.21），產品維持 Swift 5 語言模式

| 檢查 | 結果 |
|---|---|
| `zsh build.sh` | 通過，native 產物驗證通過 |
| `zsh build.sh universal build/compatibility` | 通過，arm64／x86_64 產物驗證通過 |
| `zsh scripts/test` | 通過，僅 CLT smoke |
| Debug 測試入口 swiftc typecheck／Release 同旗標拒絕 | 通過，Debug typecheck 成功，Release 明確拒絕 |
| Xcode Debug／Release、Unit 9 項、mutation、UI build-for-testing | [run 46410263185 的 build job](https://github.com/timy880093/screen-sylph/actions/runs/46410263185/job/141819038848) 通過；該輪 Integration 的 shell 設定錯誤已修正 |
| Integration 6 項（含 2 組過期驗證參數） | [run 46410920373](https://github.com/timy880093/screen-sylph/actions/runs/46410920373) 通過，無視窗且真實解碼 |
| Unit 平行執行 | 已啟用，待最新 CI 確認 |
| UI 未配置環境拒絕 | 本機 exit 2，未啟動 App 或 runner |
| `git diff --check`、plist 語法與共享設定未被忽略 | 通過 |

CI 實際為 macOS 15.8.2（24H232）、arm64，使用 `config/build.env` 的 Xcode 26.2；保留 main 已有發布檢查，新增測試結果保存
本機未執行 `tests/build-release.sh`，其 DMG 掛載步驟受本機磁碟操作禁令限制；未操作桌面、睡眠或鎖定

## 後續可用介面與缺口

- SwiftUI：沿用 `AppState` 的 paths／fits／errors／pending／paused／sleeping，以及 controller 的 selectVideo／toggleFit／togglePause／clearVideo；尚未導入 Observation
- Swift 6：目前為 Swift 5；非同步選片由 MainActor 執行，狀態與 controller 尚未全面 actor 隔離，不宣稱並行遷移完成
- 播放器測試：`WallpaperController(settings:validateVideo:)` 可控制驗證完成順序；正式預設仍為真實 AVFoundation；`MediaFixture` 提供 UUID 合成媒體目錄
- P2 已有非 GUI session、sentinel 與清理規則案例；實際 App 的 GUI 啟動、中斷、重啟仍需隔離環境
- 未驗收：實際換片／暫停／重啟、拔插螢幕、睡眠喚醒、Spaces、Stage Manager、桌面滑鼠穿透、播放器循環與資源釋放、正式簽章公證及硬體效能
