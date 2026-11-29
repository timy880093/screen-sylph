# 分階段測試導入計畫

研究日期：2026-11-29｜狀態：第一批測試架構實作中，隔離 GUI／實機階段尚未開始

## 範圍與基準

本計畫以 PR #6 的 `6061e51` 程式結構為導入基準；計畫分支由 `origin/main` 的 `c2a281f` 建立，實作任務須待該結構合併或確認等效基準後開工
目前主分支尚未具有以下全部測試入口，不能將 PR 內的能力標成主分支已完成

- PR #6 已有 `Tests/main.swift` 與 `scripts/test`，涵蓋設定格式、過期選片、影片驗證失敗及播放狀態組合
- 該測試混合狀態規則與 AVFoundation 失敗路徑，尚非獨立的單元／整合／UI 測試 targets
- CI 會建置 CLI、Xcode Debug／Release 並執行現有 assert 測試，尚無正式 `xcodebuild test` 流程
- 本機 22 項 runtime 檢查與原生 AX 操作只是驗收證據；暫存工具沒有納入可重現的測試套件
- 測試副本的 Bundle ID／UserDefaults 隔離只能保護資料，不能隔離宿主桌面、鍵盤焦點、螢幕睡眠或鎖定

計畫原始版本僅制定工作項目；後續實作進度見文末，不以框架已建立宣告既有功能驗收完成

## 研究結論與專案決策

