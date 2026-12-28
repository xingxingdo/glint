# Glint Mac 1.0.3 on Apple Silicon via Wine

Local development setup for a modified Glint 1.0.0. The upstream GPUI window runs under Wine. The arm64 launcher handles Mac shortcuts, thumbnail generation and local movie playback. Binaries and user settings are excluded.

## Local layout

Use sibling work/ and outputs/ directories. Copy the files here into work/. Check out the upstream source as work/glint/. Use Apple command line tools, Homebrew llvm and lld, Python 3 and Rosetta. The runtime is local to the current Mac account. The app can be copied to Applications on that same machine.

- Extract the [upstream portable ZIP](https://github.com/shadijhade/glint/releases/tag/v1.0.0) into work/original/ including .portable. Keep Glint.exe for rollback. Compile this branch with `cargo build --release --locked -p glint` on Windows x64 MSVC and install target/ui/release/Glint.exe beside it as original/Glint-media.exe. The mac-media workflow builds the test executable without publishing a release.
- Extract [Wine Stable 11.0_1](https://github.com/Gcenx/macOS_Wine_builds/releases/tag/11.0_1) into work/. Initialize an isolated prefix from work/ with `source env.sh && wineboot -u`. Use only the dedicated Wine copy and prefix for this experiment.
- Use the x86_64-windows/d3d11.dll from [DXVK macOS 1.10.3 builtin](https://github.com/Gcenx/DXVK-macOS/releases/tag/v1.10.3-20230507-repack) in the dedicated Wine Stable.app/Contents/Resources/wine/lib/wine/x86_64-windows directory. Keep a backup of the original. Leave Wine's dxgi.dll in place.
- Use the win-x64 DWriteCore.dll from [Microsoft.WindowsAppSDK.DWrite 1.8.25122902](https://www.nuget.org/packages/Microsoft.WindowsAppSDK.DWrite/1.8.25122902) in original/ under its own license. The tested prefix also links the Mac's local Arial, Tahoma and Courier New TTF files into drive_c/windows/Fonts. Use an AppIcon.icns made from glint/crates/glint/msix/icon.png.
- With the test session closed run `bash rebuild.sh` from work/. The launcher reads its runtime from `~/Library/Application Support/Glint Mac`. In that new directory, install the dedicated Wine Stable.app, glint-prefix, original/ (including the generated DLLs), env.sh, start-original.sh, start-media.sh, selection.exe, window-state.exe and Glint-Keys.json. Create original/data/ and run mac-profile.py from work/ for a fresh account. Do not copy an existing state or user profile into a public build. On launch the Mac home directory is under Z:/Users. The two executables share the portable profile. Exit one before starting the other.

## Shortcuts and limitations

The Glint ⌘ menu edits and reloads Glint-Keys.json. Map Mac shortcuts using ctrl, cmd, alt, shift plus a letter, number or F1–F12 to a Glint shortcut using ctrl, shift or alt or the special action move-other. System-reserved keys may be unavailable. Only the main Glint process receives custom shortcuts. Compare is mapped to Ctrl+Shift+M. Cmd+Shift+G opens the native Mac folder picker. Cmd+C and Cmd+V support copying ordinary files via the Mac pasteboard, Cmd+O opens one file in the default Mac app, Cmd+Shift+R reveals items in Finder and Cmd+Shift+C copies POSIX paths. Cmd+Q requests a normal close. The Windows UI still displays the upstream shortcuts.

Move requires two ordinary folders under Z: and regular files on the same volume. Glint exports the active folders to a private per-launch file before delayed session persistence. The helper reads these folders before and after getting the selection via Glint’s Copy. Copy replaces clipboard contents. Cmd+M with move-other transfers immediately. Ctrl+M and remapped combinations still ask. Check the destination pane before pressing Cmd+M. A move uses renamex_np with RENAME_EXCL per file and is outside Glint undo. A failure partway through a batch leaves earlier successful moves in place. An existing destination is never replaced.

Tests on M1 macOS 26.5 covered rendering, dual panes, moving two test files in both directions, collision handling, move confirmation, cancellation and the immediate Cmd+M shortcut. Rebuilding on a clean machine has not been verified. The Windows paste engine can return Not implemented, the command palette and shutdown can hang. Jump Lists, touch gestures and cloud sync support are incomplete. Do not use this build for critical files.


When the helper is active, the This Mac page uses macOS mounted volumes and folder paths. Hidden mounts, disk images detected by diskutil and Wine aliases are excluded. Named local Favorites are resolved through the legacy shared list API without mounting devices. If it returns nothing, standard Mac locations and Glint pins remain available. Extra places are refreshed at launch. The helper updates the volume manifest on mount, unmount and volume rename. No Finder preferences are written. The existing Glint setting for hiding the drive section still applies to the sidebar. Windows-style controls and some Windows paths remain in the upstream UI. Windows automatic updates and native Windows preview handlers are off in this profile. Restart after changing the launcher. No runtime binaries or private state are included here.

To run the isolated file checks, generate a temporary test harness using `python3 checks.py`, build it using `swiftc checks.swift -o checks` and run `./checks` from the same directory in a Mac GUI session. This uses temporary folders and a private pasteboard, substituting for interactive confirmation. Test the full UI separately.


## Local media

Install Homebrew FFmpeg with ffplay in /opt/homebrew/bin for the full movie path. The Windows FFmpeg package is a separate tool. ImageIO decodes pictures and libarchive reads ZIP entries in memory. The archive scan checks at most 4096 entries and tries at most six images totaling 16 MiB. Encrypted or damaged images may produce a ZIP badge only. Thumbnails are generated on bounded background workers. Glint retains its in-memory cache keyed by path, modification time, size and requested pixels.

The launcher passes GLINT_MAC_MEDIA to its child. Requests are atomically renamed into a private per-session inbox. Replies contain little-endian width and height followed by top-down premultiplied BGRA. The Rust client validates sizes before converting to straight alpha. When the variable is absent Glint follows its upstream Windows path.

Both preview placements use the same player. The arm64 helper reads play, pause, seek, mute, volume, rate and picture size from the per-player command file. One JPEG frame can wait at a time. AVPlayer controls audio, timing and decoding. For an unreadable video the helper can try a local temporary H.264/AAC conversion limited to 16 seconds of processing and 128 MiB of output. Switching files cancels that player. Damaged, unsupported and long conversions may require a separate player.

Space on a local video opens a separate preview. AVKit handles compatible MP4 and MOV files. Space or Escape closes that window. For other formats ffplay uses Space to pause and Escape or Q to close. Online-only items, video inside archives and every possible codec are outside the test coverage.

Run `bash mac-wine/tests/run.sh` on a Mac desktop with swiftc, python3, zip, cwebp and FFmpeg with libx264, libx265 and ffplay. Set GLINT_REPEATS=10 for 600 thumbnail requests. The tests exercise the Swift service with synthetic files in a temporary folder. They check response dimensions and repeatability, ZIP covers and badges, AVKit playback time and ffplay window appearance. Verify the complete app separately in an isolated Wine prefix using its Grid and Space action.

## Window resizing

The compatibility DLL handles WM_NCHITTEST for normal resizable windows. Wine puts part of the original frame outside the visible Mac content. The expanded edge includes a narrower right strip for scrollbar access and leaves the title buttons usable. Maximize uses the current monitor work area. Double-click empty title bar space to toggle the window size. Rebuild with gesture.sh in the separate test runtime first. For a 96 DPI unmaximized test window run tests/window/check.sh from the runtime directory. Test pointer drags, scrolling, maximize and restore independently.

### Glint Mac 1.0.3

For the optional wider grip, run the following once from the private Glint Mac runtime after setting up Wine. It affects only the left Option key in Glint-media.exe. Keep right Option available for typing. Check for an existing customization first.

```bash
source ./env.sh
wine reg add 'HKCU\Software\Wine\AppDefaults\Glint-media.exe\Mac Driver' /v LeftOptionIsAlt /t REG_SZ /d Y
```

The bottom-right grip covers 34 Win32 pixels at 96 DPI, including the hidden frame. Other corners extend along each edge to leave the adjacent control clickable. Holding left Option expands the edge to 36 and each corner to 52. The close handler records the normal frame in the launcher's temporary directory. On clean exit the launcher corrects the saved coordinates only if the entire rectangle matches the measured work area offset. An unrelated move, maximized state or malformed snapshot is ignored.

Move and paste now check source identities and the destination directory across confirmation and again during the operation. A changed source or destination stops the operation. A batch is still not transactional. Earlier successful file transfers remain in effect.
