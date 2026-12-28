#!/bin/bash
set -eu
cd "$(dirname "$0")"
source ./env.sh
export WINEDEBUG=-all,err+all
export DXVK_LOG_LEVEL=error
if [[ "$1" == keys ]]; then
  exec wine "$PWD/selection.exe"
fi
exec wine "$PWD/original/Glint.exe" "$2" >> "$WINEPREFIX/glint.log" 2>&1
