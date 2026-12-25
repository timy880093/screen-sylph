# 隔離 GUI runner 操作與交接

## 交付邊界

已交付唯讀配置檢查、測試入口共用鎖與手動 isolated-playback／isolated-ui workflows；已有 Lume macOS VM `macOS-QA`，播放器 GUI 已於 2026-12-24 在該客體連續三輪通過（見[本機 Lume 執行方式](#本機-lume-執行方式與紀錄2026-12-24)）。UI1 已於 2026-12-24 三輪通過（見[UI1 實跑紀錄](#ui1-實跑紀錄2026-12-24)），UI2、UI3 於 2026-12-25 三輪通過並補驗互斥與失敗附件（見[UI2／UI3 實跑紀錄](#ui2ui3-實跑紀錄2026-12-25)）；P3 的還原步驟未實際演練；公開 repo 依決策不註冊 self-hosted runner，下方 runner、標籤與 workflow 內容僅在未來改變決策時適用
依[畫面測試環境](../../Tests/README.md#畫面測試環境)確認 Lume 客體後，在客體內執行以下命令只會讀取配置，缺少條件回傳 2，不會啟動 App、自動化工具或改動權限

```sh
python3 scripts/gui-preflight.py
PYTHONDONTWRITEBYTECODE=1 python3 scripts/gui-preflight-test.py
```

檢查項目：macOS、既有標記格式／hostname、目前 console 使用者、非 root、完整 Xcode 入口及 foundation 腳本是否存在
GitHub 靜態檢查依副檔名分開檢查 Python 與 shell 語法並略過目錄；共享鎖自測由 `scripts/verify-local` 執行，兩者都不執行 GUI preflight 或 GUI 測試
回傳 0 僅表示這些配置吻合；不能證明 Lume 客體身分、桌面解鎖、自動化權限、互斥或最低版本相容，須依下表驗收
標記與環境變數都只是操作確認，不是安全邊界；工具不接受替換標記路徑或偽造 hostname 的參數

## 環境管理者準備與還原

| 步驟 | 必要證據與限制 |
|---|---|
| 分配環境 | 記錄 Lume 客體名稱、管理者與存取方式，確認沒有使用者工作資料；找不到環境即 blocked |
| 建立／還原 | VM 由管理者依已核准的虛擬化平台流程建立或還原到乾淨基線，記錄基線 ID；本指南不提供磁碟建立、掛載、抹除指令，代理不得操作磁碟 |
| 工具鏈 | Lume 客體內備妥 macOS 15+、發布基準 Xcode 26.2，記錄 `sw_vers`、`uname -m`、`xcodebuild -version` 與 commit；版本依 config/build.env 與測試基礎驗收 |
| GUI 與權限 | 在該環境登入專用帳號，確認 GUI 可操作；管理者只在該環境核准測試需要的自動化權限，不改宿主安全、鎖定、睡眠或輔助使用設定 |
| 隔離證據 | 記錄 App 與 XCTest runner 都在同一 Lume 客體執行的證據；遠端控制工作 Mac、不同 Bundle ID 或獨立 defaults 不算桌面隔離 |
| 標記 | 隔離確認後才依 foundation 的 `Tests/README.md` 配置 `/Users/Shared/ScreenSylphUITestEnvironment.json`；不得在工作 Mac 建立標記來使檢查通過 |
| runner | 現行不註冊。若日後決定部署，建議標籤 `self-hosted`、`macOS`、`screensylph-isolated-gui`；標籤也不證明隔離，需對應上述環境記錄 |
| 互斥 | 每個 GUI 環境只配置一個 runner service；以環境 ID 作為所有 GUI jobs 共用的 concurrency group，`cancel-in-progress: false`；人工測試須先停止派工並確認無執行中 job，再獨占該環境 |

UI `setUpWithError` 與 `PlaybackWindowIntegrationTests` 在啟動測試 App／建立 AppKit 視窗前，透過同一 `GUIExclusiveAccess` 原子建立 `/tmp/ScreenSylph-GUI-tests.lock`；取得失敗直接報錯，不跳過或進入 GUI
鎖由測試程序持有至本例 GUI 清理結束，直接 Xcode Test、另一個 xcodebuild 或不同 DerivedData 都無法繞過；腳本只做 preflight，不另持有同一路徑鎖
正常／拋錯會釋放鎖；程序強制中止可能留鎖，管理者確認沒有測試程序或測試 App 後才可清除，不自動搶鎖
適用範圍為這兩個已接線的測試入口，不阻止手動啟動 App、其他未接線工具或蓄意移除鎖；同機不同案例可輪流取得鎖，但不能同時進入 GUI 區段
`playback-gui.yml` 與 `ui-gui.yml` 僅手動觸發，共用 `screensylph-isolated-gui` concurrency group 且不取消執行中工作；兩者使用同一組 runner 標籤，所有後續 GUI workflow 都必須遵守相同部署要求
`zsh scripts/test-gui-lock` 用 UUID 暫存鎖與子程序驗證 UI／playback 兩方向競爭、拒絕後原持有者仍持鎖、正常與拋錯釋放，完全不載入 AppKit；本身不能當作實際 GUI 的互斥或中斷清理驗收。playback 入口的真實競爭、失敗與逾時清理、強制中斷已於 2026-12-25 在 Lume 客體實跑，見[I3 補驗](playback-integration.md#i3-補驗2026-12-25)
開始前仍須確認沒有手動或其他工具占用 GUI；若無法確認排他使用，維持 blocked
不在持有持久權限的 self-hosted runner 自動執行未受信任 PR，第一階段僅人工審核 commit 後觸發

## 首次執行與結果

1. 將測試基礎與本工具整合至同一 commit，在隔離環境內跑唯讀檢查；版本與權限仍需人工核對
2. 只有環境管理者完成上述驗收及互斥確認後，才在該環境內依 `Tests/README.md` 執行 `SCREENSYLPH_UI_TESTS=1 zsh scripts/test-xcode UI`
3. 保存 commit、環境 ID／基線、macOS／Xcode、起迄時間、命令、退出碼與 `build/test-results/*.xcresult`；截圖只含合成素材與測試桌面，失敗記錄 AX tree 或存取阻擋原因
4. 首次失敗不以重試覆蓋；連續三次獨立通過才記為初始穩定性證據，零案例／全部 skip 不能算通過；目前 UI smoke 不代表原生選片或完整流程完成
5. 正常結束確認測試 App 已退出；中斷時由管理者僅結束該次測試程序，按本次 session UUID 定向處理測試網域與素材，保留結果，不使用全域 kill 或刪除正式設定，步驟見[強制中斷後的人工清理](#強制中斷後的人工清理)
6. 若無法確認中斷後清理，停止接受新工作；VM 交回管理者按既有基線還原，不自動重置或繼續測試

缺少 `.xcresult`（例如啟動前即失敗）須留下命令輸出與原因，不得捏造附件或算成功
Spaces、Stage Manager 等畫面操作僅限 Lume 客體。實體拔插、睡眠、鎖定與 GPU 效能若無法在客體驗證，保留待驗；H2／H3 已於 2026-12-25 決定不做，不安排實機

## 強制中斷後的人工清理

`SIGKILL`、斷電或關閉終端機會讓測試程序來不及清理，會留下 `/tmp/ScreenSylph-GUI-tests.lock`、`ScreenSylphMedia-<UUID>` 素材目錄與 `ScreenSylphTests.<UUID>` defaults；視窗隨程序消失。`xcodebuild` 會自動重啟測試程序，但重啟後仍被殘留鎖擋下，這是不自動搶鎖的設計，不是新的失敗原因
1. 確認沒有屬於本次的 `xcodebuild`、`xctest` 程序，也沒有測試視窗；只以 PID 結束自己啟動的程序
2. 移除鎖：`rmdir /tmp/ScreenSylph-GUI-tests.lock`
3. 刪除本次新出現的 `$TMPDIR/ScreenSylphMedia-<UUID>` 與 `~/Library/Preferences/ScreenSylphTests.<UUID>.plist`；只刪能對應到本次測試時間的項目，不動 `ScreenSylph Dev`、正式 App 的網域
4. 重新執行一輪確認通過，再開始新一輪計算
正常結束的每個 GUI 案例也會留下一個沒有 key 的 `ScreenSylphTests.<UUID>.plist`，確認無 key 後可一併刪除。不要從 SSH 對 Terminal 下 `osascript`：會觸發自動化授權視窗，授權只能由使用者處理

## 手動 UI job 操作契約

現行未觸發：沒有 runner，UI1–UI3 已在本機 Lume 客體手動三輪通過，以下為日後部署 runner 時的契約，現行改在本機 Lume 客體手動執行
由維護者審查確切 commit（含 workflow、腳本與測試），QA／PR 作者於 UI 變更驗收及發布候選版執行；環境初次啟用先確認 UI1 可行性，UI2 完整流程已於 2026-12-25 交付
未確認 runner 已部署在 Lume 客體且可用前，不得觸發 workflow 空等 runner；工具合併不代表環境已部署；本機 Lume 客體的 UI1–UI3 結果見下方各實跑紀錄

1. 管理者完成上方環境與權限驗收，核對 repository runner 為 online、idle 且標籤吻合，確認沒有手動測試占用桌面；無法確認即 blocked
2. 維護者準備指向已審查 commit 且不再改動的分支／標籤，記錄完整 SHA；不得把未受信任 PR ref 派到持久 runner，也不要在審查後移動 ref
3. 手動執行 `gh workflow run ui-gui.yml --ref <已審查且固定的分支或標籤>`；workflow 須先存在預設分支，沒有 runner 時不執行此命令
4. 用 `gh run list --workflow ui-gui.yml` 找到本次 run，再以 `gh run view <run-id> --json headSha,event,status,conclusion,url` 核對 `event` 為 `workflow_dispatch`、`headSha` 等於審查 SHA，並比對 artifact 日誌的 `git rev-parse HEAD`；不符就停止該 run，結果不得採信
5. job 以程序級 `DEVELOPER_DIR` 選取 config/build.env 的 Xcode，透過 `worktree-setup --release` 核對 Xcode build、Swift 與 SDK，再走 `test-xcode UI` 的唯讀 preflight、序列執行及既有結果檢查；零案例、skip、漏 MenuBarUITests、失敗或取消均不算通過
6. 每次 dispatch 只跑一輪、不重試；初始穩定性需同一 SHA 連續三次獨立成功，每輪結束並確認清理後才派下一輪，首次失敗即停並保留證據，修復後以新紀錄重新驗收，不用重跑掩蓋失敗
7. 下載 `ui-gui-results-<run-id>-<attempt>`，保存每輪 UUID `.xcresult`、同名 `.log`、成功後的 summary／tests JSON 與工具鏈日誌；XCTest 失敗環境／App AX 附件位於 xcresult，細節見 Tests/README.md。啟動前失敗可能沒有 xcresult，應保留日誌與 Actions 失敗原因；中斷仍依上方清理規則處理

僅上傳測試輸出，不上傳私人影片、正式設定或憑證；本機證據放 ignored `build/` 或 `/tmp`，不提交 raw QA。job 未新增 PR 自動執行、夜間排程、runner 安裝或權限升級

## 本次盤點與阻擋（2026-11-30）

- 分支基準：`origin/main` 的 `3b8369c`，參照 `origin/feat/testing-foundation` 的 P3／UI3 與 `Tests/README.md`；已納入測試基礎整合分支，共同計畫由整合者維護
- 本機為 arm64、macOS 15.7.4（24G517），選用 `/Library/Developer/CommandLineTools`；`xcrun xcodebuild -version` 回傳 72，沒有可用完整 Xcode
- 本機未有隔離標記；PATH 未找到 `tart`、`prlctl`、`VBoxManage`，兩個 Applications 目錄未見 UTM／Parallels／VMware；僅代表本次檢查範圍未發現可用 macOS VM，不代表遠端設備不存在
- GitHub repository runners API 回傳 `total_count: 0`，未提供專機／VM 的管理者、資產 ID 或連線資料；遠端環境未驗證，不能將工作 Mac 當替代環境
- 已交付：唯讀配置檢查、記憶體資料自我測試、操作與還原交接步驟
- 執行證據：`PYTHONDONTWRITEBYTECODE=1 python3 scripts/gui-preflight-test.py` 三組測試通過，`python3 scripts/gui-preflight.py` 回傳 2 並列出阻擋，`zsh build.sh` 通過 native development 產物驗證；`git diff --check` 通過，共享專案與 `config/build.env` 未被忽略
- 阻擋：實際專機／VM、完整 Xcode、GUI 權限與同環境證據及互斥部署；foundation 入口已整合，UI 執行前會呼叫本 preflight
- 未驗收：任何 GUI 執行、實際權限提示、UI job／互斥效果、中斷清理／還原與三次穩定性；沒有操作宿主桌面或建立隔離標記

環境交接後需補上資產／基線 ID、管理者、版本、runner 標籤、互斥配置、執行結果附件與未測原因，再由主整合者更新共同計畫；不要僅因本文件合併勾選 P3／UI3

## 本機 Lume 執行方式與紀錄（2026-12-24）

公開 repository 不註冊 self-hosted runner，GUI 測試改由維護者在客體內手動執行；GitHub 手動 workflow 因此未觸發
1. 在宿主機建好 commit，將 git bundle 經 SSH 傳進客體並 clone，核對客體 `git rev-parse HEAD` 與要宣稱的 commit 相同
2. 正常結束客體正在執行的 Dev 版，確認程序已退出且沒有 `/tmp/ScreenSylph-GUI-tests.lock`
3. 客體 SSH 無法提供 GUI session，改由客體 Terminal 開啟 `.command`，內容為設定 `DEVELOPER_DIR` 後執行 `SCREENSYLPH_PLAYBACK_GUI=1 zsh scripts/test-playback-gui`，輸出寫到客體檔案再取回
4. 每輪獨立執行、每輪看 `EXIT` 與結果檢查，首次失敗保留後才修正；結束後結束 Terminal，清除 `ScreenSylphTests.*` 的空 defaults 檔，重新開啟 Dev 版
環境：`macOS-QA`、macOS 27.3、arm64、Xcode 26.3；`/bin/hostname` 大小寫與標記不同曾使 preflight 誤擋，已修正為不分大小寫。三輪結果、案例數與耗時見[播放整合測試](playback-integration.md#lume-客體實跑2026-12-24)
未驗：基線還原／還原紀錄仍未驗收。playback 入口的互斥競爭與強制中斷清理已於 2026-12-25 實跑（[I3 補驗](playback-integration.md#i3-補驗2026-12-25)），UI 入口的互斥與失敗附件見[UI2／UI3 實跑紀錄](#ui2ui3-實跑紀錄2026-12-25)

## UI1 實跑紀錄（2026-12-24）

環境：`macOS-QA`、macOS 27.3、arm64、Xcode 26.3（17C529）。Automation Mode 於 2026-12-25（台北時間）經專案負責人同意，在客體桌面執行 `automationmodetool enable-automationmode-without-authentication` 開啟，之後免驗證；新建或還原的客體須重新取得同意並執行，還原設定改用 `disable-automationmode-without-authentication`。以客體 Terminal 開 `.command` 執行 `SCREENSYLPH_UI_TESTS=1 zsh scripts/test-xcode UI`，每次前先結束 Dev 版並確認沒有互斥鎖。客體沒有正式版 App，Dev 版的設定檔（`local.timmy.mp4wallpaper.dev`）修改時間早於所有測試，測試只寫入 `ScreenSylphUITests.<UUID>` 網域
- 首次（`09b8dc9`，xcresult `UI-F253E43B-A48A-4CA9-9508-602B700A99D6`）三案皆 `notIsolated`。根因：runner 內 `ProcessInfo.hostName` 為 `QAdexunijiqi.local`，標記為小寫，測試用區分大小寫比對（preflight 早已不分大小寫）；該呼叫在 runner 內還卡約 35 秒
- 接著依序遇到並修正：runner 沙盒導致 `mkdir /tmp/ScreenSylph-GUI-tests.lock` 回 `EPERM`（改為只對 UI 測試 runner 關閉沙盒，產品不受影響）；macOS 27 的選單列項目是 `StatusItem` 而非 `MenuBarItem`；選單項目標題含副標題，改用 AX 自動提供的 selector（`chooseVideo:`、`clearVideo:`、`toggleFit:`），不需新增 identifier 或產品旁路
- 無效檔案案例要兩次原生選檔，約 59–65 秒，超過原 60 秒上限被中止（中止後留下鎖、測試網域，依人工清理處理）。慢的原因：選單點擊與每個面板操作的合成事件各等約 5 秒閒置，輸入約 100 字元路徑約 4.5 秒，不是流程卡住。上限放寬為 120 秒，只有該案自設 120 秒
- 區域網路授權視窗：第一輪迭代測試（沙盒已關、`gethostname` 已用）進行到選檔時出現「要允許「ScreenSylphUITests-Runner」尋找區域網路上的裝置嗎？」，代理未點選並停止。代理正常關機並重開 VM 後該視窗消失（沒有人按允許或不允許），之後 PR head 的單案、整套與三輪皆未再出現（每輪結束後查 layer 8 視窗為空）。觸發原因未確定：該次視窗出現時已不呼叫 `ProcessInfo.hostName`，無法歸因於它；視為 macOS 27 首次由 runner 觸發的一次性事件，若再出現須停下由管理者處理

三輪（commit `af49cb489487e384e5b0da6ce98a790dc29cb00f`，之後僅文件變更；每輪 7 案全過、0 skip、`test-xcode` 結果檢查通過）。xcresult 只存本機，SHA-256 為該目錄 `tar` 檔雜湊：

| 輪 | xcresult | SHA-256 |
|---|---|---|
| 1 | `UI-FC773389-7B0B-46D4-A88F-3B400A632875` | `50373241c6259918f142fe5d2e9547725d69b40651a5567c22bde4a59fb7640b` |
| 2 | `UI-3B9666C2-D46D-46B6-99F3-7A1D7DCE3F0A` | `b7cc786c946a28bc26e22de07a543657ec6c9ea671eca9fab2787328b9785b35` |
| 3 | `UI-6228D65A-1EF9-4048-B4A0-81C63044D4C9` | `afcadb669fef2bdd04e9cb3ba4fcdeebc693126f0306526700489b09b244e028` |

各輪單案耗時（秒）：選單／結束 4.8–10、開選單 4–9、取消 19.7–25、有效 MP4 27.8–28、無效檔案 59–65、設定快捷鍵 11.9–22、設定暫停 29。每輪結束均無殘留鎖與素材目錄；每案留下一個無 key 的 `ScreenSylphUITests.<UUID>.plist`，確認為空後刪除。證據（log、summary／tests JSON、xcresult tar）在本機 `build/guest/evidence/ui1/`，不提交

可存取性結論：LSUIElement App 的 `StatusItem` 與選單、原生 `open-panel`（`CancelButton`、`OKButton`、`PathTextField`，經 ⌘⇧G 輸入完整路徑）、NSAlert 文字都能被 runner 存取；有效檔選取後選單項目標題變為「更換影片…, 目前：<檔名>」，無效檔出現「無法使用這支影片」並保留原影片。UI2 陷阱：成功判定用選單項目標題與固定檔名，不用座標；兩次選檔的案例要自設時限；runner 逾時被殺會留下鎖，須依人工清理後再跑

## UI2／UI3 實跑紀錄（2026-12-25）

環境：`macOS-QA`、macOS 27.3、arm64、Xcode 26.3（17C529）、單一 16:10 虛擬螢幕。測試程式 commit `95aaf10`，其後只改文件。每次啟動前已結束客體的 Dev 版（只能以 PID 送 `SIGTERM`，沒有走選單；設定檔修改時間與大小前後不變）並確認沒有鎖；全部結束後已重新開啟 Dev 版。證據（`.xcresult`、日誌、summary／tests JSON、核對輸出）只存本機 ignored 的 `build/guest/evidence/ui2/`，不提交；SHA-256 為各 `.xcresult` 目錄 `tar` 檔的雜湊。Xcode 會在 UI 測試失敗時自動附加整個桌面的螢幕錄影與事件截圖，xcresult 因此含桌面內容，只存本機

### UI2 案例與觀察方式

沿用 `MenuBarUITests` 的輔助函式，以純色合成影片（`MediaFixture.video(color:)`，48×96、1:2）判斷可見畫面，每步以 `XCTContext` 命名。新增 6 案，單案 38–69 秒（單案上限 120 秒）：

| 案例 | 流程 | 可見證據 |
|---|---|---|
| 換片後移除 | 選紅→換藍→由設定的按鈕移除（選單的移除項目只驗證啟用／停用，同樣呼叫 `clearVideo`，沒有單獨點擊案例） | 設定檔名與預覽顏色換新、桌布視窗恆為 1 個；移除後設定回「尚未設定影片」、選單回「選擇 MP4…」且移除／完整顯示停用、桌布視窗為 0 |
| 完整／填滿 | 選洋紅→選單切完整→設定開關切回填滿 | 設定開關值、預覽左緣顏色（填滿有色、完整為黑）與桌面取樣的洋紅比例（完整降到填滿的一半以下，之後恢復）同步 |
| 暫停／繼續 | 選單暫停→設定繼續→暫停中由設定移除 | 設定按鈕與選單標題互相同步，暫停時桌布視窗仍在 |
| 重啟 | 完整顯示加暫停後由選單結束，同一 session 重啟 | 桌布視窗恢復、檔名與完整顯示恢復、暫停不保留（按鈕回「暫停全部播放」） |
| 來源遺失 | 結束→移走檔案→重啟→放回已換成藍色的檔案→重試 | 遺失時提示「等待原本的影片來源」、無預覽與桌布視窗；重試後預覽變藍、桌布視窗恢復 |
| 同路徑替換 | 選紅→同路徑內容換成藍→重新選同一路徑 | 預覽由紅變藍，不沿用舊縮圖 |

觀察方式的限制：選單項目的勾選狀態 AX 看不到，完整顯示以設定開關判斷；預覽與桌布以 `XCUIScreen` 桌面截圖在算出的位置取樣（元素截圖在此 OS 回傳寬度正確但高度為整個桌面的區域，故不用；填滿時預覽的 AX 範圍原本被撐到約 1130 pt 高，已於[預覽 AX 範圍修正](#預覽-ax-範圍修正2026-12-25)修掉，現在直接用 AX 範圍取樣）；桌布為沒有標題的無邊框 AX 視窗，不另加 identifier。桌布取樣只看比例（洋紅在原桌面幾乎不存在），不設絕對門檻
**未能黑箱觀察**：暫停後是否真的停止解碼、循環與播放進度，仍由 [IntegrationGUI](playback-integration.md) 覆蓋，沒有加產品旁路
**XCUITest 缺口**：載入中關閉設定或換片不發布舊縮圖。合成影片解碼只要數毫秒，黑箱 UI 沒有可靠的「載入中」外部訊號可暫停或拉長，不以 sleep 猜測，所以沒有自動測試。較低層保護：`VideoPreviewTests` 的生成中取消與重複取消釋放、`AppStateTests` 的過期 token，以及同路徑刷新的 revision 案例
**畫面層補驗**：同日改用極多片段的 fragmented MP4 讓真實載入自然耗時，在 VM 內手動操作，預覽載入中換片與關閉設定後沒有發布舊縮圖、沒有殘留載入狀態（VM 模擬），細節與限制見[驗收紀錄](lume-vm-acceptance.md#2026-12-25-進行中操作補驗檢查中載入中)。這是手動驗收，沒有納入 UI 自動測試

### UI3：三輪

`SCREENSYLPH_UI_TESTS=1 zsh scripts/test-xcode UI`，每輪獨立、首次執行即通過，每輪 13 案、0 skip，`check-test-results.py` 通過；每輪結束核對無鎖、素材目錄、程序與測試視窗，測試網域只剩無 key 的空 plist（確認後刪除）

| 輪 | 測試耗時（秒） | xcresult | SHA-256 |
|---|---|---|---|
| 1 | 472 | `UI-25FF6E07-71D6-44B5-9E6D-CD0756C71CB4` | `187a2b40b8fe8cd0de04d8c484f5bfe3628876a5abf82ced88f3baf4988d0758` |
| 2 | 490 | `UI-F056E084-F5BA-417A-B3BE-2ECFD3A1D447` | `d9a687479e6a935fdc89f823e3d20168c2ffdebf26647c54bbb761c3c4eb4ef9` |
| 3 | 498 | `UI-53EFE4DF-3EB5-4E5E-A0CD-87323928E576` | `726c6a6e6d5672993d7a18b91443d8f02850048203bb6412d551c0e36b647c99` |

### UI3：UI 與 playback 入口互斥（雙向）

持鎖方的等待只注入在客體暫存 clone（獨立 DerivedData），不提交，完成後已刪除 clone；後到方是未修改的 `95aaf10`

| 方向 | 先到（持鎖） | 後到 | 結果 |
|---|---|---|---|
| playback 先 | playback 取得鎖後多等 50 秒 | 完整 UI 套件，A 取得鎖 0 秒後啟動 | 後到 13 案各在 0.07–0.16 秒失敗，錯誤為 `File exists`（鎖被占用），退出碼 65；13 份「UI 失敗環境」附件都記「測試 App launch 已返回: false」，沒有 App AX 附件，監看期間沒有測試 App 程序。先到 2／2 通過、退出碼 0。證據：`IntegrationGUI-370C32DD…`／`d554e86a786a54ed`、`UI-FB25AC89…`／`33a507f31d3173f3` |
| UI 先 | UI 的 `testMenuListsDisplays` 持鎖並在測試 App 啟動後多等 70 秒 | 完整 playback GUI，A 取得鎖 0 秒後啟動 | 後到 2 案在建立視窗前失敗（`MediaIntegrationTests.swift` 的 `requireIsolatedGUI`，`File exists`），退出碼 65；先到通過。證據：UI 持鎖方 `A.xcresult`／`c1c5e9069edaec70`、`IntegrationGUI-9DA783DC…`／`b4d610dd1c1a27ad` |

兩個方向結束後鎖都已釋放，無素材、程序與測試視窗殘留。另有一次非預期的重疊：前一輪迭代還在跑時又啟動了單案實驗，被鎖擋下（`File exists`），沒有干擾前一輪，該實驗不計入任何結果

### UI3：失敗附件與清理

在暫存 clone 加入一個選片、開設定後 `XCTFail` 的案例：退出碼 65，xcresult 含「UI 失敗環境」（macOS 27.3、測試建置 Xcode 2630／17C529、XCTest 16.0、launch 已返回: true）與「測試 App AX」（54 行，含設定視窗、`inject.mp4`、預覽與各控制項），另有 Xcode 自動附加的螢幕錄影與事件截圖。失敗後無鎖、素材目錄、程序與測試視窗，網域只剩空 plist。證據：`F.xcresult`／`57f38f9886af68ab`

### 首次失敗與迭代（皆為提交前的暫存版本，不計入三輪）

- 預覽取樣位置錯誤：填滿時預覽的 AX 框高約 1130 pt（未裁切版面），取樣點落在框外，多案回報顏色為其他。當時改以螢幕比例由框中心推算可見區域，之後已改為修產品並移除此繞路，見[預覽 AX 範圍修正](#預覽-ax-範圍修正2026-12-25)；元素截圖也因高度為整個桌面而放棄
- 完整顯示的桌布比例：我多加了「比例大於底線 0.01」的下限，實測為 0.0078（原桌面被其他視窗遮住大半，可見桌布集中在左右兩側，完整顯示時為黑邊）而逾時，屬測試設計錯誤。改為只要求降到填滿的一半以下
- 其後以最終 commit 重新計算三輪，三輪均首次即通過

## 預覽 AX 範圍修正（2026-12-25）

填滿模式下預覽的 AX 範圍被撐到約 1130 pt 高（螢幕 1440x900 應為 565x353），外層卡片同高，畫面看起來正常。在 `macOS-QA`（Xcode 26.3）以 `testFitToggleSyncsMenuSettingsPreviewAndWallpaper` 加入「AX 寬高比符合螢幕比例」斷言後重現：修正前 `預覽 AX 範圍 (429.0, -67.5, 565.0, 1130.0)`、比例 0.5 對 1.6。

- 根因：`.fill` 的圖片在版面上溢出容器，只靠 `.clipped()` 與 `clipShape` 裁畫面，AX 範圍仍依溢出後的版面計算。影片為 1:2，寬 565 故高 1130。已排除的做法（皆實測仍為 1130）：把內容改放 `Color.black.overlay`、圖片加 `.accessibilityHidden(true)`、圖片加 `.drawingGroup()`
- 修正：填滿時先把 `CGImage` 裁成容器比例（`VideoPreview.cropped`），再以容器比例的 `.fit` 顯示，不再有溢出；取整造成的不到 1 像素誤差由容器比例吸收，不會在邊緣露出黑線（由程式推算，1440x900 剛好整除，畫面無法實測）。畫面外觀、AX 標籤與 identifier 不變；無視窗測試 `fillCropMatchesContainerAspectRatio`（4 組）與不可整除比例 1512/982 的 `fillCropWithNonDivisibleRatioStaysWithinRounding` 覆蓋裁切尺寸
- `previewTone(atX:)` 的螢幕比例推算已移除，直接用預覽 AX 範圍取樣
- 修正後單案通過；審查後再改為以容器比例顯示，並在該版重跑完整 UI 集合：13 案、0 skip 通過一輪（483 秒，`check-test-results.py` 通過）
- 外觀對照：只有填滿有修正前後的設定視窗截圖，兩者一致（截圖取自審查前的版本，之後的容器比例改動未重拍，1440x900 剛好整除）。完整顯示只有修正後截圖（中間洋紅、左右黑邊），修正前因該次在填滿步驟已失敗而沒有有效對照
- 證據只存本機 ignored 的 `build/guest/evidence/ax-frame/`，不提交
