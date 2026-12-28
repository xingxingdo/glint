clang -target x86_64-pc-windows-msvc -O2 -ffreestanding -c gesture.c -o gesture.obj && lld-link /dll /noentry /nodefaultlib /out:original/directmanipulation.dll gesture.obj
