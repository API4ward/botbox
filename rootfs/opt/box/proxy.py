#!/usr/bin/python3 -I
"""Credential proxy for all projects (standard library only).

claude, codex and opencode in a project send the project's own key; the proxy adds the real login of the account the project uses.
All files are read again on every request, so a refreshed token or "./box use" takes effect at once.
  /projects/<name>/key, claude, codex, opencode   "<name>.<random>", and the account names, for example A
  /accounts/claude/<account>/oauth_token   setup-token or Console API key
  /accounts/codex/<account>/auth.json      ChatGPT login; the access token is used, never refreshed here
  /accounts/opencode/<account>/auth.json   {"service": "zen" or "go", "key": "<API key>"}, written by "./box login"
It also counts, in a folder that no project can see:
  /usage/<name>.<id>.json                  {"days": {"2026-12-26": {"claude A": [see Counter.numbers], "traffic": [received, sent],
                                           "cost <model>": [see price]}}}
  /usage/<name>.<id>.claude|codex|opencode|traffic|cost  a limit for each month, written by "./box limit"; cost is in dollars
  /usage/prices.json                       what the models cost, a copy of prices.json made by "./box up"
  /usage/quota.json                        how much of each account is used, as the services said in their last answer
"""
import base64, collections, contextlib, datetime, hashlib, hmac, http.client, json, os, re, ssl, threading, time, urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UPSTREAM = {"claude": os.environ.get("CLAUDE_UPSTREAM") or "https://api.anthropic.com",
            "codex": os.environ.get("CODEX_UPSTREAM") or "https://chatgpt.com/backend-api/codex",
            "opencode": os.environ.get("OPENCODE_UPSTREAM") or "https://opencode.ai/inference"}
SERVICES = {"zen": "", "go": "/go"}      # of OpenCode: what follows the address above
# opencode puts the last part of each path behind the one address it is given; these are the real ones.
PATHS = {"/chat/completions": "/openai/v1/chat/completions", "/responses": "/openai/v1/responses",
         "/messages": "/anthropic/v1/messages", "/interactions": "/google/v1beta/interactions"}
ROUTES = {"claude": {("POST", "/v1/messages"), ("POST", "/v1/messages/count_tokens"), ("GET", "/v1/models")},
          "codex": {("POST", "/responses"), ("POST", "/responses/compact"), ("GET", "/models")},
          "opencode": {("POST", path) for path in PATHS}}
COUNTED = {"/v1/messages", "/responses", "/responses/compact", *PATHS}
# Never passed on in either direction: connection handling, and anything that could name another account.
# Without the client's accept-encoding, http.client asks for a plain answer; the numbers in a compressed one could not be read.
DROP = {"host", "accept-encoding", "connection", "keep-alive", "te", "trailer", "transfer-encoding", "upgrade", "expect", "content-length",
        "authorization", "x-api-key", "x-goog-api-key", "x-box-key", "cookie", "set-cookie", "forwarded", "via", "x-real-ip",
        "chatgpt-account-id", "openai-organization", "openai-project", "x-openai-account-routing-override"}
NAME = re.compile(r"[A-Za-z0-9_-]+")
TLS = ssl.create_default_context()


class Refuse(Exception):
    """Answered with (status, message). After a 400 all tools show the message at once instead of asking again, see answer()."""


def read(*path):
    """Read a file from the host. For minutes, Docker Desktop can keep the old length of a changed file, so that a refreshed
    token arrives cut off, and can still open a file that is gone. Listing the folders first brings the real state (tested)."""
    path = os.path.join(*path)
    folder, name = os.path.split(path)
    if os.path.basename(folder) not in os.listdir(os.path.dirname(folder)) or name not in os.listdir(folder):
        raise FileNotFoundError(path)
    with open(path) as f:
        return f.read().strip()


def project_of(headers, file="key"):
    key = headers.get("x-box-key") or (headers.get("authorization") or "").partition(" ")[2].strip()
    name = key.partition(".")[0]
    try:
        if NAME.fullmatch(name) and hmac.compare_digest(read("/projects", name, file).encode(), key.encode()):
            return name
    except OSError:
        pass
    raise Refuse(401, "unknown project key")


def records_of(project):
    """The name of a project's files in /usage. The hash keeps a new project apart from a deleted one with the same name."""
    return project + "." + hashlib.sha256(read("/projects", project, "key").encode()).hexdigest()[:8]


book, trouble, lock = {}, {}, threading.Lock()      # the records, and those that could not be read or saved


