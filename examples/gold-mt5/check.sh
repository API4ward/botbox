#!/bin/bash
# Runs at import and with ./box check; exit code 0 means that it works. MT5 has just started, so wait a little. There may be no account yet; the trader opens one.
set -euo pipefail
for i in $(seq 30); do ! mt5-tool/mt5 status || break; [ $i -lt 30 ] || exit 1; sleep 2; done
gold-data/gold-data --test
