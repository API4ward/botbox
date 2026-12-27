#!/bin/bash
# End-to-end test with fake accounts and a fake upstream. Needs Docker; touches only what it creates. tests/host.sh is the part without Docker.
# Several copies can run side by side: give each its own BOX_PREFIX, BOX_NET and BOX_PORT.
set -uo pipefail; cd "$(dirname "$0")/.."
export BOX_PREFIX=${BOX_PREFIX:-pbx-test} BOX_NET=${BOX_NET:-10.88.90} BOX_PORT=${BOX_PORT:-17190} BOX_SERVE=no BOX_MIRROR=${BOX_MIRROR:-cn} BOX_MEMORY=3g BOX_METER=9999
D=$PWD P=$BOX_PREFIX; . ./platform.sh; . tests/common.sh; MOCK=$BOX_NET.3; F=$((BOX_PORT + 150))      # F: the first of the ports to forward

# Before anything is created or cleaned up: names, ports and network must be free, or two runs would destroy each other.
stop() { echo "tests: $*; nothing was started. Choose another BOX_PREFIX, BOX_NET and BOX_PORT." >&2; exit 1; }
used=$(docker ps -a --format '{{.Names}}'; docker volume ls -q; docker network ls --format '{{.Name}}'; docker images --format '{{.Repository}}') || stop "Docker does not answer"
used=$(grep -E "^$P(-|\$)" <<< "$used" | sort -u | xargs); [ -z "$used" ] || stop "another run uses the name $P, or left these behind: $used"
used=$(listening | awk -v a="$BOX_PORT" -v f="$F" '$1 >= a && $1 < a + 10 || $1 >= f && $1 < f + 6' | sort -u | xargs) || stop "cannot list the ports in use"; [ -z "$used" ] || stop "these ports are taken: $used"
used=$(docker network create --subnet "$BOX_NET.0/24" "$P" 2>&1) || stop "the network $BOX_NET.0/24 is taken: $used"
docker network rm "$P" >/dev/null

W=$(mktemp -d /tmp/pbx-test.XXXXXX); echo $$ > "$W/pid"
echo "To stop this run, and only this one: kill \$(cat $W/pid)"
export BOX_ACCOUNTS=$W/accounts BOX_PROJECTS=$W/projects BOX_BACKUPS=$W/backups BOX_USAGE=$W/usage CLAUDE_UPSTREAM=http://$MOCK:8000 CODEX_UPSTREAM=http://$MOCK:8000/codex OPENCODE_UPSTREAM=http://$MOCK:8000/oc

below() { local c; for c in $(pgrep -P "$1"); do echo "$c"; below "$c"; done; }      # all processes that process $1 started
cleanup() {
  local c i; trap '' INT TERM HUP; c=$(below $$)      # first the parts that still run, or they would create things again
  [ -z "$c" ] || { kill $c; for i in $(seq 200); do kill -0 $c || break; sleep 0.1; done; } 2>/dev/null
  for n in a b c d e f g h i j; do [ ! -d "$W/projects/$n" ] || ./box rm "$n" >/dev/null 2>&1; done
  docker rm -f "$P-proxy" "$P-mock" "$P-disk" >/dev/null 2>&1; docker volume rm "$P-disk" >/dev/null 2>&1; docker network rm "$P" >/dev/null 2>&1; docker rmi "$P" >/dev/null 2>&1; chmod -R u+w "$W"; rm -rf "$W"
  c=$(docker ps -a --filter "name=^$P-" --format '{{.Names}}' 2>&1 | xargs); [ -z "$c" ] || echo "tests: not cleaned up, and Docker starts it again with the next start: $c" >&2      # Docker was closed, for example
}
trap cleanup EXIT; trap 'echo "stopped, cleaning up"; exit 130' INT TERM HUP
dev() { docker exec -u dev "$P-$1" bash -c "$2"; }
login() {   # login <codex account> <account id> <seconds valid>: write a fake ChatGPT login the way codex does, by renaming
  local d=$W/accounts/codex/$1 exp; exp=$(printf '{"exp":%d}' $(($(date +%s) + $3)) | base64 | tr -d '=\n'); mkdir -p "$d"
  printf '{"tokens":{"access_token":"x.%s.x","account_id":"%s"}}' "$exp" "$2" > "$d/new"; mv "$d/new" "$d/auth.json"; }
answers() { local i; for i in $(seq 40); do curl -fsm2 -o /dev/null "http://127.0.0.1:$(cat "$W/projects/$1/port")/web-index.html" && return; sleep 0.5; done; return 1; }
claude() { dev "$1" 'cd ~/project; claude --dangerously-skip-permissions -p "'"$2"'" </dev/null'; }
codex() { dev "$1" 'cd ~/project; codex exec --skip-git-repo-check "'"$2"'" </dev/null'; }
opencode() { dev "$1" 'cd ~/project; timeout 60 opencode run '"${3:-}"' "'"$2"'" </dev/null'; }
enter() {   # enter <account> <zen|go> <key>: ./box login opencode, typed by a person; what the terminal shows goes to $W/shown
  local q=("zen or go: " "$2"); [ "$2" = x ] || q+=("not shown" "$3"); typed "$W/shown" "${q[@]}" -- ./box login opencode "$1"; }
WEB='cd ~; export AGENT_BROWSER_EXECUTABLE_PATH=/opt/google/chrome/chrome AGENT_BROWSER_ARGS=--no-sandbox; w() { timeout 30 /opt/Orca/resources/agent-browser-linux-*[46] "$@"; }; trap "w close" EXIT
    web() { w open "$(orca-ide pair --address 127.0.0.1:6768 | grep web-index.html)" && w wait --text "$1"; }      # web <text>: open Orca and wait until it shows the text
    another() { w click "button[aria-label^=\"New bot\"]" && w find role menuitem click --name "New bot" && w wait "[role=dialog] input" && w find label Name fill "$1" --exact && w wait "[role=dialog] button[aria-label^=\"Select agent\"]:enabled"; }
    prefer() { w click "button[aria-label=Settings]" && w wait "[role=menuitem]" && w find role menuitem click --name Settings --exact && w wait --text "Back to app" && w find role button click --name Agents --exact && w wait "[role=combobox]" && sleep 1 &&
      w find role combobox click --name "Default agent" && w wait "[role=option]" && w find role option click --name "$1" --exact && sleep 0.5 && w find text "Back to app" click && w wait "button[aria-label^=\"New bot\"]"; }      # as the default of this browser
    talk() { local c t="[role=textbox]:not([aria-label=\"Terminal input\"])"; for i in $(seq 40); do c=$(orca-ide bot chats --bot "$1" --json | jq -r ".result.chats[] | select(.home).id"); [ -z "$c" ] || break; sleep 0.25; done
      w wait "[data-bot-sidebar-chat=\"$c\"]" && w click "[data-bot-sidebar-chat=\"$c\"]" && w wait "$t" && sleep 2 && w click "$t"; }      # the Home Chat of this bot: every bot has one, and their order changes
    listed() { for i in $(seq 40); do orca-ide bot list | grep "$1" && return; sleep 0.25; done; orca-ide bot list; return 1; }
    '      # for a browser in the project
offers() { local got; got=$(dev "$1" 'orca-ide agent installed --json' | jq -r '[.. | strings | select(IN("claude", "codex", "opencode"))] | unique | join(" ")'); [ "$got" = "$2" ] || { echo "offered in $1: $got"; return 1; }; }      # offers <project> <agents>
ctrl_c() { local r=0; rm -f "$W/begun" "$W/rc"; (terminal perl -e '$SIG{INT} = "DEFAULT"; open F, ">", shift; close F; exec @ARGV' "$W/begun" "${@:2}") < <(until [ -e "$W/begun" ]; do sleep 0.02; done; sleep "$1"; printf '\003'; sleep 1) || r=$?; [ ! -s "$W/rc" ] || r=$(cat "$W/rc"); return $r; }      # ctrl_c <seconds> <command>: as a person does it; a run started with & ignores Ctrl-C
gone() { [ ! -d "$W/projects/$1" ] && no docker volume inspect "$P-$1" && [ -z "$(docker ps -aq --filter "volume=$P-$1")" ]; }
reach() { dev "$1" "timeout 5 bash -c 'exec 3<>/dev/tcp/$2/$3'"; }

