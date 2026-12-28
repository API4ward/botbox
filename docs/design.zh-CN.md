# 设计

[English](design.md) | 简体中文

目标：在自己的电脑或服务器上提供 agent 服务（agents as a service）。在 Orca 里开发的 bot，部署到 Docker 上持续运行。这样一组 bot 还要容易分享，换一台电脑也容易用起来，不带原主人的登录，也不用手工配置。botbox 目前基于 Orca 平台。

## 组成

```
box                 the command, a bash script on the host
platform.sh         everything that differs between Mac, Windows and Linux
Dockerfile, rootfs  one image for all containers
accounts/           the logins
projects/<name>/    settings of one project
usage/              what was used, and the limits
```

`box` 建这些容器，都用同一个镜像：

- 每个项目一个，里面是 Orca 和 AI 工具；
- `botbox-proxy`，保管登录；
- `botbox-disk`，挂上各项目的磁盘；
- `./box port` 打开的每个端口一个小容器。Docker 只能在新建容器时发布端口，这样项目就不用重启。

**为什么一个项目一个容器。** 一个 team 里的 bot 要用同样的文件和服务，还要能互相找到，所以放在同一个容器里，它们之间不做隔离。项目之间以容器为界。Orca 在容器里作为服务运行，你打开它的网页。

**为什么是 bash 脚本。** 电脑上没有我们自己的程序要一直运行。容器跟着 Docker 启动，状态都在普通文件里。

## 登录代理

项目里的程序用项目自己的钥匙向代理发请求。代理查这个项目用哪个账号，加上真正的登录，再转发出去。所以：

- 真正的登录不进项目，包里也带不走；
- 换账号或更新登录，下一次请求就生效，不用重启；
- 代理看得到回答，所以能数 token 和费用，并执行限额。项目碰不到这些数字。

代理不更新 codex 的登录。更新一次，旧的就作废，同一个登录在两台电脑上会互相弄掉线。

在项目里，claude、codex 和 opencode 用属于 root 的设置锁定到代理。登录、退出和更新的命令都挡住了。

## 网络

每个项目里有一道防火墙，只放行代理和用 TCP 访问的公网。内网地址、别的项目和这台电脑都不通。UDP 关掉，因为它能绕过 Clash 给 Docker 的规则。容器里一个以 root 运行的程序每分钟向代理报一次流量，流量限额就靠它。计数由防火墙用一张单独的表来做，只在容器启动时设置一次：算项目主动连外网的连接，以及到代理的连接；给访问者的回应和内网地址不算。计数设置不成，项目就不会启动。

项目和打开的端口监听在 `127.0.0.1`，或者主人用 `BOX_LISTEN` 指定的地址；网络上的其他东西 `box` 都不设置。建容器时，地址写进 `projects/<name>/listen`，所以链接和防火墙看的是实际的情况。监听在别的地址时，Linux 让容器看到访问者自己的地址，而不是 Docker 网络网关的地址。这时防火墙只挡同一网络里的其他容器，并且不让项目访问那个地址。

项目里的用户 `dev` 没有办法变成 root，也没有内核权限。claude 和 codex 的对话记录出现以后，很快就设成只能增加。

## 磁盘和配额

Docker 的卷没有一种到处都能用的磁盘上限。所以每个项目有一个装着 ext4 文件系统的文件，挂在它的 Docker 卷上面，由内核执行上限。挂好的磁盘不依赖 `botbox-disk` 继续运行；Docker 重启以后，由这个容器重新挂上全部磁盘，项目会等它。磁盘以外的地方都是只读。

挂载需要的权限，项目都没有。所以由一个单独的容器来做，项目碰不到它。

## 镜像和更新

