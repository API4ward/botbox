#!/bin/bash
# What box itself does on this computer, with stand-ins for docker, curl and the list of addresses: needs no Docker, creates nothing outside its folder, and takes seconds.
set -uo pipefail; cd "$(dirname "$0")/.."; W=$(mktemp -d /tmp/pbx-host.XXXXXX); trap 'rm -rf "$W"' EXIT; . tests/common.sh
for i in jq git openssl column perl script; do command -v $i >/dev/null || { echo "tests: $i is missing"; exit 1; }; done
unset ${!BOX_*}; D=$PWD; . ./platform.sh      # nothing from the shell that starts it

# Every part has a computer of its own: a folder with the only programs that box finds, and settings.
computer() {   # computer <name>
  H=$W/$1; B=$H/bin; mkdir -p "$B" "$H"/{projects/shop,usage,accounts/{claude,codex,opencode}/A}; local i
  for i in bash sh env uname dirname realpath id readlink cat sed cut tr grep awk ls ps basename seq sleep mkdir mv cp rm rmdir touch chmod find sort xargs head tail mktemp date wc tee stty cmp script perl \
      jq openssl git column lockf netstat flock ss tar gzip df dpkg apt-get brew; do [ ! -e "$(command -v $i)" ] || ln -s "$(command -v $i)" "$B/$i"; done
  echo 18101 > "$H/projects/shop/port"; echo shop.x > "$H/projects/shop/key"; echo 1g 1 > "$H/projects/shop/limits"; for i in claude codex opencode; do echo A > "$H/projects/shop/$i"; done
  printf '#!/bin/bash\nexit 0\n' > "$B/curl"; printf '#!/bin/bash\nprintf "\\tinet %%s netmask 0xff\\n" 127.0.0.1 192.0.2.10\n' > "$B/ifconfig"; printf '#!/bin/bash\nprintf "1: x    inet %%s/24 scope global\\n" 127.0.0.1 192.0.2.10\n' > "$B/ip"
  cat > "$B/docker" <<'D'
#!/bin/bash
H=$(dirname "$(dirname "$0")"); echo "$*" >> "$H/log"
[ "$1" = buildx ] || [ ! -e "$H/error" ] || { cat "$H/error" >&2; exit 1; }
case "$*" in "run "*"tar "*"-xf -"*|"build "*" -") cat > /dev/null ;; esac      # like the real one it reads what comes in, or tar can end with "Write error"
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
  chmod 755 "$B"/{docker,curl,ifconfig,ip}; }
