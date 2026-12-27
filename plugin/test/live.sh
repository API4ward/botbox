#!/bin/bash
# Fills an empty botbox project with the made-up bots and code of fixture.ts, for trying the plugin in a real Orca.
# Run it in the project as dev, in the folder of the plugin: bash test/live.sh
set -euo pipefail; [ "$HOME" = /home/dev ] && [ ! -e ~/code ] || { echo "only for an empty botbox project" >&2; exit 1; }
node --experimental-strip-types --input-type=module -e 'const f = await import(process.cwd() + "/test/fixture.ts"); f.makeHome("/home/dev"); f.addLargeFolder("/home/dev", 20000)' 2>/dev/null
mkdir -p ~/.box/bots; cd ~/.orca/bots; mv fruit stock poet old ~/.box/bots/; rm -r ~/.box/bots/old; cd ~/.box/bots
echo '{"name":"水果店员","agent":"opencode","model":"claude-haiku-5-5"}' > fruit/template.json; echo '{"name":"仓库管理员","agent":"claude"}' > stock/template.json; echo '{"name":"Poet","agent":"opencode"}' > poet/template.json
for b in fruit stock poet; do
  mkdir -p ~/keep/$b; mv $b/MEMORY.md $b/memory ~/keep/$b/; rm -r $b/bot.json $b/AGENTS.md $b/CLAUDE.md $b/.agents $b/.claude
  /opt/box/bots.js add $b; d=$(orca-ide bot list --json | jq -r --arg n "$(jq -r .name $b/template.json)" '.result.bots[] | select(.name == $n).id'); d=$(grep -l "$d" ~/.orca/bots/*/bot.json); d=${d%/bot.json}
  sed -i "s|/.orca/bots/$b/|/.orca/bots/${d##*/}/|g" $d/SOUL.md; cp -r ~/keep/$b/. $d/
done
rm -r ~/keep ~/.box; ls -a ~/.orca/bots/*
