---
name: mt5
description: 用 MT5 开模拟账号、看行情、下单、挂单、撤单、看持仓、平仓
---

命令 `mt5`（就是 `~/project/mt5-tool/mt5`）输出 JSON。`ok` 是 `false` 就是没有做成，`error` 说原因。只用这个命令操作 MT5。

| 要做的 | 命令 |
|---|---|
| 开模拟账号，要一到三分钟 | `mt5 open-demo` |
| 现在的账号、余额 | `mt5 account` |
| 黄金现在的价格 | `mt5 quote XAUUSD` |
| 最近 60 天的日线 | `mt5 bars XAUUSD --count 60` |
| 做空，也就是下空单（卖出） | `mt5 sell XAUUSD 0.01` |
| 做多（买入） | `mt5 buy XAUUSD 0.01` |
| 挂空单：到了这个价才卖出 | `mt5 sell XAUUSD 0.01 --at 3700` |
| 挂多单：到了这个价才买入 | `mt5 buy XAUUSD 0.01 --at 3500` |
| 还没成交的挂单 | `mt5 orders` |
| 撤掉挂单 | `mt5 cancel <订单号>` |
| 现在的持仓 | `mt5 positions` |
| 平仓 | `mt5 close <持仓编号>` |

- 先运行 `mt5 account`。没有账号才开一个。`open-demo` 用占位的个人信息填表，不要换成主人的。旧账号过期、连不上，主人又要新的时，用 `mt5 open-demo --new`；旧账号和它的持仓就不再用了。
- 开户时如果要求真实的邮箱、短信或验证码，停下来告诉主人，不要绕过。
- 挂单的种类由工具按现在的价格决定：空单挂在上面是 sell limit，挂在下面是 sell stop。主人没说价格，就先问。
- 下单后再运行一次 `mt5 positions`，挂单、撤单后再运行一次 `mt5 orders`，照它报告。
- 命令给足时间，至少三分钟。下单的命令没有回答时，先看 `mt5 positions` 和 `mt5 orders`，不要马上再下一次。