| 一手來源 | 可採用的實務 | 本專案決策 |
|---|---|---|
| [Apple Testing](https://developer.apple.com/documentation/xcode/testing) | 大量快速且隔離的單元測試，較少整合測試及關鍵 UI 流程；Swift Testing 與 XCTest UI 測試分工 | 先保護狀態與設定，再測真實播放器，最後才做 GUI；不以 UI 測試取代所有規則測試 |
| [Apple Test plans](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback) | 用 test plan 選擇不同測試集合與配置 | 建立 Unit、Integration、UI 三個計畫，預設只跑 Unit；硬體驗收不放進一般 test action |
| [Swift Testing 並行控制](https://developer.apple.com/documentation/testing/parallelization) | 預設並行；suite 的 serialized 不會阻止其他 suite 同時執行 | 每個案例有獨立 defaults／暫存路徑；UI 與會建立視窗的測試在專用 runner 整批互斥，不能只靠 MainActor 或 serialized |
| [XCUIApplication](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication) 與 [等待元素](https://developer.apple.com/documentation/xcuiautomation/xcuielement/waitforexistence(timeout:)) | 透過啟動參數／環境安排前置條件，等待可觀察狀態 | 以條件與期限等待 UI／解碼結果，不用固定 sleep 猜完成；失敗保存結果，不無限重試 |
| [macOS agent App state](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication/state-swift.property) | agent App 的前景狀態有例外 | 選單列 App 先做可行性驗證，不把 runningForeground 或一般視窗存在當唯一啟動條件 |
| [Apple macOS VM](https://developer.apple.com/documentation/virtualization/running-macos-in-a-virtual-machine-on-apple-silicon) | Apple silicon 可執行 macOS 客體 | GUI runner 與 App 都放在 VM 內；VM 不作為實體顯示器、GPU 效能與真實電源管理的替代證據 |

成熟專案的實作對照（固定查核版本，未執行其測試）：

- [CodeEdit Test Plan](https://github.com/CodeEditApp/CodeEdit/blob/fa2aebd86373211c78626074b53ab75010767575/CodeEditTestPlan.xctestplan) 分列 unit／UI targets 並明列 skippedTests；[workflow](https://github.com/CodeEditApp/CodeEdit/blob/fa2aebd86373211c78626074b53ab75010767575/.github/workflows/tests.yml) 使用 self-hosted macOS runner。本專案借鏡測試集合與阻擋透明化，不複製整套 CI 或額外依賴
- [UTM 測試指南](https://github.com/utmapp/UTM/blob/3d4b8d8cb1ce93a8b1a9610695c12487685f0c15/Tests/README.md) 分開 unit、UI 與 VM lifecycle，採測試識別及獨立 DerivedData；[測試啟動保護](https://github.com/utmapp/UTM/blob/3d4b8d8cb1ce93a8b1a9610695c12487685f0c15/Platform/UTMTestSupport.swift) 限制 DEBUG／測試 Bundle ID 才接受測試行為。本專案借鏡啟動前隔離，不複製容器清理機制

以上為官方能力與本專案取捨，並非 Apple 規定必須採用某個目錄、MVVM 或測試數量比例
不為測試引入架構框架或獨立 package；只在真實案例需要控制外部依賴時，以少量初始化參數或 closure 增加替換點

## 目標結構與執行邊界

以下目錄與 targets 已建立於測試架構分支；是否驗收完成以 checkbox 與下方實作狀態為準

```text
Tests/
  CLI/main.swift                 # 保留 CLT 的少量相容性 smoke checks
  Unit/                         # AppState、SettingsStore
  Integration/                  # 真實媒體驗證、播放器與視窗生命週期
  UI/                           # XCTest + XCUIAutomation
  Support/                      # 確有共用需求的 fixtures／設定隔離
TestPlans/
  Unit.xctestplan
  Integration.xctestplan
  UI.xctestplan
```

| 測試集合 | 預定 target／工具 | 執行環境 | 預設啟用 |
|---|---|---|---|
| CLI smoke | 現有 swiftc 腳本 | CLT、本機或 CI | 是；保留命令列建置能力 |
| Unit | ScreenSylphUnitTests／Swift Testing，無 App host | 完整 Xcode、本機或 CI | 是；不啟動 AppDelegate 或桌布 |
| Integration | ScreenSylphIntegrationTests／Swift Testing；需要 AppKit runtime 時使用最小測試宿主 | 專用 macOS runner；建立視窗的案例限定 VM／測試 Mac | 否；CI 獨立 job |
| UI | ScreenSylphUITests／XCTest，測試專用 App configuration | VM 內已登入的 GUI session 或專用測試 Mac | 否；通過環境前置檢查才執行 |
| 系統／硬體 | 人工驗收清單與 Instruments | 專用實機，明確安排時段 | 否；不由一般 CI 發送睡眠／鎖定指令 |

Unit 優先將必要的既有 Swift 檔加入無宿主 target，避免載入正式 App；先以小實驗確認編譯與執行方式，不為了 `@testable import` 預先抽 package
整合宿主不得自動還原正式設定或建立正式桌布；是否需要宿主由 I1 實測決定
搬移 `Tests/main.swift` 時同步更新 `scripts/test`、Xcode references、CI 與文件路徑

## 任務與完成定義

`[x]` 代表交付物與驗收均完成，`[ ]` 代表尚未完成；有阻擋、只寫好程式或只有單次手動操作，不勾完成
每項 ID 可直接作為 issue／task 名稱；承接時填 owner、PR 與證據連結，未填即未分派

### 階段 0：基準與隔離，先行條件

- [x] P0 盤點既有測試與查核官方實務，產出本計畫及可分派任務
- [ ] P1 確認程式基準與工具鏈｜責任：維護者｜依賴：PR #6 合併或等效結構
  - 交付：固定 macOS／Xcode／Swift 版本，記錄 CLI 與完整 Xcode 入口；驗收既有 CLI 測試及兩種建置仍通過
- [ ] P2 建立測試資料隔離｜責任：App 啟動與 SettingsStore｜依賴：P1
  - 每例獨立 defaults suite、暫存目錄及合成媒體；UI 測試 App 使用獨立識別與顯示名稱，正式 Bundle ID／keys／顯示器識別不變
  - 測試模式在 AppState 初始化前生效，缺少必要測試設定即拒絕測試啟動，不回退正式 defaults；以專用假的 production sentinel 網域驗證未讀寫，不碰真實私人設定
  - 驗收：成功、失敗與中斷均有清理策略；重啟案例可保留同一案例的測試設定，其餘案例互不污染；Release 不接受測試專用行為
- [ ] P3 建立隔離 GUI 環境｜責任：測試環境／CI｜依賴：P1
  - 交付：VM 或專用 Mac 的建立／還原步驟、版本、GUI 登入與自動化權限、runner 標籤、執行互斥規則
  - 驗收：App 與自動化工具在同一客體執行；一般本機命令不啟動 GUI；不支援的環境明確失敗或標記阻擋，不能靜默改操控宿主
  - 不自動變更宿主鎖定、安全、Spaces 或 Stage Manager 設定；環境變數僅是執行確認，不當成隔離保證

### 階段 1：單元測試，第一批可交付

- [x] U1 建立無宿主 Swift Testing target 與 Unit test plan｜責任：Xcode／測試基礎｜依賴：P1
  - 先加入一例 AppState 測試，確認不執行 AppDelegate、不建立選單或視窗；保留 CLT 腳本，不把完整 Xcode 變成 `build.sh` 必要條件
  - 驗收：命令列與 Xcode Test 可執行、斷言失敗回傳非零；最低支援工具鏈明載
- [ ] U2 遷移並補齊規則測試｜責任：Tests/Unit｜依賴：U1、P2
  - 涵蓋舊設定讀回、保存／移除、暫停×睡眠組合、重啟不保留暫停、過期成功與失敗結果、移除／斷線／停止造成 token 失效
  - 規則只測可觀察結果；不存在檔案的真實 AVFoundation 案例移入整合測試，不宣稱純單元測試
  - 驗收：每例獨立且可單跑、並行執行不互相污染；刻意破壞一條規則時對應案例失敗，再還原；CLI 僅留相容性 smoke，避免完整雙份規則長期維護
- [x] U3 將 Unit 加入 PR CI｜責任：CI｜依賴：U2
  - 驗收：保留既有 `build` 檢查，新增 unit 執行與失敗結果附件；零案例、漏選 target 或測試失敗均不能當綠燈

### 階段 2：整合測試，真實解碼與生命週期

- [ ] I1 收斂測試替換點與媒體素材｜責任：Displays／Playback／Tests/Support｜依賴：U1、P2
  - 將暫存 runtime 檢查中有價值的案例移入版本控制；以 AVFoundation 產生橫式、直式、含音軌、損壞及無影像軌素材，記錄內容與生成方式，不提交私人影片
  - 只有需要可控非同步完成順序時才注入影片驗證 closure；真實 AVFoundation 案例仍使用正式驗證路徑
  - 驗收：素材可重建，測試無使用者絕對路徑；最小宿主需求有實測結論；不為測試改正式資料格式
- [ ] I2 實作播放器與 controller 整合案例｜責任：Tests/Integration｜依賴：I1、P3
  - 涵蓋 readyToPlay、跨影片長度循環、暫停／繼續、暫停中換片、fit gravity、靜音、遺失檔案、無效選片保留設定與原播放器
  - 換片／移除／stop 驗證舊視窗不可見、播放項目與持有釋放；可控延遲驗證舊非同步結果不覆寫新選片
  - 驗收：以有期限的狀態等待與錯誤訊息判定，不用固定延遲保證成功；系統通知直接呼叫與真實系統事件分開命名，不能替代硬體驗收
- [ ] I3 整合 test plan 與獨立 CI job｜責任：CI｜依賴：I2
  - 驗收：專用環境串行跑視窗／播放器套件，保存 `.xcresult`、素材資訊及失敗診斷；連續 3 次獨立執行通過作為初始穩定性門檻，重試不得掩蓋首次失敗；成功、錯誤與逾時均停止播放器、關閉測試視窗並清除本例素材

### 階段 3：UI 測試，先驗證可操作性

- [ ] UI1 建立選單列 App 的 XCUIAutomation 可行性案例｜責任：MenuBar／Tests/UI｜依賴：P2、P3、U1
  - 先做啟動→開測試 App 選單→讀螢幕項目→結束，再各做一次開啟／取消選片與無效素材提示；確認 LSUIElement、NSStatusItem 與原生 NSOpenPanel 能被測試 runner 存取
  - 必要時加穩定 accessibility identifier；不用座標、動態檔名或陣列 index 當主要定位方式
  - 驗收：在 VM 連續 3 次通過且沒有正式 App 誤操作；失敗時記錄 AX tree／版本並另開阻擋 task，不回退操控使用者桌面、不重複開檔案瀏覽器
- [ ] UI2 實作關鍵使用者流程｜責任：Tests/UI｜依賴：UI1、I2
  - 案例：空白啟動、原生選片成功、取消保留原片、無效檔案提示且保留有效設定、換片、完整／填滿、暫停／繼續、移除、選單結束與重啟恢復
  - 重啟前後使用同一個測試網域；必要 fixture seed 只作前置條件，不能冒充 UI 選片成功
  - 驗收：實際經選單／對話框動作，核對可見狀態與必要播放證據；只保存合成影片與測試桌面的截圖；逾時停止該例並清理測試 App
- [ ] UI3 建立專用 UI job 與操作指南｜責任：CI／QA｜依賴：UI2
  - 先手動觸發於隔離 runner，確認穩定再考慮 PR 自動執行；未受信任 PR 不自動在有持久權限的 self-hosted runner 執行
  - 驗收：同一 GUI session 不並行跑多份測試，失敗有 `.xcresult`／截圖／原因；不支援的 case 明列 blocked，不能全部 skip 後宣稱通過

### 階段 4：系統、硬體與效能驗收

- [ ] H1 在隔離桌面測 Spaces／Stage Manager／滑鼠穿透｜責任：QA｜依賴：UI3
  - 驗收：切換前後以實際桌面合成畫面與 Finder 操作驗證；單獨擷取桌布視窗不算通過；記錄系統設定並在測後還原
- [ ] H2 專用實機測螢幕與電源管理｜責任：QA／硬體操作人員｜依賴：I3、UI3
  - 案例：兩台實體螢幕獨立播放、播放中拔插、驗證中斷線、螢幕睡眠與整機睡眠分開測、手動暫停與播放兩種狀態、鎖定／解鎖後恢復
  - 驗收：每例記錄裝置／OS、前後狀態與通知證據；模擬通知不算實機通過；只於約定時段的測試 Mac 操作，沒有設備則明列阻擋
- [ ] H3 建立資源基準與回歸門檻｜責任：效能／QA｜依賴：I3、H2
  - 固定影片、解析度、顯示器數量與量測時間，用 Instruments 記錄 CPU、記憶體、能源與反覆換片後的資源趨勢
  - 驗收：以首輪有效量測訂門檻並記錄工具版本，不先捏造數值，不把 VM 效能當實機基準

## 分派與完成門檻

建議順序：P1 → P2／P3／U1 → U2 → U3；之後 I1 → I2 → I3 與 UI1 可依依賴分派，UI2 → UI3 → H1／H2 → H3
P2 與 U1 若同時執行，先分清 App 啟動／設定與 Xcode 專案檔的修改 ownership；多個任務修改 pbxproj 或 CI 時由單一負責人整合

每個 task 的交付記錄至少包含：owner、PR、執行命令、OS／Xcode、結果附件、未測／阻擋原因
checkbox 由對應 PR 驗收後更新；不同 case 的通過不能互相替代，硬體缺席不算通過
產品碼或建置修改仍須 `zsh build.sh`、對應測試與 CI `build` 通過；文件修改執行 `git diff --check`

本計畫將 ROADMAP 第 3 階段的測試機制提前分批導入，以支援第 1 階段驗收；Swift 6 遷移、設定介面與 MVVM 決策不綁在測試任務內

## 第一批實作進度

實作 PR：[#8](https://github.com/timy880093/screen-sylph/pull/8)，依賴結構 PR #6 與計畫 PR #7；尚未合併，不變更前述正式功能驗收狀態

| 任務 | 已交付範圍 | 未完成／驗證門檻 |
|---|---|---|
| P1 | 本機 CLT、CI macOS 15／Xcode 16.4；保留 Swift 5 語言模式 | 前置 PR 尚未合併；未完成最低 Xcode 版本矩陣 |
| P2 | 獨立 defaults、UUID 媒體目錄、測試 App 識別、啟動前拒絕無效 session；正式 Release 不編入測試設定 | GUI runner 的啟動／中斷／清理仍待隔離環境驗證 |
| P3 | UI 指令與 runner 的環境檢查、配置操作文件 | 未建立 VM，未配置登入桌面／權限，不勾完成 |
| U1／U2 | 無宿主 target、狀態與設定案例、啟動隔離案例；8 個單元測試已在 CI 通過 | U1 完成；U2 尚未完成 mutation 驗證與舊 CLI 重複案例收斂 |
| U3 | PR CI 執行 Unit、保存結果並拒絕零案例／skip；結果檢查的正常／零案例／skip／失敗分支已驗證 | 已完成；新提交仍須重新通過 CI |
| I1／I2／I3 | 無視窗真實 H.264 生成／解碼、有效／損壞／遺失檔案選片、移除／停止 token 失效；獨立 CI job | 未實作含音軌／無影像軌素材、實際播放器循環與視窗釋放、可控延遲競態、連續 3 次穩定性門檻 |
| UI1 | 隔離測試 App、空白選單與退出 smoke、CI 僅 build-for-testing | 未執行 UI、未驗證原生選片對話框與提示，不勾完成 |
| UI2／UI3／H1–H3 | 無 | 等隔離環境及前置案例完成再導入 |

實際命令與環境契約見 [Tests/README.md](../../Tests/README.md)；建立標記不等於真正隔離，禁止在工作 Mac 建立標記以跳過限制

第一批執行證據：[CI run 46268239229](https://github.com/timy880093/screen-sylph/actions/runs/46268239229) 的 Unit 步驟通過 8 例、Integration job 通過 4 例；該 run 的後續 UI 編譯因新提交被取消，不列為 UI 編譯通過。最新整體結果以 PR checks 為準
