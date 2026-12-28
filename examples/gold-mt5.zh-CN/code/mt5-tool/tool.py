"""命令行工具 mt5。每个命令输出一段 JSON，ok 是 false 就是没有做成。
只做模拟账号：buy、sell、close、cancel 每次都先查账号类型，不是模拟账号就拒绝。"""
# 在 Wine 里的 Windows 版 Python 中运行，用 MetaQuotes 官方的 MetaTrader5 包和 MT5 说话；开户没有接口，由 window.py 填 MT5 的开户窗口。
import argparse, datetime, json, os, sys, time
import MetaTrader5 as mt5

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))      # 这种 Python 自己不找这个文件夹
import window

TERMINAL = r"C:\Program Files\MetaTrader 5\terminal64.exe"
ACCOUNTS = os.path.join(os.path.dirname(TERMINAL), "Config", "accounts.dat")      # MT5 记住的账号
ACCOUNT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "account.json")
FRAMES = {"M15": mt5.TIMEFRAME_M15, "H1": mt5.TIMEFRAME_H1, "H4": mt5.TIMEFRAME_H4, "D1": mt5.TIMEFRAME_D1, "W1": mt5.TIMEFRAME_W1}
SIDES = {mt5.POSITION_TYPE_BUY: "buy", mt5.POSITION_TYPE_SELL: "sell"}
PENDING = {mt5.ORDER_TYPE_BUY_LIMIT: "buy limit", mt5.ORDER_TYPE_SELL_LIMIT: "sell limit", mt5.ORDER_TYPE_BUY_STOP: "buy stop", mt5.ORDER_TYPE_SELL_STOP: "sell stop"}


def fail(text, **more):
    print(json.dumps({"ok": False, "error": text, **more}, ensure_ascii=False, indent=1))
    sys.exit(1)


def show(**data):
    print(json.dumps({"ok": True, **data}, ensure_ascii=False, indent=1))


def clock(seconds):      # MT5 给的是交易服务器的时间，不是 UTC，也不是本地时间
    return datetime.datetime.fromtimestamp(seconds, datetime.timezone.utc).strftime("%Y-%m-%d %H:%M:%S")


def connect():
    if not window.main():
        fail("MT5 没有运行。它可能还在启动，等半分钟再试")
    window.later()
    if window.wizard():      # 这个窗口开着时，MT5 不回答接口
        fail("还没有登录账号。先运行 mt5 open-demo 开一个模拟账号")
    if not mt5.initialize(TERMINAL, timeout=60000, portable=True):
        fail(f"连不上 MT5：{mt5.last_error()}。它可能还在启动，等半分钟再试", open_windows=window.titles())


def account():
    """现在登录的账号。没有就停下来，说明该做什么。"""
    for _ in range(20):      # 刚启动的 MT5 要几秒才连上服务器
        info = mt5.account_info()
        if info and info.login and mt5.terminal_info().connected:
            return info
        time.sleep(1)
    if info and info.login:
        fail(f"账号 {info.login} 没有连上服务器 {info.server}")
    fail("还没有登录账号。先运行 mt5 open-demo 开一个模拟账号")


def only_demo():
    info = account()
    if info.trade_mode != mt5.ACCOUNT_TRADE_MODE_DEMO:
        fail(f"账号 {info.login}（{info.server}）不是模拟账号，拒绝交易")
    return info


def symbol(name):
    s = mt5.symbol_info(name)
    if not s:
        like = [x.name for x in mt5.symbols_get(f"*{name[:3]}*") or ()][:20]
        fail(f"这个服务器没有品种 {name}", similar=like)
    if not s.visible:
        mt5.symbol_select(name, True)
    return s


def tick(s):
    """最近的报价。刚选中的品种要等一会儿才有。"""
    for _ in range(20):
        t = mt5.symbol_info_tick(s.name)
        if t and t.time:
            return t
        time.sleep(0.5)
    fail(f"还没有收到 {s.name} 的报价，等一会儿再试")


def cmd_status(_):
    if not window.main():
        fail("MT5 没有运行")
    show(running=True, waiting_for_account=bool(window.wizard()))


