set -e
printf 'LIBRARY user32.dll\nEXPORTS\nGetWindowLongW\nSetWindowLongW\nSetWindowPos\n' > window.def
/opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d window.def -l window.lib
clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c gesture.c -o gesture.obj && lld-link /dll /noentry /nodefaultlib /out:original/directmanipulation.dll gesture.obj window.lib
cp original/directmanipulation.dll glint-prefix/drive_c/windows/system32
