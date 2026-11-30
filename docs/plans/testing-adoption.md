# 測試導入計畫

任務狀態在本文件維護；框架與操作依 [Tests/README](../../Tests/README.md)，架構依 [ARCHITECTURE](../../ARCHITECTURE.md)，研究依據見[測試研究](../research/xcode-testing-standard.md)

## 定案後收尾順序

先完成 V1；P3 可同時準備，環境就緒後依 I1–I3 → UI1–UI3 → H1–H3 驗收。缺隔離環境保持阻擋，不擴入 BACKLOG

- [ ] V1 補齊縮圖生成中取消測試｜責任：Settings／Tests/Integration｜owner：V1 preview worker（測試已補，停止延遲／資源量測未完成）｜交付：[PR #21](https://github.com/timy880093/screen-sylph/pull/21)
  - 有效素材先確認能產生影格，再控制或觀察生成已開始後取消；只接受明確取消結果並設定完成期限，不能 catch 任意錯誤即通過
  - 記錄底層生成停止與資源釋放的證據；若只能證明不回傳／不發布結果，停止延遲仍標未驗收，不據此宣稱洩漏或立即停止
  - 發現真實失敗才修正產品取消路徑；畫面關閉／換片的 publication 驗收歸 UI2，不以函式測試代替
  - 已補相同合成影片／composition 的成功控制組，AVFoundation 影格 callback 已開始且函式仍未完成才取消，放行後 5 秒內僅接受 `CancellationError`；只加可選 composition 測試接點，未改取消行為
  - 底層停止與解碼資源釋放尚無量測證據，V1 保持未完成；案例會放行影格，因此不代表取消可立即中斷解碼，證據與限制見[設定介面驗收](../qa/settings-interface.md#生成中取消的證據邊界)

### 已完成前置工作

- [x] D1 技術決策文件定案｜owner：main session｜交付：[PR #17](https://github.com/timy880093/screen-sylph/pull/17)
- [x] C1 自動核對測試集合與 PR 差異｜責任：CI／測試維護者｜owner：C1 CI worker｜交付：[PR #18](https://github.com/timy880093/screen-sylph/pull/18)
- [x] C2 強制兩個合併檢查｜責任：repo 維護者｜owner：C2 保護設定 worker｜交付：[PR #19](https://github.com/timy880093/screen-sylph/pull/19)

C1／C2 證據見文末；文件定案、工具交付或 GUI 僅編譯不算產品驗收

## 任務與完成定義

`[x]` 代表交付物與驗收均完成，`[ ]` 代表尚未完成；有阻擋、只寫好程式或只有單次手動操作，不勾完成
每項 ID 可直接作為 issue／task 名稱；承接時填 owner、PR 與證據連結，未填即未分派

### 階段 0：基準與隔離，先行條件

- [x] P0 盤點既有測試與查核官方實務，產出本計畫及可分派任務
- [x] P1 確認程式基準與工具鏈｜責任：維護者｜依賴：PR #6 合併或等效結構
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
- [x] U2 遷移並補齊規則測試｜責任：Tests/Unit｜依賴：U1、P2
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
  - 預覽回歸：檔案放回原路徑或同路徑內容替換後重新選片，畫面確實刷新；載入中關閉／換片不發布舊縮圖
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

## 交付紀錄

每項任務由對應 PR 驗收後更新 checkbox；交接附 owner、PR、命令、OS／Xcode、結果附件及未測原因。多項工作涉及 pbxproj／CI 時，由單一負責人整合

| 交付 | 證據與邊界 |
|---|---|
| 測試基礎 | [PR #12](https://github.com/timy880093/screen-sylph/pull/12)、[驗證紀錄](../qa/testing-foundation.md)；P1／U1–U3 完成，P2 僅無 GUI 隔離通過 |
| 設定／播放整合 | [PR #16](https://github.com/timy880093/screen-sylph/pull/16)、[驗證紀錄](../qa/settings-playback-integration.md)；無視窗測試通過，GUI 最小 runtime／循環／釋放與三輪驗收未完成 |
| GUI 環境 | [配置與交接](../qa/isolated-gui-runner.md)；檢查工具已交付，P3／UI3 仍未驗收 |
| 發布／效能 | [準備與採樣](../qa/release-performance-readiness.md)；H1–H3 與正式發布未驗收 |

### C1 測試門檻驗證

[PR #18](https://github.com/timy880093/screen-sylph/pull/18)／[CI run](https://github.com/timy880093/screen-sylph/actions/runs/46486010720) 通過必要 suite、零案例／skip／fail 拒絕及已提交差異檢查；未執行 GUI／硬體驗收

### C2 保護設定查核

[PR #19](https://github.com/timy880093/screen-sylph/pull/19)：2026-12-01 追加 integration 為 required check，與 build 皆綁 GitHub Actions（app_id 15368）；其餘保護未變，含管理員、strict false、rulesets 空。遠端設定不隨 Git 回復，調整前須重新讀回

早期研究、完整查核與各批基準保留於[當時版本](https://github.com/timy880093/screen-sylph/blob/3082a1de61931d73d2e68a0eb5ed8cd3be47359c/docs/plans/testing-adoption.md)，不在現行計畫重複維護
