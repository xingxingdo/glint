set -e
printf 'LIBRARY user32.dll\nEXPORTS\nGetWindowLongW\nSetWindowLongW\nSetWindowPos\nGetWindowRect\nGetDpiForWindow\nIsZoomed\nGetKeyState\nIsIconic\nDefWindowProcW\nMonitorFromWindow\nGetMonitorInfoW\nPostMessageW\n' > window.def
/opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d window.def -l window.lib
printf 'LIBRARY comctl32.dll\nEXPORTS\nSetWindowSubclass\nRemoveWindowSubclass\nDefSubclassProc\n' > subclass.def
/opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d subclass.def -l subclass.lib
printf 'LIBRARY kernel32.dll\nEXPORTS\nGetEnvironmentVariableW\nCreateFileW\nWriteFile\nCloseHandle\n' > placement.def
/opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d placement.def -l placement.lib
clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c gesture.c -o gesture.obj && lld-link /dll /noentry /nodefaultlib /out:original/directmanipulation.dll gesture.obj window.lib subclass.lib placement.lib
cp original/directmanipulation.dll glint-prefix/drive_c/windows/system32
