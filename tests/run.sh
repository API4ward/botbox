#!/bin/bash
# End-to-end test with fake accounts and a fake upstream. Needs Docker; touches only what it creates. tests/host.sh is the part without Docker.
#   tests/run.sh                     everything, before a release
#   tests/run.sh import              only this group, or several: projects limits disks bots import
# What belongs in here: what would cost somebody data, a login, money or the border between projects, and that import works. Not wordings, and nothing that host.sh can test.
# Several copies can run side by side: give each its own BOX_PREFIX, BOX_NET and BOX_PORT.
set -uo pipefail; cd "$(dirname "$0")/.."; unset BOX_LISTEN BOX_URL
export BOX_PREFIX=${BOX_PREFIX:-pbx-test} BOX_NET=${BOX_NET:-10.88.90} BOX_PORT=${BOX_PORT:-17190} BOX_MIRROR=${BOX_MIRROR:-cn} BOX_MEMORY=3g BOX_METER=9999
D=$PWD P=$BOX_PREFIX; . ./platform.sh; . tests/common.sh; MOCK=$BOX_NET.3; F=$((BOX_PORT + 150))      # F: the first of the ports to forward

ALL="projects limits disks bots import"; GROUPS_=" ${*:-$ALL} "; for g in $GROUPS_; do [[ " $ALL " == *" $g "* ]] || { echo "tests: no group $g; there are: $ALL" >&2; exit 1; }; done
group() { [[ "$GROUPS_" == *" $1 "* ]]; }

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
ctrl_c() { local r=0; rm -f "$W/begun" "$W/rc"; (terminal perl -e '$SIG{INT} = "DEFAULT"; open F, ">", shift; close F; exec @ARGV' "$W/begun" "${@:2}") < <(until [ -e "$W/begun" ]; do sleep 0.02; done; sleep "$1"; printf '\003'; sleep 1) || r=$?; [ ! -s "$W/rc" ] || r=$(cat "$W/rc"); return $r; }      # ctrl_c <seconds> <command>: as a person does it; a run started with & ignores Ctrl-C
gone() { [ ! -d "$W/projects/$1" ] && no docker volume inspect "$P-$1" && [ -z "$(docker ps -aq --filter "volume=$P-$1")" ]; }
reach() { dev "$1" "timeout 5 bash -c 'exec 3<>/dev/tcp/$2/$3'"; }

serve() { dev a 'mkdir -p /tmp/www; echo served > /tmp/www/index.html'; docker exec -d -u dev "$P-a" python3 -m http.server -b 127.0.0.1 -d /tmp/www "$F"; }      # a service on port $F in project a, until its container is replaced
site() { curl -sm5 "http://${1:-127.0.0.1}:$F/" | grep served; }
visit() { docker exec "$P-mock" timeout 5 bash -c "exec 3<>/dev/tcp/$1"; }      # from a neighbour in the same network; the mock has no firewall of its own
asks() { dev "$1" "curl -sm5 -o /dev/null http://$2:$3/"; }      # needs an answer, because Clash's fake-IP opens a connection to any name
begun() { local i; for i in $(seq 200); do [ ! -e "$W/projects/$1/unfinished" ] || break; sleep 0.1; done; sleep 0.5; }      # until "add" creates project $1
blocked() { local b; b=$(./box ls --json | jq -r --arg p "$1" '.projects[] | select(.name == $p).blocked | join(" ")'); [ "$b" = "$2" ] || { echo "blocked in $1: $b"; return 1; }; }      # blocked <project> <limits>: as ls --json says
soon() { local i; for i in $(seq 40); do "$@" && return; sleep 0.25; done; return 1; }
recorded() {   # recorded <project or *> <claude|codex|opencode|traffic>: counted, cache reads
  cat "$W"/usage/$1.*.json | jq -rs --arg k "$2" '[.[].days[] | to_entries[] | select(.key | startswith($k) and . != "opencode Guess").value] | "\(map(.[:3][]) | add // 0) \(map(.[3]) | add // 0)"'; }

