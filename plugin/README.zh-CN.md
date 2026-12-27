# 导出到 botbox

[English](README.md) | 简体中文

一个 Orca 插件：把你选的 bot 和它们用的代码打包成 [botbox](../README.zh-CN.md) 的 `.box` 文件。对方拿到后运行 `./box import`。

<img src="screenshots/zh-1-bots-hint.png" width="260" alt="选择 bot，面板提示一个 bot 提到了另一个"> <img src="screenshots/zh-2-code.png" width="260" alt="找到的代码文件夹、来源和大小"> <img src="screenshots/zh-4-done.png" width="260" alt="导出的文件和导入它的命令">

## 安装

需要 Orca 桌面版 1.4.260 或更新，装在有这些 bot 的电脑上。在 botbox 的文件夹里运行：

```
orca plugin install ./plugin
```

Orca 会列出插件能做什么，并给出批准它的命令。装好后，在右侧栏打开 **Export to botbox**。

## 使用

1. **选择 bot。** 选中的 bot 提到了没选的 bot，面板会提示一起选。
2. **选择代码。** 插件从 bot 的 `SOUL.md`、技能、工具和记忆里，以及 Orca 的工作区列表里找文件夹。只在记忆或 Orca 列表里出现的不会勾选。也可以自己加。
3. **检查并导出。** 能看到带走什么、留下什么、对方要填哪些值。可以改 `init.sh` 和 Dockerfile，填启动命令和端口。像是有密钥的文件，要你逐个决定。

## 包里有什么

| 带走 | 留下 |
|---|---|
| `SOUL.md`、技能、工具和 bot 的其他文件 | `MEMORY.md`、`memory/`、聊天记录和 Orca 自己生成的文件 |
| 代码，包括没提交的改动 | `.git`、`.gitignore` 里的文件、`node_modules`、编译结果 |
| `.env` 和工具设置里的值的名字 | 这些值、`.env`、密钥和登录文件 |

- 指向代码的路径改成 `~/project/<名字>`。其他本机路径会列出来，由你改。
- 要在请求头里带密钥的工具，由包里的小程序 `code/header-tool` 加上密钥。项目里没有系统钥匙串，Orca 存不了它。
- 要在浏览器里登录的工具，在项目里用不了，原因相同。
- 定时任务不在包里。
- 查找密钥只认得常见的写法。公开分享以前，先看一看包里的内容。

插件不向网络发送任何东西。它从本机 Orca 的 socket 读 bot 列表，因为插件接口里没有这一项。

## 修改

```
npm install
orca plugin types .
npx tsc -p .
orca plugin test .
orca plugin check .
```

`test/live.sh` 在一个空的 botbox 项目里建几个编造的 bot，用来在真的 Orca 里试。