def load(name):
    if name not in book:
        try:
            with open("/usage/%s.json" % name) as f:
                book[name] = json.load(f)
        except FileNotFoundError:
            book[name] = {}
    return book[name]


def record(name, change):
    """Change a record and save it. Whatever goes wrong here must not disturb the tools: the numbers stay in memory
    and are saved with the next ones. Until then a file in the proxy's own memory makes "./box usage" say so."""
    with lock:
        for n in {name, *trouble}:
            try:
                load(n)
                if n == name:
                    change(book[n])
                with open("/usage/%s.json.new" % n, "w") as f:
                    json.dump(book[n], f)
                    f.flush()
                    os.fsync(f.fileno())      # or a power cut could leave an empty file
                os.replace("/usage/%s.json.new" % n, "/usage/%s.json" % n)
                trouble.pop(n, None)
            except Exception as e:
                trouble[n] = "%s.json: %s" % (n, e)
        with open("/dev/shm/trouble", "w") as f:
            f.write("; ".join(trouble.values()))


def add(records, what, numbers):
    day = records.setdefault("days", {}).setdefault(time.strftime("%Y-%m-%d"), {})      # in the host's time zone
    day[what] = [a + b for a, b in zip(day.get(what, [0] * len(numbers)), numbers)]


def over(name, what):
    """(used, limit) if a project used up its limit for this month. what: claude, codex, opencode, traffic or cost"""
    try:
        limit, month = float(read("/usage", name + "." + what)), time.strftime("%Y-%m")
        with lock:
            used = sum(sum(numbers[:1 if what == "cost" else 3]) for day, all in load(name).get("days", {}).items() if day.startswith(month)
                       for key, numbers in all.items() if key.split()[0] == what)
        return (used, limit) if used >= limit else None
    except Exception:     # mostly: no limit; and unreadable records must not stop the tools
        return None


def prices():
    """The price list, or the last good one if it is just being changed."""
    global price_list
    with contextlib.suppress(OSError, ValueError):
        price_list = json.loads(read("/usage/prices.json"))
    return price_list


price_list = None


def price(tool, model, tier, new, short, long, out, cached, usage):
    """[dollars, input, short and long cache writes, output, cache reads, 1 if the model has no known price] of one answer.
    Without a known price it costs the highest one of the provider, so that nothing is ever free."""
    all = prices()[tool]
    models, big = all["models"], new + short + long + cached > all["long_over"]
    def row(m):
        return m.get("long", m["price"]) if big else m["price"]
    known = models.get(re.sub(r"-(\d{8}|\d{4}-\d\d-\d\d)$", "", model))
    each = row(known) if known else [max(prices) for prices in zip(*map(row, models.values()))]
    dollars = sum(n * p for n, p in zip((new, short, long, cached, out), each)) / 10**6
    tier = {"priority": "fast"}.get(tier, tier)
    if tier in ("fast", "ultrafast"):
        dollars *= (known or {}).get(tier) or max(m.get(tier, 1) for m in models.values())
    if usage.get("inference_geo") == "us":
        dollars *= all.get("us_only", 1)
    searches = (usage.get("server_tool_use") or {}).get("web_search_requests") or 0
    return [round(dollars + searches * all.get("web_search", 0), 9), new, short, long, out, cached, int(not known)]


