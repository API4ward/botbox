"""Works the windows of MT5. There is no interface for opening a demo account, so this fills in MT5's own window for it: it has ordinary Windows controls, found by their number, that take text and clicks directly."""
import ctypes, ctypes.wintypes as w, time

# The personal details for the form. They are placeholders and belong to nobody: example.com and the number 555-0100 are reserved for examples.
PERSON = {"first": "Demo", "second": "User", "email": "demo@example.com", "country": "+1 United States", "phone": "2025550100"}      # the date of birth is 2000-01-01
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
    """The open dialogs, each with {number: control} of the controls that can be seen."""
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
    """The controls on the current page of the window for opening an account, or None without that window."""
    end = time.time() + wait
    while True:
        for _, parts in dialogs():
            if NEXT in parts or FINISH in parts:
                return parts
        if time.time() >= end:
            return None
        time.sleep(0.5)


def later():
    """With an update ready, MT5 asks whether to restart: later. It updates at the next start."""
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
    """Waits until the window shows the page that has this control."""
    end = time.time() + seconds
    while time.time() < end:
        later()
        parts = wizard()
        if parts and control in parts:
            return parts
        time.sleep(1)
    raise Stopped(f"no {what} after {seconds} seconds. The window may ask for something else, see window. Do not get around it; tell the owner", [t for t in map(text, (wizard() or {}).values()) if t])


def fill(parts, control, value):
    send(parts[control], 0x0C, 0, ctypes.create_unicode_buffer(value))      # WM_SETTEXT


def birth(h):
    """Fills in 2000-01-01. MT5 draws this control itself, and it takes only keys: click the month, then go to day and year with the right arrow. Now and then a key gets lost, so look at the result."""
    for _ in range(6):
        u.PostMessageW(h, 0x201, 1, 10 << 16 | 11)
        u.PostMessageW(h, 0x202, 0, 10 << 16 | 11)
        time.sleep(0.3)
        for key in "1\x271\x272000\x27":      # 0x27: right arrow
            u.PostMessageW(h, 0x100, ord(key), 1)
            u.PostMessageW(h, 0x101, ord(key), 0xC0000001)
            time.sleep(0.2)
        time.sleep(0.3)
        if text(h) == "1/1/2000":
            return


def fill_form(parts):
    if DEMO not in parts and SECOND not in parts:
        press(parts, NEXT)      # first page: the company. MetaQuotes is selected
    if SECOND not in parts:
        parts = page(DEMO, 180, "page for the kind of account")      # MT5 first tries the servers, about a minute the first time
        press(parts, DEMO)
        time.sleep(0.5)
        press(parts, NEXT)
        parts = page(SECOND, 30, "page for the personal details")

    fill(parts, FIRST, PERSON["first"])
    fill(parts, SECOND, PERSON["second"])
    fill(parts, EMAIL, PERSON["email"])
    country = parts[COUNTRY]
    n = send(country, 0x14C, 2**64 - 1, ctypes.create_unicode_buffer(PERSON["country"]))      # CB_FINDSTRING
    send(country, 0x14E, n)      # CB_SETCURSEL
    u.SendMessageW(u.GetParent(country), 0x111, 1 << 16 | COUNTRY, country)      # tells the window about the new choice
    fill(parts, PHONE, PERSON["phone"])
    birth(parts[BIRTH])
    if not send(parts[AGREE], 0xF0):      # BM_GETCHECK
        press(parts, AGREE)
    time.sleep(1)
    if not u.IsWindowEnabled(parts[NEXT]):
        raise Stopped("the form is not complete, and Next is off. The window may ask for something new, see window. Do not get around it; tell the owner", [t for t in map(text, parts.values()) if t])
    press(parts, NEXT)


def open_demo():
    if FINISH not in wizard():      # or it stopped on the last page the last time, and the account is there
        fill_form(wizard())
    parts = page(LOGIN, 90, "page with the new account")
    new = {"login": text(parts[LOGIN]), "password": text(parts[PASSWORD]), "server": text(parts[SERVER])}
    if not new["login"].isdigit():
        raise Stopped("the server opened no account, see window", [t for t in map(text, parts.values()) if t])
    press(parts, FINISH)
    return new
