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
| `Tests/` | CLI、Unit、Integration、UI 依執行方式分組，Support 放共用測試工具，Release 放發布驗證腳本，執行方式見 [測試規範](Tests/README.md) |
| `TestPlans/` | 四份共享測試計畫，由 scheme 選擇測試範圍，無視窗和需隔離桌面的測試分開執行 |
| `scripts/`、`config/` | 開發、測試與發布指令放在 scripts，工具鏈與產品版本基準放在 config/build.env |
| `docs/` | plans 放開發計畫，qa 放驗收流程與紀錄，research 放研究依據 |
| `.github/` | workflows 放 CI 與隔離測試工作流程，PR 模板放在 .github 根目錄 |

### Xcode 導覽與編譯範圍

依 Apple 的[檔案與資料夾管理](https://developer.apple.com/documentation/xcode/managing-files-and-folders-in-your-xcode-project)及[目標成員設定](https://developer.apple.com/documentation/xcode/configuring-a-new-target-in-your-project)，本專案採實體目錄對應的群組，明列每個 target 的編譯來源。產品與測試共用部分 Swift 檔，新增檔案時依用途指定 target。CLI 專用入口、發布腳本、測試說明與[測試計畫](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback)只供導覽或工具使用，不加入 App 的編譯或資源複製階段

命令列遞迴編譯 `ScreenSylph/**/*.swift`，測試專用原始碼放在 `Tests/`。[Apple 路徑指引](https://developer.apple.com/library/archive/documentation/FileManagement/Conceptual/FileSystemProgrammingGuide/AccessingFilesandDirectories/AccessingFilesandDirectories.html)建議假設路徑區分大小寫，[Git 的 core.ignoreCase](https://git-scm.com/docs/git-config) 只調整 Git 對檔案系統的處理方式。實際命名依[開發規範](AGENTS.md#目錄命名與路徑)

產品目錄與同名專案套件並列的實例可見 [IINA](https://github.com/iina/iina/tree/d71bb5c0feca2dbd9871a97f9091ad44d1079c1d) 與 [CodeEdit](https://github.com/CodeEditApp/CodeEdit/tree/fa2aebd86373211c78626074b53ab75010767575)。兩者的大小寫與測試分組各有不同，本專案依現有工具和測試責任選定命名

系統通知、選單、設定介面與 AppState 在 MainActor 操作，非同步影片檢查完成後回到同一 actor 驗證 token
選片通過可播放性、影像軌與時長檢查後才更新設定與播放器；失敗保留原設定
每次選片有獨立識別，後續選片、移除、螢幕斷線或結束 App 會使舊結果失效，舊操作也不能清除新操作的等待狀態
啟動時先檢查原檔可讀性。喚醒與螢幕變動時保留正常播放器，檢查播放器、當前項目及循環器的失敗狀態。來源暫不可讀時保留路徑，可手動重試，也會在來源就緒通知、喚醒或螢幕變動時自動重試。原檔可讀但驗證失敗時只接受手動重試或重新選片，避免反覆驗證損壞檔案。重試與手動選片分開追蹤，避免鎖住換片操作。重試通過媒體驗證且仍對應原螢幕及選片才重建，更新預覽但不重寫設定
`WallpaperController` 預設使用 AVFoundation 與 NSScreen。測試可注入驗證函式、螢幕範圍及無視窗播放器，沿用正式的選片與保存流程

桌布視窗位於桌面層級上方，忽略滑鼠事件並加入所有 Spaces
換片、斷線與結束 App 都停止對應播放器並取消視窗觀察。睡眠與手動暫停優先於逐螢幕可見性。啟用[自動暫停試用選項](README.md#試用逐螢幕自動暫停)時，Wallpaper 只觀察自己的視窗，WallpaperController 合併播放條件。完全遮蔽時保留播放器，訊號不明時不因遮蔽停止播放

## 已採用的開發決策

2026-12-01 定案：採 AppKit＋SwiftUI／Observation、共用狀態與小型 controller 分工，沿用上方目錄；後續功能依此實作，變更決策須在 PR 提供具體需求或量測證據

- AppDelegate 負責組裝物件與轉送系統事件；AppKit 管理選單、桌布視窗與選片對話框，SwiftUI 經 NSHostingView 呈現設定內容
- AppState 是選單與設定畫面的共用狀態來源，不在畫面另存一份選片／暫停狀態；縮圖、載入失敗等單一 view 的暫態資料留在區域 `@State`
- 選片、移除、顯示模式與暫停統一經 WallpaperController；新增畫面不得另寫保存或播放器重建流程
- SettingsStore 封裝既有 UserDefaults，Wallpaper 持有並清理單螢幕播放資源；初始化參數與驗證 closure 作為現有測試替換點
- 不導入整套 MVVM、Clean Architecture、TCA、Combine 或 DI 框架；目前增加 ViewModel 會重複包裝 AppState 與 WallpaperController

SwiftUI 設定介面以 Observation 觀察共用 `AppState`，所有選片、移除、完整顯示與暫停操作交回既有 `WallpaperController`，AppKit 繼續負責視窗與系統通知
`SettingsWindowController` 只持有連接螢幕的顯示資料與單一設定視窗，穩定識別沿用 `displayKey`；關閉視窗移除 hosting view，重開取得最新狀態
`VideoPreview` 以 AVAssetImageGenerator 非同步取得最大 960 × 540 的靜態影格，不建立 AVPlayer，不碰桌布播放；換片或關閉後的取消結果不套回畫面
具名情境由 SettingsStore 以 `wallpaperScenes` 另存 UUID、名稱和依 displayKey 對應的影片路徑及顯示模式。舊版無此資料時載入空清單，原有 `videos` 與 `fits` 保持相容。WallpaperController 在套用前為各目標取得選片 token，全部驗證成功且 token 仍有效才在 MainActor 一次更新選片並重建對應播放器
每日切換以 `dailySchedule` 保存啟用狀態、本地分鐘與情境 UUID。未設定或規則無效時停用。以 Calendar 求當前與下一個切換點，夏令時間缺少的分鐘順延至下一有效時間，多條同時到期採原定時間最晚者，重複分鐘取第一次
WallpaperController 只等待下一個切換點，喚醒、重接、改鐘、換時區與編輯時重算。每時段記錄已處理的螢幕，避免重複通知覆蓋手動換片。過期排程取消後等舊驗證退出再套用新時段，沿用情境選片流程
成功選片才更新記憶體內的 previewRevisions，讓同路徑替換內容也重建預覽；失敗或過期 token 不刷新，不新增設定 key
外部建立的 Observable 物件由 view 接收並讀取即可，不為觀察更新另建 `@StateObject`；只有 SwiftUI 自己擁有的實例才由 `@State` 管理生命週期

### Swift 6 並行規則

- CLI 與 Xcode 共用 Swift 6 模式；AppState、controller、視窗與介面明確標示 `@MainActor`，Observation 不取代 actor 隔離
- 真實影片驗證維持 `nonisolated async`，只接收 URL 並在函式內建立 AVFoundation 物件；不用 `Task.detached` 包住整個選片流程
- `await` 期間可能有新操作插入，成功、錯誤與 pending 清理都保留 token 檢查；Swift 6 編譯通過不能替代這些規則與競態測試
- 不以 `@unchecked Sendable` 或 `nonisolated(unsafe)` 消除並行診斷；先釐清資料持有與隔離邊界
- 目前未啟用 `NonisolatedNonsendingByDefault` 或 default MainActor 等新預設；改動時必須同步 CLI／Xcode 設定並重驗非同步執行行為，不能只改 IDE 選項
- Task 取消不等於底層解碼立即停止；縮圖已避免套用取消結果，生成中取消與實際資源釋放仍依測試計畫驗收

### 增加抽象的條件

只有畫面出現獨立編輯草稿、提交／取消或複雜畫面專屬狀態，才新增該畫面的 ViewModel；有第二種實作或測試確實需要控制外部依賴，才增加 protocol；有實際共用需求才拆 package
目前資料夾用於責任分類，沒有建立額外 Swift module；不為測試先拆 package，也不替每個型別建立 protocol

目錄對應與狀態分工參考 Apple 的 [Xcode 檔案與目錄管理](https://developer.apple.com/documentation/xcode/managing-files-and-folders-in-your-xcode-project/)及 [SwiftUI 模型資料管理](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app/)
上述責任分類與抽象條件是本專案的取捨，並非 Apple 規定的唯一架構；並行設定依 [Swift SE-0461](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md)，不以工具鏈版本推測 feature flag 已啟用
高星數 App 的固定版本比較與當時建議見 [2026-11-29 歷史研究](docs/research/swift-app-structure.md)；採用與未採用的結論以上方現行決策為準，不將歷史建議視為待辦

## 設定與檔案

Bundle ID 為 `local.timmy.mp4wallpaper`，同時是 `UserDefaults.standard` 的設定網域
開發版（`SS_DEV=1`）改用 `local.timmy.mp4wallpaper.dev`，設定網域隨之獨立，不與正式版共用也不遷移

| Key | 內容 |
|---|---|
| `videos` | 顯示器識別碼 → 影片絕對路徑 |
| `fits` | 顯示器識別碼 → 是否完整顯示 |

暫停狀態僅保存在記憶體，不跨啟動保存
登入自動啟動狀態由系統登入項目保存，不寫 UserDefaults；測試一律注入替身，不碰真實登入項目
目前未啟用 App Sandbox，也未使用安全範圍書籤；影片搬移後無法自動追蹤
此次拆檔沒有變更 Bundle ID、設定 key 或顯示器識別方式，不需遷移設定

Integration plan 僅選媒體與預覽案例，IntegrationGUI 才包含視窗播放器；UI 與 IntegrationGUI 在測試程序內以 GUIExclusiveAccess 共用原子目錄鎖，鎖的取得早於 GUI、釋放晚於本例 GUI 清理
直接 Xcode Test 與不同 DerivedData 也受同一把鎖限制；強制中斷殘留鎖需人工確認沒有測試程序後清理，不能自動搶鎖

測試 targets 直接編入所需產品原始碼，沒有為測試拆 package；專用測試 App 透過 AppDelegate 初始化注入獨立設定，正式入口仍使用既有 defaults

## 建置與發布

`config/build.env` 保存產品版本、最低系統、語言模式與發布工具鏈基準；`build.sh` 支援原生與 Universal App，維持開發用 ad-hoc 簽章
`worktree-setup --release` 嚴格檢查發布工具鏈；CI 共用這個檢查，不修改全域 xcode-select
`verify-artifact` 驗證 bundle、Mach-O 架構與最低系統、簽章；`package-dmg` 封裝 App 與 Applications 捷徑
`release` 負責 Developer ID 簽章、公證與票證附加，再產生 DMG 及 checksum，不自動上傳 GitHub
詳細操作與未完成驗收只維護於 [發布文件](docs/RELEASE.md)
