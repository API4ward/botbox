#!/usr/bin/python3 -I
"""Fake api.anthropic.com (/v1/...), ChatGPT codex backend (/codex/...) and OpenCode Zen and Go (/oc/... and /oc/go/...) on
port 8000, for tests with fake accounts.

A reply names the login it was asked with: "mock: <login> says <n>". "RUN[command]" in a prompt makes the model call the
shell tool once. One line per request goes to stdout: path, login, whether the project's own key leaked through; and one
with the tokens it reported: "tokens <tool> <login> <counted> <cache reads> <model> <input> <short writes> <long writes> <output>",
which "./box usage" must agree with.
OpenCode also says what an answer costs; here that is 0.01 dollars, and at the end of its line "tokens". With the header X-Mock: plain
it does not say so, as if it were an older one.
The header X-Mock asks for an odd answer: cut, broken, huge, used-up, too-large, or slow and late (its first byte comes after
a second), which the client must leave early.
GET /bytes/<n> and /drip only make traffic.
"""
import gzip, itertools, json, re, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


number = itertools.count(1)
QUOTA = {"claude": {"anthropic-ratelimit-unified-status": "allowed", "anthropic-ratelimit-unified-representative-claim": "seven_day", "anthropic-ratelimit-unified-reset": "1998272000",
                    "anthropic-ratelimit-unified-7d-status": "allowed", "anthropic-ratelimit-unified-7d-utilization": "0.41", "anthropic-ratelimit-unified-7d-reset": "1998272000"},
         "codex": {"x-codex-primary-used-percent": "34", "x-codex-primary-window-minutes": "300", "x-codex-primary-reset-at": "1998266360", "x-codex-turn-state": "PRIVATE",
                   "x-codex-secondary-used-percent": "12", "x-codex-secondary-window-minutes": "10080", "x-codex-secondary-reset-at": "1998272000"}}


def sse(events):
    return "".join("event: %s\ndata: %s\n\n" % (e["type"], json.dumps(e)) for e in events).encode()


def texts(content):
    return [content] if isinstance(content, str) else [b["text"] for b in content or [] if "text" in b]


def report(tool, login, model, new, write, long, out, cached):
    print("tokens", tool, login, new + write + long + out, cached, model, new, write, long, out, flush=True)


def claude(req, login, mode):
    msgs, names = req["messages"], [t.get("name") for t in req.get("tools") or []]
    users = [m for m in msgs if m["role"] == "user"]
    last = users[-1]["content"]
    text = "\n".join(texts(last))
    run = re.findall(r"RUN\[(.*?)\]", text)
    if (req.get("output_config") or {}).get("format"):
        block = {"type": "text", "text": '{"title": "Mock title"}'}
    elif not isinstance(last, str) and any(b.get("type") == "tool_result" for b in last):
        block = {"type": "text", "text": "mock: tool finished"}
    elif run and "Bash" in names:
        block = {"type": "tool_use", "id": "toolu_%d" % len(msgs), "name": "Bash", "input": {"command": run[-1], "description": "mock"}}
    elif "TEXT ONLY" in text and "summary" in text:
        block = {"type": "text", "text": "<summary>mock summary</summary>"}
    else:
        block = {"type": "text", "text": "mock: %s says %d" % (login, len(users))}
    stop = "tool_use" if block["type"] == "tool_use" else "end_turn"
    n = next(number)
    usage = {"input_tokens": 3 + n % 7, "cache_creation_input_tokens": 100 + n, "cache_read_input_tokens": 15000 + n, "output_tokens": 50 + n % 11, "service_tier": "standard"}
    begin = {**usage, "output_tokens": 1, "cache_creation": {"ephemeral_5m_input_tokens": 90, "ephemeral_1h_input_tokens": 10 + n}}
    usage["cache_creation"] = begin["cache_creation"]
    report("claude", login, str(req.get("model")), usage["input_tokens"], 90, 10 + n, 1 if mode in ("cut", "slow", "late") else usage["output_tokens"], 15000 + n)
    end = {**usage, **dict.fromkeys(("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens") if n % 2 else (), 0), "cache_creation": {"ephemeral_5m_input_tokens": 0, "ephemeral_1h_input_tokens": 0}}      # like claude, box must ignore them
    msg = {"id": "msg_%x" % time.time_ns(), "type": "message", "role": "assistant", "model": req.get("model"), "content": [block], "stop_reason": stop,
           "stop_sequence": None, "usage": usage}
    if not req.get("stream"):
        return "application/json", json.dumps(msg).encode()
    start, delta = ({**block, "input": {}}, {"type": "input_json_delta", "partial_json": json.dumps(block.get("input"))}) \
        if stop == "tool_use" else ({"type": "text", "text": ""}, {"type": "text_delta", "text": block.get("text")})
    return "text/event-stream", sse([
        {"type": "message_start", "message": {**msg, "content": [], "stop_reason": None, "usage": begin}},
        {"type": "content_block_start", "index": 0, "content_block": start},
        {"type": "content_block_delta", "index": 0, "delta": delta}, {"type": "content_block_stop", "index": 0},
        {"type": "message_delta", "delta": {"stop_reason": stop, "stop_sequence": None}, "usage": end}, {"type": "message_stop"}])


