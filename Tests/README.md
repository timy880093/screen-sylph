# 測試操作

## 不操作桌面的測試

```sh
zsh scripts/test                    # CLT 相容性 smoke
zsh scripts/test-xcode Unit         # 發布基準 Xcode 26.2、無 App host
zsh scripts/test-xcode Integration  # 真實 AVFoundation、無視窗
```

最低 macOS 15，CLI 與 Xcode 均使用 Swift 6 語言模式
`ScreenSylph` scheme 的預設 Test 僅跑 Unit；Integration 與 UI 有獨立 scheme／test plan
CLI 僅保留編譯／連結及舊設定載入 smoke；完整規則集中於 Swift Testing，不能以最佳化編譯 CLI 的 assert 測試
完整 Xcode 執行 `zsh scripts/test-mutation`，在暫存副本移除過期選片保護，確認對應案例失敗、還原後通過，證據保存於 build/test-results
本機只有 CLT 時不能執行 Swift Testing；不以 CLI smoke 代替 Unit／Integration

Unit 編入必要的 AppState／SettingsStore 原始碼，不載入 AppDelegate
Unit 啟用平行執行以驗證 UUID 網域互不污染；Integration／UI 維持串行 runner
Integration plan 明確選取 MediaIntegrationTests 與 VideoPreviewTests；播放器視窗只屬於 IntegrationGUI plan，CI 三輪獨立執行無視窗集合
Integration 使用不存在的顯示器識別測 controller，並真實產生／解碼短 MP4，不建立 NSWindow、不發送全機事件
因此它不能證明桌布視窗、循環播放器、滑鼠穿透或實機螢幕行為正確
各例的 defaults 與媒體目錄使用 UUID；一般失敗時自動清理，程序遭強制停止可能留下測試網域／暫存素材，只能依測試前綴定向清除

## 隔離環境的 UI 測試

UI 包含空白選單／結束與設定視窗共用暫停 smoke，均尚未在隔離環境實際執行；NSOpenPanel 可行性與完整流程仍未驗收
CI 僅 `build-for-testing`，不執行 GUI；不得在使用者工作桌面試跑

環境建立、互斥與中斷清理見 [隔離 GUI runner](../docs/qa/isolated-gui-runner.md)；UI 入口先執行唯讀 preflight
在已建立、已登入 GUI 的 macOS VM 或專用測試 Mac 內，由環境管理者建立 `/Users/Shared/ScreenSylphUITestEnvironment.json`：

```json
{"kind":"macos-vm","hostname":"填入該客體的 hostname"}
```

專用實機使用 `dedicated-mac`；hostname 必須等於該機 `ProcessInfo.processInfo.hostName`，可用 `swift -e 'import Foundation; print(ProcessInfo.processInfo.hostName)'` 查詢
標記只是管理者對隔離環境的明確配置，不是虛擬化偵測或安全邊界；不得為了跳過檢查在工作 Mac 建立標記
客體需自行備妥完整 Xcode、GUI session 及系統要求的自動化權限；腳本不修改權限、不停用鎖定

```sh
SCREENSYLPH_UI_TESTS=1 zsh scripts/test-xcode UI
```

測試 runner 與測試 App 必須都在客體／專用 Mac 執行，同一 GUI session 只允許一份 GUI job；UI 與 IntegrationGUI 在測試程序建立 GUI 前原子取得共用目錄鎖，完成本例 GUI 清理後釋放，直接 Xcode Test 也適用
共享鎖可用 `zsh scripts/test-gui-lock` 無 GUI 驗證；播放器套件與手動 workflow 見 [播放整合測試](../docs/qa/playback-integration.md)
未找到環境標記或 hostname 不符會失敗，不會跳過後回報通過；UI plan 只對 runner 設定啟用值
測試 App 使用 `local.timmy.mp4wallpaper.tests.app`，只接受 Debug 與有效的 session UUID；正式 App 不編入 TestLaunchConfiguration，Release 測試 App 建置會被拒絕
每次測試以 `ScreenSylphUITests.<UUID>` 網域啟動，不能讀取正式選片；未來重啟案例須沿用同一個 session

## 結果與限制

`test-xcode` 每次產生新的 `build/test-results/*.xcresult`；失敗保留結果，CI 上傳附件
任何非預期 skip／零案例都視為失敗；本輪沒有自動重試，首次失敗必須保留
UI 逾時預設 30 秒、上限 60 秒，單個元素等待 5 秒；失敗清理只結束測試 App
不能將綠燈的無視窗整合測試或 UI 編譯結果當成實機驗收

任務狀態與後續範圍統一維護於[導入計畫](../docs/plans/testing-adoption.md)
