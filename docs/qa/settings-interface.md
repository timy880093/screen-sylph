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
- 預覽函式在取消後拒絕回傳影格，生成結束時取消 generator；生成中測試及未驗收邊界見下節，畫面 publication 仍屬 UI2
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

整合 PR16 已保留 @Observable／@MainActor、previewRevisions、Xcode sources 與 CLI 精確來源；Swift 6 入口移除多餘的 assumeIsolated 包裝，最新整合證據見 settings-playback-integration.md

## 生成中取消的證據邊界

- `cancellationAfterFrameProcessingStartsRejectsThumbnail` 使用 `MediaFixture.video()` 的 64 × 48 合成影片，先經相同 Core Image composition 與產品函式成功取得影格，再進行取消組
- 開始證據是 AVFoundation 呼叫影格處理 callback；callback 以有限閘門保留尚未完成的影格，測試確認函式未完成才 `Task.cancel()`，接著放行原影格。不是在呼叫前取消，也不靠固定 sleep 猜進度
- 開始及放行後完成各有 5 秒條件式期限；callback 最多等待 15 秒，失敗清理也會放行。取消組只接受 `CancellationError`，解碼錯誤、callback 逾時或成功回傳影格均不能算通過
- 產品只增加預設 nil 的 composition 參數作為測試接點，`image(at:)`、尺寸設定、取消檢查及 defer 清理維持原邏輯；無新增播放器、設定或框架
- 本機 CLT：`zsh build.sh`、`zsh scripts/test` 通過；另以 ignored `build/v1-evidence` 的 assert probe 實際執行相同合成素材／callback 閘門，控制組與明確取消結果通過。暫存副本移除 `thumbnail` 的 `Task.checkCancellation()` 後，同 probe 以 `notCancelled` 失敗，能攔截回傳取消結果的回歸。此 probe 不替代 Swift Testing，完整 Xcode 26.2 Unit／Integration 由 [PR #21 CI](https://github.com/timy880093/screen-sylph/pull/21/checks) 驗證，真實 xcresult／summary／tests JSON 保存在 CI 附件，合併須核對最新 head 的兩項 required checks
- 已證明放行後產品函式有期限地結束且不回傳取消結果；原有 defer 會呼叫 `cancelAllCGImageGeneration()`，但未量測取消到解碼停止的延遲，也未觀察 generator／解碼器資源實際釋放。不宣稱立即停止或存在洩漏，V1 保留未完成
- UI2 的載入中關閉／換片後不發布舊縮圖，以及關閉畫面的資源釋放仍需 QA 在已配置 VM／專用 Mac 驗收；本次不操作工作桌面
- wt-review：獨立 tech lead／Swift 並行與資深 QA review 無 blocking finding；QA 建議的負向 probe 已執行，未以 review 代替 CI 或 GUI 驗收
