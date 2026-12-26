# 公開發布計畫與操作

## 目標與邊界

發布產物的畫面驗收一律在 [Lume macOS VM](../Tests/README.md#畫面測試環境) 內執行。客體無法涵蓋的硬體或架構仍列待驗，不改用宿主機測試

透過 GitHub Releases 下載簡單 DMG，內含 Universal App 與 Applications 捷徑，不客製背景與圖示排版
最低 macOS 15，發布目標為 Apple Silicon 與 Intel；Homebrew 未來可重用同一份 DMG，不另外維護公開 ZIP
保留 `local.timmy.mp4wallpaper`、既有設定 key 與顯示器識別，沿用現有 CLI／Xcode 建置，不新增套件或自動更新
架構可編譯不等於已驗收；macOS 15、26 與後續版本需分別通過實機測試才列入已驗證範圍

## 實作順序

- [x] 保存計畫，從最新 origin/main 建立獨立分支
- [x] 共用建置設定：新增 config/build.env，修改 build.sh 與 scripts/worktree-setup
- [x] 產物驗證：新增 scripts/verify-artifact 與 Tests/Release/build-release.sh
- [x] 正式發布：新增 scripts/release，完成簽章、公證、App 與 DMG 票證附加、DMG 驗證與 checksum 流程
- [x] CI：指定工具鏈、固定 Action SHA、執行腳本測試與產物驗證
- [x] 文件：更新 README、ARCHITECTURE、ROADMAP 與 PR 模板
- [x] 本機驗證：zsh build.sh、腳本測試、Universal 產物檢查、git diff --check、共享設定未被忽略
- [x] PR：依模板建立 [PR #5](https://github.com/timy880093/screen-sylph/pull/5)，[CI build 通過](https://github.com/timy880093/screen-sylph/actions/runs/46261535058)
- [ ] 發布驗收：Developer ID／公證、跨系統實機驗收後才能正式發布

## 建置與版本基準

產品版本、最低 macOS、Swift 語言模式與發布工具鏈只在 `config/build.env` 修改
目前基準為 Xcode 26.2（17C52）、Swift build swiftlang-6.2.3.3.21、SDK 26.2，部署至 macOS 15.0；仍需正式產物驗收
GitHub 不執行 macOS 建置；本機檢查會顯示工具鏈差異，正式發布版本不符時失敗，不退回預設工具鏈
一般開發可用 CLT，`scripts/worktree-setup` 顯示與發布基準的差異；發布使用 `--release` 嚴格檢查

每月檢視修正與支援期限，不強制每月升級；受影響的安全／相容性問題優先處理
工具鏈更新獨立 PR，重做宣稱支援環境的驗收；Action-only 更新驗證 CI 流程即可
未來加入 Swift 套件時才提交 Package.resolved 並禁止 CI 隱式更新解析結果

## 操作

工作 Mac 可執行的建置與唯讀前置檢查：

```sh
zsh build.sh
zsh build.sh universal build/compatibility
zsh scripts/release-preflight
zsh Tests/Release/release-preflight.sh
```

preflight 不簽章、不連線、不建立產物；成功仍未驗證私鑰使用權、公證 profile／服務或產品驗收，詳細邊界見[驗收準備](qa/release-performance-readiness.md#唯讀-preflight)
`Tests/Release/build-release.sh` 包含映像掛載／退出，GitHub 已不執行，每次執行前需先取得使用者同意；未執行時列為待驗，不得因映像是暫存或唯讀而視為例外。2026-12-25 經同意已在 Lume VM 內執行一次並通過，結果與界線見[驗收紀錄](qa/lume-vm-acceptance.md#2026-12-25-dmg-產物測試與拖曳安裝vm-模擬未簽章)，該產物未簽章，下方矩陣不因此勾選
以下封裝及正式發布命令只供已核准的發布環境操作，工作 Mac 不執行 DMG 封裝或映像操作：

```sh
zsh scripts/package-dmg build/compatibility/ScreenSylph.app build/ScreenSylph-dev.dmg
```

未公證版只供自有 Homebrew tap 使用，與正式發布分開，不取代 `scripts/release`，也不放寬其檢查：

```sh
zsh scripts/package-unnotarized
```

- 只在乾淨、已提交的 commit 上執行；拒絕 `SS_DEV`，不覆寫既有 `dist/unnotarized-<版本>-<build>`
- App 為 Universal 與 ad-hoc 簽章，不簽 Developer ID、不公證、不附票證；產出 `ScreenSylph-<版本>-<build>-unnotarized.dmg`、`SHA256SUMS` 與 `build-info.txt`，後者標明未公證並記錄實際 Xcode、Swift 與 SDK，不要求發布基準
- 封裝與掛載驗證屬於映像操作，須在已核准的 VM 內執行，不在工作 Mac 執行
- 首次開啟需到「系統設定 → 隱私權與安全性」手動放行；不得以移除隔離標記代替
- 換版時在 GitHub 建立 `v<版本>` prerelease 附上述三個檔案，再更新 [homebrew-tap](https://github.com/timy880093/homebrew-tap) Cask 的版本、URL 中的 build 號與 SHA-256。只改 build 號 Homebrew 不會視為更新，版本號需一併遞增

正式發布前先安裝基準 Xcode，將 Developer ID Application 憑證與私鑰放入 Keychain，以 `xcrun notarytool store-credentials` 建立公證 profile
不把密碼寫入設定檔、shell 指令範例或 Git；公開倉庫的 PR CI 不持有簽章 secret

1. 在 `config/build.env` 設定 App 版本及遞增的 build number，依 PR 流程完成並保留靜態與本機檢查紀錄
2. 在乾淨的發布 commit 上執行下列命令；SIGNING_IDENTITY 使用 Keychain 的完整憑證名稱，NOTARY_PROFILE 只填 profile 名稱
3. 腳本先替 Universal App 簽章，透過暫存 ZIP 提交公證並附加 App 票證，再建立、簽署、公證 DMG 並附加 DMG 票證；ZIP 不作公開產物
4. 成功後 `dist/<版本>-<build>/` 包含 App、DMG、SHA256SUMS 與 build-info.txt，腳本不會發布至 GitHub
5. 將候選 DMG、SHA256SUMS 與不含機密的 build-info.txt 放入未公開的 draft release，從瀏覽器下載實際產物完成下方矩陣；在下載目錄執行 `shasum -a 256 -c SHA256SUMS`，並核對 checksum 與原始候選紀錄一致，build-info.txt 的 commit 對應已通過靜態與本機檢查的發布 commit
6. 全部必要驗收通過後為該 commit 建立 `v<版本>` tag，公開對應 GitHub Release，只附上述三份已驗收檔案，發布說明列出已驗證 OS／架構及已知限制；不得重新建置或換檔沿用舊驗收，產物變更需重新驗收，公開後再核對下載 checksum

```sh
SIGNING_IDENTITY='Developer ID Application: 名稱 (TEAMID)' \
NOTARY_PROFILE='screensylph-notary' \
zsh scripts/release
```

預設只替此次程序選取 `/Applications/Xcode_<基準版本>.app/Contents/Developer`；Xcode 裝在其他位置可明確設定 DEVELOPER_DIR，仍必須通過版本檢查
缺憑證、工具鏈不符、工作目錄未提交、同版本輸出目錄已存在時停止；公證或驗證失敗也不產生成功 checksum
失敗目錄保留以便排錯，確認原因後只移除該次 `dist/<版本>-<build>` 再重試；不得上傳失敗流程留下的 DMG

保留上一版 DMG、checksum、發布 commit 與工具鏈紀錄；回復時先結束 App 再取代，不刪除 UserDefaults 或使用者影片
若未來變更設定格式，必須先設計遷移與回復策略，不能只靠退回 Git commit

## 發布驗收矩陣

| 環境 | 狀態 |
|---|---|
| macOS 15 / Apple Silicon | 未測正式發布產物 |
| macOS 15 / Intel | 未測 |
| macOS 26 / Apple Silicon | 未測 |
| macOS 26 / Intel（支援此系統的機型） | 未測 |
| 後續 macOS | 尚未承諾；逐版驗收後加入 |

每個宣稱支援的環境都需測試最後下載的已簽章、公證產物，記錄執行人／日期、commit、App 版本與 build、checksum、macOS 完整版本、機型／CPU 與逐項結果；未測或阻擋不能算通過
簽章／票證／Gatekeeper 驗證紀錄須對應同一候選產物；原始證據放 ignored `build/` 或受控紀錄位置，分享前去除個資與秘密，不提交憑證或 raw QA

- [ ] 從瀏覽器下載、開啟 DMG、拖至 Applications、退出該映像，正常通過 Gatekeeper；不得以移除 quarantine 代替驗收
- [ ] 首次選片、換片、驗證失敗不覆寫有效選片、快速連續選片
- [ ] 暫停／繼續、退出／重啟、移除桌布；無殘留播放與桌面滑鼠攔截
- [ ] 螢幕拔插、睡眠喚醒、Spaces、Stage Manager
- [ ] 從舊版更新與回復舊版，選片與顯示模式保留；記錄來源／目標版本與兩份產物 checksum，使用合成素材驗證相同顯示器的設定，不清空 defaults 冒充更新成功
- [ ] 雙螢幕長時間播放及暫停，檢查資源無持續累積

## 阻擋與剩餘風險

發布工具與開發產物測試已存在，不代表正式發布已完成；上方 PR #5 紀錄是歷史工具驗證，最新候選仍須依 [Tests/README.md](../Tests/README.md) 核對同一 head 的 `static` 與本機檢查
2026-12-01 重新執行唯讀 preflight：目前選用 CLT（Swift build 與 SDK 符合基準），預設發布 Xcode 路徑未通過、該環境找不到 notarytool／stapler，且有效簽章清單沒有 Developer ID Application；這不證明其他位置沒有 Xcode，也不驗證公證認證
目前已有 Lume macOS VM，開發版的 GUI／播放器、UI 套件與 H1 桌面整合已在客體驗收（VM 模擬），但都不是最終下載產物的驗收，上方清單仍未勾選；P3 還原步驟未演練；H2 實體硬體與 H3 效能於 2026-12-25 決定不做，尚未驗證，公開發布前需重新決定是否補做；[H3 採樣程序](qa/release-performance-readiness.md#可重現效能採樣入口)已建立但尚無有效 Release 隔離入口、實機基準與回歸門檻
正式簽章／公證／Gatekeeper、最終下載一致性、四組 OS／CPU 矩陣、更新回復與長時間雙螢幕驗收均未完成；取得發布工具鏈、有效 identity／私鑰、公證 profile 及由 QA／環境管理者配置的驗收設備後，由發布負責人與 QA 逐項補證，不能以建置或 preflight 成功替代
正式簽章與公證需要 Developer ID Application 憑證及公證認證；只能從 Keychain 或受保護的 CI secret 取得，禁止提交憑證或密碼
實機驗收尚未完成；固定工具鏈與編譯通過不代表支援所有未來系統，也不保證二進位逐位元可重現
