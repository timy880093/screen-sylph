# Mac 動態桌布的日常需求

2026-12-17 研究快照，基準版本 `0e18622`，供評估候選功能，未排入開發

## 證據怎麼看

從 Apple 公開的 App Store 評論 RSS 依最近更新排序取樣，以評論 ID 去重後共 479 則。以中英文關鍵字篩選標題及內文，再閱讀命中內容確認情境。下表日期按來源的更新日，連結會隨新評論移動，美區可將網址中的 page=1 改為 2、3、4

| App | 美區前四頁 | 台灣第一頁 |
|---|---|---|
| Dynamic Wallpaper Studio | [200 則，2024-02-08 至 2026-12-07](https://itunes.apple.com/us/rss/customerreviews/page=1/id=1453504509/sortby=mostrecent/json) | [29 則，2020-09-17 至 2026-11-06](https://itunes.apple.com/tw/rss/customerreviews/page=1/id=1453504509/sortby=mostrecent/json) |
| iWallpaper | [200 則，2025-05-03 至 2026-12-11](https://itunes.apple.com/us/rss/customerreviews/page=1/id=1552826194/sortby=mostrecent/json) | [50 則，2023-07-21 至 2026-10-22](https://itunes.apple.com/tw/rss/customerreviews/page=1/id=1552826194/sortby=mostrecent/json) |

兩款都有內容庫，與只播放本機 MP4 的 ScreenSylph 有差異。留言者自行選擇發言，各區期間不同，關鍵字可能漏掉其他表達。下列數字是確認過的案例下限，不能推算整體需求、續航或留存提升

## 可回查的案例

- **少做重複選片**　美區 iWallpaper 至少 8 則要求自動輪替。6 則明確提及時間或間隔（14086349162、14038372597、13959048748、13668197134、12864643184、12791577057），另 2 則想輪替選片或隨機播放收藏（13716565191、12859817439）。台灣同款 10781099195 希望改善輪播。美區 Dynamic Wallpaper Studio 的 11151224532 想開機隨機換，13095129835 想日夜切換，兩者另計
- **回到桌面時還在動**　美區 iWallpaper 的 13618910738、13198847128、13020673473 分別描述登入、啟動、關機再開後動畫停住。13806615346 表示退出全螢幕約等 5 秒。台灣 Dynamic Wallpaper Studio 的 7826451199 提到切換時露出原桌布，這是 2021 年舊例，只作測試參考
- **看不到時少用資源**　美區 Dynamic Wallpaper Studio 的 13802110374、12203768155 肯定自動停止或條件控制，iWallpaper 的 13469195300 肯定節能但抱怨來回切換一直看開頭。另有 13096149371 感受不到耗電和 12995079147 接受少量耗電，兩者皆為 Dynamic Wallpaper Studio 的主觀感受
- **畫面比例與跨螢幕**　美區 iWallpaper 的 13675954541、13127259018 提到放大失真或希望完整顯示，13602005865 想調縮放。跨屏延伸也有明確要求（Dynamic Wallpaper Studio 13472238775、iWallpaper 12741268502），和每台螢幕各自選片是不同需求

## 與 Orca Claude 四輪討論後的優先順序

### 1. 先讓使用者不用重新指定同一支影片

[目前控制器](../../ScreenSylph/Displays/WallpaperController.swift)在螢幕重接時可重建播放器，啟動時若影片不可讀則留下錯誤。[AppDelegate](../../ScreenSylph/App/AppDelegate.swift)監聽螢幕變動及睡眠喚醒，缺少來源恢復的專門通知。其他螢幕事件可能順帶恢復，實際發生率未知

建議必修這個缺口。原來源同一路徑恢復可用時，只重試仍失聯的選片，重新驗證可播放性。中途換片、移除或拔掉螢幕時，捨棄舊結果。永久搬移或刪除維持手動重選，不掃描磁碟猜測替代檔

驗收時用測試檔模擬暫不可讀，另於隔離環境測試喚醒、外屏重接和手動暫停。正常播放時要看見影片時間持續前進，手動暫停時保持停止。重接可從頭播，須回到原螢幕、原選片與原顯示模式

### 2. 新功能只先驗證逐螢幕自動暫停

[Apple 的視窗可見性指引](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/WorkWhenVisible.html)建議完全遮住時停止無用工作。[桌布視窗](../../ScreenSylph/Playback/Wallpaper.swift)跨所有 Spaces，須先查實系統在桌布層是否可靠回報。主螢幕被蓋住時副螢幕繼續播放，回桌面從原位置續播，手動暫停和睡眠均優先。低耗電開關可延後

建議同機同片同亮度，交替測持續播放與自動暫停，每組至少 3 次、每次 10 分鐘，記錄能源影響、CPU、GPU、恢復首個動態畫面所需時間及錯停次數。涵蓋半透明視窗、全螢幕、雙螢幕、Spaces、Stage Manager。若差異落在重測波動內，或可見桌布被錯停，暫不預設啟用。能源影響不能直接換算為續航百分比

### 3. 只驗證自選 MP4 定時換片的需求

[美區 iWallpaper 第 2 頁](https://itunes.apple.com/us/rss/customerreviews/page=2/id=1552826194/sortby=mostrecent/json)的 13959048748 明確希望自己的上傳或下載內容能定時隨機更換。其他人可能只在意現成圖庫。先找平常會換本機影片的人，用一週記錄手動換片次數，下一週試用多選影片加固定間隔的簡單原型，讓參與者自行記下手動干預、錯片與是否願意保留。若原本就很少換，或試用後仍常常手改，暫緩清單與設定遷移。全程不收集影片、不加遙測

### 延後的項目

[macOS 已能設定登入項目](https://support.apple.com/zh-tw/guide/mac-help/mh15189/mac)，先提供操作指引。比例問題先用現有「完整顯示」測試，確認仍有主體被切掉且不能接受留黑的需求，再考慮焦點裁切。跨屏全景有個案，先確保各屏能穩定恢復。番茄鐘、陪伴屋、硬體控制缺少解決上述問題的證據，暫不投入

以上為研究建議，未執行實機量測、訪談或原型試用
