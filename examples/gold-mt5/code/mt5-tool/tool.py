"""The command mt5. Every command prints JSON; with ok false, it was not done.
Only for demo accounts: buy, sell, close and cancel ask for the kind of account every time, and refuse if it is not a demo."""
# Runs with the Windows version of Python in Wine and talks to MT5 with MetaQuotes' own package MetaTrader5. For opening an account there is no interface, so window.py fills in MT5's window for it.
import argparse, datetime, json, os, sys, time
import MetaTrader5 as mt5

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # this kind of Python does not look there by itself
import window

TERMINAL = r"C:\Program Files\MetaTrader 5\terminal64.exe"
ACCOUNTS = os.path.join(os.path.dirname(TERMINAL), "Config", "accounts.dat")      # the accounts that MT5 remembers
ACCOUNT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "account.json")
FRAMES = {"M15": mt5.TIMEFRAME_M15, "H1": mt5.TIMEFRAME_H1, "H4": mt5.TIMEFRAME_H4, "D1": mt5.TIMEFRAME_D1, "W1": mt5.TIMEFRAME_W1}
SIDES = {mt5.POSITION_TYPE_BUY: "buy", mt5.POSITION_TYPE_SELL: "sell"}
PENDING = {mt5.ORDER_TYPE_BUY_LIMIT: "buy limit", mt5.ORDER_TYPE_SELL_LIMIT: "sell limit", mt5.ORDER_TYPE_BUY_STOP: "buy stop", mt5.ORDER_TYPE_SELL_STOP: "sell stop"}


def fail(text, **more):
    print(json.dumps({"ok": False, "error": text, **more}, ensure_ascii=False, indent=1))
    sys.exit(1)


def show(**data):
    print(json.dumps({"ok": True, **data}, ensure_ascii=False, indent=1))


