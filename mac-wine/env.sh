export WINEPREFIX="$PWD/glint-prefix"
export PATH="$PWD/Wine Stable.app/Contents/Resources/wine/bin:$PATH"
export WINEDLLOVERRIDES="mscoree,mshtml,winemenubuilder.exe=d"
export WINEDEBUG=fixme-all
export WINEDLLOVERRIDES="$WINEDLLOVERRIDES;d3d11=b" MVK_CONFIG_LOG_LEVEL=1
export WINEDLLPATH_PREPEND="$PWD/dx/dxvk-macOS-async-v1.10.3-20230507-repack-builtin"
export WINEDLLOVERRIDES="$WINEDLLOVERRIDES;dwrite=n,b"
export GPUI_DISABLE_DIRECT_COMPOSITION=1
export WINEDLLOVERRIDES="$WINEDLLOVERRIDES;directmanipulation=n,b"
