---
name: prices
description: change the price of a fruit
---

Write the fruit as in `/prices`; `yuan` is the price in yuan per kg. The password is in the environment variable `SHOP_PASSWORD`. Do not write it out.

```
curl -s -G -X POST http://127.0.0.1:8900/prices -H "X-Password: $SHOP_PASSWORD" --data-urlencode "fruit=apple" --data-urlencode "yuan=7"
```
