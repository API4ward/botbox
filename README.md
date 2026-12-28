# botbox

English | [简体中文](README.zh-CN.md) · [Quick start](#quick-start) · [Documentation](#documentation)

**botbox gives you agents as a service on your own computer or server: develop bots in Orca, deploy them to Docker, and they keep running there.**

- **Everything in one Docker runtime:** bots, code, environment and a list of the values to fill in travel in one file. The import says everything that is missing before it creates anything.
- **Flexible control of AI accounts and usage:** sign in once for each account, change a project's account with one command, see what is left and what each project used, and set a monthly limit.

<picture>
  <source media="(max-width: 600px)" srcset="docs/assets/botbox-narrow.svg">
  <img src="docs/assets/botbox.svg" width="100%" alt="Left: develop in Orca, then deploy. shop.box with bots, code, environment and needs goes into Docker with ./box import, and backup.tgz moves a whole project. Middle: agents as a service in your Docker, here two isolated projects, each with Orca, its bots, code, tools and services; shop uses claude B, blog uses codex A. A login proxy adds the login, counts usage and checks limits. Right: your AI accounts claude A, claude B, codex A and opencode A; sign in once, use in every project.">
</picture>

botbox is currently built on [Orca](https://github.com/stablyai/orca): you develop the bots there, and every project runs its own Orca.

## What you get after deploying

- **It keeps running.** After a crash the project starts again by itself, and after a restart of the computer as soon as Docker is back. On a Mac or Windows you [log in first](docs/usage.md#platforms). What you stop with `./box stop` stays stopped.
- **Its services start with it.** `start.sh` in the package runs at every start, for example for a price service or a web page.
- **You talk to the bots in the browser** or in the Orca desktop app. `./box link shop` prints a link. It opens this project's Orca and shows everything in it; each link works once.
- **Your own page or program can stand in front.** There is no ready-made HTTP API for asking a bot. Code in the project has to do that, with Orca's command line; `./box port shop 8900` then opens its port on this computer.
- **You can see how it is doing:** `./box ls` shows the state, `./box check shop` tests an imported project, and `./box usage` shows what it used.

**What botbox takes care of** is the environment that the bots run in: the containers, AI accounts, usage and limits, backups, and the entry to each project's Orca. It is not a cloud service. The bots run on your computer with your accounts, and only while it is on.

## Several AI accounts, managed in one place

**The trouble.** You have more than one plan for Claude, Codex or OpenCode. When one is used up, you sign out, sign in with another, and later do it all again. You cannot tell which project used how much. And one busy project can use up the quota that all the others need.

**With botbox** you sign in once for each account, and then only say which project uses which:

| You want to | Command | What happens |
|---|---|---|
| add an account | `./box login claude B` | all projects on this computer can use it |
| change the account of a project | `./box use shop claude B` | it counts from the next request, without a restart |
| see what is left | `./box accounts` | for each account: how much of the quota is used, when it resets, and which projects use it |
| see who used what | `./box usage`<br>`./box usage shop` | tokens, cost and traffic today, in 7 days and this month; for one project, by account and model |
| keep a project from using too much | `./box limit shop cost 100` | at 100 dollars in a month its AI requests are refused, and the other projects go on |

- **You** decide when to change; botbox does not change accounts by itself.
- A restart is needed in two cases, and `box` says so: a tool gets its first login, or OpenCode changes between Zen and Go. After the second one, also choose the models of the bots again.
- Cost is calculated from public API prices. With a subscription it shows what the same work would cost there, not your bill.
- The quota is shown for Claude, Codex and OpenCode Go, as last reported by the service. OpenCode Zen is prepaid, and its balance is only on its web page.
- Limits are for a project, not for an account. New projects start with 200 dollars a month. The last request can go a little over.
- The real login never enters a project. A proxy outside adds it to each request.

More: [logins](docs/usage.md#logins), [usage and limits](docs/usage.md#usage-and-limits).

## Bots that also run on the next computer

**The trouble.** You designed a workflow in Orca, and several bots share the work. Now it should run on another computer, or a colleague wants it. Sending the `SOUL.md` files is not enough: the code that a bot calls is not there, then a program, then an environment variable, then a login, then the other bot that it asks. You find out one error at a time.

**With botbox** a workflow travels with the four things it depends on:

| It depends on | How botbox handles it |
|---|---|
| **subscriptions** | A package contains no logins. Everyone signs in with their own account, and pays with it |
| **code** | It is in the package. `init.sh` prepares it, `start.sh` starts its services with the project, `check.sh` tests them |
| **environment** | Every project has Ubuntu, Orca, Claude Code, Codex and OpenCode. The package's `Dockerfile` adds other programs. Passwords and other variables are only named, and the new owner fills them in |
| **other bots** | The package lists the whole team, and the import makes and checks each bot |

**Pack it.** With the [export plugin](plugin/README.md) in Orca, choose the bots. It finds their code, points out a bot that you forgot, and writes the `.box` file. The bots' memory stays with you, and you decide about files that seem to hold a key.

**Run it.** On the other computer:

```
./box import shop.box --env env.yaml
./box check shop
```

Before it creates anything, the import lists all missing values and logins, and says if the name is taken. Then it makes the project and checks the bots, scripts and services. `check` does that again at any time. Import the same package under other names, as in `./box import shop.box shop2 --env env.yaml`, and each copy is a project of its own, with its own link and limits.

**Move or save a whole project**, with its conversations and memory:

```
./box backup shop
./box add shop <file>.tgz
```

AI logins are not in a backup, but the project's own passwords are, so keep it to yourself. If the new computer has another kind of processor, [some programs must be installed again](docs/usage.md#moving-to-another-computer).

**Projects stay apart.** Each has its own container, files, and limits for memory, CPU and disk. It cannot reach the other projects or the rest of your computer, apart from [the known gaps](docs/security.md). Bots inside one project work together.

## Quick start

You need Docker 26 or newer, and an account for Claude, Codex or OpenCode; the example uses OpenCode (Zen or Go). In a terminal, in the botbox folder:

```
./box login opencode A
echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
./box import examples/fruit-shop --env env.yaml
```

The first run also builds the image. It takes a few minutes and about 5 GB of disk. If a program is missing, `./box` says so at once and prints how to install it.

The example is a small shop: one bot talks to visitors, one knows the prices, and a price service comes with them. At the end you see this, and a link that opens the project in your browser:

```
ok      values: SHOP_PASSWORD, SHOP_CITY
ok      bot waiter, model: opencode/claude-haiku-5-5
ok      bot Fruit seller, model: opencode/claude-haiku-5-5
ok      init.sh
ok      start.sh
ok      check.sh
fruit-shop is ready to use: everything was checked
```

How it is made and how it works, with an animation: [fruit-shop, explained](examples/fruit-shop/README.md).

A second example is [gold analysis and demo trading with MT5](examples/gold-mt5/README.md): one bot analyses the gold price, the other trades on a demo account of MetaTrader 5. It needs an Intel or AMD processor.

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

Run `./box` alone for the full list.

To make a package, put its files in a folder and run `tar -czf fruit-shop.box -C fruit-shop .`; see the [package format](docs/format.md). The Dockerfile and scripts in a package run on your computer, so **import only from people you trust**.

## Documentation

- [Using botbox](docs/usage.md): logins, limits, disks, ports, moving to another computer, notes for each platform
- [Package format](docs/format.md): what goes into a `.box`, and how to import from an address
- [What is protected and what is not](docs/security.md): the borders of a project, and their gaps
- [Design](docs/design.md): how it works, and why
- [AGENTS.md](AGENTS.md): installation steps for AI agents

## License

botbox is under the [MIT License](LICENSE). Building the image downloads Orca, Claude Code, Codex, OpenCode, Chromium and other programs; each has its own license.