asks() { dev "$1" "curl -sm5 -o /dev/null http://$2:$3/"; }      # needs an answer, because Clash's fake-IP opens a connection to any name
begun() { local i; for i in $(seq 200); do [ ! -e "$W/projects/$1/unfinished" ] || break; sleep 0.1; done; sleep 0.5; }      # until "add" creates project $1
blocked() { local b; b=$(./box ls --json | jq -r --arg p "$1" '.projects[] | select(.name == $p).blocked | join(" ")'); [ "$b" = "$2" ] || { echo "blocked in $1: $b"; return 1; }; }      # blocked <project> <limits>: as ls --json says
soon() { local i; for i in $(seq 40); do "$@" && return; sleep 0.25; done; return 1; }
recorded() {   # recorded <project or *> <claude|codex|opencode|traffic>: counted, cache reads
  cat "$W"/usage/$1.*.json | jq -rs --arg k "$2" '[.[].days[] | to_entries[] | select(.key | startswith($k) and . != "opencode Guess").value] | "\(map(.[:3][]) | add // 0) \(map(.[3]) | add // 0)"'; }

# --- set up: one project from a folder that has logins in its git settings, one empty project
mkdir -p "$W"/accounts/claude/{A,B,"A copy"} "$W/src"; echo sk-ant-oat01-fake-claudeA > "$W/accounts/claude/A/oauth_token"; echo sk-ant-oat01-fake-claudeB > "$W/accounts/claude/B/oauth_token"
login A codexA 9999; login B codexB 9999
(cd "$W/src" && git init -q && echo hi > 'a file' && git add . && git -c user.name=t -c user.email=t@t commit -qm one && git clone -q --bare . bare.git && git init -q sub &&
  git remote add origin https://me:TOPSECRET@example.com/x.git && git remote add slash https://me:p/TOPSECRET@example.com/y.git && git remote add ssh ssh://git:TOPSECRET@example.com/z.git &&
  git config http.extraheader 'AUTHORIZATION: basic TOPSECRET' && git config credential.helper 'store --file=TOPSECRET' && git config url.https://TOPSECRET@github.com/.insteadOf https://github.com/ &&
  git -C bare.git config remote.origin.url HTTPS://TOPSECRET@example.com/b.git && printf '[sendemail]\n\tsmtpPass = "a\\\nTOPSECRET"\n# TOPSECRET\n' >> sub/.git/config && echo TOPSECRET > .git/credentials &&
  git config pull.rebase true && cp .git/config .git/config.lock && git worktree add -q .claude/worktrees/w1 -b w1 && git worktree add -q ../outside -b w2 && git worktree lock ../outside && git worktree lock .claude/worktrees/w1 &&
  sed '$s|$| pull https://me:TOPSECRET@example.com/x.git|' .git/logs/HEAD > "$W/head" && mv "$W/head" .git/logs/HEAD &&
  printf 'bare.git\nsub\nro\n.claude\n' > .git/info/exclude && mkdir -p ro/1 ro/2 ro/3 && touch ro/1/f ro/2/f ro/3/f && chmod 555 ro/? && chmod -R a-w .git)
ok "usage without projects" eval '[ "$(./box usage 2>&1)" = "nothing used in the last 7 days or this month" ]'
ok "ls --json without projects, and without Docker" eval '[ "$(./box ls --json)" = "{\"projects\":[]}" ] && no env DOCKER_HOST=unix:///nowhere ./box ls --json 2>/dev/null && [ -z "$(DOCKER_HOST=unix:///nowhere ./box ls --json 2>/dev/null)" ]'
ZEN=sk-fake-1234567890-opencodeZenA GO=sk-fake-1234567890-opencodeGoB
ok "the opencode login refuses wrong input" eval 'has "nothing was saved" enter A x && has "nothing was saved" enter A zen "too short" && no ls "$W/accounts/opencode/A/auth.json"'
ok "it saves a key for the owner only, and does not show it" eval 'has "saved " enter A zen "$ZEN" && no grep -q opencodeZen "$W/shown" && [ "$(jq -r .service,.key "$W/accounts/opencode/A/auth.json" | xargs)" = "zen $ZEN" ] && [ -z "$(find "$W/accounts/opencode" -perm +077 2>/dev/null || find "$W/accounts/opencode" -perm /077)" ]'
docker build -q -t "$P" - <<< $'FROM scratch\nLABEL old=1' >/dev/null
ok "up replaces an outdated image" ./box up
cp tests/mock.py "$W"      # Docker Desktop may not share the folder of a git worktree
docker run -d --name "$P-mock" --network "$P" --ip "$MOCK" -v "$W/mock.py:/mock.py:ro" --entrypoint /mock.py "$P" >/dev/null
ok "add from a folder prints a link" has "web-index.html#" ./box add a "$W/src" &
ok "add an empty project at the same moment" has "web-index.html#" ./box add b & wait