def human(n):
    n = int(n)
    for size, unit in (10**9, "g"), (10**6, "m"), (10**3, "k"):
        if n >= size:
            return "%g%s" % (n * 10 // size / 10, unit)
    return str(n)


def note_quota(tool, account, headers):
    """Only these headers are looked at; others are private."""
    h, used = {k.lower(): v for k, v in headers}, {}
    for k in h:
        try:
            if m := re.fullmatch(r"anthropic-ratelimit-unified-(\w+)-utilization", k):
                used[m[1]] = [round(float(h[k]) * 100), int(h[k.replace("utilization", "reset")])]
            elif m := re.fullmatch(r"x-codex-(primary|secondary)-used-percent", k):
                hours = int(h["x-codex-%s-window-minutes" % m[1]]) // 60
                used["%dh" % hours if hours < 48 else "%dd" % (hours // 24)] = [round(float(h[k])), int(h["x-codex-%s-reset-at" % m[1]])]
        except (KeyError, ValueError, OverflowError):
            pass
    if used:
        record("quota", lambda all: all.update({"%s %s" % (tool, account): {"seen": int(time.time()), "used": used}}))


go_asked = {}


def ask_go(account, key):
    """OpenCode Go says how much of an account is used only when it is asked, so do that at most every five minutes."""
    if go_asked.get(account, 0) > time.time() - 300:
        return
    go_asked[account] = time.time()

    def ask():
        with contextlib.suppress(OSError, http.client.HTTPException, ValueError, KeyError, TypeError, AttributeError):
            up = urllib.parse.urlsplit(UPSTREAM["opencode"])
            conn = connection(up, 20)
            try:
                conn.request("GET", up.path + "/go/v1/usage", headers={"Authorization": "Bearer " + key})
                usage = json.loads(conn.getresponse().read(65536))["usage"]
            finally:
                conn.close()
            used = {name: [round(usage[k]["percent"]), int(datetime.datetime.fromisoformat(usage[k]["resetsAt"]).timestamp())]
                    for k, name in (("rolling", "5h"), ("weekly", "7d"), ("monthly", "month"))}
            record("quota", lambda all: all.update({"opencode " + account: {"seen": int(time.time()), "used": used}}))
    threading.Thread(target=ask, daemon=True).start()


class Names:
    """Finds the model and the service tier in a JSON text that passes by. In a text inside it, the quotes would be \\", so
    nobody can plant a name there."""
    FIND = re.compile(rb'"(model|service_tier)"\s*:\s*"([\w.:-]{1,80})"')

    def __init__(self):
        self.end, self.models, self.tier = b"", [], ""

    def feed(self, data):
        data = self.end + data
        for key, name in self.FIND.findall(data):
            name = name.decode()
            if key == b"service_tier":
                self.tier = name      # the last one: the first events only repeat what was asked for
            elif name not in self.models and len(self.models) < 9:
                self.models.append(name)
        self.end = data[-150:]


class Counter:
    """Finds the token numbers in an answer that passes by: events, each on one line, or a single JSON text.
    Only the start of a line, with the type of the event, and its end, with the numbers, are kept, so its length does not matter."""
    EVENT = re.compile(rb'"type"\s*:\s*"(message_start|message_delta|response\.(completed|incomplete|failed))"')
    USAGE = re.compile(r'"usage"\s*:\s*(?={)')      # not "tool_usage"; and inside a text it would be \"usage\"

    def __init__(self):
        self.events, self.start, self.end, self.usage, self.final = None, b"", b"", {}, False

    def feed(self, data):
        if self.events is None and data.strip():
            self.events = not data.lstrip().startswith(b"{")
        first, *more = data.split(b"\n") if self.events else [data]
        self.keep(first)
        for part in more:
            self.look()
            self.keep(part)

    def keep(self, part):
        self.start, self.end = (self.start + part[:200])[:200], (self.end + part)[-65536:]

    def look(self):     # at a complete line
        if not self.events or self.EVENT.search(self.start):
            try:
                text = self.end.decode(errors="replace")
                *_, last = self.USAGE.finditer(text)
                usage, _ = json.JSONDecoder().raw_decode(text, last.end())
                self.usage.update({k: v for k, v in usage.items() if (any(v.values()) if isinstance(v, dict) else v)})      # each event has the sums so far, or 0 or null for what it leaves out
                self.final = b'"message_start"' not in self.start
            except (ValueError, RecursionError):      # no numbers
                pass
        self.start = self.end = b""

    def numbers(self):
        """[input, cache writes, output, cache reads, 1 if the answer ended before its final numbers]. The first three count."""
        self.look()
        details = self.usage.get("input_tokens_details")
        def n(key, usage=self.usage):
            return usage[key] if isinstance(usage, dict) and isinstance(usage.get(key), int) else 0
        write, cached = n("cache_write_tokens", details), n("cached_tokens", details)      # codex: both are part of the input
        return [max(0, n("input_tokens") - write - cached), n("cache_creation_input_tokens") + write, n("output_tokens"),
                n("cache_read_input_tokens") + cached, int(not self.final)]

    def long_writes(self):
        """How many of the cache writes are kept longer and cost more; 0 if the answer does not say."""
        for details, key in ((self.usage.get("cache_creation"), "ephemeral_1h_input_tokens"),
                             ((self.usage.get("input_tokens_details") or {}).get("cache_write_tokens_details"), "ttl_12h_tokens")):
            if isinstance(details, dict) and isinstance(details.get(key), int):
                return details[key]
        return 0


class OpenCodeCounter(Counter):
    """The same for the four kinds of answers that OpenCode gives. It adds to the numbers of each kind a block with the tokens
    in one form, and what they cost at its own prices, so no price list can be out of date."""
    USAGE = re.compile(r'"usage(?:Metadata)?"\s*:\s*(?={)')

    def look(self):
        text, self.start, self.end = self.end.decode(errors="replace"), b"", b""
        for m in reversed([*self.USAGE.finditer(text)]):
            with contextlib.suppress(ValueError, RecursionError):
                usage, _ = json.JSONDecoder().raw_decode(text, m.end())
                self.usage.update({k: v for k, v in usage.items() if v})
                self.final = '"message_start"' not in text[:200]
                return

    def get(self, *path):
        value = self.usage
        for key in path:
            value = value.get(key) if isinstance(value, dict) else None
        return value if type(value) in (int, float) and 0 <= value < 10**12 else 0

    def numbers(self):
        self.look()
        def n(key):
            return int(self.get("opencode", "tokens", key))
        numbers = [n("input"), n("cache_write_5m") + n("cache_write_1h"), n("output"), n("cache_read")]
        if not any(numbers):      # without the block: each kind has its own names, and only that of Claude leaves the cache out of the input
            cached = sum(int(self.get(*k)) for k in (("prompt_tokens_details", "cached_tokens"), ("input_tokens_details", "cached_tokens"), ("total_cached_tokens",)))
            new = sum(int(self.get(k)) for k in ("prompt_tokens", "input_tokens", "total_input_tokens"))
            out = sum(int(self.get(k)) for k in ("completion_tokens", "output_tokens", "total_output_tokens", "total_thought_tokens"))
            numbers = [max(0, new - cached), int(self.get("cache_creation_input_tokens")), out, cached + int(self.get("cache_read_input_tokens"))]
        return numbers + [int(not self.final)]

    def long_writes(self):
        return int(self.get("opencode", "tokens", "cache_write_1h"))

    def cost(self):
        """In dollars at list prices, also if a subscription or credit pays; None if the answer does not say."""
        block = self.usage.get("opencode")
        if self.final and isinstance(block, dict) and "list_cost" in block:
            return self.get("opencode", "list_cost")
        return self.get("cost") or None if self.final else None


def connection(url, timeout):
    return (http.client.HTTPSConnection(url.hostname, url.port, timeout=timeout, context=TLS) if url.scheme == "https"
            else http.client.HTTPConnection(url.hostname, url.port, timeout=timeout))


def add_login(tool, project, out):
    """Put the account's login into the outgoing headers; returns the account name, and for opencode its service and key."""
    account, service, key = "?", "", ""
    try:
        account = read("/projects", project, tool)
        if not NAME.fullmatch(account):
            raise ValueError
        exp = None
        if tool == "codex":
            t = json.loads(read("/accounts/codex", account, "auth.json"))["tokens"]
            part = t["access_token"].split(".")[1]
            exp = json.loads(base64.urlsafe_b64decode(part + "=" * (-len(part) % 4)))["exp"]
            out["Authorization"], out["chatgpt-account-id"] = "Bearer " + t["access_token"], t["account_id"]
        elif tool == "opencode":
            t = json.loads(read("/accounts/opencode", account, "auth.json"))
            service, key = t["service"], t["key"]
            if service not in SERVICES or not re.fullmatch(r"[!-~]+", key):
                raise ValueError
            out["Authorization"] = "Bearer " + key
        else:
            token = read("/accounts/claude", account, "oauth_token")
            if token.startswith("sk-ant-oat"):
                out["Authorization"] = "Bearer " + token
                k = next((k for k in out if k.lower() == "anthropic-beta"), "anthropic-beta")
                out[k] = ",".join([f for f in out.get(k, "").split(",") if f] + ["oauth-2025-04-20"])
            else:
                out["x-api-key"] = token
    except (OSError, ValueError, KeyError, IndexError, TypeError):
        raise Refuse(400, "botbox: the login of %s account %s is missing or unreadable on the host computer." % (tool, account))
    if exp and exp <= time.time():
        raise Refuse(400, "botbox: the login of codex account %s has expired. Refresh it on the host computer, or switch with ./box use." % account)
    return account, service, key


class Body:
    """The body of a request, passed on piece by piece, so that many big ones do not fill the memory."""

    def __init__(self, source, size):
        self.source, self.left, self.names = source, size, Names()

    def read(self, n=65536):
        data = self.source.read(min(n, self.left))
        self.left -= len(data)
        if self.left and not data:
            raise EOFError      # the client is gone
        self.names.feed(data)
        return data

    def skip(self):     # a client that is still sending would not see the answer
        while self.read():
            pass


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def answer(self, code, message, tool):
        # codex shows a plain text 400 as it is. claude expects its JSON error format, and after a 400 it would first try other
        # models, a dozen requests in all, unless the type is billing_error.
        error = {"type": "billing_error" if code == 400 else "api_error", "message": message}
        body = (message if tool == "codex" else json.dumps({"type": "error", "error": error})).encode()
        self.close_connection = True
        self.body.skip()
        self.send_response(code)
        for k, v in (("Content-Type", "text/plain" if tool == "codex" else "application/json"), ("Content-Length", str(len(body))), ("Connection", "close")):
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)
        return code

    def handle_any(self):
        t0, url = time.time(), urllib.parse.urlsplit(self.path)
        tool, _, path = url.path.lstrip("/").partition("/")
        self.who, self.tokens, size = "-", "", self.headers.get("content-length", "0")
        self.body = Body(self.rfile, int(size) if size.isdigit() else 0)
        try:
            try:
                status = self.serve(tool, "/" + path, url.query)
            except Refuse as e:
                status = "%s %s" % (self.answer(*e.args, tool), e.args[1])
        except (OSError, EOFError, http.client.HTTPException, ValueError) as e:
            status, self.close_connection = type(e).__name__, True
        print(time.strftime("%FT%TZ", time.gmtime()), self.who, tool[:10], "/" + path[:60], status, "%.1fs" % (time.time() - t0), self.tokens, flush=True)

    do_GET = do_POST = do_PUT = do_PATCH = do_DELETE = do_HEAD = handle_any

    def serve(self, tool, path, query):
        self.who = project = project_of(self.headers)
        if (self.command, path) not in ROUTES.get(tool, ()):
            raise Refuse(403, "not allowed: %s %s" % (self.command, path[:80]))
        if self.command == "POST" and not self.headers.get("content-length", "").isdigit():
            raise Refuse(411, "a request needs a content-length")
        records = records_of(project)
        if self.command == "POST" and (o := over(records, tool)):
            raise Refuse(400, "botbox: %s has used up its %s limit for this month (%s of %s tokens). To raise it, run on the host computer, for example: ./box limit %s %s %s"
                         % (project, tool, human(o[0]), human(o[1]), project, tool, human(2 * o[0])))
        if self.command == "POST" and (o := over(records, "cost")):
            raise Refuse(400, "botbox: %s has used up its cost limit for this month ($%.2f of $%g, claude, codex and opencode together, at API list prices). To raise it, run on the host computer, for example: ./box limit %s cost %d"
                         % (project, *o, project, 2 * o[0] + 1))
        if self.command == "POST" and not prices() and os.path.exists("/usage/%s.cost" % records):
            raise Refuse(400, "botbox: the price list is missing, so the cost limit of %s cannot work. Run ./box up on the host computer." % project)
        out = {k: v for k, v in self.headers.items()
               if k.lower() not in DROP and not k.lower().startswith(("proxy-", "x-forwarded-"))}
        account, service, key = add_login(tool, project, out)
        self.who = "%s(%s)" % (project, account)
        up = urllib.parse.urlsplit(UPSTREAM[tool] + (SERVICES[service] + PATHS[path] if tool == "opencode" else path))
        size, passed = self.body.left, 0
        out["Content-Length"] = str(size)
        conn = connection(up, 900)
        try:
            try:
                conn.connect()
                try:
                    conn.request(self.command, up.path + ("?" + query if query else ""), self.body, out)
                except OSError:     # the service hung up before the end of a big request; it may have said why
                    self.body.skip()
                r = conn.getresponse()
            except (OSError, http.client.HTTPException):
                raise Refuse(502, "botbox: cannot reach the %s service." % tool)
            if 300 <= r.status < 400:
                raise Refuse(502, "botbox: the %s service answered with a redirect." % tool)
            if r.status == 401:
                raise Refuse(400, "botbox: the %s service rejected the login of account %s. Refresh it on the host computer, or switch with ./box use." % (tool, account))
            note_quota(tool, account, r.getheaders())      # now, because at the end of a long answer it would be old
            self.send_response(r.status)
            for k, v in r.getheaders():
                if k.lower() not in DROP:
                    self.send_header(k, v)
            self.send_header("Transfer-Encoding", "chunked")
            counter, names = OpenCodeCounter() if tool == "opencode" else Counter(), Names()
            if m := re.fullmatch(r"[\w.:-]{1,80}", r.getheader("openai-model") or ""):
                names.models.append(m[0])
            try:
                with contextlib.suppress(OSError):      # Esc before the answer: its first piece still says how much input was used
                    self.end_headers()
                while chunk := r.read1(65536):
                    counter.feed(chunk)
                    names.feed(chunk)
                    passed += len(chunk)
                    self.wfile.write(b"%x\r\n%s\r\n" % (len(chunk), chunk))
                    self.wfile.flush()
                self.wfile.write(b"0\r\n\r\n")
            finally:      # also when the answer was cut off
                conn.close()
                if r.status == 200 and path in COUNTED:
                    numbers = counter.numbers()
                    if tool == "opencode" and numbers[4]:      # cut off, or the client did not ask for the numbers: a guess, so that this is not free
                        numbers[0] = numbers[0] if any(numbers[:4]) else min(size // 4, 10**6)
                        numbers[2] = max(numbers[2], passed // 100)
                    self.tokens = "input %d, cache writes %d, output %d, cache reads %d" % tuple(numbers[:4]) + ", cut off" * numbers[4]
                    asked = self.body.names.models      # only "compact" does not say which model answered; two names could be a trick
                    asked = asked if len(asked) == 1 else []
                    models = asked + names.models if tool == "opencode" else names.models + asked      # opencode passes on answers that have other names for its models
                    model = (models or ["unknown-%s-model" % tool])[0]
                    new, writes, output, cached, _ = numbers
                    long, cost = min(writes, counter.long_writes()), None
                    if tool == "opencode" and (said := counter.cost()) is not None:
                        cost = [round(said, 9), new, writes - long, long, output, cached, 0]
                        self.tokens += ", %s $%.4f" % (model, said)
                    elif any(numbers[:4]):
                        try:
                            cost = price(tool, model, names.tier if tool == "codex" else counter.usage.get("speed"),
                                         new, writes - long, long, output, cached, counter.usage)
                            self.tokens += ", %s $%.4f" % (model, cost[0]) + " (unknown model, highest price)" * cost[6]
                        except Exception as e:      # "./box usage" shows them as tokens without a price
                            self.tokens += ", no price: %r" % e

                    def change(all):
                        add(all, "%s %s" % (tool, account), numbers)
                        if cost:
                            add(all, "cost " + model, cost)
                    record(records, change)
                    if service == "go":
                        ask_go(account, key)
            return r.status
        finally:
            conn.close()


class Meter(BaseHTTPRequestHandler):
    """Port 8081, which the firewall of a project opens only for its root part: meter.py sends the network counters of the
    container and hears "open" or "blocked"."""
    timeout, log_message = 10, Handler.log_message

    def do_POST(self):
        try:
            name = records_of(project_of(self.headers, "meter"))
            new = json.loads(self.rfile.read(min(999, int(self.headers["content-length"]))))
            start, received, sent = str(new["start"]), max(0, int(new["received"])), max(0, int(new["sent"]))
        except (Refuse, OSError, ValueError, KeyError, TypeError):
            return self.send_error(400)

        def change(records):
            old = records.get("meter")
            if not old or old[0] != start or received < old[1] or sent < old[2]:
                old = [start, 0, 0]     # the container was started again, and its counters too
            add(records, "traffic", [received - old[1], sent - old[2]])
            records["meter"] = [start, received, sent, int(time.time())]
        record(name, change)
        answer = b"blocked" if over(name, "traffic") else b"open"
        self.send_response(200)
        self.send_header("Content-Length", str(len(answer)))
        self.end_headers()
        self.wfile.write(answer)


class Server(ThreadingHTTPServer):
    daemon_threads, request_queue_size = True, 64
    free = collections.defaultdict(lambda: threading.Semaphore(200))      # connections per project, or one could use up the memory

    def verify_request(self, request, client):
        return self.free[client[0], self.server_port].acquire(blocking=False)

    def process_request_thread(self, request, client):
        try:
            super().process_request_thread(request, client)
        finally:
            self.free[client[0], self.server_port].release()


if __name__ == "__main__":
    record("quota", lambda all: None)     # notices at once if nothing can be saved
    threading.Thread(target=Server(("0.0.0.0", 8081), Meter).serve_forever, daemon=True).start()
    Server(("0.0.0.0", 8080), Handler).serve_forever()
