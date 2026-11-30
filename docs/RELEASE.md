# 公開發布

GitHub Releases 提供簡單 DMG，內含 Universal App 與 Applications 捷徑，不另維護公開 ZIP、自動更新或客製排版
工具已交付，正式簽章、公證與跨系統驗收仍未完成

## 前置條件

- 版本、build number、最低系統與發布工具鏈只在 [config/build.env](../config/build.env) 修改；正式發布／CI 以 `worktree-setup --release` 嚴格檢查，不退回其他工具鏈
- 基準 Xcode、Keychain 的 Developer ID Application 憑證與私鑰，以及 `xcrun notarytool store-credentials` 建立的公證 profile
- 認證只來自 Keychain 或受保護的 CI secret，不寫入 Git／shell 範例；公開 PR CI 不持有簽章 secret
- 唯讀檢查：`zsh scripts/release-preflight`，通過不代表公證或實機驗收完成；[檢查邊界](qa/release-performance-readiness.md)

每月檢視工具鏈支援與修正，不強制升級；安全／相容性問題優先。工具鏈更新走獨立 PR 並重驗支援矩陣，Action-only 更新驗 CI 流程

## 操作

工作 Mac 的開發建置見 [README](../README.md)。下列封裝流程含映像操作，只在 disposable CI runner 執行：

```sh
zsh build.sh universal build/compatibility
zsh tests/build-release.sh
```

僅操作專案產生的暫存 DMG，不操作實體磁碟或既有掛載；若需保留開發 DMG，同一 CI 環境可跑 `zsh scripts/package-dmg build/compatibility/ScreenSylph.app build/ScreenSylph-dev.dmg`

正式發布由發布負責人在具備憑證的發布環境操作，不在工作 Mac 執行：

1. 更新版本及遞增 build number，經 PR／CI 後，在乾淨的發布 commit 執行下列命令
2. 成功產物位於 `dist/<版本>-<build>/`：App、DMG、SHA256SUMS、build-info.txt；腳本不自動上傳 GitHub
3. 將候選 DMG 放入未公開 draft release，從瀏覽器下載完成下方矩陣，記錄 checksum
4. 驗收通過後為同一 commit 建立 `v<版本>` tag 並公開 Release；只附驗收過的 DMG、SHA256SUMS、不含機密的 build-info.txt，列明已驗證 OS／架構與限制

```sh
SIGNING_IDENTITY='Developer ID Application: 名稱 (TEAMID)' \
NOTARY_PROFILE='screensylph-notary' \
zsh scripts/release
```

`SIGNING_IDENTITY` 填 Keychain 完整憑證名稱，`NOTARY_PROFILE` 填 profile 名稱。腳本依序簽章／公證 App、附加票證，再封裝／簽章／公證 DMG；提交公證的暫存 ZIP 不公開

- Xcode 預設為 `/Applications/Xcode_<基準版本>.app/Contents/Developer`；其他位置可設 `DEVELOPER_DIR`，仍須符合版本
- 缺憑證、工具鏈不符、dirty checkout 或同版本輸出已存在即停止；公證／驗證失敗不產生成功 checksum。保留失敗目錄排錯，確認後僅清該次輸出再重試，不上傳失敗 DMG
- 保留上一版 DMG、checksum、commit 與工具鏈紀錄；回復前結束 App，不刪 defaults 或影片。Bundle ID／設定 key／顯示器識別維持相容，格式更動須先設計遷移與回復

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

交付證據：[PR #5](https://github.com/timy880093/screen-sylph/pull/5)、[當次 CI](https://github.com/timy880093/screen-sylph/actions/runs/46261535058)；僅證明建置與開發封裝，不代表正式發布驗收或二進位逐位元可重現
