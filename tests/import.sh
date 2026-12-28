# Part of run.sh: "./box import" and "./box check", with the example packages, the English one on project i and the Chinese one on j. What it refuses is in packages.sh.
SECRET='pass"wort $HOME #1' PI=$((F + 4))
example() {   # example <folder> <port of this run> [.zh-CN]: a copy of examples/fruit-shop, or of the Chinese one, with this port, and bots with claude and codex, which start a tool of the package too
  local b; cp -R "examples/fruit-shop${3:-}" "$1"; sed -i.old "s/8900/$2/g" "$1"/{box.json,check.sh,code/shop-api/server.py}; find "$1" -name '*.old' -delete
  jq '.bots += ["claudia", "cody"]' "$1/box.json" > "$1/new"; mv "$1/new" "$1/box.json"; mkdir -p "$1"/bots/{claudia,cody,fruit}/.orca
  echo '{"name":"克劳迪娅","agent":"claude"}' > "$1/bots/claudia/template.json"; echo '{"agent":"codex"}' > "$1/bots/cody/template.json"; for b in claudia cody; do echo "# $b" > "$1/bots/$b/SOUL.md"; done
  for b in fruit claudia cody; do echo '{"servers":[{"name":"shop","command":"/home/dev/project/shop-api/tool.sh","args":["'$b'"]}]}' > "$1/bots/$b/.orca/bot-tools.json"; done
  printf '#!/bin/sh\nprintenv SHOP_PASSWORD > "/tmp/tool-$1"\n' > "$1/code/shop-api/tool.sh"; chmod 755 "$1/code/shop-api/tool.sh"; ln -s prices.csv "$1/code/shop-api/link.csv"; }
