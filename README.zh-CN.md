# botbox

[English](README.md) | 简体中文 · [快速开始](#快速开始) · [文档](#文档)

**botbox 是 bot team 的运行环境：把你在 Orca 里设计好的工作流分享出去，也把别人分享的用起来。**

<picture>
  <source media="(max-width: 600px)" srcset="docs/assets/botbox-narrow.zh-CN.svg">
  <img src="docs/assets/botbox.zh-CN.svg" width="100%" alt="Orca 里由几个 bot 协作完成的工作流，打包成一个 .box 文件，里面有 bots、code、environment 和 needs。在另一个人的电脑上，./box import 把它变成一个隔离的项目，里面是 Orca、同一组 bot、代码和服务；经项目外面的登录代理使用他自己的订阅，用浏览器打开。">
</picture>

这里的工作流，是由一组 bot（bot team）分工协作完成的工作。botbox 目前基于 [Orca](https://github.com/stablyai/orca) 平台。

打包自己的工作流，用 [Orca 插件](plugin/README.zh-CN.md)：选好 bot，它会找出相关的代码，写成 `.box` 文件。记忆和密钥留在你的电脑上。

## 用起来是这样

`examples/fruit-shop` 里的包是一家小水果店，用中文写的：一个接待来访者的 bot，一个知道价格的 bot，和它要查的价格服务。输出有删减。

```
$ echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
$ ./box import examples/fruit-shop --env env.yaml
building the image of fruit-shop, which can take some minutes
ok      values: SHOP_PASSWORD, SHOP_CITY
ok      bot waiter, model: opencode/claude-haiku-5-5
ok      bot 水果店员, model: opencode/claude-haiku-5-5
ok      init.sh
ok      start.sh
ok      check.sh
fruit-shop is ready to use: everything was checked
Paste this link in Orca: Settings → Remote Orca Servers → Add Server.
orca://pair?code=...
Or open it in a browser:
http://127.0.0.1:18101/web-index.html#pairing=...
$ curl -s http://127.0.0.1:8900/prices
{"city": "Shanghai", "unit": "yuan per kg", "prices": {"apple": 6.5, "banana": 3.8, "watermelon": 2.2}}
```

用浏览器打开链接，两个 bot 就在 Orca 里。它是怎么做成、怎么运行的，见带动图的[示例讲解](examples/fruit-shop/README.zh-CN.md)。

## 为什么用 botbox

你在 Orca 里设计好了一套工作流，由几个 bot 分工完成。接下来的问题是：怎么分享给别人，别人拿到后怎么用起来？只发 `SOUL.md` 不够。分享一套工作流，会卡在四个地方：订阅、代码、环境，和它依赖的其他 bot。

### 订阅：各用各的

bot 用的是你的登录，而登录不能送人。包里没有登录。对方在自己的电脑上登录一次，所有项目都通过一个代理使用它，token 本身不进项目。可以换账号，也可以给每个月的费用设上限。

```
./box login codex B
./box use fruit-shop codex B
./box limit fruit-shop cost 100
```

### 代码：跟着 bot 一起走

要查价格服务的 bot，没有那个服务就没用。代码放在 `code/` 里一起带走。`init.sh` 做一次准备，`start.sh` 跟着项目启动服务，`check.sh` 检查它们能不能用。

```
fruit-shop/
  box.json
  Dockerfile
  init.sh  start.sh  check.sh
  bots/fruit/
  code/shop-api/
```

### 环境：每台电脑上都一样

“在我这里能跑”帮不了对方。每个项目是一个 Ubuntu 容器，装好了 Orca、Claude Code、Codex 和 OpenCode，还要什么就写进包里的 Dockerfile。

```
FROM botbox
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends sqlite3
```

### 其他 bot：整组不拆散

`waiter` 靠问 `fruit` 来回答来访者，单独一个什么也不知道。包里列出全部 bot，导入时逐个建好并检查。只有新主人知道的值，比如密码，写在 `needs` 里；bot 读得到这些值。

```
{ "format": 1, "name": "fruit-shop", "bots": ["waiter", "fruit"], "code": ["shop-api"], "ports": [8900],
  "needs": [ { "name": "SHOP_PASSWORD", "for": "password for changing prices" } ] }
```

### 不同在哪里

- 分享的是一整套工作流和完成它的 bot team，不是单个 bot。
- 导入前先说缺什么，这时什么都还没建；装好以后检查每一项能不能用。
- 工作流在对方自己的电脑上跑，用对方自己的订阅，bot 看不到真正的登录密钥。（用 Orca 自带的 **Who can ask**，别人的请求是[在你的电脑上、用你的权限运行](https://www.onorca.dev/docs/bots)的。）
- 项目之间隔离，同一个项目里的 bot 互相协作。

## 快速开始

要有 Docker 26 或更新，和 Claude、Codex 或 OpenCode 的账号；示例用的是 OpenCode（Zen 或 Go）。打开终端，进到 botbox 文件夹：

```
./box login opencode A
echo 'SHOP_PASSWORD: apple-pie-42' > env.yaml
./box import examples/fruit-shop --env env.yaml
```

第一次还要构建镜像，要几分钟，占约 5 GB 磁盘。缺了什么程序，`./box` 一开始就会说，并写出怎么装。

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

只运行 `./box` 会列出全部命令。链接等于密码，不要转给别人。

自己做包：把文件放进一个文件夹，运行 `tar -czf fruit-shop.box -C fruit-shop .`，见[包的格式](docs/format.zh-CN.md)。包里的 Dockerfile 和脚本会在你的电脑上运行，**只导入信得过的人给的包**。

## 文档

- [使用说明](docs/usage.zh-CN.md)：登录、限额、磁盘、端口、搬到另一台电脑、各平台要注意的
- [包的格式](docs/format.zh-CN.md)：`.box` 里放什么，怎么从网址导入
- [保护了什么，没保护什么](docs/security.zh-CN.md)：项目的边界在哪里，有什么漏洞
- [设计](docs/design.zh-CN.md)：怎么实现的，为什么这样做
- [AGENTS.md](AGENTS.md)：给 AI agent 看的安装步骤（英文）

## 许可证

botbox 用 [MIT 许可证](LICENSE)。构建镜像时会下载 Orca、Claude Code、Codex、OpenCode、Chromium 等程序，它们各有自己的许可证。
