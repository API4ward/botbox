# Export to botbox

English | [简体中文](README.zh-CN.md)

An Orca plugin that packs the bots you choose, and the code they work with, into a `.box` file for [botbox](../README.md). Whoever gets the file runs `./box import`.

<img src="screenshots/en-1-bots-hint.png" width="260" alt="Choosing bots; the panel says that one bot mentions another"> <img src="screenshots/en-2-code.png" width="260" alt="The code folders that were found, where each was found, and its size"> <img src="screenshots/en-4-done.png" width="260" alt="The exported file and the command that imports it">

## Installing

Needs the Orca desktop app 1.4.260 or later, on the computer that has the bots. In the folder of botbox:

```
orca plugin install ./plugin
```

Orca lists what the plugin may do and prints the command that approves it. Then open **Export to botbox** in the right sidebar.

## Using it

1. **Choose bots.** If a bot mentions one that is not chosen, the panel offers to add it.
2. **Choose code.** The plugin looks for folders in `SOUL.md`, the skills, the tools and the memory of the bots, and in Orca's list of workspaces. A folder that only the memory or Orca's list names is not ticked. You can add others.
3. **Review and export.** You see what goes along, what stays here, and which values the other person fills in. You can edit `init.sh` and the Dockerfile, and enter a start command and ports. Files that seem to hold a key need a decision from you.

## What is in the package

| Goes along | Stays here |
|---|---|
| `SOUL.md`, skills, tools and other files of the bot | `MEMORY.md`, `memory/`, chats and what Orca makes itself |
| code, with changes that are not committed | `.git`, what `.gitignore` names, `node_modules`, builds |
| the names of the values in `.env` and in the tools | the values, `.env`, key and login files |

- Paths to the code become `~/project/<name>`. Other paths of this computer are listed for you to correct.
- A tool that sends a key in a header gets a small program, `code/header-tool`, that adds it. Orca in a project cannot keep such a key, because there is no keyring.
- Tools that need a sign-in in the browser do not work in a project, for the same reason.
- Scheduled tasks are not included.
- The search for keys knows common forms only. Look into the file before you share it widely.

The plugin sends nothing over the network. It reads the list of bots from Orca's socket on this computer, because plugins have no call for that.

## Changing it

```
npm install
orca plugin types .
npx tsc -p .
orca plugin test .
orca plugin check .
```

`test/live.sh` fills an empty botbox project with made-up bots, for trying the plugin in a real Orca.
