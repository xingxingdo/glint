python3 fonts.py > interfaces.inc
clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c fonts.c -o fonts.obj && lld-link /dll /noentry /nodefaultlib /out:original/dwrite.dll fonts.obj core.lib msvcrt.lib
