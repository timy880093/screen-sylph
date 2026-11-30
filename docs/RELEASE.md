# 公開發布計畫與操作

## 目標與邊界

- 透過 GitHub Releases 下載簡單 DMG，內含 Universal App 與 Applications 捷徑，不客製背景與圖示排版
- 最低 macOS 15，發布目標為 Apple Silicon 與 Intel；Homebrew 未來可重用同一份 DMG，不另外維護公開 ZIP
- 保留 `local.timmy.mp4wallpaper`、既有設定 key 與顯示器識別；發布流程沿用現有專案，不改播放程式，不引入套件或自動更新
- 架構可編譯不等於已驗收；macOS 15、26 與後續版本需分別通過實機測試才列入已驗證範圍

## 發布前置條件

發布工具已交付，正式簽章、公證與跨系統實機驗收仍未完成

| 條件 | 要求 |
|---|---|
| 工具鏈 | 符合 `config/build.env` 的完整 Xcode；一般開發用 CLT 不能取代發布工具鏈 |
| 簽章 | Keychain 內有 Developer ID Application 憑證與私鑰 |
| 公證 | 以 `xcrun notarytool store-credentials` 建立公證 profile |
| 程式版本 | 乾淨的發布 commit、遞增的 build number，以及該版本的 CI 成功紀錄 |
| 驗收環境 | 備妥下方矩陣的 OS／架構、硬體與操作人員，以實際下載的候選產物驗收 |

憑證與認證只能來自 Keychain 或受保護的 CI secret；不把密碼寫入設定檔、shell 指令範例或 Git，公開倉庫的 PR CI 不持有簽章 secret

可先執行唯讀檢查：

```sh
zsh scripts/release-preflight
```

通過只代表本機前置檢查成功，不代表公證、下載安裝或實機驗收完成；檢查邊界與環境紀錄見 [發布／效能準備](qa/release-performance-readiness.md)

## 建置與版本基準

- 產品版本、最低 macOS、Swift 語言模式與發布工具鏈只在 `config/build.env` 修改
- 目前基準為 Xcode 26.2（17C52）、Swift build swiftlang-6.2.3.3.21、SDK 26.2，部署至 macOS 15.0；仍需正式產物驗收
- CI 使用 macos-15，但 runner 映像仍會更新；指定工具鏈不存在或版本不符時失敗，不退回預設工具鏈
- 一般開發可用 CLT，`scripts/worktree-setup` 顯示與發布基準的差異；發布與 CI 使用 `--release` 嚴格檢查

- 每月檢視修正與支援期限，不強制每月升級；受影響的安全／相容性問題優先處理
- 工具鏈更新獨立 PR，重做宣稱支援環境的驗收；Action-only 更新驗證 CI 流程即可
- 未來加入 Swift 套件時才提交 Package.resolved 並禁止 CI 隱式更新解析結果

## 操作

### 工作 Mac：開發建置

以下命令不包含 DMG 映像操作：

```sh
zsh build.sh
zsh build.sh universal build/compatibility
```

### CI disposable runner：無憑證封裝測試

以下流程包含映像操作，不在工作 Mac 執行；執行環境依 [測試規範](../Tests/README.md#每個-pr-必跑的-ci)

```sh
zsh tests/build-release.sh
```

測試只操作專案自己產生的暫存 DMG，開啟為唯讀映像，複製 App 後退出；不操作實體磁碟或其他既有掛載

若需保留開發用 DMG，在同類 CI 環境先完成 Universal 建置，再執行：

```sh
zsh scripts/package-dmg build/compatibility/ScreenSylph.app build/ScreenSylph-dev.dmg
```

### 發布環境：正式簽章與發布

由發布負責人在具備前置條件的發布環境操作；流程包含 DMG 映像操作，不在工作 Mac 執行

1. 在 `config/build.env` 設定 App 版本及遞增的 build number，依 PR 流程完成並保留 CI 成功紀錄
2. 在乾淨的發布 commit 上執行下列命令；SIGNING_IDENTITY 使用 Keychain 的完整憑證名稱，NOTARY_PROFILE 只填 profile 名稱
3. 成功後 `dist/<版本>-<build>/` 包含 App、DMG、SHA256SUMS 與 build-info.txt，腳本不會發布至 GitHub
4. 將候選 DMG 放入未公開的 draft release，從瀏覽器下載實際產物完成下方矩陣；記錄 checksum，避免驗收與發布不是同一個檔案
5. 通過後為該 commit 建立 `v<版本>` tag，公開對應 GitHub Release，只附 DMG、SHA256SUMS 與不含機密的 build-info.txt，發布說明列出已驗證 OS／架構及已知限制

```sh
SIGNING_IDENTITY='Developer ID Application: 名稱 (TEAMID)' \
NOTARY_PROFILE='screensylph-notary' \
zsh scripts/release
```

腳本先替 Universal App 簽章，透過暫存 ZIP 提交公證並附加 App 票證，再建立、簽署、公證 DMG 並附加 DMG 票證；ZIP 不作公開產物

- 預設只替此次程序選取 `/Applications/Xcode_<基準版本>.app/Contents/Developer`；Xcode 裝在其他位置可明確設定 DEVELOPER_DIR，仍必須通過版本檢查
- 缺憑證、工具鏈不符、工作目錄未提交、同版本輸出目錄已存在時停止；公證或驗證失敗也不產生成功 checksum
- 失敗目錄保留以便排錯，確認原因後只移除該次 `dist/<版本>-<build>` 再重試；不得上傳失敗流程留下的 DMG
- 保留上一版 DMG、checksum、發布 commit 與工具鏈紀錄；回復時先結束 App 再取代，不刪除 UserDefaults 或使用者影片
- 若未來變更設定格式，必須先設計遷移與回復策略，不能只靠退回 Git commit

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

- 正式簽章、公證、Gatekeeper 與實機矩陣尚未驗收；工具已交付不等於可以正式發布
- 環境查核以 [2026-11-30 前置檢查紀錄](qa/release-performance-readiness.md#本次實測證據) 為歷史證據；接手時需重新確認工具鏈、憑證、公證認證與驗收設備
- 固定工具鏈與 CI 編譯通過不代表支援所有未來系統，也不保證二進位逐位元可重現

## 已交付紀錄

以下為 [PR #5](https://github.com/timy880093/screen-sylph/pull/5) 的交付與驗證紀錄，不代表正式發布驗收

| 交付 | 證據與範圍 |
|---|---|
| 共用建置設定 | `config/build.env`、`build.sh` 與 `scripts/worktree-setup` |
| 驗證與封裝工具 | `scripts/verify-artifact`、`tests/build-release.sh`、`scripts/release`；含簽章、公證、App／DMG 票證附加、驗證與 checksum 流程 |
| CI | 指定工具鏈、固定 Action SHA、執行腳本測試與產物驗證；[當次 build 通過](https://github.com/timy880093/screen-sylph/actions/runs/46261535058) |
| 當次驗證 | 原生／Universal 建置、產物拒絕錯誤測試、開發用 DMG 建立／唯讀開啟／複製／退出、空白及共享設定忽略檢查通過 |

當次本機選用 CLT，沒有可用簽章憑證；正式簽章、公證與 Gatekeeper 驗收未執行