def cmd_open_demo(a):
    if os.environ.get("MT5_LOGIN"):
        fail("env.yaml 里填了账号，MT5 用的是它，所以不开新的")
    if not window.main():
        fail("MT5 没有运行。它可能还在启动，等半分钟再试")
    if not window.wizard(wait=5):
        if not a.new:
            connect()
            i = mt5.account_info()
            mt5.shutdown()
            if i and i.login:
                fail(f"已经有账号 {i.login}（{i.server}），不再开新的。它过期了、连不上时，用 mt5 open-demo --new")
        window.quit()      # start.sh 会重新启动 MT5。没有账号时，它一启动就打开开户窗口
        while window.main():
            time.sleep(0.2)
        time.sleep(1)      # 它退出时还要写文件
        if a.new and os.path.exists(ACCOUNTS):
            os.remove(ACCOUNTS)
        if not window.wizard(wait=90):
            fail("MT5 没有打开开户窗口，再试一次")
    try:
        new = window.open_demo()
    except window.Stopped as e:
        fail(str(e), window=e.texts)
    with open(ACCOUNT, "w", encoding="utf-8") as f:
        json.dump(new, f, indent=1)
    time.sleep(3)
    connect()
    i = only_demo()
    show(login=i.login, server=i.server, demo=True, currency=i.currency, leverage=i.leverage, balance=i.balance, password="在 ~/project/mt5-tool/account.json，不要写出来")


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
    for _ in range(15):      # 第一次要，MT5 才从服务器下载
        bars = mt5.copy_rates_from_pos(s.name, FRAMES[a.frame], 0, a.count)
        if bars is not None and len(bars) >= min(a.count, 50):
            break
        time.sleep(1)
    if bars is None or not len(bars):
        fail(f"没有取到 {s.name} 的行情：{mt5.last_error()}")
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
    """发给服务器。只有 MT5 说做成了，才算成功。"""
    info = only_demo()
    filling = mt5.ORDER_FILLING_FOK if s.filling_mode & 1 else mt5.ORDER_FILLING_IOC if s.filling_mode & 2 else mt5.ORDER_FILLING_RETURN
    r = mt5.order_send({"action": mt5.TRADE_ACTION_DEAL, "symbol": s.name, "deviation": 50, "type_time": mt5.ORDER_TIME_GTC, "type_filling": filling, "comment": "botbox", **request})
    if r is None:
        fail(f"没有发出：{mt5.last_error()}")
    if r.retcode != mt5.TRADE_RETCODE_DONE and not (r.retcode == mt5.TRADE_RETCODE_PLACED and request.get("action") == mt5.TRADE_ACTION_PENDING):
        hint = {mt5.TRADE_RETCODE_MARKET_CLOSED: "现在休市，服务器没有接受，开盘后再试", mt5.TRADE_RETCODE_CLIENT_DISABLES_AT: "MT5 里没有打开算法交易"}.get(r.retcode, "没有做成")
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
    fail("MT5 说已成交，但持仓里没有找到，请运行 mt5 positions 核对", order=r.order, deal=r.deal)


def pend(s, volume, t, sell, price):
    """挂单的种类由价格决定：比现在的价格更好是 limit，更差是 stop。"""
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
    fail("MT5 说挂好了，但挂单里没有找到，请运行 mt5 orders 核对", order=r.order, retcode=r.retcode)


def cmd_cancel(a):
    account()
    o = (mt5.orders_get(ticket=a.ticket) or (None,))[0]
    if not o:
        fail(f"没有编号为 {a.ticket} 的挂单")
    info, r = send({"action": mt5.TRADE_ACTION_REMOVE, "order": o.ticket}, symbol(o.symbol))
    for _ in range(10):
        if not mt5.orders_get(ticket=o.ticket):
            return show(login=info.login, cancelled=o.ticket, retcode=r.retcode)
        time.sleep(0.5)
    fail("MT5 说撤掉了，但它还在挂单里，请运行 mt5 orders 核对", order=o.ticket, retcode=r.retcode)


def cmd_close(a):
    account()
    p = (mt5.positions_get(ticket=a.ticket) or (None,))[0]
    if not p:
        fail(f"没有编号为 {a.ticket} 的持仓")
    s = symbol(p.symbol)
    t = tick(s)
    short = p.type == mt5.POSITION_TYPE_SELL
    info, r = send({"position": p.ticket, "volume": p.volume, "type": mt5.ORDER_TYPE_BUY if short else mt5.ORDER_TYPE_SELL, "price": t.ask if short else t.bid}, s)
    show(login=info.login, closed=p.ticket, price=r.price, deal=r.deal)


parser = argparse.ArgumentParser(prog="mt5", description=__doc__)
sub = parser.add_subparsers(dest="command", required=True, metavar="<命令>")
sub.add_parser("status", help="MT5 在不在运行").set_defaults(run=cmd_status)
c = sub.add_parser("open-demo", help="开一个模拟账号，用占位的个人信息"); c.add_argument("--new", action="store_true", help="已经有账号也开，忘掉旧的"); c.set_defaults(run=cmd_open_demo)
sub.add_parser("account", help="现在的账号：是不是模拟账号、余额、净值").set_defaults(run=cmd_account)
c = sub.add_parser("quote", help="现在的买价和卖价"); c.add_argument("symbol", nargs="?", default="XAUUSD"); c.set_defaults(run=cmd_quote)
c = sub.add_parser("bars", help="历史行情，默认是日线"); c.add_argument("symbol", nargs="?", default="XAUUSD"); c.add_argument("--frame", choices=FRAMES, default="D1"); c.add_argument("--count", type=int, default=60, help="最近多少根"); c.set_defaults(run=cmd_bars)
for name, text in (("buy", "市价买入，做多"), ("sell", "市价卖出，做空，也就是空单")):
    c = sub.add_parser(name, help=text); c.add_argument("symbol", nargs="?", default="XAUUSD"); c.add_argument("volume", nargs="?", type=float, help="手数；不写就用最小手数"); c.add_argument("--at", type=float, metavar="PRICE", help="挂单价；写了就挂单，不写就按市价成交"); c.set_defaults(run=cmd_order)
sub.add_parser("positions", help="现在的持仓").set_defaults(run=cmd_positions)
sub.add_parser("orders", help="还没有成交的挂单").set_defaults(run=cmd_orders)
c = sub.add_parser("cancel", help="撤掉一张挂单"); c.add_argument("ticket", type=int); c.set_defaults(run=cmd_cancel)
c = sub.add_parser("close", help="平掉一笔持仓"); c.add_argument("ticket", type=int); c.set_defaults(run=cmd_close)

if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    a = parser.parse_args()
    if a.run not in (cmd_status, cmd_open_demo):
        connect()
    a.run(a)
