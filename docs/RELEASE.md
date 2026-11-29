# 公開發布計畫與操作

## 目標與邊界

透過 GitHub Releases 下載簡單 DMG，內含 Universal App 與 Applications 捷徑，不客製背景與圖示排版
最低 macOS 15，發布目標為 Apple Silicon 與 Intel；Homebrew 未來可重用同一份 DMG，不另外維護公開 ZIP
保留 `local.timmy.mp4wallpaper`、既有設定 key 與顯示器識別，不改播放程式，不預先導入 Xcode 專案、套件或自動更新
架構可編譯不等於已驗收；macOS 15、26 與後續版本需分別通過實機測試才列入已驗證範圍

## 實作順序

- [x] 保存計畫，從最新 origin/main 建立獨立分支
- [ ] 共用建置設定：新增 config/build.env，修改 build.sh 與 scripts/worktree-setup
- [ ] 產物驗證：新增 scripts/verify-artifact 與 tests/build-release.sh
- [ ] 正式發布：新增 scripts/release，完成簽章、公證、App 與 DMG 票證附加、DMG 驗證與 checksum 流程
- [ ] CI：指定工具鏈、固定 Action SHA、執行腳本測試與產物驗證
- [ ] 文件：更新 README、ARCHITECTURE、ROADMAP、BACKLOG 與 PR 模板
- [ ] 本機驗證：zsh build.sh、腳本測試、Universal 產物檢查、git diff --check、共享設定未被忽略
- [ ] PR：依模板建立，確認 CI build
- [ ] 發布驗收：Developer ID／公證、跨系統實機驗收後才能正式發布

## 發布驗收矩陣

| 環境 | 狀態 |
|---|---|
| macOS 15 / Apple Silicon | 未測正式發布產物 |
| macOS 15 / Intel | 未測 |
| macOS 26 / Apple Silicon | 未測 |
| macOS 26 / Intel（支援此系統的機型） | 未測 |
| 後續 macOS | 尚未承諾；逐版驗收後加入 |

每個宣稱支援的環境都需測試最後下載的已簽章、公證產物，記錄 App 版本、checksum、macOS 完整版本、機型與結果

- [ ] 從瀏覽器下載、開啟 DMG、拖至 Applications、退出該映像，正常通過 Gatekeeper；不得以移除 quarantine 代替驗收
- [ ] 首次選片、換片、驗證失敗不覆寫有效選片、快速連續選片
- [ ] 暫停／繼續、退出／重啟、移除桌布；無殘留播放與桌面滑鼠攔截
- [ ] 螢幕拔插、睡眠喚醒、Spaces、Stage Manager
- [ ] 從舊版更新與回復舊版，選片與顯示模式保留
- [ ] 雙螢幕長時間播放及暫停，檢查資源無持續累積

## 阻擋與剩餘風險

正式簽章與公證需要 Developer ID Application 憑證及公證認證；只能從 Keychain 或受保護的 CI secret 取得，禁止提交憑證或密碼
實機驗收尚未完成；固定工具鏈與 CI 編譯通過不代表支援所有未來系統，也不保證二進位逐位元可重現
