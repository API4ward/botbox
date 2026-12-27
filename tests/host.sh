#!/bin/bash
# What box itself does on this computer, with stand-ins for docker, tailscale and curl: needs no Docker, creates nothing outside its folder, and takes seconds.
set -uo pipefail; cd "$(dirname "$0")/.."; W=$(mktemp -d /tmp/pbx-host.XXXXXX); trap 'rm -rf "$W"' EXIT; . tests/common.sh
for i in jq git openssl column perl script; do command -v $i >/dev/null || { echo "tests: $i is missing"; exit 1; }; done
unset ${!BOX_*}; export BOX_TAILSCALE=$W/none; D=$PWD; . ./platform.sh      # nothing from the shell that starts it, and never the real Tailscale, which box also finds outside PATH

# Every part has a computer of its own: a folder with the only programs that box finds, and settings.
computer() {   # computer <name>
  H=$W/$1; B=$H/bin; mkdir -p "$B" "$H"/{projects/shop,usage,accounts/{claude,codex,opencode}/A}; local i
  for i in bash sh env uname dirname realpath id readlink cat sed cut tr grep awk ls ps basename seq sleep mkdir mv cp rm rmdir touch chmod find sort xargs head tail mktemp date wc tee stty cmp script perl \
      jq openssl git column lockf netstat flock ss tar gzip df dpkg apt-get brew; do [ ! -e "$(command -v $i)" ] || ln -s "$(command -v $i)" "$B/$i"; done
  echo 18101 > "$H/projects/shop/port"; echo shop.x > "$H/projects/shop/key"; echo 1g 1 > "$H/projects/shop/limits"; for i in claude codex opencode; do echo A > "$H/projects/shop/$i"; done
  printf '#!/bin/bash\nexit 0\n' > "$B/curl"
  cat > "$B/docker" <<'D'
#!/bin/bash
H=$(dirname "$(dirname "$0")"); echo "$*" >> "$H/log"
[ "$1" = buildx ] || [ ! -e "$H/error" ] || { cat "$H/error" >&2; exit 1; }
case "$*" in
"version "*) cat "$H/version" 2>/dev/null || echo 29.1.3 ;;
"image inspect -f {{with"*) cat "$H/image" 2>/dev/null ;;
"build "*) for m in cn official; do [[ "$*" != *"mirror=$m"* ]] || ! grep -qs $m "$H/broken" || exit 1; done; ! grep -qs once "$H/broken" || { rm "$H/broken"; exit 1; } ;;
*State.Running*) echo true ;;
"volume inspect "*-disk) ;; "volume inspect "*) exit 1 ;;
*"orca-ide pair --address "*) echo "link: ${@: -1}" ;;
*setup-token*) stty size > "$H/tty"; printf 'Your token:\nsk-ant-oat01-SHOWN-BY-CLAUDE\n' ;;
*"login --device-auth"*) a="$*"; a=${a#*-v }; a=${a%%:/a *}; echo "enter the code"; [ -e "$H/refuse" ] || echo '{"tokens":{"access_token":"fake-codex"}}' > "$a/auth.json" ;;
esac
D
  chmod 755 "$B/docker" "$B/curl"; }