# --- the project's files, tools and conversations
files() {
  ok "files belong to dev, no login came along" dev a 'cd ~/project && test -z "$(find . ! -user dev)" && test -f "a file" && test -f ro/3/f && test -w .git/config && git status --short | wc -l | grep -qx 0 && ! grep -r TOPSECRET ~ &&
    test "$(git remote -v | grep fetch | cut -f2)" = "$(printf "https://example.com/%s (fetch)\n" x.git y.git; echo "ssh://git@example.com/z.git (fetch)")" && git -C bare.git log --oneline'
  ok "worktrees inside the folder work, others are forgotten" dev a 'cd ~/project && test "$(git -C .claude/worktrees/w1 status -sb)" = "## w1" && test "$(git worktree list | wc -l)" = 2 && test "$(git config pull.rebase)" = true && grep -q "pull https://example.com/x.git" .git/logs/HEAD'
  ok "Orca offers the three tools that have a login" soon offers a "claude codex opencode"
  local s g; for g in claude codex opencode; do for s in chat terminal; do
    ok "Orca starts a $g $s" dev a "orca-ide agent launch --agent $g --surface $s --worktree path:/home/dev/project --prompt hello --json | jq -e .ok"; done; done
  turns() { local i; for i in $(seq 30); do [ "$(dev a 'orca-ide agent list' | grep -cE 'last reply: mock: (claude|codex|opencodeZen)A says')" = 6 ] && return; sleep 1; done; dev a 'orca-ide agent list'; return 1; }
  ok "all six answered with account A" turns
  ok "claude runs a command with a long output" claude a 'RUN[echo yes > made-by-claude; seq 1 60000]'; ok "codex runs a command" codex a 'RUN[echo yes > made-by-codex]'
  ok "opencode runs a command" opencode a 'RUN[echo yes > made-by-opencode]' '-m opencode/kimi-k3'
  ok "all commands ran" dev a 'cd ~/project && grep yes made-by-claude made-by-codex made-by-opencode'
  ok "claude: continue, compact, continue" dev a 'cd ~/project; claude -c -p two </dev/null && claude -c -p /compact </dev/null && claude -c -p three </dev/null | grep "mock: claudeA"'
  ok "codex: resume" dev a 'cd ~/project; codex exec resume --last --skip-git-repo-check two </dev/null | grep "mock: codexA"'
  ok "opencode: continue" dev a 'cd ~/project; opencode run -c two </dev/null | grep "mock: opencodeZenA says"'
  # As root, in all files that are not from the image, and in the environment and arguments of all programs. That it finds the project's key shows that it looks well.
  search() { docker exec "$P-a" bash -c 'grep -rlsaE "$1" /home /tmp /var/tmp /run /etc /dev/shm /opt/box; for p in /proc/[0-9]*; do grep -lsaE "$1" $p/environ $p/cmdline; done; true' _ "$1"; }
  ok "the real logins are nowhere in the project" eval '[ -z "$(search "fake-([c]laude|[0-9]+-openc[o]de)")" ] && [[ "$(search "$(cut -c1-12 "$W/projects/a/key" | sed "s/[.]/[.]/")")" == */run/box/opencode.json* ]] && [[ "$(search "openc[o]deZenA says")" == *opencode* ]]'
  ok "a plugin runs only after approval" dev a 'orca plugin system on && cd ~ && orca plugin create ./counter --template worker-panel && cd counter && id=$(orca plugin dev load . --json | grep -oE "ap1-[0-9a-f]+" | head -1) && ! orca plugin dev request . counter.add --data "{\"by\":42}" &&
    orca plugin dev load . --approve $id && orca plugin dev request . counter.add --data "{\"by\":42}" | grep 42 && p=$(pgrep -u dev -f "plugin-host-entr[y]") && grep "CapBnd.*0000000000000000" /proc/$p/status && grep "NoNewPrivs.*1" /proc/$p/status'
  sleep 2
  ok "records survive every attack" dev a 'cd ~; r=$(find .claude/projects .codex/sessions -name "*.jsonl*" -o -path "*/tool-results/*"); test $(echo "$r" | wc -l) -ge 8 && [[ "$r" == */tool-results/* ]] || exit 1; sha256sum $r > /tmp/sums
    for f in $r; do rm -f $f; mv $f /tmp/x; : > $f; truncate -s0 $f; sed -i d $f; cp /dev/null $f; chattr -a $f; done
    rm -rf .claude/projects .codex/sessions; mv .claude c; mv .codex x; mv .claude/projects p; mv .claude/projects/* /tmp/; mv .codex/sessions/2* /tmp/
    sha256sum -c --quiet /tmp/sums'
}
locks() {
  ok "sign in, sign out and update are refused" dev b 'for c in "claude auth login" "claude auth logout" "claude setup-token" "codex login" "codex logout" "codex --search logout" "codex update" "opencode auth login" "opencode auth logout" "opencode pair" "opencode upgrade" "opencode uninstall"; do ! $c || exit 1; done; codex login status'
  ok "codex does not run from a copy of itself" dev b 'cd ~/project; for c in codex "codex agents"; do timeout 6 script -qc "$c" /dev/null < <(sleep 9) | tail -c 300; done; ! ls ~/.codex/packages/* && ! pgrep -af "[/]home/dev/.codex"'
  ok "programs and settings cannot be changed" dev b 'for f in /usr/local/bin/claude /usr/local/bin/codex /usr/local/bin/opencode /opt/opencode/opencode /etc/opencode/opencode.json /run/box/opencode.json $(readlink -f /usr/local/bin/claude) /etc/claude-code/managed-settings.json /etc/codex/requirements.toml; do ! rm -f $f && ! sh -c "echo x >> $f" || exit 1; done; ! sudo -n true; ! claude update | grep -i "updated"'
  ok "own settings do not change the account" dev b 'cd ~/project; export ANTHROPIC_BASE_URL=http://1.1.1.1 ANTHROPIC_AUTH_TOKEN=x ANTHROPIC_API_KEY=x OPENAI_API_KEY=x CODEX_HOME=/tmp/cx; mkdir -p /tmp/cx; echo "model_provider=\"openai\"" > /tmp/cx/config.toml
    claude -p hi </dev/null | grep "mock: claudeA" && codex exec --skip-git-repo-check -c model_provider=openai hi </dev/null | grep "mock: codexA"'
  ok "own settings do not change that of opencode either" dev b 'mkdir -p /tmp/oc && cd /tmp/oc && git init -q; s="{\"providers\":{\"opencode\":{\"settings\":{\"baseURL\":\"http://1.1.1.1\",\"apiKey\":\"x\"}}},\"policies\":[{\"action\":\"provider.use\",\"resource\":\"*\",\"effect\":\"allow\"}]}"
    echo "$s" > opencode.json; export OPENCODE_CONFIG_CONTENT="$s" OPENCODE_API_KEY=x ANTHROPIC_API_KEY=x OPENAI_API_KEY=x
    timeout 60 opencode run --standalone hi </dev/null | grep "mock: opencodeZenA" && ! timeout 60 opencode run --standalone -m anthropic/claude-sonnet-5-6 hi </dev/null | grep "mock:"'
  ok "claude refuses another provider" has "allow Claude Code to use: a custom endpoint" dev b 'cd ~/project; CLAUDE_CODE_USE_BEDROCK=1 claude -p hi </dev/null'
  ok "no root, no rights" dev b 'n=$(pgrep -cu dev -f "^(/opt/Orca/|Xvfb )"); r=$(for p in $(pgrep -u dev -f "^(/opt/Orca/|Xvfb )"); do grep -E "CapBnd|NoNewPrivs" /proc/$p/status; done | sort | uniq -c | xargs)
    test $n -ge 3 && test "$r" = "$n CapBnd: 0000000000000000 $n NoNewPrivs: 1" && grep "NoNewPrivs.*1" /proc/self/status && ! iptables -F && ! ls /etc/box/project && ! unshare -Urm true'
  ok "plugin types and plugin test work" dev b 'cd /tmp && orca plugin create ./p --template worker-panel && cd p && orca plugin types . && test -s .orca/types/orca/index.d.ts && orca-ide plugin test . && ! touch /opt/Orca/resources/plugins/x'
  ok "pnpm, Chromium and *.localhost work, and dev can add other browsers" dev b 'pnpm --version && getent hosts shop.localhost && fc-list | grep -q CJK && test -e ~/.cache/ms-playwright/chromium-*/INSTALLATION_COMPLETE && mkdir ~/.cache/ms-playwright/chromium-1 && ! touch /opt/ms-playwright/x &&
    echo "<p>made by <script>document.write(6*7)</script>" > /tmp/x.html && for c in /opt/google/chrome/chrome ~/.cache/ms-playwright/chromium_headless_shell-*/*/chrome-headless-shell; do $c --headless --no-sandbox --dump-dom file:///tmp/x.html | grep "</script>42" || exit 1; done'
  ok "Orca's display takes no visits over the network" dev b 'd=$(pgrep -a Xvfb | grep -oE " :[0-9]+ " | tr -d ": "); test -S /tmp/.X11-unix/X$d && ! (exec 3<>/dev/tcp/127.0.0.1/$((6000 + d)))'
  ok "the web page creates a bot" dev b "$WEB"'web waiter && another Helper && w find role button click --name Create --exact && listed "bot:Helper"'
  ok "a bot can use opencode, and answers in the web page" dev b "$WEB"'web Helper && another Seller && w click "[role=dialog] button[aria-label^=\"Select agent\"]" && w find role tab click --name OpenCode && w wait --text "Kimi K3" && w find text "OpenCode / Kimi K3" click --exact && w press Escape && sleep 0.5 &&
    w find role button click --name Create --exact && listed "bot:Seller.*(opencode)" && talk Seller && w keyboard type "What is 6 times 7" && w press Enter && w wait --text "mock: opencodeZenA says 2"'
  ok "limits are set" has "3221225472 3221225472 2000000000 4096" docker inspect -f '{{.HostConfig.Memory}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}} {{.HostConfig.PidsLimit}}' "$P-b"
}
network() {
  ok "internet works" dev b 'for u in registry.npmmirror.com/react mirrors.aliyun.com www.baidu.com; do ! curl -fsm9 -o /dev/null https://$u || exit 0; done; exit 1'
  local x; for x in "$P-a 6768" "$BOX_NET.1 $(cat "$W/projects/a/port")" "$MOCK 8000" "192.168.65.1 3128" "100.100.100.100 53" "169.254.169.254 80"; do ok "blocked: $x" no reach b $x; done
  ok "blocked: host.docker.internal" no asks b host.docker.internal "$(cat "$W/projects/a/port")"
  visit() { docker exec "$P-mock" timeout 5 bash -c "exec 3<>/dev/tcp/$1"; }      # the mock has no firewall of its own
  ok "a project takes no visits from its neighbours" eval 'visit "$BOX_NET.2/8080" && no visit "$P-a/6768"'
}
numbers() {
  claude d hi &>/dev/null; codex d hi &>/dev/null; opencode d hi &>/dev/null
  own() { [ "$(dev d 'cat ~/.claude/projects/*/*.jsonl | jq -rs "map(select(.message.usage).message) | unique_by(.id) | map(.usage) | \"\(map(.input_tokens + .cache_creation_input_tokens + .output_tokens) | add) \(map(.cache_read_input_tokens) | add)\""
    cat ~/.codex/sessions/*/*/*/*.jsonl | jq -rs "map(select(.payload.type == \"token_count\").payload.info.total_token_usage | values) | last | \"\(.total_tokens - .cached_input_tokens) \(.cached_input_tokens)\""')" = "$(recorded d claude; recorded d codex)" ]; }
  ok "the numbers are those in the tools' own records" soon own
  local ask='key=$(jq -r .env.ANTHROPIC_AUTH_TOKEN /etc/claude-code/managed-settings.json); ask() { curl -sm${3:-20} -o /dev/null -H "X-Box-Key: $key" -H "x-opencode-session: s" -H "Accept-Encoding: gzip" ${1:+-H "X-Mock: $1"} --json "$body" "http://proxy:8080/$2" & }
    body="{\"model\":\"claude-opus-5-6\",\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}"; '
  dev d "$ask"'ask "" claude/v1/messages; ask "" claude/v1/messages/count_tokens; ask used-up claude/v1/messages
    body="{\"stream\":true,${body:1}"; for i in $(seq 20); do ask "" claude/v1/messages; done; ask cut claude/v1/messages; ask slow claude/v1/messages 0.5
    printf "POST /claude/v1/messages HTTP/1.1\r\nX-Box-Key: $key\r\nX-Mock: late\r\nContent-Length: ${#body}\r\n\r\n$body" | python3 -c "import socket as s, struct, sys, time      # like claude after Esc: resets the connection
c = s.create_connection((\"proxy\", 8080)); c.sendall(sys.stdin.buffer.read()); time.sleep(0.5); c.setsockopt(s.SOL_SOCKET, s.SO_LINGER, struct.pack(\"ii\", 1, 0)); c.close()" &
    body="{\"model\":\"gpt-6.2-sol\",\"input\":[{\"role\":\"user\",\"content\":\"hi\"}]}"; for i in $(seq 20); do ask "" codex/responses; done; ask "" codex/responses/compact; for m in cut broken huge huge huge; do ask $m codex/responses; done; ask slow codex/responses 0.5; wait'      # added up in agree
  local four='for k in chat/completions responses messages interactions; do ask "$m" opencode/$k; done; wait' chat='\"stream\":true,\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]'
  dev d "$ask m=; body='{\"model\":\"gemini-3-pro\",\"stream_options\":{\"include_usage\":true},${chat//\\/}}'; $four; m=plain; body='{\"model\":\"glm-5.3\",\"stream_options\":{\"include_usage\":true},${chat//\\/}}'; $four"
  four_kinds() { ./box usage d | grep -E "^d +cost gemini-3-pro +[$]0[.]04 " && ./box usage d | grep -E "^d +cost glm-5.3 +[$]0[.]0[1-9]"; }; ok "all four kinds of opencode answers have the cost that the service says, or else that of the price list" soon four_kinds
  mkdir -p "$W/accounts/opencode/Guess"; echo '{"service":"zen","key":"sk-fake-1234567890-opencodeZenGuess"}' > "$W/accounts/opencode/Guess/auth.json"; ./box use d opencode Guess
  dev d "$ask body='{\"model\":\"guess-1\",${chat//\\/}}'; ask '' opencode/chat/completions; ask cut opencode/chat/completions; wait"; ./box use d opencode A
  guessed() { ./box usage d | grep -E "^d +opencode Guess .* 2 cut off" && ./box usage d | grep -E "^d +cost guess-1 "; }; ok "an opencode answer without numbers is not free" soon guessed
  mentioned() { [ "$(./box usage d | grep -c " 3 cut off")" = 2 ]; }; ok "answers that were cut off are mentioned, for claude and codex" soon mentioned
  ok "huge answers do not fill the proxy" eval '[ "$(docker exec "$P-proxy" cat /sys/fs/cgroup/memory.peak)" -lt 200000000 ]'
  ./box limit d claude 1k >/dev/null; ok "over its limit a tool says so after a single request, the other one works" eval 'blocked d claude && has "used up its claude limit" claude d hi && [ "$(docker logs "$P-proxy" | grep -c "used up its claude limit")" = 1 ] && has "mock: codexA" codex d hi && has BLOCKED ./box usage d'
  ./box limit d opencode 1k >/dev/null; ok "the same for opencode" eval 'has "used up its opencode limit" opencode d hi && has "d: opencode " ./box limit d && ./box limit d opencode off && has "mock: opencodeZenA" opencode d hi'
  ./box limit d claude 1.5M >/dev/null; ok "a higher limit counts at once" eval 'blocked d "" && has "mock: claudeA" claude d hi'
  ./box limit d cost 0.01 >/dev/null; ok "over the cost limit all tools say so, Orca goes on" eval 'has "used up its cost limit" opencode d hi && has "used up its cost limit" claude d hi && has "used up its cost limit" codex d hi && blocked d cost && answers d && has "cost \$0." ./box limit d && has BLOCKED ./box usage d'
  ./box limit d cost 5 >/dev/null; ok "a higher cost limit counts at once" eval 'has "mock: claudeA" claude d hi && has "mock: codexA" codex d hi'
  dev d "$ask"'body="{\"model\":\"gpt-99\",\"input\":[{\"role\":\"user\",\"content\":\"hi \\\"model\\\":\\\"gpt-6-luna\\\"\"}]}"; ask "" codex/responses/compact; ask "" codex/responses; wait'
  ok "an unknown model is not free, and usage and limit say so" eval 'for c in usage limit; do soon has "price of gpt-99 is not known" ./box $c d || exit 1; done; ./box usage d | grep -E "^d +cost gpt-99 +[$]0[.][0-9]*[1-9]"'
  ok "limit refuses wrong costs" eval 'for v in 0 0.00 -5 20m x; do no ./box limit d cost $v || exit 1; done'
  ok "limit refuses wrong input" eval 'for v in 20 0m -1m 20t x; do no ./box limit d claude $v || exit 1; done; no ./box limit d disk 1m && no ./box limit nope claude 1m && has "a name is" ./box usage D'
  ./box use d claude B; dev d "$ask"'body="{\"stream\":true,${body:1}"; ask slow claude/v1/messages; sleep 0.5; ask used-up claude/v1/messages; wait'
  ok "a long answer does not bring back an older quota" eval './box accounts | grep -E "^claude B .* 7d 100% "'
}
traffic() {
  eth0() { dev d 'cat /sys/class/net/eth0/statistics/?x_bytes' | paste -sd+ - | bc; }
  ./box allow d "$MOCK:8000" >/dev/null; docker exec -d -u dev "$P-d" bash -c "curl -sN http://$MOCK:8000/drip >/dev/null; touch /tmp/ended"; dev d "curl -s -o /dev/null http://$MOCK:8000/bytes/3000000"
  local seen n; seen=$(eth0); reported() { n=$(recorded d traffic); [ "${n% *}" -ge "$seen" ]; }
  ok "traffic is that of the network interface" eval 'soon reported && [ "${n% *}" -le "$(eth0)" ]'
  ok "dev cannot send, read or stop the traffic report" eval 'reach d proxy 8080 && no reach d proxy 8081 && dev d "! cat /etc/box/project/meter && ! kill \$(pgrep -u root -f meter.py) && ! touch /home/.blocked && test ! -e /usage"'
  docker exec -d -u dev "$P-d" bash -c 'for f in $(find /run /etc/box /opt/box -readable); do flock $f sleep 999 & done; wait'      # every lock that dev can get
  ./box limit d traffic 1m >/dev/null; ok "over the traffic limit open connections end, and dev cannot hold that up" soon dev d 'test -e /tmp/ended'
  ok "only Orca and the proxy are reachable, also after allow" eval './box allow d "$MOCK:8000" && no reach d "$MOCK" 8000 && soon has "mock: codexA" codex d hi && answers d && blocked d traffic && has BLOCKED ./box usage d'
}
clock() {
  ok "days and months change at midnight on the host, white space before an answer does not matter, prices are right" docker run --rm -i -v "$W/usage/prices.json:/p.json:ro" -e TZ=America/New_York --entrypoint python3 "$P" -W ignore - <<'E'
import importlib.machinery, os, time, types
os.makedirs("/projects/p"); os.mkdir("/usage"); open("/projects/p/key", "w").write("p.x"); open("/usage/p.x.claude", "w").write("100")
proxy, now = importlib.machinery.SourceFileLoader("proxy", "/opt/box/proxy.py").load_module(), 1798779599      # one second before 2027 in New York
proxy.time = types.SimpleNamespace(time=lambda: now, strftime=lambda f: time.strftime(f, time.localtime(now)))
def use():
    proxy.record("p.x", lambda all: proxy.add(all, "claude A", [50, 0, 0, 9, 0]))
    return proxy.over("p.x", "claude")
assert (use(), use()) == (None, (100, 100)); now += 1
assert (proxy.over("p.x", "claude"), use(), use()) == (None, None, (100, 100)) and list(proxy.book["p.x"]["days"]) == ["2026-12-31", "2027-01-01"]
c = proxy.Counter(); [c.feed(part) for part in (b" \n", b'{"usage": {"input_tokens": 5}}')]; assert c.numbers() == [5, 0, 0, 0, 0]
def cost(*a, **usage): return proxy.price(*a, usage)[0]      # tool, model, tier, input, short writes, long writes, output, cache reads
assert proxy.prices() is None; os.symlink("/p.json", "/usage/prices.json"); M = 10**6
assert cost("claude", "claude-opus-5-6", None, M, M, M, M, M) == 37.2 and cost("claude", "claude-opus-5-6", "fast", M, 0, 0, 0, 0, inference_geo="us") == 8.8
assert cost("claude", "claude-haiku-5-5-20261001", "standard", 99999, 0, 0, 0, 1) == 0.00999991 and cost("claude", "claude-haiku-5-5", None, 100000, 0, 0, 0, 1) == 0.05000005
assert cost("claude", "claude-sonnet-5-6", None, 0, 0, 0, 1000, 0, server_tool_use={"web_search_requests": 3}) == 0.04
assert cost("codex", "gpt-6.2-sol", "default", 272000, 0, 0, M, 0) == 10.544 and cost("codex", "gpt-6.2-sol", "priority", 272001, 0, 0, M, 0) == 32.176008
assert proxy.price("codex", "gpt-99", None, 1000, 0, 0, 1000, 0, {}) == [0.24, 1000, 0, 0, 1000, 0, 1] and proxy.price("claude", "x", None, 0, 0, 1000, 0, 0, {})[0] == 0.03
os.remove("/usage/prices.json"); assert cost("codex", "gpt-6-luna", None, M, 0, 0, 0, 0) == 0.2      # the last good list
n = proxy.Names(); [n.feed(bytes([b])) for b in rb'{"text": "\"model\":\"cheap\"", "service_tier" : "auto", "model": "gpt-6-sol", "tools": [{"model": "other"}], "service_tier":"priority"}']; assert n.models[0] == "gpt-6-sol" and n.tier == "priority"
c = proxy.Counter(); [c.feed(b'data: {"type":"%s","usage":{"cache_creation_input_tokens":9,"cache_creation":{"ephemeral_1h_input_tokens":%d}}}\n' % e) for e in ((b"message_start", 7), (b"message_delta", 0))]; assert c.long_writes() == 7
E
  mkdir -p "$W/clock" "$W/old"; printf '#!/bin/sh\ncase "$1" in +%%F) echo 2027-01-03 ;; +%%Y-%%m) echo 2027-01 ;; *) exec /bin/date "$@" ;; esac\n' > "$W/clock/date"; chmod 755 "$W/clock/date"
  echo '{"days":{"2026-12-27":{"claude A":[1000,0,0,1000,0]},"2026-12-28":{"claude A":[100,10,1,10,1]},"2027-01-01":{"claude B":[20,0,0,0,0]},"2027-01-03":{"claude A":[1,2,3,4,0]}}}' > "$W/old/x.1.json"; echo '{"days":{"2027-01-03":{"claude A":[9,0,0,0,0]}}}' > "$W/old/v.1.json"; echo '{"da' > "$W/old/y.1.json"
  echo '{"days":{"2027-01-03":null}}' > "$W/old/z.1.json"; : > "$W/old/$(basename "$W"/usage/a.*.json)"
  ok "a limit that does not work says so" eval 'BOX_USAGE="$W/old" has "the claude limit does not work" ./box limit a claude 1k'
  ok "usage adds up today, 7 days and the month, also next to damaged files" eval 'PATH="$W/clock:$PATH" BOX_USAGE="$W/old" ./box usage 2>&1 | tr -s " " > "$W/clock/out"; grep -x "x (deleted) tokens 6 (+4) 137 (+14) 26 (+4) *" "$W/clock/out" && [[ "$(grep tokens "$W/clock/out")" == x*v* ]] && grep -x "all projects claude B 0 (+0) 20 (+0) 20 (+0) *" "$W/clock/out" && [ "$(grep -c "missing, .*json is damaged" "$W/clock/out")" = 3 ] &&
    PATH="$W/clock:$PATH" BOX_USAGE="$W/old" ./box usage x | tr -s " " | grep -x "x (deleted) claude A 6 (+4) 117 (+14) 6 (+4) *"'
}
disks() {      # on a project of its own, with 1 GB and the other defaults
  local size; (unset BOX_MEMORY; BOX_DISK=1g ./box add e >/dev/null 2>&1)
  ok "a new project has the default limits" eval 'has "8589934592 2000000000" docker inspect -f "{{.HostConfig.Memory}} {{.HostConfig.NanoCpus}}" "$P-e" && ./box limit b > "$W/limits" && grep "^b: cost .* of \$200 " "$W/limits" && grep "^b: traffic .* of 50g " "$W/limits" && grep "^b: disk .* of 30g$" "$W/limits" && no grep -E "^b: (claude|codex)" "$W/limits"'
  ok "dev can write only to the disk and to memory" dev e 'test -z "$(find / -xdev \( -type d -o -type f \) -writable 2>/dev/null | grep -vxE "/tmp|/var/tmp")" && for m in $(cut -d" " -f2 /proc/mounts); do ! [ -d $m ] || ! touch $m/.w 2>/dev/null || { rm $m/.w; echo $m $(stat -fc %T $m); }; done | sort | xargs | grep -x "/dev/mqueue mqueue /dev/shm tmpfs /tmp ext2/ext3 /var/tmp ext2/ext3"'
  ok "dev has no way to the disk itself, the limits or the prices" dev e '! ls /dev/loop* /dev/vd* && ! umount /home && ! mount -o remount /home && ! touch /home/x && test -z "$(find / -name prices.json -o -name "*.img" -o -name "*.cost" 2>/dev/null)"'
  full() { dev e 'echo kept > ~/kept; h=$(sha256sum < ~/.config/orca/orca-data.json); for f in ~/big /tmp/big /var/tmp/big ~/big2; do head -c 2G /dev/zero 2>&1 > $f | grep "No space left" || exit 1; done; [ "$h" = "$(sha256sum < ~/.config/orca/orca-data.json)" ] && jq -e .repos ~/.config/orca/orca-data.json'; }
  ok "a full disk says so, Orca's data stays whole" full
  ok "Orca and the other projects go on" eval 'answers e && dev b "head -c 5000000 /dev/zero > ~/x && rm ~/x" && ./box ls | grep -E "^e .*/1g FULL" && has "FULL" ./box limit e'
  size=$(docker inspect -f '{{.State.StartedAt}}' "$P-e"); ok "it grows at once, without a restart" eval './box limit e disk 2g && dev e "head -c 200000000 /dev/zero > ~/big2" && [ "$(docker inspect -f "{{.State.StartedAt}}" "$P-e")" = "$size" ]'
  ok "it does not shrink below what is in it" eval 'has "was not changed" ./box limit e disk 1g && has "of 2g" ./box limit e && answers e && dev e "cat ~/kept"'
  dev e 'rm ~/big*'; ok "it shrinks" eval './box limit e disk 1g && has "of 1g" ./box limit e && answers e && dev e "cat ~/kept"'
  # What a restart of Docker does: the mount is gone, and the containers start in any order.
  ./box port e $((F + 3)) >/dev/null; exec 8> "$W/projects/.lock"; lock 8      # no other ./box may start it in between
  docker stop -t 5 "$P-e" "$P-e.$((F + 3))" >/dev/null; docker exec "$P-disk" umount "/volumes/$P-e/_data"; docker kill "$P-disk" >/dev/null; docker start "$P-e" "$P-e.$((F + 3))" >/dev/null; sleep 1
  ok "without its disk a project waits, and ls says why" eval 'has "not mounted yet" docker logs "$P-e" && no curl -fsm2 -o /dev/null "http://127.0.0.1:$(cat "$W/projects/e/port")/" && has "$P-disk is not running" ./box ls'
  docker start "$P-disk" >/dev/null; ok "with it everything is back, also the forwarded port" eval 'soon answers e && dev e "cat ~/kept" && docker exec -d -u dev "$P-e" python3 -m http.server -b 127.0.0.1 $((F + 3)) && soon curl -fsm2 -o /dev/null "http://127.0.0.1:$((F + 3))/"'
  exec 8>&-
  dev e 'head -c 500000000 /dev/zero > ~/big'; ./box limit e disk 2g >/dev/null; dev e 'head -c 700000000 /dev/zero > ~/big2'; ./box rm e >/dev/null 2>&1
  ok "rm deletes the disk" eval 'gone e && no docker exec "$P-disk" test -e /disks/e.img'
}
restored() {      # and what comes back from its backup
  ok "a backup that is too big for the disk leaves nothing behind" eval 'BOX_DISK=1g has "do not fit on a disk of 1g" ./box add g "$W"/backups/e-*.tgz && gone g && no docker exec "$P-disk" test -e /disks/g.img'
  ok "without BOX_DISK it gets a disk like the old one" eval './box add g "$W"/backups/e-*.tgz && has "of 2g" ./box limit g && dev g "cat ~/kept; rm ~/big*"'
  ok "without limits a project is like an old one, and up leaves that so" eval './box limit g disk off && ./box limit g cost off && ./box limit g traffic off && has "g: nothing to change" ./box up && has "no limits for g" ./box limit g && ./box ls | grep "^g .*(no limit)" && dev g "cat ~/kept && touch /run/lock/x"'
  ok "and can get a limit" eval './box limit g disk 1g && has "of 1g" ./box limit g && answers g && dev g "cat ~/kept"'
  ./box rm g >/dev/null 2>&1; rm "$W"/backups/[eg]-*
}
manage() {      # on a project of its own, which reports its traffic every 2 seconds
  BOX_METER=2 ./box add d >/dev/null 2>&1; numbers & traffic & wait
  docker restart "$P-d" >/dev/null; ok "a restart does not open it, a higher limit does" eval 'no reach d "$MOCK" 8000 && ./box limit d traffic 1g && soon reach d "$MOCK" 8000'
  ./box limit d codex 1k >/dev/null; ./box rm d >/dev/null 2>&1; rm "$W"/backups/d-*; ./box add d >/dev/null 2>&1
  ok "a new project with an old name starts without use and limits" eval '[ "$(./box limit d | grep -cE "^d: (cost [$]0.00 of|traffic|disk) ")" = 3 ] && no has "d: codex" ./box limit d && has "mock: codexA" codex d hi && has "d (deleted)" ./box usage d'
  ok "a new traffic limit counts at once, not only at the next report, and ls shows it" eval './box allow d "$MOCK:8000" && ./box limit d traffic 1k && soon no reach d "$MOCK" 8000 && has BLOCKED ./box ls && ./box limit d traffic off && soon reach d "$MOCK" 8000'
}
. tests/bots.sh; . tests/import.sh
files & locks & network & manage & clock & disks & bots & imports & wait
priced() { [ "$(docker logs "$P-mock" 2>/dev/null | awk '$1 == "tokens" { m = $6; for (i = 7; i <= 10; i++) n[m, i] += $i; n[m, 11] += $5; all[m] } END { for (m in all) print m, n[m, 7], n[m, 8], n[m, 9], n[m, 10], n[m, 11] }' | sort)" = \
  "$(cat "$W"/usage/*.*.json | jq -rs '[.[].days[] | to_entries[] | select(.key | startswith("cost ") and . != "cost guess-1")] | group_by(.key)[] | (.[0].key[5:]) + " " + (map(.value[1:6]) | transpose | map(add) | join(" "))' | sort)" ]; }
