#!/usr/bin/python3 -I
"""Traffic meter. Runs as root next to Orca, and once a minute tells the proxy how much this project received from and sent to
the internet. What counts is decided in the firewall script.

The proxy keeps the sums; here is nothing to read or change. It answers "open" or "blocked" (over the limit), and the
firewall is set to that. Without an answer the firewall stays as it is, and nothing is lost: the counters go on.
SIGUSR1 means report now, SIGTERM report a last time and end.
"""
import http.client, json, os, signal, socket, struct, subprocess, sys, time

EVERY = float(os.environ.get("METER") or 60)
START = os.urandom(8).hex()      # tells the proxy that the counters began at zero again
BLOCKED = "/home/.blocked"       # read by the firewall script; not empty means yes. It outlives a restart, and dev cannot write it
SIGNALS = {signal.SIGUSR1, signal.SIGTERM}


def attributes(data):
    i = 0
    while i < len(data):
        size, kind = struct.unpack_from("=HH", data, i)
        yield kind & 0x3fff, data[i + 4:i + size]
        i += size + 3 & ~3


def ask_kernel():
    """The bytes that the rules in the chains "received" and "sent" counted."""
    found = {}
    with socket.socket(socket.AF_NETLINK, socket.SOCK_RAW, 12) as s:      # 12: netfilter; the names of the numbers are in linux/netfilter/nf_tables.h
        s.settimeout(5)
        s.send(struct.pack("=IHHII4BHH8s", 32, 10 << 8 | 7, 0x301, 1, 0, socket.AF_INET, 0, 0, 0, 11, 1, b"mangle"))      # all rules of this table
        while True:
            data = s.recv(1 << 18)
            while data:
                size, kind, flags = struct.unpack_from("=IHH", data)
                if kind == 2 or flags & 0x10:
                    raise OSError("refused, or the rules changed meanwhile")
                if kind == 3:      # the end
                    return found["received"], found["sent"]
                rule = dict(attributes(data[20:size]))
                chain = rule[2].rstrip(b"\0").decode()
                for _, expression in attributes(rule.get(4, b"")):
                    parts = dict(attributes(expression))
                    if chain in ("received", "sent") and parts[1] == b"counter\0":
                        found[chain] = int.from_bytes(dict(attributes(parts[2]))[1], "big")
                data = data[size + 3 & ~3:]


def counters():
    """Without a new process, because dev could use up all process numbers. Never says 0 only because it cannot read them."""
    for _ in range(5):
        try:
            return ask_kernel()
        except (OSError, KeyError, struct.error) as e:
            error = e
            time.sleep(0.2)
    sys.exit("box: cannot read the traffic counters, restarting: %r" % error)


def report():
    """Returns "open" or "blocked", or None if the proxy does not answer."""
    received, sent = counters()
    try:
        with open("/etc/box/project/meter") as f:
            key = f.read().strip()
        c = http.client.HTTPConnection("proxy", 8081, timeout=5)
        c.request("POST", "/", json.dumps({"start": START, "received": received, "sent": sent}), {"X-Box-Key": key})
        r = c.getresponse()
        return r.read().decode() if r.status == 200 else None
    except (OSError, http.client.HTTPException, ValueError):
        return None


def set_firewall(state):
    with open(BLOCKED, "w") as f:
        f.write("yes" if state == "blocked" else "")
    for _ in range(5):
        try:
            return subprocess.run(["/opt/box/firewall"], check=True)
        except (OSError, subprocess.CalledProcessError):
            time.sleep(1)
    sys.exit("box: cannot set the firewall, restarting")      # for example when a program has used up all process numbers


signal.pthread_sigmask(signal.SIG_BLOCK, SIGNALS)
now, got = None, None
while not got or got.si_signo != signal.SIGTERM:
    state = report()
    if state and state != now:
        set_firewall(state)
        now = state
    got = signal.sigtimedwait(SIGNALS, EVERY if state else 5)
end = time.time() + 5            # the proxy may just be starting; Docker gives us 10 seconds
while not report() and time.time() < end:
    time.sleep(0.5)
