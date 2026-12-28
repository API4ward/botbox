"""操作 MT5 的窗口。开模拟账号没有接口，只能填 MT5 自己的开户窗口：里面是普通的 Windows 控件，按编号找到，直接填字和按按钮。"""
import ctypes, ctypes.wintypes as w, time

# 开户表要填的个人信息。都是占位的，不是任何人的：example.com 和 555-0100 这个号码是专门留给举例用的。
PERSON = {"first": "Demo", "second": "User", "email": "demo@example.com", "country": "+1 United States", "phone": "2025550100"}      # 生日填 2000-01-01
NEXT, FINISH, LATER = 12324, 12325, 2
DEMO, FIRST, SECOND, BIRTH, EMAIL, COUNTRY, PHONE, AGREE = 10468, 10022, 10728, 10732, 10032, 10682, 10031, 11106
LOGIN, PASSWORD, SERVER = 10137, 10138, 10139

u = ctypes.windll.user32
u.SendMessageTimeoutW.argtypes = [w.HWND, w.UINT, ctypes.c_size_t, ctypes.c_void_p, w.UINT, w.UINT, ctypes.c_void_p]
Each = ctypes.WINFUNCTYPE(w.BOOL, w.HWND, w.LPARAM)


class Stopped(Exception):
    def __init__(self, text, texts=()):
        super().__init__(text)
        self.texts = list(texts)


def send(h, message, wp=0, lp=None):
    r = ctypes.c_size_t()
    u.SendMessageTimeoutW(h, message, wp, lp, 2, 5000, ctypes.byref(r))
    return r.value


def text(h):
    b = ctypes.create_unicode_buffer(500)
    send(h, 0x0D, 500, b)      # WM_GETTEXT
    return b.value


def main():
    return u.FindWindowW("MetaQuotes::MetaTrader::5.00", None)


def dialogs():
    """打开着的对话框，每个是 {控件编号: 控件}，只有看得见的控件。"""
    found, b = [], ctypes.create_unicode_buffer(100)

    def top(h, _):
        u.GetClassNameW(h, b, 100)
        if b.value == "#32770" and u.IsWindowVisible(h):
            parts = {}
            u.EnumChildWindows(h, Each(lambda c, _: bool(u.IsWindowVisible(c) and parts.setdefault(u.GetDlgCtrlID(c), c)) or True), 0)
            found.append((h, parts))
        return True

    u.EnumWindows(Each(top), 0)
    return found


def wizard(wait=0):
    """开户窗口里现在这一页的控件；没有这个窗口就是 None。"""
    end = time.time() + wait
    while True:
        for _, parts in dialogs():
            if NEXT in parts or FINISH in parts:
                return parts
        if time.time() >= end:
            return None
        time.sleep(0.5)


def later():
    """MT5 下载好更新时会问要不要重启：以后再说。下次启动时它自己更新。"""
    for h, parts in dialogs():
        if "LiveUpdate" in text(h) and LATER in parts:
            u.PostMessageW(parts[LATER], 0xF5, 0, 0)
            time.sleep(1)


def titles():
    return [t for t in (text(h) or " / ".join(filter(None, map(text, parts.values())))[:300] for h, parts in dialogs()) if t]


def quit():
    u.PostMessageW(main(), 0x10, 0, 0)      # WM_CLOSE


def press(parts, button):
    u.PostMessageW(parts[button], 0xF5, 0, 0)      # BM_CLICK


def page(control, seconds, what):
    """等开户窗口翻到有这个控件的一页。"""
    end = time.time() + seconds
    while time.time() < end:
        later()
        parts = wizard()
        if parts and control in parts:
            return parts
        time.sleep(1)
    raise Stopped(f"等了 {seconds} 秒，没有等到{what}。窗口里可能有别的要求，见 window。不要绕过它，告诉主人", [t for t in map(text, (wizard() or {}).values()) if t])


def fill(parts, control, value):
    send(parts[control], 0x0C, 0, ctypes.create_unicode_buffer(value))      # WM_SETTEXT


def birth(h):
    """填 2000-01-01。这是 MT5 自己画的控件，只认键盘：先点月份，再用右方向键换到日和年。偶尔会丢一个键，所以填完核对。"""
    for _ in range(6):
        u.PostMessageW(h, 0x201, 1, 10 << 16 | 11)
        u.PostMessageW(h, 0x202, 0, 10 << 16 | 11)
        time.sleep(0.3)
        for key in "1\x271\x272000\x27":      # 0x27: 右方向键
            u.PostMessageW(h, 0x100, ord(key), 1)
            u.PostMessageW(h, 0x101, ord(key), 0xC0000001)
            time.sleep(0.2)
        time.sleep(0.3)
        if text(h) == "1/1/2000":
            return


def fill_form(parts):
    if DEMO not in parts and SECOND not in parts:
        press(parts, NEXT)      # 第一页：公司。选中的是 MetaQuotes
    if SECOND not in parts:
        parts = page(DEMO, 180, "选择账号种类的一页")      # MT5 先试一遍各个服务器，第一次要一分钟左右
        press(parts, DEMO)
        time.sleep(0.5)
        press(parts, NEXT)
        parts = page(SECOND, 30, "填个人信息的一页")

    fill(parts, FIRST, PERSON["first"])
    fill(parts, SECOND, PERSON["second"])
    fill(parts, EMAIL, PERSON["email"])
    country = parts[COUNTRY]
    n = send(country, 0x14C, 2**64 - 1, ctypes.create_unicode_buffer(PERSON["country"]))      # CB_FINDSTRING
    send(country, 0x14E, n)      # CB_SETCURSEL
    u.SendMessageW(u.GetParent(country), 0x111, 1 << 16 | COUNTRY, country)      # 告诉窗口选了别的
    fill(parts, PHONE, PERSON["phone"])
    birth(parts[BIRTH])
    if not send(parts[AGREE], 0xF0):      # BM_GETCHECK
        press(parts, AGREE)
    time.sleep(1)
    if not u.IsWindowEnabled(parts[NEXT]):
        raise Stopped("开户表没有填成，按不了 Next。窗口里可能有新的要求，见 window。不要绕过它，告诉主人", [t for t in map(text, parts.values()) if t])
    press(parts, NEXT)


def open_demo():
    if FINISH not in wizard():      # 否则上次停在了最后一页，账号已经开好
        fill_form(wizard())
    parts = page(LOGIN, 90, "“已开户”的一页")
    new = {"login": text(parts[LOGIN]), "password": text(parts[PASSWORD]), "server": text(parts[SERVER])}
    if not new["login"].isdigit():
        raise Stopped("服务器没有开出账号，见 window", [t for t in map(text, parts.values()) if t])
    press(parts, FINISH)
    return new
