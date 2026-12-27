# Part of host.sh: what "./box import" refuses, all of it before anything is created. Each part has a computer of its own.
# No message may show a value; here every value has SECRET in it.
shop() {   # shop <name>: a computer without projects, with a login, the example package in $x and its values in $H/env.yaml
  computer "$1"; x=$H/x; rm -r "$H/projects/shop"; login_there; echo 'SHOP_PASSWORD: SECRET-123' > "$H/env.yaml"; : > "$H/log"; package; }
login_there() { echo '{"service":"zen","key":"sk-fake"}' > "$H/accounts/opencode/A/auth.json"; }
edit() { jq "$1" "$x/${2:-box.json}" > "$H/new" && mv "$H/new" "$x/${2:-box.json}"; }
package() { rm -rf "$x"; cp -R "examples/fruit-shop${1:-}" "$x"; edit ".ports = [28900]"; }      # a fresh copy of the example, or with .zh-CN of the Chinese one, with a port that nobody here uses
nothing() { [ -z "$(ls "$H/projects")" ] && no grep -E "^(build |create|run|network create|volume create)" "$H/log"; }      # was created
refused() {   # refused <message> <arguments of import>
  local want=$1 o; shift; if o=$(run import "$@" 2>&1); then echo "not refused: $want"; return 1; fi
  [[ "$o" == *"$want"* && "$o" != *SECRET* ]] && nothing || { echo "wanted: $want; got: $o"; return 1; }; }
wrong() { local want=$1; shift; package; "$@"; refused "$want" "$x" --env "$H/env.yaml"; }      # wrong <message> <command that spoils the package>
yaml() { printf "$2" > "$H/bad.yaml"; refused "$1" "$x" --env "$H/bad.yaml"; }                    # yaml <message> <content>

