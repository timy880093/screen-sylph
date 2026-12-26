# ScreenSylph

macOS 選單列動態桌布工具，為每台螢幕分別選擇本機 MP4，靜音循環播放

## 下載與安裝

可用 Homebrew 安裝未公證版：

```sh
brew install --cask timy880093/tap/screensylph
```

**此版本未經 Apple 公證**，不是正式版。首次開啟會被 macOS 擋下，請到「系統設定 → 隱私權與安全性」按「強制打開」（[Apple 說明](https://support.apple.com/102445)），每次更新後需重做。不要為此移除隔離標記或關閉 Gatekeeper
解除安裝用 `brew uninstall --cask screensylph`，設定與影片會保留

正式 DMG 尚未完成簽章、公證與跨系統驗收
發布目標為 macOS 15 以上的 Apple Silicon 與 Intel；可編譯不代表所有系統與架構均已驗收

正式版本將提供於 [GitHub Releases](https://github.com/timy880093/screen-sylph/releases)：下載 DMG、開啟後將 ScreenSylph 拖至 Applications，再退出映像並從「應用程式」啟動，不需安裝開發工具
更新前先結束 App，再用新版取代舊版；既有選片與顯示模式保留，影片仍需留在原位置
尚未提供 App 內自動更新

## 從原始碼建置與啟動

需要 macOS 15 以上與 Xcode Command Line Tools（`xcode-select --install`）或完整 Xcode
發布工具鏈基準見 [config/build.env](config/build.env)；一般開發可使用不同工具鏈，正式發布會嚴格檢查

```sh
git clone https://github.com/timy880093/screen-sylph.git
cd screen-sylph
zsh build.sh
open ScreenSylph.app
```

預設產生原生架構的 `ScreenSylph.app`，使用開發用 ad-hoc 簽章，不產生公開 ZIP
需要雙架構時執行 `zsh build.sh universal build/compatibility`；產物仍未公證，不是正式發布檔
目前僅有 Apple Silicon 的既有使用驗證，Intel 與正式發布產物尚未完成實機驗收

完整 Xcode 可開啟 `ScreenSylph.xcodeproj`，以共享 `ScreenSylph` scheme 建置或 Run；兩種入口共用 `ScreenSylph/` 原始碼與 Info.plist
新增 Swift 檔案須同步加入 Xcode target；`build.sh` 自動包含該目錄的 Swift 檔案

使用 git worktree 開發時，建立後執行 `./scripts/worktree-setup` 檢查建置環境，刪除前執行 `./scripts/worktree-teardown` 停止該 worktree 啟動的 App（Orca 可分別填入 setup 與 archive 欄位）
`zsh build.sh` 產生的正式 Bundle ID 版本與已安裝的正式版共用選片設定，在 worktree 測試換片會改到正式設定
畫面測試一律在 Lume macOS VM 內執行。手動測試用 `SS_DEV=1 zsh build.sh` 產生 `ScreenSylph Dev.app`，使用獨立 Bundle ID 與設定，可與正式版並存安裝；兩者會同時鋪桌布，測試前先結束正式版

開發文件：[開發規則](AGENTS.md)、[現有架構](ARCHITECTURE.md)、[開發計畫](ROADMAP.md)、[桌布播放規劃稿](docs/plans/wallpaper-playback.md)、[發布與驗收](docs/RELEASE.md)

## 使用

1. 點選選單列的影片圖示，開啟「設定…」，在對應螢幕卡片選擇「選擇 MP4…」；也可直接使用選單內的螢幕控制
2. 預設填滿螢幕並裁切超出部分，勾選「完整顯示」可保留完整畫面
3. 可暫停／繼續全部播放，或移除單一螢幕的動態桌布
4. 設定視窗勾選「登入時自動啟動」即可在登入 macOS 時開啟，取消勾選即移除；預設關閉

在設定展開「桌布情境」，輸入名稱後按「保存目前配置」，就能記住已連線螢幕的影片與顯示模式。可從選單列的「套用桌布情境」快速切換，或回到設定套用、刪除。刪除情境不影響目前桌布或影片檔

套用只更換情境中有對應且已連線的螢幕，其他螢幕維持原狀。若有影片驗證失敗，整組保留原設定。成功時保留暫停狀態，停止對應螢幕的輪播。情境只記住保存當下的影片，不包含輪播清單

要每天自動換片，先保存情境，再到「每日切換」選擇時間與情境，按「新增時段」並開啟「啟用每日切換」。例如 09:00 套用工作、18:00 套用放鬆，隔天 09:00 前都屬於放鬆時段。每分鐘只能設定一條，刪除情境前須先移除對應時段

每日切換預設關閉。啟用、重開 App 或跨時段喚醒時依本地時間套用目前時段。手動換片維持到下一個切換點，關閉排程保留目前影片。排程只更換仍有桌布的對應螢幕，不會重新開啟已移除的桌布。若影片驗證失敗，保留原設定並在設定畫面顯示錯誤

多選 MP4 可在該螢幕試用輪播。清單依檔名排序，預設每 15 分鐘換片。在設定中可展開清單、改為 1、5、15、30 或 60 分鐘、切到下一支，或停止輪播並保留目前影片

建立清單時若有影片驗證失敗，原選片不變。播放途中會跳過失效檔案，其餘影片都無法播放時保留目前桌布，下次再試。暫停、睡眠或螢幕斷線會中止計時，恢復後重新計時。重新選擇單支影片會結束該螢幕的輪播。退出 App 後只保留各螢幕最後選用的影片，清單與間隔不保存

登入項目由 macOS 記錄 App 位置，請先把 App 放到「應用程式」資料夾再勾選，不要從 worktree 或外接磁碟的建置目錄勾選，否則登入時找不到 App
若顯示需要核准，按「打開系統設定」在登入項目中允許。開發版 ad-hoc 簽章每次重建都會改變，重建後可能需重新勾選或核准

設定視窗顯示影片靜態縮圖，依完整顯示／填滿預覽裁切，不額外播放影片
檢查中保留原影片，無效選片會顯示錯誤並保留有效設定；移除可取消待完成的選片
視窗跟隨系統深淺色，支援系統鍵盤導覽與 VoiceOver；⌘P 暫停／繼續全部播放，⌘W 或 Escape 關閉設定

結束 App 後回到原本的桌布，再次開啟會恢復選片與顯示模式
影片保留在原位置，不會複製或上傳。啟動時若顯示「等待原本的影片來源」，外接來源就緒、螢幕喚醒或顯示器配置改變時會重試原路徑。若影片稍後才出現或已在原位置修復，可在設定中按該螢幕的「重試原影片」。若檔案已搬移，請按「選擇 MP4…」重新指定
螢幕睡眠時暫停播放。喚醒時保留正常播放器，恢復缺少或已失敗的桌布。當次執行中手動暫停的桌布不會因喚醒、重接或來源恢復而自動播放

### 試用逐螢幕自動暫停

此功能預設關閉。完全結束 App 後，在專案根目錄執行下列指令啟動已建置的開發版

```sh
open ./ScreenSylph.app --args --enable-wallpaper-occlusion-pausing
```

當 macOS 回報某台桌布視窗完全被遮住時，只暫停該台。重新可見時從原位置繼續，手動暫停仍優先。此選項只在本次啟動生效，正常重開即關閉。沒有省電數據，不宣稱省電；實體螢幕上的遮蔽偵測未驗證

## 限制

- 僅支援 AVFoundation 可解碼的本機 MP4，不支援 DRM 影片
- 各螢幕獨立播放，不提供跨螢幕逐幀同步
- 不修改鎖定畫面。自動暫停依視窗可見性判定，其他 App 進入全螢幕不保證觸發
- 螢幕拔插、睡眠喚醒、Spaces 與 Stage Manager 尚未完成實機驗收；其中實體拔插、整機睡眠與鎖定及耗電於 2026-12-25 決定不做，沒有驗證過

## 授權

[MIT License](LICENSE)

## 自動測試

完整 Xcode 的開發快速檢查：`zsh build.sh && zsh scripts/test && zsh scripts/test-xcode Unit && zsh scripts/test-xcode Integration`，不操作桌面；CLT 僅能執行前兩項
Xcode 的 `ScreenSylph` scheme 按 ⌘U 只跑 Unit，不能當完整測試；PR 合併需確認 GitHub `static` 與本機 `zsh scripts/verify-local` 皆成功
工具鏈、CI 必跑項目、非 CI 驗收的時機／負責人／指令與目前強制門檻缺口，統一見 [測試規範](Tests/README.md)