box() { env PATH="$B" BOX_ACCOUNTS="$H/accounts" BOX_PROJECTS="$H/projects" BOX_USAGE="$H/usage" "$@" ./box ${args[@]+"${args[@]}"}; }
run() { args=("$@"); box; }                                   # run <arguments of box>
with() { local v=$1; shift; args=("$@"); box "$v"; }          # with <VARIABLE=value> <arguments of box>
programs() {
  computer programs; ok "the scripts have no syntax errors" eval 'for f in box platform.sh tests/*.sh; do bash -n $f || exit 1; done'
  for i in docker jq; do mv "$B/$i" "$H/away"; ok "without $i it says so at once, and how to install it" eval 'has "missing: '$i'" run ls && has "  " run ls && no run ls'; mv "$H/away" "$B/$i"; done
  ok "nothing of this reached Docker" eval 'no grep -vE "^(buildx )?version" "$H/log"'
}
engine() {
  computer engine; echo "Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?" > "$H/error"
  ok "Docker that does not run: what to do" eval 'has "Docker does not answer." run ls && has "$START" run up'
  ok "switching accounts and limits work without Docker" eval 'echo sk > "$H/accounts/claude/A/oauth_token"; run use shop claude A && run limit shop claude 5m && has "Docker does not answer" run limit shop disk 5g'
  ok "ls --json then fails, and prints nothing that looks like an answer" eval 'no run ls --json 2>/dev/null && [ -z "$(run ls --json 2>/dev/null)" ]'
  rm "$H/error"; echo 20.10.24+dfsg1 > "$H/version"; ok "an old Docker is refused" has "needs version 26" run up; echo 26.0.0 > "$H/version"; ok "version 26 is enough" run ls
}
net() {
  computer net; local p=$H/projects; cp -R "$p/shop" "$p/blog"; echo 18102 > "$p/blog/port"; echo 2g 1 512m > "$p/blog/limits"; made() { grep "^create .* -p " "$H/log" | grep -oE -- '-p [^ ]*' | sort -u | cut -c4- | xargs; }
  urls() { [ "$(run ls --json | jq -r '.projects[] | .address, .url' | xargs)" = "$1" ]; }
  ok "without settings projects listen on 127.0.0.1, and only one with a third limit has swap" eval 'with BOX_SWAP=3g up && grep -e "--memory 1g --memory-swap 1g " "$H/log" && grep -e "--memory 2g --memory-swap 2560m " "$H/log" && [ "$(made)" = "127.0.0.1:18101:6768 127.0.0.1:18102:6768" ] && [ "$(run link shop 2>&1)" = "link: http://127.0.0.1:18101" ] && urls "127.0.0.1 http://127.0.0.1:18102 127.0.0.1 http://127.0.0.1:18101"'
  : > "$H/log"; echo 8900 > "$p/shop/forward"
  ok "BOX_LISTEN: Orca and opened ports listen there, up says so, and links and ls know it also later" eval 'has "now listens on 192.0.2.10" with BOX_LISTEN=192.0.2.10 up && [ "$(made)" = "192.0.2.10:18101:6768 192.0.2.10:18102:6768 192.0.2.10:8900:8080" ] && [ "$(run link shop 2>&1)" = "link: http://192.0.2.10:18101" ] && has "shop 8900: 192.0.2.10:8900" run port shop && has " http://192.0.2.10:18101 " run ls && urls "192.0.2.10 http://192.0.2.10:18102 192.0.2.10 http://192.0.2.10:18101"'
  ok "another BOX_LISTEN before link changes nothing, and says what does" has "shop listens on 192.0.2.10, not on 127.0.0.1; ./box up" with BOX_LISTEN=127.0.0.1 link shop
  : > "$H/log"; ok "a wrong address, or one that this computer does not have, is refused before anything changes" eval 'for a in localhost 300.1.1.1 1.2.3 010.0.0.1 ::1 "1.2.3.4 -v"; do has "is not an IPv4 address" with "BOX_LISTEN=$a" up || exit 1; done; has "this computer has no such address now, so nothing was changed. It has: 127.0.0.1 192.0.2.10" with BOX_LISTEN=192.0.2.1 up && [ -z "$(made)" ]'
  ok "0.0.0.0 is never in a link; it says how to make one for other devices" eval 'with BOX_LISTEN=0.0.0.0 up && has "0.0.0.0:18101:6768" made && has "link: http://127.0.0.1:18101" run link shop && has "BOX_URL=http://" run link shop && no has "0.0.0.0" run link shop && urls "127.0.0.1 http://127.0.0.1:18102 127.0.0.1 http://127.0.0.1:18101"'
  ok "BOX_URL is in links: with the port of each project, or with its name" eval '[ "$(with BOX_URL=https://box.example.com/ link shop 2>&1)" = "link: https://box.example.com:18101" ] && has "link: https://box.example.com:18102" with BOX_URL=https://box.example.com link blog && has "link: https://shop.example.com" with "BOX_URL=https://{name}.example.com" link shop && [ "$(with "BOX_URL=https://example.com/{name}" ls --json | jq -r ".projects[].url" | xargs)" = "https://example.com/blog https://example.com/shop" ]'
  ok "a wrong BOX_URL is refused" eval 'for a in box.example.com ftp://x https://box.example.com:443 https://x/y "https://{name}.x y"; do has "must look like https://" with "BOX_URL=$a" link shop || exit 1; done'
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
  echo official > "$H/broken"; ok "servers that fail are replaced by the others" eval '[ "$(again run up)" = "$official $official mirror=cn" ]'; echo once > "$H/broken"; ok "but not after a single failure" eval '[ "$(again run up)" = "$official $official" ]'; printf 'cn\nofficial\n' > "$H/broken"; ok "if none works it says what to do" has "BOX_MIRROR=cn ./box up or" run up; rm "$H/broken"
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
}
shown() {      # a tool without a login does not look as if the project had one
  computer shown; local a=$H/accounts p=$H/projects/shop; zen() { echo '{"service":"zen","key":"sk-fake"}' > "$a/opencode/$1/auth.json"; }
  ok "ls: a project without any login says so" eval 'has " claude -  codex -  opencode -  memory " run ls && has "without any login (-), so no bot can answer: shop. ./box login" run ls'
  rm -r "$a"/{claude,codex}; zen A; ok "ls: only the tools with a login have an account, whatever was noted at the last start" eval 'printf "claude\ncodex\n" > "$p/logins"; has " claude -  codex -  opencode A  memory " run ls && no has "without any login" run ls'
  mkdir -p "$a"/{claude,codex}/{A,B}; echo old > "$a/codex/A/auth.json"; echo sk > "$a/claude/A/oauth_token"; ok "ls: a new login shows at once, a damaged one not" has " claude A  codex -  opencode A  memory " run ls
  refuses() { local w; for w in "claude B" "codex A" "opencode B" "codex X"; do has "$w has no login, so nothing was changed" run use shop $w && no run use shop $w 2>/dev/null || return 1; done; has "./box use <name>" run use shop claude; [ "$(cat "$p"/{claude,codex,opencode} | xargs)" = "A A A" ]; }; ok "use refuses an account without a login, and says how to make one" refuses
}
names() {      # what Docker has for an installation: botbox, or projectbox if it is older than that name
  computer names; local p=$H/projects; named() { : > "$H/log"; "${@:2}" >/dev/null 2>&1; [ "$(grep -oE '(^| |/)(botbox|projectbox|mine)(-proxy|-disk|-shop)?( |$)' "$H/log" | grep -oE 'botbox|projectbox|mine' | sort -u | xargs)" = "$1" ] || { cat "$H/log"; return 1; }; }      # named <name> <command>
  ok "an installation from before the name botbox keeps its names in Docker" eval 'for c in up "stop shop" "start shop" ls "ls --json" "backup shop" "limit shop disk 5g"; do run $c >/dev/null 2>&1; done; named projectbox run up && named projectbox run stop shop && named projectbox run backup shop && [ ! -e "$p/.prefix" ]'
  rm -r "$p"; ok "ls --json in a new one changes nothing, and works without projects" eval '[ "$(run ls --json)" = "{\"projects\":[]}" ] && [ ! -e "$p" ]'
  echo "Cannot connect" > "$H/error"; ok "a new one is called botbox, whatever its first command is, also without Docker" eval 'run accounts && [ "$(cat "$p/.prefix")" = botbox ] && no run up'; rm "$H/error"
  mkdir "$p/shop"; echo 18101 > "$p/shop/port"; echo 1g 1 > "$p/shop/limits"; echo shop.x > "$p/shop/key"; for i in claude codex opencode; do echo A > "$p/shop/$i"; done; ok "and stays so when it has projects" eval 'named botbox run up && named botbox run stop shop && [ "$(run ls --json | jq -r ".projects[0].name")" = shop ]'
  ok "BOX_PREFIX goes before both" eval 'named mine with BOX_PREFIX=mine up && rm "$p/.prefix" && named mine with BOX_PREFIX=mine up && named projectbox run up'
}
. tests/packages.sh
programs & engine & names & shown & net & spent & mirrors & logins & needs & values & mistakes & outside & addresses & wait
[ ! -e "$W/failed" ] && echo "all passed in ${SECONDS}s" || { echo "SOME FAILED (${SECONDS}s)"; exit 1; }
