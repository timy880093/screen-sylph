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
- 完整 Xcode Unit／Integration、Debug／Release 與 UI build-for-testing 由本機 `zsh scripts/verify-local` 執行；GitHub 只跑 Linux `static`

## 設定快捷鍵複驗

2026-12-21，macOS 27.3 arm64，基線 `c8775ab`。外部送鍵未在設定視窗觀察到事件，改用暫存 Dev 建置，透過 `NSApp.postEvent` 將按鍵送到已開啟的設定視窗，並以本機事件監聽確認送達。只在暫存副本加入測試入口

- 基線與修正後均可用 ⌘P 暫停再繼續，⌘W 關閉後可從選單重開
- 基線兩次收到 Escape 後視窗仍存在。由設定視窗處理 AppKit 取消動作後，同一組事件下 Escape 會關閉視窗
- 以輔助使用按鈕文字及 Dev 視窗清單核對。此測試未涵蓋實體鍵盤、VoiceOver 與隔離環境的 `testSettingsKeyboardShortcuts`

## 未驗收

下表是完整驗收條件，並非全部未做：單螢幕的設定視窗、選片、控制與重啟、鍵盤、VoiceOver 標籤、深淺色，已在 Lume VM 手動驗收，見[驗收紀錄](lume-vm-acceptance.md)；一般操作進度另見[本機 Dev 複驗](local-functional-test.md)。仍缺的是 UI 自動測試（UI1 選檔案例待處理 runner 的區域網路授權視窗）、檢查中移除／斷線、VoiceOver 實際語音、實體鍵盤與實體螢幕。隔離測試與硬體驗收依[測試規範](../../Tests/README.md)另行追蹤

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
- 當時未量測的底層停止延遲與解碼器資源，已由下節補上；UI2 載入中關閉／換片後不發布舊縮圖及畫面釋放仍需 Lume macOS VM 驗收，H3 原負責的長時間資源趨勢於 2026-12-25 決定不做，未驗證
- wt-review 的 tech lead／Swift 並行與 QA 均未發現程式 blocking；驗收狀態 finding 已修正，不另加「必須主動中斷解碼」的產品需求

## 取消後的底層停止與資源釋放

2026-12-25，Apple M4、macOS 27.3、Xcode 26.3，無視窗的暫存 probe 直接編入產品 `VideoPreview.swift`，走不帶 composition 的正式呼叫路徑。素材為 `MediaFixture` 合成的 H.264，暖機 5 次後開始，取消時間點輪流設在開始後 0 至 4 ms

**結論**：取消不會中斷已送出的那一格，工作會做完該格才停，之後沒有觀察到持續活動。反覆取消後，本程序與解碼服務的資源沒有比正常完成累積更多，未發現需要修改產品程式的洩漏

### 停止延遲

每輪以約 0.5 ms 間隔取樣。單位為 ms，格式為中位數／p95／最大值，從取消起算

| 觀察點 | 1080p 取消 200 次 | 1080p 取消 600 次 | 4K 取消 100 次 |
|---|---|---|---|
| 函式返回 | 6.95／10.83／13.02 | 15.40／24.74／29.51 | 36.74／47.16／73.99 |
| 素材檔最後一次仍開啟 | 6.49／10.39／12.60 | 14.94／24.22／28.99 | 36.29／46.82／73.38 |
| 本程序最後一次 CPU 增加 | 7.59／11.95／126.96 | 16.56／27.42／164.80 | 38.06／130.56／163.39 |
| 解碼服務最後一次 CPU 增加 | 7.74／11.88／108.47 | 16.08／25.84／162.27 | 37.69／48.37／74.83 |

- 1080p 從開始到返回的中位數，取消組 200 次為 8.55 ms，正常完成組為 7.58 ms，解碼服務每次使用的 CPU 也相近（約 4.8 與 4.3 ms），據此判斷取消沒有縮短工作。各次執行的系統負載不同，不宜跨欄比較快慢
- CPU 訊號的門檻是單次取樣增加超過 0.02 ms，尾端包含取樣期間的零星喚醒。正常完成組同樣出現 132 至 138 ms 的離群值，因此 CPU 只看中位數，不用來訂期限

### 資源是否回到基準

解碼在本次執行才出現的 `VTDecoderXPCService` 內進行，其 CPU 隨輪數增加，所以兩個程序都要量。數值為開始 → 結束並靜置 2 秒

| 1080p 情境 | 素材 fd | 本程序 footprint | 本程序 Mach port | 解碼服務 footprint | 解碼服務 heap |
|---|---|---|---|---|---|
| 取消 600 次 | 0 → 0 | 9056 → 9328 KB | 117 → 120 | 3776 → 5632 KB | 962 → 1040 KB |
| 控制組：正常完成 600 次 | 0 → 0 | 8928 → 9328 KB | 119 → 120 | 3792 → 5616 KB | 957 → 1098 KB |
| 對照：刻意保留 200 個 generator | 0 → 1 | 9184 → 18304 KB | 115 → 119 | 3792 → 5552 KB | 957 → 1009 KB |
| 對照：刻意保留 50 個解碼 session | 0 → 0 | 9024 → 9488 KB | 116 → 276 | 3776 → 20705 KB | 957 → 508283 KB |

- 兩個對照證明訊號能分辨洩漏：留住 generator 會讓素材保持開啟、本程序每個約增加 45 KB；留住解碼 session 會讓 Mach port 每個約增加 3 個、扣除取消組的增幅後解碼服務每個約多 300 KB。取消組都沒有這些趨勢
- 解碼服務 footprint 在取消約 240 次後持平於 5.5 至 5.6 MB。heap 仍有少量增加，但取消組的增幅低於正常完成組，屬系統服務共同行為，不是取消造成
- 執行緒數維持 10 上下，IOSurface 區段在取消組維持 1 個。同一路徑保留多個 generator 時素材 fd 只顯示 1，因此 fd 適合判斷「是否歸零」，不能用來計算洩漏數量

### 自動測試

- `repeatedCancellationClosesSourceFile` 先保留 generator，確認素材仍開啟，再放開並確認關閉；接著 50 輪都等素材開啟後才取消，只接受 `CancellationError`，且素材須在 1 秒內關閉。1 秒約為實測最慢值 74 ms 的 13 倍，用來攔截未釋放，不是效能門檻
- 只跑 `VideoPreviewTests` 連續 20 次，閒置時與另開 20 個滿載程序時均 20／20 通過，該案例最久 2.20 秒
- 三種刻意破壞都會讓案例失敗：取消後由產品碼持有 generator、測試不取消、移除產品的取消檢查
- CPU、footprint、Mach port、解碼服務訊號受系統負載或私有服務影響，只作本次證據，不加入自動測試

### 限制

- 只涵蓋 M4 上的合成 H.264 1080p／4K，未量 HEVC、HDR、Intel 或其他 macOS 版本
- 以程序外部可見的資源與對照組推論釋放，無法列舉硬體解碼器或系統服務的內部狀態
- 無視窗量測不涵蓋設定視窗關閉與換片，仍由 UI2 驗收
