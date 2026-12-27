#!/bin/bash
# 导入时和 ./box check 时运行，退出码 0 表示能用。这里看服务能不能说出苹果（apple）的价格；它刚启动，要等几秒。
# Runs at import and with ./box check; exit code 0 means that it works. Here: does the service know the price of apples? It has just started, so wait a few seconds.
set -euo pipefail
curl -fsS --retry 20 --retry-delay 1 --retry-connrefused http://127.0.0.1:8900/prices | grep apple
