#!/bin/bash
# Runs at import until it has succeeded once: installs MT5 and UZI-Skill, both at the same time. They come from their own sites and are not in the package. After a failure it starts again and skips what is complete.
set -euo pipefail
. mt5-tool/env.sh      # scripts start in ~/project, where code/mt5-tool is mt5-tool
get() { until curl -fsSL --speed-limit 1000 --speed-time 60 -C - -o "$1" "$2"; do n=$((${n:-0} + 1)); [ $n -lt 20 ] || return 1; sleep 3; done; }      # goes on after a line that broke off
pip() { local s; for s in https://pypi.tuna.tsinghua.edu.cn/simple https://pypi.org/simple; do uzi-venv/bin/pip --disable-pip-version-check install -q -i $s "$@" && return; done; return 1; }
quiet() { timeout 60 wineserver -w || { wineserver -k; wineserver -w; }; }      # WebView2's updater goes on running, so wait only a minute

uzi() {      # one fixed commit; its LICENSE (MIT) is in its folder. The packages that it needs go into uzi-venv
  local c=a0255adcdf097424a0ba28c5afa9f741e12a637d
  mkdir -p UZI-Skill; git -C UZI-Skill init -q
  for i in 1 2 3 4 5; do git -C UZI-Skill fetch -q --depth 1 https://github.com/wbh604/UZI-Skill $c && break; sleep 3; done
  git -C UZI-Skill checkout -qf $c; test -s UZI-Skill/LICENSE
  pip -r UZI-Skill/requirements.txt; }

mt5() {
  [ -e "$WINEPREFIX/python" ] || {
    rm -rf "$WINEPREFIX"; mkdir "$WINEPREFIX"; wineboot -i; wineserver -w; winecfg -v=win11
    get /tmp/python.zip https://registry.npmmirror.com/-/binary/python/3.12.10/python-3.12.10-embed-amd64.zip      # the file of python.org, on a mirror
    echo "4acbed6dd1c744b0376e3b1cf57ce906f9dc9e95e68824584c8099a63025a3c3  /tmp/python.zip" | sha256sum -c
    unzip -q /tmp/python.zip -d "$WINEPREFIX/drive_c/python"; echo site >> "$WINEPREFIX/drive_c/python/python312._pth"
    pip --platform win_amd64 --python-version 3.12 --only-binary :all: --require-hashes --target "$WINEPREFIX/drive_c/python/site" -r mt5-tool/windows.txt
    touch "$WINEPREFIX/python"; }
  [ -e "$WEBVIEW" ] || {      # MT5 shows web pages with WebView2 of Microsoft, which downloads itself from there. Its exit code says nothing, so look for the files
    get /tmp/webview2.exe "https://msedge.sf.dl.delivery.mp.microsoft.com/filestreamingservice/files/f2910a1e-e5a6-4f17-b52d-7faf525d17f8/MicrosoftEdgeWebview2Setup.exe" ||
      get /tmp/webview2.exe "https://go.microsoft.com/fwlink/p/?LinkId=2124703"
    timeout 900 wine 'Z:\tmp\webview2.exe' /silent /install || true; quiet; test -e "$WEBVIEW"; }
  [ -e "$MT5/terminal64.exe" ] || {      # the installer downloads MT5, which takes some minutes. Its exit code says nothing, so look for the file
    get /tmp/mt5setup.exe https://download.mql5.com/cdn/web/metaquotes.software.corp/mt5/mt5setup.exe
    timeout 1200 wine 'Z:\tmp\mt5setup.exe' /auto || true; quiet; test -e "$MT5/terminal64.exe"; }
  ini() { (printf '\xff\xfe'; iconv -t utf-16le) > "$MT5/Config/$1.ini"; }
  # Programs may trade, also after a change of the account. MT5's own MCP interface is off, because it does not check that the account is a demo.
  printf '%s\r\n' '[Experts]' Enabled=1 Account=0 Profile=0 Api=0 AllowDllImport=0 | ini common
  printf '%s\r\n' '[MCP.MetaEditor]' Enable=0 '[MCP.MetaTrader]' Enable=0 | ini assistant; }

python3 -m venv uzi-venv
Xvfb $DISPLAY -screen 0 1280x900x24 -nolisten tcp 2>/dev/null & x=$!; (set -e; uzi) & u=$!
trap 'wineserver -k || true; kill $x; wait' EXIT
mt5
wait $u
mkdir -p ~/.local/bin; ln -sf ~/project/mt5-tool/mt5 ~/project/gold-data/gold-data ~/.local/bin/
