# Glint Mac 1.0.6 · Apple Silicon

This is an experimental component package for the original Glint GPUI interface. The launcher runs on ARM64. The modified x64 core runs through Wine and Rosetta. The bundle is ad hoc signed and has no Apple notarization. For an existing 1.0.4 or 1.0.5 installation use the update section below.

[Hướng dẫn sử dụng bằng tiếng Việt](HUONG-DAN.md) · [Test coverage](TESTING.md) · [Source and build instructions](https://github.com/xingxingdo/glint/tree/mac-media/mac-wine)

## Before starting

Use **Glint-Mac-1.0.6-components.zip** and verify it with `shasum -a 256 -c SHA256SUMS` in the directory containing the ZIP and the separate checksum file. Unzip with Archive Utility. A GitHub source archive contains source only.

## Updating 1.0.4 or 1.0.5

Quit Glint after pending operations finish. Run these commands in Bash from the extracted component folder. This keeps the previous launcher, core and existing settings. The launchers share one profile. Open only one at a time.

```bash
(
  set -eu
  shasum -a 256 -c SHA256SUMS
  target="$HOME/Library/Application Support/Glint Mac"
  test -f "$target/original/Glint-media.exe" || test -f "$target/original/Glint-media-1.0.5.exe"
  cp -n runtime/start-media-1.0.6.sh "$target/"
  cp -n runtime/original/Glint-media-1.0.6.exe "$target/original/"
  cmp runtime/original/Glint-media-1.0.6.exe "$target/original/Glint-media-1.0.6.exe"
  cmp runtime/start-media-1.0.6.sh "$target/start-media-1.0.6.sh"
  cd "$target"
  source ./env.sh
  wine reg add 'HKCU\Software\Wine\AppDefaults\Glint-media-1.0.6.exe\Mac Driver' /v LeftOptionIsAlt /t REG_SZ /d Y
)
```

Open the 1.0.6 app. No additional setup is needed when the versioned runtime files are already installed and the left Option key is configured.

## Fresh installation requirements

The component package includes Glint Mac.app, the modified Glint core, helper executables, compatibility libraries, fd, ripgrep, shortcut defaults and licenses. It excludes the Wine prefix, personal settings, Microsoft runtime, DXVK, Wine, Rosetta and FFmpeg. It does not include the optional Windows instant search service.

For a fresh account, supply these prerequisites on the Mac.

- Apple Silicon with Rosetta, Python 3 and command line tools. The launcher declares macOS 14 as the minimum. Testing was on M1 with macOS 26.5.
- [Wine Stable 11.0_1](https://github.com/Gcenx/macOS_Wine_builds/releases/tag/11.0_1). Extract a dedicated copy named `Wine Stable.app`.
- The x64 builtin `d3d11.dll` from [DXVK macOS 1.10.3](https://github.com/Gcenx/DXVK-macOS/releases/tag/v1.10.3-20230507-repack).
- The win-x64 `DWriteCore.dll` from [Microsoft.WindowsAppSDK.DWrite 1.8.25122902](https://www.nuget.org/packages/Microsoft.WindowsAppSDK.DWrite/1.8.25122902). Open the NuGet package as a ZIP.
- For movie thumbnails and secondary playback, install FFmpeg and ffplay under `/opt/homebrew/bin`.

## First setup

Place the three items `Wine Stable.app`, `d3d11.dll` and `DWriteCore.dll` in a new folder named `dependencies` alongside `runtime` in the extracted directory. Open Terminal in that extracted directory. Check the files before installing.

```bash
shasum -a 256 -c SHA256SUMS
codesign --verify --deep --strict "Glint Mac.app"
shasum -a 256 dependencies/{d3d11,DWriteCore}.dll
```

The tested d3d11.dll hash is `173980cb6c51fdd53dc37b9a17f0de7c5dfdebda18f52059aa7d5a6f1871299c`. The tested DWriteCore.dll hash is `599579bd5d0dd27020e5563f9d7908bd9aa5bff4e2df291d06fe5377b233b32a`.

Run the following in Bash from the same extracted directory. It creates a **new** runtime for the current user and stops when that directory already exists. Keep an existing installation and its profile separate. Only the dedicated copy of Wine is modified.

```bash
(
  set -eu
  src="$PWD"
  target="$HOME/Library/Application Support/Glint Mac"
  test -x "$src/dependencies/Wine Stable.app/Contents/Resources/wine/bin/wine"
  test -f "$src/dependencies/d3d11.dll"
  test -f "$src/dependencies/DWriteCore.dll"
  test -f "$src/runtime/original/Glint-media-1.0.6.exe"
  test -f "$src/mac-profile.py"
  mkdir -m 700 "$target"
  ditto "$src/runtime" "$target"
  chmod 700 "$target"
  ditto "$src/dependencies/Wine Stable.app" "$target/Wine Stable.app"
  cd "$target"
  dlls="Wine Stable.app/Contents/Resources/wine/lib/wine/x86_64-windows"
  mv "$dlls/d3d11.dll" "$dlls/d3d11.dll.wine"
  cp "$src/dependencies/d3d11.dll" "$dlls/"
  cp "$src/dependencies/DWriteCore.dll" original/
  source ./env.sh
  wineboot -u
  wineserver -w
  cp original/directmanipulation.dll glint-prefix/drive_c/windows/system32/
  for font in /System/Library/Fonts/Supplemental/{Arial,Tahoma,Courier\ New}*.ttf; do
    link="glint-prefix/drive_c/windows/Fonts/${font##*/}"
    if [ -f "$font" ] && [ ! -e "$link" ] && [ ! -L "$link" ]; then ln -s "$font" "$link"; fi
  done
  wine reg add 'HKCU\Software\Wine\AppDefaults\Glint-media-1.0.6.exe\Mac Driver' /v LeftOptionIsAlt /t REG_SZ /d Y
  mkdir -p original/data
  python3 "$src/mac-profile.py"
)
```

Open Glint Mac.app from the extracted folder or copy the app to Applications. The per-user runtime must remain under Application Support. Use sample files for the first run. Verify both panes, Copy, Trash and Undo before using your own files. Installation from scratch on another Mac has not been verified.
