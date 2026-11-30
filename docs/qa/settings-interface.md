# 設定介面驗收

## 實作範圍

- 共用 Observation AppState 與 WallpaperController，單一設定視窗、各螢幕卡片與選單入口
- 靜態影片縮圖、選片、移除、完整顯示及全域暫停；空白、檢查中及錯誤訊息
- 系統深淺色、原生鍵盤控制、VoiceOver 標籤，⌘P 暫停、⌘W／Escape 關閉
- 保留 Bundle ID、videos／fits、displayKey 與既有選片 token 保護；不修改 ROADMAP 完成表

## 自動驗證

- 本機 `zsh build.sh`、`zsh scripts/test` 通過（CLT，未啟動 App）
- 新增無視窗 VideoPreviewTests：產生直式測試影片、縮圖尺寸上限、損壞檔拒絕、取消結果拒絕
- 同路徑回歸：遺失檔放回後重選、成功影片同路徑替換後重選均更新該螢幕預覽 revision；驗證失敗與過期 token 不刷新，revision 不寫入設定
- 預覽取消目前保證不發布取消結果，生成結束時取消 generator；未量測慢速解碼的取消延遲，沒有證據需要另加 cancellation handler，本次維持原實作
- 新增 UI 案例：設定入口、空白卡片、設定／選單共用暫停、單視窗重開；只供已驗證隔離環境執行
- 完整 Xcode Unit／Integration、Debug／Release 與 UI build-for-testing 由 PR CI 執行，本機未安裝完整 Xcode

## 未驗收

未操作宿主桌面，以下需在已配置的 VM／專用 Mac 驗收；編譯與無視窗測試不代表通過

| 情境 | 驗收條件 |
|---|---|
| 設定視窗 | 選單入口重複開啟只有一個視窗；縮放後無遮蔽，關閉後桌布繼續 |
| 選片 | 有效 MP4 更新縮圖與桌布；檢查中保留原影片，無效檔保留原設定並顯示錯誤 |
| 過期操作 | 檢查中移除／斷線後，遲到的成功或失敗不改寫目前狀態 |
| 預覽 | 直橫式裁切符合完整顯示／填滿；無音訊、無額外長期播放；關閉後釋放內容 |
| 控制與重啟 | 卡片和選單同步，重啟保留影片與完整顯示，暫停不跨啟動保存 |
| 鍵盤／VoiceOver | 系統鍵盤導覽可到選片、移除、完整顯示、暫停與關閉；朗讀含螢幕名稱及狀態 |
| 深淺色 | 系統切換後標題、卡片、錯誤及控制皆清楚可辨 |
| 螢幕與系統 | 拔插、睡眠喚醒、Spaces、Stage Manager、桌面滑鼠穿透及結束還原 |

Swift 6 分支整合時須保留 @Observable 與 @MainActor、Xcode sources 註冊及 scripts/test 的 SettingsStore 精確來源；Swift 6 入口已具 MainActor，可移除本分支為 Swift 5 建置加入的 assumeIsolated 包裝
