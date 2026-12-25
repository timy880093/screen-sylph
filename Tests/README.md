# 開發測試規範與操作

本文件是 ScreenSylph 測試門檻、執行時機、責任與指令的唯一操作規範；[研究依據](../docs/research/xcode-testing-standard.md)區分官方建議與專案決策
2026-12-01 定案：採 Swift Testing、XCTest／XCUIAutomation 與 Instruments，沿用四份 test plan，不增加第三方測試／mock 框架或為測試拆 package

## 框架與案例分工

| 範圍 | 指定方法 | 覆蓋邊界 |
|---|---|---|
| Unit：AppState／SettingsStore | Swift Testing；同一規則的輸入組合用參數化 | 完整測狀態與設定邊界，每例使用 UUID defaults；不啟動 App |
| Integration：媒體／controller／縮圖 | Swift Testing＋真實合成 AVFoundation 素材 | 驗證元件合作；用可控制完成順序的驗證 closure 測競態，真實解碼案例仍走正式驗證路徑 |
| IntegrationGUI：播放器／視窗 | Swift Testing，在隔離桌面直接呼叫產品碼 | 循環、換片與釋放；不能以 mock 播放器或編譯結果替代 |
| UI：關鍵使用者流程 | XCTest＋XCUIAutomation | 經真實控制項驗證選片、取消、錯誤、移除與重啟；不在 UI 重複窮舉全部狀態組合 |
| 效能 | Instruments 固定實機基準；基準建立後才用 XCTest metrics 自動判定 | H3 的實機量測 2026-12-25 決定不做，沒有實機基準，所以沒有自動門檻或 Performance plan |
| CLI／測試工具 | 沿用 assert、shell／Python／Swift 自我測試 | CLI 只保護 CLT 編譯連結與設定相容；自測保護 preflight／互斥／錯誤拒絕，不複製完整產品規則 |

- 非同步測試直接 `await`，競態用可觀察的等待點控制順序；等待播放器／UI 使用條件與期限，不用固定 sleep 猜完成或重試掩蓋首次失敗
- AppKit 與 MainActor 狀態測試依產品隔離需求標記 actor；`.serialized` 與 MainActor 都不取代 GUI 的跨程序鎖
- 取消案例須有有效素材控制組、確認工作已開始、檢查可辨識的取消結果與有期限結束；任意解碼錯誤不能算取消成功，關閉／換片後不發布舊結果另由 GUI 驗收
- 相同需求可在不同層保護不同故障：Unit 測 token 規則、Integration 測真實操作順序、UI 測操作接線；同一層的等價輸入不另複製一套測試
- 不設任意覆蓋率百分比或全面 snapshot／mutation 門檻；先保護使用者可觀察行為與曾發生的回歸

