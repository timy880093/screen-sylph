# ScreenSylph

macOS 選單列動態桌布工具，為每台螢幕分別選擇本機 MP4，靜音循環播放

## 建置與啟動

需要 macOS 15 以上與 Xcode Command Line Tools（`xcode-select --install`）

```sh
git clone https://github.com/timy880093/screen-sylph.git
cd screen-sylph
zsh build.sh
open ScreenSylph.app
```

也可使用完整 Xcode 16 以上開啟 `ScreenSylph.xcodeproj`，選擇共享的 `ScreenSylph` scheme 與 My Mac，按 Run 啟動
Xcode 產物位於 DerivedData；命令列建置仍僅需 Command Line Tools，兩者共用 `ScreenSylph/` 原始碼與 Info.plist
新增 Swift 檔案時需加入 Xcode App target；`build.sh` 會自動包含該目錄下的 Swift 檔案

```sh
# 不讀寫個人設定的狀態與設定測試
zsh scripts/test
# 需要完整 Xcode，使用目前 xcode-select 或 DEVELOPER_DIR 指定的環境
xcodebuild -project ScreenSylph.xcodeproj -scheme ScreenSylph -configuration Debug -destination 'platform=macOS' build
```

`build.sh` 產物為專案目錄內的 `ScreenSylph.app` 與 `ScreenSylph.zip`，可將 App 搬到「應用程式」資料夾
編譯採建置電腦的原生架構，非 Universal Binary；目前僅驗證 Apple Silicon，Intel 尚未驗證
App 採本機 ad-hoc 簽署，未經 Apple 公證

使用 git worktree 開發時，建立後執行 `./scripts/worktree-setup` 檢查建置環境，刪除前執行 `./scripts/worktree-teardown` 停止該 worktree 啟動的 App（Orca 可分別填入 setup 與 archive 欄位）
所有 worktree 共用同一份選片設定，在 worktree 測試換片會改到正式設定

開發文件：[開發規則](AGENTS.md)、[現有架構](ARCHITECTURE.md)、[開發計畫](ROADMAP.md)、[候選功能](BACKLOG.md)

## 使用

1. 點選選單列的影片圖示，在對應螢幕下選擇「選擇 MP4…」
2. 預設填滿螢幕並裁切超出部分，勾選「完整顯示」可保留完整畫面
3. 可暫停／繼續全部播放，或移除單一螢幕的動態桌布

結束 App 後回到原本的桌布，再次開啟會恢復選片與顯示模式
影片保留在原位置，不會複製或上傳；搬移或刪除後需重新選擇
螢幕睡眠時暫停播放，喚醒後依原本暫停狀態恢復

## 限制

- 僅支援 AVFoundation 可解碼的本機 MP4，不支援 DRM 影片
- 各螢幕獨立播放，不提供跨螢幕逐幀同步
- 不修改鎖定畫面，不自動設定登入啟動，也不會因其他 App 全螢幕而自動暫停
- 螢幕拔插、睡眠喚醒、Spaces 與 Stage Manager 尚未完成實機驗收

## 授權

[MIT License](LICENSE)

## 自動測試

保留 `zsh scripts/test` 的 CLT 檢查；完整 Xcode 可執行 `zsh scripts/test-xcode Unit` 或 `Integration`，兩者不操作桌面
UI 測試僅在隔離 VM／專用 Mac 執行，環境配置與測試邊界見 [Tests/README.md](Tests/README.md)