def codex(req, login, mode, compact):
    items, names = req["input"], [t.get("name") for t in req.get("tools") or []]
    users = [i for i in items if i.get("role") == "user"]
    run = re.findall(r"RUN\[(.*?)\]", "\n".join(texts(users[-1]["content"])) if users else "")
    n, i = "%d" % len(items), next(number)
    new, write, cached, out = 200 + i, 30 + i % 5, 9000 + i, 40 + i % 9
    usage = {"input_tokens": new + write + cached, "input_tokens_details": {"cached_tokens": cached, "cache_write_tokens": write,
             "cache_write_tokens_details": {"ttl_30m_tokens": write - 20, "ttl_12h_tokens": 20}}, "output_tokens": out,
             "output_tokens_details": {"reasoning_tokens": 7}, "total_tokens": new + write + cached + out}
    if mode not in ("cut", "slow", "broken"):      # the service reports only at the end
        report("codex", login, str(req.get("model")), new, write - 20, 20, out, cached)
    if compact:
        return "application/json", json.dumps({"id": "resp_" + n, "object": "response.compaction", "output": [{"type": "compaction", "encrypted_content": "x"}], "usage": usage}).encode()
    if run and not str(items[-1].get("type")).endswith("_output"):
        if "exec_command" in names:
            item = {"type": "function_call", "call_id": "c" + n, "name": "exec_command", "arguments": json.dumps({"cmd": run[-1]})}
        elif "shell_command" in names:
            item = {"type": "function_call", "call_id": "c" + n, "name": "shell_command", "arguments": json.dumps({"command": run[-1]})}
        else:   # code mode: one custom tool that takes JavaScript
            item = {"type": "custom_tool_call", "call_id": "c" + n, "name": "exec", "input": "const r = await tools.exec_command({cmd: %s}); text(r.output);" % json.dumps(run[-1])}
    else:
        item = {"type": "message", "role": "assistant", "id": "msg_" + n, "content": [{"type": "output_text", "text": "mock: %s says %d" % (login, len(users))}]}
    return "text/event-stream", sse([
        {"type": "response.created", "response": {"id": "resp_" + n, "model": str(req.get("model"))}}, {"type": "response.output_item.done", "item": item},
        {"type": "response.completed", "response": {"id": "resp_" + n, "output": [{"text": "x" * 5000000 if mode == "huge" else ""}], "usage": usage,
                                                    "tool_usage": {"image_gen": {"input_tokens": 999999, "output_tokens": 999999}}, "metadata": {}}}])


