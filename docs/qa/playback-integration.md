# 播放整合測試交付與驗收

基準：2026-11-30 `origin/main` 的 `5a703f3`，分支 `feat/playback-integration-tests`

## 測試範圍

| 集合 | 正式呼叫路徑與斷言 | 執行邊界 |
|---|---|---|
| Integration | AVFoundation 橫／直式 H.264、解碼、音軌 MP4、純音訊拒絕、遺失與損壞素材、設定保存；兩個 `selectVideo` 真實先後呼叫，在第一個驗證暫停後完成第二個，分測過期成功與失敗 | 無視窗，使用不存在的顯示器 key 或注入模擬螢幕，不啟動 AppDelegate |
| Integration | 重建控制器、喚醒與螢幕重接、原路徑重試及取消、逐台遮蔽與暫停優先順序，透過 AVPlayerItemVideoOutput 檢查解碼影格 | 模擬螢幕與事件，使用真實 AVFoundation 播放器，不驗證系統通知 |
| IntegrationGUI | `selectVideo` 建立正式 Wallpaper；首次選片、換片及移除後再選時檢查視窗層級、跨 Spaces 行為、忽略滑鼠及不取得焦點的屬性，不替代 Finder 操作驗收；readyToPlay、至少兩次 looper 循環、靜音、暫停／繼續、暫停中換片、fit、無效選片保留設定與原播放器；換片／移除／stop 後視窗不可見、queue 清空、weak wallpaper/player/window 釋放，以及不透明視窗部分與完全遮蔽時的播放狀態 | 僅 Lume macOS VM，尚未實際執行 |

素材每例在 UUID 暫存目錄重建：15 fps、預設 15 幀，播放進度案例加長至 60 或 90 幀，64×48 或 48×64 H.264；音訊為一秒 8 kHz 單聲道 16-bit PCM 方波，AVMutableComposition 匯出音軌 MP4；不提交影片
音軌數量、無影像軌與正式驗證皆有斷言，內容生成方式保存在 `MediaFixture`，失敗 `.xcresult` 保留測試位置與逾時原因
條件輪詢有期限，10 ms 等待只讓出執行緒，不能單靠時間經過判成功；writer/exporter 失敗或逾時取消，controller 以 defer stop，素材與 defaults 由各例 owner 清理
強制終止程序無法執行 defer，需管理者確認程序退出後按 `ScreenSylphMedia-`／`ScreenSylphTests.` 前綴定向盤點；不能刪正式資料

## 入口與隔離

```sh
zsh scripts/test-xcode Integration
# 以下僅在管理者已驗收的隔離 GUI 環境內執行
SCREENSYLPH_PLAYBACK_GUI=1 zsh scripts/test-playback-gui
```

整合 PR16 的預設 Integration plan 明確選取 `MediaIntegrationTests` 與 `VideoPreviewTests`；GUI plan 只選 `PlaybackWindowIntegrationTests`，共用無宿主 target，`scripts/verify-local` 僅編譯 GUI
最小 AppKit runtime 為測試程序內的 `NSApplication.shared`，不啟動正式 AppDelegate；是否足以實際完成循環與視窗釋放仍待隔離環境執行，編譯不算證明
GUI 腳本先跑既有唯讀 preflight，測試本身再查環境與既有 hostname 標記，失敗不 skip；不得在工作 Mac 建標記或執行 GUI suite
UI 與 playback 的測試入口透過 `GUIExclusiveAccess` 共用 `/tmp/ScreenSylph-GUI-tests.lock` 原子目錄鎖，建立 GUI 前取得，清理本例 GUI 後釋放；直接 Xcode Test 與不同 DerivedData 同樣受限，腳本不另持鎖
無 GUI 自我測試 `zsh scripts/test-gui-lock` 使用 UUID 暫存路徑，驗證兩方向跨程序競爭、拒絕不移除原鎖及正常／拋錯釋放，Swift 6 編譯通過；強制中斷殘留鎖需人工確認沒有程序後清理，不自動搶鎖，真實 GUI 與中斷清理仍未驗收
隔離部署與人工驗收遵循 [runner 交接](isolated-gui-runner.md)，同一 GUI 環境只部署一個 runner service

`isolated-playback` workflow 僅 `workflow_dispatch`，管理者先審核所選分支 commit，才在 `screensylph-isolated-gui` 專用 runner 執行；不自動執行 PR
所有 GUI workflows 共用 concurrency group `screensylph-isolated-gui` 並不取消執行中的工作；每次測試產生獨立 `.xcresult`，三次是穩定性門檻而非失敗重試，第一次失敗即停止
workflow 依 `config/build.env` 選取 Xcode；GUI 入口沿用 C1 結果檢查，要求整體 Passed、無零案例／skip／fail，且 `PlaybackWindowIntegrationTests` 有成功執行的案例
每輪保存同名 `.log`（commit、preflight 環境資訊與命令診斷）及 `-fixture.swift`（合成素材生成規格）；xcodebuild 成功後再保存 `-summary.json`／`-tests.json`。啟動前失敗可能沒有 `.xcresult`，以日誌記錄原因，不視為通過

## 證據與未完成

- I3 結果門檻補強：`python3 scripts/test-gates-test.py` 在暫存副本替換外部命令，驗證 GUI suite 缺漏／取消被拒絕、preflight／建置失敗與逾時退出碼不被日誌管線掩蓋，並核對成功結果附件；不建立隔離標記、不執行 GUI，不能證明真實中斷清理
- I2 斷言補強：換片前才擷取非空 currentItem 的弱參照，避免將循環自然離隊當成換片釋放；stop 前等待重選的播放器 ready 且播放時間進展，確認清理涵蓋已開始播放的資源。兩項仍需隔離 GUI 實跑，I2 維持未驗收
- 本機 macOS 15.7.4，只有 CLT；`zsh build.sh` native development 通過，`git diff --check` 與腳本語法通過
- 本機 `test-xcode Integration` 因完整 Xcode 缺席回傳 2；GUI 入口 preflight 因標記及完整 Xcode 缺席回傳 2，未建立標記或操作桌面
- [PR #14](https://github.com/timy880093/screen-sylph/pull/14)，程式提交 `6395ff4` 的 [CI integration job](https://github.com/timy880093/screen-sylph/actions/runs/46413520254/job/141830461792) 通過：三次各 6 個測試（含成功／失敗兩組及 remove／stop／disconnect 三組參數），耗時 3.293／2.320／2.494 秒；GUI `build-for-testing` 通過，附件 `integration-results` 含三份獨立 `.xcresult`
- 本機 `zsh scripts/test` 與 `gui-preflight-test.py` 三組自我測試通過；上述三次穩定性只適用無視窗集合
- I1 媒體與可控競態已實作；I2 GUI 案例、I3 手動 workflow 已實作但未驗收；三次無視窗結果不得冒充三次 GUI 穩定性
- 仍需已登入且有權限的 Lume macOS VM，實際驗證測試 runtime、播放器與視窗釋放、中斷清理、GUI 三次穩定性
- 未測：重啟、拔插、睡眠喚醒、Spaces、Stage Manager、滑鼠穿透實際操作；需 Lume macOS VM，測試中的 window 屬性斷言不能代替桌面操作

共同 ROADMAP 與測試計畫由整合 PR16 更新；保留正式 Bundle ID、設定 keys 與顯示器識別
