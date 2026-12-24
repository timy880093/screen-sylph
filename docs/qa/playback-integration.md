# 播放整合測試交付與驗收

基準：2026-11-30 `origin/main` 的 `5a703f3`，分支 `feat/playback-integration-tests`

## 測試範圍

| 集合 | 正式呼叫路徑與斷言 | 執行邊界 |
|---|---|---|
| Integration | AVFoundation 橫／直式 H.264、解碼、音軌 MP4、純音訊拒絕、遺失與損壞素材、設定保存；兩個 `selectVideo` 真實先後呼叫，在第一個驗證暫停後完成第二個，分測過期成功與失敗 | 無視窗，使用不存在的顯示器 key 或注入模擬螢幕，不啟動 AppDelegate |
| Integration | 重建控制器、喚醒與螢幕重接、原路徑重試及取消、逐台遮蔽與暫停優先順序，透過 AVPlayerItemVideoOutput 檢查解碼影格 | 模擬螢幕與事件，使用真實 AVFoundation 播放器，不驗證系統通知 |
| IntegrationGUI | `selectVideo` 建立正式 Wallpaper；首次選片、換片及移除後再選時檢查視窗層級、跨 Spaces 行為、忽略滑鼠及不取得焦點的屬性，不替代 Finder 操作驗收；readyToPlay、至少兩次 looper 循環、靜音、暫停／繼續、暫停中換片、fit、無效選片保留設定與原播放器；換片／移除／stop 後視窗不可見、queue 清空、weak wallpaper/player/window 釋放，以及不透明視窗部分與完全遮蔽時的播放狀態 | 僅 Lume macOS VM；2026-12-24 已實跑，見下方 |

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
最小 AppKit runtime 為測試程序內的 `NSApplication.shared`，不啟動正式 AppDelegate；2026-12-24 已在 Lume 客體實跑三輪，足以完成循環與視窗釋放（見[下方](#lume-客體實跑2026-12-24)），編譯本身不算證明
GUI 腳本先跑既有唯讀 preflight，測試本身再查環境與既有 hostname 標記，失敗不 skip；不得在工作 Mac 建標記或執行 GUI suite
UI 與 playback 的測試入口透過 `GUIExclusiveAccess` 共用 `/tmp/ScreenSylph-GUI-tests.lock` 原子目錄鎖，建立 GUI 前取得，清理本例 GUI 後釋放；直接 Xcode Test 與不同 DerivedData 同樣受限，腳本不另持鎖
無 GUI 自我測試 `zsh scripts/test-gui-lock` 使用 UUID 暫存路徑，驗證兩方向跨程序競爭、拒絕不移除原鎖及正常／拋錯釋放，Swift 6 編譯通過；強制中斷殘留鎖需人工確認沒有程序後清理，不自動搶鎖，真實 GUI 互斥與中斷清理已於 2026-12-25 在 Lume 客體驗證，見[I3 補驗](#i3-補驗2026-12-25)
隔離部署與人工驗收遵循 [runner 交接](isolated-gui-runner.md)，同一 GUI 環境只部署一個 runner service

`playback-gui.yml` 僅 `workflow_dispatch`，設計上由管理者先審核所選分支 commit，才在 `screensylph-isolated-gui` 專用 runner 執行；不自動執行 PR。公開 repo 依決策不註冊 self-hosted runner，此 workflow 未觸發，實跑改在本機 Lume 客體手動執行（[操作紀錄](isolated-gui-runner.md#本機-lume-執行方式與紀錄2026-12-24)）
所有 GUI workflows 共用 concurrency group `screensylph-isolated-gui` 並不取消執行中的工作；每次測試產生獨立 `.xcresult`，三次是穩定性門檻而非失敗重試，第一次失敗即停止
workflow 依 `config/build.env` 選取 Xcode；GUI 入口沿用 C1 結果檢查，要求整體 Passed、無零案例／skip／fail，且 `PlaybackWindowIntegrationTests` 有成功執行的案例
每輪保存同名 `.log`（commit、preflight 環境資訊與命令診斷）及 `-fixture.swift`（合成素材生成規格）；xcodebuild 成功後再保存 `-summary.json`／`-tests.json`。啟動前失敗可能沒有 `.xcresult`，以日誌記錄原因，不視為通過

## 證據與未完成

- I3 結果門檻補強：`python3 scripts/test-gates-test.py` 在暫存副本替換外部命令，驗證 GUI suite 缺漏／取消被拒絕、preflight／建置失敗與逾時退出碼不被日誌管線掩蓋，並核對成功結果附件；不建立隔離標記、不執行 GUI，不能證明真實中斷清理（後者見 I3 補驗）
- I2 斷言補強：換片前才擷取非空 currentItem 的弱參照，避免將循環自然離隊當成換片釋放；stop 前等待重選的播放器 ready 且播放時間進展，確認清理涵蓋已開始播放的資源。兩項已隨 2026-12-24 的 Lume 三輪實跑驗收，I2 已勾選
- 本機 macOS 15.7.4，只有 CLT；`zsh build.sh` native development 通過，`git diff --check` 與腳本語法通過
- 本機 `test-xcode Integration` 因完整 Xcode 缺席回傳 2；GUI 入口 preflight 因標記及完整 Xcode 缺席回傳 2，未建立標記或操作桌面
- [PR #14](https://github.com/timy880093/screen-sylph/pull/14)，程式提交 `6395ff4` 的 [CI integration job](https://github.com/timy880093/screen-sylph/actions/runs/46413520254/job/141830461792) 通過：三次各 6 個測試（含成功／失敗兩組及 remove／stop／disconnect 三組參數），耗時 3.293／2.320／2.494 秒；GUI `build-for-testing` 通過，附件 `integration-results` 含三份獨立 `.xcresult`
- 本機 `zsh scripts/test` 與 `gui-preflight-test.py` 三組自我測試通過；上述三次穩定性只適用無視窗集合
- I1 媒體與可控競態已實作；I2 GUI 案例已於 Lume 客體驗收（見下節），I3 手動 workflow 因無 runner 未觸發，改以本機 Lume 手動執行，證據見 I3 補驗，完成條件見[導入計畫 I3](../plans/testing-adoption.md#階段-2整合測試真實解碼與生命週期)；三次無視窗結果不得冒充三次 GUI 穩定性
- 中斷清理（強制終止程序後的殘留鎖與素材）已於 I3 補驗驗證：殘留鎖、素材與 defaults 需人工清理，清理後下一輪通過
- 重啟、拔插（虛擬螢幕模擬）、螢幕睡眠喚醒、Spaces、Stage Manager 與滑鼠穿透的桌面操作，已另在 Lume 客體手動驗收，見[驗收紀錄](lume-vm-acceptance.md)；測試中的 window 屬性斷言不能代替桌面操作，實體拔插與整機睡眠未驗證（H2 2026-12-25 決定不做）

共同 ROADMAP 與測試計畫由整合 PR16 更新；保留正式 Bundle ID、設定 keys 與顯示器識別

## Lume 客體實跑（2026-12-24）

環境：Lume `macOS-QA`，macOS 27.3（26C62）arm64，4 CPU／8 GB，使用者已登入桌面；Xcode 26.3（17C529），發布基準 26.2，差異未驗是否影響結果。主機名稱標記已由管理者建立。每輪由客體 Terminal 執行 `SCREENSYLPH_PLAYBACK_GUI=1 zsh scripts/test-playback-gui`，執行前已結束客體的 Dev 版，測完還原
素材為測試自行生成的合成影片，證據保存於不提交的 `build/`，不含私人影片

| 輪次 | commit | 結果 | 案例 | 整支腳本耗時 |
|---|---|---|---|---|
| 首次 | `3c52cc3` | 失敗：preflight 擋下，未進入測試 | 0 | 約 1 秒 |
| 第 2 次 | `b65df6e` | 失敗：`opaqueWindowPausesWallpaperOnlyWhileFullyCovered` 逾時 | 2 例中 1 例失敗 | 47 秒（含首次建置） |
| 成功 1 | `4335bce` | Passed，結果檢查通過 | 2／2 | 31 秒（含首次建置），測試 3.9 秒 |
| 成功 2 | `4335bce` | Passed | 2／2 | 17 秒，測試 4.1 秒 |
| 成功 3 | `4335bce` | Passed | 2／2 | 16 秒，測試 4.0 秒 |

兩次失敗保留未覆蓋，修正後才開始計三輪。三輪均產生獨立 `.xcresult`，`check-test-results.py` 回報必要 suite `PlaybackWindowIntegrationTests` 通過。三輪後的文件提交只改文件，不含可執行差異

首次失敗根因：客體 `/bin/hostname` 回傳 `QAdexunijiqi.local`，標記與測試用的 `ProcessInfo.hostName` 為小寫，preflight 以區分大小寫比對，使客體永遠無法通過。改為不分大小寫（測試本身仍嚴格比對 `ProcessInfo`）並補自測
第 2 次失敗根因為產品問題：macOS 27 的 `NSWindow.occlusionState` 在完全遮蔽時是未公開的 `0x2000`，部分可見是 `0x2002`，而 `Wallpaper.refreshOcclusion` 以 `isEmpty` 判斷遮蔽，因此永遠是 unknown。改依文件以是否含 `.visible` 判斷。影響範圍：`--enable-wallpaper-occlusion-pausing` 預設關閉，此前開啟也不會因遮蔽暫停。另外測試程序沒有 `NSApplication.run`，視窗遮蔽狀態要處理事件才更新，遮蔽案例的等待改為同時處理 AppKit 事件

未驗：macOS 15 與 Xcode 26.2 組合、`0x2000` 在較舊 macOS 的行為、桌面操作（重啟、拔插、睡眠喚醒、Spaces、Stage Manager、滑鼠穿透，其後已手動驗收，見[驗收紀錄](lume-vm-acceptance.md)）、`UI` 套件（Automation Mode 在客體停用，待使用者在 VM 內授權）、GitHub 手動 workflow（未註冊 runner，公開 repo 不使用 self-hosted）
客體測試後清除了 `ScreenSylphTests.*` 的空 defaults 檔，沒有留下素材目錄或鎖

## I3 補驗（2026-12-25）

補齊 I3 的互斥、失敗與逾時清理、強制中斷與證據保存。環境與前一節相同（`macOS-QA`、macOS 27.3、arm64、Xcode 26.3）；執行 commit 為 `a0125eb`，其後本分支只改文件，不含可執行差異。每次啟動前已確認客體沒有 `automationmodetool`、沒有系統授權視窗且近 60 秒無人為輸入，並先正常結束 Dev 版；失敗注入只在客體的暫存 clone（獨立 DerivedData）內修改測試，不提交，完成後已刪除該 clone
證據（`.xcresult`、日誌、summary／tests JSON 與清理核對輸出）只存本機 ignored 的 `build/guest/evidence/i3/`，不提交；雜湊為 SHA-256，`.xcresult` 是資料夾，以「逐檔 SHA-256 依路徑排序後再取 SHA-256」計算樹雜湊

### 互斥：兩個真實測試程序競爭

A 為暫存 clone，在持鎖並建立桌布視窗後多等 40 秒（讓 B 有時間啟動）；B 為未修改的 `a0125eb`、不同 DerivedData。A 持鎖後約 6 秒才啟動 B

| 程序 | 結果 | 證據 |
|---|---|---|
| A（先到） | 退出碼 0，2／2 通過（41.9 秒，含 40 秒人工等待），不受 B 影響 | `IntegrationGUI-6FC2EFF1…`／`f04f992f571bc81c` |
| B（後到） | 退出碼 65，兩個案例各在 0.002–0.004 秒失敗，錯誤為鎖已存在（`File exists`），發生在 `NSApplication` 與視窗建立之前 | `IntegrationGUI-AFDC6B80…`／`ba05c7f9421a8121` |
| 結束後 | `/tmp/ScreenSylph-GUI-tests.lock` 已不存在，A 的素材目錄與 defaults 無殘留 | 同上 |

第一次嘗試作廢保留：A 的等待設為 90 秒，超過 test plan 的單例上限 60 秒，A 因 Xcode 逾時失敗，B 當時同樣被正確拒絕。這是我注入的等待過長，不是產品問題，改 40 秒後重做才採用上表

### 失敗與逾時清理

每案各在暫存 clone 注入，視窗建立且已播放後觸發，結束後核對：測試視窗（以 `CGWindowList` 查 `xctest`／`ScreenSylph` 擁有的視窗）、`xctest`／`xcodebuild` 程序、鎖、`ScreenSylphMedia-<UUID>` 素材目錄、`ScreenSylphTests.<UUID>` defaults

| 案例 | 注入 | 結果 | 視窗／程序／鎖／素材 | defaults |
|---|---|---|---|---|
| 斷言失敗 | `#expect(false)` | 退出碼 65，該例失敗，另一例通過 | 皆為 0 | 只剩無 key 的空 plist |
| 拋錯中止 | `#require(nil)` | 退出碼 65，該例在 0.9 秒中止 | 皆為 0 | 同上 |
| 條件逾時 | `waitFor` 3 秒逾時 | 退出碼 65，記錄逾時與錯誤 | 皆為 0 | 同上 |
| Xcode 單例逾時 | 持鎖後等待 90 秒 | 60.007 秒被 test plan 上限中止，退出碼 65 | 皆為 0（Xcode 另啟測試程序跑剩餘案例） | 同上 |

結論：成功、斷言失敗、拋錯、條件逾時與 Xcode 逾時中止都會釋放鎖、關閉視窗並刪除素材；defaults 內容會被清空，但每例仍留下一個 42 位元組、沒有任何 key 的 `ScreenSylphTests.<UUID>.plist`（`removePersistentDomain` 的行為，非本專案資料），已確認無 key 後依 UUID 刪除。以下為各案 xcresult 前綴與樹雜湊前 16 碼：斷言失敗 `IntegrationGUI-37E5A996…`／`d911f2f648bd3327`；拋錯 `IntegrationGUI-72BD3C72…`／`e304baba79395431`；條件逾時 `IntegrationGUI-2313C9E7…`／`eb8a1c907e25ee4d`；Xcode 逾時 `IntegrationGUI-9EF4E6B0…`／`b687dd2fcd1d67e7`
前三案先以只查 AX 視窗清單的檢查跑過一輪，後來發現該檢查看不到桌面層級視窗（驗證時桌布視窗存在卻回報 0），因此全部改用 `CGWindowList` 重跑，上表採用重跑結果；舊輪的證據一併保留，不當作採用依據

### 強制中斷

保持 50 秒的持鎖等待，在視窗存在時以 PID 確認是本次 `xcodebuild` 的子程序後，對 `xctest` 送 `SIGKILL`

| 時點 | 鎖 | 素材目錄 | defaults | 視窗 | 程序 |
|---|---|---|---|---|---|
| 中斷前 | 有 | 1 個（4 個檔） | 1 個（3 個 key） | 1 個（桌面層級） | `xcodebuild`、`xctest` |
| 中斷後 | 殘留 | 殘留 | 殘留，key 未清 | 隨程序消失 | `xcodebuild` 仍在，隨後結束 |

`xcodebuild` 偵測到測試程序異常結束，自動重啟測試程序跑剩餘案例，該案例被殘留鎖擋下（退出碼 65），符合「不自動搶鎖」。依[人工清理](isolated-gui-runner.md#強制中斷後的人工清理)移除鎖、素材目錄與 defaults 後，下一輪（恢復驗證）退出碼 0，2／2 通過。證據：中斷輪 `IntegrationGUI-E2EFF68E…`／`61b43d364d9b1d69`；恢復輪 `IntegrationGUI-1A98315A…`／`9399e3077b527b2f`

### 三輪連續通過（`a0125eb`）

每輪由客體 Terminal 獨立執行 `SCREENSYLPH_PLAYBACK_GUI=1 zsh scripts/test-playback-gui`，退出碼 0，`check-test-results.py` 回報 2 個案例與必要 suite 通過（測試耗時 4.023／3.994／4.003 秒），每輪結束都核對無視窗、程序、鎖與素材殘留；結果首次即通過，沒有重試

| 輪次 | `.xcresult` | `.xcresult` 樹 SHA-256 | `.log` SHA-256 | summary JSON SHA-256 | tests JSON SHA-256 |
|---|---|---|---|---|---|
| round1 | `IntegrationGUI-85600141-6801-446D-9443-4AB22B28847E.xcresult` | `4eec614987443f958ab6769f790b089a2debe77d37cc1cb443b85d679cd2808a` | `fa102a420e1628edf395b9dafc6ee8d900a389b2b7031e06f4bb3711887e06df` | `fb33167fa5ac91242feec5c11b49c0f3ecbb94c050c0cf5f4a4e2615af37fad2` | `37f743b6098e5ea7b9606423c2a6e4a23b2ff0ea0582c46c9a47aee9d17c55c2` |
| round2 | `IntegrationGUI-9D0158A6-D6A0-45D7-AAA5-70BB991E3AC3.xcresult` | `d4c0ee5a132d6a9db23de27525dd29c35ea977fc6bd37b8553014019c1db4562` | `105ba9c85a97423f17460a389c897a0e22a1a068ec5c9367e6cfe0b48c55e75d` | `a0f82f077a3fe43069f016a8c85b972cf97fa8513f0feb2e40d9b661a3b87c9f` | `37f743b6098e5ea7b9606423c2a6e4a23b2ff0ea0582c46c9a47aee9d17c55c2` |
| round3 | `IntegrationGUI-C4D0A25B-9BEF-4207-B1E7-A70445405D7D.xcresult` | `ccb48b7dca09504976b29a901e7bcc0ce35fb8895522424589c373d9635bcc50` | `c8239f2821f03f6ab9ea1a58100b22846ce26f63c2d8d25685afde703029dc29` | `de5e05f6c8eeb507b4afdc558aa2005d6656d85b413ec8b18dd0b564b5437d59` | `1ba7b372c35f220cd85387c254c7d0cf54e9bf7a368ad2acbc9cf374fbc2e75f` |

每輪另保存同名 `-fixture.swift`（合成素材規格）與清理核對輸出，皆在本機證據目錄

### 仍未驗

發布基準 Xcode 26.2 與 macOS 15 未驗；`UI` 套件與 Automation Mode 授權未動；實體顯示器與硬體情境不在此範圍
