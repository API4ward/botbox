# botbox

[English](README.md) | 简体中文 · [快速开始](#快速开始) · [文档](#文档)

**botbox 让你在自己的电脑或服务器上提供 agent 服务（agents as a service）：在 Orca 里开发 bot，部署到 Docker 上，持续运行。**

- **一切装进一个 Docker 运行环境**：bot、代码、环境，和还要填什么的清单，都在一个文件里。导入时先检查，缺什么一次说全，再动手建。
- **灵活管理 AI 账号和用量**：每个账号登录一次，一条命令就能给项目换账号；还剩多少额度、每个项目用了多少，随时能查，也能设每月上限。

<picture>
  <source media="(max-width: 600px)" srcset="docs/assets/botbox-narrow.zh-CN.svg">
  <img src="docs/assets/botbox.zh-CN.svg" width="100%" alt="左边：在 Orca 里开发，再部署。shop.box 里有 bots、code、environment 和 needs，用 ./box import 导入 Docker；backup.tgz 用来搬走整个项目。中间：agent 服务跑在你的 Docker 里，这里是两个互相隔离的项目，各有 Orca、一组 bot、代码、工具和服务；shop 使用 claude B，blog 使用 codex A。登录代理加上登录、统计用量、检查限额。右边：你的 AI 账号 claude A、claude B、codex A、opencode A，登录一次，所有项目都能用。">
</picture>

botbox 目前基于 [Orca](https://github.com/stablyai/orca)：你在 Orca 里开发 bot，每个项目里也各运行一个 Orca。

## 部署后得到什么

- **持续运行。** 项目出错退出后会自己重新启动；电脑重启后，Docker 一起来它就起来，Mac 和 Windows 上要[先登录系统](docs/usage.zh-CN.md#各平台)。用 `./box stop` 停掉的，会一直停着。
- **服务跟着启动。** 包里的 `start.sh` 在项目每次启动时运行，例如启动价格服务或网页。
- **在浏览器里和 bot 对话**，用 Orca 桌面版也行。`./box link shop` 打印链接。它打开这个项目的 Orca，里面的东西都能看到；每个链接用一次。
- **前面可以接你自己的网页或程序。** 现在没有现成的 HTTP 接口可以向 bot 提问，要由项目里的代码通过 Orca 的命令行来接；再用 `./box port shop 8900` 在这台电脑上打开它的端口。
- **随时知道情况。** `./box ls` 看状态，`./box check shop` 检查导入的项目，`./box usage` 看用量。

**botbox 负责的**是托管和管理 bot 的运行环境：容器、AI 账号、用量和限额、备份，和每个项目的 Orca 访问入口。它不是云端服务：bot 在你自己的电脑上、用你自己的账号运行，电脑开着才能用。

## 多个 AI 账号，在一处管理

**麻烦在哪里。** 你有好几个 Claude、Codex 或 OpenCode 的套餐。一个用完了，就要退出，换另一个登录，过后再换回来。哪个项目用了多少，说不清楚。某个项目跑得太多，还会把大家共用的额度用光。

用 **botbox**，每个账号只登录一次，以后只要说哪个项目用哪个账号：

| 想做什么 | 命令 | 结果 |
|---|---|---|
| 加一个账号 | `./box login claude B` | 这台电脑上的项目都能用它 |
| 给项目换账号 | `./box use shop claude B` | 下一次请求就生效，不用重启 |
| 看还剩多少 | `./box accounts` | 每个账号的额度用了多少、什么时候重置、哪些项目在用 |
| 看谁用了多少 | `./box usage`<br>`./box usage shop` | 今天、7 天和本月的 token、费用和流量；单看一个项目时，按账号和模型分开列 |
| 不让一个项目用太多 | `./box limit shop cost 100` | 一个月满 100 美元，就拒绝它的 AI 请求，其他项目照常 |

- 什么时候换账号由**你**决定，botbox 不会自动换。
- 有两种情况要重启项目，`box` 会说：一种工具第一次有了登录，或者 OpenCode 在 Zen 和 Go 之间切换。后一种还要给 bot 重新选模型。
- 费用按公开的 API 标价折算。用订阅时，它表示同样的用量按 API 要花多少钱，不是你的账单。
- 能看额度的是 Claude、Codex 和 OpenCode Go，显示的是服务最近一次报告的数字。OpenCode Zen 是预付费，余额只在它的网页上看得到。
- 上限是给项目设的，不是给账号设的。新项目默认每月 200 美元。最后一次请求可能超出一点。
- 真正的登录密钥不进项目，由项目外面的代理加到每次请求上。

详细说明：[登录](docs/usage.zh-CN.md#登录)、[用量和限额](docs/usage.zh-CN.md#用量和限额)。

## 换台电脑，bot 照样能跑

**麻烦在哪里。** 你在 Orca 里设计好了一套工作流，由几个 bot 分工完成。现在要搬到另一台电脑，或者同事也想用。只发 `SOUL.md` 不够：先是缺 bot 要调用的代码，接着缺程序、缺环境变量、缺登录，最后发现它要问的另一个 bot 也不在。报一次错，才知道缺一样。

用 **botbox**，工作流依赖的四样东西都有着落：

| 依赖什么 | botbox 怎么处理 |
|---|---|
| **订阅** | 包里没有登录。每个人登录自己的账号，用自己的额度 |
| **代码** | 就在包里。`init.sh` 做准备，`start.sh` 跟着项目启动服务，`check.sh` 检查能不能用 |
| **环境** | 每个项目都有 Ubuntu、Orca、Claude Code、Codex 和 OpenCode，还要别的程序就写进包里的 `Dockerfile`。密码等变量只写名字，由新主人填 |
| **其他 bot** | 包里列出整组 bot，导入时逐个建好并检查 |

**打包。** 在 Orca 里用[导出插件](plugin/README.zh-CN.md)选好 bot，它会找出相关的代码，提醒你漏选的 bot，写成 `.box` 文件。bot 的记忆不会带走；像是有密钥的文件，由你决定带不带。

**使用。** 在另一台电脑上：

```
./box import shop.box --env env.yaml
./box check shop
```

导入时，先一次列出缺的值、缺的登录，名字被占用了也会说，这时什么都还没建。然后才建项目，并检查 bot、脚本和服务。以后随时可以用 `check` 再查一遍。同一个包可以换名字导入多份，如 `./box import shop.box shop2 --env env.yaml`，每份都是单独的项目，有自己的链接和限额。

**搬走或备份整个项目**，连同对话和记忆：

```
./box backup shop
./box add shop <file>.tgz
```

备份里没有 AI 账号的登录，但有项目自己的密码，所以不要给别人。新电脑的处理器类型不同时，[有些程序要重新安装](docs/usage.zh-CN.md#搬到另一台电脑)。

**项目之间互相隔离。** 每个项目有自己的容器、文件，和内存、CPU、磁盘上限。除了[已知的漏洞](docs/security.zh-CN.md)，它访问不了其他项目，也访问不了你电脑上的其他东西。同一个项目里的 bot 互相协作。

## 快速开始

要有 Docker 26 或更新，和 Claude、Codex 或 OpenCode 的账号；示例用的是 OpenCode（Zen 或 Go）。打开终端，进到 botbox 文件夹：

```
./box login opencode A
echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
./box import examples/fruit-shop.zh-CN --env env.yaml
```

第一次还要构建镜像，要几分钟，占约 5 GB 磁盘。缺了什么程序，`./box` 一开始就会说，并写出怎么装。

示例是一家小水果店：一个 bot 接待来访者，一个 bot 知道价格，还带着一个价格服务。最后会看到下面这些，和一个用浏览器打开项目的链接：

```
ok      values: SHOP_PASSWORD, SHOP_CITY
ok      bot waiter, model: opencode/claude-haiku-5-5
ok      bot 水果店员, model: opencode/claude-haiku-5-5
ok      init.sh
ok      start.sh
ok      check.sh
fruit-shop-zh is ready to use: everything was checked
```

它是怎么做成、怎么运行的，见带动图的[示例讲解](examples/fruit-shop.zh-CN/README.md)。

第二个示例是[黄金分析和 MT5 模拟交易](examples/gold-mt5.zh-CN/README.md)：一个 bot 分析黄金，另一个在 MetaTrader 5 的模拟账号上交易。它要 Intel 或 AMD 处理器。

<details><summary>Mac（Apple 芯片）</summary>

装 [Docker Desktop](https://docs.docker.com/desktop/setup/install/mac-install/) 并打开。macOS 15 以前的还要运行 `brew install jq`。
</details>
<details><summary>Windows</summary>

用 WSL2 里的 Ubuntu，Docker 装在 Ubuntu 里，不是 Docker Desktop。`/etc/wsl.conf` 的 `[boot]` 下面要有 `systemd=true`。botbox 文件夹放在 Ubuntu 里，不要放在 `/mnt/c`。运行下面两行，然后关掉 Ubuntu，重新打开：

```
sudo apt update && sudo apt install docker.io docker-buildx jq
sudo usermod -aG docker $USER
```
</details>
<details><summary>Linux（还没测过）</summary>

Ubuntu 22.04、24.04 或 Debian 13 上运行下面两行，然后退出，重新登录。`docker` 组里的用户等于有 root 权限。

```
sudo apt update && sudo apt install docker.io docker-buildx jq curl git openssl bsdextrautils
sudo usermod -aG docker $USER
```
</details>

**或者让你的 agent 来装。** 在 botbox 文件夹里打开 Claude Code 或 Codex，对它说：*“在这台电脑上装好 botbox，并导入示例包。照 AGENTS.md 做。”*

## 常用命令

| 命令 | 作用 |
|---|---|
| `./box add shop` | 新建空项目；后面加 git 地址或文件夹，就把它复制进去 |
| `./box import fruit-shop.box --env env.yaml` | 用一个包建项目：文件、文件夹、https 网址或 GitHub |
| `./box ls` | 列出项目：状态、地址、账号、内存、磁盘 |
| `./box link shop` | 再打印一个链接，给另一个浏览器或设备用 |
| `./box stop shop`, `./box start shop` | 停止、启动 |
| `./box backup shop` | 全部存到 `backups/`；恢复用 `./box add shop2 backups/<file>.tgz` |
| `./box rm shop` | 先备份，再删除 |
| `./box up` | 更新：用新的 botbox 文件盖掉旧的，留着 `accounts/`、`projects/`、`backups/` 和 `usage/`，再运行它 |

只运行 `./box` 会列出全部命令。

自己做包：把文件放进一个文件夹，运行 `tar -czf fruit-shop.box -C fruit-shop .`，见[包的格式](docs/format.zh-CN.md)。包里的 Dockerfile 和脚本会在你的电脑上运行，**只导入信得过的人给的包**。

## 文档

- [使用说明](docs/usage.zh-CN.md)：登录、限额、磁盘、端口、搬到另一台电脑、各平台要注意的
- [包的格式](docs/format.zh-CN.md)：`.box` 里放什么，怎么从网址导入
- [保护了什么，没保护什么](docs/security.zh-CN.md)：项目的边界在哪里，有什么漏洞
- [设计](docs/design.zh-CN.md)：怎么实现的，为什么这样做
- [AGENTS.md](AGENTS.md)：给 AI agent 看的安装步骤（英文）

## 许可证

botbox 用 [MIT 许可证](LICENSE)。构建镜像时会下载 Orca、Claude Code、Codex、OpenCode、Chromium 等程序，它们各有自己的许可证。