needs() {
  shop needs; rm "$H/accounts/opencode/A/auth.json"
  together() { local w; for w in "SHOP_PASSWORD has no value (the password for changing prices" "./box login opencode A" "add: --env env.yaml"; do refused "$w" "$x" || return 1; done; no has "SHOP_CITY has" run import "$x"; }
  ok "import: all that is missing is said together, and how to get it" together
  ok "import: a copy of env.example.yaml that nobody filled in has no values" refused "SHOP_PASSWORD has no value" "$x" --env "$x/env.example.yaml"
  login_there; mkdir "$H/projects/taken"; also() { has "already a project taken" run import "$x" taken && has "SHOP_PASSWORD has" run import "$x" taken; }; ok "import: also a name that is taken" also; rmdir "$H/projects/taken"
  other() { refused "not a whole tar.gz" README.md && refused "no file or folder" "$H/nope" && refused "no file $H/nope" "$x" --env "$H/nope" && has "./box import <file" run import && has "./box import <file" run import a b c && refused "a name is" "$x" Shop; }
  ok "import: something else than a package, or wrong arguments" other
  echo 'OTHER: SECRET' >> "$H/env.yaml"; good() { local o; o=$(run import "$x" --env "$H/env.yaml" 2>&1); [[ "$o" == *"project gets it too: OTHER."* && "$o" != *SECRET* ]] && grep -q "^build " "$H/log" || { echo "$o"; return 1; }; }
  ok "import: a good package passes, with a word about a name that is not in needs" good
  rm -r "$H"/projects/*; : > "$H/log"; package .zh-CN; ok "import: so does the example in Chinese" good; package
  same() { local a=examples/fruit-shop f; diff <(cd $a && find . | sort) <(cd $a.zh-CN && find . | sort) && for f in Dockerfile init.sh start.sh check.sh code/shop-api/server.py; do diff <(code $a/$f) <(code $a.zh-CN/$f | sed "s/8901/8900/; s/苹果/apple/; s|元/公斤|yuan per kg|") || return 1; done
    [ "$(jq -s 'map(.name, .ports[]) | unique | length' $a/box.json $a.zh-CN/box.json)" = 4 ]; }
  code() { sed '/^#/d; /^"""/,/"""$/d; s/ *# .*//' "$1"; }      # without comments
  ok "the two examples have the same files and code, but not the same name and port" same
  later() { local e=$H/projects/fruit-shop/env.yaml; has "ok      values: SHOP_PASSWORD, SHOP_CITY" run check fruit-shop && sed '/^SHOP_CITY/d' "$e" > "$H/new" && mv "$H/new" "$e" && has "FAILED  SHOP_CITY has no value (the city)" run check fruit-shop &&
    echo '- SECRET' >> "$e" && has "env.yaml: line 2: lists" run check fruit-shop && no has SECRET run check fruit-shop; }
  mkdir -p "$H/projects/fruit-shop"; cp "$x/box.json" "$H/projects/fruit-shop"; printf '%s\n' 'SHOP_PASSWORD: SECRET-123' 'SHOP_CITY: x' > "$H/projects/fruit-shop/env.yaml"; for i in port key limits claude codex opencode scripts; do echo 18101 > "$H/projects/fruit-shop/$i"; done
  ok "check: a value that is gone from env.yaml, and a mistake in it" later
}
values() {
  shop values
  bad() { yaml "line 2: a line must not begin" 'A: SECRET\n  B: SECRET\n' && yaml "line 3: lists" '# c\n\n- SECRET\n' && yaml "line 1: lists and nested" 'A: [SECRET]' && yaml "line 1: lists and nested" 'A: {b: SECRET}' && yaml "line 1: values of several" 'A: |\n SECRET\n'; }
  bad2() { yaml "line 1: text after" 'A: "SECRET' && yaml "line 1: after the colon" 'A:SECRET' && yaml "line 1: this must look" 'SECRET' && yaml "line 2: A is there twice" 'A: SECRET\nA: SECRET' && yaml "line 1: PATH belongs" 'PATH: SECRET' && yaml "line 1: a value with a colon" 'A: SECRET: SECRET' && yaml "line 1: this is not UTF-8" 'A: SECRET\377'; }
  ok "import: lists, nested values and values of several lines in env.yaml are refused, with the line and without the value" bad
  ok "import: so are other mistakes in it" bad2
  as_written() { diff <(printf '\357\273\277# c\r\n\r\nA: 1 2 # c\r\nB: "x\\"y\\n#z" # c\nC: '"'it''s: #1'"'\nD:\nE: a#b\nF: ""\nH: 上海' | jq -L rootfs/opt/box -Rnc 'include "env"; env_values') - <<< '{"A":"1 2","B":"x\"y\n#z","C":"it'"'"'s: #1","E":"a#b","F":"","H":"上海"}'; }
  ok "import: comments, quotes, empty lines and those of Windows are understood" as_written
}
mistakes() {
  shop mistakes
  format() { wrong "knows only format 1" edit .format=2 && wrong "knows only format 1" edit 'del(.format)' && wrong "not a JSON object" cp README.md "$x/box.json" && wrong "no box.json" rm "$x/box.json"; }; ok "import: another format is refused, and says so" format
  lists() { wrong "name is made of" edit '.name="X"' && wrong "bots must list" edit '.bots=[]' && wrong "bots must list" edit '.bots=["../x"]' && wrong "code must list" edit '.code=["a/b"]' && wrong "ports must be" edit '.ports=[80]' && wrong "needs must be" edit '.needs[1].default=5' && wrong "PATH belongs" edit '.needs[0].name="PATH"'; }
  ok "import: wrong names and values in box.json" lists
  headers() { local f=bots/fruit/.orca/bot-tools.json; package; mkdir "$x/bots/fruit/.orca"; echo '{"servers":[{"name":"shop","command":"x","args":[]},{"name":"plain","url":"https://h/mcp","headers":{}},{"name":"maps","url":"https://h/SECRET","headers":{"X":"SECRET"}},{"name":"mail","url":"https://h/mcp","headers":{"Y":"$SECRET"}}]}' > "$x/$f"
    refused "bot fruit: these tools in $f have headers: \"maps\", \"mail\". Orca" "$x" --env "$H/env.yaml" && refused "SHOP_PASSWORD has no value" "$x" && refused "\"mail\". Orca" "$x" && edit '.servers |= map(select(.headers.X or .headers.Y | not))' $f && refused "SHOP_PASSWORD has no value" "$x" && no has "have headers" run import "$x" &&
    echo '{"servers":"SECRET"}' > "$x/$f" && refused "$f is not JSON with a list of servers" "$x" --env "$H/env.yaml"; }
  ok "import: tools with headers are named, with the bot and together with what else is missing, before anything is created" headers
  folders() { wrong "bot nope is in box.json" edit '.bots+=["nope"]' && wrong "code/nope is in box.json" edit '.code+=["nope"]' && wrong "bots/fruit is in the package, but" edit '.bots=["waiter"]'; }; ok "import: box.json and the folders do not agree" folders
  templates() { local f=bots/fruit/template.json; wrong "agent is claude" edit '.agent="gemini"' $f && wrong "two bots have the name" edit '.name="Waiter"' $f && wrong "one line" edit '.name="a\nb"' $f && wrong "must begin with FROM botbox" cp Dockerfile "$x/Dockerfile"; }; ok "import: mistakes in a bot and in the Dockerfile" templates
}
outside() {
  shop outside; mkdir "$H/out"; local e="in the package is a link"
  links() { wrong "code/shop-api/l $e" ln -s /etc/passwd "$x/code/shop-api/l" && wrong "code/l $e" ln -s ../.. "$x/code/l" && wrong "code/l $e" ln -s nowhere "$x/code/l" && wrong "code/l $e" ln -s ../bots "$x/code/l" && wrong "init.sh $e" ln -sf /etc/passwd "$x/init.sh"; }
  ok "import: a link that leads out of the package, or nowhere" links
  # Archives that no tar makes by itself: evil <name> <0 file, 2 link> <where the link leads> ...
  evil() { perl -e 'my ($out, @e) = @ARGV; open F, "|-", "gzip > \"$out\"" or die; while (my ($n, $t, $l) = splice @e, 0, 3) { my $b = $t ? "" : "owned"; my $h = pack("a100 a8 a8 a8 a12 a12 A8 a1 a100 a6 a2 a247", $n, "0000644", "0001750", "0001750", sprintf("%011o", length $b), "00000000000", "", $t, $l, "ustar", "00", "");
      substr($h, 148, 8) = sprintf("%06o\0 ", unpack("%32C*", $h)); print F $h, $b ? $b . "\0" x (512 - length $b) : ""; } print F "\0" x 1024' "$H/evil.box" "$@"; refused "lead" "$H/evil.box"; }
  writes() { evil ../owned 0 "" && evil "$H/out/owned" 0 "" && evil l 2 "$H/out" l/owned 0 "" && evil a 2 .. a/owned 0 "" && [ -z "$(ls "$H/out")" ] && [ ! -e "$H/owned" ]; }
  ok "import: an archive cannot write outside of its folder" writes
}
addresses() {      # git takes a repository of this computer for that of GitHub, and a stand-in for curl gives files; both say what they were asked
  shop addresses; edit '.needs[0].default = "x"'; local g=$H/git a b c d
  export GIT_CONFIG_GLOBAL=$H/gitconfig GIT_CONFIG_NOSYSTEM=1; git config --file "$GIT_CONFIG_GLOBAL" "url.file://$H/.insteadOf" https://github.com/; git config --file "$GIT_CONFIG_GLOBAL" --add "url.file://$H/.insteadOf" https://me:TOPKEY@github.com/
  commit() { git -C "$g" add -A && git -C "$g" -c user.name=t -c user.email=t@t commit -qm x && git -C "$g" rev-parse HEAD; }
  mkdir "$H/me"; git init -q -b main "$g"; cp -R "$x/." "$g"; a=$(commit); git -C "$g" tag v1; mkdir "$g/packs"; git -C "$g" rm -rqf bots box.json init.sh; cp -R "$x" "$g/packs/水果"; ln -s /etc "$g/packs/out"; b=$(commit)
  git -C "$g" checkout -q -b feature/new; echo >> "$g/packs/水果/box.json"; c=$(commit); git -C "$g" checkout -q main; git clone -q --bare "$g" "$H/me/shop"; cp -R "$H/me/shop" "$H/me/shop.git"
  gets() {   # gets <commit> <address> [what it prints]: is imported from that commit, as far as the stand-in for docker goes, and the project remembers it
    local o s=$H/projects/fruit-shop/source; rm -rf "$H"/projects/*; : > "$H/log"; o=$(run import "$2" 2>&1); [[ "$o" == *"fetching ${3:-$2}"*"got commit $1"* && "$o" != *TOPKEY* ]] && grep -qx "commit $1" "$s" && grep -qxF "${3:-$2}" "$s" || { echo "$2: $o"; cat "$s"; return 1; }; }
  shapes() { gets "$a" github:me/shop@v1 && gets "$a" "github:me/shop@$a" && gets "$b" github:me/shop/packs/水果 && gets "$c" github:me/shop/packs/水果@feature/new && gets "$a" https://github.com/me/shop/tree/v1 && gets "$a" https://github.com/me/shop.git/tree/v1/; }
  ok "import: a repository of GitHub, by tag, commit and branch, and a folder in it" shapes
  shapes2() { gets "$c" https://github.com/me/shop/tree/feature/new/packs/%E6%B0%B4%E6%9E%9C && gets "$b" "https://me:TOPKEY@github.com/me/shop/tree/main/packs/水果?tab=TOPKEY" https://github.com/me/shop/tree/main/packs/水果; }
  ok "import: an address as the browser shows it, also with a / in the branch; a login in it is not printed" shapes2
  rm -rf "$H"/projects/*; : > "$H/log"; not() { refused "https://github.com/me/shop has no box.json" https://github.com/me/shop && refused "there is no folder nope in" github:me/shop/nope && refused "there is no folder packs/out in" github:me/shop/packs/out && refused "leads out of the repository" github:me/shop/../x && refused "cannot be fetched" github:me/shop@nope &&
    refused "cannot be fetched" https://me:SECRET@github.com/me/gone && refused "no address of a package" https://example.com/x && refused "only addresses with https://" http://example.com/x.box && refused "only addresses with https://" file:///x.box && refused "must look like" github:me; }
  ok "import: what is no package, not there or no https is refused" not
  cat > "$B/curl" <<'C'
#!/bin/bash
H=$(dirname "$(dirname "$0")"); [[ "$*" != *http://127.* ]] || exit 0; [[ "$*" == *"--proto =https --proto-redir =https"* ]] || exit 9
while [ $# -gt 1 ]; do [ "$1" != -o ] || o=$2; shift; done; case "$1" in */page.box) echo '<!DOCTYPE html><p>Sign in' > "$o" ;; */fruit.box*) cp "$H/fruit.box" "$o" ;; *) echo "curl: (22) The requested URL returned error: 404 for $1" >&2; exit 22 ;; esac
C
  COPYFILE_DISABLE=1 tar -czf "$H/fruit.box" -C "$x" .
  downloads() { refused "is a web page, not a package" https://example.com/page.box && refused "from https://example.com/gone.box failed: curl: (22)" "https://u:SECRET@example.com/gone.box?key=SECRET" || return 1
    local o; o=$(run import "https://u:SECRET@example.com/fruit.box?key=SECRET" 2>&1); [[ "$o" == *"downloading https://example.com/fruit.box"* && "$o" != *SECRET* ]] && grep -x https://example.com/fruit.box "$H/projects/fruit-shop/source" || { echo "$o"; return 1; }; }
  ok "import: a file from an address; a web page and a wrong address are refused, and no key is printed" downloads
  edit 'del(.needs[0].default)'; COPYFILE_DISABLE=1 tar -czf "$H/fruit.box" -C "$x" .; rm -rf "$H"/projects/*; : > "$H/log"; ok "import: from far away the example for env.yaml is shown when a value is missing" eval 'refused "SHOP_PASSWORD has no value" https://example.com/fruit.box && refused "# The city; without it, Shanghai" https://example.com/fruit.box'
}
