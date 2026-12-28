# Glint for Apple Silicon · experimental 0.1

An independent SwiftUI file browser in this fork. The Rust Windows application remains unchanged. Requires macOS 14+ on arm64. Tested locally on macOS 26.5 only. The UI is in English.

From the repository root with Xcode command line tools installed, run

```sh
bash macos/build.sh
open macos/build/Glint.app
```

The script produces a locally signed app and ZIP. Neither is notarized. To open a specific directory use `open -n macos/build/Glint.app --args --folder "$PWD"`.

Double-click to enter a directory or launch a file with its default application. Use ⌘O for the folder picker, ⌘F for recursive name search, ⌘R to refresh, ⌘[ and ⌘] for history and ⌘↑ for the parent. Space previews a selection outside the search field. Right-click to copy a path or reveal it in Finder.

The bar chart measures the selected directory or all listed directories without a selection. Logical file lengths include hidden files and package contents. Links are not followed during scans. Totals can differ from allocated disk space. Search skips package contents and stops after 5,000 matches. Large scans can take time. Stop cancels pending work. macOS controls access to protected directories.

This early version does not implement Glint's Windows index, archive browsing, timeline, dual panes, themes, plugins, or file editing operations.

## Tests

```sh
mkdir -p macos/build
for test in Tests Stress; do
  swiftc macos/Files.swift "macos/$test.swift" -o "macos/build/$test" && "macos/build/$test" || exit 1
done
```
