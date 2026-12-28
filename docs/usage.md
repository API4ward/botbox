# Using botbox

English | [简体中文](usage.zh-CN.md)

Run every command in the botbox folder. `./box` alone prints them all. On Windows, "this computer" means Ubuntu in WSL2.

- [Links](#links) · [Creating projects](#creating-projects) · [Inside a project](#inside-a-project) · [Logins](#logins) · [Usage and limits](#usage-and-limits) · [Disk limits](#disk-limits)
- [Ports](#ports) · [Project list for programs](#project-list-for-programs) · [Moving to another computer](#moving-to-another-computer) · [Platforms](#platforms) · [Settings](#settings)

## Links

- `add`, `import` and `link` print two links: `https://` or `http://` for a browser, `orca://` for the Orca desktop app. You need only one. Each link works once and is as good as a password. After that, the same browser opens the address in `./box ls`.
- A link opens the project's Orca, with everything in it.
- Without settings, links open on this computer only. For other devices you decide where projects listen and what links say, with two [settings](#settings):

| You want | How |
|---|---|
| nothing open, only now and then another device | Run `ssh -L 18101:127.0.0.1:18101 <this computer>` on the other device and open the `http://127.0.0.1:18101` link there. The port is in `./box ls` |
| the local network or a VPN | `export BOX_LISTEN=192.168.1.5`, an address of this computer, then `./box up`. Links are then `http://192.168.1.5:18101` |
| all networks of this computer | `export BOX_LISTEN=0.0.0.0` and `export BOX_URL=http://192.168.1.5`, then `./box up`. Without `BOX_URL` the links are for this computer |
| HTTPS, or a name, through a reverse proxy or tunnel of your own | `export BOX_URL=https://box.example.com`. Your proxy passes port 18101 there on to `http://127.0.0.1:18101`, and so on for each project. Or `export BOX_URL='https://{name}.example.com'`, with a name for each project instead of a port |

- `box` changes nothing in your network, firewall or proxy. The proxy must also pass on WebSockets.
- Orca also pairs and works over plain `http`, and encrypts its connection itself, but not the page that the browser loads. Browsers turn some things off on an `http` page that is not on this computer: the microphone, reading the clipboard with a button, and notifications. On a network that you do not trust, use HTTPS, a VPN or SSH.

## Creating projects

```
./box add shop
./box add shop https://github.com/me/shop.git
./box add shop ~/code/shop
./box import fruit-shop.box --env env.yaml
```

- A git address is downloaded with your own git login, which does not go into the project. A folder is copied, and the original stays as it is.
- When a folder is copied, logins in git settings and logs are removed, and so are rare git settings such as aliases. Files like `.env` and `.npmrc` are copied as they are; move them away first if you do not want that. If file names contain letters like é or ü, use the git address, or git may show those files as changed.
- Copied `node_modules` and `.venv` belong to the old computer. Install them again in the project.
- Ctrl-C cancels `add`, `backup` and `rm`, but `rm` no longer once it has printed "saved".
- A new project may use up to 8 GB of memory, 8 GB of swap, 2 CPUs and 30 GB of disk, and each month 200 dollars and 50 GB of traffic. These are limits, not reservations. For memory, CPUs and swap, edit `projects/<name>/limits` and run `./box up`, which restarts the project; for the rest use `./box limit`.
- `limits` holds memory, CPUs and swap, for example `8g 2 8g`. When the memory is full, the project moves on to swap on the disk and gets slower; only when that is full too are programs in it ended. `off` as the third value means no swap. An older project has two values and no swap; add the third to change that. All projects share the swap of the computer, and without any there the value does nothing.

## Inside a project

- The code is in `/home/dev/project`.
- To push to GitHub, run `gh auth login` in the project's Orca terminal. The login is only for this project. A GitHub token that can reach only this one repository is safer.
- `./box apt shop postgresql-client` installs Ubuntu packages and restarts the project. To remove one, delete it from `projects/<name>/apt` and run `./box up`.
- pnpm, Chinese and emoji fonts, and Chromium for Playwright 1.66.1 (also as `channel: "chrome"`) are installed, and `pdftotext`, `pdfinfo` and `pdftoppm` for PDF files. For another Playwright version, run `npx playwright install chromium`. Started directly, Chromium needs `--no-sandbox`.
- `./box allow shop 192.168.1.20:3306` lets the project reach one private address; add `off` to take that back.
- Orca plugins are managed with `orca plugin` in the project. Their background programs and hooks work; their panels are not shown. A plugin can do whatever the project's AI can, so load only those you trust.
- Every project made with `./box add` gets the bot `waiter` once there is an opencode login. It talks to visitors and asks the other bots. `./box bot shop` lists the templates, and `./box bot shop waiter` makes the bot in a running project. To let it ask only some bots, write their names into `~/.orca/bots/waiter/may-ask.txt`, one on each line.
- In the web page, a new bot uses claude, or else codex, even if only opencode has a login. Choose OpenCode once in each browser under Settings → Agents → Default agent, or for a single bot when you create it.
- Each open opencode chat takes about 270 MB, so about 25 fit into 8 GB. Orca ends chats that were idle for 30 minutes and continues them with the next message.

## Logins

```
./box login claude A
./box login codex A
./box login opencode A
./box use shop codex B
./box accounts
```

`A` is the name of an account; use `B` for a second one. New projects use `A` of every tool. In `./box ls`, `-` means that the project has no login for this tool. Run `login` again to renew a login. Logins and `./box use` take effect with the next request. Orca offers a tool only if it has a login, and learns of a new tool when the project restarts; `box` says so.

Run these commands in your own terminal. Do not send a token or key in a chat, and do not write it on the command line. A login that you do not finish changes nothing. The logins are in the accounts folder (`claude/A/oauth_token`, `codex/A/auth.json`, `opencode/A/auth.json`), readable only by you. Do not let an AI read them.

- **claude**: open the address it shows and paste the code from the web page. claude then shows a token (`sk-ant-oat...`). Copy it, paste it again and press Enter twice. You can use this login on several computers.
- **codex**: open the address it shows and enter the code. Log in separately on every computer, because a copied `auth.json` stops working when the other copy is renewed. botbox does not renew it; when `./box accounts` says that it ends soon or `EXPIRED`, log in again.
- **opencode**: works with OpenCode's own services, Zen (pay as you go) or Go (subscription). Type which one, then paste an API key from https://opencode.ai/console. Nothing is shown while you paste. After a change between Zen and Go, restart the project and choose the models of existing bots and chats again. Other providers are locked, because the proxy does not support them.

## Usage and limits

```
./box usage
./box usage shop
./box limit shop
./box limit shop cost 200
./box limit shop claude 20m
./box limit shop traffic 50g
./box limit shop traffic off
```

- All limits are for a calendar month. `cost` is in US dollars, for claude, codex and opencode together. `claude`, `codex` and `opencode` are in tokens, `traffic` in bytes. k, m and g mean thousand, million and billion. `off` removes a limit.
- Tokens are input that did not come from the cache, plus cache writes and output. Cache reads are shown in brackets and do not count. `cut off` counts answers that ended early; they used more than is shown.
- Traffic is what the project itself fetches from the internet and sends there, in both directions, and its conversations with the AI services. Not counted: the Orca page and ports of `./box port`, whoever opens them, private addresses opened with `./box allow`, and what stays inside the project.
- Versions before 28 December 2026 counted everything on the project's network connection, also the Orca page. The new way begins with the next `./box up`. Older numbers stay as they are, so the first month can show too much; if a project reaches its limit because of that, raise the limit for that month.
- Over a token or cost limit, the tool says so and the rest goes on. Limits are checked before each request, so the last one can go a little over. Over the traffic limit the project loses the internet and the addresses of `allow`, but Orca and the AI tools go on. A higher limit helps at once; a new month within a minute. Nothing restarts.
- Cost is calculated from public API prices. With a subscription (claude, codex, OpenCode Go) it is an equivalent, not a bill. Web searches of claude count; web searches and images of codex do not. opencode reports its own price; if an answer is cut off, `box` estimates it from the bytes.
- The prices are in `prices.json`, with source and date. Run `./box up` after a change; amounts already counted stay. A model without a price costs as much as the most expensive one of its provider, and `box` tells you to add it.
- In `./box accounts`, `5h 34% (04-28 09:59)` means that 34% of the 5-hour quota is used and that it resets at that time. OpenCode Zen is prepaid; its balance is only on its web page.
- The numbers are in `usage/`, which projects cannot see. They are not part of backups. Deleted projects stay listed as `(deleted)`.

## Disk limits

```
./box limit shop disk 50g
./box limit shop disk off
```

- `/home`, `/tmp` and `/var/tmp` of a project are on a virtual disk of its own. When it is full, programs in the project get `No space left on device`, and other projects do not notice. The rest of the system is read-only. `/tmp` is emptied at every start.
- `./box ls` shows use and size, and `FULL`. Orca may not start on a full disk; make the disk bigger and it recovers in a few seconds.
- A bigger disk takes effect at once. For a smaller one or `off`, the project stops and all files are copied, which needs room for both copies. If they do not fit, nothing changes.
- A restored backup gets a disk of the old size. If the files do not fit, choose the size: `BOX_DISK=100g ./box add shop2 backups/<file>.tgz`.
- Disks take only the space that is used, so together they can promise more than there is; `box` warns about that. If Docker's own disk is full, all projects fail.
- The files of all projects with a disk limit are in the Docker volume `botbox-disk`, and a container with the same name mounts them. Do not delete either. In an installation from before the name botbox, all these names begin with `projectbox`; an update leaves them as they are.

## Ports

```
./box port shop 8900
./box port shop
./box port shop 8900 off
```

- A service in a project can be reached only inside it, so several projects can use the same port. `ports` in a package opens nothing. Only `./box port` opens one.
- The service on port 8900 in the project is then at `127.0.0.1:8900` on this computer. With [`BOX_LISTEN`](#settings) it is at that address instead, and whoever reaches the address reaches the service, without a login unless it asks for one. Other projects cannot reach it.
- The service may listen on 127.0.0.1. Opening and closing restarts nothing. The setting stays until `off` or `./box rm`.
- It is plain TCP, so a service sees the host name that was typed. No HTTPS is added, and `BOX_URL` does not count here.
- The number is the same on both sides, from 1024 up. Ports in use and 18101 to 18200 (for Orca) are refused.
- A project restored from a backup has no open ports. This traffic does not count towards the project's limit.

## Project list for programs

`./box ls --json` prints one JSON object. Fields may be added later.

```
{"projects":[{"name":"shop","state":"running","address":"127.0.0.1","port":18101,"url":"http://127.0.0.1:18101","blocked":[]}]}
```

- `state` is `running` (Orca answers), `starting` (the container runs, Orca does not answer yet), `stopped` (by you), `exited` (stopped by accident or missing; `./box up` repairs it) or `unfinished` (being created, or broken off). During a backup, an upgrade or a change of the disk, `exited` can appear for a moment.
- `address` and `port` are how this computer reaches the project. `url` is the address in links, without the pairing code. A program that runs this needs the same `BOX_URL` as you, or it gets the address without it.
- `blocked` lists the limits that are used up this month and hold the project back now, with the names of `./box limit`: `claude`, `codex`, `opencode`, `traffic`, `cost`. For example `["cost"]`, or `[]` for none.
- Without projects the list is empty. If Docker does not answer, the exit code is not 0 and standard output is empty.
- It is fast enough to run every few seconds and waits for no other command. It contains no links, keys or accounts. `port` can be `null` for a moment while a project is created.

## Moving to another computer

1. On the old computer run `./box backup shop` and copy the file from `backups/`.
2. On the new one run `./box add shop <file>.tgz`. Files, conversations, Orca settings, and the memory, CPU and disk limits come along, and packages of `./box apt` are installed again. The address and links are new, limits on cost and traffic are the defaults, and usage numbers, open ports and token limits do not come along.
3. If the processor is different, for example from an Apple chip to x86, compiled programs must be installed again. This lists their folders when run in the project; from x86 to arm64, replace `\xb7` with `\x3e`:

```
python3 -c 'import os
for d, _, fs in os.walk(os.path.expanduser("~")):
    for p in (os.path.join(d, f) for f in fs):
        try: h = os.path.isfile(p) and not os.path.islink(p) and open(p, "rb").read(20)
        except OSError: h = b""
        if h and h[:4] == b"\x7fELF" and h[18:20] == b"\xb7\x00": print(d); break'
```

4. Delete `node_modules` and `.venv` and install them again, compile build folders again, and download browsers again. After that the command prints nothing.
5. Keep the old project until everything works, but do not use both. Conversations are not merged.

## Platforms

| | Mac | Windows | Linux |
|---|---|---|---|
| Docker | Docker Desktop | Docker inside Ubuntu in WSL2 | Docker Engine |
| Processor | Apple chip; Intel not tested | x86 | x86 or arm64; not tested yet |
| After a restart | log in, open Docker Desktop | log in, WSL must start | by itself |

The logins are in `accounts/`, which can be a link to another folder; `BOX_ACCOUNTS` chooses one too.

### Mac

All projects share the memory and disk that Docker Desktop has; change them in its settings. There you can also let it start when you log in. Projects that you did not stop then come back.

### Windows

- After you log in to Windows, something must start WSL. Make a task in Task Scheduler that runs at logon and also keeps WSL open: `wsl.exe -d Ubuntu -u root -- sleep infinity`. On a laptop, turn off "Start the task only if the computer is on AC power". After `wsl --shutdown`, open Ubuntu once.
- Ubuntu is one file on a Windows drive. It grows when needed and does not shrink, and the free space shown inside Ubuntu is wrong. `box` warns when less than 10 GB are left on the Windows drive. It looks at C; for another drive set `BOX_DRIVE=/mnt/d`.
- `BOX_LISTEN` takes addresses of Ubuntu, not those of Windows, unless WSL uses mirrored networking. Windows itself always reaches `127.0.0.1`. For other devices, forward the ports in Windows, or run a reverse proxy there, and set `BOX_URL`.

### Linux

- Debian 12's own Docker is too old. Get Docker from https://docs.docker.com/engine/install/ there and on other distributions.
- Docker opens its ports before the rules of `ufw` count. With `BOX_LISTEN=0.0.0.0` on a server with a public address, projects are open to the internet.
- On a server without a screen, open the link on your own computer [through SSH](#links).
- Rootless Docker, Podman and Docker with user namespaces do not work, because disk limits need real mounts.

## Settings

Write a setting before a command, as in `BOX_MIRROR=cn ./box up`, or put `export BOX_MIRROR=cn` into `~/.profile` to keep it.

| Setting | Meaning |
|---|---|
| `BOX_LISTEN` | the IPv4 address of this computer where Orca and the ports of `./box port` listen; `127.0.0.1` without it, `0.0.0.0` for all addresses. It counts when a container is made: run `./box up` after a change, and keep it set, because the next `./box up` without it goes back to `127.0.0.1` |
| `BOX_URL` | what links say instead of that address: `https://box.example.com`, and the port of each project is added, or `https://{name}.example.com` with the name of the project. It counts at once |
| `BOX_MIRROR=cn` or `official` | download programs from servers in China or from the official ones. Otherwise `box` measures once which is faster, and changes over if a download fails twice. Docker Hub and GitHub must be reachable in any case |
| `BOX_DRIVE=/mnt/d` | the Windows drive that Ubuntu is on |
| `BOX_MEMORY`, `BOX_CPUS`, `BOX_SWAP`, `BOX_DISK`, `BOX_COST`, `BOX_TRAFFIC` | limits of new projects, for example `8g`, `2`, `8g`, `30g`, `200`, `50g` |

If the address of `BOX_LISTEN` is there only after Docker starts, like that of a VPN, run `./box up` after a restart of the computer.
