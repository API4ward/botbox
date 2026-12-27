# botbox

English | [简体中文](README.zh-CN.md) · [Quick start](#quick-start) · [Documentation](#documentation)

**botbox is a runtime for bot teams: share a workflow you designed in Orca, and run one that somebody shared with you.**

<picture>
  <source media="(max-width: 600px)" srcset="docs/assets/botbox-narrow.svg">
  <img src="docs/assets/botbox.svg" width="100%" alt="A workflow in Orca, done by several bots, is packed into one .box file with bots, code, environment and needs. On another person's computer, ./box import turns it into an isolated project with Orca, the same bots, code and services. It uses that person's own subscription through a login proxy outside the project, and opens in the browser.">
</picture>

A workflow here is work that a team of bots does together, each with its own part. botbox is currently built on [Orca](https://github.com/stablyai/orca).

To pack your own, use the [Orca plugin](plugin/README.md): choose the bots, and it finds their code and writes the `.box` file. Memory and keys stay on your computer.

## What it looks like

The package in `examples/fruit-shop` is a small shop: a bot for visitors, a bot that knows the prices, and the price service it asks. `examples/fruit-shop.zh-CN` is the same in Chinese. Output shortened.

```
$ echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
$ ./box import examples/fruit-shop --env env.yaml
building the image of fruit-shop, which can take some minutes
ok      values: SHOP_PASSWORD, SHOP_CITY
ok      bot waiter, model: opencode/claude-haiku-5-5
ok      bot Fruit seller, model: opencode/claude-haiku-5-5
ok      init.sh
ok      start.sh
ok      check.sh
fruit-shop is ready to use: everything was checked
Paste this link in Orca: Settings → Remote Orca Servers → Add Server.
orca://pair?code=...
Or open it in a browser:
http://127.0.0.1:18101/web-index.html#pairing=...
$ curl -s http://127.0.0.1:8900/prices
{"city": "Shanghai", "unit": "yuan per kg", "prices": {"apple": 6.5, "banana": 3.8, "watermelon": 2.2}}
```

Open the link and the two bots are there, in Orca, in your browser. How it works, step by step and as an animation: [fruit-shop, explained](examples/fruit-shop/README.md).

## Why botbox

You designed a workflow in Orca, and several bots share the work. How do you pass it on, and how does the other person get it running? Sending the `SOUL.md` files is not enough. Sharing a workflow gets stuck in four places: subscriptions, code, environment, and the other bots it depends on.

### Subscriptions: everyone uses their own

A bot runs on your login, and you cannot give that away. A package contains no logins. The other person signs in once on their own computer, and all their projects use that login through a proxy; the token itself never enters a project. They can switch accounts and cap the cost for each month.

```
./box login codex B
./box use fruit-shop codex B
./box limit fruit-shop cost 100
```

### Code: it comes with the bots

A bot that calls your price service is useless without it. The code travels in `code/`. `init.sh` prepares it once, `start.sh` starts its services with the project, and `check.sh` proves that they work.

```
fruit-shop/
  box.json
  Dockerfile
  init.sh  start.sh  check.sh
  bots/fruit/
  code/shop-api/
```

### Environment: the same on every computer

"Works on my machine" does not help the other person. Each project is an Ubuntu container with Orca, Claude Code, Codex and OpenCode installed, and the package's Dockerfile adds what else the team needs.

```
FROM botbox
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends sqlite3
```

### Other bots: the team stays together

`waiter` answers visitors by asking `fruit`; alone it knows nothing. A package lists all its bots, and the import creates and checks every one. What only the new owner knows, such as a password, is listed under `needs`; the bots can read these values.

```
{ "format": 1, "name": "fruit-shop", "bots": ["waiter", "fruit"], "code": ["shop-api"], "ports": [8900],
  "needs": [ { "name": "SHOP_PASSWORD", "for": "the password for changing prices; make one up" } ] }
```

### What is different

- You share a whole workflow with its team of bots, not a single bot.
- The import says what is missing before it creates anything, and checks afterwards that everything works.
- The workflow runs on the other person's computer, with their subscription, and the bots never see the real login. (With Orca's own **Who can ask**, other people's requests [run on your computer, with your access](https://www.onorca.dev/docs/bots).)
- Projects are isolated from each other; the bots inside one project work together.

## Quick start

You need Docker 26 or newer, and an account for Claude, Codex or OpenCode; the example uses OpenCode (Zen or Go). In a terminal, in the botbox folder:

```
./box login opencode A
echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
./box import examples/fruit-shop --env env.yaml
```

The first run also builds the image. It takes a few minutes and about 5 GB of disk. If a program is missing, `./box` says so at once and prints how to install it.

<details><summary>Mac (Apple silicon)</summary>

Install [Docker Desktop](https://docs.docker.com/desktop/setup/install/mac-install/) and open it. Before macOS 15, also run `brew install jq`.
</details>
<details><summary>Windows</summary>

Use Ubuntu in WSL2, with Docker installed inside Ubuntu, not Docker Desktop. `/etc/wsl.conf` needs `systemd=true` under `[boot]`. Keep the botbox folder in Ubuntu, not under `/mnt/c`. Run this, then close Ubuntu and open it again:

```
sudo apt update && sudo apt install docker.io docker-buildx jq
sudo usermod -aG docker $USER
```
</details>
<details><summary>Linux (not tested yet)</summary>

On Ubuntu 22.04, 24.04 or Debian 13, run this, then log out and in again. Users in the `docker` group can do whatever root can.

```
sudo apt update && sudo apt install docker.io docker-buildx jq curl git openssl bsdextrautils
sudo usermod -aG docker $USER
```
</details>

**Or let your agent install it.** Open Claude Code or Codex in the botbox folder and say: *"Install botbox on this computer and import the example package. Follow AGENTS.md."*

## Everyday commands

| Command | What it does |
|---|---|
| `./box add shop` | create an empty project; add a git address or a folder to copy that in |
| `./box import fruit-shop.box --env env.yaml` | create a project from a package: a file, a folder, an https address or GitHub |
| `./box ls` | list projects with their state, address, accounts, memory and disk |
| `./box link shop` | print a new link, for another browser or device |
| `./box stop shop`, `./box start shop` | stop and start |
| `./box backup shop` | save everything to `backups/`; restore with `./box add shop2 backups/<file>.tgz` |
| `./box rm shop` | back up, then delete |
| `./box up` | update: put the new botbox files over the old ones, keep `accounts/`, `projects/`, `backups/` and `usage/`, then run this |

Run `./box` alone for the full list. A link works like a password, so do not pass it on.

To make a package, put its files in a folder and run `tar -czf fruit-shop.box -C fruit-shop .`; see the [package format](docs/format.md). The Dockerfile and scripts in a package run on your computer, so **import only from people you trust**.

## Documentation

- [Using botbox](docs/usage.md): logins, limits, disks, ports, moving to another computer, notes for each platform
- [Package format](docs/format.md): what goes into a `.box`, and how to import from an address
- [What is protected and what is not](docs/security.md): the borders of a project, and their gaps
- [Design](docs/design.md): how it works, and why
- [AGENTS.md](AGENTS.md): installation steps for AI agents

## License

botbox is under the [MIT License](LICENSE). Building the image downloads Orca, Claude Code, Codex, OpenCode, Chromium and other programs; each has its own license.