def clock(seconds):      # MT5 gives the time of the trade server, not UTC and not local time
    return datetime.datetime.fromtimestamp(seconds, datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S")


def connect():
    if not window.main():
        fail("MT5 is not running. It may still be starting; try again in half a minute")
    window.later()
    if window.wizard():      # with this window open, MT5 does not answer programs
        fail("there is no account yet. First open a demo account with mt5 open-demo")
    if not mt5.initialize(TERMINAL, timeout=60000, portable=True):
        fail(f"no connection to MT5: {mt5.last_error()}. It may still be starting; try again in half a minute", open_windows=window.titles())


def account():
    """The current account. Without one it stops and says what to do."""
    for _ in range(20):      # after its start, MT5 needs some seconds to reach the server
        info = mt5.account_info()
        if info and info.login and mt5.terminal_info().connected:
            return info
        time.sleep(1)
    if info and info.login:
        fail(f"account {info.login} has no connection to the server {info.server}")
    fail("there is no account yet. First open a demo account with mt5 open-demo")


def only_demo():
    info = account()
    if info.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO:
        fail(f"account {info.login} ({info.server}) is not a demo account, so it may not trade")
    return info


def symbol(name):
    s = mt5.symbol_info(name)
    if not s:
        like = [x.name for x in mt5.symbols_get(f"*{name[:3]}*") or ()][:20]
        fail(f"this server has no symbol {name}", similar=like)
    if not s.visible:
        mt5.symbol_select(name, True)
    return s


def tick(s):
    """The last quote. A symbol that was just selected needs a moment."""
    for _ in range(20):
        t = mt5.symbol_info_tick(s.name)
        if t and t.time:
            return t
        time.sleep(0.5)
    fail(f"no quote for {s.name} yet; try again in a moment")


def cmd_status(_):
    if not window.main():
        fail("MT5 is not running")
    show(running=True, waiting_for_account=bool(window.wizard()))


def cmd_open_demo(a):
    if os.environ.get("MT5_LOGIN"):
        fail("there is an account in env.yaml, and MT5 uses that, so no new one is opened")
    if not window.main():
        fail("MT5 is not running. It may still be starting; try again in half a minute")
    if not window.wizard(wait=5):
        if not a.new:
            connect()
            i = mt5.account_info()
            mt5.shutdown()
            if i and i.login:
                fail(f"there is already an account {i.login} ({i.server}), so no new one is opened. If it has expired and has no connection: mt5 open-demo --new")
        window.quit()      # start.sh starts MT5 again. Without an account, it opens the window for a new one by itself
        while window.main():
            time.sleep(0.2)
        time.sleep(1)      # it still writes files when it ends
        if a.new and os.path.exists(ACCOUNTS):
            os.remove(ACCOUNTS)
        if not window.wizard(wait=90):
            fail("MT5 did not open the window for a new account; try again")
    try:
        new = window.open_demo()
    except window.Stopped as e:
        fail(str(e), window=e.texts)
    with open(ACCOUNT, "w", encoding="utf-8") as f:
        json.dump(new, f, indent=1)
    time.sleep(3)
    connect()
    i = only_demo()
    show(login=i.login, server=i.server, demo=True, currency=i.currency, leverage=i.leverage, balance=i.balance, password="in ~/project/mt5-tool/account.json; do not write it out")


def cmd_account(_):
    i = account()
    show(login=i.login, server=i.server, company=i.company, demo=i.trade_mode == mt5.ACCOUNT_TRADE_MODE_DEMO, currency=i.currency, leverage=i.leverage,
         balance=i.balance, equity=i.equity, margin=i.margin, profit=i.profit)


def cmd_quote(a):
    account()
    s = symbol(a.symbol)
    t = tick(s)
    show(symbol=s.name, description=s.description, bid=t.bid, ask=t.ask, server_time=clock(t.time), min_volume=s.volume_min, volume_step=s.volume_step, contract_size=s.trade_contract_size)


def cmd_bars(a):
    account()
    s = symbol(a.symbol)
    for _ in range(15):      # MT5 downloads them when they are first asked for
        bars = mt5.copy_rates_from_pos(s.name, FRAMES[a.frame], 0, a.count)
        if bars is not None and len(bars) >= min(a.count, 50):
            break
        time.sleep(1)
    if bars is None or not len(bars):
        fail(f"no prices of {s.name}: {mt5.last_error()}")
    show(symbol=s.name, frame=a.frame, server=mt5.account_info().server, source="MetaTrader 5",
         bars=[dict(date=clock(b["time"])[: 10 if a.frame in ("D1", "W1") else 16], open=float(b["open"]), high=float(b["high"]), low=float(b["low"]), close=float(b["close"]), tick_volume=int(b["tick_volume"])) for b in bars])


def position(p):
    return dict(ticket=p.ticket, symbol=p.symbol, side=SIDES[p.type], volume=p.volume, price_open=p.price_open, price_current=p.price_current, profit=p.profit, server_time=clock(p.time), comment=p.comment)


def cmd_positions(_):
    i = account()
    show(login=i.login, server=i.server, positions=[position(p) for p in mt5.positions_get() or ()])


def order(o):
    return dict(ticket=o.ticket, symbol=o.symbol, type=PENDING.get(o.type, o.type), volume=o.volume_current, price=o.price_open, price_current=o.price_current, state="placed" if o.state == mt5.ORDER_STATE_PLACED else o.state, server_time=clock(o.time_setup), comment=o.comment)


def cmd_orders(_):
    i = account()
    show(login=i.login, server=i.server, orders=[order(o) for o in mt5.orders_get() or ()])


def send(request, s):
    """Sends it to the server. It has succeeded only if MT5 says that it is done."""
    info = only_demo()
    filling = mt5.ORDER_FILLING_FOK if s.filling_mode & 1 else mt5.ORDER_FILLING_IOC if s.filling_mode & 2 else mt5.ORDER_FILLING_RETURN
    r = mt5.order_send({"action": mt5.TRADE_ACTION_DEAL, "symbol": s.name, "deviation": 50, "type_time": mt5.ORDER_TIME_GTC, "type_filling": filling, "comment": "botbox", **request})
    if r is None:
        fail(f"not sent: {mt5.last_error()}")
    if r.retcode != mt5.TRADE_RETCODE_DONE and not (r.retcode == mt5.TRADE_RETCODE_PLACED and request.get("action") == mt5.TRADE_ACTION_PENDING):
        hint = {mt5.TRADE_RETCODE_MARKET_CLOSED: "the market is closed and the server did not accept it; try again when it is open", mt5.TRADE_RETCODE_CLIENT_DISABLES_AT: "algo trading is off in MT5"}.get(r.retcode, "not done")
        fail(hint, retcode=r.retcode, comment=r.comment)
    return info, r


def cmd_order(a):
    only_demo()
    s = symbol(a.symbol)
    volume = a.volume or s.volume_min
    t = tick(s)
    sell = a.command == "sell"
    if a.at:
        return pend(s, volume, t, sell, a.at)
    info, r = send({"volume": volume, "type": mt5.ORDER_TYPE_SELL if sell else mt5.ORDER_TYPE_BUY, "price": t.bid if sell else t.ask}, s)
    for _ in range(10):
        p = [p for p in mt5.positions_get(symbol=s.name) or () if p.ticket == r.order or p.identifier == r.order]
        if p:
            return show(login=info.login, server=info.server, order=r.order, deal=r.deal, position=position(p[0]))
        time.sleep(0.5)
    fail("MT5 says that it is filled, but there is no such position; check with mt5 positions", order=r.order, deal=r.deal)


def pend(s, volume, t, sell, price):
    """The price decides the kind of a pending order: better than the current price is limit, worse is stop."""
    if sell:
        kind = mt5.ORDER_TYPE_SELL_LIMIT if price > t.bid else mt5.ORDER_TYPE_SELL_STOP
    else:
        kind = mt5.ORDER_TYPE_BUY_LIMIT if price < t.ask else mt5.ORDER_TYPE_BUY_STOP
    info, r = send({"action": mt5.TRADE_ACTION_PENDING, "volume": volume, "type": kind, "price": round(price, s.digits), "type_filling": mt5.ORDER_FILLING_RETURN}, s)
    for _ in range(10):
        o = mt5.orders_get(ticket=r.order)
        if o:
            return show(login=info.login, server=info.server, retcode=r.retcode, order=order(o[0]))
        time.sleep(0.5)
    fail("MT5 says that it is placed, but there is no such order; check with mt5 orders", order=r.order, retcode=r.retcode)


def cmd_cancel(a):
    account()
    o = (mt5.orders_get(ticket=a.ticket) or (None,))[0]
    if not o:
        fail(f"there is no pending order {a.ticket}")
    info, r = send({"action": mt5.TRADE_ACTION_REMOVE, "order": o.ticket}, symbol(o.symbol))
    for _ in range(10):
        if not mt5.orders_get(ticket=o.ticket):
            return show(login=info.login, cancelled=o.ticket, retcode=r.retcode)
        time.sleep(0.5)
    fail("MT5 says that it is deleted, but it is still there; check with mt5 orders", order=o.ticket, retcode=r.retcode)


def cmd_close(a):
    account()
    p = (mt5.positions_get(ticket=a.ticket) or (None,))[0]
    if not p:
        fail(f"there is no position {a.ticket}")
    s = symbol(p.symbol)
    t = tick(s)
    short = p.type == mt5.POSITION_TYPE_SELL
    info, r = send({"position": p.ticket, "volume": p.volume, "type": mt5.ORDER_TYPE_BUY if short else mt5.ORDER_TYPE_SELL, "price": t.ask if short else t.bid}, s)
    show(login=info.login, closed=p.ticket, price=r.price, deal=r.deal)


parser = argparse.ArgumentParser(prog="mt5", description=__doc__)
sub = parser.add_subparsers(dest="command", required=True, metavar="<command>")
sub.add_parser("status", help="is MT5 running?").set_defaults(run=cmd_status)
c = sub.add_parser("open-demo", help="open a demo account, with placeholders for the personal details"); c.add_argument("--new", action="store_true", help="also if there is one; the old one is forgotten"); c.set_defaults(run=cmd_open_demo)
sub.add_parser("account", help="the current account: is it a demo, balance, equity").set_defaults(run=cmd_account)
c = sub.add_parser("quote", help="the current bid and ask"); c.add_argument("symbol", nargs="?", default="XAUUSD"); c.set_defaults(run=cmd_quote)
c = sub.add_parser("bars", help="past prices, daily if not said otherwise"); c.add_argument("symbol", nargs="?", default="XAUUSD"); c.add_argument("--frame", choices=FRAMES, default="D1"); c.add_argument("--count", type=int, default=60, help="how many of the last bars"); c.set_defaults(run=cmd_bars)
for name, text in (("buy", "buy at the market price, a long position"), ("sell", "sell at the market price, a short position")):
    c = sub.add_parser(name, help=text); c.add_argument("symbol", nargs="?", default="XAUUSD"); c.add_argument("volume", nargs="?", type=float, help="lots; without it, the smallest possible"); c.add_argument("--at", type=float, metavar="PRICE", help="price of a pending order; without it, the order is filled at the market price"); c.set_defaults(run=cmd_order)
sub.add_parser("positions", help="the open positions").set_defaults(run=cmd_positions)
sub.add_parser("orders", help="the pending orders, not filled yet").set_defaults(run=cmd_orders)
c = sub.add_parser("cancel", help="delete a pending order"); c.add_argument("ticket", type=int); c.set_defaults(run=cmd_cancel)
c = sub.add_parser("close", help="close a position"); c.add_argument("ticket", type=int); c.set_defaults(run=cmd_close)

if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    a = parser.parse_args()
    if a.run not in (cmd_status, cmd_open_demo):
        connect()
    a.run(a)
