---
name: prices
description: 改水果的价格
---

水果名用英文，和 `/prices` 里的一样；`yuan` 是每公斤多少元。密码在环境变量 `SHOP_PASSWORD` 里，不要把它写出来。

```
curl -s -G -X POST http://127.0.0.1:8900/prices -H "X-Password: $SHOP_PASSWORD" --data-urlencode "fruit=apple" --data-urlencode "yuan=7"
```