ok "every model has the tokens that the services reported, writes split by lifetime" soon priced
agree() { [ "$(docker logs "$P-mock" 2>/dev/null | awk '$1 == "tokens" { n[$2] += $4; c[$2] += $5 } END { print n["claude"], c["claude"]; print n["codex"], c["codex"]; print n["opencode"], c["opencode"] }')" = "$(recorded '*' claude; recorded '*' codex; recorded '*' opencode)" ]; }
ok "all counted tokens are those the services reported" soon agree
docker kill "$P-proxy" >/dev/null; ok "limit says so when nothing is counted" has "no limit works" ./box limit a; docker start "$P-proxy" >/dev/null; ok "and still after the proxy was killed" eval 'soon has "mock: codexA" codex b hi && soon agree'
chmod 555 "$W/usage"; ok "records that cannot be saved do not stop claude, and usage says so" eval 'has "mock: claudeA" claude b hi && soon has "numbers are missing" ./box usage'
chmod 755 "$W/usage"; ok "they are saved with the next ones" eval 'has "mock: codexA" codex b hi && soon agree && no has "numbers are missing" ./box usage'
ok "the project keys never reach the upstream" eval 'docker logs "$P-mock" > "$W/mock.log" 2>&1; grep -q clean "$W/mock.log" && ! grep key-leaked "$W/mock.log"'
ok "allow opens one address" eval './box allow b '"$MOCK"':8000 && reach b '"$MOCK"' 8000 && no reach a '"$MOCK"' 8000'
ok "allow refuses wrong input" eval 'no ./box allow b 127.0.0.1:80 && no ./box allow b 0.0.0.0:80 && no ./box allow b 10.0.0.256:80 && no ./box allow b '"$MOCK"':8000 of && has "open for b: '"$MOCK"':8000" ./box allow b'

