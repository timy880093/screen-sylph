# ScreenSylph

macOS 選單列動態桌布工具，為每台螢幕選擇本機 MP4，靜音循環播放

## 下載與建置

正式 DMG 尚未完成簽章、公證與跨系統驗收，目前需自行建置；正式版本將放在 [GitHub Releases](https://github.com/timy880093/screen-sylph/releases)
目標為 macOS 15+、Apple Silicon／Intel；目前僅有 Apple Silicon 的既有使用驗證

需要 Xcode Command Line Tools（`xcode-select --install`）或完整 Xcode：

```sh
git clone https://github.com/timy880093/screen-sylph.git
cd screen-sylph
zsh build.sh
open ScreenSylph.app
```

- 預設產生原生架構、ad-hoc 簽章的 `ScreenSylph.app`；雙架構用 `zsh build.sh universal build/compatibility`，皆非公證發布產物
- Xcode：開啟 `ScreenSylph.xcodeproj`，使用 `ScreenSylph` scheme；新增 Swift 檔須加入 target，CLI 則自動收集來源
- worktree：建立後跑 `./scripts/worktree-setup`，刪除前跑 `./scripts/worktree-teardown` 停止該 App；Orca 對應 setup／archive 欄位
- **所有 worktree 共用選片設定，測試換片會改到正式設定**

工具鏈基準見 [config/build.env](config/build.env)，正式發布依 [發布文件](docs/RELEASE.md)

## 使用

1. 點選選單列影片圖示 →「設定…」→ 對應螢幕的「選擇 MP4…」，也可直接用選單控制
2. 預設填滿並裁切，勾選「完整顯示」保留完整畫面；縮圖為靜態預覽，不額外播放
3. 可暫停／繼續全部播放，或移除單一螢幕桌布；⌘P 切換暫停，⌘W／Escape 關閉設定

- 檢查中保留原片；無效選片顯示錯誤、不覆寫設定；移除可取消待完成的選片
- 視窗跟隨系統深淺色，支援鍵盤導覽與 VoiceOver
- 結束 App 還原原桌布，重啟恢復選片與顯示模式；螢幕喚醒依睡眠前的暫停狀態恢復
- 影片不複製、不上傳；搬移或刪除後需重選。更新前結束 App 再取代，保留影片原路徑

## 限制與測試

- 僅支援 AVFoundation 可解碼的本機 MP4，不支援 DRM、跨螢幕逐幀同步
- 不修改鎖定畫面，不自動登入啟動或因全螢幕 App 暫停；無 App 內更新或 Homebrew Cask
- 拔插、睡眠喚醒、Spaces、Stage Manager 與正式發布產物尚未完成實機驗收
- CLT smoke：`zsh scripts/test`；Xcode ⌘U 預設只跑 Unit。完整指令與 CI 門檻見 [測試規範](Tests/README.md)，GUI 僅在隔離 VM／專用 Mac 執行

開發文件：[規則](AGENTS.md) · [架構](ARCHITECTURE.md) · [計畫](ROADMAP.md) · [候選功能](BACKLOG.md)

[MIT License](LICENSE)
