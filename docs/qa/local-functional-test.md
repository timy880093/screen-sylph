# 本機功能驗收

日期：2026-11-29，產品程式版本 `ffdbeb8`

## 測試條件

- 以 `zsh build.sh` 產物測試，使用相同執行檔的暫存 App 副本；副本有獨立 Bundle ID／UserDefaults，正式產品的識別與設定不變
- 本機為 Apple M4，已接兩台實體顯示器；目前僅安裝 Command Line Tools
- 測試副本 Bundle ID：`local.timmy.mp4wallpaper.qa.barnacle`，去除簽章後的執行檔已與建置產物逐位元比對相同
- 使用本機產生的橫式／直式動態 MP4 與損壞 MP4，不使用私人影片
- 每項記錄實際結果，原始碼檢查、模擬通知與自動測試不等同實機驗收
- runtime runner 直接編譯現有 `Settings`、`AppState`、`Displays`、`Playback`，使用獨立設定網域與兩台實體螢幕；建立真實 AVFoundation 播放器與 NSWindow，透過 controller 呼叫驗證行為，沒有經過選單操作
- 狀態定義：「runtime 通過」只代表上述實際執行檢查，不代表該列 UI 驗收已完成；本輪沒有宣告所有功能驗收通過

## 驗收項目

| 項目 | 操作與通過條件 | 結果 |
|---|---|---|
| 建置與規則測試 | `zsh build.sh`、`zsh scripts/test` 通過 | 通過 |
| 首次啟動 | 選單列可開啟，列出實際螢幕且沒有選片 | App 程序啟動；選單 UI 被工具阻擋 |
| 選片與循環 | 選橫式 MP4，播放超過影片長度仍持續變化 | runtime 通過：readyToPlay，播放時間跨越 2 秒後循環；對話框未驗收 |
| 取消選片 | 取消對話框後原選片與播放保留 | UI 阻擋，未測 |
| 換片 | 切換直式 MP4，畫面更新且舊內容不再顯示 | runtime 通過：舊視窗不可見、舊播放項目清空；視覺未驗收 |
| 無效影片 | 選損壞 MP4，顯示錯誤且保留有效選片 | runtime 通過：拋錯、選片與原播放器保留；提示 UI 未驗收 |
| 顯示模式 | 完整顯示／填滿切換，比例與裁切符合預期 | runtime 通過：videoGravity 切換及設定保存；視覺未驗收 |
| 暫停／繼續 | 暫停時畫面不變，繼續後畫面變化 | runtime 通過：暫停 0.5 秒播放時間不變，繼續後時間前進 |
| 暫停中換片 | 換片後仍暫停，繼續後播放新影片 | runtime 通過；選單 UI 未驗收 |
| 多螢幕 | 各螢幕獨立選片／模式，全域暫停同時生效 | runtime 通過：兩台實體螢幕各自建立播放器，全域暫停均 rate 0；UI 未驗收 |
| 移除 | 移除單台桌布後回到原桌面，其他螢幕不受影響 | runtime 通過：對應視窗關閉、設定移除、其他播放器保留；視覺未驗收 |
| 結束與重啟 | 結束後桌布消失／程序退出，重啟恢復選片與模式但不保留暫停 | controller.stop 與重新建立 controller 通過；選單結束與完整 App 重啟未驗收 |
| 影片遺失 | 結束後移走測試影片，再啟動顯示找不到影片且可重新選片 | runtime 通過：不存在的儲存路徑產生錯誤，重新選片清除錯誤；完整 App 重啟未驗收 |
| 桌面操作 | 桌布顯示時仍能使用 Finder 桌面滑鼠選單 | ignoresMouseEvents 已驗為 true；滑鼠操作未測 |
| Spaces | 切換既有 Space，桌布顯示且不攔截桌面操作 | canJoinAllSpaces 已驗為 true；切換未測 |
| Stage Manager | 開啟／切換視窗時桌布留在桌面層，測後還原系統狀態 | 工具阻擋，未操作系統狀態 |
| 螢幕拔插 | 播放中與驗證中拔插，視窗釋放／恢復且過期選片不覆寫 | 需人工實體拔插，未測；自動測試僅覆蓋過期操作規則 |
| 睡眠喚醒 | 播放與手動暫停兩種狀態下睡眠喚醒，恢復狀態正確 | 直接呼叫 sleepNow／wakeNow 的兩種狀態通過；未驗證實際系統睡眠通知 |
| Xcode Run | 由共享 scheme 啟動 | 本機無完整 Xcode，阻擋 |

## 發現與限制

- 22 項 runtime 檢查全部通過，輸出見 [runtime-checks.txt](evidence/runtime-checks.txt)；本輪沒有由這些檢查重現產品缺陷
- CUA 連接測試 App 與 SystemUIServer 逾時；獲准改用 Orca 並開啟其輔助使用權限後，測試 App 仍回傳 `window_not_found`／空白視窗列表；Finder 視窗可讀。使用者回報已開啟選片對話框後，工具仍無法讀取，沒有把這項回報當成選片成功證據
- Orca capabilities 的 menubar／menus 支援為 false；上述為操作工具阻擋，不能據此判定 App 無選單或無畫面
- runtime 測試影片沒有音軌，因此只確認 `isMuted`，未完成有聲影片的靜音聽測
- 測試副本已由外部 SIGTERM 停止，不列為「選單結束」通過；runtime runner 結束前已呼叫 stop 並確認視窗不可見、播放器項目清空。正式 App 未停止或改設定
- 本機測試影片、runner 原始碼與產物保留在被忽略的 `build/qa/`，未提交影片、設定或二進位檔；測試副本的獨立設定只保留測試影片路徑供續測
- 續測需能控制選單列與原生對話框的工具或人工操作；完成 UI 與系統情境驗收前，ROADMAP 第 1 階段仍維持待驗收
