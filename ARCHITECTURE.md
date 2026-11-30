# 現有架構

目前為 Swift 6 語言模式的 AppKit 選單列 App，使用 AVFoundation 播放，無第三方依賴
正式 Xcode App target 與 `build.sh` 共用原始碼及 Info.plist，最低 macOS 15；命令列入口保留 Command Line Tools 支援
Xcode 的 Debug 使用 `-Onone`，Release 與命令列使用 `-O`，兩者皆採本機 ad-hoc 簽署、不啟用 App Sandbox

## 目錄與責任

Xcode group 對應磁碟實體目錄，依現有責任分類；不另外建立 workspace 或 package

| 位置 | 責任 |
|---|---|
| `ScreenSylph/App/` | `main` 啟動、`AppDelegate` 接收系統通知，`AppState` 持有選片、顯示模式、暫停與選片操作識別 |
| `ScreenSylph/MenuBar/` | 選單內容與設定入口，將動作交給 controller |
| `ScreenSylph/Displays/` | `displayKey` 保留 UUID／ID 識別；`WallpaperController` 協調螢幕、驗證選片與播放器生命週期 |
| `ScreenSylph/Playback/` | `Wallpaper` 管理單螢幕桌布視窗、靜音循環播放與釋放；`VideoView` 更新影片圖層範圍 |
| `ScreenSylph/Settings/` | `SettingsStore` 讀寫既有 UserDefaults；`SettingsWindowController` 管理 AppKit 設定視窗、共用選片視窗與錯誤提示，SwiftUI 呈現螢幕卡片與靜態縮圖 |
| `ScreenSylph/Resources/` | 兩種建置共用的 Info.plist，不放私人影片 |
| `ScreenSylph.xcodeproj/` | App target、Debug／Release 設定與共享 scheme |
| `Tests/` | CLI smoke、無宿主 Swift Testing 單元／媒體整合測試與受環境限制的 XCTest UI smoke；執行方式見 Tests/README.md |

### 選片與播放流程

- 系統通知、選單、設定介面與 AppState 在 MainActor 操作；非同步影片檢查完成後回到同一 actor 驗證 token
- 選片通過可播放性、影像軌與時長檢查後才更新設定與播放器；失敗保留原設定
- 每次選片有獨立識別；後續選片、移除、螢幕斷線或結束 App 會使舊結果失效，舊操作也不能清除新操作的等待狀態
- 還原選片時只檢查檔案可讀性
- `WallpaperController(settings:validateVideo:)` 預設走真實 AVFoundation；測試可替換驗證 closure 控制完成順序，成功／失敗仍共用 token 與保存流程
- 桌布視窗位於桌面層級上方，忽略滑鼠事件並加入所有 Spaces
- 換片、斷線與結束 App 都停止對應播放器並釋放持有；睡眠與手動暫停共同決定是否播放

## 已採用的開發決策

2026-12-01 定案：採 AppKit＋SwiftUI／Observation、共用狀態與小型 controller 分工，沿用上方目錄；後續功能依此實作，變更決策須在 PR 提供具體需求或量測證據

- AppDelegate 負責組裝物件與轉送系統事件；AppKit 管理選單、桌布視窗與選片對話框，SwiftUI 經 NSHostingView 呈現設定內容
- AppState 是選單與設定畫面的共用狀態來源，不在畫面另存一份選片／暫停狀態；縮圖、載入失敗等單一 view 的暫態資料留在區域 `@State`
- 選片、移除、顯示模式與暫停統一經 WallpaperController；新增畫面不得另寫保存或播放器重建流程
- SettingsStore 封裝既有 UserDefaults，Wallpaper 持有並清理單螢幕播放資源；初始化參數與驗證 closure 作為現有測試替換點
- 不導入整套 MVVM、Clean Architecture、TCA、Combine 或 DI 框架；目前增加 ViewModel 會重複包裝 AppState 與 WallpaperController

### 設定視窗與縮圖

- SwiftUI 以 Observation 觀察共用 `AppState`，操作沿用上方 controller 分工
- `SettingsWindowController` 只持有連接螢幕的顯示資料與單一設定視窗，識別沿用 `displayKey`；關閉時移除 hosting view，重開取得最新狀態
- `VideoPreview` 以 AVAssetImageGenerator 非同步取得最大 960 × 540 的靜態影格，不建立 AVPlayer、不碰桌布播放；換片或關閉後的取消結果不套回畫面
- 成功選片才更新記憶體內的 `previewRevisions`，讓同路徑替換內容也重建預覽；失敗或過期 token 不刷新，不新增設定 key
- 外部建立的 Observable 物件由 view 接收並讀取，不另建 `@StateObject`；只有 SwiftUI 自己擁有的實例才由 `@State` 管理生命週期

