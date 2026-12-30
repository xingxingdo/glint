# Glint Mac 1.0.6 validation

Apple M1, macOS, Wine and a separate profile with disposable files. The production launcher uses the installed runtime. The test launcher used an isolated pasteboard, restricted file operations and recorded shortcut dispatch. The [core build](https://github.com/xingxingdo/glint/actions/runs/52714669837) is from `ac3e025`. SHA-256 of the core is `144a62a47ba0f166bb38f2bc75e61876cce4ea2a1e02037675d4bb143fae2780`.

## What was checked

| Check | Result |
|---|---|
| Shortcut definitions | All 35 default destinations were matched against native commands or the GPUI bindings. Checked all letters, digits and F1–F12 against independent codes |
| T and Y | Replaced the positional lookup with Carbon constants. Cmd+Option+T opened the text tag editor on two items |
| Case-only rename | Report.TXT → report.txt → Report.TXT succeeded on the test volume. A rename over a different file was rejected |
| Tags | Verified color data through macOS metadata, all seven colors, removal and preservation of other tag data |
| Clipboard and files | Checked cut state, clipboard replacement, copying a folder, undoable move validation, collision and recursion checks, Trash and restore using disposable data |
| Media | 600 thumbnail requests including image, archive and video fixtures. MP4, MOV, MKV, AVI and M4A playback fixtures completed |
| Window edges | 452 hit tests passed on the compatibility layer |

The F7 baseline on 1.0.5 grouped two selected files into a new folder. F7 was kept as the original group-selection command. Cmd+Shift+N creates an empty folder. The same Swift shortcut changes were tested with the earlier core for cross-pane copy, undo and redo, F6 and paste. Test runs that lost foreground focus or showed Quick Look were excluded from list commands.

Run `GLINT_TEST_TRASH=1 GLINT_REPEATS=10 bash mac-wine/tests/run.sh` from a checkout on macOS. UI checks are separate. A binding check does not exercise every physical keyboard, third-party service or customized shortcut. Windows-only integrations, remote storage, cloud placeholders and a clean install on another computer were not validated.

## Final build checks

The final Mac session opened the two file panes. The Windows update banner was absent, and the empty pane displayed the Mac-specific drag and paste hint. The launcher and shipped core are checked separately, using the same core binary for the packaged runtime and QA. The launcher is ad hoc signed.

The final automated suite exited successfully. A separate simulation captured key-down and key-up events for Ctrl+T, Y, Z and Ctrl+Shift+F8 through F10. It exercised the missing-permission, different-dialog and lost-focus cases without posting keys to other applications. The direct path requires existing event-posting access and a readable Glint window title. Otherwise the Wine helper is used. Live tests of Cmd+M and Cmd+T on the last build were inconclusive because focus changed or the machine was busy. The focus guard refused the move and both source files were preserved. The core move and undo had worked when invoked directly. Physical shortcut handling through the final launcher still needs confirmation in an uninterrupted session.

## Previous release


# Glint Mac 1.0.5 validation

Tested on an Apple M1 using the [mac-media build](https://github.com/xingxingdo/glint/actions/runs/52675521069) from `acfd777`. SHA-256 of the tested core is `2f014b19189ecaacbae563589a71210c11a262cbd81d3a782f622d75cc06e619`. The Swift test launcher pointed at an isolated Wine prefix and exposed its temporary session path to the test harness. The production launcher uses Application Support.

| Test | Observed result |
|---|---|
| Glint list to a folder in Finder | 11 files and a folder with a nested file arrived. Paths and SHA-256 matched the originals |
| Glint list to a separate AppKit receiver | 12 file URLs received, all copied bytes matched |
| Escape while over the receiver | Receiver entered the target, no drop or copy. The following drag succeeded |
| Left pane to right pane | 12 items copied, including the nested file, contents verified |
| Glint grid to AppKit receiver | One PNG with Vietnamese filename arrived, byte comparison passed |
| Repeated native bridge checks | Four fast 12-item drops, one cancellation and one internal drop in one session. Clipboard change count stayed constant |
| Swift regression suite | 600 thumbnail requests without reported failures. Media, malformed drag inputs, clipboard, color tags, copy, move, rename, Trash and restore passed |

To repeat the UI tests, use disposable local folders and leave a Finder window visible beside Glint. Include a directory with a nested file, Unicode names and spaces. Select the whole list, drag a selected row into Finder, and compare the tree and file hashes. Try Escape before release, then repeat to the other pane. Switch to Grid and drag a single thumbnail.

Only local files were exercised. Remote storage, cloud placeholders, archive members, every third-party destination and inbound Finder drags were outside this test. The copy-only session leaves the originals in place. The receiving app controls import behavior. This is a locally signed build with no new public release.

## Historical results for 1.0.4

Tested on an Apple M1 with macOS 26.5, an isolated Wine prefix, a private pasteboard and disposable fixtures. The UI tests used a test launcher with fixture restrictions. The packaged launcher uses the production paths and the Mac pasteboard.

The [Windows core build](https://github.com/xingxingdo/glint/actions/runs/52270763232) used commit `aa5dda1`. The core installed and tested on the Mac has SHA-256 `9c1fe4aa1f4d504efd6543d2addd1d71642538cbfcacbead8784af4a5eb39ac5`. Later commits included the Swift helper, tests, documentation and packaging.

| Scenario | Observed result |
|---|---|
| Two selected files, including Vietnamese text in the name | Copy to other pane and clipboard Copy/Paste preserved contents, labels and originals |
| Cut and paste | Both files moved, cut state cleared, Undo restored both |
| Cmd+M | Two regular files moved immediately. Undo restored both and their labels |
| Trash and undo | Items reached macOS Trash. Restoring preserved contents and color |
| Labels | Seven colors written to a file and folder. macOS reported Red through NSURL. Clicking Blue changed a single selection and clicking again cleared the label. Unrelated Finder entries survived |
| Invalid operations | Preflight rejected collisions, recursive targets, dangling destination links and duplicate sources. Tests rejected a changed selection or destination |
| Wine handoff | 250 consecutive synthetic Win32 requests received 250 valid responses |
| Thumbnails | 600 requests at three sizes including images, movies, ZIPs and malformed fixtures |
| Preview | MP4, MOV, MKV, AVI, rotated MP4 and M4A reached playback end. Malformed MP4 reported an error |

## Repeating the checks

From the repository root on a Mac desktop with the tools in [README.md](README.md), run the following. Set GLINT_TEST_TRASH=1 to include a real round trip through Trash with a unique temporary file.

```bash
GLINT_REPEATS=10 GLINT_TEST_TRASH=1 bash mac-wine/tests/run.sh
```

The launcher checks run separately. Use a writable checkout and a clean mac-wine directory.

```bash
cd mac-wine
python3 checks.py
swiftc checks.swift -o checks
./checks
```

For UI checks, use a new profile and two local sample folders. Verify source and destination bytes, labels, the status message, and Undo. Verify the clipboard changes only for Copy and Cut. Keep the target window focused. Some automated shortcuts were rejected when focus changed.

## Scope

Real Finder-to-Glint paste, full-machine color search, every menu path, network storage, cloud-only files and installation on a different Mac remain unverified. Glint displays one primary color. Cross-volume moves and permanent deletion are disabled. Existing targets are preserved. Items already transferred before a mid-batch error may stay at the destination.
