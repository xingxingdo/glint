#!/bin/bash
set -eu
app="../outputs/Glint Mac.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if [ ! -f AppIcon.icns ]; then
  mkdir -p AppIcon.iconset
  for size in 16 32 128 256 512; do
    for scale in 1 2; do
      suffix=""
      if [ "$scale" = 2 ]; then suffix="@2x"; fi
      px=$((size * scale))
      sips -z "$px" "$px" glint/crates/glint/msix/icon.png --out "AppIcon.iconset/icon_${size}x${size}${suffix}.png" >/dev/null
    done
  done
  iconutil -c icns AppIcon.iconset
fi
cp AppIcon.icns glint/LICENSE "$app/Contents/Resources"
cp Info.plist "$app/Contents"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string io.github.xingxingdo.glintmac "$plist"
plutil -replace CFBundleName -string "Glint Mac" "$plist"
plutil -replace CFBundleExecutable -string GlintMac "$plist"
plutil -replace CFBundleShortVersionString -string 1.0.5 "$plist"
plutil -replace CFBundleVersion -string 6 "$plist"
plutil -insert LSUIElement -bool true "$plist"
(cd glint && swiftc -module-cache-path ../cache ../main.swift ../Media.swift ../MacOperations.swift ../MacDrag.swift -import-objc-header ../Archive.h -larchive -o ../launcherFinal)
cp launcherFinal "$app/Contents/MacOS/GlintMac"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
