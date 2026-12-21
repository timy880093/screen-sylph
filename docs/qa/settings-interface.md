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
- 共用暫停 smoke 補上由選單繼續後，設定按鈕與重新開啟的選單同步恢復；只測可見接線，不證明實際播放，仍未在隔離環境執行
- 完整 Xcode Unit／Integration、Debug／Release 與 UI build-for-testing 由 PR CI 執行，本機未安裝完整 Xcode

## 設定快捷鍵複驗

2026-12-21，macOS 27.3 arm64，基線 `c8775ab`。外部送鍵未在設定視窗觀察到事件，改用暫存 Dev 建置，透過 `NSApp.postEvent` 將按鍵送到已開啟的設定視窗，並以本機事件監聽確認送達。只在暫存副本加入測試入口

- 基線與修正後均可用 ⌘P 暫停再繼續，⌘W 關閉後可從選單重開
- 基線兩次收到 Escape 後視窗仍存在。由設定視窗處理 AppKit 取消動作後，同一組事件下 Escape 會關閉視窗
- 以輔助使用按鈕文字及 Dev 視窗清單核對。此測試未涵蓋實體鍵盤、VoiceOver 與隔離環境的 `testSettingsKeyboardShortcuts`

## 未驗收

一般操作進度見[本機 Dev 複驗](local-functional-test.md)，完整條件如下。隔離測試與硬體驗收依[測試規範](../../Tests/README.md)另行追蹤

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

- `cancellationAfterFrameProcessingStartsRejectsThumbnail` 使用 `MediaFixture.video()` 的 1920 × 1080 合成影片，先經相同 Core Image composition 與產品函式成功取得 960 × 540 影格，再進行取消組
- AVFoundation 真實影格 callback 內直接呼叫 `Task.cancel()`，接著正常 `finish` 原影格；此時函式還在等待 `image(at:)`。取消 handle 在 MainActor yield 前裝入，未使用人工閘門／放行或固定 sleep 猜進度
- 取消組只接受 `CancellationError`；另外確認已進入的 callback 全部結束、每次 callback 的來源影格、generator 及其 asset 的弱參照均歸零。生成與生命週期各沿用 5 秒測試期限，防止卡住／持有回歸，不是效能 SLA；逾時、解碼錯誤或成功回傳取消影格均失敗
- 產品保留原有 `image(at:)`、取消檢查與 defer 清理，只增加預設不執行工作的生成結束觀察 closure。弱參照在生成結束後才交給 MainActor 測試觀察，避免把非 Sendable 的 generator 提前跨隔離域共用
- 日誌記錄取消到函式結束、callback 結束及弱參照歸零的觀察上界；觀察上界包含輪詢及斷言時間，不可當精準解碼器釋放時間。callback 結束是測試提供的影格處理工作結束，弱參照歸零只證明觀察到的 `CIImage`、`AVAsset`、`AVAssetImageGenerator` 物件不再存活
- 2026-12-22 本機以產品函式與相同觀察程式測試 5 支指定 MP4，各跑 10 輪。50 次正常生成、50 次取消均符合預期，取消至全部弱參照歸零的觀察上界介於 7.31 至 12.27 ms（每 2 ms 輪詢）。暫存測試副本刻意強持有來源影格，5 秒後 generator 和 asset 已釋放，影格檢查仍如預期逾時
- 本機 CLT 暫存 probe：先在產品副本的生成結束處加入弱參照觀察，無閘門的三次取消到函式結束為 6.94／3.61／3.83 ms，callback 均結束且弱參照歸零；正式邏輯 probe 同樣通過。值僅為這個合成素材的觀察，未據此制定回歸門檻
- 負向 probe：暫存副本移除 `thumbnail` 的取消檢查會以 `notCancelled` 失敗；刻意額外持有 generator 則因弱參照未歸零而逾時。原始產品碼還原後通過，探針／原始輸出只保留在 ignored `build/v1-lifecycle`
- 本機 `zsh build.sh`、`zsh scripts/test` 通過；完整 Xcode 26.2 Unit／Integration 由 PR CI 執行，需核對最新 head 的 required checks、三輪真實結果與 CI 附件，CLT probe 不替代 Swift Testing。上述案例無 App host／視窗，可在既有 hosted macOS CI 重現，不需專用硬體
- V1 已補生成中取消與可觀察物件生命週期證據，但總項仍未完成：底層取消停止延遲與解碼器資源量測尚未驗收，未證明底層解碼器全部資源釋放，也不宣稱立即停止或洩漏。底層停止延遲缺口仍留在 V1；H3 另負責長時間資源趨勢，UI2 載入中關閉／換片後不發布舊縮圖及畫面釋放仍需 Lume macOS VM 驗收
- wt-review 的 tech lead／Swift 並行與 QA 均未發現程式 blocking；驗收狀態 finding 已修正，依原 V1 合約保留總項未完成，不另加「必須主動中斷解碼」的產品需求
