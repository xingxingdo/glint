# Glint 1.0.0 on Apple Silicon via Wine

Experimental compatibility source. The original Glint.exe and its GPUI UI are unchanged. This is a local developer setup, not a native port or a redistributable release. Binaries and user settings are excluded.

## Local layout

Use sibling work/ and outputs/ directories. Copy the files here into work/. Check out the upstream source as work/glint/. Use Apple command line tools, Homebrew llvm and lld, Python 3 and Rosetta. Keep work/ in place. The launcher records that path. The app can be copied to Applications on that same machine.

- Extract the [upstream portable ZIP](https://github.com/shadijhade/glint/releases/tag/v1.0.0) into work/original/ including .portable.
- Extract [Wine Stable 11.0_1](https://github.com/Gcenx/macOS_Wine_builds/releases/tag/11.0_1) into work/. Initialize an isolated prefix from work/ with `source env.sh && wineboot -u`. Use only the dedicated Wine copy and prefix for this experiment.
- Use the x86_64-windows/d3d11.dll from [DXVK macOS 1.10.3 builtin](https://github.com/Gcenx/DXVK-macOS/releases/tag/v1.10.3-20230507-repack) in the dedicated Wine Stable.app/Contents/Resources/wine/lib/wine/x86_64-windows directory. Keep a backup of the original. Leave Wine's dxgi.dll in place.
- Use the win-x64 DWriteCore.dll from [Microsoft.WindowsAppSDK.DWrite 1.8.25122902](https://www.nuget.org/packages/Microsoft.WindowsAppSDK.DWrite/1.8.25122902) in original/ under its own license. The tested prefix also links the Mac's local Arial, Tahoma and Courier New TTF files into drive_c/windows/Fonts. Use an AppIcon.icns made from glint/crates/glint/msix/icon.png.
- With the test session closed run `bash rebuild.sh` from work/. On launch the Mac home directory is under Z:/Users. Only the shortcut helper runs as arm64.

## Shortcuts and limitations

The Glint ⌘ menu edits and reloads Glint-Keys.json. Map Mac shortcuts using ctrl, cmd, alt, shift plus a letter, number or F1–F12 to a Glint shortcut using ctrl, shift or alt or the special action move-other. System-reserved keys may be unavailable. Only the main Glint process receives custom shortcuts. Compare is mapped to Ctrl+Shift+M. The Windows UI still displays the upstream shortcuts.

Move requires two ordinary folders under Z: and regular files on the same volume. It reads the last saved pane pair and uses Glint's Copy to get the selected paths, replacing clipboard contents. Verify the destination shown before confirming. A move uses renamex_np with RENAME_EXCL per file and is outside Glint undo. A failure partway through a batch leaves earlier successful moves in place. An existing destination is never replaced.

Tests on M1 macOS 26.5 covered rendering, dual panes, moving two test files in both directions, collision handling, Ctrl+M and Cmd+M dialogs, cancellation and confirming Cmd+M. Rebuilding on a clean machine has not been verified. The Windows paste engine can return Not implemented, the command palette and shutdown can hang. Jump Lists, touch gestures and cloud sync support are incomplete. Do not use this build for critical files.
