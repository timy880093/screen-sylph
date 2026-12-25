# 分階段測試導入計畫

研究日期：2026-11-29｜決策更新：2026-12-01｜進度同步：2026-12-25｜狀態：P1／U1–U3、P2、P3、I1、I2、I3、UI1、UI2、UI3、H1、C1／C2、V1 完成。播放器 GUI 與 UI 套件都已在 Lume 客體連續三輪通過；P3 的還原步驟未實際演練，UI2 的「載入中關閉／換片」已於 2026-12-25 在 VM 手動補驗（無自動測試）；H2、H3 2026-12-25 決定不做

## 範圍與基準

第一批整合由 `3b8369cbf7a0dde5ccca666dd0d9dc886a95c896` 建立，經 PR #12 合入；第二批經 PR #16 合入 main `2c347dc`，交付邊界見文末
保留 main 的發布工具鏈；本文件追蹤已交付與待驗收工作，技術規範以 [ARCHITECTURE](../../ARCHITECTURE.md) 與 [Tests/README](../../Tests/README.md) 為準
測試 App 的 Bundle ID／UserDefaults 隔離不能隔離宿主桌面、鍵盤焦點、睡眠或鎖定

## 研究結論與專案決策

| 一手來源 | 可採用的實務 | 本專案決策 |
|---|---|---|
| [Apple Testing](https://developer.apple.com/documentation/xcode/testing) | 大量快速且隔離的單元測試，較少整合測試及關鍵 UI 流程；Swift Testing 與 XCTest UI 測試分工 | 先保護狀態與設定，再測真實播放器，最後才做 GUI；不以 UI 測試取代所有規則測試 |
| [Apple Test plans](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback) | 用 test plan 選擇不同測試集合與配置 | 採 Unit、Integration、IntegrationGUI、UI 四份計畫，預設只跑 Unit；硬體驗收不放進一般 test action |
| [Swift Testing 並行控制](https://developer.apple.com/documentation/testing/parallelization) | 預設並行；suite 的 serialized 不會阻止其他 suite 同時執行 | 每個案例有獨立 defaults／暫存路徑；UI 與會建立視窗的測試在專用 runner 整批互斥，不能只靠 MainActor 或 serialized |
| [XCUIApplication](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication) 與 [等待元素](https://developer.apple.com/documentation/xcuiautomation/xcuielement/waitforexistence(timeout:)) | 透過啟動參數／環境安排前置條件，等待可觀察狀態 | 以條件與期限等待 UI／解碼結果，不用固定 sleep 猜完成；失敗保存結果，不無限重試 |
| [macOS agent App state](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication/state-swift.property) | agent App 的前景狀態有例外 | 選單列 App 先做可行性驗證，不把 runningForeground 或一般視窗存在當唯一啟動條件 |
| [Apple macOS VM](https://developer.apple.com/documentation/virtualization/running-macos-in-a-virtual-machine-on-apple-silicon) | Apple silicon 可執行 macOS 客體 | GUI runner 與 App 都放在 VM 內；VM 不作為實體顯示器、GPU 效能與真實電源管理的替代證據 |

成熟專案的實作對照（固定查核版本，未執行其測試）：

- [CodeEdit Test Plan](https://github.com/CodeEditApp/CodeEdit/blob/fa2aebd86373211c78626074b53ab75010767575/CodeEditTestPlan.xctestplan) 分列 unit／UI targets 並明列 skippedTests；[workflow](https://github.com/CodeEditApp/CodeEdit/blob/fa2aebd86373211c78626074b53ab75010767575/.github/workflows/tests.yml) 使用 self-hosted macOS runner。本專案借鏡測試集合與阻擋透明化，不複製整套 CI 或額外依賴
- [UTM 測試指南](https://github.com/utmapp/UTM/blob/3d4b8d8cb1ce93a8b1a9610695c12487685f0c15/Tests/README.md) 分開 unit、UI 與 VM lifecycle，採測試識別及獨立 DerivedData；[測試啟動保護](https://github.com/utmapp/UTM/blob/3d4b8d8cb1ce93a8b1a9610695c12487685f0c15/Platform/UTMTestSupport.swift) 限制 DEBUG／測試 Bundle ID 才接受測試行為。本專案借鏡啟動前隔離，不複製容器清理機制

以上為官方能力與本專案取捨，並非 Apple 規定必須採用某個目錄、MVVM 或測試數量比例
不為測試引入架構框架或獨立 package；只在真實案例需要控制外部依賴時，以少量初始化參數或 closure 增加替換點

## 現有結構與執行邊界

以下目錄與 targets 已合入 main；是否驗收完成以 checkbox 與下方實作狀態為準

```text
Tests/
  CLI/ScreenSylphChecks.swift   # 保留 CLT 的少量相容性 smoke checks
  Unit/                         # AppState、SettingsStore
  Integration/                  # 真實媒體驗證、播放器與視窗生命週期
  UI/                           # XCTest + XCUIAutomation
  Support/                      # 確有共用需求的 fixtures／設定隔離
  Release/                      # 發布前置檢查與封裝驗證腳本
TestPlans/
  Unit.xctestplan
  Integration.xctestplan
  IntegrationGUI.xctestplan
  UI.xctestplan
```

| 測試集合 | 現有 target／工具 | 執行環境 | 預設啟用 |
|---|---|---|---|
| CLI smoke | 現有 swiftc 腳本 | CLT 或完整 Xcode，本機 | 是；保留命令列建置能力 |
| Unit | ScreenSylphUnitTests／Swift Testing，無 App host | 完整 Xcode，本機 `verify-local` | 是；不啟動 AppDelegate 或桌布 |
| Integration | ScreenSylphIntegrationTests／Swift Testing，無視窗 | 完整 Xcode，本機 `verify-local` | 主 scheme 不啟用；`verify-local` 三輪必跑 |
| IntegrationGUI | 同一 Integration target，單獨選取播放器視窗 suite | Lume macOS VM；最小 AppKit runtime 待實測 | 否；專用環境手動執行 |
| UI | ScreenSylphUITests／XCTest，測試專用 App configuration | Lume 客體已登入的 GUI session | 否；通過環境前置檢查才執行 |
| 系統／硬體 | 人工驗收清單與 Instruments | 畫面限 Lume，實體硬體項目（H2、H3）已於 2026-12-25 決定不做 | 否；不由一般 CI 發送睡眠／鎖定指令 |

Unit 與 Integration 已直接編入所需產品原始碼，不載入正式 App，也未拆 package；IntegrationGUI 的最小 AppKit runtime（測試程序內的 `NSApplication.shared`）已由 I2 的 Lume 三輪實跑證實可行，I1 的最小宿主需求已有結論（見 I1 紀錄）
CLI 入口已移至 `Tests/CLI/ScreenSylphChecks.swift`，由 `scripts/test` 編譯；現行執行方式與隔離規範見 [Tests/README](../../Tests/README.md)

## 任務與完成定義

`[x]` 代表交付物與驗收均完成，`[ ]` 代表尚未完成；有阻擋、只寫好程式或只有單次手動操作，不勾完成
每項 ID 可直接作為 issue／task 名稱；承接時填 owner、PR 與證據連結，未填即未分派

### 階段 0：基準與隔離，先行條件

- [x] P0 盤點既有測試與查核官方實務，產出本計畫及可分派任務
- [x] P1 確認程式基準與工具鏈｜責任：維護者｜依賴：PR #6 合併或等效結構
  - 交付：固定 macOS／Xcode／Swift 版本，記錄 CLI 與完整 Xcode 入口；驗收既有 CLI 測試及兩種建置仍通過
- [x] P2 建立測試資料隔離｜責任：App 啟動與 SettingsStore｜依賴：P1
  - 每例獨立 defaults suite、暫存目錄及合成媒體；UI 測試 App 使用獨立識別與顯示名稱，正式 Bundle ID／keys／顯示器識別不變
  - 測試模式在 AppState 初始化前生效，缺少必要測試設定即拒絕測試啟動，不回退正式 defaults；以專用假的 production sentinel 網域驗證未讀寫，不碰真實私人設定
  - 驗收：成功、失敗與中斷均有清理策略；重啟案例可保留同一案例的測試設定，其餘案例互不污染；Release 不接受測試專用行為
  - 2026-12-24 GUI 實證：UI 套件三輪共 21 次啟動測試 App，各用獨立 `ScreenSylphUITests.<UUID>` 網域，Dev 版設定檔修改時間早於所有測試，未被讀寫；runner 逾時被殺（中斷）後殘留的鎖、素材目錄與測試網域，依[人工清理](../qa/isolated-gui-runner.md#強制中斷後的人工清理)清除並重跑通過；正常結束每案只留空的 plist，已確認並刪除。2026-12-25 UI2 的重啟、來源遺失放回案例以同一 session UUID 重啟，確認選片與完整顯示恢復、手動暫停不保留，補上同案例重啟的 GUI 證據
- [x] P3 建立隔離 GUI 環境｜責任：測試環境／CI｜依賴：P1
  - 交付：Lume macOS VM 的建立／還原步驟、版本、GUI 登入與自動化權限、runner 標籤、執行互斥規則
  - 驗收：App 與自動化工具在同一客體執行；一般本機命令不啟動 GUI；不支援的環境明確失敗或標記阻擋，不能靜默改操控宿主
  - 驗收證據：(1) 測試程序與測試桌面在同一 Lume 客體，播放器 GUI 與 UI 套件各三輪通過；(2) 一般命令不啟動 GUI：宿主機沒有標記時 `gui-preflight.py` 回傳 2 並列出 BLOCKED，`verify-local` 對 GUI 只 `build-for-testing`；(3) 不支援環境明確失敗：preflight 與測試 `setUp` 都拒絕缺少標記或 hostname 不符，UI 與 playback 入口在鎖被占用時也明確失敗（UI3 互斥）。公開 repo 依決策不註冊 runner，「runner 標籤」只在未來部署時適用
  - 基線文字紀錄（2026-12-24，僅描述現況，未做快照或還原）：`macOS-QA`、macOS 27.3 arm64、Xcode 26.3（`/Applications/Xcode_26.3.app`）、4 CPU／8 GB、專用帳號 `qa` 已登入 GUI、Automation Mode 經負責人同意後設為免驗證（UI 套件三輪通過，新客體須重新授權）、隔離標記 `/Users/Shared/ScreenSylphUITestEnvironment.json`。重建：由管理者建立該 VM 與帳號、安裝 Xcode、依[隔離 runner 指南](../qa/isolated-gui-runner.md)配置標記，以 git bundle 經 SSH 送入原始碼。「還原」沒有實跑證據，未驗
  - 判定：勾選，但**還原步驟未實際演練**：建立／還原步驟只有文字，尚未由管理者依已核准的 VM 流程還原到乾淨基線並記錄基線 ID。最小補驗：還原後的客體跑 preflight 與一輪 UI 套件；代理不得操作磁碟，因此仍未驗。互斥鎖與中斷清理已有實證
  - 不自動變更宿主鎖定、安全、Spaces 或 Stage Manager 設定；環境變數僅是執行確認，不當成隔離保證

### 階段 1：單元測試，第一批可交付

- [x] U1 建立無宿主 Swift Testing target 與 Unit test plan｜責任：Xcode／測試基礎｜依賴：P1
  - 先加入一例 AppState 測試，確認不執行 AppDelegate、不建立選單或視窗；保留 CLT 腳本，不把完整 Xcode 變成 `build.sh` 必要條件
  - 驗收：命令列與 Xcode Test 可執行、斷言失敗回傳非零；最低支援工具鏈明載
- [x] U2 遷移並補齊規則測試｜責任：Tests/Unit｜依賴：U1、P2
  - 涵蓋舊設定讀回、保存／移除、暫停×睡眠組合、重啟不保留暫停、過期成功與失敗結果、移除／斷線／停止造成 token 失效
  - 規則只測可觀察結果；不存在檔案的真實 AVFoundation 案例移入整合測試，不宣稱純單元測試
  - 驗收：每例獨立且可單跑、並行執行不互相污染；刻意破壞一條規則時對應案例失敗，再還原；CLI 僅留相容性 smoke，避免完整雙份規則長期維護
- [x] U3 將 Unit 加入 PR CI｜責任：CI｜依賴：U2
  - 驗收：保留既有 `build` 檢查，新增 unit 執行與失敗結果附件；零案例、漏選 target 或測試失敗均不能當綠燈
  - 2026-12-24 起 GitHub 只跑 Linux `static`（[PR #59](https://github.com/timy880093/screen-sylph/pull/59)），上述 macOS 檢查改由本機 `verify-local` 執行，見 [Tests/README](../../Tests/README.md#每個-pr-必跑的檢查)

### 階段 2：整合測試，真實解碼與生命週期

- [x] I1 收斂測試替換點與媒體素材｜責任：Displays／Playback／Tests/Support｜依賴：U1、P2
  - 將暫存 runtime 檢查中有價值的案例移入版本控制；以 AVFoundation 產生橫式、直式、含音軌、損壞及無影像軌素材，記錄內容與生成方式，不提交私人影片
  - 只有需要可控非同步完成順序時才注入影片驗證 closure；真實 AVFoundation 案例仍使用正式驗證路徑
  - 驗收：素材可重建，測試無使用者絕對路徑；最小宿主需求有實測結論；不為測試改正式資料格式
  - 2026-12-24 逐項核對：橫式（`MediaFixture.video()` 預設 64×48、1920×1080）、直式（48×64、1080×1920）、含音軌（`videoWithAudio`，斷言 1 條音軌並通過正式驗證）、損壞（`Data("invalid")` 寫成 mp4，驗證拒絕）、無影像軌（`audio()` 產生 WAV，斷言無影像軌且正式驗證拒絕）皆在 `Tests/Integration`／`Tests/Support`，每例用 UUID 目錄並於釋放時刪除，可由程式重建；測試與素材沒有使用者絕對路徑，僅 UI 環境標記固定為 `/Users/Shared`。最小宿主：Unit／Integration 無 App host，IntegrationGUI 在測試程序內用 `NSApplication.shared`（I2 三輪），UI 用獨立測試 App 加關閉沙盒的 runner（UI1 三輪）。未改正式資料格式
- [x] I2 實作播放器與 controller 整合案例｜責任：Tests/Integration｜依賴：I1、P3
  - 涵蓋 readyToPlay、跨影片長度循環、暫停／繼續、暫停中換片、fit gravity、靜音、遺失檔案、無效選片保留設定與原播放器
  - 換片／移除／stop 驗證舊視窗不可見、播放項目與持有釋放；可控延遲驗證舊非同步結果不覆寫新選片
  - 驗收：以有期限的狀態等待與錯誤訊息判定，不用固定延遲保證成功；系統通知直接呼叫與真實系統事件分開命名，不能替代硬體驗收
  - 2026-12-24 已在 Lume `macOS-QA`（macOS 27.3、Xcode 26.3）對 `4335bce` 連續三輪通過 `PlaybackWindowIntegrationTests` 2 案例；首次失敗與修正見[播放整合測試](../qa/playback-integration.md#lume-客體實跑2026-12-24)。發布基準 Xcode 26.2 與 macOS 15 未驗
- [x] I3 整合 test plan 與獨立 CI job｜責任：CI｜依賴：I2
  - 完成條件（依專案決策，公開 repo 不註冊 self-hosted runner，GUI 改在本機 Lume 客體手動執行，操作見 [runner 指南](../qa/isolated-gui-runner.md#本機-lume-執行方式與紀錄2026-12-24)）：同一 commit 連續 3 次獨立執行通過，每輪保存 `.xcresult`、素材資訊及失敗診斷，重試不得掩蓋首次失敗；執行期間以共用 GUI 鎖互斥；成功、錯誤與逾時均停止播放器、關閉測試視窗並清除本例素材
  - 已交付 plan 分流、共用 GUI 鎖、C1 結果門檻、每輪日誌及素材規格快照，非 GUI 自測見[播放 QA](../qa/playback-integration.md)。`playback-gui.yml` 與 `ui-gui.yml` 因無 runner 未觸發，不當作完成證據
  - 現有證據：Lume 客體對 `4335bce` 連續三輪通過並各有獨立 `.xcresult`（見上方 I2）；正常結束後已清除 defaults 並確認無殘留鎖
  - 2026-12-25 補驗（執行 commit `a0125eb`，之後僅文件；細節與雜湊見[I3 補驗](../qa/playback-integration.md#i3-補驗2026-12-25)）：(1) 三輪 `.xcresult`、日誌與 summary／tests JSON 另取回宿主機 ignored 的 `build/guest/evidence/i3/`，文件記錄檔名與 SHA-256，只存本機不提交；(2) 兩個真實測試程序（不同 DerivedData）競爭，先到者通過、後到者在建立視窗前以鎖錯誤失敗，結束後鎖釋放；(3) 斷言失敗、拋錯、條件逾時與 Xcode 逾時中止，皆已逐例核對無視窗、程序、鎖與素材，defaults 清空；強制中斷（`SIGKILL`）殘留鎖、素材與 defaults，依[人工清理](../qa/isolated-gui-runner.md#強制中斷後的人工清理)處理後下一輪通過；(4) 同 commit 重新連續三輪首次即通過
  - 勾選範圍：本機 Lume 客體、Xcode 26.3、macOS 27.3；發布基準 Xcode 26.2 與 macOS 15 未驗，GitHub 手動 workflow 因無 runner 未觸發，不在範圍。互斥與中斷涵蓋 playback 入口，UI 入口已由 UI3 補驗
  - 第一次互斥嘗試與前三案的視窗檢查因我方注入／檢查方式有誤作廢並重做，原證據保留；無產品問題

### 階段 3：UI 測試，先驗證可操作性

- [x] UI1 建立選單列 App 的 XCUIAutomation 可行性案例｜責任：MenuBar／Tests/UI｜依賴：P2、P3、U1
  - 先做啟動→開測試 App 選單→讀螢幕項目→結束，再各做一次開啟／取消選片與無效素材提示；確認 LSUIElement、NSStatusItem 與原生 NSOpenPanel 能被測試 runner 存取
  - 必要時加穩定 accessibility identifier；不用座標、動態檔名或陣列 index 當主要定位方式
  - 驗收：在 VM 連續 3 次通過且沒有正式 App 誤操作；失敗時記錄 AX tree／版本並另開阻擋 task，不回退操控使用者桌面、不重複開檔案瀏覽器
  - 2026-12-24 結果：Lume 客體（macOS 27.3、Xcode 26.3）同一 commit `af49cb4` 連續三輪、每輪 7 案全過；開選單、`open-panel` 取消、有效 MP4、無效檔案提示且保留原影片皆可操作，客體無正式版 App。首次失敗根因、xcresult 與 SHA-256 見[UI1 實跑紀錄](../qa/isolated-gui-runner.md#ui1-實跑紀錄2026-12-24)。依賴 P3 的還原實證尚缺，不影響本項可行性結論
- [x] UI2 實作關鍵使用者流程｜責任：Tests/UI｜依賴：UI1、I2
  - 前提：I2、UI1 已通過（2026-12-24）；原生選檔以 `open-panel` 與固定檔名操作，兩次原生選檔的案例自設時限
  - 案例：空白啟動、原生選片成功、取消保留原片、無效檔案提示且保留有效設定、換片、完整／填滿、暫停／繼續、移除、選單結束與重啟恢復
  - 重啟前後使用同一個測試網域；必要 fixture seed 只作前置條件，不能冒充 UI 選片成功
  - 預覽回歸：檔案放回原路徑或同路徑內容替換後重新選片，畫面確實刷新；載入中關閉／換片不發布舊縮圖
  - 驗收：實際經選單／對話框動作，核對可見狀態與必要播放證據；只保存合成影片與測試桌面的截圖；逾時停止該例並清理測試 App
  - 2026-12-25 結果：`95aaf10` 在 Lume 客體連續三輪、每輪 13 案（原 7 案＋新增 6 案）全過，首次執行即通過。新增案例涵蓋換片、完整／填滿（設定、選單、預覽與桌布畫面同步）、暫停／繼續、由設定移除（選單移除項目只驗證啟用狀態）、結束後以同一 session 重啟恢復、來源遺失後放回（內容已替換）與同路徑內容替換的預覽刷新。播放證據以桌布視窗存在與桌面取樣的純色畫面為準；暫停是否停止解碼黑箱看不到，由 IntegrationGUI 覆蓋
  - **自動測試缺口**：「載入中關閉設定或換片不發布舊縮圖」XCUITest 無法可靠製造載入中，未以 sleep 猜測，較低層保護見[實跑紀錄](../qa/isolated-gui-runner.md#ui2ui3-實跑紀錄2026-12-25)
  - 2026-12-25 手動補驗：用極多片段的合成 MP4 讓載入自然耗時，在 Lume VM 驗證預覽載入中換片、關閉設定後不發布舊縮圖、不殘留載入狀態（VM 模擬），見[驗收紀錄](../qa/lume-vm-acceptance.md#2026-12-25-進行中操作補驗檢查中載入中)
- [x] UI3 建立專用 UI job 與操作指南｜責任：CI／QA｜依賴：UI2
  - 工具交付：手動 `ui-gui.yml`、共用 GUI concurrency、工具鏈核對、每輪日誌與既有結果門檻；[操作契約](../qa/isolated-gui-runner.md#手動-ui-job-操作契約)明定 SHA 審查與首次失敗停止
  - 完成條件與 I3 一致（公開 repo 不註冊 runner，改在本機 Lume 客體執行 UI suite）：連續三輪、保存 `.xcresult`、同一 GUI session 互斥、每例清理。不得因 workflow 或操作指南已交付而直接勾選，以下結果為實跑證據
  - 2026-12-25 結果：同一 commit `95aaf10` 完整 UI 套件三輪獨立通過並保存 `.xcresult`；UI 與 playback 入口互斥雙向實跑（後到者 0.1 秒內明確失敗、未啟動測試 App，先到者不受影響）；注入失敗確認 xcresult 含環境與 App AX 附件；每輪與每次實驗後核對無殘留程序、鎖、素材與測試視窗。數據與 SHA-256 見[實跑紀錄](../qa/isolated-gui-runner.md#ui2ui3-實跑紀錄2026-12-25)。是否自動執行（PR 或排程）不在此範圍，未受信任 PR 不自動執行
  - 驗收：同一 GUI session 不並行跑多份測試，失敗有 `.xcresult`／截圖／原因；不支援的 case 明列 blocked，不能全部 skip 後宣稱通過

### 階段 4：系統、硬體與效能驗收

- [x] H1 在 Lume 客體測 Spaces／Stage Manager／滑鼠穿透｜責任：QA｜依賴：UI3
  - 前置：依[隔離 runner 指南](../qa/isolated-gui-runner.md)確認環境與排他使用；記錄 owner、commit、OS／設備、合成素材及原有 Spaces 數量與顯示器各自 Spaces 設定、Stage Manager 開關與桌面項目顯示設定，沒有環境或 UI3 未驗收即 blocked
  - 操作：在測試桌面準備可移除的 Finder 測試檔，於 Stage Manager 開啟／關閉兩種狀態各往返至少兩個 Spaces，開啟時另切換視窗群組；每次切換前後確認影片仍位於桌面背景、桌面圖示與一般視窗在其上方，所有受測 Spaces 都可見桌布
  - 滑鼠穿透：每種上述狀態下點選桌面測試檔、拖曳至另一位置並以空白桌面拖曳框選，確認 Finder 收到操作且桌布未搶焦點；若設定隱藏桌面項目，先記錄並於測試環境顯示項目後執行，不將不可操作算通過
  - 證據與還原：保存各狀態切換前後的實際桌面合成畫面及 Finder 操作錄影或逐步觀察紀錄，對應動作、預期與結果；視窗屬性斷言或單獨擷取桌布視窗不算通過。正常結束或失敗都停止測試 App、移除本次測試檔，按測前記錄還原系統設定並核對；未還原或未測項目明列，原始證據僅存 ignored build/ 或 /tmp
  - 進度：2026-12-25 已在 Lume 客體的雙螢幕（虛擬第二螢幕）手動驗證 Spaces 切換、Stage Manager 開啟與桌面右鍵、圖示選取穿透，結果見[雙螢幕驗收](../qa/lume-vm-acceptance.md#2026-12-25-雙螢幕-dev-版驗收vm-模擬)。2026-12-25 已補驗 Stage Manager 開關各往返兩個 Spaces、切換視窗群組、桌面拖曳與框選，以及螢幕 2 的全螢幕、獨立 Spaces、Stage Manager 與雙螢幕遮蔽暫停，全數通過，見[H1 補驗](../qa/lume-vm-acceptance.md#2026-12-25-h1-桌面整合補驗vm-模擬)。操作內容已完成，UI3 於同日完成，依賴解除，因此勾選。範圍限定「VM 模擬、第二螢幕為虛擬」：螢幕 2 副螢幕角色的合成畫面無法擷取，全為虛擬螢幕，沒有實體顯示器的驗證
- [ ] H2 螢幕與電源管理實機驗收（不做，2026-12-25 決定）｜責任：QA／硬體操作人員｜依賴：I3、UI3
  - 狀態：不勾選，原條目保留作紀錄。實體拔插、驗證中斷線、整機睡眠與鎖定從未驗證，不代表通過；其他任務不再依賴本項，公開發布前需重新決定是否補做
  - 操作、通知取證與每例還原依[H2 實機程序](../qa/display-power-acceptance.md)；目前沒有專用設備，程序交付不等於驗收完成
  - 案例：兩台實體螢幕獨立播放、播放中拔插、驗證中斷線、螢幕睡眠與整機睡眠分開測、手動暫停與播放兩種狀態、鎖定／解鎖後恢復
  - VM 模擬進度（不算 H2）：2026-12-25 已在 Lume 客體以虛擬螢幕確認雙螢幕獨立播放、模擬拔插（播放中與手動暫停）、螢幕睡眠喚醒。實體拔插、驗證中斷線、整機睡眠與鎖定仍待驗
  - 驗收：每例記錄裝置／OS、前後狀態與通知證據；模擬通知不算實機通過；畫面測試限 Lume，客體無法驗證的硬體情境明列阻擋
- [ ] H3 建立資源基準與回歸門檻（不做，2026-12-25 決定）｜責任：效能／QA｜依賴：I3、H2
  - 狀態：不勾選，原條目保留作紀錄。沒有實機 CPU、記憶體與耗電基準，也沒有回歸門檻，不宣稱省電；公開發布前需重新決定是否補做
  - 固定影片、解析度、顯示器數量與量測時間，用 Instruments 記錄 CPU、記憶體、能源與反覆換片後的資源趨勢
  - 驗收：以首輪有效量測訂門檻並記錄工具版本，不先捏造數值，不把 VM 效能當實機基準

## 分派與完成門檻

建議順序：P1 → P2／P3／U1 → U2 → U3；之後 I1 → I2 → I3 與 UI1 可依依賴分派，UI2 → UI3 → H1（H2、H3 2026-12-25 決定不做，不在順序內）
P2 與 U1 若同時執行，先分清 App 啟動／設定與 Xcode 專案檔的修改 ownership；多個任務修改 pbxproj 或 CI 時由單一負責人整合

每個 task 的交付記錄至少包含：owner、PR、執行命令、OS／Xcode、結果附件、未測／阻擋原因
checkbox 由對應 PR 驗收後更新；不同 case 的通過不能互相替代，硬體缺席不算通過
產品碼或建置修改仍須 `zsh build.sh`、對應測試與最新 `static`／`scripts/verify-local` 通過；文件修改執行 `git diff --check`

本計畫將 ROADMAP 第 3 階段的測試機制提前分批導入，以支援第 1 階段驗收；Swift 6 遷移、設定介面與 MVVM 決策不綁在測試任務內

## 定案後收尾順序

此批只收尾 ROADMAP 與必要測試；以下責任為承接角色，未填 owner 的任務尚未分派，不能視為已排入某人的執行時程

- [x] D1 技術決策文件定案｜owner：main session｜交付：[PR #17](https://github.com/timy880093/screen-sylph/pull/17)
  - 架構責任、Swift 6 邊界、框架分工、每 PR 集合與非 CI 驗收規則寫入所屬文件；驗證連結、空白與共享設定忽略規則，不代表產品驗收完成
- [x] C1 自動核對測試集合與 PR 差異｜責任：CI／測試維護者｜owner：C1 CI worker｜交付：[PR #18](https://github.com/timy880093/screen-sylph/pull/18)
  - `test-xcode` 核對必要 suite 名稱；故意漏選其中一個 suite、其餘案例通過時仍須失敗，不用固定總案例數判定
  - CI 的空白檢查改為比較 PR base／head；main push 也需有明確比較範圍，不能只檢查乾淨 checkout
  - 驗收：`python3 scripts/test-gates-test.py` 重現正常結果、suite 遺漏但其他案例成功、空 suite／skip／fail 與已提交空白錯誤；實際格式與必要 suite 執行由 PR CI 的 Xcode 26.2 結果確認
  - 證據：[CI run 46486010720](https://github.com/timy880093/screen-sylph/actions/runs/46486010720)（實作 `2b0a570`，macOS 15.8.2／Xcode 26.2）：`build`／`integration`、Unit 9 項、Integration 三輪各 11 項、mutation 與自測通過；附件保存真實 summary／tests JSON 與 xcresult，案例數僅記錄結果，不作固定門檻
  - 本機 macOS 15.7.4／CLT Swift 6.2.3：`zsh build.sh`、`zsh scripts/test`、4 項自測與 `git diff --check` 通過，共享專案設定未被忽略；完整 Xcode 由上述 CI 驗證。wt-review 獨立 tech lead＋QA 審查無 blocking finding，合併仍核對 [PR 最新 checks](https://github.com/timy880093/screen-sylph/pull/18/checks)
  - C1 未執行 GUI、硬體或本機映像操作；C2 後續交付見下項，其餘未驗收項目維持未完成
- [x] C2 強制兩個合併檢查｜責任：repo 維護者｜owner：C2 保護設定 worker｜交付：[PR #19](https://github.com/timy880093/screen-sylph/pull/19)
  - 2026-12-01 02:53（Asia/Taipei）讀回 main：required checks 由 `[(build,15368)]` 變為 `[(build,15368),(integration,15368)]`，兩者皆綁定 GitHub Actions；來源由 main `6835069` 的 check-runs 核對
  - 僅以 [追加端點](https://docs.github.com/en/rest/branches/branch-protection#add-status-check-contexts) `POST /repos/timy880093/screen-sylph/branches/main/protection/required_status_checks/contexts` 送出 `{"contexts":["integration"]}`，不回寫整份 checks，以免覆蓋並行新增項目
  - 前後完整 protection JSON 僅 `required_status_checks.contexts`／`checks` 陣列有差異，原 checks 與 app 綁定皆保留；排除兩陣列後，以 `json.dumps(sort_keys=True,separators=(",",":"))` 正規化的 SHA-256 均為 `0bf5c27fb9828ad31a2f65b7ac57c8298bc1d5c9525eb65cbdd44d85835f88bc`
  - 其餘保護未變：strict false、enforce_admins true、PR review count 0；dismiss_stale_reviews、require_code_owner_reviews、require_last_push_approval、required_signatures、required_linear_history、allow_force_pushes、allow_deletions、block_creations、required_conversation_resolution、lock_branch、allow_fork_syncing 均 false；含繼承規則的 rulesets 前後皆 `[]`
  - 查核：`gh api repos/timy880093/screen-sylph/branches/main/protection`、`gh api 'repos/timy880093/screen-sylph/rulesets?includes_parents=true'`；遠端設定不隨 Git 版本回復，日後調整需重新讀回核對
  - 驗證：wt-review 獨立 tech lead＋CI／QA 執行前審查無 blocking，證據路徑描述已修正並於寫入前重取快照；`git diff --check` 通過，11 個共享 Xcode／config／test plans 追蹤檔均未被忽略。此項不包含 GUI、硬體或產品驗收，合併仍須最終文件審查與 [PR 最新 `build`／`integration`](https://github.com/timy880093/screen-sylph/pull/19/checks) 成功
- [x] V1 補齊縮圖生成中取消測試｜責任：Settings／Tests/Integration｜owner：V1 preview worker｜交付：[PR #21](https://github.com/timy880093/screen-sylph/pull/21)／[PR #23](https://github.com/timy880093/screen-sylph/pull/23)
  - 有效素材先確認能產生影格，再控制或觀察生成已開始後取消；只接受明確取消結果並設定完成期限，不能 catch 任意錯誤即通過
  - 記錄底層生成停止與資源釋放的證據；若只能證明不回傳／不發布結果，停止延遲仍標未驗收，不據此宣稱洩漏或立即停止
  - 發現真實失敗才修正產品取消路徑；畫面關閉／換片的 publication 驗收歸 UI2，不以函式測試代替
  - 已補：相同合成素材成功控制組、AVFoundation 真實影格 callback 直接取消、正常完成原影格，不使用人工閘門或 sleep 猜進度，僅接受 `CancellationError`
  - 已補本機 probe 證據：函式結束、已進入 callback 全部結束、generator 確實被觀察後弱參照歸零；記錄取消到各觀察點的時間，不設效能門檻，正式測試仍須最新 PR CI 驗證
  - 2026-12-25 補齊底層量測：取消不會中斷已送出的單格，做完該格即停，素材檔關閉最慢為 1080p 29 ms、4K 74 ms。取消 600 次後，本程序與解碼服務的資源未比正常完成 600 次累積更多，刻意保留 generator 與解碼 session 的對照組則明顯增加
  - 新增 `repeatedCancellationClosesSourceFile`，50 輪生成中取消後素材檔須在期限內關閉；持有 generator、不取消、移除取消檢查三種破壞均會失敗。未發現洩漏，產品程式未修改
  - 範圍限 M4、macOS 27.3 與合成 H.264，未量 HEVC、HDR 與其他機型。數據、對照與限制見[設定介面驗收](../qa/settings-interface.md#取消後的底層停止與資源釋放)

C1／C2／V1 已完成（C2 的 required checks 已於 2026-12-24 後換成 `static`，見 [Tests/README](../../Tests/README.md#規範與自動強制的落差)）；P3、UI1–UI3、H1 已於 2026-12-25 勾選（P3 還原步驟未演練、UI2 載入中取消沒有自動測試但已於 VM 手動補驗；H2／H3 已於 2026-12-25 決定不做）
不以這份決策或程式已寫好勾選 GUI／硬體／效能；完整選片流程已由 UI2 三輪驗證；載入中取消與選片檢查中移除／斷線已於 2026-12-25 在 VM 手動補驗（遲到結果為推定，見[驗收紀錄](../qa/lume-vm-acceptance.md#2026-12-25-進行中操作補驗檢查中載入中)），沒有自動測試

## 第一批實作進度

整合 PR：[#12](https://github.com/timy880093/screen-sylph/pull/12)；驗證 run：[46411249150](https://github.com/timy880093/screen-sylph/actions/runs/46411249150)

整合 owner：核心結構與測試 worker；基準、命令、環境與實際結果見 [整合驗證](../qa/testing-foundation.md)
第一批 #6／#7／#8 已由 PR12 合入 main `5a703f3`，以下保留交付邊界，第二批變更見文末

| 任務 | 已交付範圍 | 未完成／驗證門檻 |
|---|---|---|
| P1 | CLT 與完整 Xcode 入口、main 發布基準、Debug／Release 與 Universal CI | 兩種建置與 CLI 通過；IDE Run 於 2026-12-25 在 Lume VM 實測：預設偵錯器 Run 因 LLDB 崩潰未通過，停用偵錯器的 Run 可啟動與停止，見[驗收紀錄](../qa/lume-vm-acceptance.md#2026-12-25-階段-1-收尾補驗xcode-run-與選片檢查中移除)，仍列待驗 |
| P2 | UUID defaults／素材、假 production sentinel、同 session 重啟及清理、測試啟動拒絕無效設定 | 無 GUI 路徑由 Unit 驗證；GUI 啟動、中斷與清理已於 2026-12-24 在 Lume 客體由 UI 套件三輪實證，已勾；同案例重啟的 GUI 案例已由 UI2 補上 |
| U1／U3 | 無宿主 Unit、獨立 Integration、非零案例與失敗結果附件 | 本次提交須通過 CI；原有完成定義維持 |
| U2 | 規則測試、過期成功／失敗、斷線／移除／停止、CLI 收斂與 mutation 腳本 | Unit 平行執行與 mutation 通過，新增 controller 案例由無視窗 Integration 驗證 |
| I1／I2／I3 | 媒體、真實延遲競態、預覽與 GUI 播放器測試；無視窗三輪、GUI 手動 workflow | 無視窗範圍見第二批證據；2026-12-24 起 GUI 播放器已在 Lume 客體三輪通過，I2 勾選；I3 改以本機 Lume 執行為完成條件，2026-12-25 補驗後勾選，I1 於 2026-12-24 逐項核對素材與最小宿主後勾選 |
| P3／UI1–UI3／H1–H3 | UI 僅編譯、GUI preflight 與發布／效能準備已整合 | P3 以同客體 GUI 三輪與拒絕證據勾選，還原步驟未演練；UI1–UI3 已三輪通過，H1 在 VM 模擬（第二螢幕為虛擬）完成並勾選；H2／H3 2026-12-25 決定不做，實體硬體與耗電沒有驗證過 |

操作契約見 [Tests/README.md](../../Tests/README.md)；標記不等於真正隔離，禁止在工作 Mac 建立標記以跳過限制

## 第二批整合

整合 PR：[#16](https://github.com/timy880093/screen-sylph/pull/16)，owner：設定／播放整合 worker；精確基準、命令與 CI 見 [整合驗證](../qa/settings-playback-integration.md)

- [x] Swift 6、Observation 設定介面、預覽與媒體測試的整合 CI：Unit 9 項、Integration 三輪各 11 項、mutation 與 GUI 僅編譯通過
- [x] GUI 共享鎖兩測試 target 接線、無 GUI 跨程序競爭與釋放自測
- [x] 產品 GUI／設定視窗、最小 AppKit runtime、播放器生命週期與隔離 GUI 三輪驗收：播放器生命週期與三輪已於 Lume 客體完成（見 I2），產品 GUI／設定視窗由 UI1–UI3 於 2026-12-24／25 三輪通過；P3 還原步驟未演練；載入中取消與選片檢查中移除／斷線已於 VM 手動補驗，無自動測試

P1／U1–U3 延續第一批完成狀態；P3、UI2、UI3 與 H1 已於 2026-12-25 勾選並寫明限制，H2／H3 於 2026-12-25 決定不做，不以工具已交付或 GUI 編譯通過代替驗收
