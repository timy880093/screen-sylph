# App 圖示

替換 `artwork/AppIcon.png`（建議 1024 × 1024 的正方形 PNG）後執行 `zsh build.sh`。命令列與 Xcode 建置都會透過 `scripts/build-app-icon` 產生 16、32、128、256、512 點的 1x／2x 圖示，直接封裝到 App 的 `Contents/Resources/AppIcon.icns`

選單列使用獨立草稿圖 `MenuBar.png` 的透明遮罩，輸出 22 px 與 44 px，設定 `isTemplate` 由 macOS 適配明暗外觀

```zsh
sips -z 22 22 artwork/MenuBar.png --out ScreenSylph/Resources/MenuBarTemplate.png
sips -z 44 44 artwork/MenuBar.png --out ScreenSylph/Resources/MenuBarTemplate@2x.png
```

草稿細節縮小後會合併，以實際選單列顯示為準；資產缺失時退回系統符號
