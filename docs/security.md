# What is protected and what is not

English | [简体中文](security.zh-CN.md)

Projects are isolated from each other and from your computer. Bots inside one project work together and are not isolated from each other. If two bots must not see each other's files, put them in different projects.

## Protected

- A project cannot reach other projects, this computer, your local network or your VPN. It can reach the public internet over TCP. You open single private addresses with `./box allow`.
- Real tokens and API keys never enter a project. Programs in a project cannot change claude, codex, opencode, their locked settings or their login.
- Existing conversation records of claude and codex can only grow. Nothing in the project can change, delete or move them.
- A project cannot use more memory, swap, CPU or disk than its limits. Limits on tokens, cost and traffic are kept outside the project.

## Not protected

- **Clash.** Without the rule [below](#the-clash-rule), a project can use a public domain name to get back to this computer and your local network. It can then also open the web ports of other projects and ports opened with `./box port`.
- **What you open with `BOX_LISTEN`.** Whoever reaches that address sees Orca's page, which needs a link to get in, and the ports of `./box port`, which have only the login that the service has. With `0.0.0.0` on a computer with a public address, a project can also reach the other projects through that address; give one address instead, which is closed to projects.
- **Everything in the project.** The AI in a project can read and write all of it and send it to the internet, including `.env`, the values from `env.yaml` and a GitHub login you made inside.
- **opencode conversations.** They are in one database file (`~/.local/share/opencode/opencode.db`) that cannot be made append-only, so the AI can change or delete them.
- **Gaps in the records.** Made-up content can be added to a record. A new record is locked after about a second. Running claude or codex with another settings folder, or with an option not to save, leaves no record.
- **The project's proxy key.** Programs in the project can read it. It works only with this botbox, but using it costs your quota; `./box limit` caps that.
- **Chromium's sandbox in Orca** is off, because it would need more kernel rights for the whole project. A malicious page opened there gets at most the rights of the project's AI.
- **The kernel.** Containers share one Linux kernel, so the separation is weaker than with virtual machines.
- **Projects without a disk limit**, such as very old ones, can fill Docker's disk. See [Disk limits](usage.md#disk-limits).

## Bots that talk to strangers

`waiter`, the bot template that comes with botbox, has only two tools: list the other bots, and ask one of them or pass something on. It cannot run commands, read files or use the internet.

What a visitor says still reaches the other bots, and those have a full terminal. The passed-on text starts with a note that it comes from a visitor and not from the owner, but a note is not a lock. So put a bot for customers into a project of its own, with only the bots and files that visitors may use indirectly, and set `./box limit <name> cost`.

## Packages

The Dockerfile and scripts in a package run on your computer, inside Docker. Import packages only from people you trust. A backup contains the project's `env.yaml` with its passwords, so do not pass backups on.

## The Clash rule

Clash's fake-IP mode lets a project reach this computer and your local network through a public domain name. If `box` prints `WARNING: through Clash`, add this as the first rule in Clash and run `./box up`. The warning should be gone.

```
- AND,((PROCESS-NAME,com.docker.backend),(OR,((IP-CIDR,127.0.0.0/8),(IP-CIDR,10.0.0.0/8),(IP-CIDR,172.16.0.0/12),(IP-CIDR,192.168.0.0/16),(IP-CIDR,100.64.0.0/10),(IP-CIDR,169.254.0.0/16)))),REJECT
```

This is for the Mac. On Windows and Linux, replace `PROCESS-NAME,com.docker.backend` with `SRC-IP-CIDR,172.16.0.0/12`; that version is not tested yet. Either way, go by whether the warning disappears.
