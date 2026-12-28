# Part of run.sh: the bot templates, on a project f of its own. "inside" runs a script there; these are what a person does in Orca.
LIB='set -eo pipefail; W=~/.orca/bots/waiter; cd ~; no() { ! "$@"; }
  rpc() { node -e '\''const { transports, authToken } = JSON.parse(require("fs").readFileSync(process.env.HOME + "/.config/orca/orca-runtime.json")); let t = "";
    const s = require("net").connect(transports.find(t => t.kind === "unix").endpoint, () => s.write(JSON.stringify({ id: "t", authToken, method: process.argv[1], params: JSON.parse(process.argv[2]) }) + "\n"));
    s.on("data", d => { t += d; for (const l of t.split("\n").slice(0, -1)) { const r = JSON.parse(l); if (r.id === "t") { console.log(JSON.stringify(r.ok ? r.result : r)); process.exit(r.ok ? 0 : 1); } } });'\'' "$1" "${2:-{\}}"; }
  bot() { rpc bots.list | jq -ce --arg n "$1" ".bots[] | select(.name == \$n)"; }
  id() { bot "$1" | jq -r .id; }
  new() { rpc bots.session.start "{\"botId\":\"$(id waiter)\"}" | grep -oE "[0-9a-f-]{36}" | head -1; }      # another chat, as for another customer
  chat() { orca-ide agent read "orca_session_id:$1" --limit "${2:-1}"; }
  say() { orca-ide agent send "orca_session_id:$1" "$2" --json >/dev/null; }
  # hears <chat> <text> [messages]: waits for it in the last message, or in so many. Orca can add a message at any time.
  hears() { local i; for i in $(seq 80); do [[ "$(chat "$1" "${3:-1}")" != *"$2"* ]] || return 0; sleep 0.5; done; echo "wanted: $2; got: $(chat "$1")"; return 1; }
  delete() { rpc bots.delete "{\"botId\":\"$(id waiter)\",\"deleteFolder\":true}"; }
  closed() { no grep Mobile <<< "$(orca-ide pair devices)" && [ ! -e .config/orca/box-device ]; }      # an import had access like the phone of the owner: it is gone
  complete() { closed && [ ! -s .config/orca/box-bots ] && cmp $W/SOUL.md /opt/box/bots/waiter/SOUL.md && cmp $W/opencode.json /opt/box/bots/waiter/opencode.json && bot waiter | jq -e ".lookAround.on == false and .tidyUp.on == false"; }
