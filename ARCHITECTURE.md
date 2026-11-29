# ScreenSylph 技術設計

已確認的開發方向，尚未全部實作；目前進度與驗收見 [ROADMAP.md](ROADMAP.md)，未定功能見 [BACKLOG.md](BACKLOG.md)

## 技術選擇

| 選擇 | 本專案用途 |
|---|---|
| Xcode App 專案 | 集中管理編譯、介面預覽、除錯、測試與簽章，保留命令列建置 |
| SwiftUI | 設定視窗、螢幕卡片、影片預覽與操作控制 |
| AppKit | 選單列、桌布視窗與 macOS 系統互動 |
| AVFoundation | 影片解碼與循環播放 |
| Observation | 加入 SwiftUI 時，以 `@Observable` 管理畫面需要的狀態 |

採用 Xcode 專案是維護便利性的選擇，不是功能限制；既有程式逐步移入，無須整套重寫
SwiftUI 與 AppKit 可混用，上表是本專案分工，不代表框架能力限制

## 責任分工

| 部分 | 責任 |
|---|---|
| 介面 | 顯示資料、接收操作，不直接建立播放器或寫入設定 |
| App 狀態 | 保存目前螢幕、選片與播放狀態，協調操作結果 |
| 螢幕管理 | 偵測螢幕接上、拔除與配置改變，以穩定識別碼對應設定 |
| 播放管理 | 管理各螢幕的桌布視窗、播放器、暫停與資源釋放 |
| 設定儲存 | 保存與還原選片及顯示模式，保留既有設定相容性 |

操作流程：選擇影片 → 驗證檔案 → 更新狀態並執行播放 → 保存有效設定；失敗時顯示原因，不誤標為播放成功

先依責任拆檔，有重用或獨立測試需求再拆 Swift package，不預先導入 TCA、完整 Clean Architecture 或為每個畫面建立 ViewModel

## 開發與品質原則

- **介面**：依 Apple macOS 設計指引使用原生控制項，選單列放常用操作，完整選項放設定視窗；處理深淺色、鍵盤、輔助使用與空白／錯誤狀態
- **並行**：逐步導入 Swift 6 資料競爭檢查，明確管理 UI 隔離與耗時工作；`async` 不代表背景執行，過期任務不得覆寫較新的選片
- **資源**：明確管理播放器、觀察者與非同步工作的生命週期，換片、移除螢幕與結束時清理資源
- **量測**：使用 Instruments 與 Xcode Memory Graph 找出 CPU、記憶體與卡頓原因，依量測結果改善
- **測試**：設定與播放規則使用 Swift Testing；UI 自動化與效能測試使用 XCTest；系統整合行為以實機驗收
- **資料與權限**：本機桌布不需帳號、API key、資料上傳或遙測，只取得功能必要權限；若採 Sandbox，使用安全範圍書籤保留選取影片的存取授權
- **依賴**：優先原生 API，必要時以 Swift Package Manager 管理第三方套件並記錄解析版本；開發技能不是 App 執行依賴，若使用 SwiftUI Expert，固定審查版本，腳本另行審查
- **發佈**：對外發佈時採 Developer ID 簽章與公證；通路、Sandbox、自動更新與支援範圍另行評估，不視為已完成

## 官方依據

- [SwiftUI 與 AppKit 整合](https://developer.apple.com/documentation/swiftui/appkit-integration)、[Observation](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app/)
- [macOS 設計指引](https://developer.apple.com/design/human-interface-guidelines/designing-for-macos)、[Swift 並行機制](https://www.swift.org/blog/swift-6.2-released/)
- [測試工具](https://developer.apple.com/documentation/xcode/adding-tests-to-your-xcode-project)、[效能改善](https://developer.apple.com/documentation/xcode/improving-your-app-s-performance)
- [Sandbox 檔案授權](https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox)、[公證](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)
