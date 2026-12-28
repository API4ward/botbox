---
name: mt5
description: open a demo account, see prices, place orders and pending orders, delete them, see and close positions in MT5
---

The command `mt5` (it is `~/project/mt5-tool/mt5`) prints JSON. With `ok` `false` it was not done, and `error` says why. Work with MT5 only through this command.

| To do | Command |
|---|---|
| open a demo account, one to three minutes | `mt5 open-demo` |
| the current account and its balance | `mt5 account` |
| the gold price now | `mt5 quote XAUUSD` |
| the last 60 daily bars | `mt5 bars XAUUSD --count 60` |
| go short (sell) | `mt5 sell XAUUSD 0.01` |
| go long (buy) | `mt5 buy XAUUSD 0.01` |
| pending order to go short: sells only at this price | `mt5 sell XAUUSD 0.01 --at 3700` |
| pending order to go long: buys only at this price | `mt5 buy XAUUSD 0.01 --at 3500` |
| the pending orders, not filled yet | `mt5 orders` |
| delete a pending order | `mt5 cancel <ticket>` |
| the open positions | `mt5 positions` |
| close a position | `mt5 close <ticket>` |

- Run `mt5 account` first. Open an account only if there is none. `open-demo` fills in placeholders for the personal details; do not replace them with those of the owner. If the old account has expired and has no connection, and the owner wants a new one: `mt5 open-demo --new`. The old account and its positions are then no longer used.
- If a real email address, a text message or a code is asked for, stop and tell the owner. Do not get around it.
- The tool chooses the type from the current price: to sell above it is a sell limit, below it a sell stop. Without a price from the owner, ask for one.
- After an order, run `mt5 positions` once more; after placing or deleting a pending order, `mt5 orders`. Report from that.
- Give the command time, at least three minutes. If an order gives no answer, look at `mt5 positions` and `mt5 orders` before you try it again.
