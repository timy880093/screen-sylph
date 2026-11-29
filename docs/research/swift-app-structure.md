# 高星數 macOS App 結構比較

查詢日期：2026-11-29
範圍：6 個與選單列、顯示器、影片或 SwiftUI 介面相關的公開 App，檢查預設分支原始碼、目錄與 Xcode 設定
星數取自當日 GitHub repository API，是篩選依據而非架構品質評分；下方原始碼連結固定至查詢時的 commit

## 樣本與觀察

| App／當日 stars | 實際結構與程式證據 | 對 ScreenSylph 的啟示 |
|---|---|---|
| [Ice](https://github.com/jordanbaird/Ice)／30,128 | [`Ice/`](https://github.com/jordanbaird/Ice/tree/11edd39115f3f43a83ae114b5348df6a0e1741cf/Ice) 分 `Main`、`MenuBar`、`Settings`、`UI`、`Permissions` 等責任；[`AppState`](https://github.com/jordanbaird/Ice/blob/11edd39115f3f43a83ae114b5348df6a0e1741cf/Ice/Main/AppState.swift) 是 `@MainActor ObservableObject` 並持有各 manager；Settings 再分 managers／panes | 最接近選單列 App 的參考：功能分組與共用應用狀態可以並存，不需先設全域 `Models/Views/ViewModels` 三層 |
| [Stats](https://github.com/exelban/stats)／43,739 | [`Modules/`](https://github.com/exelban/stats/tree/fa4235cd83f19f05d9369dd10c3d2ca8ab880fc6/Modules) 依 CPU、RAM、Disk 等功能分組，另有 `Kit/`；[`CPU`](https://github.com/exelban/stats/blob/fa4235cd83f19f05d9369dd10c3d2ca8ab880fc6/Modules/CPU/main.swift) 匯入 Kit、繼承 Module，持有該功能的 views 與 readers | 模組層有多個功能實際共用才值得抽出；目前 ScreenSylph 不需要仿製 Kit 或 package |
| [IINA](https://github.com/iina/iina)／47,362 | [`iina/`](https://github.com/iina/iina/tree/d71bb5c0feca2dbd9871a97f9091ad44d1079c1d/iina) 大量 Swift／XIB 平鋪，包含 `PlayerCore`、`PlayerWindowController`、`MPVController`；[`Configs/`](https://github.com/iina/iina/tree/d71bb5c0feca2dbd9871a97f9091ad44d1079c1d/Configs) 分離產品與建置設定；[`PlayerCore`](https://github.com/iina/iina/blob/d71bb5c0feca2dbd9871a97f9091ad44d1079c1d/iina/PlayerCore.swift) 管理播放器實例及播放動作 | 高星數不代表目錄值得照搬；借用播放與視窗責任分離即可，不複製大型平鋪目錄或目前用不到的配置矩陣 |
| [MonitorControl](https://github.com/MonitorControl/MonitorControl)／34,891 | [`MonitorControl/`](https://github.com/MonitorControl/MonitorControl/tree/7cfe64500d19cbbcbf82121a91c826f658a403bd/MonitorControl) 使用 `Model`、`View Controllers`、`Support`、`UI`；[`DisplayManager`](https://github.com/MonitorControl/MonitorControl/blob/7cfe64500d19cbbcbf82121a91c826f658a403bd/MonitorControl/Support/DisplayManager.swift) 持有 displays，管理螢幕覆蓋視窗與硬體相關行為 | AppKit 系統整合仍適合專責 controller／manager；不必把螢幕生命週期包成 UI ViewModel |
| [Aerial](https://github.com/JohnCoates/Aerial)／21,318 | [`Aerial/Source/`](https://github.com/JohnCoates/Aerial/tree/6b4aa82ab3d5e247a198d86c3d645fcf68c98fec/Aerial/Source) 分 `Controllers`、`Models`、`Views`，Models 再依 Cache、Downloads、Hardware、Prefs 等細分；另有 App 與螢幕保護程式的需求 | 分層是可行選項，但其下載、快取與硬體功能遠多於本專案，沒有理由照搬完整層級 |
| [CodeEdit](https://github.com/CodeEditApp/CodeEdit)／23,139 | [`Features/`](https://github.com/CodeEditApp/CodeEdit/tree/fa2aebd86373211c78626074b53ab75010767575/CodeEdit/Features) 有 Editor、Settings、SourceControl、TerminalEmulator 等功能；Settings 內再分 Models／Pages／Views；[`SettingsView.swift`](https://github.com/CodeEditApp/CodeEdit/blob/fa2aebd86373211c78626074b53ab75010767575/CodeEdit/Features/Settings/SettingsView.swift) 用 `@StateObject SettingsViewModel` 處理返回按鈕、捲動與鍵盤事件，同時 View 自己持有選取頁面與搜尋文字 | 功能分組可以搭配局部 ViewModel；這份證據不等於整個 App 都必須 MVVM，也不代表每個 View 都需配一個 ViewModel |

Plash 雖有 4,046 stars、產品用途接近，但[查詢時的公開樹](https://github.com/sindresorhus/Plash/tree/79728c9717d69e165b4eea587af2897278732d42)只有 README 與展示資產，無法核對 App 原始碼，因此未納入結構樣本

## 測試與 Xcode 的實際差異

- Ice 的 [`project.pbxproj`](https://github.com/jordanbaird/Ice/blob/11edd39115f3f43a83ae114b5348df6a0e1741cf/Ice.xcodeproj/project.pbxproj) 與 CodeEdit 的 [`project.pbxproj`](https://github.com/CodeEditApp/CodeEdit/blob/fa2aebd86373211c78626074b53ab75010767575/CodeEdit.xcodeproj/project.pbxproj) 都使用 `PBXFileSystemSynchronizedRootGroup`，可作為同步實體資料夾的參考；Stats、IINA、MonitorControl、Aerial 的專案檔未見此型別，不能稱同步資料夾是高星數 App 的共同要求
- Stats 有 [`Tests` unit-test target](https://github.com/exelban/stats/blob/fa4235cd83f19f05d9369dd10c3d2ca8ab880fc6/Stats.xcodeproj/project.pbxproj)，[`KitTests`](https://github.com/exelban/stats/blob/fa4235cd83f19f05d9369dd10c3d2ca8ab880fc6/Tests/Kit.swift) 以 XCTest 檢查版本比較與單位格式等規則；CodeEdit 的 [`CodeEditTests/Features/`](https://github.com/CodeEditApp/CodeEdit/tree/fa2aebd86373211c78626074b53ab75010767575/CodeEditTests/Features) 對應功能組織測試
- Aerial 雖有測試 target 與 `Tests/`，但 [`PreferencesTests.swift`](https://github.com/JohnCoates/Aerial/blob/6b4aa82ab3d5e247a198d86c3d645fcf68c98fec/Tests/PreferencesTests.swift) 整段測試被註解；不能用資料夾存在推論測試有效，也未在本次執行這些外部專案的測試

## 對 ScreenSylph 的建議

以下是依目前 9 個 Swift 來源檔、共 327 行（不含測試），以及下一階段設定介面需求所作的專案判斷，不是外部專案的共同規定，也尚未實作

採淺層的功能／責任分組，保留單一 App target。最有價值的目錄調整是將 `Displays/` 與 `Playback/` 收攏成 `Wallpaper/`：目前 `WallpaperController` 不只管理顯示器，也協調選片驗證、設定保存與播放，放在 Displays 容易誤導責任邊界；`DisplayIdentity` 目前供桌布與螢幕選單共用，暫不必另立系統共用層

```text
ScreenSylph/
├── App/
│   ├── main.swift
│   ├── AppDelegate.swift
│   └── AppState.swift
├── MenuBar/
│   └── MenuBarController.swift
├── Wallpaper/
│   ├── WallpaperController.swift
│   ├── Wallpaper.swift
│   ├── VideoView.swift
│   └── DisplayIdentity.swift
├── Settings/
│   └── SettingsStore.swift
└── Resources/
    └── Info.plist
```

- `AppState` 暫留 App：共用狀態已有明確位置，不為對齊別人的命名而改型別或新增一層 Model
- `SettingsStore` 現在可維持原位；下一階段真正新增 Settings 畫面時，再將儲存移至 `Persistence/SettingsStore.swift`，讓 `Settings/` 聚焦畫面。這是語意選擇，Ice 將設定 managers 與 panes 放在同一功能底下也成立
- `Resources/Info.plist` 不必移動；目前只有一份共用設定，沒有依環境／多產品拆出 `Configuration/` 與一組 xcconfig 的需求
- 不新增 `Features/`、`Core/`、`Shared/` 空殼層，不引入 package、TCA 或依賴注入框架；目前功能數量與重用需求不足以抵銷維護成本
- MVVM 採畫面需要時局部加入：後續設定畫面若有編輯草稿、獨立驗證或複雜衍生狀態，再設 SettingsViewModel；桌布視窗、螢幕事件與播放器資源管理仍由 controller 負責

目錄收攏時必須同步更新 `scripts/test` 中的 `Displays/`、`Playback/` 固定路徑、Xcode group／檔案參照與 ARCHITECTURE 目錄表；`build.sh` 的遞迴來源搜尋可保留，搬移後仍須重跑建置與測試

實作優先順序：正式的 `ScreenSylphTests` target 與分責任測試檔，高於純粹更名；其次才是 Wallpaper 目錄收攏；同步 Xcode 資料夾則依新增檔案漏加 target 與協作衝突的實際情況採用。這些建議不取代 ROADMAP 的排程，也不改變既有 Bundle ID、設定 key、顯示器識別與命令列建置要求

正式測試 target 的設計依 ROADMAP 第 3 階段採 Swift Testing 驗證規則、XCTest 驗證 UI，沿用既有測試案例並保留 `scripts/test` 的 CLT 入口；目前 CI 已有完整 Xcode 建置。單一 App target 不排斥另外建立 test target，也不預設必須抽出 package

導入時需先決定無宿主測試或 App 宿主測試的來源與啟動配置；測試設定使用獨立 UserDefaults 網域。若測試會啟動 App，還須隔離啟動還原流程，避免讀取正式選片並開始播放。此行為尚未建立 test target 實測，不視為已完成的隔離保證

## 資料邊界

本次檢查預設分支完整目錄樹、上述代表性檔案與部分 Xcode project 設定，沒有全面審查六個 App 的所有程式、測試品質或效能。未因檔名缺少 ViewModel 就推論整個專案不使用 MVVM，也未因專案高星數而視其歷史結構為最佳實踐
