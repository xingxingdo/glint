#!/bin/bash
# Run in the local work directory, not in the running Glint session.
set -euo pipefail
mkdir -p ../outputs original
for i in core msvcrt; do /opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d "$i.def" -l "$i.lib"; done
for i in cldapi icuuc; do
 clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c "$i.c" -o "$i.obj"
 lld-link /dll /noentry /nodefaultlib "/out:original/$i.dll" "$i.obj"
done
source fonts.sh
source gesture.sh
source clip.sh
source lc.sh
test -d glint-prefix/drive_c/windows/system32
cp original/directmanipulation.dll glint-prefix/drive_c/windows/system32/
bash bundle.sh
