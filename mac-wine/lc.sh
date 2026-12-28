set -e
printf 'LIBRARY user32.dll\nEXPORTS\nFindWindowW\nPostMessageW\nIsWindowVisible\nIsIconic\nShowWindowAsync\nSetForegroundWindow\n' > lifecycle.def
/opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d lifecycle.def -l lifecycle.lib
clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c lifecycle.c -o lifecycle.obj
lld-link /entry:start /subsystem:console /nodefaultlib /out:window-state.exe lifecycle.obj lifecycle.lib kernel32.lib msvcrt.lib
