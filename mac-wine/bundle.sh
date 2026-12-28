#!/bin/bash
set -eu
app="../outputs/Glint Mac.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp AppIcon.icns glint/LICENSE "$app/Contents/Resources"
cp Info.plist "$app/Contents"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string io.github.xingxingdo.glintmac "$plist"
plutil -replace CFBundleName -string "Glint Mac" "$plist"
plutil -replace CFBundleExecutable -string GlintMac "$plist"
plutil -replace CFBundleShortVersionString -string 1.0.0 "$plist"
plutil -insert LSUIElement -bool true "$plist"
(cd glint && swiftc -module-cache-path ../cache ../main.swift -o ../launcherFinal)
cp launcherFinal "$app/Contents/MacOS/GlintMac"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
