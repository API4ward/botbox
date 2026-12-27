#!/bin/bash
# Runs at import until it has succeeded once: makes the database shop.db from prices.csv (fruit, yuan per kg). After a failure it starts again, so it first removes what is half done.
set -euo pipefail
cd shop-api; rm -f shop.db      # scripts start in ~/project, where code/shop-api is shop-api
sqlite3 shop.db 'CREATE TABLE prices (fruit TEXT PRIMARY KEY, yuan REAL)' '.import --csv prices.csv prices'
