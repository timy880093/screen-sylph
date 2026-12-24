# 專案開發規則

- 文件與註解使用繁體中文，僅記錄專案特有的決策、限制與操作，避免重述程式碼
- 保留既有 Bundle ID、設定 key 與顯示器識別方式；更動時必須提供設定遷移，不能讓既有選片失效
- 選片驗證失敗不得覆寫有效設定；非同步結果不得套用到已過期的選片操作
- 桌布視窗不得攔截桌面滑鼠操作；換片、移除螢幕與結束 App 時需停止播放並釋放資源
- 不加入帳號、遙測或影片上傳；不得提交私人影片、使用者設定或簽章憑證
- 拆檔依現有責任逐步進行，保留命令列建置；有實際重用需求才抽出 package，不預先導入架構框架
- 開發依 `ARCHITECTURE.md` 的已採用決策分工；新增畫面共用既有狀態與操作流程，不另建保存／播放控制路徑

## 目錄命名與路徑

- 先依 [目錄與責任](ARCHITECTURE.md#目錄與責任)找現有位置。新目錄要能從名稱判斷功能或用途，不為單純分層建立同名巢狀目錄，也不以 `Misc`、`Other`、`Utils` 收納無關檔案
- `ScreenSylph/` 放產品原始碼，`ScreenSylph.xcodeproj/` 是 Xcode 專案套件，兩者同層保留。不要再包一層 `ScreenSylph/`，也不要把產品檔案放進專案套件
- 產品與測試子目錄用英文大駝峰命名，如 `MenuBar`、`Playback`，通用縮寫保留 `UI`、`CLI`。工具、設定與文件沿用 `scripts/`、`config/`、`docs/` 的小寫慣例，保留 Xcode 與 GitHub 的既定路徑
- 產品測試與共用測試程式放 `Tests/`，發布驗證腳本放 `Tests/Release/`，共享測試計畫放 `TestPlans/`。工具自測指令與 Python 自測檔跟隨工具放在 `scripts/`
- Swift 檔案以主要型別命名，多型別或純函式檔以共同職責命名。使用 `@main` 的入口以型別命名，如 `ScreenSylphChecks.swift`，保留 `main.swift` 給使用頂層程式碼的入口
- Shell 指令、Python 工具與一般 Markdown 檔名用小寫，單字以連字號分隔。專案規範與入口文件沿用 `AGENTS.md`、`README.md` 等大寫檔名，平台指定的檔名保留原格式
- 一律按大小寫敏感環境撰寫路徑。同層檔案與目錄不得只靠大小寫區分，即使內容不同也不可並存 `Tests/` 與 `tests/`。只改大小寫時用 `git mv` 經未占用的中間名稱分兩次改名，不變更 `core.ignoreCase` 規避問題
- 搬移檔案時同步檢查 Xcode 群組、target 成員、scheme、測試計畫、腳本、CI 與文件連結。提交前用 `git diff --cached --name-status` 確認搬移完整，並用 `git ls-files` 核對暫存後的每層路徑拼法，不能只比對完整檔名

## 分支、commit 與 PR

- 所有修改必須透過獨立分支建立 PR，再合併至 `main`；禁止直接 push 至 `main`
- 分支從最新 `origin/main` 建立，命名為 `<類型>/<英文短述>`，類型用 feat、fix、docs、chore、ci、refactor；一個分支只做一件事
- commit 標題用繁體中文、動詞開頭（新增、修正、調整、移除），不加類型前綴與句號；內文寫原因與影響，不重述 diff
- PR 統一使用 squash merge；合併後的 commit 標題遵循上述 commit 規範
- PR 描述依 `.github/pull_request_template.md` 填寫，以 `gh pr create --body` 建立時同樣照模板；最新待合併版本的 GitHub `static` 與本機 `zsh scripts/verify-local` 未全部通過不得合併，本機結果需在 PR 註明 commit 與 Xcode 版本

## 驗證

- 程式或建置修改執行 `zsh build.sh`，新增非平凡邏輯需有對應測試
- 測試集合、時機、負責人與指令以 `Tests/README.md` 為準；需要 Xcode 或隔離環境的測試缺少前置條件時，僅將該項列為阻擋，不以 smoke 或僅編譯代替驗收
- 播放與視窗變更需操作驗證換片、暫停、重啟、拔插螢幕、睡眠喚醒、Spaces 與 Stage Manager；未測項目明確列出，編譯成功不代表驗收通過
- 文件與忽略規則修改執行 `git diff --check`，並確認共享專案設定不被忽略

## 安裝與畫面測試

- 所有涉及畫面的測試一律在 Lume macOS VM（`macOS-QA`）內執行，包含手動操作、GUI 自動化、截圖、錄影與目視驗收。禁止在宿主機或其他實機試跑，VM 不可用或無法重現時只將該項列為待驗
- GitHub 只跑不需要 macOS 的靜態檢查；宿主機可建置、僅編譯 GUI 測試及執行無視窗測試；畫面測試在 `macOS-QA` 內由 Cua Driver 背景操作，不佔用宿主機焦點。操作與環境確認見[測試規範](Tests/README.md#畫面測試環境)
- VM 內手動操作測試用 `SS_DEV=1 zsh build.sh` 產生的 `ScreenSylph Dev.app`，不以正式 Bundle ID 版本測試換片、移除等會改設定的操作
- 正式版只從最新 `main` 建置；未合併的分支只裝成 Dev 版
- 兩版都直接安裝在內建硬碟 `/Applications`，不用連結指向外接碟；取代前先結束執行中的同版 App
- 在 VM 內每次啟動 Dev 版前先結束正式版並確認正式版程序已退出，無法確認就不要啟動，避免兩版疊加桌布。測完先結束 Dev 版，確認退出後再恢復測前的正式版執行狀態
- `Tests/Release/build-release.sh` 會掛載與退出測試 DMG，代理執行前需先取得使用者同意

## 文件邊界

README 僅放使用與建置資訊；ARCHITECTURE 記錄現有設計；ROADMAP 放已排定工作與驗收
詳細規範只維護於所屬文件；其他文件可保留讀者需要的摘要與檢查項，避免重複完整規則，各文件應能獨立理解
