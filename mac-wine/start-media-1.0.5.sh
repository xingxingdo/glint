#!/bin/bash
set -eu
cd "$(dirname "$0")"
source ./env.sh
export WINEDEBUG=-all,err+all
export DXVK_LOG_LEVEL=error
if [[ "$1" == window ]]; then
  export GLINT_WINDOW="$2"
  exec wine "$PWD/window-state.exe"
fi
if [[ "$1" == keys ]]; then
  exec wine "$PWD/selection.exe"
fi
if [[ "$1" == restore ]]; then
  exec wine "$PWD/original/Glint-media-1.0.5.exe" >> "$WINEPREFIX/glint.log" 2>&1
fi
exec wine "$PWD/original/Glint-media-1.0.5.exe" "$2" >> "$WINEPREFIX/glint.log" 2>&1
