# Design

English | [简体中文](design.zh-CN.md)

The goal: agents as a service on your own computer or server. Bots that somebody developed in Orca are deployed to Docker and keep running there. Such a team of bots should also be easy to share and to use on another computer, without the first owner's logins and without setup by hand. botbox is currently built on Orca.

## Parts

```
box                 the command, a bash script on the host
platform.sh         everything that differs between Mac, Windows and Linux
Dockerfile, rootfs  one image for all containers
accounts/           the logins
projects/<name>/    settings of one project
usage/              what was used, and the limits
```

`box` creates these containers, all from the same image:

- one for each project, with Orca and the AI tools;
- `botbox-proxy`, which holds the logins;
- `botbox-disk`, which mounts the projects' disks;
- one small container for each port opened with `./box port`. Docker can publish a port only when it creates a container, so this way the project does not have to restart.

**Why one project is one container.** Bots of a team need the same files and services and must reach each other, so they share a container, and there is no isolation between them. Between projects the container is the border. Orca runs in it as a server, and you open its web page.

**Why a bash script.** There is no program of ours that has to run on the host. The containers start with Docker, and the state is in plain files.

## Login proxy

Programs in a project send requests to the proxy with the project's own key. The proxy looks up which account the project uses, adds the real login and passes the request on. So:

- the real login never enters a project, and a package cannot carry one;
- changing the account or renewing a login takes effect with the next request, without a restart;
- the proxy sees the answers, so it can count tokens and cost and enforce limits. The project cannot reach these numbers.

The proxy does not renew codex logins. A renewal makes the old login invalid, so two computers with the same login would log each other out.

In the project, claude, codex and opencode are locked to the proxy with settings that belong to root. Commands that log in, log out or update are blocked.

## Network

A firewall in every project allows the proxy and the public internet over TCP. Private addresses, other projects and the host are closed. UDP is closed because it would get around a Clash rule for Docker. A program that runs as root in the container reports the traffic to the proxy once a minute, which is how the traffic limit works. The firewall counts it in a table of its own, which is set only when the container starts: connections that the project opened to the internet, and those to the proxy. Answers to visitors and private addresses are left out. If the counting cannot be set up, the project does not start.

Projects and opened ports listen on `127.0.0.1`, or where the owner says with `BOX_LISTEN`; `box` sets up nothing else in the network. The address is written in `projects/<name>/listen` when the container is made, so links and the firewall go by what is really there. On another address than `127.0.0.1`, Linux shows a container the visitor's own address and not that of the Docker network's gateway. The firewall then keeps out only the other containers of this network, and closes the way from projects to that address.

The user in the project, `dev`, has no way to become root and no kernel rights. Conversation records of claude and codex are made append-only a moment after they appear.

## Disks and limits

Docker has no disk limit for volumes that works everywhere. So each project gets a file with an ext4 file system, mounted over its Docker volume. The kernel then enforces the limit. The mounted disk outlives `botbox-disk`; after Docker restarts, that container mounts all disks again, and projects wait for it. Everything outside the disk is read-only.

Mounting needs rights that no project has. That is why it is done by a separate container that no project can reach.

## Image and updates

- The versions of Orca, claude, codex and opencode are fixed in the `Dockerfile`, and automatic updates are off. Everybody with the same botbox version has the same tools. To move to newer ones, change the versions there and run `./box up`; the comments show how to get the checksums.
- `./box up` builds the image if `Dockerfile` or `rootfs/` changed, and replaces only containers whose image or options changed. The new container is created before the old one is removed. Files, conversations and settings are in the volume and stay.
- Names in Docker begin with `botbox`. The name is written in `projects/.prefix` when that folder is new. A folder in use without this file is from before the project was renamed, so `box` goes on with `projectbox`, and nothing has to be moved. This needs no question to Docker, where other things may have similar names.
- Packages of `./box apt` and the Dockerfile of an imported package become a second image on top. After an update it is built again.
- The image is built on your computer. It downloads Orca, Claude Code, Codex, OpenCode, Chromium and other programs, each with its own license; they are not part of this repository.

## Bot templates and import

A template is a folder with `template.json` (what the bot is for, its agent and model) and files such as `SOUL.md`. The image has some in `rootfs/opt/box/bots/`; a package brings its own. To add one to the image, put a folder there and run `./box up`.

Orca lets only its owner create bots. So a script in the project pairs with Orca like the owner's phone, creates the bots and removes that pairing at once.

`./box import` works in this order:

1. Get the package. Archives and links that lead out of the package are refused.
2. Check everything that can be checked: format, bots, code, Dockerfile, values, logins and name. All mistakes are shown together, and nothing has been created yet.
3. Create the project like `./box add`, build its image, start it.
4. Make the bots, run `init.sh`, then `start.sh` and `check.sh`, and print the result of each.

An error before step 4, or Ctrl-C at any time, removes everything. A failed check in step 4 leaves the project there so that it can be repaired, and `./box check` goes on.

The build of a package's Dockerfile gets no files of the package. They may be gone at the next update, and then the project could not be built again. Code goes into the project's disk instead.

`waiter` is a template for a bot that talks to strangers. Its only tools are listing the other bots and asking one, so a visitor cannot make it run anything. See [What is protected and what is not](security.md).

## Platforms

- **Mac**: Docker Desktop runs Linux in a virtual machine. The proxy can read the logins as `nobody` there, because Docker Desktop lets everybody read files of the Mac.
- **Windows**: everything runs in Ubuntu in WSL2, with Docker inside it. The check for free disk space uses the Windows side. Docker Desktop is not used.
- **Linux**: the same code as in WSL2, without the Windows parts. Not tested yet.

## Tests

`tests/host.sh` tests what `box` does on the host, with stand-ins for Docker and the network, in under a minute. `tests/run.sh` tests everything else with Docker, fake accounts and a fake AI service. With names of groups it runs only those, for example `tests/run.sh import`:

| Group | What it tests |
|---|---|
| `projects` | logins stay outside, the border between projects, accounts, forwarded ports, backup, `rm`, `up` |
| `limits` | counted tokens, cost and traffic, and their limits |
| `disks` | disk limits, a full disk, a restart of Docker |
| `bots` | the template `waiter`, and an import of a bot that is interrupted |
| `import` | `./box import` and `./box check` with the example |

For a normal change, run `tests/host.sh` and the group that belongs to it. Run all of `tests/run.sh` once before a release. The tests are for what would cost somebody data, a login, money or the border between projects, and for import and export; not for wordings, rare cases or details of the code. The export plugin has its own tests: `orca plugin test .` in `plugin/`.

Several runs can go side by side with their own `BOX_PREFIX`, `BOX_NET` and `BOX_PORT`.
