# 現有架構

Swift 6、macOS 15+，AppKit 選單列 App，AVFoundation 播放，無第三方依賴
Xcode 與 `build.sh` 共用來源及 Info.plist；Debug 為 `-Onone`，Release／CLI 為 `-O`，開發產物採 ad-hoc 簽章，CLI 保留 CLT 支援

## 目錄與責任

| 位置 | 責任 |
|---|---|
| `ScreenSylph/App/` | `main` 啟動；AppDelegate 組裝物件、轉送系統事件；AppState 持有共用狀態與選片識別 |
| `ScreenSylph/MenuBar/` | 選單與設定入口，動作交給 controller |
| `ScreenSylph/Displays/` | `displayKey` 沿用 UUID／ID；WallpaperController 協調螢幕、選片驗證及播放器生命週期 |
| `ScreenSylph/Playback/` | Wallpaper 持有單螢幕視窗與播放器並負責清理；VideoView 更新圖層範圍 |
| `ScreenSylph/Settings/` | SettingsStore 讀寫 UserDefaults；SettingsWindowController 管 AppKit 視窗、選片及錯誤提示；SwiftUI 呈現卡片與縮圖 |

## 已採用的開發決策

- AppKit 管選單、桌布視窗、對話框及系統通知；SwiftUI 透過 NSHostingView／Observation 讀取共用 AppState，所有控制交回 WallpaperController
- 畫面不另存選片／暫停狀態，不另寫保存或播放流程；單一 view 的縮圖／載入狀態留在區域 `@State`
- 依現有責任拆檔，目錄不是獨立 module；不導入整套 MVVM、TCA、Clean Architecture、Combine 或 DI 框架
- 有畫面專屬草稿／提交取消／複雜狀態才加 ViewModel；有第二種實作或測試替換需求才加 protocol；有實際共用需求才拆 package
- 改變上述決策須在 PR 提供需求或量測證據；研究與未採用建議見[結構研究](docs/research/swift-app-structure.md)

## 選片與播放

- 新選片須通過可播放性、影像軌與時長檢查才保存並換片；還原選片只檢查檔案可讀性
- 每次選片有 token；後續選片、移除、斷線或結束 App 使舊操作失效，舊成功／失敗／pending 清理都不得改寫新操作
- `WallpaperController(settings:validateVideo:)` 預設用真實 AVFoundation；測試可替換驗證 closure 控制完成順序，仍共用 token 與保存流程
- 視窗位於桌面層級上方、忽略滑鼠、加入所有 Spaces；換片／斷線／結束時停止並釋放播放器，睡眠與手動暫停共同決定播放狀態

## 設定視窗與縮圖

- SettingsWindowController 只持有連接螢幕資料與單一視窗，沿用 `displayKey`；關閉移除 hosting view，重開讀最新狀態
- VideoPreview 用 AVAssetImageGenerator 取得最大 960 × 540 靜態影格，不建立 AVPlayer、不影響桌布；換片／關閉後不套用取消結果
- 成功選片才更新記憶體內的 `previewRevisions`，使同路徑替換也刷新；失敗或過期操作不刷新、不新增設定 key

## Swift 6 並行邊界

- AppState、controller、視窗與介面用 `@MainActor`；驗證完成後回到同一 actor 檢查 token
- 影片驗證維持 `nonisolated async`，僅接收 URL、在函式內建立 AVFoundation 物件；不以 `Task.detached` 包裝選片
- 不用 `@unchecked Sendable`／`nonisolated(unsafe)` 消除診斷；未啟用 `NonisolatedNonsendingByDefault` 或 default MainActor，改動須同步 CLI／Xcode 並重驗執行行為
- 取消後拒絕結果不代表解碼立即停止；停止延遲與資源釋放依 [V1](docs/plans/testing-adoption.md#定案後收尾順序) 驗收

## 設定與測試隔離

Bundle ID／UserDefaults 網域：`local.timmy.mp4wallpaper`

| Key | 內容 |
|---|---|
| `videos` | 顯示器識別碼 → 影片絕對路徑 |
| `fits` | 顯示器識別碼 → 是否完整顯示 |

暫停不跨啟動保存；未啟用 Sandbox 或安全範圍書籤，影片搬移不會自動追蹤
測試 target 直接編入所需來源，測試 App 經 AppDelegate 注入獨立 defaults；GUI 共用 `GUIExclusiveAccess` 鎖，環境與清理依[測試規範](Tests/README.md)

版本與工具鏈只在 `config/build.env` 維護；建置、驗證、封裝與正式簽章操作見[發布文件](docs/RELEASE.md)