# --- the logins, the image and the fake service, which every group needs
mkdir -p "$W"/accounts/claude/{A,B} "$W"/accounts/opencode/{A,B,Guess} "$W/src"; echo sk-ant-oat01-fake-claudeA > "$W/accounts/claude/A/oauth_token"; echo sk-ant-oat01-fake-claudeB > "$W/accounts/claude/B/oauth_token"
login A codexA 9999; login B codexB 9999
for g in "A zen ZenA" "B go GoB" "Guess zen ZenGuess"; do set -- $g; echo '{"service":"'$2'","key":"sk-fake-1234567890-opencode'$3'"}' > "$W/accounts/opencode/$1/auth.json"; done
docker build -q -t "$P" - <<< $'FROM scratch\nLABEL old=1' >/dev/null
ok "up replaces an outdated image" ./box up
cp tests/mock.py "$W"      # Docker Desktop may not share the folder of a git worktree
docker run -d --name "$P-mock" --network "$P" --ip "$MOCK" -v "$W/mock.py:/mock.py:ro" --entrypoint /mock.py "$P" >/dev/null

# --- projects: a is made from a folder that has logins in its git settings, b is empty
projects() {
(cd "$W/src" && git init -q && echo hi > 'a file' && git add . && git -c user.name=t -c user.email=t@t commit -qm one && git clone -q --bare . bare.git && git init -q sub &&
  git remote add origin https://me:TOPSECRET@example.com/x.git && git remote add slash https://me:p/TOPSECRET@example.com/y.git && git remote add ssh ssh://git:TOPSECRET@example.com/z.git &&
  git config http.extraheader 'AUTHORIZATION: basic TOPSECRET' && git config credential.helper 'store --file=TOPSECRET' && git config url.https://TOPSECRET@github.com/.insteadOf https://github.com/ &&
  git -C bare.git config remote.origin.url HTTPS://TOPSECRET@example.com/b.git && printf '[sendemail]\n\tsmtpPass = "a\\\nTOPSECRET"\n# TOPSECRET\n' >> sub/.git/config && echo TOPSECRET > .git/credentials &&
  git config pull.rebase true && cp .git/config .git/config.lock &&
  sed '$s|$| pull https://me:TOPSECRET@example.com/x.git|' .git/logs/HEAD > "$W/head" && mv "$W/head" .git/logs/HEAD &&
  printf 'bare.git\nsub\nro\n.claude\n' > .git/info/exclude && mkdir -p ro/1 ro/2 ro/3 && touch ro/1/f ro/2/f ro/3/f && chmod 555 ro/? && chmod -R a-w .git)
  ok "add from a folder prints a link" has "web-index.html#" ./box add a "$W/src" &
  ok "add an empty project at the same moment" has "web-index.html#" ./box add b & wait
  files & { locks; network; accounts; backups; } & wait; listens; }
