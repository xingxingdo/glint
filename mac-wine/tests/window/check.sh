#!/bin/bash
# Run beside env.sh in an isolated Wine test runtime with an unmaximized Glint at 96 DPI.
set -eu
src=$(cd "$(dirname "$0")" && pwd)
source ./env.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
printf 'LIBRARY user32.dll\nEXPORTS\nFindWindowW\nGetWindowRect\nGetClientRect\nClientToScreen\nGetWindowLongW\nGetDpiForWindow\nSendMessageTimeoutW\n' > edges.def
printf 'LIBRARY msvcrt.dll\nEXPORTS\nprintf\nexit\n' > crt.def
for lib in edges crt; do
  /opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d "$lib.def" -l "$lib.lib"
done
clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c "$src/edges.c" -o edges.obj
lld-link /entry:start /subsystem:console /nodefaultlib /out:edges.exe edges.obj edges.lib crt.lib
WINEDEBUG=-all wine "$PWD/edges.exe" > result.txt
python3 "$src/check.py" result.txt
