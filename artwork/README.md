# App 圖示

`AppIcon.png` 為 1024 × 1024 外圍透明的母圖，`ScreenSylph/Resources/AppIcon.icns` 供命令列與 Xcode 建置共用

母圖採用使用者選定的深青底空靈風精靈，螢幕邊緣延伸為風帶，保留長弧閉眼笑容

重新輸出圖示（macOS）：

```zsh
mkdir -p build/AppIcon.iconset
for size in 16 32 128 256 512; do
  sips -z $size $size artwork/AppIcon.png --out build/AppIcon.iconset/icon_${size}x${size}.png
  double=$((size * 2))
  sips -z $double $double artwork/AppIcon.png --out build/AppIcon.iconset/icon_${size}x${size}@2x.png
done
iconutil -c icns build/AppIcon.iconset -o ScreenSylph/Resources/AppIcon.icns
```

選單列使用獨立草稿圖 `MenuBar.png`的透明遮罩，輸出 22 px 與 44 px，設定 `isTemplate` 由 macOS 適配明暗外觀

```zsh
sips -z 22 22 artwork/MenuBar.png --out ScreenSylph/Resources/MenuBarTemplate.png
sips -z 44 44 artwork/MenuBar.png --out ScreenSylph/Resources/MenuBarTemplate@2x.png
```

草稿細節縮小後會合併，以實際選單列顯示為準；資產缺失時退回系統符號
