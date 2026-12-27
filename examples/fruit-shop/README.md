# fruit-shop: the example, explained

English | [简体中文](../fruit-shop.zh-CN/README.md)

A small fruit shop. `waiter` talks to visitors, `fruit` knows the prices, and a small service keeps them. This page follows the example from the first bot to an answer.

![The five acts: create the bots, pack them, import them, run them, and the way of one message](../../docs/assets/fruit-shop/story.gif)

The same as a [still picture](../../docs/assets/fruit-shop/overview.png). The bots answer in the visitor's language. `fruit` is the name of the folder; in Orca the bot is called Fruit seller. [`examples/fruit-shop.zh-CN`](../fruit-shop.zh-CN/README.md) is the same example in Chinese. It has another name, so both can be imported.

[Create](#1-create) · [Pack](#2-pack) · [Import](#3-import) · [Run](#4-run) · [Message](#5-the-way-of-a-message) · [Make it yours](#make-it-yours)

## 1. Create

You design the team in Orca. A new bot needs a name, an agent (claude, codex or opencode) and a model. What it does is in its own folder, `~/.orca/bots/<folder>/`:

| Part | Its job | Where |
|---|---|---|
| `waiter` | Understands what visitors want, asks the other bots, writes the answer. It can do nothing else | a template that comes with botbox |
| `fruit` | Looks up prices; changes one if the owner asks | `SOUL.md`: who it is and what it does. `skills/prices/SKILL.md`: how to change a price |
| price service | Lists and changes prices on port 8900 in the project. A change needs a password | an ordinary folder with code, `shop-api` |

- `waiter` sees the other bots with one line about each. For `fruit` that is the first line of its `SOUL.md` after the title, so say there what the bot is for.
- `waiter` has only two tools, `list_bots` and `ask_bot`. They are part of botbox, so in an Orca without botbox you design your own bot for visitors, or you only name `waiter` in the package.

## 2. Pack

A package is a folder with these files, or a `.box` file made from it, which is a tar.gz:

```
box.json               name, bots, code, ports, needs
Dockerfile             system software: sqlite3
init.sh                once: makes shop.db from prices.csv
start.sh               at every start: runs the price service
check.sh               does the service answer?
env.example.yaml       what the other person fills in
bots/fruit/            template.json, SOUL.md, skills/
code/shop-api/         server.py, prices.csv
```

There is no `bots/waiter/`. `box.json` names `waiter`, and the template of botbox is used.

`needs` in `box.json` lists what only the other person knows. `SHOP_PASSWORD` has no default, so they must fill it in. `SHOP_CITY` has one and can be left out. Never put a login or a password into a package.

**By hand:**

1. Copy `SOUL.md`, `skills/` and what else you made for the bot from its folder to `bots/fruit/`, without keys. Leave out `MEMORY.md`, `memory/`, `bot.json`, `AGENTS.md`, `CLAUDE.md`, `.agents/` and `.claude/`: they are the bot's private notes and Orca's own files. Paths to the code become `~/project/shop-api`.
2. Write `bots/fruit/template.json` with the name, agent and model.
3. Copy the code to `code/shop-api/`, without `.git`, `.env`, key files, `.venv`, `node_modules` or `shop.db`, which `init.sh` makes.
4. Write `box.json`, the Dockerfile and the scripts. The ones here are short; start from them.
5. Pack the folder. In the botbox folder:

```
tar -czf fruit-shop.box -C examples/fruit-shop .
```

**With the export plugin:** the [Orca plugin](../../plugin/README.md) does steps 1 to 3 and 5, and writes `box.json`. For this shop:

1. Before you start, put a file `.env.example` with the lines `SHOP_PASSWORD=` and `SHOP_CITY=` into the folder of the code. The plugin takes the names in `needs` from there, from `.env` and from the settings of the tools. It does not read them out of `server.py`. Name `shop.db` in a `.gitignore` there, or your prices go along until `init.sh` makes the file anew.
2. Choose the bot Fruit seller. If your Orca has `waiter` too, as in a botbox project, choose it as well; it then goes along in `bots/waiter/`. The folders are called as in your Orca, for example `bots/fruit-seller/`. Otherwise the other person adds it after the import: `./box bot fruit-shop waiter`.
3. Add the folder `shop-api`. The plugin finds by itself only folders that the bot's files or Orca name, and `SOUL.md` names just the address of the service.
4. Review: set the name to `fruit-shop`, give `SHOP_CITY` the default `Shanghai`, and enter the start command `python3 server.py` and the port 8900. Put the lines of [`init.sh`](init.sh) and the [Dockerfile](Dockerfile) here into those two fields. Then export.

The other person fills in `SHOP_PASSWORD`; its value and `.env` stay with you. The plugin writes no `check.sh`, so the import checks the values, the bots and the other scripts, but not that the service answers. If you want that, unpack the file, add `check.sh`, and pack it again as in step 5 above.

All files and fields are in the [package format](../../docs/format.md).

## 3. Import

The other person needs [botbox](../../README.md#quick-start) and an OpenCode login (`./box login opencode A`), because `waiter` and `fruit` both use OpenCode. Other packages can have bots with Claude or Codex.

**First it checks, and changes nothing.** The import looks at the package, the values, the logins and the project's name. All that is missing comes in one list. Without a password:

```
$ ./box import fruit-shop.box
box: fruit-shop cannot be created yet, and nothing was changed. First:
  - SHOP_PASSWORD has no value (the password for changing prices; make one up); write a line  SHOP_PASSWORD: value  into a file like env.yaml, and add: --env env.yaml

From the author of the package, to copy into env.yaml and fill in:
...
```

After that comes the package's `env.example.yaml`, left out here. The text in brackets is `for` in `box.json`.

**Then it creates the project:**

```
$ echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
$ ./box import fruit-shop.box --env env.yaml
copying the files, Ctrl-C cancels
building the image of fruit-shop, which can take some minutes
making the bots, and running the scripts of the package, which can take some minutes
ok      values: SHOP_PASSWORD, SHOP_CITY
ok      bot waiter, model: opencode/claude-haiku-5-5
ok      bot Fruit seller, model: opencode/claude-haiku-5-5
ok      init.sh
ok      start.sh
ok      check.sh
fruit-shop is ready to use: everything was checked
...
```

The links and a word about the port at the end, and what the first build of botbox itself prints, are left out. In this order it:

1. copies `code/shop-api` to `~/project/shop-api` in the project, and the rest of the package to `~/.box`;
2. builds the project's image from the Dockerfile;
3. starts the container with Orca;
4. makes the two bots, with their model and files;
5. runs `init.sh`, then lets `start.sh` start the service, then runs `check.sh`;
6. prints a link that opens the project's Orca. It works once and is as good as a password.

If something in step 4 or 5 fails, the project stays and the line says `FAILED`. Correct it and run `./box check fruit-shop`.

## 4. Run

**In the container** `botbox-fruit-shop` are Orca, both bots, the price service, and the code in `~/project`. They share files and reach each other at 127.0.0.1. The price service can be reached only in there, so several copies of the shop can run side by side. To open it on this computer too, run `./box port fruit-shop 8900`.

**Who starts the price service?** `start.sh`, at every start of the project, but only after `init.sh` has succeeded once. No bot has to do it. When the project stops, the service gets a stop signal. Changed prices stay, because `shop.db` is on the project's disk.

**Where the values are.** `SHOP_PASSWORD` is an environment variable for the service, the scripts and the bots' terminals. So `fruit` can read it; `waiter` has no tool to do so.

**Where the login is.** It is in `accounts/` on the computer, outside the project. For a request to the model:

1. OpenCode in the container sends it to `http://proxy:8080/opencode`, with a key that only identifies this project.
2. The proxy is a container of its own, `botbox-proxy`. It takes that key off, puts the real login on, and sends the request to OpenCode.
3. The answer comes back the same way, and the proxy counts tokens and cost.

The real login never enters the project, and the package cannot take it along. More in [Design](../../docs/design.md#login-proxy).

## 5. The way of a message

Open the link, open a chat with `waiter`, and ask "How much is a watermelon?". In this example you play the visitor. A page for real customers is not part of it.

| | From → to | How | What is in it |
|---|---|---|---|
| 1 | visitor → `waiter` | a message in Orca's chat | How much is a watermelon? |
| 2 | `waiter` → `fruit` | The tool `list_bots` tells who there is. The tool `ask_bot` sends the question with `orca-ide orchestration send`, and Orca opens a new chat with `fruit` | `[Passed on from a visitor who is not your owner.]` and the question |
| 3 | `fruit` → price service | `fruit` runs `curl` in its terminal, as its `SOUL.md` says | `GET http://127.0.0.1:8900/prices` |
| 4 | price service → `fruit` | the HTTP answer, from `shop.db` | `{"city": "Shanghai", "unit": "yuan per kg", "prices": {"apple": 6.5, "banana": 3.8, "watermelon": 2.2}}` |
| 5 | `fruit` → `waiter` | `orca-ide orchestration reply`, with the number of the question | 2.2 yuan per kg |
| 6 | `waiter` → visitor | the reply wakes `waiter` as a new message; it writes the answer into the first chat | Watermelon is 2.2 yuan per kg. |

- Between 2 and 5 `waiter` does not wait. Its turn ends, and the reply starts a new one.
- Each time a bot thinks, a request goes to the model through the login proxy. The price service never does.
- The line in brackets in step 2 tells `fruit` who is asking. Its `SOUL.md` says to change no price for a visitor. That is an instruction, not a lock: see [Bots that talk to strangers](../../docs/security.md#bots-that-talk-to-strangers).
- The wording is up to the model; yours can differ.

## Make it yours

Copy the folder `examples/fruit-shop`, then change the files in this order:

1. `box.json`: `name`, `bots`, `code`, `ports` and `needs`.
2. `bots/fruit/`: rename the folder; then `template.json` for name, agent and model, and `SOUL.md` for what the bot does.
3. `code/shop-api/`: your own service. If the port changes, change it in `box.json`, `check.sh`, `SOUL.md`, `SKILL.md` and `server.py`.
4. `init.sh`, `start.sh`, `check.sh`: prepare it, start it, and prove that it works.
5. `Dockerfile`: the system software it needs, or delete the file.
6. `env.example.yaml`: the same names as in `needs`.

Then import the folder itself, without packing it: `./box import my-shop --env env.yaml`. If something is missing or does not fit, the import says so before it creates anything.

## What was tried

The import, with and without the password, the service, a price change, a restart and `./box check` were run in Docker with another port and a made-up login. All six steps of the message were run too, but a script stood in for the model: it chose the tools and the words. No real model has answered in this example's tests. The export was run with the plugin in the Orca of a botbox project, with and without `waiter`, by calling the plugin directly and not by clicking in its panel; both packages were imported, and the service answered.

The pictures are drawn, not recorded. Their source is in [docs/assets/fruit-shop/src](../../docs/assets/fruit-shop/src); `node make.mjs` there makes them again.
