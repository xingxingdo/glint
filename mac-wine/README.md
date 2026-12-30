# Glint Mac 1.0.6 on Apple Silicon via Wine

[First setup](SETUP.md) · [Tiếng Việt](HUONG-DAN.md) · [Validation](TESTING.md)

Local development setup for a modified Glint 1.0.0. The upstream GPUI window runs under Wine. The arm64 launcher handles Mac shortcuts, thumbnail generation and local movie playback. Binaries and user settings are excluded.

## Local layout

Use sibling work/ and outputs/ directories. Copy the files here into work/. Check out this fork on the mac-media branch as work/glint/. Use Apple command line tools, Homebrew llvm and lld, Python 3 and Rosetta. The runtime is local to the current Mac account. The app can be copied to Applications on that same machine.

- Extract the [upstream portable ZIP](https://github.com/shadijhade/glint/releases/tag/v1.0.0) into work/original/ including .portable. Keep Glint.exe for rollback. Compile this branch with `cargo build --release --locked -p glint` on Windows x64 MSVC and install target/ui/release/Glint.exe beside it as original/Glint-media-1.0.6.exe. The mac-media workflow builds the test executable without publishing a release.
- Extract [Wine Stable 11.0_1](https://github.com/Gcenx/macOS_Wine_builds/releases/tag/11.0_1) into work/. Initialize an isolated prefix from work/ with `source env.sh && wineboot -u`. Use only the dedicated Wine copy and prefix for this experiment.
- Use the x86_64-windows/d3d11.dll from [DXVK macOS 1.10.3 builtin](https://github.com/Gcenx/DXVK-macOS/releases/tag/v1.10.3-20230507-repack) in the dedicated Wine Stable.app/Contents/Resources/wine/lib/wine/x86_64-windows directory. Keep a backup of the original. Leave Wine's dxgi.dll in place.
- Use the win-x64 DWriteCore.dll from [Microsoft.WindowsAppSDK.DWrite 1.8.25122902](https://www.nuget.org/packages/Microsoft.WindowsAppSDK.DWrite/1.8.25122902) in original/ under its own license. The tested prefix also links the Mac's local Arial, Tahoma and Courier New TTF files into drive_c/windows/Fonts. The build generates AppIcon.icns from glint/crates/glint/msix/icon.png if missing.
- With the test session closed run `bash rebuild.sh` from work/. The launcher reads its runtime from `~/Library/Application Support/Glint Mac`. In that new directory, install the dedicated Wine Stable.app, glint-prefix, original/ (including the generated DLLs), env.sh, start-original.sh, start-media-1.0.6.sh, selection.exe, window-state.exe and Glint-Keys.json. Create original/data/ and run mac-profile.py from work/ for a fresh account. Do not copy an existing state or user profile into a public build. On launch the Mac home directory is under Z:/Users. The two executables share the portable profile. Exit one before starting the other.

## Packaging an existing build

Run `python3 mac-wine/package-release.py "/path/to/Glint Mac.app" "/path/to/runtime" "/path/to/empty-output"` from the checkout. The destination directory must exist. The script verifies the signature and packages only explicitly listed files, using the repository shortcut defaults. Inspect the ZIP contents before publishing. Keep Wine prefixes, personal settings, logs and caches out of releases.

## Mac 1.0.6

The launcher uses Carbon key constants. It re-registers shortcuts on activation and retries a temporarily unavailable binding. Hover over the menu bar warning to see which combinations could not be registered. The Mac package version appears in About. A Mac session skips the upstream Windows update feed. Use the matching launcher and versioned core together.

On a case-insensitive Mac volume, changing only the case of a name is permitted for the same item. Renames retain the exclusive commit that prevents overwriting a different item.

## Shortcuts and limitations

The Glint ⌘ menu edits and reloads Glint-Keys.json. Keys accept ctrl, cmd, alt, shift with letters, numbers or F1–F12, plus cmd+delete. Some shortcuts are reserved by macOS. The bindings are active only in the Glint process. Cmd+Shift+G opens the Mac folder picker. Cmd+O opens one item, Cmd+Shift+R reveals items in Finder, Cmd+Shift+C copies paths and Cmd+Q closes the window. The original interface may show upstream shortcuts.

### Dragging local files

The GPUI selection is sent through the private launcher channel. AppKit offers one file URL for every selected item using a copy-only drag session. This preserves the original files and leaves the general pasteboard alone. A nonactivating view forwards accepted drops over the workspace to Glint's existing drop handlers. Other destinations decide which URLs they accept. Press Escape to cancel. Dragging into Glint from another app follows its existing path.

### File commands in 1.0.4

Cmd+C/X/V dispatch Glint Copy/Cut/Paste. The Mac bridge exchanges file URLs with Finder. Cut is local to the session and clipboard generation. Cmd+Option+C copies to the other pane. Cmd+M moves selected regular files immediately to that pane. The launcher reads a nonce-bound selection without using the pasteboard. It checks both panes, file and destination identity and the exact move list before allowing the move. Check the destination before pressing it. Ctrl+M and other remaps of move-other keep the separate confirmation dialog, which only handles regular files and does not record undo. Ctrl+Shift+M compares files.

Cmd+Delete requests macOS Trash. Permanent deletion is disabled. Cmd+Z and Cmd+Shift+Z request Glint undo and redo. The ordinary file operations use the private per-launch request directory. Copies are staged alongside their destination. Renames and moves use exclusive rename on the same volume. A collision or invalid item fails preflight. A failure during a batch leaves previously completed items in place. Explicit Windows background jobs and remote or archive workflows do not all use this bridge.

Cmd+Option+R starts rename, Cmd+Option+P toggles the preview and Cmd+Option+T edits text tags. Cmd+Option+1 through 7 assign the first seven Glint labels, and 0 clears the Glint label. Click a sidebar color to toggle it on the selection. Shift-click or clear selection to search. Custom text marks use a separate extended attribute. Glint represents one label per item and preserves other Finder entries. The Finder palette is mapped by position. Full Finder multi-tag editing and indexing are not implemented. Filesystems must support extended attributes.

A clean-machine installation, Jump Lists, touch gestures and cloud synchronization are unverified. The command palette and shutdown have previously stalled.

When the helper is active, the This Mac page uses macOS mounted volumes and folder paths. Hidden mounts, disk images detected by diskutil and Wine aliases are excluded. Named local Favorites are resolved through the legacy shared list API without mounting devices. If it returns nothing, standard Mac locations and Glint pins remain available. Extra places are refreshed at launch. The helper updates the volume manifest on mount, unmount and volume rename. No Finder preferences are written. The existing Glint setting for hiding the drive section still applies to the sidebar. Windows-style controls and some Windows paths remain in the upstream UI. Windows automatic updates and native Windows preview handlers are off in this profile. Restart after changing the launcher. No runtime binaries or private state are included here.

To run the isolated file checks, generate a temporary test harness using `python3 checks.py`, build it using `swiftc checks.swift -o checks` and run `./checks` from the same directory in a Mac GUI session. This uses temporary folders and a private pasteboard, substituting for interactive confirmation. Test the full UI separately.


## Local media

Install Homebrew FFmpeg with ffplay in /opt/homebrew/bin for the full movie path. The Windows FFmpeg package is a separate tool. ImageIO decodes pictures and libarchive reads ZIP entries in memory. The archive scan checks at most 4096 entries and tries at most six images totaling 16 MiB. Encrypted or damaged images may produce a ZIP badge only. Thumbnails are generated on bounded background workers. Glint retains its in-memory cache keyed by path, modification time, size and requested pixels.

The launcher passes GLINT_MAC_MEDIA to its child. Requests are atomically renamed into a private per-session inbox. Replies contain little-endian width and height followed by top-down premultiplied BGRA. The Rust client validates sizes before converting to straight alpha. When the variable is absent Glint follows its upstream Windows path.

Both preview placements use the same player. The arm64 helper reads play, pause, seek, mute, volume, rate and picture size from the per-player command file. One JPEG frame can wait at a time. AVPlayer controls audio, timing and decoding. For an unreadable video the helper can try a local temporary H.264/AAC conversion limited to 16 seconds of processing and 128 MiB of output. Switching files cancels that player. Damaged, unsupported and long conversions may require a separate player.

Space on a local video opens a separate preview. AVKit handles compatible MP4 and MOV files. Space or Escape closes that window. For other formats ffplay uses Space to pause and Escape or Q to close. Online-only items, video inside archives and every possible codec are outside the test coverage.

Run `bash mac-wine/tests/run.sh` on a Mac desktop with swiftc, python3, zip, cwebp and FFmpeg with libx264, libx265 and ffplay. Set GLINT_REPEATS=10 for 600 thumbnail requests. Set GLINT_TEST_TRASH=1 to include macOS Trash and restore on a unique synthetic file. The tests exercise the Swift service with synthetic files in a temporary folder. They check response dimensions and repeatability, ZIP covers and badges, AVKit playback time and ffplay window appearance. Verify the complete app separately in an isolated Wine prefix using its Grid and Space action.

## Window resizing

The compatibility DLL handles WM_NCHITTEST for normal resizable windows. Wine puts part of the original frame outside the visible Mac content. The expanded edge includes a narrower right strip for scrollbar access and leaves the title buttons usable. Maximize uses the current monitor work area. Double-click empty title bar space to toggle the window size. Rebuild with gesture.sh in the separate test runtime first. For a 96 DPI unmaximized test window run tests/window/check.sh from the runtime directory. Test pointer drags, scrolling, maximize and restore independently.

### Glint Mac 1.0.3

For the optional wider grip, run the following once from the private Glint Mac runtime after setting up Wine. It affects only the left Option key in Glint-media-1.0.6.exe. Keep right Option available for typing. Check for an existing customization first.

```bash
source ./env.sh
wine reg add 'HKCU\Software\Wine\AppDefaults\Glint-media-1.0.6.exe\Mac Driver' /v LeftOptionIsAlt /t REG_SZ /d Y
```

The bottom-right grip covers 34 Win32 pixels at 96 DPI, including the hidden frame. Other corners extend along each edge to leave the adjacent control clickable. Holding left Option expands the edge to 36 and each corner to 52. The close handler records the normal frame in the launcher's temporary directory. On clean exit the launcher corrects the saved coordinates only if the entire rectangle matches the measured work area offset. An unrelated move, maximized state or malformed snapshot is ignored.

Move and paste now check source identities and the destination directory across confirmation and again during the operation. A changed source or destination stops the operation. A batch is still not transactional. Earlier successful file transfers remain in effect.