box() { env PATH="$B" BOX_ACCOUNTS="$H/accounts" BOX_PROJECTS="$H/projects" BOX_USAGE="$H/usage" "$@" ./box ${args[@]+"${args[@]}"}; }
run() { args=("$@"); box; }                                   # run <arguments of box>
with() { local v=$1; shift; args=("$@"); box "$v"; }          # with <VARIABLE=value> <arguments of box>
programs() {
  computer programs; ok "the scripts have no syntax errors" eval 'for f in box platform.sh tests/*.sh; do bash -n $f || exit 1; done'
  local i tool=flock; [ "$(uname)" != Darwin ] || tool=lockf
  for i in docker jq openssl column $tool; do mv "$B/$i" "$H/away"; ok "without $i it says so at once, and how to install it" eval 'has "missing: '$i'" run ls && has "  " run ls && no run ls'; mv "$H/away" "$B/$i"; done
  mv "$B/jq" "$B/curl" "$H"; ok "it names all that is missing together" has "missing: jq curl" run ls; mv "$H/jq" "$H/curl" "$B"
  ok "wrong arguments show the help" eval 'for a in "" "login gemini A" "login claude" "login claude ../x" nope; do has "./box add <name>" run $a || exit 1; done'
  ok "nothing of this reached Docker" eval 'no grep -vE "^(buildx )?version" "$H/log"'
}
engine() {
  computer engine; echo "Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?" > "$H/error"
  ok "Docker that does not run: what to do" eval 'has "Docker does not answer." run ls && has "$START" run up'
  ok "switching accounts and limits work without Docker" eval 'echo sk > "$H/accounts/claude/A/oauth_token"; run use shop claude A && run limit shop claude 5m && has "Docker does not answer" run limit shop disk 5g'
  ok "ls --json then fails, and prints nothing that looks like an answer" eval 'no run ls --json 2>/dev/null && [ -z "$(run ls --json 2>/dev/null)" ]'
  echo "permission denied while trying to connect to the docker API at unix:///var/run/docker.sock" > "$H/error"; ok "Docker that the user may not use: what to do" has "may not use Docker" run add x
  rm "$H/error"; echo 20.10.24+dfsg1 > "$H/version"; ok "an old Docker is refused" has "needs version 26" run up; echo 26.0.0 > "$H/version"; ok "version 26 is enough" run ls
}
net() {
  computer net; ok "without Tailscale the link is for this computer" eval 'has "link: http://127.0.0.1:18101" run link shop && no has "Tailscale" run link shop && has "Tailscale is not installed" run up'
  fake_tailscale "$H" "$B"; echo Stopped > "$H/state"; ok "with Tailscale switched off it says how to do without" has "BOX_SERVE=no" run link shop
  ok "and does without" has "link: http://127.0.0.1:18101" with BOX_SERVE=no link shop; rm "$H/state"
  touch "$H/denied"; ok "without the right to use tailscale serve it says so, and the link works here" eval 'has "Access denied" run link shop && has "$SERVE_HELP" run link shop && has "link: http://127.0.0.1:18101" run link shop'
  rm "$H/denied"; ok "with it the link is for all devices" eval '[ "$(run link shop 2>&1)" = "link: https://fake.ts.net:18101" ] && has "https://fake.ts.net:18101" run ls'
  ok "ls --json does not ask Tailscale" eval 'rm "$H/serve.log"; mv "$B/tailscale" "$H/real"; printf "#!/bin/bash\ntouch \"$H/asked\"\n" > "$B/tailscale"; chmod 755 "$B/tailscale"; run ls --json | jq -e ".projects[0].name == \"shop\"" && [ ! -e "$H/asked" ]'; mv "$H/real" "$B/tailscale"
  ok "and has the address for the other devices, also while Tailscale is off" eval 'echo Stopped > "$H/state"; run ls; rm "$H/state"; [ "$(run ls --json | jq -r ".projects[0].url")" = https://fake.ts.net:18101 ]'
  jq '.Web[].Handlers["/"].Proxy = "http://127.0.0.1:5"' "$H/serve.json" > "$H/new"; mv "$H/new" "$H/serve.json"; ok "an entry of somebody else is left alone" has "link: http://127.0.0.1:18101" run link shop
}
spent() {      # which limits are used up, as ls --json tells it
  computer spent; local m r; m=$(date +%Y-%m) r=$H/usage/shop.$(printf shop.x | openssl dgst -sha256 -r | cut -c1-8)
  is() { local b; b=$(run ls --json 2>"$H/errors" | jq -c '.projects[0].blocked'); [ "$b" = "$1" ] && [ ! -s "$H/errors" ] || { echo "wanted: $1; got: $b"; cat "$H/errors"; return 1; }; }
  ok "ls --json: without numbers no limit is used up" eval 'echo 5 > "$r.claude"; is "[]" && echo "{}" > "$r.json" && is "[]" && echo "{\"da" > "$r.json" && is "[]"'
  jq -n --arg d "$m-01" '{days: {($d): {"claude A": [10, 20, 30, 999, 1], "claude B": [1, 2, 3, 999, 0], "codex A": [50, 0, 0, 999, 0], traffic: [70, 30], "cost x": [0.1, 5, 5, 5, 5, 5, 0], "cost y": [0.2, 5, 5, 5, 5, 5, 0]}, "2001-01-01": {"claude A": [500, 0, 0, 0, 0], "opencode A": [500, 0, 0, 0, 0]}}}' > "$r.json"
  limits() { local w; for w in claude codex opencode traffic cost; do rm -f "$r.$w"; [ -z "$1" ] || echo "$1" > "$r.$w"; shift; done; }
  ok "ls --json: those of this month that are reached, without cache reads" eval 'limits "" "" "" "" "" && is "[]" && limits 66 50 1 100 0.3 && is "[\"claude\",\"codex\",\"traffic\",\"cost\"]" && limits 67 51 1 101 0.31 && is "[]"'
  ok "ls --json: a damaged limit hides no other, and nothing is written" eval 'limits x 50 "" "" 0.3; find "$H/usage" "$H/projects" | sort > "$W/before"; is "[\"codex\",\"cost\"]" && find "$H/usage" "$H/projects" | sort | cmp - "$W/before"'
}
mirrors() {
  computer mirrors; built() { grep "^build " "$H/log" | grep -oE 'mirror=(cn|official)|APT_MIRROR=[^ ]*|--build-arg BROWSER_MIRROR= ' | xargs; }
  again() { rm -f "$H/log"; "$@" >/dev/null 2>&1; built; }; local official='mirror=official APT_MIRROR=http://1.ubuntu.com --build-arg BROWSER_MIRROR='
  printf '#!/bin/bash\n[[ "$*" != *speed_download* ]] || { [[ "$*" == *npmmirror* ]] && echo 9000 || echo 100; }\n' > "$B/curl"; ok "a first image takes the faster servers: China" eval '[ "$(again run up)" = mirror=cn ]'
  sed -i.old 's/echo 9000 || echo 100/echo 0 || echo 100/' "$B/curl"; ok "and elsewhere the official ones" eval '[ "$(again run up)" = "$official" ]'
  ok "BOX_MIRROR chooses" eval '[ "$(again with BOX_MIRROR=cn up)" = mirror=cn ] && has "BOX_MIRROR is" with BOX_MIRROR=us up'
  echo official > "$H/broken"; ok "servers that fail are replaced by the others" eval '[ "$(again run up)" = "$official $official mirror=cn" ]'; echo once > "$H/broken"; ok "but not after a single failure" eval '[ "$(again run up)" = "$official $official" ]'; printf 'cn\nofficial\n' > "$H/broken"; ok "if none works it says what to do" has "BOX_MIRROR=cn ./box up or" run up; rm "$H/broken"
  local src; src=$(find Dockerfile rootfs -type f | sort | xargs shasum | shasum | cut -c1-16)      # as all versions of box have made it
  echo "$src|" > "$H/image"; ok "an image from before there was a choice stays" eval '[ -z "$(again run up)" ] && [ "$(again with BOX_MIRROR=official up)" = "$official" ]'
  echo "old|" > "$H/image"; ok "an upgrade keeps the servers" eval '[ "$(again run up)" = mirror=cn ] && echo "old|official" > "$H/image" && [ "$(again run up)" = "$official" ]'
}
logins() {
  computer logins; local t=sk-ant-oat01-fakefakefakefakefakefakefakefake dir=$H/accounts s=$H/shown k=sk-fake-1234567890-opencodeZenA g=$W/logins
  person() { local a=(); while [ "$1" != -- ]; do a+=("$1"); shift; done; shift; typed "$s" ${a[@]+"${a[@]}"} -- env PATH="$B" BOX_ACCOUNTS="$dir" BOX_PROJECTS="$g/projects" BOX_USAGE="$g/usage" ./box login "$@"; }
  ok "claude: a token in several lines is put together, and not shown" eval 'has "saved " person "press Enter twice" "$t\\n  more_1\\n-end \\n" -- claude B && [ "$(cat "$dir/claude/B/oauth_token")" = "${t}more_1-end" ] && no grep -q fakefake "$s"'
  ok "claude: a wrong token changes nothing, and leaves no empty account" eval 'has "nothing was saved" person "press Enter twice" "sk-ant-oat01-short\\n" -- claude C && no ls -d "$dir/claude/C" && has "nothing was saved" person "press Enter twice" "wrong\\n" -- claude B && grep -q "more_1-end$" "$dir/claude/B/oauth_token"'
  ok "codex: the login is saved" eval 'has "saved " person -- codex B && grep -q fake-codex "$dir/codex/B/auth.json"'
  touch "$H/refuse"; echo old > "$dir/codex/B/auth.json"; ok "codex: a login that breaks off leaves the old one" eval 'has "nothing was saved" person -- codex B && [ "$(cat "$dir/codex/B/auth.json")" = old ] && [ "$(ls -A "$dir/codex" | xargs)" = "A B" ]'
  ok "opencode: a key is saved, and not shown" eval 'has "saved " person "zen or go: " zen "not shown" "$k" -- opencode A && no grep -q opencodeZen "$s" && [ "$(jq -r .service,.key "$dir/opencode/A/auth.json" | xargs)" = "zen $k" ]'
  ok "projects with that account are named, and logins are for the owner only" eval 'rm "$g/projects/shop/logins"; has "of: shop" person "zen or go: " go "not shown" "$k" -- opencode A && [ -z "$(find "$dir" -type f \( -perm -040 -o -perm -004 \) | grep -v codex/B)" ]'
  mv "$dir" "$H/real"; mv "$H/real/codex" "$H/codex"; ln -s ../codex "$H/real/codex"; ln -s real "$dir"; rm "$H/refuse"; : > "$H/log"
  linked() { local r c; r=$(realpath "$H/real"); c=$(realpath "$H/codex"); person -- codex L && person "zen or go: " zen "not shown" "$k" -- opencode L && grep -q fake-codex "$c/L/auth.json" && grep -q opencodeZen "$r/opencode/L/auth.json" && [ -L "$dir" ] && [ -L "$r/codex" ] &&
    grep -qF -- "-v $c/.login." "$H/log" && run use shop codex L && has "codex L " run accounts && has "opencode L " run accounts && run up && grep -F -- "-v $r/claude:/accounts/claude:ro -v $c:/accounts/codex:ro -v $r/opencode:/accounts/opencode:ro" "$H/log"; }
  ok "accounts, or a folder in it, can be a link: login, accounts, and what the proxy gets" linked
  ok "claude and codex need a terminal" eval 'has "in a terminal" run login claude A </dev/null'
}
shown() {      # a tool without a login does not look as if the project had one
  computer shown; local a=$H/accounts p=$H/projects/shop; zen() { echo '{"service":"zen","key":"sk-fake"}' > "$a/opencode/$1/auth.json"; }
  ok "ls: a project without any login says so" eval 'has " claude -  codex -  opencode -  memory " run ls && has "without any login (-), so no bot can answer: shop. ./box login" run ls'
  rm -r "$a"/{claude,codex}; ok "accounts: no line and no warning for a tool that nobody uses" eval 'zen A && o=$(run accounts 2>&1) && [[ "$o" == *"opencode A  zen "*shop* && "$o" != *claude* && "$o" != *codex* ]]'
  ok "ls: only the tools with a login have an account, whatever was noted at the last start" eval 'printf "claude\ncodex\n" > "$p/logins"; has " claude -  codex -  opencode A  memory " run ls && no has "without any login" run ls'
  mkdir -p "$a"/{claude,codex}/{A,B}; echo old > "$a/codex/A/auth.json"; echo sk > "$a/claude/A/oauth_token"; ok "ls: a new login shows at once, a damaged one not" has " claude A  codex -  opencode A  memory " run ls
  refuses() { local w; for w in "claude B" "codex A" "opencode B" "codex X"; do has "$w has no login, so nothing was changed" run use shop $w && no run use shop $w 2>/dev/null || return 1; done; has "./box use <name>" run use shop claude; [ "$(cat "$p"/{claude,codex,opencode} | xargs)" = "A A A" ]; }; ok "use refuses an account without a login, and says how to make one" refuses
  echo B > "$p/claude"; ok "a chosen account whose login is gone: - in ls, NO LOGIN in accounts" eval 'has " claude -  codex -  opencode A  memory " run ls && run accounts | grep -E "^claude B +NO LOGIN .* shop$"'
  rm -r "$a"/*; echo A > "$p/claude"; ok "accounts without any login says how to make one" has "no logins yet" run accounts
}
names() {      # what Docker has for an installation: botbox, or projectbox if it is older than that name
  computer names; local p=$H/projects; named() { : > "$H/log"; "${@:2}" >/dev/null 2>&1; [ "$(grep -oE '(^| |/)(botbox|projectbox|mine)(-proxy|-disk|-shop)?( |$)' "$H/log" | grep -oE 'botbox|projectbox|mine' | sort -u | xargs)" = "$1" ] || { cat "$H/log"; return 1; }; }      # named <name> <command>
  ok "an installation from before the name botbox keeps its names in Docker" eval 'for c in up "stop shop" "start shop" ls "ls --json" "backup shop" "limit shop disk 5g"; do run $c >/dev/null 2>&1; done; named projectbox run up && named projectbox run stop shop && named projectbox run backup shop && [ ! -e "$p/.prefix" ]'
  rm -r "$p/shop"; ok "also without projects" named projectbox run up
  rm -r "$p"; ok "ls --json in a new one changes nothing, and works without projects" eval '[ "$(run ls --json)" = "{\"projects\":[]}" ] && [ ! -e "$p" ]'
  echo "Cannot connect" > "$H/error"; ok "a new one is called botbox, whatever its first command is, also without Docker" eval 'run accounts && [ "$(cat "$p/.prefix")" = botbox ] && no run up'; rm "$H/error"
  mkdir "$p/shop"; echo 18101 > "$p/shop/port"; echo 1g 1 > "$p/shop/limits"; echo shop.x > "$p/shop/key"; for i in claude codex opencode; do echo A > "$p/shop/$i"; done; ok "and stays so when it has projects" eval 'named botbox run up && named botbox run stop shop && [ "$(run ls --json | jq -r ".projects[0].name")" = shop ]'
  ok "BOX_PREFIX goes before both" eval 'named mine with BOX_PREFIX=mine up && rm "$p/.prefix" && named mine with BOX_PREFIX=mine up && named projectbox run up'
}
. tests/packages.sh
programs & engine & names & shown & net & spent & mirrors & logins & needs & values & mistakes & outside & addresses & wait
[ ! -e "$W/failed" ] && echo "all passed in ${SECONDS}s" || { echo "SOME FAILED (${SECONDS}s)"; exit 1; }
