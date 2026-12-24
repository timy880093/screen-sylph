## 變更

<!-- 改了什麼、為什麼；不重述 diff -->

## 驗證

- [ ] `zsh build.sh`（程式或建置修改）
- [ ] 依 [測試規範](../Tests/README.md) 執行相關測試，最新待合併版本的 GitHub `static` 與本機 `zsh scripts/verify-local` 皆成功（註明 commit 與 Xcode 版本）
- [ ] 建置／發布變更：Universal 建置與 `zsh Tests/Release/build-release.sh`（不適用請註明）
- [ ] 工具鏈、最低 OS、架構變更：列出前後版本與對應驗收證據（不適用請註明）
- [ ] `git diff --check`（文件與忽略規則修改）
- [ ] 播放與視窗：換片、暫停、重啟、拔插螢幕、睡眠喚醒、Spaces 與 Stage Manager（有動到才需要）

## 未測項目

<!-- 沒驗到的列出原因、負責人、環境與預定驗收時機；不適用需說明，沒有寫「無」 -->

## 設定相容

<!-- 是否動到 Bundle ID、設定 key 或顯示器識別；有則說明遷移方式，沒有寫「無」 -->
