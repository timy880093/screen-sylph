# 測試規範與操作

任務狀態見[測試計畫](../docs/plans/testing-adoption.md#定案後收尾順序)，選型依據見[研究](../docs/research/xcode-testing-standard.md)

## 本機快速檢查

僅 CLT：

```sh
zsh build.sh && zsh scripts/test
```

完整 Xcode（版本依 `config/build.env`，路徑可調整，不改全域 xcode-select）：

```sh
source config/build.env
export DEVELOPER_DIR="/Applications/Xcode_${SS_XCODE_VERSION}.app/Contents/Developer"
zsh scripts/worktree-setup --release
zsh build.sh && zsh scripts/test && zsh scripts/test-xcode Unit && zsh scripts/test-xcode Integration
```

- CLI 只測編譯／連結與舊設定相容，不能替代 Swift Testing；缺完整 Xcode 時由 PR CI 驗證
- Xcode `ScreenSylph` scheme 的 ⌘U 只跑 Unit；`ScreenSylphIntegrationTests` 跑無視窗 Integration
- 工作 Mac 不跑 `ScreenSylphUITests`／`ScreenSylphIntegrationGUITests`，也不跑含映像操作的 DMG 測試

## 完成開發與合併門檻

- PR 作者補非平凡邏輯與回歸測試，跑上述對應檢查；維護者核對最新 `build`／`integration` 皆成功才合併。main 變更影響共同程式、測試或建置時須整合重驗
- 零案例、漏必要 suite、skip、取消、失敗、逾時或未執行均不算通過；不固定總案例數、不用重試掩蓋首次失敗
- GUI／播放器／系統變更由作者列驗收項，維護者指定 QA／環境管理者與隔離環境；記錄實際負責人、證據及未測原因。缺環境列阻擋，可留 draft，不宣稱功能驗收完成
- 正式發布由發布負責人＋QA 驗證最終下載產物；CI 綠燈或 GUI 僅編譯不替代實機驗收

## 每個 PR 必跑的 CI

[build workflow](../.github/workflows/build.yml) 涵蓋所有 PR（含文件）與 main push

| 集合 | 指令／判定 |
|---|---|
| Unit | `zsh scripts/test-xcode Unit`；AppStateTests、SettingsStoreTests 必須有成功案例 |
| 無視窗 Integration | `zsh scripts/test-xcode Integration` 連跑三輪，首次失敗即停；MediaIntegrationTests、VideoPreviewTests 必須有成功案例 |
| CLI／建置 | `zsh scripts/test`、`zsh build.sh`、Xcode Debug／Release build；UI／IntegrationGUI 僅 build-for-testing |
| mutation | `zsh scripts/test-mutation`；Release 拒絕測試模式，Unit 正常／破壞 token 保護／還原三輪 |
| 工具自測 | `zsh scripts/test-gui-lock`、`python3 scripts/gui-preflight-test.py`、`python3 scripts/test-gates-test.py`、`zsh tests/release-preflight.sh` |
| Universal／DMG | `zsh build.sh universal build/compatibility`、`zsh tests/build-release.sh`；只在 disposable CI runner，後者含映像操作 |

三輪 Integration 與局部 mutation 維持每 PR 執行；調整頻率須另提 PR，附成本／穩定性量測與替代執行責任，目前無夜間排程

## 測試邊界

- Unit／Integration 用 Swift Testing，UI 用 XCTest／XCUIAutomation，效能用 Instruments；不新增測試框架、mock 框架、package 或任意覆蓋率門檻
- Unit 無 App host、不載入 AppDelegate，平行執行；Integration／UI 串行，每例使用 UUID defaults 與合成媒體
- Integration 用不存在的顯示器識別測 controller，走真實 AVFoundation、不建視窗；驗證 closure 只用於控制競態。視窗／循環／資源釋放屬 IntegrationGUI，不用 mock 取代
- 非同步測試以條件與期限等待，不用固定 sleep；取消案例須有成功控制組、生成已開始的證據與明確取消結果，解碼錯誤不算取消成功
- GUI 以跨程序鎖互斥，MainActor／`.serialized` 不取代它；一般失敗清理本例資料，強制中止殘留只能依測試前綴定向處理

## 不在一般 PR CI 執行的驗收

| 項目 | 時機、責任與入口 |
|---|---|
| 設定 UI | UI 變更、發布候選版及首次環境配置，由 QA／作者驗證；`SCREENSYLPH_UI_TESTS=1 zsh scripts/test-xcode UI`，完整流程依[設定驗收](../docs/qa/settings-interface.md) |
| 視窗播放器 | 播放／視窗／生命週期變更及發布候選版，由 QA／作者跑 `SCREENSYLPH_PLAYBACK_GUI=1 zsh scripts/test-playback-gui`；初始需三次獨立成功 |
| 硬體／桌面 | 播放／顯示器／電源／視窗變更、發布候選版或新增 OS／機型，由 QA／硬體操作人員在專用實機依 H1／H2 驗收；模擬通知不能替代 |
| 效能 | 播放熱路徑／資源管理變更及發布候選版，由效能／QA 依[固定採樣](../docs/qa/release-performance-readiness.md)量測；尚無自動門檻，以首次有效實機資料建立基準 |
| 正式發布 | 每個候選產物由發布負責人＋QA 依[發布文件](../docs/RELEASE.md)驗收；`release-preflight` 僅查前置條件 |

## 隔離環境的 UI 測試

目前 UI 僅有空白選單／結束與設定共用暫停 smoke，NSOpenPanel、完整流程及隔離 GUI 執行尚未驗收

環境管理者依[runner 指南](../docs/qa/isolated-gui-runner.md)確認 VM／專機、完整 Xcode、GUI 登入、自動化權限與獨占使用後，在該環境建立 `/Users/Shared/ScreenSylphUITestEnvironment.json`：

```json
{"kind":"macos-vm","hostname":"填入該客體的 hostname"}
```

- 專機用 `dedicated-mac`；hostname 須等於 `ProcessInfo.processInfo.hostName`，可用 `swift -e 'import Foundation; print(ProcessInfo.processInfo.hostName)'` 查詢
- 標記不是隔離偵測或授權，不得在工作 Mac 建立以跳過檢查；入口先跑唯讀 preflight，缺標記／hostname 不符即失敗，不改權限或鎖定
- App 與 runner 必須在同一客體／專機；UI／IntegrationGUI 在 GUI 前取得共用鎖、清理後釋放，直接 Xcode Test 也適用。強制中止後須人工確認沒有測試程序才能清鎖，不自動搶鎖
- 測試 App 為 `local.timmy.mp4wallpaper.tests.app`，只接受 Debug 與有效 session UUID；正式 App 不編入 TestLaunchConfiguration，Release 測試 App 拒絕建置
- UI plan 只對 runner 設啟用值；每例使用 `ScreenSylphUITests.<UUID>` 網域，不讀正式選片，重啟案例沿用同一 session
- 已部署 runner 且審核 commit 後，可用 `gh workflow run playback-gui.yml --ref <分支或標籤>`，核對 run 的 head SHA；此 workflow 只跑播放器三輪，不跑 UI
- 不在有持久權限的 self-hosted runner 自動執行未受信任 PR；新增排程須另行部署並指定失敗處理責任

## 結果與查核

- 結果在 `build/test-results/`：`.xcresult` 與成功完成後的 `-summary.json`／`-tests.json`；失敗保留，CI 上傳附件
- UI 逾時預設 30 秒、上限 60 秒，元素等待 5 秒；失敗只結束測試 App
- PR 空白檢查用 `git diff --check origin/main...HEAD`；CI 比較 PR merge-base→head、main push before→head，首次 main 從空 tree 比較
- main required checks 的歷史查核見 [C2](../docs/plans/testing-adoption.md#c2-保護設定查核)；現況用 `gh api repos/timy880093/screen-sylph/branches/main/protection/required_status_checks` 讀回