框架與分工已定案，現有案例尚未全部滿足上述驗收；缺口與完成狀態只維護於[測試導入計畫](../docs/plans/testing-adoption.md#定案後收尾順序)

## 完成開發與合併門檻

1. PR 作者為非平凡邏輯補可重現測試，修 bug 時確認測試能攔截原失敗；不要用覆蓋率百分比或案例數取代行為驗證
2. 程式／建置修改至少完成下方本機快速檢查；只有 CLT 時列出完整 Xcode 的限制，合併前須由有 Xcode 的機器執行 `verify-local`，不將 smoke 當替代
3. 每個 PR 的最新待合併版本，GitHub `static` 與本機 `verify-local` 都必須成功；`test-xcode` 自動核對必要 suite 有執行成功的案例，零案例、skip、取消、逾時及未執行不能算通過
4. 若目標分支更新影響共同程式、測試或建置，作者先整合並重新通過檢查，不能沿用舊版結果
5. 改到 GUI／播放器／系統整合時，PR 作者列出受影響驗收，維護者指定執行人與適用環境；相關驗收阻擋時可留 draft，但不能宣告功能驗收完成。既有未驗收實作依 ROADMAP 追蹤，正式發布前必須完成支援範圍的驗收

責任預設：PR 作者（人或代理）負責程式、測試與失敗修復；GitHub 自動執行靜態檢查；維護者負責審查證據及合併；QA／環境管理者負責隔離桌面、權限及硬體操作；發布負責人確認最終下載產物。個人開發可由同一人兼任，但 PR／驗收紀錄需寫出實際負責人，沒有設備或人員就記為阻擋

## 每個 PR 必跑的檢查

GitHub 不使用 macOS 機器，檢查分成三處：

| 位置 | 執行內容 | 判定 |
|---|---|---|
| GitHub `static`（Linux） | 已提交差異的空白、腳本語法、`gui-preflight-test.py`、`test-gates-test.py`、`release-preflight.sh`、`package-unnotarized.sh` | [workflow](../.github/workflows/build.yml) 對所有 PR 與 main push 自動執行 |
| 宿主機 | `zsh scripts/verify-local` | PR 作者在工作樹乾淨時執行；任一步失敗即停，成功時印出 commit，連同 Xcode 版本寫入 PR |
| Lume `macOS-QA` | 受影響的畫面驗收 | 由 Cua Driver 背景操作，依[畫面測試環境](#畫面測試環境)記錄 |

`verify-local` 包含命令列與 Universal 建置、CLI smoke、mutation、Xcode Debug／Release、正式 App 來源比對、Unit、三輪無視窗 Integration、GUI 測試僅編譯，以及測試 App 識別隔離。Unit 需出現 AppStateTests、SettingsStoreTests、LoginItemTests，Integration 需出現 MediaIntegrationTests、VideoPreviewTests
本機 Xcode 可與發布基準不同，差異會印出；正式發布仍由 `worktree-setup --release` 嚴格檢查
`zsh Tests/Release/build-release.sh` 會掛載與退出 DMG，不在 `verify-local` 內；建置／發布變更需取得使用者同意後另行執行，未執行則列為待驗；2026-12-25 經同意在 Lume VM 內的執行紀錄見[驗收紀錄](../docs/qa/lume-vm-acceptance.md#2026-12-25-dmg-產物測試與拖曳安裝vm-模擬未簽章)，不免除之後每次的同意

保留每 PR 的局部 token mutation 與三輪 Integration：前者確認關鍵保護被破壞時測試會失敗，後者檢查跨次執行穩定性；兩者都不增加功能覆蓋，也不是 Apple 強制要求

## Xcode 開發者操作

在 repo 根目錄、已安裝完整 Xcode 時，用程序級工具鏈設定，不修改全域 xcode-select：

```sh
source config/build.env
export DEVELOPER_DIR="/Applications/Xcode_${SS_XCODE_VERSION}.app/Contents/Developer"
zsh scripts/worktree-setup --release
zsh build.sh && zsh scripts/test && zsh scripts/test-xcode Unit && zsh scripts/test-xcode Integration
```

Xcode 不在此路徑時將 `DEVELOPER_DIR` 指向實際安裝位置，版本仍以 `config/build.env` 為準；上述一行是開發快速檢查，不是完整的合併前檢查或實機驗收
若只有 CLT，執行 `zsh build.sh && zsh scripts/test`，不要設定不存在的 Xcode 路徑

在 Xcode 選 `ScreenSylph` scheme 按 ⌘U 只跑 Unit；選 `ScreenSylphIntegrationTests` 再按 ⌘U 才跑無視窗 Integration。兩者都通過仍不等於 `verify-local` 通過

## 畫面測試環境

所有需要開啟視窗、操作或觀察畫面的測試只在 Lume macOS VM 內執行，包含選單列、設定、原生選檔、播放、截圖與錄影、輔助使用、Finder、Spaces、Stage Manager、UI、IntegrationGUI 及發布產物的畫面驗收

1. 在宿主機執行 `lume ls`，確認 `macOS-QA` 是執行中的 macOS 客體。進入該 VM 的 GUI，確認登入、桌面可用、沒有其他測試占用，核對待測版本與素材。宿主機可建置、執行無視窗測試及 `build-for-testing`
2. 手動操作依[安裝與畫面測試](../AGENTS.md#安裝與畫面測試)在客體內開啟 Dev 版。使用指定影片時先確認客體能讀取，不假設宿主路徑已共享，不提交私人素材或含私人資訊的附件
3. 自動化的 runner 與 App 都須位於同一 Lume 客體。依[隔離環境的 UI 測試](#隔離環境的-ui-測試)確認工具、標記與權限，在客體內執行下表指令。VM 正在執行不代表已部署 GitHub runner
4. 記錄 VM 名稱、客體 macOS、commit、操作及結果。缺少環境、權限或硬體能力時，列明該項待驗並繼續其他測試，不回退到宿主或專用實機。VM 結果不替代實體拔插、電源、GPU 或耗電基準

手動操作、UI、IntegrationGUI 與硬體驗收分別記錄，未執行不得標為通過。其餘合併門檻符合時可先合併，未驗項目繼續追蹤

## 不是每個 PR 自動執行的驗收

「不是每 PR 自動執行」不代表可以不測；目前沒有夜間 schedule，也沒有宣稱已可用的隔離 GUI runner

| 項目 | 何時必須跑 | 誰跑 | 指令／操作與證據 |
|---|---|---|---|
| 選單／設定 UI 自動測試、自動選片流程 | 隔離環境就緒後補驗相關 UI 變更、每個發布候選版；環境初次啟用先驗證可行性 | QA 或 PR 作者，在Lume 客體 | `SCREENSYLPH_UI_TESTS=1 zsh scripts/test-xcode UI`；13 案含完整選片、換片、完整／填滿、暫停、移除與重啟流程，2026-12-25 已在 Lume 客體三輪通過，見[實跑紀錄](../docs/qa/isolated-gui-runner.md#ui2ui3-實跑紀錄2026-12-25)；載入中取消的畫面層驗收仍是缺口 |
| 播放器循環、視窗釋放 | 播放／視窗／生命週期變更驗收、發布候選版 | QA 或作者，在 Lume 客體 | `SCREENSYLPH_PLAYBACK_GUI=1 zsh scripts/test-playback-gui`；三次獨立成功為初始穩定性門檻，2026-12-24 已在 Lume 客體達成，見[紀錄](../docs/qa/playback-integration.md#lume-客體實跑2026-12-24) |
| 硬體與桌面整合 | 播放／顯示器／電源／視窗改動、每個發布候選版與新增支援 OS／機型 | QA，限 Lume 客體 | 無可取代實機的單一指令；按[測試計畫 H1](../docs/plans/testing-adoption.md)操作 Spaces、Stage Manager、滑鼠穿透，拔插與睡眠只能在客體以虛擬螢幕模擬；實體拔插、整機睡眠與鎖定（H2）已於 2026-12-25 決定不做，沒有驗證過 |
| 效能與長時間資源趨勢 | 播放熱路徑／資源管理改動、發布候選版；建立基準後才訂回歸門檻 | 效能／QA 負責人，涉及畫面僅限 Lume，實機基準（H3）已於 2026-12-25 決定不做 | Xcode Product → Profile 或 `xcrun xctrace list templates` 選可用模板，依[固定採樣程序](../docs/qa/release-performance-readiness.md)記錄 trace；沒有自動 pass/fail 指令 |
| 正式簽章、公證、安裝／更新／回復 | 每個正式發布候選產物 | 發布負責人＋QA | `zsh scripts/release-preflight` 只查前置；正式命令與憑證要求依[發布操作](../docs/RELEASE.md)，最後下載產物再測 Gatekeeper 與相容矩陣 |

隔離環境與權限需先由管理者依[runner 指南](../docs/qa/isolated-gui-runner.md)確認；測試標記不是授權、不代表真正隔離，不得為試跑在工作 Mac 建立標記
公開 repo 不註冊 self-hosted runner，GUI 測試由維護者在 Lume 客體內手動執行，步驟見 [runner 指南](../docs/qa/isolated-gui-runner.md#本機-lume-執行方式與紀錄2026-12-24)；`playback-gui.yml` 與 `ui-gui.yml` 因此未觸發，只在日後部署 runner 時使用，契約見同文件的[手動 UI job](../docs/qa/isolated-gui-runner.md#手動-ui-job-操作契約)
GUI 目前不得對未受信任 PR 自動執行；未來排程必須另行部署、指定負責人與失敗處理，不能將建議排程寫成已存在

## 規範與自動強制的落差

main 的 required check 為 `static`，綁定 GitHub Actions（app_id `15368`），管理員同樣受保護。2026-12-24 前要求的 `build` 與 `integration` 已移出 GitHub，2026-12-25 以下列查核命令讀回，required checks 僅剩 `static`
平台無法強制 `verify-local` 與 Lume 驗收，合併前由維護者核對 PR 記錄的 commit 與最新 head 相同；目標分支更新後的重驗責任仍依上方規範。舊設定的變更證據見[測試導入計畫 C2](../docs/plans/testing-adoption.md#定案後收尾順序)
查核命令：`gh api repos/timy880093/screen-sylph/branches/main/protection/required_status_checks`

`test-xcode` 使用 `xcresulttool get test-results summary` 與 `tests` JSON，拒絕零案例／skip／fail，並確認上表 Unit／Integration 必要 suite 與 UI 的 MenuBarUITests 各有案例且皆通過，不固定總案例數
`test-playback-gui` 沿用同一結果檢查，必要 suite 為 `PlaybackWindowIntegrationTests`；每輪附件與失敗診斷見[播放整合測試](../docs/qa/playback-integration.md)
GitHub `static` 取得完整歷史並 fetch 事件的 base／head SHA：PR 檢查 base 與 head 的 merge-base 到 head，main push 檢查 before 到 head；初次建立 main 時從空 tree 比較。已提交的空白錯誤也會阻擋，本機可用 `git diff --check origin/main...HEAD` 重現 PR 範圍
`python3 scripts/test-gates-test.py` 不需 Xcode，可重現正常結果、漏 suite 但其他案例通過、空 suite／未執行與已提交空白錯誤的拒絕

## 不操作桌面的測試

```sh
zsh scripts/test                    # CLT 相容性 smoke
zsh scripts/test-xcode Unit         # 發布基準 Xcode 26.2、無 App host
zsh scripts/test-xcode Integration  # 真實 AVFoundation、無視窗
```

最低 macOS 15，CLI 與 Xcode 均使用 Swift 6 語言模式
`ScreenSylph` scheme 的預設 Test 僅跑 Unit；Integration 與 UI 有獨立 scheme／test plan
CLI 僅保留編譯／連結及舊設定載入 smoke；完整規則集中於 Swift Testing，不能以最佳化編譯 CLI 的 assert 測試
完整 Xcode 執行 `zsh scripts/test-mutation`，在暫存副本移除過期選片保護，確認對應案例失敗、還原後通過，證據保存於 build/test-results
本機只有 CLT 時不能執行 Swift Testing；不以 CLI smoke 代替 Unit／Integration

Unit 編入必要的 AppState／SettingsStore 原始碼，不載入 AppDelegate
Unit 啟用平行執行以驗證 UUID 網域互不污染；Integration／UI 維持串行 runner
Integration plan 明確選取 MediaIntegrationTests 與 VideoPreviewTests；播放器視窗只屬於 IntegrationGUI plan，`verify-local` 三輪獨立執行無視窗集合
Integration 使用不存在的顯示器識別或注入模擬螢幕範圍，搭配合成短 MP4、真實播放器與循環器，驗證控制器的重建、重連和播放進度。測試停用桌布視窗，不建立 NSWindow、不發送全機事件
播放時間前進不能證明桌面已顯示新影格。視窗合成、真實遮蔽通知、滑鼠穿透、硬體與能耗仍須隔離驗收
各例的 defaults 與媒體目錄使用 UUID；一般失敗時自動清理，程序遭強制停止可能留下測試網域／暫存素材，只能依測試前綴定向清除

## 隔離環境的 UI 測試

UI 共 13 案：空白選單／結束、設定視窗 smoke、UI1 的開啟選單、選檔取消、有效 MP4、無效檔案，加上 UI2 的換片後移除、完整／填滿、暫停／繼續、重啟恢復、來源遺失放回與同路徑內容替換。UI1 於 2026-12-24、UI2／UI3 於 2026-12-25 各在 Lume 客體對同一 commit 連續三輪獨立通過，UI 與 playback 入口的互斥已雙向實跑。Automation Mode 已經負責人同意後設為免驗證，新客體須重新授權。NSOpenPanel 可用 `open-panel`、`CancelButton`、`OKButton`、`PathTextField` 操作；細節與證據見 [UI1 實跑紀錄](../docs/qa/isolated-gui-runner.md#ui1-實跑紀錄2026-12-24)與 [UI2／UI3 實跑紀錄](../docs/qa/isolated-gui-runner.md#ui2ui3-實跑紀錄2026-12-25)；兩次原生選檔以上的案例用 `executionTimeAllowance = 120`，xcresult 內含 Xcode 自動錄製的整個桌面錄影，只存本機
UI 測試 runner 預設沙盒，無法建立共用的 `/tmp` 互斥鎖，故以 `Tests/UI/ScreenSylphUITests.entitlements` 只對 UI 測試 runner 關閉沙盒；不影響產品 App，產品與測試 App 的沙盒設定不變。runner 內 `ProcessInfo.hostName` 會卡約 35 秒，環境比對改用 `gethostname` 並不分大小寫
測試 runner 預設沙盒，無法建立 `/tmp` 互斥鎖，已用 `Tests/UI/ScreenSylphUITests.entitlements` 關閉；`ProcessInfo.hostName` 在 runner 內會卡約 35 秒，環境比對改用 `gethostname` 並不分大小寫
`verify-local` 僅 `build-for-testing`，不執行 GUI；不得在使用者工作桌面試跑

環境建立、互斥與中斷清理見 [隔離 GUI runner](../docs/qa/isolated-gui-runner.md)；UI 入口先執行唯讀 preflight
在已建立、已登入 GUI 的 Lume macOS VM 內，由環境管理者建立 `/Users/Shared/ScreenSylphUITestEnvironment.json`：

```json
{"kind":"macos-vm","hostname":"填入該客體的 hostname"}
```

hostname 必須等於該機 `ProcessInfo.processInfo.hostName`，可用 `swift -e 'import Foundation; print(ProcessInfo.processInfo.hostName)'` 查詢
標記只是管理者對隔離環境的明確配置，不是虛擬化偵測或安全邊界；不得為了跳過檢查在工作 Mac 建立標記
客體需自行備妥完整 Xcode、GUI session 及系統要求的自動化權限；腳本不修改權限、不停用鎖定

```sh
SCREENSYLPH_UI_TESTS=1 zsh scripts/test-xcode UI
```

測試 runner 與測試 App 必須都在同一 Lume 客體內執行，同一 GUI session 只允許一份 GUI job；UI 與 IntegrationGUI 在測試程序建立 GUI 前原子取得共用目錄鎖，完成本例 GUI 清理後釋放，直接 Xcode Test 也適用
共享鎖可用 `zsh scripts/test-gui-lock` 無 GUI 驗證；播放器套件與手動 workflow 見 [播放整合測試](../docs/qa/playback-integration.md)
未找到環境標記或 hostname 不符會失敗，不會跳過後回報通過；UI plan 只對 runner 設定啟用值
測試 App 使用 `local.timmy.mp4wallpaper.tests.app`，只接受 Debug 與有效的 session UUID；正式 App 不編入 TestLaunchConfiguration，Release 測試 App 建置會被拒絕
每次測試以 `ScreenSylphUITests.<UUID>` 網域啟動，不能讀取正式選片；重啟案例沿用同一個 session

## 結果與限制

`test-xcode` 每次保存含 commit 與 preflight／啟動診斷的 UUID `.log`；進入 Xcode 測試後產生新的 `build/test-results/*.xcresult`，成功完成 xcodebuild 後另存同名 `-summary.json`／`-tests.json` 供核對；失敗保留結果
任何非預期 skip／零案例都視為失敗；本輪沒有自動重試，首次失敗必須保留
UI 逾時預設 30 秒（實際以分鐘進位）、上限 120 秒，單個元素等待 5 秒；兩次原生選檔的案例自行設 120 秒，因為選單與面板的每個合成事件都要等約 5 秒閒置；失敗清理只結束測試 App
UI 失敗 teardown 在終止測試 App 前附加 macOS、測試 bundle 可取得的 Xcode 建置與 XCTest 版本；只有 launch 已返回且測試 App 仍在前景／背景執行時，才附加該 App 的 AX `debugDescription`，不擷取桌面截圖或查詢其他 App。未啟動／已退出時保留環境附件與原失敗，不為取證重啟 App；失敗附件已於 2026-12-25 在 Lume 客體注入失敗驗證，含「UI 失敗環境」與「測試 App AX」
不能將綠燈的無視窗整合測試或 UI 編譯結果當成實機驗收

任務狀態與後續範圍統一維護於[導入計畫](../docs/plans/testing-adoption.md)，不因技術決策定案而勾選尚未驗收的實作
