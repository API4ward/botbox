# fruit-shop：示例讲解

[English](README.md) | 简体中文

一家小水果店。`waiter` 接待来访者，`fruit` 知道价格，价格放在一个小服务里。这一页从建第一个 bot 讲起，一直讲到来访者得到回答。

![五幕：创建 bot、打包、导入、运行，和一条消息走的路](../../docs/assets/fruit-shop/story.zh-CN.gif)

不能播放动图时，看[静态图](../../docs/assets/fruit-shop/overview.zh-CN.png)。两个 bot 的说明是中文写的，回答用来访者的语言。`fruit` 是文件夹名，在 Orca 里它叫“水果店员”。

[创建](#1-创建) · [打包](#2-打包) · [导入](#3-导入) · [运行](#4-运行) · [消息](#5-一条消息走的路) · [改成自己的](#改成自己的)

## 1. 创建

这组 bot 在 Orca 里设计。新建一个 bot 要给它名字、agent（claude、codex 或 opencode）和模型。它做什么，写在它自己的文件夹 `~/.orca/bots/<folder>/` 里：

| 部分 | 负责什么 | 在哪里 |
|---|---|---|
| `waiter` | 听懂来访者要什么，去问别的 bot，写出回答。别的什么都不能做 | botbox 自带的模板 |
| `fruit` | 查价格；主人要改时改价格 | `SOUL.md`：它是谁、做什么。`skills/prices/SKILL.md`：怎么改价格 |
| 价格服务 | 在 8900 端口列出价格、改价格。改价格要密码 | 一个普通的代码文件夹 `shop-api` |

- `waiter` 看得到别的 bot，每个有一行介绍。`fruit` 的介绍就是它的 `SOUL.md` 标题后面的第一行，所以那里要写清它管什么。
- `waiter` 只有两个工具：`list_bots` 和 `ask_bot`。它们是 botbox 的一部分。没有 botbox 的 Orca 里没有它们，你可以自己设计一个接待 bot，也可以只在包里写上 `waiter`。

## 2. 打包

包是一个放着这些文件的文件夹，或者由它打成的 `.box` 文件，也就是 tar.gz：

```
box.json               名字、bot、代码、端口、needs
Dockerfile             系统软件：sqlite3
init.sh                做一次：把 prices.csv 做成 shop.db
start.sh               每次启动时：运行价格服务
check.sh               服务有没有回答
env.example.yaml       对方要填的
bots/fruit/            template.json、SOUL.md、skills/
code/shop-api/         server.py、prices.csv
```

这里没有 `bots/waiter/`。`box.json` 里写了 `waiter`，用的是 botbox 自带的模板。

`box.json` 的 `needs` 列出只有对方才知道的值。`SHOP_PASSWORD` 没有默认值，对方必须填。`SHOP_CITY` 有默认值，可以不填。登录和密码不要放进包里。

**手工打包：**

1. 把 bot 文件夹里的 `SOUL.md` 和 `skills/` 复制到 `bots/fruit/`。`MEMORY.md`、`memory/` 和 `bot.json` 不要带，那是这个 bot 的私人记录和 Orca 自己的设置。
2. 写 `bots/fruit/template.json`：名字、agent 和模型。
3. 把代码复制到 `code/shop-api/`，不带 `.env`、`.venv` 和 `node_modules`。
4. 写 `box.json`、Dockerfile 和几个脚本。这里的都很短，可以照着改。
5. 打包。在 botbox 文件夹里运行：

```
tar -czf fruit-shop.box -C examples/fruit-shop .
```

**用导出插件：** 有一个 Orca 插件正在开发，替你做上面这些事：选 bot，得到 `.box`。现在还不能用。

全部文件和字段见[包的格式](../../docs/format.zh-CN.md)。

## 3. 导入

对方要有 [botbox](../../README.zh-CN.md#快速开始) 和一个 OpenCode 登录（`./box login opencode A`），因为 `waiter` 和 `fruit` 都用 OpenCode。别的包里可以有用 Claude 或 Codex 的 bot。

**先检查，什么都不改动。** 检查包、值、登录、项目名和端口，缺什么一次列全。没给密码时：

```
$ ./box import fruit-shop.box
box: fruit-shop cannot be created yet, and nothing was changed. First:
  - SHOP_PASSWORD has no value (改价格用的密码，自己想一个); write a line  SHOP_PASSWORD: value  into a file like env.yaml, and add: --env env.yaml

From the author of the package, to copy into env.yaml and fill in:
...
```

后面是包里的 `env.example.yaml`，这里省略了。括号里的话就是 `box.json` 里的 `for`。

**然后建项目：**

```
$ echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
$ ./box import fruit-shop.box --env env.yaml
copying the files, Ctrl-C cancels
building the image of fruit-shop, which can take some minutes
making the bots, and running the scripts of the package, which can take some minutes
ok      values: SHOP_PASSWORD, SHOP_CITY
ok      bot waiter, model: opencode/claude-haiku-5-5
ok      bot 水果店员, model: opencode/claude-haiku-5-5
ok      init.sh
ok      start.sh
ok      check.sh
fruit-shop is ready to use: everything was checked
...
```

省略了最后的链接，和第一次构建 botbox 本身时的输出。它依次：

1. 把 `code/shop-api` 放到项目的 `~/project/shop-api`，包里其余的放到 `~/.box`；
2. 照 Dockerfile 构建这个项目的镜像；
3. 启动容器和里面的 Orca，在这台电脑上打开 8900 端口；
4. 建两个 bot，带上模型和文件；
5. 运行 `init.sh`，然后由 `start.sh` 启动服务，再运行 `check.sh`；
6. 打印打开这个项目的 Orca 的链接。链接只能用一次，等于密码。

第 4、5 步有失败时，项目留着，那一行写着 `FAILED`。改好以后运行 `./box check fruit-shop`。

## 4. 运行

**容器** `botbox-fruit-shop` 里有 Orca、两个 bot、价格服务，和 `~/project` 里的代码。它们共用文件，用 127.0.0.1 就能互相访问。

**谁启动价格服务？** `start.sh`。项目每次启动时它都运行，但要等 `init.sh` 成功过一次。不用哪个 bot 去启动。停项目时，服务会收到停止信号。改过的价格还在，因为 `shop.db` 在项目自己的磁盘上。

**填的值在哪里。** `SHOP_PASSWORD` 是环境变量，服务、脚本和 bot 的终端都能用。所以 `fruit` 读得到它；`waiter` 没有能读它的工具。

**登录在哪里。** 在电脑的 `accounts/` 里，在项目外面。一个发给模型的请求这样走：

1. 容器里的 OpenCode 把请求发到 `http://proxy:8080/opencode`，带的钥匙只说明是哪个项目。
2. 代理是另一个容器 `botbox-proxy`。它去掉这把钥匙，换上真正的登录，再把请求发给 OpenCode。
3. 回答原路返回，代理顺便记下 token 和费用。

真正的登录不进项目，包也带不走它。详见[设计](../../docs/design.zh-CN.md#登录代理)。

## 5. 一条消息走的路

打开链接，和 `waiter` 开一个聊天，问“西瓜多少钱？”。在这个示例里，来访者由你来扮演；给真正客户用的网页不在里面。

| | 从 → 到 | 用什么 | 内容 |
|---|---|---|---|
| 1 | 来访者 → `waiter` | Orca 聊天里的一条消息 | 西瓜多少钱？ |
| 2 | `waiter` → `fruit` | 先用工具 `list_bots` 看有谁，再用工具 `ask_bot` 去问。它运行 `orca-ide orchestration send`，Orca 和 `fruit` 新开一个聊天 | `[Passed on from a visitor who is not your owner.]`（由来访者转来，不是主人说的），和那句问话 |
| 3 | `fruit` → 价格服务 | `fruit` 照 `SOUL.md` 在终端里运行 `curl` | `GET http://127.0.0.1:8900/prices` |
| 4 | 价格服务 → `fruit` | HTTP 回答，从 `shop.db` 查出来 | `{"city": "Shanghai", "unit": "yuan per kg", "prices": {"apple": 6.5, "banana": 3.8, "watermelon": 2.2}}` |
| 5 | `fruit` → `waiter` | `orca-ide orchestration reply`，带着那个问题的编号 | 每公斤 2.2 元 |
| 6 | `waiter` → 来访者 | 回信作为新消息叫醒 `waiter`，它在原来的聊天里写出回答 | 西瓜每公斤 2.2 元。 |

- 数据里的名字是英文：`apple` 苹果，`banana` 香蕉，`watermelon` 西瓜。`yuan per kg` 是每公斤多少元。`fruit` 的 `SOUL.md` 里也写了。
- 第 2 步到第 5 步之间，`waiter` 不等着。它这一轮已经结束，回信到了才开始新的一轮。
- bot 每次思考，都有请求经过登录代理发给模型。价格服务不用模型。
- 第 2 步方括号里的话告诉 `fruit` 是谁在问。它的 `SOUL.md` 写明：来访者要改价格，不改。这是一句吩咐，不是锁，见[和陌生人说话的 bot](../../docs/security.zh-CN.md#和陌生人说话的-bot)。
- 具体怎么说由模型决定，你看到的可能不一样。

## 改成自己的

复制文件夹 `examples/fruit-shop`，照这个顺序改：

1. `box.json`：`name`、`bots`、`code`、`ports` 和 `needs`。
2. `bots/fruit/`：改文件夹名；`template.json` 里是名字、agent 和模型，`SOUL.md` 里是它做什么。
3. `code/shop-api/`：换成你的服务。端口要改的话，`box.json`、`check.sh`、`SOUL.md`、`SKILL.md` 和 `server.py` 一起改。
4. `init.sh`、`start.sh`、`check.sh`：怎么准备，怎么启动，怎么证明它能用。
5. `Dockerfile`：需要的系统软件；不需要就删掉这个文件。
6. `env.example.yaml`：名字和 `needs` 里的一样。

然后不用打包，直接导入文件夹：`./box import my-shop --env env.yaml`。缺什么、哪里不对，它在新建之前就会说。

## 试过什么

在 Docker 里用另一个端口和假的登录实际运行过：给密码和不给密码的导入、价格服务、改价格、重启和 `./box check`。消息的六步也都走过，但用一个脚本代替了模型：用哪个工具、说什么话，是脚本定的。这个示例还没有用真的模型回答过。

图是画的，不是录屏。源文件在 [docs/assets/fruit-shop/src](../../docs/assets/fruit-shop/src)，在那里运行 `node make.mjs` 就能重新生成。
