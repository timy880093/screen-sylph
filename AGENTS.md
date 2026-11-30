# 專案開發規則

- 文件與註解用繁體中文，只留專案特有決策、限制與操作；不重述程式碼或通用開發知識
- 保留 Bundle ID、設定 key 與顯示器識別；更動須提供遷移，不能讓既有選片失效
- 選片驗證失敗不覆寫有效設定；過期的非同步結果不得套用
- 桌布視窗不攔截滑鼠；換片、螢幕移除與結束 App 時停止播放並釋放資源
- 不加入帳號、遙測或影片上傳；不提交私人影片、使用者設定或簽章憑證
- 依 `ARCHITECTURE.md` 分工，共用既有狀態與保存／播放流程；逐步拆檔並保留 CLI 建置，不預先引入框架或 package

## 分支、commit 與 PR

- 從最新 `origin/main` 建立單一目的分支，命名 `<類型>/<英文短述>`；類型限 feat、fix、docs、chore、ci、refactor
- 修改走 PR，禁止直接 push main；描述依 `.github/pull_request_template.md`
- commit 標題用繁體中文、動詞開頭，不加類型前綴或句號；內文只寫原因與影響
- 最新待合併版本的 `build`、`integration` 皆成功才能合併

## 驗證

- 程式／建置修改跑 `zsh build.sh`；非平凡邏輯補測試
- 測試集合、時機與責任依 `Tests/README.md`；播放／視窗變更須完成相關實機驗收，缺 Xcode／隔離環境列阻擋，不以 smoke 或編譯替代，未測項目明列
- 文件／忽略規則修改跑 `git diff --check`，確認共享專案設定未被忽略

## 文件邊界

README 放使用與建置；ARCHITECTURE 放現有設計；ROADMAP 放已排定工作與驗收；BACKLOG 放未承諾候選
詳細規範只維護一處，其他文件保留必要摘要與連結
