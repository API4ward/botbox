---
name: gold
description: analyse the gold price of the last two months
---

1. Run `gold-data` (it is `~/project/gold-data/gold-data`, and can take a minute). It prints the daily bars of the last two months for XAUUSD (MT5) and Shanghai gold AU0 (Sina), the high, the low, the days with the biggest moves, and indicators calculated by UZI-Skill.
   - `xauusd` has an `error`: ask the owner to let Trader open a demo account first. This time use `shanghai`, and say that the unit is yuan per gram. Both have an `error`: stop and tell the owner.
2. Look at it with these methods. All are from UZI-Skill, in `~/project/UZI-Skill`:
   - Trend, momentum and volatility: the moving averages, stage, MACD, RSI, KDJ, volatility and maximum drawdown in `indicators_by_UZI-Skill`.
   - The eyes of three people: read `buffett.yaml`, `dalio.yaml` and `soros.yaml` in `skills/deep-analysis/personas/`.
3. UZI-Skill is for stocks and does not say that it supports gold. Do not run its `run.py` for gold, and do not use its scores, its jury or its DCF, which are only for companies. `buffett.yaml` says that commodities are outside his circle of competence. Say so: gold has no cash flow, so there is no intrinsic value to calculate.
4. Reasons for a move: if the owner did not ask for reasons, do not search the web. Write "the reasons were not checked", and tell the owner that they can ask for them next. Search only when asked; OpenCode then asks the owner for permission. Give only reasons with a public source that you have looked up, with its link and date.

Write in this order: the conclusion in two or three sentences; the source of the data and its first and last day; the course of the two months (beginning, high, low, end, each with date and price); what the indicators say; how each of the three would see it; the risks, and what would show that this view is wrong; at the end, which methods are from UZI-Skill, and that it does not support gold.
