#!/bin/bash
# 导入时运行，成功一次为止：把 prices.csv（水果，每公斤多少元）做成资料库 shop.db。失败后会从头再运行，所以先删掉做了一半的。
# Runs at import until it has succeeded once: makes the database shop.db from prices.csv (fruit, yuan per kg). After a failure it starts again, so it first removes what is half done.
set -euo pipefail
cd shop-api; rm -f shop.db      # 脚本都从 ~/project 开始，code/shop-api 在那里叫 shop-api / scripts start in ~/project, where code/shop-api is shop-api
sqlite3 shop.db 'CREATE TABLE prices (fruit TEXT PRIMARY KEY, yuan REAL)' '.import --csv prices.csv prices'
