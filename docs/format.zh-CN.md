# 包的格式

[English](format.md) | 简体中文

一个 `.box` 文件里有一个或多个 bot、它们的代码和依赖。`examples/fruit-shop.zh-CN` 是一个完整的、能用的包。包里的 Dockerfile 和脚本会在你的电脑上运行，只导入信得过的人给的包。

## 导入

```
./box import fruit-shop.box --env env.yaml
./box import fruit-shop.box shop2 --env env.yaml
./box import examples/fruit-shop.zh-CN --env env.yaml
./box check fruit-shop-zh
```

项目用包里写的名字，或你给的名字。同一个包可以用不同的名字导入多份。没打包的文件夹也行。`./box check` 再检查一次，导入时没做完的会先做完。

1. 开始之前，一次说全缺什么：没给的值、没有的登录、被占用的名字、[在项目里用不了的工具](#带请求头的工具)。这时什么都还没建。缺值时还会显示包里的 `env.example.yaml`。
2. 然后放代码、构建镜像、建 bot、运行脚本，每项检查打印一行。结果是 `is ready to use` 才算能用。限额和 `./box add` 的一样。
3. `init.sh` 或 `check.sh` 失败时，项目留着，屏幕上有输出的末尾，退出码不是 0。改好以后运行 `./box check`；`init.sh` 只有从没成功过才会再运行。导入中途按 Ctrl-C，什么都不留下。

### 从网址导入

```
./box import https://example.com/fruit-shop.box
./box import https://github.com/me/shop
./box import https://github.com/me/shop/tree/v1/packs/fruit
./box import github:me/shop/packs/fruit@v1
```

- 文件的网址要以 `.box` 结尾。GitHub 的网址可以是仓库，也可以是浏览器里看到的子文件夹。`@` 后面是分支、标签或完整的提交号，不写是默认分支。
- 别处的 git 仓库，网址要以 `.git` 结尾。只接受 https。不带历史和 submodule。
- 私有仓库用这台电脑上 git 已有的登录。没有就报错，不会停下来问。
- 来源和提交号会打印出来，也记在 `projects/<name>/source`，网址里的账号和密钥不记。以后仓库变了，项目不会跟着变。

## 文件

```
box.json
Dockerfile
init.sh
start.sh
check.sh
env.example.yaml
bots/<folder>/
code/<name>/
```

| 文件 | 用途 |
|---|---|
| `box.json` | 必须有。清单，见下面 |
| `Dockerfile` | 装系统软件，必须以 `FROM botbox` 开头 |
| `init.sh` | 导入时运行，成功一次为止：装依赖、准备数据 |
| `start.sh` | `init.sh` 成功以后，项目每次启动时运行：启动服务 |
| `check.sh` | 每次检查时运行，退出码 0 表示能用 |
| `env.example.yaml` | 给导入的人照着填，只有名字和说明 |
| `bots/<folder>/` | 每个 bot 一个文件夹 |
| `code/<name>/` | 代码，放到项目的 `~/project/<name>` |

[Orca 插件](../plugin/README.zh-CN.md)可以把你 Orca 里的 bot 做成包。自己把文件夹打成包：

```
tar -czf fruit-shop.box -C fruit-shop .
```

### box.json

```
{ "format": 1, "name": "fruit-shop-zh", "description": "一家小水果店：waiter 接待来访者，水果店员查价格、改价格", "bots": ["waiter", "fruit"], "code": ["shop-api"], "ports": [8900],
  "needs": [ { "name": "SHOP_PASSWORD", "for": "改价格用的密码，自己想一个" }, { "name": "SHOP_CITY", "for": "所在城市", "default": "上海" } ] }
```

- 必须有 `format`、`name` 和 `bots`。`format` 是 1。
- `bots` 里写的是 `bots/` 下的文件夹。没有这个文件夹，就用 botbox 自带的同名模版，如 `waiter`。项目里只有这里写的 bot。
- `ports` 说明服务在项目里用哪些端口。导入不会在这台电脑上打开它们；需要时运行 `./box port <name> <port>`。
- `needs` 是要填的值，有 `default` 的可以不填。

### bot

```
{ "name": "水果店员", "for": "查水果价格，按主人的意思改价格", "agent": "opencode", "model": "claude-haiku-5-5" }
```

这是 `template.json`，每个 bot 文件夹里都要有。`name` 用什么语言都行，不写就用文件夹名。`agent` 是 `claude`、`codex` 或 `opencode`（默认）。不写 `model`，或账号里没有它，bot 就用这个 agent 的默认模型；账号里没有的模型，`./box check` 会说。其他文件，如 `SOUL.md` 和 `skills/`，都放进 bot 自己的文件夹。

#### 带请求头的工具

`.orca/bot-tools.json` 里的工具不能有 `headers`：Orca 要用系统钥匙串锁住它，项目里没有钥匙串，这个 bot 的聊天就都启动不了。这样的包，导入时在建任何东西之前就会拒绝；已经建好的项目，`./box check` 会报出来。两处都只说是哪个 bot、哪个工具，不显示请求头。

用导出插件打包会自动改好。手工改的话，让一个程序来加请求头：

1. 把 `plugin/package/header-tool.js` 复制到包里的 `code/header-tool/`，并在 `box.json` 的 `code` 里加上 `header-tool`。
2. 在 `needs` 里加上密钥的名字，这里是 `MAPS_TOKEN`。
3. 在 `.orca/bot-tools.json` 里，把这个工具的 `url` 和 `headers` 换成 `command` 和 `args`。`$MAPS_TOKEN` 在工具启动时填入：

```
{ "servers": [ { "name": "maps", "command": "node", "args": ["/home/dev/project/header-tool/header-tool.js", "https://maps.example.com/mcp", "Authorization: Bearer $MAPS_TOKEN"] } ] }
```

已经建好的项目，把程序放进 `~/project/header-tool/`，修改 `./box check` 说的那个文件，再按[下面](#要填的值envyaml)的办法把密钥加进 `env.yaml`。

### 脚本

- 以 `dev` 用户在 `~/project` 里运行。它们在项目的 `~/.box/` 里，可以在那里改，输出在旁边的 `.log` 文件里。
- `init.sh` 失败后会从头再运行，要能处理做了一半的东西。
- `start.sh` 启动的程序，在停项目时会收到停止信号。服务不一定马上就绪，让 `check.sh` 等几秒。

### Dockerfile

- 它存在项目设置里，`./box up` 和 `./box apt` 会在新的镜像上重新构建。
- 构建时看不到包里的文件。`COPY --from=<image>` 可以，`COPY` 包里的文件不行。代码请放 `code/`。
- `/home` 是项目自己的磁盘，会盖住 Dockerfile 放在那里的东西。`npm install -g` 默认就装到那里，要加 `--prefix /usr/local`。
- 容器怎么启动、用哪个用户，由 botbox 决定，Dockerfile 里写了也不算。

### 链接

符号链接不能指到 `bots/` 或 `code/` 外面。所以不要打包 `.venv`，在 `init.sh` 里建。

## 要填的值：env.yaml

每行一个 `NAME: value`，可以有空行和 `#` 注释。

```
SHOP_PASSWORD: '有特殊字符就用单引号；两个 '' 表示一个'
SHOP_CITY: 上海        # 冒号后面要有空格
```

- 值都当文字，`yes`、`007` 原样不变。双引号里 `\n` 是换行。嵌套、列表和多行的写法不支持，会说是第几行。冒号后面空着等于没给，要空的值就写 `""`。
- 值存在 `projects/<name>/env.yaml`，只有你能读，`box` 不打印它们。项目里的程序都能用到：Orca、bot 的终端和工具、包里的脚本。所以项目里的 AI 也看得到。
- 例外：以后自己给 codex 的 bot 加的工具，codex 不把这些值给它，命令要写成 `/opt/box/with-env <command>`。包里带来的工具已经这样处理好了。
- 改值：改 `projects/<name>/env.yaml`，再运行 `./box stop <name>` 和 `./box start <name>`。`needs` 里没有的名字，项目也会得到，导入时只提醒一句。
