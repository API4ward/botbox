#!/usr/bin/python3 -I
"""Traffic meter. Runs as root next to Orca, and once a minute tells the proxy the network counters of this container.

The proxy keeps the sums; here is nothing to read or change. It answers "open" or "blocked" (over the limit), and the
firewall is set to that. Without an answer the firewall stays as it is, and nothing is lost: the counters go on.
SIGUSR1 means report now, SIGTERM report a last time and end.
"""
import http.client, json, os, signal, subprocess, sys, time

EVERY = float(os.environ.get("METER") or 60)
START = os.urandom(8).hex()      # tells the proxy that the counters began at zero again
BLOCKED = "/home/.blocked"       # read by the firewall script; not empty means yes. It outlives a restart, and dev cannot write it
SIGNALS = {signal.SIGUSR1, signal.SIGTERM}


def counter(name):
    with open("/sys/class/net/eth0/statistics/" + name) as f:
        return int(f.read())


def report():
    """Returns "open" or "blocked", or None if the proxy does not answer."""
    try:
        with open("/etc/box/project/meter") as f:
            key = f.read().strip()
        c = http.client.HTTPConnection("proxy", 8081, timeout=5)
        c.request("POST", "/", json.dumps({"start": START, "received": counter("rx_bytes"), "sent": counter("tx_bytes")}), {"X-Box-Key": key})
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
