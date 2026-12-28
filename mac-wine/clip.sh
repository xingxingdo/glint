printf 'LIBRARY user32.dll\nEXPORTS\nOpenClipboard\nCloseClipboard\nGetClipboardData\nGetClipboardSequenceNumber\nFindWindowW\nGetForegroundWindow\nGetWindowTextW\nkeybd_event\nGetAsyncKeyState\nGetWindowThreadProcessId\n' > user32.def
printf 'LIBRARY shell32.dll\nEXPORTS\nDragQueryFileW\n' > shell32.def
printf 'LIBRARY kernel32.dll\nEXPORTS\nWideCharToMultiByte\nSleep\nGetEnvironmentVariableA\n' > kernel32.def
for i in user32 kernel32 shell32; do /opt/homebrew/opt/llvm/bin/llvm-dlltool -m i386:x86-64 -d $i.def -l $i.lib; done
clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c clip.c -o clip.obj && lld-link /entry:start /subsystem:console /nodefaultlib /out:selection.exe clip.obj user32.lib kernel32.lib shell32.lib msvcrt.lib
