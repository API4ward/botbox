# Package format

English | [简体中文](format.zh-CN.md)

A `.box` file holds one or more bots, their code and what they need. `examples/fruit-shop` is a complete package that works, and `examples/fruit-shop.zh-CN` is the same in Chinese. The Dockerfile and scripts in a package run on your computer, so import only from people you trust.

## Importing

```
./box import fruit-shop.box --env env.yaml
./box import fruit-shop.box shop2 --env env.yaml
./box import examples/fruit-shop --env env.yaml
./box check fruit-shop
```

The project gets the name in the package, or the one you give. Under different names, the same package can be imported several times. An unpacked folder works too. `./box check` checks a project again and first finishes what the import could not.

1. Before anything is created, the import lists everything that is missing: values, logins, a name that is already taken, or [tools that cannot work in a project](#tools-with-headers). If a value is missing, it also shows the package's `env.example.yaml`.
2. It copies the code, builds the image, makes the bots, runs the scripts and prints one line for each check. The project is usable if the result is `is ready to use`. Limits are the same as with `./box add`.
3. If `init.sh` or `check.sh` fails, the project stays, you see the end of the output, and the exit code is not 0. Correct the problem and run `./box check`. It runs `init.sh` again only if it has never succeeded. Ctrl-C during an import leaves nothing behind.

### From an address

```
./box import https://example.com/fruit-shop.box
./box import https://github.com/me/shop
./box import https://github.com/me/shop/tree/v1/packs/fruit
./box import github:me/shop/packs/fruit@v1
```

- A file address must end with `.box`. A GitHub address is that of a repository, or of a folder in it as the browser shows it. After `@` comes a branch, a tag or a full commit ID; without it you get the default branch.
- Other git servers work if the address ends with `.git`. Only https is accepted. History and submodules are not fetched.
- Private repositories use the login that git already has on this computer. Without one the import fails; it does not stop to ask.
- The address and the commit are printed and kept in `projects/<name>/source`, without any login or key in the address. The project does not follow later changes in the repository.

## Files

```
box.json
Dockerfile
init.sh
start.sh
check.sh
env.example.yaml
bots/<folder>/
code/<name>/
```

| File | Purpose |
|---|---|
| `box.json` | Required. The list of contents, see below |
| `Dockerfile` | System software. Must begin with `FROM botbox` |
| `init.sh` | Runs at import until it has succeeded once: install dependencies, prepare data |
| `start.sh` | Runs at every start of the project, once `init.sh` has succeeded: start services |
| `check.sh` | Runs with every check; exit code 0 means that it works |
| `env.example.yaml` | For the importer to fill in; names and explanations only |
| `bots/<folder>/` | One folder for each bot |
| `code/<name>/` | Code; goes to `~/project/<name>` in the project |

The [Orca plugin](../plugin/README.md) makes a package from bots that you have in Orca. To pack a folder yourself:

```
tar -czf fruit-shop.box -C fruit-shop .
```

### box.json

```
{ "format": 1, "name": "fruit-shop", "description": "a small fruit shop: waiter talks to visitors, Fruit seller looks up and changes prices", "bots": ["waiter", "fruit"], "code": ["shop-api"], "ports": [8900],
  "needs": [ { "name": "SHOP_PASSWORD", "for": "the password for changing prices; make one up" }, { "name": "SHOP_CITY", "for": "the city", "default": "Shanghai" } ] }
```

- `format`, `name` and `bots` are required. `format` is 1.
- `bots` lists folders in `bots/`. If there is no such folder, the template with that name in botbox is used, for example `waiter`. The project gets only the bots listed here.
- `ports` says which ports the services use in the project. The import opens none of them on this computer; if you need that, run `./box port <name> <port>`.
- `needs` are the values to fill in. One with a `default` may be left out.

### Bots

```
{ "name": "Fruit seller", "for": "looks up fruit prices, and changes them when the owner says so", "agent": "opencode", "model": "claude-haiku-5-5" }
```

This is `template.json`, which every bot folder must have. `name` can be in any language; without it the folder name is used. `agent` is `claude`, `codex` or `opencode` (the default). Without `model`, or if the account does not offer it, the bot gets the agent's default model; `./box check` reports a model that is not offered. All other files, such as `SOUL.md` and `skills/`, go into the bot's own folder.

#### Tools with headers

A tool in `.orca/bot-tools.json` must not have `headers`: Orca wants to lock them with a keyring, which a project does not have, and then no chat of the bot starts. The import refuses such a package before anything is created, and `./box check` reports it in a project. Both name the bot and the tool, not the header.

The export plugin corrects this by itself. By hand, let a program add the header:

1. Copy `plugin/package/header-tool.js` to `code/header-tool/` in the package, and add `header-tool` to `code` in `box.json`.
2. Add the key to `needs`, here `MAPS_TOKEN`.
3. In `.orca/bot-tools.json`, replace `url` and `headers` of the tool with `command` and `args`. `$MAPS_TOKEN` is filled in when the tool starts:

```
{ "servers": [ { "name": "maps", "command": "node", "args": ["/home/dev/project/header-tool/header-tool.js", "https://maps.example.com/mcp", "Authorization: Bearer $MAPS_TOKEN"] } ] }
```

In a project that is already there, put the program into `~/project/header-tool/`, change the file that `./box check` names, and add the key to `env.yaml` as described [below](#values-envyaml).

### Scripts

- They run as the user `dev` in `~/project`. In the project they are in `~/.box/`, where you can edit them; the output is next to them in `.log` files.
- `init.sh` starts from the beginning after a failure, so it must cope with work half done.
- Programs started by `start.sh` get a stop signal when the project stops. A service may not be ready at once, so let `check.sh` wait a few seconds.

### Dockerfile

- It is kept with the project's settings and built again on the new image by `./box up` and `./box apt`.
- The build does not see the files of the package. `COPY --from=<image>` works, `COPY` of a package file does not. Code belongs in `code/`.
- `/home` is the project's own disk and hides what the Dockerfile puts there. `npm install -g` installs there by default, so add `--prefix /usr/local`.
- botbox decides how the container starts and as which user, whatever the Dockerfile says.

### Links

Symbolic links must not lead out of `bots/` or `code/`. So do not pack a `.venv`; create it in `init.sh`.

## Values: env.yaml

One `NAME: value` on each line. Empty lines and `#` comments are fine.

```
SHOP_PASSWORD: 'single quotes for special characters; two of them, '', mean one'
SHOP_CITY: Shanghai        # a space must follow the colon
```

- Every value is text, so `yes` and `007` stay as they are. In double quotes `\n` is a new line. Nested values, lists and values of several lines are refused, with the line number. Nothing after the colon means no value; write `""` for an empty one.
- The values are kept in `projects/<name>/env.yaml`, which only you can read. `box` never prints them. All programs in the project get them: Orca, the terminals and tools of the bots, and the scripts. So the AI in the project can see them too.
- Exception: codex does not pass them on to tools that you add to a codex bot later. Write the command of such a tool as `/opt/box/with-env <command>`. Tools that come with a package are set up this way already.
- To change a value, edit `projects/<name>/env.yaml`, then run `./box stop <name>` and `./box start <name>`. Names that are not in `needs` reach the project too; the import only mentions them.
