---
name: gold
description: 分析黄金最近两个月的行情
---

1. 运行 `gold-data`（就是 `~/project/gold-data/gold-data`，可能要一分钟）。它输出 XAUUSD（MT5）和沪金 AU0（新浪）最近两个月的日线、最高最低、涨跌最大的日子，和 UZI-Skill 算的指标。
   - `xauusd` 里是 `error`：请主人先让交易员开一个模拟账号，这次用 `shanghai` 分析，并写明单位是元/克。两边都是 `error`：停下来，告诉主人。
2. 用这些方法看，它们都来自 UZI-Skill，在 `~/project/UZI-Skill`：
   - 趋势、动能、波动：`indicators_by_UZI-Skill` 里的均线、stage、MACD、RSI、KDJ、波动率、最大回撤。
   - 三个人的眼光：读 `skills/deep-analysis/personas/` 里的 `buffett.yaml`、`dalio.yaml` 和 `soros.yaml`。
3. UZI-Skill 是分析个股的，没有写支持黄金。不要运行它的 `run.py` 分析黄金，也不要用它的打分、评委投票、DCF 这些只适用于公司的方法。`buffett.yaml` 里写着商品在能力圈外，照实说：黄金不产生现金流，所以没有内在价值可算。
4. 涨跌的原因：主人没有问原因，就不要上网搜索，写“原因没有核实”，并告诉主人可以接着问原因。问了才搜索，这时 OpenCode 会请主人允许；只写查到了公开来源的原因，附上链接和日期。

回答依次写：结论（两三句）；数据来源和起止日期；两个月怎么走的（起点、最高、最低、终点，各带日期和价格）；指标说明什么；三个人各会怎么看；风险，和什么情况说明看错了；最后写明哪些方法来自 UZI-Skill，它不支持黄金。
