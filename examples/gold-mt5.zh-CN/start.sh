#!/bin/bash
# 项目每次启动时运行：在看不见的屏幕上运行 MT5。它更新时会自己重启一次，所以等到真的没有了，再重新启动它。
. mt5-tool/env.sh
rm -f /tmp/.X50-lock; Xvfb $DISPLAY -screen 0 1280x900x24 -nolisten tcp 2>/dev/null & sleep 1
rm -f "$WINEPREFIX/drive_c/login.ini"; cd "$MT5"; args=(/portable)
if [ -n "$MT5_LOGIN" ]; then      # env.yaml 里填了账号
  (umask 077; printf '%s\r\n' '[Common]' "Login=$MT5_LOGIN" "Password=$MT5_PASSWORD" "Server=$MT5_SERVER" '[Experts]' Enabled=1 Account=0 Profile=0 > "$WINEPREFIX/drive_c/login.ini"); args+=('/config:C:\login.ini'); fi
while :; do
  wine terminal64.exe "${args[@]}"
  while pgrep -u dev -f '^[^ ]*terminal64.exe' >/dev/null; do sleep 3; done
  sleep 3
done
