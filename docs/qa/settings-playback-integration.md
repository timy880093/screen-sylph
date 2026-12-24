# 設定與播放測試整合驗證

## 基準與交付

- PR：[#16](https://github.com/timy880093/screen-sylph/pull/16)，分支 `refactor/integrate-settings-playback`
- main 基準：`5a703f3cffc2f5f50623f5fc4dc7b0fc48bb87e8`
- 合入 PR13 `72c91d7ab429d95d22d86a94da7d653e299001fd`、PR15 `076eb883b3e8fb3867f28f781b5220f090c219b5`、PR14 `8ea914be6be8ca49d2504b488f3290c81b760bef`
- 保留 Swift 6／MainActor、Observable／previewRevisions、成功 token 後刷新與共用選片；CLI 精確編入 SettingsStore，Xcode 保留所有新 sources
- 真實延遲競態以 MainActor ValidationGate 持有等待狀態，沒有 unchecked Sendable；GUI 鎖在測試程序內取得，UI terminate 後釋放，helper 僅編入 UI／Integration targets
- Integration 明選 MediaIntegrationTests 6 項與 VideoPreviewTests 5 項，GUI suite 只在 IntegrationGUI plan

## 驗證

本機 macOS 15.7.4 arm64、CLT Swift 6.2.3；完整 Xcode 僅由 CI 驗證，不操作宿主桌面或本機磁碟

| 檢查 | 結果 |
|---|---|
| 原生建置、CLI smoke | 完整整合後通過 |
| Universal 建置 | Swift 6／設定介面整合後通過；完整整合再由 CI 驗證 |
| GUI 共享鎖自測 | 跨程序雙方向競爭、拒絕不移除原鎖、正常／錯誤釋放通過，沒有建立 GUI |
| MediaFixture Swift 6 typecheck | 通過；既有 exporter 輪詢 API 有 deprecated 警告，保留原有逾時及取消語意，無 actor 錯誤 |
| Xcode sources 與格式 | helper 存在於 UI／Integration、未加入正式 App；預覽來源與測試齊全，pbxproj 語法通過 |
| CI Integration | [run 46416442270](https://github.com/timy880093/screen-sylph/actions/runs/46416442270)：三輪各 11 tests／2 suites 通過，耗時 6.768／5.067／6.737 秒；IntegrationGUI 僅編譯通過 |
| CI build | 同一 run 通過：native／Universal、發布腳本、Xcode Debug／Release、Unit 9 項、mutation、共享鎖自測與 UI 僅編譯；無 actor／Sendable 診斷 |

程式驗證基準：`97ce7243e75ef13cecc6eba3f727dc0f373c2ad2`；最終文件提交不改產品碼，最新 head 檢查以 PR checks 為準

## 未驗收與風險邊界

設定介面與 Swift 6 已實作；產品 GUI 仍未操作，深淺色、鍵盤／VoiceOver、原生選片、設定視窗與桌布同步以 [設定驗收](settings-interface.md) 為準
播放器循環／資源釋放案例與手動 workflow 已交付，GUI 僅編譯；真實 GUI 需 Lume macOS VM；播放器入口的強制中斷清理與三輪穩定性已於 2026-12-25 驗證，見[I3 補驗](playback-integration.md#i3-補驗2026-12-25)
拔插螢幕、睡眠喚醒、Spaces、Stage Manager、滑鼠穿透、效能、正式發布及跨 OS／Intel 驗收均未完成
本機不執行 DMG 掛載；CI 保留既有發布檢查，建置或無視窗綠燈不能代替上述驗收
