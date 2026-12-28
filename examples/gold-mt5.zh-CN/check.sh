#!/bin/bash
# 导入时和 ./box check 时运行，退出码 0 表示能用。MT5 刚启动，要等一会儿。这时可以还没有账号，那由交易员来开。
set -euo pipefail
for i in $(seq 30); do ! mt5-tool/mt5 status || break; [ $i -lt 30 ] || exit 1; sleep 2; done
gold-data/gold-data --test
