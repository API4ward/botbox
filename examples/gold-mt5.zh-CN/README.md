# gold-mt5：黄金分析和 MT5 模拟交易

[English](../gold-mt5/README.md) | 简体中文

两个 bot：`buffett`（巴菲特）用真实价格分析黄金，`trader`（交易员）在 MetaTrader 5（MT5）的模拟账号上交易。这个示例说明怎样把一个 Windows 程序和别人的 skill 装进一个包。包的写法见 [fruit-shop](../fruit-shop.zh-CN/README.md)，这里只讲不一样的地方。

**只用模拟账号，里面是虚拟的钱。** 这是示例，不是投资建议。

[导入](#1-导入) · [试一试](#2-试一试) · [怎么做成的](#3-怎么做成的) · [黄金数据和 UZI-Skill](#4-黄金数据和-uzi-skill) · [限制](#限制) · [试过什么](#试过什么)

## 1. 导入

要有 [botbox](../../README.zh-CN.md#快速开始)、一个 OpenCode **Go** 登录（`./box login opencode A`），和一台 **Intel 或 AMD 处理器**的电脑。

```
./box import examples/gold-mt5.zh-CN
```

什么值都不用填。它会从各自的官网下载 Wine、MT5 和 UZI-Skill，botbox 的镜像已经有时，第一次约半小时，其中一半是构建 Wine 的镜像；以后再导入约一刻钟。都取决于网速。最后应该看到：

```
ok      values: MT5_LOGIN, MT5_PASSWORD, MT5_SERVER
ok      bot 巴菲特, model: opencode-go/deepseek-v4.1-flash
ok      bot 交易员, model: opencode-go/deepseek-v4.1-flash
ok      init.sh
ok      start.sh
ok      check.sh
gold-mt5-zh is ready to use: everything was checked
```

用 OpenCode Zen 时，同名的模型如果没有，bot 会用默认模型，`./box check` 会说出来，在 Orca 里另选一个就行。

已经有模拟账号，就照 [env.example.yaml](env.example.yaml) 填三个值，MT5 一启动就用它登录。

## 2. 试一试

打开导入时打印的链接，按这个顺序说：

1. 对**交易员**说：“创建一个模拟账号。” 它填好 MT5 的开户窗口，报告账号，一到三分钟。
2. 对**巴菲特**说：“分析最近 2 个月黄金行情。” 它先取行情再写。它不说涨跌的原因；想知道，就接着问，这时 OpenCode 会在聊天里请你允许上网搜索。
3. 对**交易员**说：“做空黄金，用最小手数。” 它报告持仓编号和开仓价。之后可以说：“平掉这笔。”
4. 或者挂单，对**交易员**说：“在 3700 挂一张黄金空单，用最小手数。” 价格到了才成交，所以挑一个离现价不远的价。它报告订单号。之后可以说：“撤掉这张挂单。”

先开户，是因为 MT5 要登录以后才给行情。没有账号时，巴菲特改用沪金期货，并说明单位是元/克。

黄金周末和假日休市。这时服务器不接受市价单，也不接受挂单，返回码是 10018；开盘后再说一次。

## 3. 怎么做成的

| 文件 | 做什么 |
|---|---|
| `Dockerfile` | 系统软件：Wine 和它的附加包 Mono、Gecko。处理器不对就停在这里 |
| `init.sh` | 做一次：安装 WebView2、MT5、Wine 里的 Python 和 UZI-Skill |
| `start.sh` | 每次启动时：在一个看不见的屏幕上运行 MT5，它停了就再启动 |
| `check.sh` | MT5 在运行吗？UZI-Skill 能算指标吗？ |
| `code/mt5-tool/` | 命令 `mt5` |
| `code/gold-data/` | 命令 `gold-data`，给巴菲特用 |
| `bots/` | 两个 bot 的 `SOUL.md` 和 `skills/` |

**MT5 是 Windows 程序。** 在容器里，Wine 运行它，Xvfb 给它一个没有人看的屏幕。安装照 MetaQuotes 的官方文章 [MetaTrader 5 on Linux](https://www.mql5.com/en/articles/625) 和它的脚本 `mt5linux.sh`：WineHQ 的最新 staging 版，连同推荐的包；Mono 和 Gecko；Windows 11；WebView2；安装在 `~/.mt5`。脚本本身要 `sudo` 和有人点窗口，而且系统软件和 MT5 要分在 `Dockerfile` 和 `init.sh` 两处，所以这里照着做，不直接运行它。不一样的只有：

- 不运行 `apt upgrade`：系统的更新属于 botbox 的镜像，由 `./box up` 做。
- 软件包先从镜像站下载，不行再从官网；用的是 WineHQ 自己的密钥和校验值。
- Mono 和 Gecko 预先放好，MT5 的安装程序加上 `/auto`，因为没有人能点窗口。
- 不重启系统：容器没有自己的系统要重启，`start.sh` 接着就启动 MT5。
- 关掉 Wine 的声音：容器没有声卡。

**命令 `mt5`** 用 MetaQuotes 官方的 Python 包 `MetaTrader5` 和 MT5 说话。这个包只有 Windows 版，所以它也在 Wine 里运行。

| 命令 | 做什么 |
|---|---|
| `mt5 open-demo` | 开一个模拟账号 |
| `mt5 account` | 账号、余额，是不是模拟账号 |
| `mt5 quote XAUUSD`、`mt5 bars XAUUSD --count 60` | 现在的价格、日线 |
| `mt5 sell XAUUSD 0.01`、`mt5 buy XAUUSD 0.01` | 做空、做多；不写手数就用最小手数 |
| `mt5 sell XAUUSD 0.01 --at 3700` | 挂空单，`buy` 是挂多单。比现价更好的价是 limit，更差的是 stop |
| `mt5 orders`、`mt5 cancel <订单号>` | 还没成交的挂单、撤单 |
| `mt5 positions`、`mt5 close <持仓编号>` | 持仓、平仓 |

- **下单前先查账号。** 每次发单之前，它都问 MT5 这是什么账号，不是模拟账号就拒绝。
- **做成才算成功。** 只有服务器接受了，并且在持仓里找到了，它才说 `ok`；挂单要在挂单列表里找到。
- **开户没有接口，** 所以它直接填 MT5 自己的开户窗口，服务器是 `MetaQuotes-Demo`。它替你勾选同意 [MetaQuotes 的条款](https://www.metaquotes.net/)。填的都是占位信息：Demo User、2000-01-01、demo@example.com、+1 202-555-0100。窗口多出别的要求，例如验证码，它就停下来，把窗口里的文字报告给你。
- 新账号的密码在项目的 `~/project/mt5-tool/account.json` 里，MT5 也记住了它，所以重启以后还是这个账号。

## 4. 黄金数据和 UZI-Skill

[UZI-Skill](https://github.com/wbh604/UZI-Skill)（MIT 许可证，作者 FloatFu-true）是分析**个股**的：A 股、港股和美股。**它不支持黄金。** 这里固定在提交 `a0255ad`，它的 `LICENSE` 在 `~/project/UZI-Skill` 里。

| | 从哪里来 |
|---|---|
| XAUUSD 日线，美元/盎司 | MT5，服务器 MetaQuotes-Demo |
| 沪金期货 AU0 日线，元/克，用来对照 | 新浪财经，经过 akshare |
| 均线、MACD、RSI、KDJ、阶段、波动率、最大回撤 | **UZI-Skill** 的 `compute_indicators()` 和 `_extract_for_viz()`，它们只看日线，所以能用在黄金上 |
| 巴菲特、达里奥、索罗斯三个人的眼光 | **UZI-Skill** 的 `personas/*.yaml` |
| 两个月的起止、最高、最低、涨跌最大的日子 | 本示例的 [`gold.py`](code/gold-data/gold.py) 从日线数出来 |
| 结论和文字 | 模型 |

它的评委打分、DCF 估值、龙虎榜和 HTML 报告都要公司的数据，对黄金没有用到。完整的 UZI-Skill 也装好了，所以巴菲特还能分析个股，例如“分析贵州茅台”；这一项没有试过。

## 限制

- **Apple 芯片的 Mac 不能用。** botbox 在那里用 ARM 的 Linux，而 MT5 和这里的 Wine 要 x86_64。导入会在构建镜像时停下来，说明原因，什么都不留下。Intel 芯片的 Mac 没有试过。
- **不是锁。** 只有命令 `mt5` 会检查模拟账号，而 bot 有自己的终端，能绕过它。所以不要在这个项目里登录真实账号。
- **模拟账号会过期。** 长时间不用，MetaQuotes 会删掉它。这时对交易员说：“旧账号过期了，开一个新的。” 旧账号的持仓不会带过来。
- **版本不固定。** UZI-Skill 是固定的；Wine 照官方的建议，构建镜像时装最新的 staging 版；MT5 总是安装最新版，并会自己更新。开户窗口改了，`mt5 open-demo` 可能要跟着改。
- **行情是 MetaQuotes 演示服务器的，** 和别的平台会差一点，个别最高价、最低价也可能不准。日期按服务器时间，不是本地时间。成交量是报价次数。
- **占地方。** 镜像 9.1 GB，其中 5.3 GB 是所有项目共用的 botbox 镜像；项目自己的文件约 5 GB；内存在没有账号时约 2.7 GB，登录以后 MT5 会启动 WebView2，估计 3–5 GB。电脑上最好有 20 GB 空闲。
- MT5、Wine 和 UZI-Skill 各有自己的许可证，不在这个仓库里；安装 MT5 就是接受它的许可证。

## 试过什么

在一台 x86_64 电脑的 Linux Docker 上，用真的模型 `deepseek-v4.1-flash`：

| 试过 | 结果 |
|---|---|
| 从头导入，中文和英文两个包 | `check.sh` 通过，两个 bot 都在，模型正确 |
| 交易员开模拟账号 | 成功，它自己用 `mt5 open-demo` 开的，没有要求邮箱或短信验证 |
| 巴菲特分析两个月黄金 | 成功，价格和日期与工具的输出一致；沪金抽查了七天，与新浪一致 |
| 重启项目 | 账号还在 |
| 休市时做空 | 照实说休市，没有成交 |
| 休市时挂空单（sell limit） | 照实说服务器没有接受，返回码 10018 |
| 开盘后挂空单（sell limit，0.01 手） | 成功，订单号、价格和手数与 MT5 里的挂单一致 |
| 撤掉这张挂单 | 成功，MT5 里已经没有挂单 |

导入两个包用的是现在的安装办法，之后和四个 bot 各说了一句话。开户以后的几项是用较早的安装办法试的（同一个 Wine 版本，但没有 32 位部分、Mono、Gecko 和 WebView2）；用现在的办法，开模拟账号和取行情另外用命令试过，也成功。

没有试过：**真的成交和平仓**、问涨跌的原因、分析个股、OpenCode Zen、Mac。
