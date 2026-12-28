"""Gold prices for Buffett, as JSON:
- xauusd: spot gold, dollars per ounce, daily bars from MT5, which needs an account. The indicators are from UZI-Skill's own compute_indicators(). It is made for stocks, but looks only at price and volume, so these bars work too.
- shanghai: Shanghai gold futures, main contract AU0, yuan per gram, from Sina, by way of akshare, which UZI-Skill uses too. Needs no account.
A side that cannot be fetched has only error, and no numbers."""
import argparse, datetime, json, os, subprocess, sys

HOME = os.path.expanduser("~/project")
sys.path.insert(0, HOME + "/UZI-Skill/skills/deep-analysis/scripts")
os.chdir("/tmp")      # UZI-Skill makes a cache in the current folder
from fetch_kline import _extract_for_viz, compute_indicators      # UZI-Skill; it names the columns in Chinese: date, open, high, low, close, volume


def two_months_ago():
    d = datetime.date.today()
    y, m = (d.year, d.month - 2) if d.month > 2 else (d.year - 1, d.month + 10)
    while True:
        try:
            return d.replace(year=y, month=m)
        except ValueError:      # such as 30 February
            d -= datetime.timedelta(1)


def summary(days, start):
    """The last two months: beginning, end, change, high, low, the days with the biggest moves, and the prices of each day. All directly from the daily bars."""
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
    r["stage"] = ["unknown", "Stage 1, bottom", "Stage 2, rising", "Stage 3, top", "Stage 4, falling"][r["stage"]]
    if len(rows) < 250:      # with less than a year, UZI-Skill gives 0 here
        del r["pct_from_year_high"]
    return {**{k: round(v, 2) if isinstance(v, float) else v for k, v in r.items()}, **_extract_for_viz(rows)["kline_stats"], "bars_used": len(rows)}


def xauusd(start):
    r = subprocess.run([HOME + "/mt5-tool/mt5", "bars", "XAUUSD", "--count", "320"], capture_output=True, text=True, timeout=180)
    try:
        r = json.loads(r.stdout)
    except ValueError:
        r = {"ok": False, "error": "mt5 gave no answer"}
    if not r["ok"]:
        return {"error": r["error"]}
    days = [{**b, "volume": b["tick_volume"]} for b in r["bars"] if b["tick_volume"] > 1]      # one quote only: a holiday, not a trading day
    return {"unit": "US dollars per ounce", "source": f'MetaTrader 5, server {r["server"]}, daily bars of XAUUSD, dates in server time', "note": "volume is the number of quotes, not a real volume, so obv and vol_5_vs_20 say little; ytd_return is the change in the last 252 trading days, not since January; year_high and year_low are closing prices",
            "two_months": summary(days, start), "indicators_by_UZI-Skill": indicators(days)}


def shanghai(start):
    try:
        import akshare
        t = akshare.futures_main_sina(symbol="AU0")
        days = [dict(date=str(d)[:10], open=float(o), high=float(h), low=float(l), close=float(c), volume=float(v)) for d, o, h, l, c, v in t[["日期", "开盘价", "最高价", "最低价", "收盘价", "成交量"]].tail(320).values]
        return {"unit": "yuan per gram", "source": "Shanghai Futures Exchange, gold main contract AU0, Sina Finance by way of akshare", "two_months": summary(days, start), "indicators_by_UZI-Skill": indicators(days)}
    except Exception as e:
        return {"error": f"could not be fetched: {type(e).__name__}"}


p = argparse.ArgumentParser(prog="gold-data", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
p.add_argument("--test", action="store_true", help="only try whether UZI-Skill can calculate, without fetching prices")
if p.parse_args().test:
    r = indicators([dict(date=f"d{i}", open=i, high=i + 1, low=i - 1, close=i, volume=1) for i in range(100, 400)])
    sys.exit(0 if r["ma5"] == 397 and r["ma_bull_alignment"] else 1)
start = str(two_months_ago())
print(json.dumps({"today": str(datetime.date.today()), "xauusd": xauusd(start), "shanghai": shanghai(start)}, ensure_ascii=False, indent=1))