- Orca、claude、codex 和 opencode 的版本固定在 `Dockerfile` 里，自动更新是关掉的。botbox 版本相同，工具就相同。要用更新的版本，改那里的版本号，再运行 `./box up`；校验值怎么查写在注释里。
- `Dockerfile` 或 `rootfs/` 变了，`./box up` 才构建镜像；镜像或选项变了的容器才换掉。新容器建好以后才删旧的。文件、对话和设置在卷里，都保留。
- Docker 里的名字以 `botbox` 开头。`projects/` 文件夹新建时，名字写进 `projects/.prefix`。用过的文件夹里没有这个文件，就是改名以前装的，`box` 继续用 `projectbox`，什么都不用搬。这样不用去问 Docker，那里可能有名字相近的别的东西。
- `./box apt` 的软件和导入的包里的 Dockerfile，会做成上面的第二层镜像，更新以后重新构建。
- 镜像在你的电脑上构建。它会下载 Orca、Claude Code、Codex、OpenCode、Chromium 等程序，它们各有自己的许可证，不在这个仓库里。

## bot 模版和导入

模版是一个文件夹，里面有 `template.json`（bot 的用途、agent 和模型）和 `SOUL.md` 这类文件。镜像自带的在 `rootfs/opt/box/bots/`，包可以带自己的。要往镜像里加一个，就在那里放一个文件夹，再运行 `./box up`。

Orca 只让主人新建 bot。所以项目里有一个脚本，像主人的手机那样和 Orca 配对，建好 bot，马上取消配对。

`./box import` 的顺序：

1. 取得包。会通到包外面的压缩包和链接都拒绝。
2. 能检查的都先检查：格式、bot、代码、Dockerfile、值、登录和名字。错误一次说全，这时什么都还没建。
3. 像 `./box add` 那样建项目，构建它的镜像，启动。
4. 建 bot，运行 `init.sh`，再是 `start.sh` 和 `check.sh`，逐项打印结果。

第 4 步以前出错，或任何时候按 Ctrl-C，全部删掉。第 4 步里检查没通过，项目留着，好让人修，再用 `./box check` 接着做。

构建包里的 Dockerfile 时，看不到包里的文件。下次更新时它们可能已经不在了，项目就没法重新构建。所以代码放在项目的磁盘里。

`waiter` 是给和陌生人说话的 bot 用的模版。它只有列出别的 bot 和问其中一个这两个工具，来访者没法让它运行什么。见[保护了什么，没保护什么](security.zh-CN.md)。

## 平台差异

- **Mac**：Docker Desktop 在虚拟机里运行 Linux。代理在那里以 `nobody` 的身份就能读登录，因为 Docker Desktop 让谁都能读 Mac 的文件。
- **Windows**：全部在 WSL2 的 Ubuntu 里运行，Docker 也在里面。剩余空间的检查用 Windows 那边的。不用 Docker Desktop。
- **Linux**：和 WSL2 里是同样的代码，只是没有 Windows 那部分。还没测过。

## 测试

`tests/host.sh` 测 `box` 在电脑上做的事，用替身代替 Docker 和网络，不到一分钟。`tests/run.sh` 用 Docker、假账号和假的 AI 服务测其余的。后面写上组名就只跑这几组，例如 `tests/run.sh import`：

| 组 | 测什么 |
|---|---|
| `projects` | 登录不进项目、项目之间的隔离、账号、转发的端口、备份、`rm`、`up` |
| `limits` | 用量、费用和流量的统计，以及它们的限额 |
| `disks` | 磁盘限额、磁盘写满、Docker 重启 |
| `bots` | 模版 `waiter`，以及导入 bot 时被中断 |
| `import` | 用示例测 `./box import` 和 `./box check` |

平时改动只跑 `tests/host.sh` 和相关的一组，发布前才完整跑一次 `tests/run.sh`。只测会让人丢数据、泄露登录、多花钱、破坏项目隔离的问题，以及导入和导出能不能用；不测文字措辞、极少见的情况和实现细节。导出插件有自己的测试：在 `plugin/` 里运行 `orca plugin test .`。

各给自己的 `BOX_PREFIX`、`BOX_NET` 和 `BOX_PORT`，几份可以同时跑。
