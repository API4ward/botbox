"""黄金行情，给巴菲特用。输出 JSON：
- xauusd：伦敦金，美元/盎司，日线来自 MT5（要先有登录的账号）；指标由 UZI-Skill 自己的 compute_indicators() 算，它本来用于个股，只看价格和成交量，所以日线也能用。
- shanghai：沪金期货主力合约 AU0，元/克，来自新浪，经过 UZI-Skill 也在用的 akshare；不需要账号。
哪一边取不到，那一边就只有 error，没有数字。"""
import argparse, datetime, json, os, subprocess, sys

HOME = os.path.expanduser("~/project")
sys.path.insert(0, HOME + "/UZI-Skill/skills/deep-analysis/scripts")
os.chdir("/tmp")      # UZI-Skill 会在当前文件夹里建缓存
from fetch_kline import STAGE_LABEL, _extract_for_viz, compute_indicators      # UZI-Skill


def two_months_ago():
    d = datetime.date.today()
    y, m = (d.year, d.month - 2) if d.month > 2 else (d.year - 1, d.month + 10)
    while True:
        try:
            return d.replace(year=y, month=m)
        except ValueError:      # 例如 2 月 30 日
            d -= datetime.timedelta(1)


def summary(days, start):
    """最近两个月：起止、涨跌、最高、最低、涨跌最大的日子，和每天的价格。都直接来自日线。"""
    before = [d for d in days if d["date"] < start][-1:]
    part = [d for d in days if d["date"] >= start]
    moves = []
    for a, b in zip(before + part, part if before else part[1:]):
        moves.append({"date": b["date"], "close": b["close"], "change_pct": round((b["close"] / a["close"] - 1) * 100, 2)})
    top, low = max(part, key=lambda d: d["high"]), min(part, key=lambda d: d["low"])
    return {"from": part[0]["date"], "to": part[-1]["date"], "days": len(part), "first_close": part[0]["close"], "last_close": part[-1]["close"],
            "change_pct": round((part[-1]["close"] / part[0]["close"] - 1) * 100, 2), "high": [top["high"], top["date"]], "low": [low["low"], low["date"]],
            "best_days": sorted(moves, key=lambda m: -m["change_pct"])[:3], "worst_days": sorted(moves, key=lambda m: m["change_pct"])[:3],
            "daily": ["date open high low close"] + [f'{d["date"]} {d["open"]:g} {d["high"]:g} {d["low"]:g} {d["close"]:g}' for d in part]}


def indicators(days):
    rows = [{"日期": d["date"], "开盘": d["open"], "最高": d["high"], "最低": d["low"], "收盘": d["close"], "成交量": d["volume"]} for d in days]
    r = compute_indicators(rows)
    r["stage"] = STAGE_LABEL[r["stage"]]
    if len(rows) < 250:      # 不到一年时，UZI-Skill 把这一项写成 0
        del r["pct_from_year_high"]
    return {**{k: round(v, 2) if isinstance(v, float) else v for k, v in r.items()}, **_extract_for_viz(rows)["kline_stats"], "bars_used": len(rows)}


def xauusd(start):
    r = subprocess.run([HOME + "/mt5-tool/mt5", "bars", "XAUUSD", "--count", "320"], capture_output=True, text=True, timeout=180)
    try:
        r = json.loads(r.stdout)
    except ValueError:
        r = {"ok": False, "error": "mt5 没有回答"}
    if not r["ok"]:
        return {"error": r["error"]}
    days = [{**b, "volume": b["tick_volume"]} for b in r["bars"] if b["tick_volume"] > 1]      # 只有一次报价的是假日，不算交易日
    return {"unit": "美元/盎司", "source": f'MetaTrader 5，服务器 {r["server"]}，XAUUSD 日线，日期按服务器时间', "note": "成交量是报价次数，不是真的成交量，所以 obv 和 vol_5_vs_20 只作参考；ytd_return 是最近 252 个交易日的涨跌，不是今年以来；year_high 和 year_low 按收盘价算",
            "two_months": summary(days, start), "indicators_by_UZI-Skill": indicators(days)}


def shanghai(start):
    try:
        import akshare
        t = akshare.futures_main_sina(symbol="AU0")
        days = [dict(date=str(d)[:10], open=float(o), high=float(h), low=float(l), close=float(c), volume=float(v)) for d, o, h, l, c, v in t[["日期", "开盘价", "最高价", "最低价", "收盘价", "成交量"]].tail(320).values]
        return {"unit": "元/克", "source": "上海期货交易所黄金主力连续 AU0，新浪财经，经 akshare", "two_months": summary(days, start), "indicators_by_UZI-Skill": indicators(days)}
    except Exception as e:
        return {"error": f"没有取到：{type(e).__name__}"}


p = argparse.ArgumentParser(prog="gold-data", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
p.add_argument("--test", action="store_true", help="只试 UZI-Skill 能不能算指标，不取行情")
if p.parse_args().test:
    r = indicators([dict(date=f"d{i}", open=i, high=i + 1, low=i - 1, close=i, volume=1) for i in range(100, 400)])
    sys.exit(0 if r["ma5"] == 397 and r["ma_bull_alignment"] else 1)
start = str(two_months_ago())
print(json.dumps({"today": str(datetime.date.today()), "xauusd": xauusd(start), "shanghai": shanghai(start)}, ensure_ascii=False, indent=1))
