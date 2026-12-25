# 發布與效能驗收準備

日期：2026-11-30｜owner：發布／效能 worker｜狀態：入口已交付；H1 已於 2026-12-25 在 VM 完成，正式發布與 H2／H3 未驗收

H2、H3 狀態：不做，2026-12-25 由專案負責人決定。本文件的採樣程序保留供日後需要時使用，目前沒有實機耗電與效能基準，不宣稱省電

發布流程與完整矩陣以 [RELEASE.md](../RELEASE.md) 為準，本文件只補充唯讀檢查與效能採樣操作
H1–H3 依據 `origin/feat/testing-foundation` 的 `docs/plans/testing-adoption.md`（70cb46d）；主線基底為 `3b8369c`

## 本次範圍與完成條件

- [x] 核對發布工具鏈與有效 identity 是否可用，不列印憑證名稱或雜湊
- [x] 重用 `worktree-setup --release`，新增不建立產物的 preflight 與替身自我測試
- [x] 提供固定 Instruments 採樣程序、證據欄位與外部前置條件
- [x] 開發建置、自我測試、diff 與共享設定忽略檢查
- [ ] 正式簽章、公證、Gatekeeper 與跨系統下載安裝驗收（未簽章 DMG 的 VM 安裝已於 2026-12-25 完成，不計入）
- [x] H1 操作（VM 模擬，第二螢幕為虛擬，2026-12-25）
- [ ] H2 實機操作、H3 資源基準與門檻（2026-12-25 決定不做）

只新增獨立腳本、測試及本文件；沒有產品 caller、fixture、config 或 export 需要修改
不另寫 `measure-performance`：目前沒有已驗證隔離播放器，Instruments 已提供採樣入口，先固定人工程序即可

## 唯讀 preflight

```sh
zsh scripts/release-preflight
zsh Tests/Release/release-preflight.sh
```

preflight 沿用 release 的程序級 `DEVELOPER_DIR` 預設與 `config/build.env` 基準，檢查 notarytool／stapler、有效 Developer ID identity、乾淨工作目錄及同版本輸出目錄是否不存在
有明確要用的 identity 時可由既有環境提供 `SIGNING_IDENTITY`，否則只確認有候選 identity，不自動選取
不改全域 xcode-select、不簽章、不查公證密碼、不連線、不安裝工具、不啟動 App、不執行任何磁碟操作

exit 0 只表示這些本機檢查通過；exit 1 表示有阻擋或參數錯誤
即使 exit 0，私鑰使用權、公證 profile／服務與實機矩陣仍未驗證，不能據此宣稱可以發布
preflight 不會刪除既有發布目錄或代為清理工作目錄

## 本次實測證據

| 項目 | 結果 |
|---|---|
| 系統 | macOS 15.7.4（24G517）、arm64 |
| 目前選取工具鏈 | `/Library/Developer/CommandLineTools`；Swift 6.2.3（swiftlang-6.2.3.3.21）、SDK 26.2 |
| 發布工具鏈 | preflight 的預設 Xcode 26.2 路徑未通過；該環境無法找到 notarytool／stapler，不代表其他位置一定沒有 Xcode |
| 簽章 identity | `security find-identity -v -p codesigning` 的有效清單沒有 Developer ID Application；只記結論 |
| `zsh scripts/release-preflight` | 正確拒絕上述發布阻擋；開發中亦指出未提交變更 |
| `zsh Tests/Release/release-preflight.sh` | 成功路徑、工具鏈／工具失敗、無 identity／讀取失敗、指定 identity 符合／不符、Git 失敗／dirty、輸出目錄衝突及敏感名稱不輸出均通過 |
| `zsh build.sh` | native 開發產物驗證通過；只有既有建置要求的 ad-hoc 簽章，未啟動產物 |
| `git diff --check`／共享設定 | 通過；`config/build.env` 與 `.github/workflows/build.yml` 不被忽略 |