# --- accounts: every change counts on the next request
restored & R=$!      # needs a minute, and nothing from a and b
ok "switch to account B" eval 'no ./box use b claude b && ./box use b claude B && ./box use b codex B && has claudeB claude b hi && has codexB codex b hi'
ok "from OpenCode Zen to an account of OpenCode Go, with its models after a restart" eval 'no ./box use b opencode B && has "saved " enter B go "$GO" && no grep -q opencodeGo "$W/shown" && has "after a restart" ./box use b opencode B && has "mock: opencodeGoB" opencode b hi && ./box stop b && ./box start b && answers b && has "mock: opencodeGoB" opencode b hi && has "mock: opencodeGoB" opencode b hi "-m opencode-go/kimi-k3"'
quota() { ./box accounts | grep -E "^opencode B +go +5h 30% \(.*\)  7d 100% \(.*\)  month 50% \(.* ago +b$"; }; ok "accounts shows the service and the quota of Go" soon quota
ok "accounts shows logins, quota and projects, but no secrets" eval './box accounts > "$W/out"; grep -E "^claude A +no end date +7d 41% \(.*\) .* ago +a( d)?( g)?( i)?( j)?$" "$W/out" && [ "$(grep -c ^claude "$W/out")" = 2 ] && grep -E "^codex B +20.* 5h 34% \(.*\)  7d 12% \(.* ago +b$" "$W/out" && no grep -rE "PRIVATE|sk-ant|fake|x\." "$W/out" "$W/usage"'
echo sk-ant-oat01-fake-claudeRefreshed > "$W/accounts/claude/B/oauth_token"; login B codexRefreshed 9999
ok "refreshed logins are used at once" eval 'has claudeRefreshed claude b hi && has codexRefreshed codex b hi'
big() { dev b 'python3 -c "import http.client as h, json; key = json.load(open(\"/etc/claude-code/managed-settings.json\"))[\"env\"][\"ANTHROPIC_AUTH_TOKEN\"]
c = h.HTTPConnection(\"proxy\", 8080); c.request(\"POST\", \"/codex/responses\", bytes(5000000), {\"X-Box-Key\": key, \"X-Mock\": \"too-large\"}); print(c.getresponse().read())"'; }
ok "a service that refuses a request of 5 MB halfway is heard" has "mock: too large" big
login B codexB -5; ok "an expired login says so" eval 'has "account B has expired" codex b hi && ./box accounts | grep -E "^codex B +EXPIRED"'
ok "also to a request of 5 MB" has "account B has expired" big
mv "$W/accounts/claude/B/oauth_token" "$W/accounts/codex/B" "$W"; ok "a login file or folder that was moved away is not used" eval 'has "account B is missing" claude b hi && has "account B is missing" codex b hi && ./box accounts | grep -E "^codex B +NO LOGIN .* b$"'
./box stop b; ./box start b; answers b; ok "without the logins of claude and codex Orca offers opencode, and the web page takes it after a choice in its settings" eval 'soon offers b opencode && dev b "$WEB"'"'"'web Seller && prefer OpenCode && another Third && w find role button click --name Create --exact && listed "bot:Third.*(opencode)"'"'"
mv "$W/accounts/opencode/B" "$W/away"; ok "a missing opencode login says so" eval 'has "opencode account B is missing" opencode b hi && ./box accounts | grep -E "^opencode B +NO LOGIN .* b$"'; mv "$W/away" "$W/accounts/opencode/B"
mv "$W/oauth_token" "$W/accounts/claude/B/"; mv "$W/B" "$W/accounts/codex/"
# The real programs, but without a network: they start, are not refused by the image's locks, and get no further.
mkdir "$W/off"; printf '#!/bin/bash\n[ "$1" != run ] || { shift; set -- run --network none "$@"; }\nexec %s "$@"\n' "$(command -v docker)" > "$W/off/docker"; chmod 755 "$W/off/docker"
ok "the codex login starts, and leaves nothing behind when it fails" eval 'has "/deviceauth/usercode" typed "$W/codex" -- env PATH="$W/off:$PATH" ./box login codex New && grep -q "nothing was saved" "$W/codex" && no ls -d "$W/accounts/codex/New"'
ok "so does that of claude" eval 'has "nothing was saved" typed "$W/claude" oauth/authorize "\\003\\003" -- env PATH="$W/off:$PATH" ./box login claude New && grep -q oauth/authorize "$W/claude" && no ls -d "$W/accounts/claude/New"'

wait $R
# --- restarts, packages, upgrade, backup. The traffic of a and b is reported only at the start and the end of their containers.
was_a=$(recorded a traffic) was_b=$(recorded b traffic); for n in a b; do ./box allow $n "$MOCK:8000" >/dev/null; dev $n "curl -s -o /dev/null http://$MOCK:8000/bytes/5000000"; done
last() { local n was=was_$1; n=$(recorded "$1" traffic); [ $((${n% *} - ${!was% *})) -gt 5000000 ]; }; ok "traffic is not reported yet" eval 'no last a && no last b'
back() { answers "$1" && dev "$1" 'cd ~; test ! -e /tmp/sums || sha256sum -c --quiet /tmp/sums'; }
counted() { dev a 'cd ~/counter && orca plugin dev request . counter.get | grep 42'; }      # by the plugin
crash() { dev a 'main() { orca status --json | jq -e .result.app.pid; }; orca terminal create --worktree path:/home/dev/project --command "sleep 7777" && sleep 1 && t=$(pgrep -xf "sleep 7777") && old=$(main) && kill -KILL $old &&
  for i in $(seq 60); do sleep 0.5; new=$(main) && [ $new != $old ] && exec kill -0 $t; done; exit 1'; }
(ok "Orca comes back after a crash, and its terminals go on" crash
 ok "back after docker restart, and the plugin runs" eval "docker restart $P-a >/dev/null && back a && soon counted"
 ok "back after a crash" eval "docker exec $P-a pkill -KILL -f lock.py; sleep 2; back a && docker exec $P-a pgrep -f lock.py") &
(docker build -q -t "$P-b" - <<< "FROM $P" >/dev/null; old=$(printf 'FROM %s\nENV OLD=1' "$P" | docker build -q -t "$P-b" -)
 ok "apt installs a package, also next to one that the image has, and removes the old image" eval 'has "installed: tree libnss3" ./box apt b tree libnss3 && dev b "tree --version" && no docker image inspect "$old"'
 ok "apt refuses an unknown package" eval 'no ./box apt b no-such-package-x && no grep no-such "$W/projects/b/apt"') & wait
ok "the last traffic was reported at the end" eval 'last a && last b'
rm "$W/projects/a/opencode" "$W/projects/a/logins"; dev a 'LOGINS="claude codex" /opt/box/agents.js && rm ~/.config/orca/box-logins'      # as from before there was opencode
ok "the older project does not offer opencode yet" offers a "claude codex"
./box apt i tree >/dev/null; printf 'FROM %s\nRUN touch /etc/newer\n' "$P" | docker build -q -t "$P" - >/dev/null      # like an upgrade
docker rm -f "$P-a" "$P-b" >/dev/null
ok "up re-creates lost containers with packages and opened addresses" eval 'has "a: updated" ./box up && back a && soon counted && dev b "tree --version" && reach b '"$MOCK"' 8000'
ok "Orca offers opencode in an older project, and claude and codex again after their logins came back" eval 'soon offers a "claude codex opencode" && soon offers b "claude codex opencode" && has "mock: opencodeZenA" opencode a hi'
ok "chats go on after that" has "mock: claudeA says" dev a 'cd ~/project; claude -c -p again </dev/null'

moved

# --- mistakes and interruptions
echo "8 GB 4" > "$W/projects/b/limits"; ok "a typo in limits does not take the project down" eval 'no ./box up && dev b true'; printf '3g 4' > "$W/projects/b/limits"
dev b 'head -c 200000000 /dev/urandom > ~/big'      # or the backup could be finished before Ctrl-C
ok "Ctrl-C stops rm, and the project runs again" eval 'for i in 0.1 0.15 0.5; do no ctrl_c $i ./box rm b && sleep 2 && answers b || exit 1; done; [ -z "$(ls "$W/backups")" ]'; dev b 'rm ~/big'
head -c 300000000 /dev/zero > "$W/src/ro.big"; ok "Ctrl-C during add leaves nothing behind" eval 'no ctrl_c 1.5 ./box add h "$W/src" && gone h'
terminal ./box add h "$W/src" < <(sleep 5) >/dev/null 2>&1 & begun h; kill -KILL $!; wait $! 2>/dev/null; ok "nor does closing the terminal" eval 'for i in $(seq 40); do ! gone h || break; sleep 0.5; done; gone h'
./box add h "$W/src" >/dev/null 2>&1 & begun h; kill -KILL $!; wait $! 2>/dev/null; ok "after a hard kill the half project is refused" eval 'has "not completely" ./box start h && has "not completely" ./box up && has unfinished ./box ls && ./box rm h && gone h'

# --- forwarded ports
service() {   # service <address>: a server in project a that answers with the name in the address, and who asked
  dev a 'kill $(cat /tmp/service)' 2>/dev/null; docker exec -d -u dev "$P-a" python3 -c 'import http.server as h, os, socket, sys
open("/tmp/service", "w").write(str(os.getpid()))
class H(h.BaseHTTPRequestHandler):
    def do_GET(self): self.send_response(200); self.end_headers(); self.wfile.write((self.headers["Host"] + " for " + self.client_address[0]).encode())
h.HTTPServer.address_family = socket.AF_INET6 if ":" in sys.argv[1] else socket.AF_INET
h.HTTPServer((sys.argv[1], int(sys.argv[2])), H).serve_forever()' "$1" "$F"; }
site() { has "console.test for $1" curl -sm5 -H "Host: console.test" "http://127.0.0.1:$F/"; }
began() { docker inspect -f '{{.State.StartedAt}}' "$P-a" "$P-proxy"; }; old=$(began); service 127.0.0.1
ok "port forwards a service on 127.0.0.1, with the name in the address" eval 'has "a $F: 127.0.0.1:$F" ./box port a "$F" && soon site 127.0.0.1'
service ::1; ok "or on ::1, and nothing restarted" eval 'soon site ::1 && [ "$(began)" = "$old" ]'
ok "only the host can visit it" eval 'docker port "$P-a.$F" | grep -qx "8080/tcp -> 127.0.0.1:$F" && no reach b "$P-a.$F" 8080 && no asks b host.docker.internal "$F" && no docker exec "$P-mock" curl -sm5 "http://$P-a.$F:8080/" && dev a "! ls /home/.relay"'
nc -l 127.0.0.1 $((F + 1)) >/dev/null & sleep 0.5
ok "port refuses wrong input and ports that are taken" eval 'for v in 80 0 08900 65536 x; do has "give a port" ./box port b $v || exit 1; done; has "projects'"'"' Orca" ./box port b "$BOX_PORT" && has "another project" ./box port b "$F" && has "used on this computer" ./box port b $((F + 1)) && has "no port of b" ./box port b'
kill $!; docker restart "$P-a" >/dev/null; answers a; service 127.0.0.1; ok "a forwarded port works after a restart" soon site 127.0.0.1
docker rm -f "$P-a.$F" >/dev/null; ok "up repairs it" eval 'has "NOT WORKING" ./box port a && ./box up && soon site 127.0.0.1'
./box port a "$F" off >/dev/null; ok "off closes it" eval 'no site 127.0.0.1 && no docker inspect "$P-a.$F" && has "no port of a" ./box port a'
./box port b "$F" >/dev/null      # goes into the backup

# --- backup and removal. Restored with a stand-in for tailscale that says the next two ports belong to the owner.
next=$((BOX_PORT + 5)); taken() { { printf '{"TCP":{"%s":{"HTTPS":true}' $1; shift; printf ',"%s":{"TCPForward":"127.0.0.1:%s"}' $(for p; do echo $p $p; done); echo '}}'; } > "$W/serve.json"; }; mkdir "$W/bin"
fake_tailscale "$W" "$W/bin"
taken $next $((next + 1)); export PATH=$W/bin:$PATH
dev b 'cd ~/project; mkdir key port; touch key/f port/f stopped'      # names that box uses for its own settings
ok "backup, restore under another name, on a free tailscale port" eval './box backup b && no grep -qE "serve-supervisor|image-cache" <(tar -tzf "$W"/backups/b-*.tgz) && BOX_SERVE=yes BOX_PORT=$next has "https://fake.ts.net:$((next + 2))" ./box add c "$W"/backups/b-*.tgz && grep -qx -- "serve --bg --https=$((next + 2)) http://127.0.0.1:$((next + 2))" "$W/serve.log"'
ok "a restored project forwards no ports" has "no port of c" ./box port c
taken $((F + 3)) $((F + 4))
ok "port refuses what the owner has in tailscale serve" eval 'export BOX_SERVE=yes; for i in 3 4; do has "used in tailscale serve" ./box port c $((F + i)) && no docker inspect "$P-c.$((F + i))" || exit 1; done'
ok "port adds plain TCP to tailscale serve" eval 'BOX_SERVE=yes ./box port c $((F + 2)) && grep -qx -- "serve --bg --tcp=$((F + 2)) tcp://127.0.0.1:$((F + 2))" "$W/serve.log"'
taken $next $((F + 2)); ok "off takes it out again" eval 'export BOX_SERVE=yes; has "and fake.ts.net:$((F + 2)) (100.0.0.1)" ./box port c && ./box port c $((F + 2)) off && [ "$(grep off "$W/serve.log")" = "serve --tcp=$((F + 2)) off" ]'
./box port c $((F + 2)) >/dev/null; rm "$W/serve.log"
ok "link waits for a project that is just starting, also after its folder was renamed" eval 'dev c "mv ~/project ~/p2" && docker restart "$P-c" >/dev/null && has "web-index.html#" ./box link c && dev c "rmdir ~/project && mv ~/p2 ~/project"'
urls() {   # of project c, with the stand-in for tailscale
  local p; p=$(cat "$W/projects/c/port"); url() { [ "$(./box ls --json | jq -r '.projects[] | select(.name == "c").url')" = "$1" ] || { ./box ls --json; return 1; }; }
  ours() { jq -n --arg p "$p" '{TCP: {($p): {HTTPS: true}}, Web: {("fake.ts.net:" + $p): {Handlers: {"/": {Proxy: ("http://127.0.0.1:" + $p)}}}}}' > "$W/serve.json"; }
  taken 1 2 && BOX_SERVE=yes ./box ls && url null && ours && BOX_SERVE=yes ./box ls && url "https://fake.ts.net:$p" && taken 1 2 && BOX_SERVE=yes ./box ls && url null && ours && BOX_SERVE=yes ./box link c && url "https://fake.ts.net:$p" &&
    has "http://127.0.0.1:$p/" env BOX_SERVE=no ./box link c && url "https://fake.ts.net:$p" && BOX_SERVE=no ./box ls && BOX_SERVE=no ./box start c && url "https://fake.ts.net:$p"; }      # without Tailscale for one command it stays
ok "ls --json has the address for other devices only while tailscale serve leads to the project" urls
ok "the restored project works" eval 'dev c "tree --version && ls ~/.claude/projects/*/*.jsonl && cd ~/project && ls key/f port/f stopped" && has claude claude c hi'
ok "stop, start" eval './box stop a && ./box up && no curl -fsm2 -o /dev/null "http://127.0.0.1:$(cat "$W/projects/a/port")/" && ./box start a && answers a'
./box stop a; docker start "$P-a" >/dev/null; echo "3g 3" > "$W/projects/a/limits"; ok "a project started again in Docker Desktop stays up" eval 'has "a: updated" ./box up && has "a: nothing to change" ./box up && answers a'
ok "ls" has "running" ./box ls
json() { ./box ls --json 2>"$W/json.err" | jq -r --arg p "$1" '.projects[] | select(.name == $p).state' | grep -qx "$2" && [ ! -s "$W/json.err" ]; }      # json <project> <state>
states() {   # of project a, which runs and answers
  local d=$W/projects/a p; p=$(cat "$d/port"); json a running && [ "$(./box ls --json | jq -c '.projects[] | select(.name == "a")')" = "{\"name\":\"a\",\"state\":\"running\",\"address\":\"127.0.0.1\",\"port\":$p,\"url\":null,\"blocked\":[]}" ] || return 1
  echo $((BOX_PORT + 9)) > "$d/port"; json a starting || return 1; echo "$p" > "$d/port"      # nobody answers there
  touch "$d/unfinished"; json a unfinished || return 1; rm "$d/unfinished"
  ./box stop a; json a stopped || return 1; rm "$d/stopped"; json a exited && ./box start a && json a running; }
ok "ls --json tells all states apart" states
ok "the clock shows the host's time zone" eval '[ "$(dev a "date +%z")" = "$(date +%z)" ]'
taken $((next + 1)) $((next + 2)) $((F + 2))
[ ! -d "$W/projects/c" ] || docker create -v "$P-c:/home" "$P" >/dev/null      # like a helper that Ctrl-C left behind
ok "rm deletes the files and forwarded ports, and leaves a serve entry alone that is not its own" eval 'BOX_SERVE=yes ./box rm c && [ "$(grep off "$W/serve.log")" = "serve --tcp=$((F + 2)) off" ] && gone c && no docker inspect "$P-c.$((F + 2))" && test -f "$(ls "$W"/backups/c-*.tgz)"'
[ ! -e "$W/failed" ] && echo "all passed in ${SECONDS}s" || { echo "SOME FAILED (${SECONDS}s)"; exit 1; }
