# 使用说明

[English](usage.md) | 简体中文

命令都在 botbox 文件夹里运行，只运行 `./box` 会列出全部。在 Windows 上，“这台电脑”指 WSL2 里的 Ubuntu。

- [链接](#链接) · [新建项目](#新建项目) · [在项目里](#在项目里) · [登录](#登录) · [用量和限额](#用量和限额) · [磁盘上限](#磁盘上限)
- [端口](#端口) · [给程序用的项目列表](#给程序用的项目列表) · [搬到另一台电脑](#搬到另一台电脑) · [各平台](#各平台) · [设置](#设置)

## 链接

- `add`、`import` 和 `link` 打印两个链接：`https://` 或 `http://` 的用浏览器打开，`orca://` 的给 Orca 桌面应用，用一个就行。每个链接只能用一次，等于密码。以后同一个浏览器直接开 `./box ls` 里的地址。
- 链接打开这个项目的 Orca，里面的东西都能看到。
- 不做设置，链接只能在这台电脑上打开。要给别的设备用，项目监听在哪、链接里写什么由你定，用两个[设置](#设置)：

| 你想要 | 怎么做 |
|---|---|
| 什么都不开放，偶尔在别的设备上用 | 在那台设备上运行 `ssh -L 18101:127.0.0.1:18101 <这台电脑>`，再在那里打开 `http://127.0.0.1:18101` 的链接。端口在 `./box ls` 里 |
| 局域网或 VPN | `export BOX_LISTEN=192.168.1.5`，写这台电脑的一个地址，再运行 `./box up`。链接就是 `http://192.168.1.5:18101` |
| 这台电脑的所有网络 | `export BOX_LISTEN=0.0.0.0` 和 `export BOX_URL=http://192.168.1.5`，再运行 `./box up`。不设 `BOX_URL`，链接是给这台电脑用的 |
| HTTPS 或域名，经过你自己的反向代理或隧道 | `export BOX_URL=https://box.example.com`。你的代理把那里的 18101 端口转到 `http://127.0.0.1:18101`，每个项目都这样。或者 `export BOX_URL='https://{name}.example.com'`，每个项目用一个名字，不用端口 |

- `box` 不改你的网络、防火墙和代理。代理还要能转发 WebSocket。
- 用普通的 `http`，Orca 也能配对和使用，它的连接自己加密，但浏览器加载的网页本身没有加密。不在这台电脑上的 `http` 网页，浏览器会关掉一些功能：麦克风、用按钮读剪贴板、通知。在信不过的网络上，用 HTTPS、VPN 或 SSH。

## 新建项目

```
./box add shop
./box add shop https://github.com/me/shop.git
./box add shop ~/code/shop
./box import fruit-shop.box --env env.yaml
```

- git 地址用你自己的 git 登录下载，登录不会带进项目。文件夹是复制进去的，原来的不受影响。
- 复制文件夹时，git 设置和日志里的登录会去掉，别名等少用的 git 设置也不带。`.env`、`.npmrc` 这类文件照原样带进去，不想带就先移走。文件名里有 é、ü 这类字母的，请用 git 地址，否则 git 可能把这些文件当成改过的。
- 复制来的 `node_modules` 和 `.venv` 是原来那台电脑的，要在项目里重新安装。
- `add`、`backup` 和 `rm` 可以按 Ctrl-C 取消；`rm` 打印 “saved” 以后就不能取消了。
- 新项目最多用 8 GB 内存、8 GB 交换分区、2 个 CPU、30 GB 磁盘，每月 200 美元、50 GB 流量。这些是上限，不是预留。内存、CPU 和交换分区改 `projects/<name>/limits`，再运行 `./box up`，项目会重启一次；其余用 `./box limit`。
- `limits` 里依次是内存、CPU 和交换分区，比如 `8g 2 8g`。内存用满后，项目会接着用磁盘上的交换分区，速度变慢；交换分区也用满了，里面的程序才会被结束。第三个值写 `off` 就是不用。旧项目只有两个值，不用交换分区；想用就补上第三个值。所有项目共用电脑的交换分区，电脑没开的话，这个值不起作用。

## 在项目里

- 代码在 `/home/dev/project`。
- 要推送到 GitHub，在项目的 Orca 终端里运行 `gh auth login`，只对这一个项目有效。用一个只能访问这一个仓库的 GitHub token 更安全。
- `./box apt shop postgresql-client` 装 Ubuntu 软件，会重启项目。不要了就从 `projects/<name>/apt` 里删掉，再运行 `./box up`。
- 装好了 pnpm、中文和 emoji 字体，还有 Playwright 1.66.1 用的 Chromium（`channel: "chrome"` 也是它），以及处理 PDF 的 `pdftotext`、`pdfinfo` 和 `pdftoppm`。别的 Playwright 版本，运行 `npx playwright install chromium`。直接运行 Chromium 要加 `--no-sandbox`。
- `./box allow shop 192.168.1.20:3306` 允许项目访问一个内网地址，末尾加 `off` 是取消。
- Orca 插件在项目里用 `orca plugin` 管理。后台程序和钩子能用，面板不显示。插件能做项目里 AI 能做的一切，只装信得过的。
- 用 `./box add` 建的项目，有了 opencode 登录就会有一个叫 `waiter` 的 bot，它接待来访者，去问别的 bot。`./box bot shop` 列出模版，`./box bot shop waiter` 在运行着的项目里建它。只想让它问其中几个 bot，就把名字写进 `~/.orca/bots/waiter/may-ask.txt`，一行一个。
- 在网页里，新 bot 默认用 claude，没有就用 codex，哪怕只有 opencode 登录。每个浏览器在 Settings → Agents → Default agent 里选一次 OpenCode，或者新建 bot 时单独选。
- 每个打开的 opencode 聊天约占 270 MB，8 GB 大约能开 25 个。闲置 30 分钟的聊天 Orca 会停掉，再来消息时接着聊。

## 登录

```
./box login claude A
./box login codex A
./box login opencode A
./box use shop codex B
./box accounts
```

`A` 是账号名，第二个账号用 `B`。新项目的每种工具都用 `A`。`./box ls` 里的 `-` 表示这个项目没有这种工具的登录。要更新登录，就再运行一次 `login`。登录和 `./box use` 在下一次请求时生效。Orca 只提供有登录的工具，新增的工具要重启项目才出现，`box` 会说。

请在你自己的终端里运行，不要把 token 或 key 发到聊天里，也不要写在命令后面。没做完的登录什么都不改。登录存在账号文件夹里（`claude/A/oauth_token`、`codex/A/auth.json`、`opencode/A/auth.json`），只有你能读。不要让 AI 去读。

- **claude**：打开它显示的网址，把网页给的代码贴回来。claude 会显示一个 token（`sk-ant-oat...`），复制它，再粘贴一次，按两下回车。这个登录可以在几台电脑上用。
- **codex**：打开它显示的网址，输入代码。每台电脑单独登录，因为复制的 `auth.json` 在另一份更新以后就作废。botbox 不会更新它；`./box accounts` 里快到期或写着 `EXPIRED` 时，再登录一次。
- **opencode**：用 OpenCode 自己的服务，Zen（按量付费）或 Go（订阅）。先输入是哪一种，再粘贴在 https://opencode.ai/console 建的 API key，粘贴时什么也不显示。在 Zen 和 Go 之间换了以后，要重启项目，已有的 bot 和聊天要重新选模型。别的服务商锁定了，因为代理不支持。

## 用量和限额

```
./box usage
./box usage shop
./box limit shop
./box limit shop cost 200
./box limit shop claude 20m
./box limit shop traffic 50g
./box limit shop traffic off
```

- 限额都按自然月算。`cost` 是美元，claude、codex 和 opencode 合计。`claude`、`codex` 和 `opencode` 是 token 数，`traffic` 是字节数。k、m、g 是千、百万、十亿。`off` 是取消限额。
- token 算的是没走缓存的输入，加写缓存和输出。读缓存写在括号里，不算。`cut off` 是中途断掉的回答次数，它们实际用得比显示的多。
- 流量只算项目自己访问外网的部分，收和发都算，和 AI 服务的对话也算。不算的有：别人或你自己打开 Orca 网页和 `./box port` 开的端口、用 `./box allow` 放行的内网地址，以及项目内部的通信。
- 2026 年 12 月 28 日之前的版本算的是项目网络连接上的全部流量，连 Orca 网页也算在内。更新文件并运行 `./box up` 后，才开始按新办法算。以前的数字不会改，所以第一个月可能偏多；如果项目因此到了限额，把当月的限额调高就行。
- token 或费用超了，工具会说明原因，其他照常。限额在每次请求前检查，所以最后一次可能超出一点。流量超了，项目不能上网，`allow` 的地址也不通，但 Orca 和 AI 工具照常。调高限额马上恢复，新的一个月在一分钟内恢复，都不用重启。
- 费用按公开的 API 标价折算。用订阅的（claude、codex、OpenCode Go），这是等价金额，不是账单。claude 的联网搜索算在内，codex 的联网搜索和图片不算。opencode 会自己报价；回答中途断掉时，`box` 按字节数估算。
- 价格在 `prices.json`，里面有来源和日期。改完运行 `./box up`，已经算好的金额不变。没有标价的模型按那一家最贵的算，`box` 会提醒你补上。
- `./box accounts` 里的 `5h 34% (04-28 09:59)` 是 5 小时额度用了 34%，在这个时间重置。OpenCode Zen 是预付费，余额只在它的网页上看得到。
- 数字存在 `usage/` 里，项目看不到，也不进备份。删掉的项目还会列出来，写着 `(deleted)`。

## 磁盘上限

```
./box limit shop disk 50g
./box limit shop disk off
```

- 项目的 `/home`、`/tmp` 和 `/var/tmp` 在它自己的一块虚拟磁盘上。满了，项目里的程序会收到 `No space left on device`，别的项目不受影响。系统的其他部分只读。`/tmp` 每次启动时清空。
- `./box ls` 显示已用和大小，满了写 `FULL`。磁盘全满时 Orca 可能启动不了；加大以后几秒钟恢复。
- 加大马上生效。减小或 `off` 要停下项目，把全部文件复制一遍，要放得下两份。放不下就什么都不改。
- 恢复备份时，磁盘和原来一样大。放不下就自己给大小：`BOX_DISK=100g ./box add shop2 backups/<file>.tgz`。
- 磁盘用多少占多少，所以全部加起来可以超过实际的空间，`box` 会警告。Docker 自己的磁盘满了，所有项目都会出错。
- 有磁盘上限的项目，文件都在 Docker 的卷 `botbox-disk` 里，由同名的容器挂上。这两个都不要删。改名 botbox 以前装的，这些名字都以 `projectbox` 开头，更新后不变。

## 端口

```
./box port shop 8900
./box port shop
./box port shop 8900 off
```

- 项目里的服务平时只有项目里面能访问，所以几个项目可以用同一个端口。包里的 `ports` 不会打开端口，只有 `./box port` 会。
- 打开以后，项目里 8900 端口上的服务，在这台电脑上是 `127.0.0.1:8900`。设了 [`BOX_LISTEN`](#设置)，就改在那个地址上，能连到那个地址的人都能连到这个服务；服务自己不要登录，就没有登录。别的项目进不来。
- 服务只听 127.0.0.1 就行。开和关都不重启。设置一直保留，直到 `off` 或 `./box rm`。
- 转发的是原样的 TCP，所以服务看得到输入的域名。没有另外加 HTTPS，`BOX_URL` 在这里也不起作用。
- 两边端口号相同，从 1024 起。已经在用的端口和 18101 到 18200（给 Orca 的）会拒绝。
- 从备份恢复的项目没有打开的端口。这些访问不算进项目的流量限额。

## 给程序用的项目列表

`./box ls --json` 打印一个 JSON 对象，以后可能增加字段。

```
{"projects":[{"name":"shop","state":"running","address":"127.0.0.1","port":18101,"url":"http://127.0.0.1:18101","blocked":[]}]}
```

- `state` 有：`running`（Orca 已应答）、`starting`（容器在运行，Orca 还没应答）、`stopped`（你停的）、`exited`（意外停的或容器不见了，`./box up` 能修好）、`unfinished`（正在新建，或建到一半断了）。备份、升级和改磁盘时，可能短暂显示 `exited`。
- `address` 和 `port` 是这台电脑访问项目用的。`url` 是链接里的地址，不含配对码。运行它的程序要有和你一样的 `BOX_URL`，否则拿到的是没有它时的地址。
- `blocked` 是这个月已经用完、正在拦着的限额，名字和 `./box limit` 里的一样：`claude`、`codex`、`opencode`、`traffic`、`cost`。比如 `["cost"]`，没有就是 `[]`。
- 没有项目时列表是空的。Docker 没应答时，退出码不是 0，标准输出是空的。
- 很快，可以每几秒运行一次，也不等别的命令。不含链接、密钥和账号。新建项目时，`port` 可能有一瞬间是 `null`。

## 搬到另一台电脑

1. 在旧电脑上运行 `./box backup shop`，把 `backups/` 里的文件复制过去。
2. 在新电脑上运行 `./box add shop <file>.tgz`。文件、对话、Orca 设置和内存、CPU、磁盘上限都在，`./box apt` 装的软件会重新装。地址和链接是新的，费用和流量限额是默认值，用量、打开的端口和 token 限额不带过去。
3. 处理器不同时，比如从 Apple 芯片到 x86，编译过的程序要重新装。在项目里运行下面的命令，会列出它们在哪些文件夹；从 x86 到 arm64，把 `\xb7` 换成 `\x3e`：

```
python3 -c 'import os
for d, _, fs in os.walk(os.path.expanduser("~")):
    for p in (os.path.join(d, f) for f in fs):
        try: h = os.path.isfile(p) and not os.path.islink(p) and open(p, "rb").read(20)
        except OSError: h = b""
        if h and h[:4] == b"\x7fELF" and h[18:20] == b"\xb7\x00": print(d); break'
```

4. 删掉 `node_modules` 和 `.venv` 重新装，编译出来的文件夹重新编译，下载的浏览器重新下载。都处理完，这条命令就什么也不打印。
5. 确认都能用以前，留着旧项目，但不要两边同时用。对话不会合并。

## 各平台

| | Mac | Windows | Linux |
|---|---|---|---|
| Docker | Docker Desktop | WSL2 的 Ubuntu 里的 Docker | Docker Engine |
| 处理器 | Apple 芯片；Intel 没测过 | x86 | x86 或 arm64；还没测过 |
| 重启以后 | 登录，打开 Docker Desktop | 登录，要有东西启动 WSL | 自己恢复 |

登录在 `accounts/` 里，它可以是指向别处的软链接；也可以用 `BOX_ACCOUNTS` 换一个文件夹。

### Mac

所有项目共用 Docker Desktop 的内存和磁盘，在它的设置里调，也可以在那里选登录时自动打开。打开以后，没有停掉的项目自己恢复。

### Windows

- 登录 Windows 以后，要有东西启动 WSL。在任务计划程序里建一个登录时运行的任务，它也让 WSL 一直开着：`wsl.exe -d Ubuntu -u root -- sleep infinity`。笔记本要去掉“只有使用交流电源时才启动”。运行过 `wsl --shutdown` 以后，打开一次 Ubuntu。
- 整个 Ubuntu 是 Windows 盘上的一个文件，用到时变大，不会变小，Ubuntu 里显示的剩余空间不准。Windows 盘剩不到 10 GB 时 `box` 会警告。它看的是 C 盘；别的盘就设 `BOX_DRIVE=/mnt/d`。
- `BOX_LISTEN` 写的是 Ubuntu 的地址，不是 Windows 的，除非 WSL 用镜像网络模式。Windows 自己总能访问 `127.0.0.1`。要给别的设备用，就在 Windows 里转发端口或运行反向代理，再设 `BOX_URL`。

### Linux

- Debian 12 自带的 Docker 太旧。在它和别的发行版上，从 https://docs.docker.com/engine/install/ 装 Docker。
- Docker 开放的端口在 `ufw` 的规则之前就通了。服务器有公网地址时，`BOX_LISTEN=0.0.0.0` 会把项目开放到公网。
- 服务器没有屏幕时，在自己的电脑上[通过 SSH](#链接) 打开链接。
- rootless Docker、Podman 和开了用户命名空间的 Docker 不能用，因为磁盘上限要真正的挂载。

## 设置

写在命令前面，如 `BOX_MIRROR=cn ./box up`；要长期用，就把 `export BOX_MIRROR=cn` 写进 `~/.profile`。

| 设置 | 意思 |
|---|---|
| `BOX_LISTEN` | Orca 和 `./box port` 的端口在这台电脑的哪个 IPv4 地址上监听；不设是 `127.0.0.1`，`0.0.0.0` 是所有地址。建容器时生效：改了以后运行 `./box up`，并一直设着，因为下次不带它运行 `./box up` 会回到 `127.0.0.1` |
| `BOX_URL` | 链接里不写上面的地址，改写这个：`https://box.example.com`，后面加每个项目的端口；或 `https://{name}.example.com`，换成项目的名字。马上生效 |
| `BOX_MIRROR=cn` 或 `official` | 从中国的镜像站或官方源下载程序。不设的话，`box` 自己测一次哪边快，下载连着失败两次就换另一边。Docker Hub 和 GitHub 总是要能连上 |
| `BOX_DRIVE=/mnt/d` | Ubuntu 所在的 Windows 盘 |
| `BOX_MEMORY`, `BOX_CPUS`, `BOX_SWAP`, `BOX_DISK`, `BOX_COST`, `BOX_TRAFFIC` | 新项目的上限，例如 `8g`, `2`, `8g`, `30g`, `200`, `50g` |

`BOX_LISTEN` 的地址如果在 Docker 启动以后才有，比如 VPN 的，电脑重启后要运行一次 `./box up`。
