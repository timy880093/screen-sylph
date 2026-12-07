# App 圖示

`AppIcon.png` 為 1024 × 1024 透明背景母圖，`ScreenSylph/Resources/AppIcon.icns` 供命令列與 Xcode 建置共用

由使用者選定的空靈風精靈圖透過內建 image_gen 去除外圍背景；生成指示為保留深綠圓角底板、象牙白螢幕框、薄荷綠精靈、眼睛與內部光影，只將外圍灰底與投影改為透明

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

App 圖示與選單列單色符號用途不同，此資產不替換選單列符號
