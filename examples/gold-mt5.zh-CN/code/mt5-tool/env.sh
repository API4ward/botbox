# mt5、init.sh 和 start.sh 都用的设置：Wine 的文件夹和 MT5 的虚拟屏幕。
T=$HOME/project/mt5-tool
export WINEPREFIX=$HOME/.mt5 WINEDLLOVERRIDES='winealsa.drv,winepulse.drv=' WINEDEBUG=-all DISPLAY=:50
MT5="$WINEPREFIX/drive_c/Program Files/MetaTrader 5"
WEBVIEW="$WINEPREFIX/drive_c/Program Files (x86)/Microsoft/EdgeWebView/Application"
winepath() { local p; p=$(realpath "$1"); echo "Z:${p//\//\\}"; }