prices() { curl -sm5 --retry 20 --retry-delay 1 --retry-all-errors "http://127.0.0.1:$1/prices"; }
in_project() { dev "$1" "curl -sf --retry 20 --retry-delay 1 --retry-connrefused http://127.0.0.1:$PI/prices"; }      # as the bots of project $1 reach the service
quiet() { ! grep -n "$SECRET" "$@"; }      # no value of env.yaml in what box printed
import() {
  local x=$W/fruit; example "$x" $PI
  printf '# mine\nSHOP_PASSWORD: '"'%s'"'  # geheim\nEXTRA: more\n' "$SECRET" > "$W/env.yaml"; COPYFILE_DISABLE=1 tar -czf "$W/fruit-shop.box" -C "$x" .
  ok "import: from a file" eval './box import "$W/fruit-shop.box" i --env "$W/env.yaml" > "$W/import.1" 2>&1 || { cat "$W/import.1"; exit 1; }'
  ok "import: it says what it checked, that all is ready, and prints a link, but no value" eval 'for w in "project gets it too: EXTRA" "^ok +values: SHOP_PASSWORD, SHOP_CITY" "^ok +bot waiter, model: opencode/claude-haiku-5-5" "^ok +bot Fruit seller, model: opencode/" "^ok +bot 克劳迪娅" "^ok +bot cody" "^ok +init.sh" "^ok +start.sh" "^ok +check.sh" "^i is ready to use" "port $PI can be reached only inside the project.*: ./box port i $PI$" "web-index.html#"; do grep -E "$w" "$W/import.1" || { echo "$w"; cat "$W/import.1"; exit 1; }; done; quiet "$W/import.1"'
  ok "import: code, software of the Dockerfile and what init.sh made are there, and nothing runs as root" dev i 'cd ~/project/shop-api && sqlite3 shop.db "SELECT * FROM prices" | grep apple && test -L link.csv && test -z "$(find ~/project ~/.box ! -user dev)" && pgrep -u dev -f shop-api/server.p[y] && ! pgrep -u root -f server.p[y]'
  ok "import: the service answers in the project, with the default of a value; on this computer only after ./box port" eval 'in_project i | grep "Shanghai.*apple" && no curl -sm5 "http://127.0.0.1:$PI/prices" && ./box port i $PI && prices $PI | grep apple'
  ok "import: only the bots of the package, complete" dev i "$LIB"'orca-ide bot list --json | jq -re ".result.bots | length == 4" && f=$(bot "Fruit seller" | jq -r .folder) && cmp ~/.orca/bots/$f/SOUL.md ~/.box/bots/fruit/SOUL.md && test -f ~/.orca/bots/$f/skills/prices/SKILL.md && test ! -e ~/.orca/bots/$f/template.json'
  ok "import: a terminal, all bots and their tools have the values" values_there i
  ok "import: the values are for the owner only, and not in what Docker shows" eval '[ -z "$(find "$W/projects/i" -type f \( -perm -040 -o -perm -004 \))" ] && no grep -F "wort" <<< "$(docker inspect "$P-i"; docker logs "$P-i" 2>&1)"'
  failing & stopping; wait $!
}
values_there() {   # in a project: what a terminal, each bot and each of their tools gets
  docker exec -i -u dev "$P-$1" bash -s <<< "$LIB"'rm -f /tmp/tool-* /tmp/shell-*; orca terminal create --worktree path:/home/dev/project --command "printenv SHOP_PASSWORD > /tmp/shell-terminal" >/dev/null
    talk() { local c; c=$(rpc bots.session.start "{\"botId\":\"$(id "$1")\"}" | grep -oE "[0-9a-f-]{36}" | head -1); say "$c" "$2"; }
    talk "Fruit seller" "CALL[shell {\"command\":\"printenv SHOP_PASSWORD > /tmp/shell-fruit\",\"description\":\"x\"}]"; talk 克劳迪娅 "RUN[printenv SHOP_PASSWORD > /tmp/shell-claudia]"; talk cody "RUN[printenv SHOP_PASSWORD > /tmp/shell-cody]"
    for f in shell-terminal shell-fruit shell-claudia shell-cody tool-fruit tool-claudia tool-cody; do for i in $(seq 60); do [ ! -s /tmp/$f ] || break; sleep 0.5; done; [ "$(cat /tmp/$f)" = "$(sed -n "s/^SHOP_PASSWORD=//p" <(tr "\0" "\n" < /proc/$(pgrep -f server.p[y])/environ))" ] && [ -s /tmp/$f ] || { echo "$f has not"; bad=1; }; done; [ -z "${bad:-}" ]'; }
stopping() {
  ./box stop i; sed -i.old 's/^SHOP_CITY.*/SHOP_CITY: 北京/' "$W/projects/i/env.yaml"; rm "$W/projects/i/env.yaml.old"; ./box start i
  ok "import: after a restart start.sh runs again, and a changed value is there" eval 'prices $PI | grep 北京 && values_there i && ./box check i'
}
failing() {      # from a folder, with an init.sh that fails
  local i x=$W/broken; example "$x" $PI .zh-CN; printf 'echo "with $SHOP_PASSWORD"; echo once >> ~/runs; test -e ~/repaired\n' >> "$x/init.sh"
  ok "import: from a folder; after an init.sh that fails the project stays, with the end of the output and without a value" eval 'no ./box import "$x" --env "$W/env.yaml" j > "$W/import.2" 2>&1 && grep -E "FAILED +init.sh ended with exit code 1" "$W/import.2" && grep -F "with ***" "$W/import.2" && grep "NOT ready to use.*./box check j" "$W/import.2" && quiet "$W/import.2" && ./box ls | grep "^j .*running" && [ ! -e "$W/projects/j/unfinished" ]'
  dev j 'touch ~/repaired'; ok "import: check goes on once it is corrected, and the service works although project i has the same port open" eval 'has "j is ready to use" ./box check j && in_project j | grep "上海.*苹果" && dev j "[ \$(wc -l < ~/runs) = 2 ]"'
  ./box rm j >/dev/null 2>&1; rm "$W"/backups/j-*
  echo 'sleep 60' > "$x/init.sh"; : > "$W/import.4"
  # perl: a run started with & ignores Ctrl-C, see ctrl_c
  (RC=$W/import.rc terminal perl -e '$SIG{INT} = "DEFAULT"; exec @ARGV' ./box import "$x" j --env "$W/env.yaml") < <(for i in $(seq 600); do ! grep -q "making the bots" "$W/import.4" || break; sleep 0.2; done; sleep 4; printf '\003'; sleep 1) > "$W/import.4" 2>&1; ok "import: Ctrl-C while init.sh runs leaves nothing behind" eval 'grep "making the bots" "$W/import.4" && for i in $(seq 40); do ! gone j || break; sleep 0.5; done; gone j'
}
moved() {      # after ./box up with a newer image; needs project i
  ok "import: after ./box up with a newer image the software of the Dockerfile is there, and the port that was open still is" eval 'dev i "sqlite3 --version && test -e /etc/newer" && ./box check i && prices $PI | grep 北京'
  ok "import: restored from its backup, it works" eval './box rm i && ./box add j "$W"/backups/i-*.tgz && has "j is ready to use" ./box check j && dev j "curl -sf http://127.0.0.1:$PI/prices | grep 北京" && ./box port j $PI && prices $PI | grep apple'
  ./box rm j >/dev/null 2>&1; rm "$W"/backups/[ij]-*
}
