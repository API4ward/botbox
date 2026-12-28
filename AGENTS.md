# Installing and running botbox: steps for AI agents

botbox runs a team of bots in an isolated Docker project. Run every command in this folder, the one with the file `box`. On Windows, that means inside Ubuntu in WSL2. To change botbox itself, read [docs/design.md](docs/design.md) instead. For a normal change, run only `tests/host.sh` and the group of `tests/run.sh` that belongs to it, for example `tests/run.sh import`; run all of `tests/run.sh` once before a release.

## Ask the person first

- **Logins.** `./box login` asks questions and shows secrets. The person runs it in their own terminal. Never ask for a token or key in the chat.
- **sudo**, and anything else that changes their system.
- **Deleting**: `./box rm`.
- **Stopping or restarting**: `./box stop`, `up`, `apt`, `backup`, and `limit <name> disk` with a smaller size or `off`.
- **Opening something**: `./box allow`, `./box port`, and the settings `BOX_LISTEN` and `BOX_URL`. If the person has set them, every command needs them too, or `./box up` goes back to `127.0.0.1`.
- **Importing** any package other than the examples here. Its Dockerfile and scripts run on this computer.

Never read or print `accounts/`, `env.yaml`, `projects/*/env.yaml` or `projects/*/key`. Do not use `docker` commands to repair or remove `botbox-*` (in an older installation `projectbox-*`) containers and volumes; they hold the projects' files.

## Install

1. **Check the programs.**

   ```
   ./box ls
   ```

   Success: exit code 0. No output means that there are no projects yet. Otherwise it names what is missing and prints the command to install it. Show that to the person, then run `./box ls` again. [README.md](README.md#quick-start) has the steps for each platform.

2. **Check the login.** The example needs `opencode`.

   ```
   ./box accounts
   ```

   Success: the line `opencode A` says `zen` or `go`. If it is not there or says `NO LOGIN`, ask the person to run `./box login opencode A`, then check again.

3. **Get the values.** The example needs `SHOP_PASSWORD`, a password of the person's choice. Ask them to write it into `env.yaml` in this folder, or, if they do not mind which one, make one without showing it:

   ```
   echo "SHOP_PASSWORD: $(openssl rand -hex 12)" > env.yaml
   ```

   Do not overwrite an `env.yaml` that is already there.

4. **Import the example.** The first time this also builds the image, so allow at least 30 minutes, and do not stop it because it is quiet.

   ```
   ./box import examples/fruit-shop --env env.yaml
   ```

   For a person who reads Chinese, `examples/fruit-shop.zh-CN` is the same in Chinese. Its project is called `fruit-shop-zh`; use that name below.

   Success: exit code 0 and the line `fruit-shop is ready to use: everything was checked`. If it says `cannot be created yet`, nothing was changed; do what the list says and run it again. If it says `NOT ready to use`, the project exists; correct the lines with `FAILED`, then run `./box check fruit-shop`.

5. **Check the service.** The line `ok      check.sh` in step 4 says that the price service answers. It can be reached only inside the project. Only if the person wants to open it on this computer: `./box port fruit-shop 8900`.

6. **Hand it over.** Step 4 printed a link, and `./box link fruit-shop` prints a new one. It works once and is as good as a password: give it only to the person, and do not open it yourself.

## Afterwards

| Task | Command | Success |
|---|---|---|
| state of all projects | `./box ls --json` | `"state":"running"` |
| check an imported project | `./box check fruit-shop` | exit code 0, `is ready to use` |
| save a project | `./box backup fruit-shop` | `saved ...tgz` |
| stop, start | `./box stop fruit-shop`, `./box start fruit-shop` | exit code 0; the state in `./box ls --json` |
| update after new botbox files | `./box up` | exit code 0, one line for each project |
| delete, after a backup it makes itself | `./box rm fruit-shop` | exit code 0; gone from `./box ls --json` |

All commands: run `./box`. More: [docs/usage.md](docs/usage.md), [docs/format.md](docs/format.md), [docs/security.md](docs/security.md).
