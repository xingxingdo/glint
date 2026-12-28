#!/bin/bash
set -eu
app="../outputs/Glint Original.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp AppIcon.icns glint/LICENSE "$app/Contents/Resources"
cp Info.plist "$app/Contents"
plist="$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string io.github.xingxingdo.glintwine "$plist"
plutil -replace CFBundleName -string "Glint Original" "$plist"
plutil -replace CFBundleExecutable -string GlintLauncher "$plist"
plutil -replace CFBundleShortVersionString -string 1.0.0 "$plist"
plutil -insert LSUIElement -bool true "$plist"
plutil -insert GlintWork -string "$PWD" "$plist"
(cd glint && swiftc -module-cache-path ../cache ../main.swift -o ../launcherFinal)
cp launcherFinal "$app/Contents/MacOS/GlintLauncher"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
