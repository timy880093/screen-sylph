# Swift 6 並行遷移驗證

## 範圍與隔離

- 自 `origin/main` 的 `5a703f3` 建立 `refactor/swift6-concurrency`
- CLI 與 Xcode Debug／Release 的 Swift 語言模式由 5 改為 6；保留 Xcode 26.2、Swift 6.2.3、macOS 15 與 arm64／x86_64
- `AppState`、`WallpaperController`、`Wallpaper`、`AppDelegate`、`MenuBarController` 與 `displayKey` 使用 MainActor；`VideoView` 沿用 NSView 的隔離
- 驗證注入 closure 使用 MainActor，讓測試與控制器的狀態操作保持同一隔離；實際 `validateVideo` 保持 nonisolated async，只接收 URL，內部建立 AVAsset，不跨 actor 傳遞播放器或視窗
- `SettingsStore` 仍為同步且不宣告 Sendable，各測試持有獨立 suite；呼叫 AppState 的單元測試使用 MainActor，其餘設定測試維持原有並行能力
- 保留選片 token、失敗時不覆寫設定、移除與 stop 失效化流程；不加入 unchecked Sendable、不降低並行檢查、不變更 Bundle ID、設定 key 或螢幕識別

## 驗證紀錄

本機為 arm64、CLT Swift 6.2.3（swiftlang-6.2.3.3.21），未安裝完整 Xcode

| 項目 | 結果 |
| --- | --- |
| `zsh build.sh` | 通過，原生產物與 ad-hoc 簽章驗證通過 |
| `zsh build.sh universal build/compatibility` | 通過，arm64／x86_64 與最低 OS 驗證通過 |
| `zsh scripts/test` | 通過，Swift 6 編譯、連結、隔離設定載入與 stop smoke |
| MediaFixture Swift 6 typecheck | 通過，無須增加 Sendable 宣告 |
| 測試 App Debug Swift 6 typecheck | 通過，含隔離啟動設定 |
| `zsh Tests/Release/release-preflight.sh` | 通過 |
| `python3 scripts/gui-preflight-test.py` | 3 個測試通過 |
| `git diff --check`、pbxproj plist 驗證、腳本語法 | 通過；共享設定未被忽略 |
| 本機 Unit／Integration | 環境阻擋：CLT 缺少 Testing module 與完整 Xcode；未宣稱測試通過 |
| PR CI build／integration | [首次 CI](https://github.com/timy880093/screen-sylph/actions/runs/46413123772) 通過：Xcode Debug／Release、Unit 9 案例、Integration 6 案例、mutation、UI 入口 build-for-testing；另補正日誌中的測試 actor 警告，最終狀態見 PR checks |

## 未測與整合注意

- 本機不執行 DMG 掛載測試、宿主 GUI、睡眠、鎖定或正式設定操作；CI 既有發布測試另行驗證
- 換片、暫停、重啟、拔插螢幕、睡眠喚醒、Spaces、Stage Manager 與跨 OS／Intel 實機未驗收
- PR16 已整合 AppState 的 MainActor／Observable，設定視窗沿用 MainActor，pbxproj 同時保留 UI sources 與 Swift 6 設定
- UI XCTest 以 async setup／teardown 進入 MainActor，不假定 XCTest 同步生命週期的執行緒；PR16 的真實延遲 race 使用 MainActor ValidationGate，避免捕捉後修改區域變數
- PR16 保留 `wallpaper(for:)` 接點、GUI 共用鎖與 MainActor 播放器測試；執行範圍見 [整合驗證](settings-playback-integration.md)
- PR16 已移除 Swift 5 入口的多餘 MainActor.assumeIsolated 包裝；CLI smoke 同時保留 SettingsStore.swift 精確來源及 SS_SWIFT_MODE