撰寫本節時未執行 `Tests/Release/build-release.sh` 與 DMG 封裝，因其流程包含當時禁止的映像掛載／退出；2026-12-25 經使用者同意已在 Lume VM 內執行，見[驗收紀錄](lume-vm-acceptance.md#2026-12-25-dmg-產物測試與拖曳安裝vm-模擬未簽章)，未簽章產物不代表正式簽章、公證或下載驗收
未改建置與發布流程，未重跑 Universal 建置；正式產物、下載安裝、更新回復及 macOS 15／26、Intel／Apple Silicon 矩陣均未驗收

## H1–H3 接手條件

| 任務 | 外部條件 | 本次狀態 |
|---|---|---|
| H1 Spaces／Stage Manager／滑鼠穿透 | GUI worker 完成隔離 runner 與 UI3；測試桌面能驗證實際合成畫面及 Finder 操作 | 已於 2026-12-25 在 Lume 客體完成（VM 模擬，第二螢幕為虛擬），見[驗收紀錄](lume-vm-acceptance.md)；未操作工作 Mac 桌面 |
| H2 螢幕／電源管理 | I3／UI3 完成；專用 Mac、兩台實體螢幕、硬體操作人員及約定時段 | 不做（2026-12-25 決定）；原本阻擋於沒有設備與操作時段，模擬通知不計通過 |
| H3 CPU／記憶體／能源 | I3／H2 完成；隔離播放器、固定合成素材、實機與完整 Instruments | 不做（2026-12-25 決定）；原本阻擋於尚無有效量測與回歸門檻 |

## 可重現效能採樣入口

以下保留實機基準的量測條件，暫不執行。依[現行測試規範](../../Tests/README.md#畫面測試環境)，涉及畫面僅在 Lume 客體操作，VM 數據不能作為實機基準
GUI worker 負責啟動／停止隔離播放器，不從本腳本啟動正式 App，不以 VM 結果建立實機基準
現有 `ScreenSylphTestApp` 僅支援 Debug，Release 會被編譯檢查拒絕；Release 隔離啟動方案尚未驗證，取得經審核的入口前 H3 保持 blocked，不加 DEBUG 旗標或移除 guard 繞過限制，也不以 Debug 數值代替 Release 基準

1. 固定待測 commit、target、Release 組態與實際最佳化／編譯旗標、隔離啟動方法、設定網域與測試 App PID；記錄它與正式產物的差異，不把測試組態當正式產物驗收
2. 重用測試基礎提供的合成影片，選兩份固定素材 A／B，保存同一對檔案供後續重跑，記錄 SHA-256、時長、codec、解析度、fps、音軌；若素材不足則先阻擋，不用私人影片代替。現有 `MediaFixture.video` 預設為 64 × 48、15 fps、15 影格，釋放 fixture 即刪除檔案；小素材結果不能外推為 4K 效能，需記錄本次素材代表範圍
3. 記錄機型／晶片／RAM、OS build、Xcode／Instruments 版本、螢幕型號／解析度／更新率／縮放、供電與低耗電設定；全程連接兩台實體螢幕，「單螢幕播放」指只有第一台有桌布。固定各螢幕完整顯示／填滿模式、設定視窗開關、其他工作負載與熱機條件，不自動改系統設定
4. 在已配置 Xcode 的測試 Mac 執行 `xcrun xctrace list templates`，記錄該版可用模板；在 Instruments 附加至已確認的測試 PID，分別選可記錄 CPU、記憶體與能源的模板並記下實際名稱。首次採樣前固定各指標實際欄位名稱、單位、程序／系統範圍、模板取樣設定、階段統計區間與方法；缺能源支援則明列未測，不宣稱 H3 全部通過
5. 每輪重新啟動隔離 App、清空測試選片並確認沒有桌布：空白 App 採樣 2 分鐘、單螢幕 A 播放暖機 2 分鐘後採樣 5 分鐘、雙螢幕 A／B 暖機 2 分鐘後採樣 5 分鐘、兩者暫停採樣 5 分鐘。播放階段先確認指定素材已套用且影格持續前進才開始暖機／採樣；暫停階段確認兩者停止前進後起算
6. 雙螢幕恢復並確認影格前進後，在第一台螢幕每 10 秒交替 A／B 共 30 次，第二台維持 B；記錄每次要求與實際完成時間，未在下一次排程前完成則標為無效輪並保留 trace，不延後排程掩蓋問題。最後確認 A／B 正常播放後採樣 5 分鐘，再移除兩台桌布，確認消失後採樣 2 分鐘
7. 對每種模板重跑完整程序，共 3 輪獨立執行，不把不同 profiler 的負擔混成同一基準；記錄失敗、介面延遲或超時，不能刪掉異常輪只留好結果
8. 保存 `.trace` 與階段時間表，檢視 CPU、記憶體穩態／峰值／換片後趨勢及能源指標；換片或移除後持續累積需追查，不能僅用最後一個數字判斷無洩漏

上述時間與次數是可重跑的採樣程序，不是效能合格門檻
首輪有效實機量測由 QA／效能 owner 審查後才能提出門檻與理由，之後用同機、同素材、同設定、同模板比較候選版本
每階段保留三輪個別統計值及離散程度，記錄所用彙整方法；持續累積以時間序列及換片前後相同區間比較，不能用三輪平均掩蓋單輪異常。候選版本指向基準執行編號與 trace，沿用同一指標及統計口徑列出前後值與差異；條件不符就另建基準，不直接套用既有門檻
跨 OS／晶片分開建基準，H3 通過仍不取代長時間雙螢幕或發布矩陣驗收

### 每輪證據表

將以下欄位存於本機 `build/qa-performance/<執行編號>/` 的記錄，trace 不提交 Git；分享前確認沒有私人路徑或其他程序資料

| 欄位 | 待填內容 |
|---|---|
| owner／日期／commit／App 版本 | 未測 |
| 隔離入口／設定網域／PID／target／組態與編譯旗標／正式產物差異 | 未測 |
| OS／硬體／顯示器／電源／顯示模式與視窗設定 | 未測 |
| 素材 A／B 保存位置、SHA-256、規格與代表範圍 | 未測 |
| Xcode／Instruments／模板與取樣設定／輪次 | 未測 |
| 各階段起迄、播放確認與換片要求／完成時間／有效性 | 未測 |
| 指標欄位／單位／範圍／統計區間與方法 | 未測 |
| CPU／記憶體／能源個別值、離散程度與資源趨勢 | 未測，不填估算值 |
| trace 路徑／錯誤／偏離程序 | 未測 |
| 基準執行編號與 trace／候選前後值與差異 | 未測 |
| 基準／回歸門檻／理由／審核人 | 待首輪有效量測 |

正式發布另外需要有效 Developer ID 憑證與私鑰、公證認證、符合基準的 Xcode、最終候選產物及跨系統驗收設備；這些條件未由本次工具檢查代為完成