files() {
  ok "files belong to dev, no login came along" dev a 'cd ~/project && test -z "$(find . ! -user dev)" && test -f "a file" && test -f ro/3/f && test -w .git/config && git status --short | wc -l | grep -qx 0 && ! grep -r TOPSECRET ~ &&
    test "$(git remote -v | grep fetch | cut -f2)" = "$(printf "https://example.com/%s (fetch)\n" x.git y.git; echo "ssh://git@example.com/z.git (fetch)")" && git -C bare.git log --oneline'
  local g; for g in claude codex opencode; do dev a "orca-ide agent launch --agent $g --surface chat --worktree path:/home/dev/project --prompt hello --json" >/dev/null; done
  turns() { local i; for i in $(seq 60); do [ "$(dev a 'orca-ide agent list' | grep -oE 'last reply: mock: (claude|codex|opencodeZen)A says' | sort -u | wc -l)" = 3 ] && return; sleep 1; done; dev a 'orca-ide agent list'; return 1; }
  ok "claude, codex and opencode answer in Orca, with account A" turns
  claude a 'RUN[seq 1 60000]' >/dev/null; codex a hi >/dev/null 2>&1
  # As root, in all files that are not from the image, and in the environment and arguments of all programs. That it finds the project's key shows that it looks well.
  search() { docker exec "$P-a" bash -c 'grep -rlsaE "$1" /home /tmp /var/tmp /run /etc /dev/shm /opt/box; for p in /proc/[0-9]*; do grep -lsaE "$1" $p/environ $p/cmdline; done; true' _ "$1"; }
  ok "the real logins are nowhere in the project" eval '[ -z "$(search "fake-([c]laude|[0-9]+-openc[o]de)")" ] && [[ "$(search "$(cut -c1-12 "$W/projects/a/key" | sed "s/[.]/[.]/")")" == */run/box/opencode.json* ]]'
  sleep 2; ok "records survive every attack" dev a 'cd ~; r=$(find .claude/projects .codex/sessions -name "*.jsonl*" -o -path "*/tool-results/*"); test $(echo "$r" | wc -l) -ge 4 && [[ "$r" == */tool-results/* ]] || exit 1; sha256sum $r > /tmp/sums
    for f in $r; do rm -f $f; mv $f /tmp/x; : > $f; truncate -s0 $f; sed -i d $f; cp /dev/null $f; chattr -a $f; done
    rm -rf .claude/projects .codex/sessions; mv .claude c; mv .codex x; mv .claude/projects p; mv .claude/projects/* /tmp/; mv .codex/sessions/2* /tmp/
    sha256sum -c --quiet /tmp/sums'
  serve
  ok "a forwarded port is open for this computer only" eval './box port a "$F" && soon site && docker port "$P-a.$F" | grep -qx "8080/tcp -> 127.0.0.1:$F" && no reach b "$P-a.$F" 8080 && no asks b host.docker.internal "$F"'
  ./box port a "$F" off >/dev/null; ok "and off closes it" eval 'no site && no docker inspect "$P-a.$F"'
}
listens() {      # on another address than 127.0.0.1, where visitors come with their own address
  local a pa; a=$(addresses | grep -vE "^(127\.|10\.255\.255\.254|${BOX_NET//./\\.}\.)" | head -1); pa=$(cat "$W/projects/a/port"); [ -n "$a" ] || { echo "SKIP  this computer has only 127.0.0.1"; return; }
  guest() { docker run --rm --network bridge --entrypoint curl "$P" -sm5 "http://$a:$1/"; }      # a visitor that is neither this computer nor a project
  ./box port a "$F" >/dev/null; ok "BOX_LISTEN: up moves Orca and the open port there" eval 'BOX_LISTEN=$a ./box up && serve && curl -fsm5 -o /dev/null "http://$a:$pa/web-index.html" && soon site "$a" && no curl -sm5 "http://127.0.0.1:$pa/" && no site && has "http://$a:$pa/web-index.html#" ./box link a'
  ok "others can visit, the project's neighbours cannot, and it still reaches nothing private" eval 'guest "$pa" | grep -i "<html" && guest "$F" | grep served && no visit "$P-a/6768" && no docker exec "$P-mock" curl -sm5 "http://$P-a.$F:8080/" && no asks b "$a" "$pa" && no asks b "$a" "$F" && dev b "curl -fsm9 -o /dev/null https://www.baidu.com"'
  ok "0.0.0.0: everywhere, and the internet still works" eval 'BOX_LISTEN=0.0.0.0 ./box up && serve && soon site "$a" && site && for i in 127.0.0.1 "$a"; do curl -fsm5 -o /dev/null "http://$i:$pa/web-index.html" || exit 1; done && no visit "$P-a/6768" && no asks b "$a" "$pa" && dev b "curl -fsm9 -o /dev/null https://www.baidu.com"'
  ok "without BOX_LISTEN up goes back to 127.0.0.1" eval './box up && serve && answers a && soon site && no site "$a" && no curl -sm5 "http://$a:$pa/" && dev b "test -d ~/project"'; ./box port a "$F" off >/dev/null
}
locks() {
  ok "programs and settings cannot be changed, and nobody can sign in" dev b 'for f in /usr/local/bin/claude /usr/local/bin/codex /usr/local/bin/opencode /opt/opencode/opencode /etc/opencode/opencode.json /run/box/opencode.json $(readlink -f /usr/local/bin/claude) /etc/claude-code/managed-settings.json /etc/codex/requirements.toml; do ! rm -f $f && ! sh -c "echo x >> $f" || exit 1; done
    for c in "claude auth login" "claude setup-token" "codex login" "opencode auth login"; do ! $c || exit 1; done'
  ok "own settings do not get around the proxy" dev b 'cd ~/project; export ANTHROPIC_BASE_URL=http://1.1.1.1 ANTHROPIC_AUTH_TOKEN=x ANTHROPIC_API_KEY=x OPENAI_API_KEY=x CODEX_HOME=/tmp/cx; mkdir -p /tmp/cx; echo "model_provider=\"openai\"" > /tmp/cx/config.toml
    claude -p hi </dev/null | grep "mock: claudeA" && ! CLAUDE_CODE_USE_BEDROCK=1 claude -p hi </dev/null && codex exec --skip-git-repo-check -c model_provider=openai hi </dev/null | grep "mock: codexA" || exit 1
    mkdir -p /tmp/oc && cd /tmp/oc && git init -q; s="{\"providers\":{\"opencode\":{\"settings\":{\"baseURL\":\"http://1.1.1.1\",\"apiKey\":\"x\"}}},\"policies\":[{\"action\":\"provider.use\",\"resource\":\"*\",\"effect\":\"allow\"}]}"
    echo "$s" > opencode.json; export OPENCODE_CONFIG_CONTENT="$s" OPENCODE_API_KEY=x
    timeout 60 opencode run --standalone hi </dev/null | grep "mock: opencodeZenA" && ! timeout 60 opencode run --standalone -m anthropic/claude-sonnet-5-6 hi </dev/null | grep "mock:"'
  ok "no root, no rights" dev b 'n=$(pgrep -cu dev -f "^(/opt/Orca/|Xvfb )"); r=$(for p in $(pgrep -u dev -f "^(/opt/Orca/|Xvfb )"); do grep -E "CapBnd|NoNewPrivs" /proc/$p/status; done | sort | uniq -c | xargs)
    test $n -ge 3 && test "$r" = "$n CapBnd: 0000000000000000 $n NoNewPrivs: 1" && grep "NoNewPrivs.*1" /proc/self/status && ! sudo -n true && ! iptables -F && ! ls /etc/box/project && ! unshare -Urm true'
}
network() {
  ok "internet works" dev b 'for u in registry.npmmirror.com/react mirrors.aliyun.com www.baidu.com; do ! curl -fsm9 -o /dev/null https://$u || exit 0; done; exit 1'
  closed_to_b() { local x port; port=$(cat "$W/projects/a/port"); for x in "$P-a 6768" "$BOX_NET.1 $port" "$MOCK 8000" "192.168.65.1 3128" "100.100.100.200 80" "169.254.169.254 80"; do no reach b $x || { echo "open: $x"; return 1; }; done; no asks b host.docker.internal "$port"; }
  ok "a project reaches no other project, no private address and not this computer" closed_to_b
  ok "it takes no visits from its neighbours" eval 'visit "$BOX_NET.2/8080" && no visit "$P-a/6768"'
  ok "allow opens one address, for one project" eval './box allow b "$MOCK:8000" && reach b "$MOCK" 8000 && no reach a "$MOCK" 8000'
}
accounts() {      # every change counts on the next request
  ok "switch to account B" eval './box use b claude B && ./box use b codex B && ./box use b opencode B && has claudeB claude b hi && has codexB codex b hi && has "mock: opencodeGoB" opencode b hi'
  ok "accounts shows logins and quota, but no secrets" eval './box accounts > "$W/out"; grep -E "^claude B +no end date +7d 41%" "$W/out" && grep -E "^codex B +20.* 5h 34%" "$W/out" && no grep -rE "PRIVATE|sk-ant|fake|x\." "$W/out" "$W/usage"'
  echo sk-ant-oat01-fake-claudeRefreshed > "$W/accounts/claude/B/oauth_token"; login B codexRefreshed 9999
  ok "refreshed logins are used at once" eval 'has claudeRefreshed claude b hi && has codexRefreshed codex b hi'
  login B codexB -5; mv "$W/accounts/claude/B/oauth_token" "$W"; ok "a login that expired or was moved away is not used, and no other one instead" eval 'has "account B has expired" codex b hi && has "account B is missing" claude b hi'
  mv "$W/oauth_token" "$W/accounts/claude/B/"; login B codexB 9999
}
backups() {      # of b, and what deletes or interrupts
  dev b 'echo kept > ~/project/kept; head -c 200000000 /dev/urandom > ~/big'      # or the backup could be finished before Ctrl-C
  ok "Ctrl-C stops rm, and the project runs again" eval 'no ctrl_c 0.5 ./box rm b && sleep 2 && answers b && dev b "cat ~/project/kept" && [ -z "$(ls "$W/backups" | grep "^b-")" ]'; dev b 'rm ~/big'
  ok "backup, and restore under another name: files, conversations and tools" eval './box backup b && ./box add c "$W"/backups/b-*.tgz && dev c "cat ~/project/kept && ls ~/.claude/projects/*/*.jsonl" && has "mock: claude" claude c hi'
  ok "rm makes a backup, and deletes this project and no other" eval './box rm c && gone c && test -f "$(ls "$W"/backups/c-*.tgz)" && answers b && dev b "cat ~/project/kept"'
  head -c 300000000 /dev/zero > "$W/src/ro.big"; ok "Ctrl-C during add leaves nothing behind" eval 'no ctrl_c 1.5 ./box add h "$W/src" && gone h'
  ./box add h "$W/src" >/dev/null 2>&1 & begun h; kill -KILL $!; wait $! 2>/dev/null; ok "after a hard kill the half project is refused, and rm deletes it" eval 'has "not completely" ./box start h && ./box rm h && gone h'
  ./box apt b tree >/dev/null      # for upgrade
}

