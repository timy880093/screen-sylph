# screen-sylph

macOS 原生選單列工具，為每台螢幕分別指定本機 MP4，使用 Apple AVFoundation 靜音循環播放

App 名稱為 ScreenSylph，專案名稱為 screen-sylph

## 使用

1. 開啟 `ScreenSylph.app`
2. 點選畫面右上方選單列的影片圖示
3. 在各螢幕名稱下點選「選擇 MP4…」
4. 需要保留完整畫面時勾選「完整顯示」，預設為填滿螢幕並裁切超出的部分

選單可暫停／繼續全部播放，也能移除單一螢幕的動態桌布
結束 App 後回到原本的 macOS 桌布，再次開啟會恢復先前選片
影片路徑及顯示模式儲存於 `local.timmy.mp4wallpaper` 的 UserDefaults，以顯示器 UUID 區分螢幕
此設定識別碼為相容既有版本而保留，不需建立同名帳號或目錄
影片不會複製進 App，搬移或刪除影片後需要重新選擇
螢幕睡眠時暫停播放，喚醒後依原本暫停狀態恢復

## 編譯

需 macOS 15 以上與 Xcode Command Line Tools（可執行 `xcode-select --install` 安裝）

```sh
git clone https://github.com/timy880093/screen-sylph.git
cd screen-sylph
zsh build.sh
```

建置腳本可從任意工作目錄執行，產物會放在專案目錄，不依賴特定使用者路徑或外接磁碟
產出 `ScreenSylph.app` 與可搬移的 `ScreenSylph.zip`
編譯目標為建置電腦的原生架構（Apple Silicon 或 Intel），最低系統版本為 macOS 15，非 Universal Binary
目前僅在 Apple Silicon 驗證編譯，採本機 ad-hoc 簽署，未經 Apple 公證

## 範圍

- 支援本機可由 AVFoundation 解碼的 MP4，不支援 DRM 影片
- 各螢幕獨立播放，不提供跨螢幕逐幀同步
- 不修改鎖定畫面、不自動設定登入啟動
- 沒有實作其他 App 全螢幕時的自動暫停
- 實際 Spaces、Stage Manager、螢幕拔插及睡眠喚醒行為仍需操作驗證

## 實作依據

- [Apple AVPlayerLooper](https://developer.apple.com/documentation/avfoundation/avplayerlooper)
- [Apple NSWindow CollectionBehavior](https://developer.apple.com/documentation/appkit/nswindow/collectionbehavior-swift.struct)

## 專案文件

- [ROADMAP.md](ROADMAP.md)：開發階段與驗收
- [BACKLOG.md](BACKLOG.md)：尚未承諾的候選功能
- [ARCHITECTURE.md](ARCHITECTURE.md)：技術選擇、責任分工與開發原則

## 原始碼發布範圍

Git 僅收錄原始碼、建置腳本與專案文件
編譯產物、舊版備份、本機環境變數與簽章私鑰由 `.gitignore` 排除；影片與使用者設定不隨專案發布
