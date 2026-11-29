# 現有架構

目前為 Swift 5 語言模式的 AppKit 選單列 App，使用 AVFoundation 播放，無第三方依賴
`build.sh` 直接呼叫 `swiftc` 並產生 App bundle，尚無 Xcode 專案或 SwiftUI 介面；自動化測試目前涵蓋建置、產物與 DMG 封裝，不涵蓋 App 行為

## 程式分工

目前程式集中於 `Source/main.swift`

| 元件 | 責任 |
|---|---|
| `displayKey` | 取得顯示器 UUID，失敗時退回顯示器 ID |
| `VideoView` | 持有 `AVPlayerLayer` 並更新顯示範圍 |
| `Wallpaper` | 管理單台螢幕的桌布視窗、靜音循環播放器與資源釋放 |
| `AppDelegate` | 建立選單、驗證選片、保存設定，處理螢幕變更與睡眠喚醒 |

桌布視窗位於桌面層級上方，忽略滑鼠事件並加入所有 Spaces
選片通過可播放性、影像軌與時長檢查後，保存路徑並重建對應播放器；還原選片時僅檢查檔案可讀性

## 設定與檔案

Bundle ID 為 `local.timmy.mp4wallpaper`，同時是 `UserDefaults.standard` 的設定網域

| Key | 內容 |
|---|---|
| `videos` | 顯示器識別碼 → 影片絕對路徑 |
| `fits` | 顯示器識別碼 → 是否完整顯示 |

暫停狀態僅保存在記憶體，不跨啟動保存
目前未啟用 App Sandbox，也未使用安全範圍書籤；影片搬移後無法自動追蹤

## 建置與發布

`config/build.env` 保存產品版本、最低系統、語言模式與發布工具鏈基準；`build.sh` 支援原生與 Universal App，維持開發用 ad-hoc 簽章
`worktree-setup --release` 嚴格檢查發布工具鏈；CI 共用這個檢查，不修改全域 xcode-select
`verify-artifact` 驗證 bundle、Mach-O 架構與最低系統、簽章；`package-dmg` 封裝 App 與 Applications 捷徑
`release` 負責 Developer ID 簽章、公證與票證附加，再產生 DMG 及 checksum，不自動上傳 GitHub
詳細操作與未完成驗收只維護於 [發布文件](docs/RELEASE.md)