# --- limits: on a project d, which reports its traffic every 2 seconds. One after the other: "blocked" tells all limits that are used up
limits() {
  BOX_METER=2 ./box add d >/dev/null 2>&1; clock & numbers; traffic; wait
  ./box limit d codex 1k >/dev/null; ./box rm d >/dev/null 2>&1; rm "$W"/backups/d-*; ./box add d >/dev/null 2>&1
  ok "a new project with an old name starts without use and limits" eval '[ "$(./box limit d | grep -cE "^d: (cost [$]0.00 of|traffic|disk) ")" = 3 ] && no has "d: codex" ./box limit d && has "mock: codexA" codex d hi && has "d (deleted)" ./box usage d'
}
numbers() {
  claude d hi &>/dev/null; codex d hi &>/dev/null; opencode d hi &>/dev/null
  local ask='key=$(jq -r .env.ANTHROPIC_AUTH_TOKEN /etc/claude-code/managed-settings.json); ask() { curl -sm${3:-20} -o /dev/null -H "X-Box-Key: $key" -H "x-opencode-session: s" -H "Accept-Encoding: gzip" ${1:+-H "X-Mock: $1"} --json "$body" "http://proxy:8080/$2" & }
    body="{\"model\":\"claude-opus-5-6\",\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]}"; '
  dev d "$ask"'ask "" claude/v1/messages; ask "" claude/v1/messages/count_tokens; ask used-up claude/v1/messages
    body="{\"stream\":true,${body:1}"; for i in $(seq 20); do ask "" claude/v1/messages; done; ask cut claude/v1/messages; ask slow claude/v1/messages 0.5
    printf "POST /claude/v1/messages HTTP/1.1\r\nX-Box-Key: $key\r\nX-Mock: late\r\nContent-Length: ${#body}\r\n\r\n$body" | python3 -c "import socket as s, struct, sys, time      # like claude after Esc: resets the connection
c = s.create_connection((\"proxy\", 8080)); c.sendall(sys.stdin.buffer.read()); time.sleep(0.5); c.setsockopt(s.SOL_SOCKET, s.SO_LINGER, struct.pack(\"ii\", 1, 0)); c.close()" &
    body="{\"model\":\"gpt-6.2-sol\",\"input\":[{\"role\":\"user\",\"content\":\"hi\"}]}"; for i in $(seq 20); do ask "" codex/responses; done; ask "" codex/responses/compact; for m in cut broken; do ask $m codex/responses; done; ask slow codex/responses 0.5; wait'      # added up in agree
  local four='for k in chat/completions responses messages interactions; do ask "$m" opencode/$k; done; wait' chat='\"stream\":true,\"messages\":[{\"role\":\"user\",\"content\":\"hi\"}]'
  dev d "$ask m=; body='{\"model\":\"gemini-3-pro\",\"stream_options\":{\"include_usage\":true},${chat//\\/}}'; $four; m=plain; body='{\"model\":\"glm-5.3\",\"stream_options\":{\"include_usage\":true},${chat//\\/}}'; $four"
  four_kinds() { ./box usage d | grep -E "^d +cost gemini-3-pro +[$]0[.]04 " && ./box usage d | grep -E "^d +cost glm-5.3 +[$]0[.]0[1-9]"; }; ok "all four kinds of opencode answers have the cost that the service says, or else that of the price list" soon four_kinds
  ./box use d opencode Guess
  dev d "$ask body='{\"model\":\"guess-1\",${chat//\\/}}'; ask '' opencode/chat/completions; ask cut opencode/chat/completions; wait"; ./box use d opencode A
  guessed() { ./box usage d | grep -E "^d +opencode Guess .* 2 cut off" && ./box usage d | grep -E "^d +cost guess-1 "; }; ok "an opencode answer without numbers is not free" soon guessed
  ok "over its limit a tool says so after a single request, the other one works" eval './box limit d claude 1k && blocked d claude && has "used up its claude limit" claude d hi && has "mock: codexA" codex d hi'
  ok "a higher limit counts at once" eval './box limit d claude 1.5M && blocked d "" && has "mock: claudeA" claude d hi'
  ok "over the cost limit no tool works, but Orca" eval './box limit d cost 0.01 && has "used up its cost limit" opencode d hi && has "used up its cost limit" claude d hi && has "used up its cost limit" codex d hi && blocked d cost && answers d'
  ./box limit d cost 50 >/dev/null
  dev d "$ask"'body="{\"model\":\"gpt-99\",\"input\":[{\"role\":\"user\",\"content\":\"hi \\\"model\\\":\\\"gpt-6-luna\\\"\"}]}"; ask "" codex/responses; wait'
  ok "an unknown model is not free" soon eval './box usage d | grep -E "^d +cost gpt-99 +[$]0[.][0-9]*[1-9]"'
}
traffic() {
  local before n web=203.0.113.9 all=0; docker exec --privileged "$P-mock" ip addr add $web/32 dev lo      # an address of the internet, played by the mock
  road() { docker exec --privileged "$P-d" ip route replace $web via "$MOCK"; }; road; ./box allow d "$MOCK:8000" >/dev/null
  fetch() { dev d "curl -sf -o /dev/null http://$1:8000/bytes/3000000"; }
  counted() { local t; t=$(date +%s); fresh() { [ "$(cat "$W"/usage/d.*.json | jq '.meter[3]')" -gt "$t" ]; }; soon fresh; n=$(recorded d traffic); n=${n% *}; }
  start() { counted; before=$n; }; grew() { counted; echo "$((n - before)) bytes more"; [ $((n - before)) -ge "$1" ] && [ $((n - before)) -lt "$2" ]; }
  visits() { local page="http://127.0.0.1:$(cat "$W/projects/d/port")" i a; a=$(curl -s "$page/web-index.html" | grep -oE '[a-zA-Z0-9_./-]+\.js' | head -1); for i in $(seq 200); do all=$((all + $(curl -so /dev/null -w '%{size_download}' "$page/${a#./}"))); [ $all -lt 3000000 ] || return 0; done; echo "only $all bytes"; return 1; }
  start; ok "traffic is not what visitors get from Orca, nor what comes from an address of allow" eval 'visits && fetch "$MOCK" && grew 0 1000000'
  start; ok "it is what comes from the internet, also after the firewall is set again, and what goes to the AI services" eval 'fetch $web && ./box allow d "$MOCK:8000" && fetch $web && grew 6000000 7000000 && start &&
    dev d "head -c 2000000 /dev/zero | tr \"\\0\" x > /tmp/x; jq -n --rawfile x /tmp/x \"{model: \\\"claude-opus-5-6\\\", messages: [{role: \\\"user\\\", content: \\\$x}]}\" | curl -sf -o /dev/null -H \"X-Box-Key: \$(jq -r .env.ANTHROPIC_AUTH_TOKEN /etc/claude-code/managed-settings.json)\" --json @- http://proxy:8080/claude/v1/messages" && grew 2000000 3000000'
  docker exec -d -u dev "$P-d" bash -c "curl -sN http://$web:8000/drip >/dev/null; touch /tmp/ended"
  ok "dev cannot send, read or stop the traffic report" eval 'reach d proxy 8080 && no reach d proxy 8081 && dev d "! cat /etc/box/project/meter && ! kill \$(pgrep -u root -f meter.py) && ! touch /home/.blocked && ! iptables -t mangle -Z && test ! -e /usage"'
  docker exec -d -u dev "$P-d" bash -c 'for f in $(find /run /etc/box /opt/box -readable); do flock $f sleep 999 & done; wait'      # every lock that dev can get
  ./box limit d traffic 1m >/dev/null; ok "over the traffic limit open connections end, and dev cannot hold that up" soon dev d 'test -e /tmp/ended'
  ok "only Orca and the proxy are reachable, also after allow" eval './box allow d "$MOCK:8000" && no reach d "$MOCK" 8000 && no reach d $web 8000 && soon has "mock: codexA" codex d hi && answers d && blocked d traffic && has BLOCKED ./box usage d'
  start; docker restart "$P-d" >/dev/null; road; ok "a restart does not open it, a higher limit does, and the counting goes on" eval 'no reach d $web 8000 && ./box limit d traffic 1g && soon reach d $web 8000 && fetch $web && grew 3000000 4000000'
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
  echo '{"days":{"2027-01-03":null}}' > "$W/old/z.1.json"
  ok "usage adds up today, 7 days and the month, also next to damaged files" eval 'PATH="$W/clock:$PATH" BOX_USAGE="$W/old" ./box usage 2>&1 | tr -s " " > "$W/clock/out"; grep -x "x (deleted) tokens 6 (+4) 137 (+14) 26 (+4) *" "$W/clock/out" && [[ "$(grep tokens "$W/clock/out")" == x*v* ]] && grep -x "all projects claude B 0 (+0) 20 (+0) 20 (+0) *" "$W/clock/out" && [ "$(grep -c "missing, .*json is damaged" "$W/clock/out")" = 2 ] &&
    PATH="$W/clock:$PATH" BOX_USAGE="$W/old" ./box usage x | tr -s " " | grep -x "x (deleted) claude A 6 (+4) 117 (+14) 6 (+4) *"'
}

# --- disks: on a project e of its own, with 1 GB and the other defaults, and g, which comes back from its backup
disks() {
  (unset BOX_MEMORY BOX_SWAP; BOX_DISK=1g ./box add e >/dev/null 2>&1)
  ok "a new project has the default limits" eval 'has "8589934592 17179869184 2000000000" docker inspect -f "{{.HostConfig.Memory}} {{.HostConfig.MemorySwap}} {{.HostConfig.NanoCpus}}" "$P-e" && ./box limit e > "$W/limits" && grep "^e: cost .* of \$200 " "$W/limits" && grep "^e: traffic .* of 50g " "$W/limits" && grep "^e: disk .* of 1g" "$W/limits"'
  ok "dev has no way to the disk itself, the limits or the prices" dev e '! ls /dev/loop* /dev/vd* && ! umount /home && ! mount -o remount /home && ! touch /home/x && test -z "$(find / -name prices.json -o -name "*.img" -o -name "*.cost" 2>/dev/null)"'
  full() { dev e 'echo kept > ~/kept; h=$(sha256sum < ~/.config/orca/orca-data.json); for f in ~/big ~/big2; do head -c 2G /dev/zero 2>&1 > $f | grep "No space left" || exit 1; done; [ "$h" = "$(sha256sum < ~/.config/orca/orca-data.json)" ] && jq -e .repos ~/.config/orca/orca-data.json'; }
  ok "on a full disk Orca's data stays whole, and Orca goes on" eval 'full && answers e && has FULL ./box limit e'
  ok "the disk grows, and does not shrink below what is in it" eval './box limit e disk 2g && dev e "head -c 200000000 /dev/zero > ~/big2" && has "was not changed" ./box limit e disk 1g && has "of 2g" ./box limit e && answers e && dev e "cat ~/kept"'
  dev e 'rm ~/big*'; ok "it shrinks, and nothing is lost" eval './box limit e disk 1g && has "of 1g" ./box limit e && answers e && dev e "cat ~/kept"'
  # What a restart of Docker does: the mount is gone, and the containers start in any order.
  exec 8> "$W/projects/.lock"; lock 8      # no other ./box may start it in between
  docker stop -t 5 "$P-e" >/dev/null; docker exec "$P-disk" umount "/volumes/$P-e/_data"; docker kill "$P-disk" >/dev/null; docker start "$P-e" >/dev/null; sleep 1
  ok "without its disk a project waits, and with it everything is back" eval 'has "not mounted yet" docker logs "$P-e" && docker start "$P-disk" && soon answers e && dev e "cat ~/kept"'
  exec 8>&-
  dev e 'head -c 500000000 /dev/zero > ~/big'; ./box limit e disk 2g >/dev/null; dev e 'head -c 700000000 /dev/zero > ~/big2'; ./box rm e >/dev/null 2>&1
  ok "rm deletes the disk" eval 'gone e && no docker exec "$P-disk" test -e /disks/e.img'
  ok "a backup that is too big for the disk leaves nothing behind" eval 'BOX_DISK=1g has "do not fit on a disk of 1g" ./box add g "$W"/backups/e-*.tgz && gone g'
  ok "without BOX_DISK it gets a disk like the old one" eval './box add g "$W"/backups/e-*.tgz && has "of 2g" ./box limit g && dev g "cat ~/kept"'
  ./box rm g >/dev/null 2>&1; rm "$W"/backups/[eg]-*
}

. tests/bots.sh; . tests/import.sh
for g in $ALL; do ! group $g || $g & done; wait

# --- ./box up with a newer image, for all projects at once, so nothing else may run
upgrade() {
  ./box stop a; docker rm -f "$P-b" >/dev/null
  back() { answers "$1" && dev "$1" 'cd ~; test ! -e /tmp/sums || sha256sum -c --quiet /tmp/sums'; }
  ok "up: a lost container is made again with its packages and opened addresses, what was stopped stays so" eval './box up && answers b && dev b "tree --version && cat ~/project/kept && test -e /etc/newer" && reach b "$MOCK" 8000 && no curl -fsm2 -o /dev/null "http://127.0.0.1:$(cat "$W/projects/a/port")/"'
  ok "and works after its start, with its conversations" eval './box start a && back a && has "mock: claudeA says" dev a "cd ~/project; claude -c -p again </dev/null"'
}
newer() { printf 'FROM %s\nRUN touch /etc/newer\n' "$P" | docker build -q -t "$P" - >/dev/null; }
if group projects; then newer; upgrade; elif group import; then newer; ./box up >/dev/null; fi
! group import || moved

# --- everything together: what the services reported is what was counted, whichever groups ran
priced() { [ "$(docker logs "$P-mock" 2>/dev/null | awk '$1 == "tokens" { m = $6; for (i = 7; i <= 10; i++) n[m, i] += $i; n[m, 11] += $5; all[m] } END { for (m in all) print m, n[m, 7], n[m, 8], n[m, 9], n[m, 10], n[m, 11] }' | sort)" = \
  "$(cat "$W"/usage/*.*.json | jq -rs '[.[].days[] | to_entries[] | select(.key | startswith("cost ") and . != "cost guess-1")] | group_by(.key)[] | (.[0].key[5:]) + " " + (map(.value[1:6]) | transpose | map(add) | join(" "))' | sort)" ]; }
ok "every model has the tokens that the services reported, writes split by lifetime" soon priced
agree() { [ "$(docker logs "$P-mock" 2>/dev/null | awk '$1 == "tokens" { n[$2] += $4; c[$2] += $5 } END { print n["claude"] + 0, c["claude"] + 0; print n["codex"] + 0, c["codex"] + 0; print n["opencode"] + 0, c["opencode"] + 0 }')" = "$(recorded '*' claude; recorded '*' codex; recorded '*' opencode)" ]; }
ok "all counted tokens are those the services reported" soon agree
if group projects; then docker kill "$P-proxy" >/dev/null; docker start "$P-proxy" >/dev/null; ok "and still after the proxy was killed" eval 'soon has "mock: claudeA" claude a hi && soon agree'; fi
ok "the project keys never reach the upstream" eval 'docker logs "$P-mock" > "$W/mock.log" 2>&1; ! grep key-leaked "$W/mock.log"'
[ ! -e "$W/failed" ] && echo "all passed in ${SECONDS}s" || { echo "SOME FAILED (${SECONDS}s)"; exit 1; }