def opencode(req, login, mode, kind):
    """The four kinds of answers of OpenCode, each with the common block that has the tokens and the cost."""
    i, model = next(number), str(req.get("model"))
    messages = req.get("messages") or req.get("input") or []
    users = [m for m in messages if isinstance(m, dict) and (m.get("role") == "user" or m.get("type") == "user_input")]
    run = re.findall(r"RUN\[(.*?)\]", json.dumps(users[-1])) if users else []
    text = "mock: %s says %d" % (login, len(users))
    new, write, long, cached, out = 200 + i, 20, 5 if kind == "messages" else 0, 9000 + i, 40 + i % 9
    block = {} if mode == "plain" else {"cost": 0, "opencode": {"billing_source": "go", "list_cost": 0.01, "tokens": {
        "input": new, "output": out, "reasoning": 7, "cache_read": cached, "cache_write_5m": write, "cache_write_1h": long}}}
    if mode == "plain":
        new, write, long = new + write + long, 0, 0      # these kinds do not tell writes apart
    if not login.endswith("Guess"):      # of that account the answers tell no numbers, so botbox has to guess
        report("opencode", login, model, new, write, long, out, cached)
    # "CALL[<tool> <json>]" in a prompt makes the model call that tool once, also one that it was not offered; then it says what came back.
    # "ASK[<bot>: <question>]" does that with the tool of the bot template waiter. A bot that is asked "REPLY(x)" answers "ANSWER(x)", and the
    # one that hears this passes it on. Only for the kind of answers that Claude has.
    said = "\n".join(texts(users[-1].get("content"))) if users else ""
    call = re.findall(r"CALL\[(\w+) (\{.*?\})\]", said) or [("bots_ask_bot", json.dumps({"bot": b, "question": q})) for b, q in re.findall(r"ASK\[(\w+): (.*?)\]", said)]
    mail = re.search(r"orchestration reply --id (msg_\w+)", said)
    if "ANSWER(" in said:
        text, call = "mock: passed on " + " ".join(sorted(set(re.findall(r"ANSWER\(.*?\)", said)))), None
        if any(t.get("name") == "customer_send_message" for t in req.get("tools") or []):      # as SOUL.md of the waiter says
            call = [("customer_send_message", json.dumps({"text": text}))]
    elif mail and "REPLY(" in said:
        call = [("shell", json.dumps({"command": "orca-ide orchestration reply --id %s --body '%s'" % (mail[1], " ".join("ANSWER(%s)" % x for x in re.findall(r"REPLY\((.*?)\)", said)[-1:])), "description": "mock"}))]
    back = [r for r in (messages[-1].get("content") or []) if isinstance(r, dict) and r.get("type") == "tool_result"] if messages and kind == "messages" else []
    names = sorted(set(re.findall(r"(?:only|more)-[AB]", json.dumps(req))))
    if names:
        print("names", *names, flush=True)
    if "<orca-first-run>" in json.dumps(req):
        print("first-run", " ".join(said.split())[-80:], flush=True)
    if call or back:
        print("offered", *sorted(t.get("name") or t["function"]["name"] for t in req.get("tools") or []), flush=True)
    if back:
        text, call = "mock: the tool said " + "\n".join("\n".join(texts(r.get("content"))) for r in back), None
    if kind == "completions":
        usage = {"prompt_tokens": new + write + long + cached, "completion_tokens": out, "prompt_tokens_details": {"cached_tokens": cached}, **block}
        tool = next((t["function"]["name"] for t in req.get("tools") or [] if t["function"]["name"] in ("shell", "bash")), None)
        if run and tool and messages[-1].get("role") != "tool":
            delta, stop = {"role": "assistant", "tool_calls": [{"index": 0, "id": "c%d" % i, "type": "function", "function": {"name": tool, "arguments": json.dumps({"command": run[-1], "description": "mock"})}}]}, "tool_calls"
        else:
            delta, stop = {"role": "assistant", "content": text}, "stop"
        chunk = {"id": "x", "object": "chat.completion.chunk", "created": 1, "model": "vendor/" + model}
        events = [{**chunk, "choices": [{"index": 0, "delta": delta, "finish_reason": None}]}, {**chunk, "choices": [{"index": 0, "delta": {}, "finish_reason": stop}]}]
        if (req.get("stream_options") or {}).get("include_usage") and mode != "cut":
            events.append({**chunk, "choices": [], "usage": usage})
        return b"".join(b"data: " + json.dumps(e).encode() + b"\n\n" for e in events[:1 if mode == "cut" else None]) + b"data: [DONE]\n\n" * (mode != "cut")
    if kind == "responses":
        usage = {"input_tokens": new + write + long + cached, "input_tokens_details": {"cached_tokens": cached}, "output_tokens": out, "total_tokens": new + write + long + cached + out, **block}
        item = {"type": "message", "role": "assistant", "id": "msg_%d" % i, "status": "completed", "content": [{"type": "output_text", "text": text, "annotations": []}]}
        response = {"id": "resp_%d" % i, "object": "response", "created_at": 1, "model": model, "output": []}
        events = [{"type": "response.created", "response": response}, {"type": "response.output_item.added", "output_index": 0, "item": {**item, "content": []}},
                  {"type": "response.output_text.delta", "item_id": item["id"], "output_index": 0, "content_index": 0, "delta": text}, {"type": "response.output_item.done", "output_index": 0, "item": item},
                  {"type": "response.completed", "response": {**response, "status": "completed", "output": [item], "usage": usage}}]
    elif kind == "messages":
        usage = {"input_tokens": new, "cache_creation_input_tokens": write + long, "cache_read_input_tokens": cached, "output_tokens": out}
        start, delta, stop = ({"type": "tool_use", "id": "toolu_%d" % i, "name": call[-1][0], "input": {}}, {"type": "input_json_delta", "partial_json": call[-1][1]}, "tool_use") \
            if call else ({"type": "text", "text": ""}, {"type": "text_delta", "text": text}, "end_turn")
        events = [{"type": "message_start", "message": {"id": "msg_%d" % i, "type": "message", "role": "assistant", "model": model, "content": [], "stop_reason": None, "usage": {**usage, "output_tokens": 1}}},
                  {"type": "content_block_start", "index": 0, "content_block": start}, {"type": "content_block_delta", "index": 0, "delta": delta},
                  {"type": "content_block_stop", "index": 0}, {"type": "message_delta", "delta": {"stop_reason": stop, "stop_sequence": None}, "usage": {**usage, **block}}, {"type": "message_stop"}]
    else:
        usage = {"total_input_tokens": new + write + long + cached, "total_cached_tokens": cached, "total_output_tokens": out - 7, "total_thought_tokens": 7, **block}
        events = [{"event_type": "interaction.created", "interaction": {"id": "i%d" % i, "model": model, "status": "in_progress"}}, {"event_type": "step.start", "index": 0, "step": {"type": "model_output", "content": []}},
                  {"event_type": "step.delta", "index": 0, "delta": {"type": "text", "text": text}}, {"event_type": "step.stop", "index": 0},
                  {"event_type": "interaction.completed", "interaction": {"id": "i%d" % i, "model": model, "status": "completed", "usage": usage}}]
    return b"".join(("event: %s\ndata: %s\n\n" % (e.get("type") or e["event_type"], json.dumps(e))).encode() for e in events)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def do_GET(self):
        kind, _, n = self.path[1:].partition("/")
        self.send_response(200)
        if self.path == "/oc/go/v1/usage" and "Go" in (self.headers.get("authorization") or ""):
            body = json.dumps({"usage": {k: {"status": "ok", "percent": p, "resetsAt": "2033-04-28T00:00:00.000Z"} for k, p in (("rolling", 30), ("weekly", 100), ("monthly", 50))}}).encode()
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            return self.wfile.write(body)
        self.end_headers()
        self.close_connection = True
        try:
            while kind == "drip":      # until the other side goes away
                self.wfile.write(b"x")
                time.sleep(0.1)
            self.wfile.write(bytes(int(n or 0)))
        except OSError:
            print(kind, "ended", flush=True)

    def do_POST(self):
        mode = self.headers.get("x-mock")
        if mode == "too-large":     # answers and hangs up without reading the request
            self.close_connection = True
            return self.send_error(413, "mock: too large")
        req = json.loads(self.rfile.read(int(self.headers.get("content-length") or 0)))
        path, h = self.path.split("?")[0], self.headers
        login = h.get("chatgpt-account-id") or h.get("x-api-key") or (h.get("authorization") or "none").rpartition("-")[2]
        oc = path.startswith("/oc/")
        good = login.startswith("opencodeGo" if path.startswith("/oc/go/") else "opencodeZen") and h.get("x-opencode-session") if oc else "oauth-2025-04-20" in (h.get("anthropic-beta") or "") if path.startswith("/v1") else h.get("chatgpt-account-id")
        print(path, login, "key-leaked" if "x-box-key" in h or re.search(r"\.[0-9a-f]{48}", str(h)) or "botbox" in str(h.get("authorization")) else "clean", flush=True)
        if not good or login == "bad":
            code, kind, body = 401, "application/json", b'{"type":"error","error":{"type":"authentication_error","message":"mock: bad login"}}'
        elif mode == "used-up":
            code, kind, body = 429, "application/json", b'{"type":"error","error":{"type":"rate_limit_error","message":"mock: used up"}}'
        elif oc:
            code, kind, body = 200, "text/event-stream", opencode(req, login, mode, path.rpartition("/")[2])
        elif path.endswith("count_tokens"):
            code, kind, body = 200, "application/json", b'{"input_tokens":10}'
        else:
            code, (kind, body) = 200, claude(req, login, mode) if path.startswith("/v1") else codex(req, login, mode, path.endswith("compact"))
        time.sleep(mode == "late")
        self.send_response(code)
        size = len(body)
        if oc:
            size = len(body) + (mode == "cut")
        elif mode in ("cut", "broken", "huge"):
            cut = body.index(b"event: message_delta" if path.startswith("/v1") else b"event: response.completed")
            body = {"cut": body[:cut], "broken": b"\xff\x00{" + body[:cut + 60] + b"\n\n", "huge": b"data: " + b"x" * 90000000 + b"\n\n" + body}[mode]
            size = len(body) + (mode == "cut")      # hangs up one byte early
        if "gzip" in h.get("accept-encoding", "") and mode is None:
            body = gzip.compress(body)
            size = len(body)
            self.send_header("Content-Encoding", "gzip")
        for k, v in (("Content-Type", kind), ("Content-Length", str(size)), *({} if oc else QUOTA["claude" if path.startswith("/v1") else "codex"]).items()):
            self.send_header(k, "1.00" if mode == "used-up" and k.endswith("7d-utilization") else v)
        self.end_headers()
        self.close_connection = mode is not None
        if mode in ("slow", "late"):
            self.wfile.write(body[:body.index(b"\n\n") + 2])
            time.sleep(2)
        else:
            self.wfile.write(body)


ThreadingHTTPServer.request_queue_size = 64
ThreadingHTTPServer(("0.0.0.0", 8000), Handler).serve_forever()
