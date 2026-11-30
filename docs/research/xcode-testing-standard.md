# Xcode／Swift 測試規範研究

查核日期：2026-12-01｜範圍：Apple、Swift 與 GitHub 一手來源

## 結論與適用邊界

官方提供測試分層、框架與 CI 機制，這次查核未找到適用所有 Xcode App 的固定「每個 PR 必跑清單」、強制覆蓋率或統一負責人名單
2026-12-01 已定案：框架與操作規範見 [Tests/README](../../Tests/README.md)，架構與 Swift 6 規則見 [ARCHITECTURE](../../ARCHITECTURE.md)，未完成工作見[測試導入計畫](../plans/testing-adoption.md#定案後收尾順序)
以下記錄官方依據與選擇理由；mutation、三輪執行、責任分派與專用硬體要求均為專案決策，不是 Apple 強制規定

| 一手依據 | 可採用的原則 | ScreenSylph 決策 |
|---|---|---|
| [Apple：Testing](https://developer.apple.com/documentation/xcode/testing) | 多數快速隔離的 unit、較少 integration、驗證主要流程的 UI，效能測試保護關鍵路徑 | Unit 與無視窗 Integration 每 PR 必跑；GUI 與效能仍需獨立驗收，不能由編譯取代 |
| [Apple：Adding tests](https://developer.apple.com/documentation/xcode/adding-tests-to-your-xcode-project)、[XCTest](https://developer.apple.com/documentation/xctest) | Swift Testing 適合直接呼叫程式碼的 unit／integration；XCTest 保留 UI automation 與 performance API | 沿用 Swift Testing + XCTest／XCUIAutomation，不另換框架，不將兩套 assertion 混在同一測試 |
| [Apple：Running tests and interpreting results](https://developer.apple.com/documentation/xcode/running-tests-and-interpreting-results) | 開發中跑相關案例，準備 review／整合時跑受影響 target，完整多組態可排程執行 | 作者先跑相關案例與提交前集合；CI 自動跑必過集合；維護者核對結果，完整矩陣由指定 QA 執行 |
| [Apple：Test plans](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback) | scheme 的預設 test plan 決定 Product > Test 跑什麼，可有多份 plan 並用 `-testPlan` 指定 | Cmd-U 不等於全部驗收；Unit、Integration、UI、IntegrationGUI 分開，文件列明每個入口涵蓋範圍 |
| [Swift：ParallelizationTrait](https://docs.swift.org/latest/documentation/testing/parallelizationtrait/)、[Apple WWDC24](https://developer.apple.com/videos/play/wwdc2024/10195/) | Swift Testing 預設平行；serialized 只約束套件內，不阻止無關套件或其他程序 | Unit 用獨立 UUID 設定／素材；GUI 必須另外做程序間互斥，不把 MainActor／serialized 當全機鎖 |
| [Apple：Xcode Cloud actions](https://developer.apple.com/documentation/xcode/configuring-your-xcode-cloud-workflow-s-actions) | `build-for-testing` 與實際執行是不同階段，測試結果包可保留為 artifacts | UI 僅編譯應標「未執行」；保存 `.xcresult`，一般 CI 綠燈不能宣稱 GUI 已驗收 |
| [Apple：Writing and running performance tests](https://developer.apple.com/documentation/xcode/writing-and-running-performance-tests) | 用 XCTest 記錄關鍵程式碼 metrics 與基準，組態應接近實際執行條件 | 用固定實機／素材量測播放 CPU、記憶體、能源；沒有有效基準前不設任意門檻 |
| [Apple：模型資料管理](https://developer.apple.com/documentation/swiftui/managing-model-data-in-your-app/)、[NSHostingView](https://developer.apple.com/documentation/swiftui/nshostingview) | Observable 模型與介面分離，SwiftUI 可整合於 AppKit；外部注入的模型可直接被 view 觀察 | 保留共用 AppState、小型 controller 與 AppKit／SwiftUI 分工，不為 Observation 增加第二份狀態或整套 MVVM |
| [Swift：SE-0461](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0461-async-function-isolation.md) | Swift 6.2 非隔離 async 的新預設受 feature flag 控制 | 明確 MainActor 與現有 nonisolated 驗證邊界維持；改設定須同步 CLI／Xcode 並重新驗證，編譯器隔離不能替代 await 前後的 token 規則 |
| [GitHub：Protected branches](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)、[Status checks](https://docs.github.com/en/pull-requests/reference/status-checks) | 只有被設定為 required 的 check 會阻擋合併；skipped job 也可能顯示成功 | 同時要求 `build` 與 `integration`，腳本另拒絕零案例／非預期 skip，核對必要 suites；文件要求不能代替遠端設定 |
| [GitHub：Secure use](https://docs.github.com/en/actions/reference/security/secure-use)、[Adding self-hosted runners](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/add-runners) | self-hosted 不保證每次乾淨隔離；公開 repo 的不受信任 PR 可危及持久 runner | 普通 PR 留 hosted runner；GUI 專機僅執行已審核 commit，不自動執行外部 PR；標記與 mutex 不是防惡意程式的安全邊界 |

## Skill 選擇

這次在 Apple Developer、Swift.org／swiftlang 與相關 GitHub 來源的查詢未找到可確認由 Apple／Swift 官方發布的通用 testing `SKILL.md`；這是搜尋範圍內的結論，不是不存在的證明
官方文件與專案版本控制內的測試規範應作為準據，agent skill 只是輔助寫測試，無法強制合併門檻

研究曾查閱第三方 [AvdLee／Swift-Testing-Agent-Skill](https://github.com/AvdLee/Swift-Testing-Agent-Skill)，但未安全審查全部參照檔或安裝，也不宣稱它是 Apple 官方或「最佳」
本階段決定不新增 testing skill 依賴；既有原生工具與 repo 規範足以建立開發門檻，skill 不作為驗收或合併依據

## 文件分工

- `README.md`：最短建置／測試入口與 `Tests/README.md` 連結
- `Tests/README.md`：唯一完整測試操作規範，列 required checks、角色、時機、命令、前提、結果位置及阻擋處理
- `AGENTS.md`、PR template：簡短合併門檻與指向規範，不複製完整矩陣
- `docs/qa/*`：實機操作步驟、環境條件與實測結果；`ROADMAP`／測試導入計畫維護完成狀態
- 本研究文件：保留官方依據與專案取捨，不維護第二份容易漂移的命令清單

本次僅研究與文件整理，未執行測試、未確認 GUI runner 實際部署或變更遠端保護；遠端門檻查核結果與待補強事項見 Tests/README.md