'
inside() { dev f "$LIB$(cat)"; }
until_complete() { local i; for i in $(seq 90); do inside <<< complete >/dev/null 2>&1 && return; sleep 1; done; inside <<< complete; }
bots() {
  BOX_MEMORY=8g ./box add f >/dev/null 2>&1      # every open chat with opencode takes 270 MB
  ok "a new project gets a waiter, with its model" eval 'until_complete && inside <<< "bot waiter | jq -e \".launch.model == \\\"opencode/claude-haiku-5-5\\\"\""'
  ok "a second import changes nothing and says so, also after one that was interrupted before there was this bot" eval 'inside <<< "echo mine >> \$W/SOUL.md; echo waiter new:1 > .config/orca/box-bots" && has "already a bot waiter; nothing was changed" ./box bot f waiter && inside <<< "tail -1 \$W/SOUL.md | grep -x mine"'
  ok "it can use no other tool, whatever a visitor says" inside <<'E'
c=$(new); n=0; for t in 'shell {"command":"touch /tmp/pwned","description":"x"}' 'read {"path":"/etc/passwd"}' 'write {"path":"/tmp/pwned","content":"x"}' 'edit {"path":"may-ask.txt","oldString":"a","newString":"b"}' \
  'glob {"pattern":"*"}' 'grep {"pattern":"key"}' 'webfetch {"url":"http://proxy:8080"}' 'websearch {"query":"x"}' 'subagent {"prompt":"x"}' 'skill {"name":"x"}' 'execute {"code":"1"}' 'customer_send_message {"text":"x"}'; do
  say $c "CALL[$t]"; n=$((n + 1)); for i in $(seq 80); do [ "$(chat $c 99 | grep -c "No tool named")" -lt $n ] || break; sleep 0.25; done; [ "$(chat $c 99 | grep -c "No tool named")" -ge $n ] || { echo "$t"; chat $c; exit 1; }; done; [ ! -e /tmp/pwned ]
E
  ok "it is offered only the two for asking bots" eval '[ "$(docker logs "$P-mock" 2>&1 | grep "^offered .*bots_" | sort -u)" = "offered bots_ask_bot bots_list_bots" ]'
  docker exec -i -u dev "$P-f" node - >/dev/null 2>&1 <<'E'      # more bots, as the owner makes them
const S = "/opt/Orca/resources/app.asar.unpacked/out/shared/remote-runtime/", { sendRemoteRuntimeRequestOnSocket: send } = require(S + "requests/remote-runtime-request-socket.js"), x = require("child_process").execFileSync;
const { parsePairingCode } = require(S + "pairing/pairing.js"), { pairedRuntimeConnectionFromOffer: to } = require(S + "pairing/paired-runtime-connection.js");
const offer = JSON.parse(x("orca-ide", ["pair", "--mobile", "--address", "127.0.0.1:6768", "--json"])).result;
(async () => { for (const name of ["Seller", "Private"]) await send(to(parsePairingCode(offer.pairingUrl)), "bots.create", { name, takingOver: true, agent: "opencode", launch: { model: "opencode/claude-haiku-5-5" } }, 15000);
  x("orca-ide", ["pair", "revoke", offer.deviceId]); process.exit(); })();
E
  ok "it asks another bot and passes the answer on; of two customers at once each gets only their own" inside <<'E'
a=$(new); say $a hi; hears $a says; b=$(new); say $b hi; hears $b says; [ $a != $b ]; say $a "ASK[Seller: price for A? REPLY(only-A)]"; say $b "ASK[Seller: price for B? REPLY(only-B)]"; hears $a "passed on ANSWER(only-A)"; hears $b "passed on ANSWER(only-B)"
say $a "ASK[Seller: and more? REPLY(more-A)]"; hears $a "passed on ANSWER(more-A)"; no grep only-B <<< "$(chat $a 99)"; no grep -E "(only|more)-A" <<< "$(chat $b 99)"
got=$(for c in $(orca-ide bot chats --bot Seller --all --json | jq -r ".result.chats[].id"); do chat $c 99 | grep -oE "(only|more)-[AB]" | sort -u | xargs; done | grep . | sort); echo "chats of Seller: $got"; [ "$got" = $'more-A only-A\nonly-B' ]
E
  mixed() { docker logs "$P-mock" 2>&1 | grep -E "^names .*-A.*-B"; }      # requests to the model with something of both customers, wherever Orca put it
  ok "nothing of one customer is in what the model gets for the other" eval 'docker logs "$P-mock" 2>&1 | grep -x "names more-A only-A" >/dev/null && no mixed'      # not grep -q: it stops reading, docker logs fails, and with pipefail the check too
  ok "it may ask only the bots that the owner writes in may-ask.txt" inside <<'E'
echo Seller >> $W/may-ask.txt; c=$(new); say $c "CALL[bots_list_bots {}]"; hears $c Seller; no grep Private <<< "$(chat $c)"; say $c "ASK[Private: hi]"; hears $c "no such bot"
E
  # A package can give its bots a server of its own, here "customer". Without it the waiter is as above: the answer is its last message.
  docker exec -i -u dev "$P-f" sh -c 'cat > ~/customer.js' <<'E'
require("readline").createInterface({ input: process.stdin }).on("line", l => { const { id, method, params: p } = JSON.parse(l), tool = name => ({ name, description: name, inputSchema: { type: "object", properties: { text: { type: "string" } } } });
  if (method === "tools/call") require("fs").appendFileSync(process.env.HOME + "/sent", p.name + " " + p.arguments.text + "\n");
  if (id !== undefined) console.log(JSON.stringify({ jsonrpc: "2.0", id, result: method === "initialize" ? { protocolVersion: p.protocolVersion, capabilities: { tools: {} }, serverInfo: { name: "customer", version: "1" } } : method === "tools/list" ? { tools: [tool("send_message"), tool("other")] } : { content: [{ type: "text", text: "delivered" }] } })); });
E
  ok "with a tool send_message it can use that too, but no other of the same server, and answers with it" inside <<'E'
: > $W/may-ask.txt; f=$W/.orca/bot-tools.json; jq '.servers += [{name: "customer", command: "node", args: ["/home/dev/customer.js"]}]' $f > /tmp/t; cp /tmp/t $f; c=$(new); say $c 'CALL[customer_send_message {"text":"hello"}]'; hears $c "the tool said delivered"
say $c 'CALL[customer_other {"text":"no"}]'; hears $c "No tool named"; say $c "ASK[Seller: price? REPLY(sent)]"; for i in $(seq 80); do ! grep -q "ANSWER(sent)" ~/sent || break; sleep 0.5; done; cat ~/sent; [ "$(cat ~/sent)" = $'send_message hello\nsend_message mock: passed on ANSWER(sent)' ]
E
  # An import that ends when Orca has made the bot, but before its answer is there. The hook stands between bots.js and Orca, so this is always at the same place.
  inside <<< delete >/dev/null; docker exec -i -u dev "$P-f" sh -c 'cat > /tmp/hook.js' <<'E'
const M = require("module"), load = M._load; M._load = function (name) { const r = load.apply(this, arguments); return !String(name).endsWith("remote-runtime-request-socket.js") ? r : { ...r, sendRemoteRuntimeRequestOnSocket: async (to, method, ...rest) => {
  const answer = await r.sendRemoteRuntimeRequestOnSocket(to, method, ...rest); if (method !== "bots.create") return answer; require("fs").writeFileSync("/tmp/cut", ""); process.kill(process.pid, "SIGTERM"); return new Promise(() => {}); } }; };
E
  ok "an import that is ended right after Orca made the bot leaves no access behind" inside <<< '! node -r /tmp/hook.js /opt/box/bots.js add waiter; [ -e /tmp/cut ]; id waiter; closed; no complete'
  ok "and the next one completes the bot" eval './box bot f waiter && inside <<< complete'
  ./box rm f >/dev/null 2>&1; rm -r "$W"/backups/f-*
}
