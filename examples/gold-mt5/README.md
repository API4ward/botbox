# gold-mt5: gold analysis and demo trading with MT5

English | [简体中文](../gold-mt5.zh-CN/README.md)

Two bots: `buffett` analyses the gold price with real data, and `trader` trades on a demo account of MetaTrader 5 (MT5). The example shows how a Windows program and somebody else's skill go into a package. How a package is made is in [fruit-shop](../fruit-shop/README.md); this page is only about what is different here.

**It uses only demo accounts, with virtual money.** It is an example, not investment advice.

[Import](#1-import) · [Try it](#2-try-it) · [How it is made](#3-how-it-is-made) · [Gold data and UZI-Skill](#4-gold-data-and-uzi-skill) · [Limits](#limits) · [What was tried](#what-was-tried)

## 1. Import

You need [botbox](../../README.md#quick-start), a login for OpenCode **Go** (`./box login opencode A`), and a computer with an **Intel or AMD processor**.

```
./box import examples/gold-mt5
```

There are no values to fill in. It downloads Wine, MT5 and UZI-Skill from their own sites, which takes about half an hour the first time if the image of botbox is there already, half of it for an image with Wine. After that, an import takes about a quarter of an hour. Both depend on your network. At the end you should see:

```
ok      values: MT5_LOGIN, MT5_PASSWORD, MT5_SERVER
ok      bot Buffett, model: opencode-go/deepseek-v4.1-flash
ok      bot Trader, model: opencode-go/deepseek-v4.1-flash
ok      init.sh
ok      start.sh
ok      check.sh
gold-mt5 is ready to use: everything was checked
```

If your login is for OpenCode Zen and that has no such model, the bots get the default model. `./box check` says so, and you choose another one in Orca.

If you have a demo account already, fill in the three values of [env.example.yaml](env.example.yaml), and MT5 logs in with it when it starts.

## 2. Try it

Open the link that the import printed, and say in this order:

1. To **Trader**: "Open a demo account." It fills in MT5's window for that and reports the account, in one to three minutes.
2. To **Buffett**: "Analyse the gold price of the last 2 months." It gets the prices first, then writes. It does not give reasons for the moves; ask for them next if you want them, and OpenCode asks you in the chat to allow a web search.
3. To **Trader**: "Go short on gold with the smallest number of lots." It reports the ticket and the opening price. Later you can say: "Close it."
4. Or with a pending order, to **Trader**: "Place an order to sell gold at 3700, with the smallest number of lots." It is filled only when the price gets there, so take one that is not far from the current price. It reports the ticket. Later you can say: "Delete that order."

The account comes first because MT5 gives prices only after a login. Without an account, Buffett takes Shanghai gold futures instead, and says that the unit is yuan per gram.

The gold market is closed at weekends and on holidays. Then the server accepts neither market orders nor pending orders, with the return code 10018; say it again when it is open.

## 3. How it is made

| File | What it does |
|---|---|
| `Dockerfile` | the system software: Wine with Mono and Gecko. With another kind of processor it stops here |
| `init.sh` | once: installs WebView2, MT5, the Python in Wine, and UZI-Skill |
| `start.sh` | at every start: runs MT5 on a screen that nobody sees, and starts it again if it ends |
| `check.sh` | does MT5 run? Can UZI-Skill calculate indicators? |
| `code/mt5-tool/` | the command `mt5` |
| `code/gold-data/` | the command `gold-data`, for Buffett |
| `bots/` | `SOUL.md` and `skills/` of the two bots |

**MT5 is a Windows program.** In the container, Wine runs it, and Xvfb gives it a screen that nobody looks at. It is installed as in MetaQuotes' own article [MetaTrader 5 on Linux](https://www.mql5.com/en/articles/625) and its script `mt5linux.sh`: the newest staging version of WineHQ with the recommended packages, Mono and Gecko, Windows 11, WebView2, and all of it in `~/.mt5`. The script itself needs `sudo` and somebody who clicks, and system software and MT5 belong in two places here, `Dockerfile` and `init.sh`. So this package follows it instead of running it. Only this is different:

- No `apt upgrade`: updates of the system belong to the image of botbox, and come with `./box up`.
- Packages come from a mirror first, and else from the original site, checked with WineHQ's own key and checksums.
- Mono and Gecko are put in place beforehand, and MT5's installer gets `/auto`, because nobody can click.
- No reboot: a container has no system of its own to reboot, and `start.sh` starts MT5 right away.
- Wine's sound is off: a container has no sound card.

**The command `mt5`** talks to MT5 with MetaQuotes' own Python package `MetaTrader5`. That exists only for Windows, so it runs in Wine too.

| Command | What it does |
|---|---|
| `mt5 open-demo` | opens a demo account |
| `mt5 account` | the account, its balance, and whether it is a demo |
| `mt5 quote XAUUSD`, `mt5 bars XAUUSD --count 60` | the price now, daily bars |
| `mt5 sell XAUUSD 0.01`, `mt5 buy XAUUSD 0.01` | go short, go long; without a number of lots, the smallest possible |
| `mt5 sell XAUUSD 0.01 --at 3700` | pending order to go short; `buy` to go long. A better price than the current one makes it a limit, a worse one a stop |
| `mt5 orders`, `mt5 cancel <ticket>` | pending orders that are not filled yet, delete one |
| `mt5 positions`, `mt5 close <ticket>` | open positions, close one |

- **It looks at the account before every order.** It asks MT5 what kind of account this is, and refuses if it is not a demo.
- **It is a success only when it is done.** It says `ok` only if the server has accepted it and the position is there, or for a pending order, if that is in the list of orders.
- **There is no interface for opening an account,** so it fills in MT5's own window for that, with the server `MetaQuotes-Demo`. It ticks for you that you agree with [MetaQuotes' terms](https://www.metaquotes.net/). The details are placeholders: Demo User, 2000-01-01, demo@example.com, +1 202-555-0100. If the window asks for something else, such as a code, it stops and reports the text in the window.
- The password of a new account is in `~/project/mt5-tool/account.json` in the project. MT5 remembers it too, so the account is still there after a restart.

## 4. Gold data and UZI-Skill

[UZI-Skill](https://github.com/wbh604/UZI-Skill) (MIT License, by FloatFu-true) analyses **single stocks** of mainland China, Hong Kong and the US. **It does not support gold.** It stays at commit `a0255ad` here, and its `LICENSE` is in `~/project/UZI-Skill`.

| | Where it comes from |
|---|---|
| daily bars of XAUUSD, US dollars per ounce | MT5, server MetaQuotes-Demo |
| daily bars of Shanghai gold futures AU0, yuan per gram, to compare | Sina Finance, by way of akshare |
| moving averages, MACD, RSI, KDJ, stage, volatility, maximum drawdown | **UZI-Skill**, `compute_indicators()` and `_extract_for_viz()`. They look only at daily bars, so they work for gold |
| the eyes of Buffett, Dalio and Soros | **UZI-Skill**, `personas/*.yaml` |
| beginning, end, high, low and biggest moves of the two months | [`gold.py`](code/gold-data/gold.py) of this example, counted from the daily bars |
| the conclusion and the words | the model |

Its jury with scores, DCF valuation, lists of big traders and HTML report need data of a company and are not used for gold. All of UZI-Skill is installed, so Buffett can also analyse a stock, for example "Analyse AAPL"; that was not tried.

## Limits

- **It does not work on a Mac with Apple silicon.** botbox uses Linux for ARM there, but MT5 and this Wine need x86_64. The import stops while it builds the image, says why, and leaves nothing behind. A Mac with an Intel processor was not tried.
- **It is not a lock.** Only the command `mt5` checks for a demo account. The bots have a terminal and could get around it. So do not log in to a real account in this project.
- **Demo accounts expire.** MetaQuotes deletes one that was not used for a long time. Then say to Trader: "The old account has expired, open a new one." The positions of the old one do not come along.
- **Not every version is fixed.** UZI-Skill is; Wine is the newest staging version when the image is built, as the official article recommends; MT5 is always the newest, and it updates itself. If its window for a new account changes, `mt5 open-demo` may have to change too.
- **The prices are those of MetaQuotes' demo server.** Other platforms differ a little, and single highs and lows can be wrong. Dates are in server time, not local time. Volume is the number of quotes.
- **It needs room.** The image has 9.1 GB, of which 5.3 GB are the botbox image that all projects share. The files of the project take about 5 GB, and it uses about 2.7 GB of memory without an account. After a login MT5 starts WebView2, which makes it an estimated 3–5 GB. Better have 20 GB free.
- MT5, Wine and UZI-Skill have their own licenses and are not in this repository. By installing MT5 you accept its license.

## What was tried

On an x86_64 computer with Docker on Linux, with the real model `deepseek-v4.1-flash`:

| Tried | Result |
|---|---|
| import from nothing, the English and the Chinese package | `check.sh` passes, both bots are there, with the right model |
| Trader opens a demo account (Chinese package) | works; it did so itself with `mt5 open-demo`, and nobody asked for a check by email or SMS |
| Buffett analyses two months of gold (Chinese package) | works; prices and dates are those of the tool's output, and seven days of Shanghai gold were compared with Sina |
| restart of the project | the account is still there |
| going short while the market is closed | it says that the market is closed and nothing was filled |
| a pending order to go short (sell limit) while the market is closed | it says that the server did not accept it, with the return code 10018 |
| the same order (0.01 lots) while the market is open | works; ticket, price and lots are those of the order in MT5 |
| deleting that order | works; MT5 has no pending order any more |

Both packages were imported with the present way of installing, and then all four bots answered a short message. The rest, from the demo account on, was tried with an earlier way: the same version of Wine, but without its 32-bit part, Mono, Gecko and WebView2. With the present way, opening a demo account and getting prices were tried separately with the commands, and worked too.

Not tried: **a real fill and closing it**, asking for the reasons, analysing a stock, OpenCode Zen, a Mac.