### Swift 6 並行規則

- CLI 與 Xcode 共用 Swift 6 模式；AppState、controller、視窗與介面明確標示 `@MainActor`，Observation 不取代 actor 隔離
- 真實影片驗證維持 `nonisolated async`，只接收 URL 並在函式內建立 AVFoundation 物件；不用 `Task.detached` 包住整個選片流程
- `await` 期間可能有新操作插入，成功、錯誤與 pending 清理都保留 token 檢查；Swift 6 編譯通過不能替代這些規則與競態測試
- 不以 `@unchecked Sendable` 或 `nonisolated(unsafe)` 消除並行診斷；先釐清資料持有與隔離邊界
- 目前未啟用 `NonisolatedNonsendingByDefault` 或 default MainActor 等新預設；改動時必須同步 CLI／Xcode 設定並重驗非同步執行行為，不能只改 IDE 選項
- Task 取消不等於底層解碼立即停止；縮圖已避免套用取消結果，生成中取消與實際資源釋放仍依測試計畫驗收

### 增加抽象的條件

| 要新增什麼 | 何時才需要 |
|---|---|
| ViewModel | 畫面有獨立編輯草稿、提交／取消，或複雜的畫面專屬狀態 |
| protocol | 有第二種實作，或測試確實需要控制外部依賴 |
| package | 有實際共用需求 |

目前資料夾用於責任分類，沒有建立額外 Swift module；不為測試先拆 package，也不替每個型別建立 protocol

目錄對應與狀態分工參考 Apple 的 [Xcode 檔案與目錄管理](https://developer.apple.com/documentation/xcode/managing-files-and-folders-in-your-xcode-project/)及 [SwiftUI 模型資料管理](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app/)
上述責任分類與抽象條件是本專案的取捨，並非 Apple 規定的唯一架構；並行設定依 [Swift SE-0461](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md)，不以工具鏈版本推測 feature flag 已啟用
高星數 App 的原始碼比較與尚未實作的調整建議見[結構研究](docs/research/swift-app-structure.md)

## 設定與檔案

Bundle ID 為 `local.timmy.mp4wallpaper`，同時是 `UserDefaults.standard` 的設定網域

| Key | 內容 |
|---|---|
| `videos` | 顯示器識別碼 → 影片絕對路徑 |
| `fits` | 顯示器識別碼 → 是否完整顯示 |

- 暫停狀態僅保存在記憶體，不跨啟動保存
- 目前未啟用 App Sandbox，也未使用安全範圍書籤；影片搬移後無法自動追蹤
- 現有架構沿用原本的 Bundle ID、設定 key 與顯示器識別方式，既有設定不需遷移

## 測試隔離

- Integration plan 僅選媒體與預覽案例，IntegrationGUI 才包含視窗播放器
- UI 與 IntegrationGUI 以 `GUIExclusiveAccess` 共用原子目錄鎖；在進入 GUI 前取得，完成本例 GUI 清理後釋放
- 直接 Xcode Test 與不同 DerivedData 也受同一把鎖限制；強制中斷殘留鎖需人工確認沒有測試程序後清理，不能自動搶鎖
- 測試 targets 直接編入所需產品原始碼，不為測試拆 package；專用測試 App 透過 AppDelegate 初始化注入獨立設定，正式入口仍使用既有 defaults

執行環境、指令與驗收責任見 [測試規範](Tests/README.md)

## 建置與發布

| 設定／工具 | 責任 |
|---|---|
| `config/build.env` | 保存產品版本、最低系統、語言模式與發布工具鏈基準 |
| `build.sh` | 建置原生與 Universal App，維持開發用 ad-hoc 簽章 |
| `worktree-setup --release` | 嚴格檢查發布工具鏈，CI 共用；不修改全域 xcode-select |
| `verify-artifact` | 驗證 bundle、Mach-O 架構與最低系統、簽章 |
| `package-dmg` | 封裝 App 與 Applications 捷徑 |
| `release` | Developer ID 簽章、公證與票證附加，再產生 DMG 及 checksum，不自動上傳 GitHub |

詳細操作與未完成驗收只維護於 [發布文件](docs/RELEASE.md)
