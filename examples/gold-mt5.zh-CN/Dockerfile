# 这一组 bot 还需要的系统软件。必须从 FROM botbox 开始；构建时看不到包里的文件，代码放 code/。
FROM botbox
RUN [ "$(dpkg --print-architecture)" = amd64 ] || { echo "MetaTrader 5 needs a computer with an Intel or AMD processor (x86_64)" >&2; exit 1; }
# Wine 在 Linux 里运行 Windows 程序 MT5。照 MetaQuotes 的官方安装脚本 mt5linux.sh 装 WineHQ 的最新 staging 版；软件包先从清华的镜像下载，不行再从官网，两边都用 WineHQ 的密钥检查。
RUN set -e; export DEBIAN_FRONTEND=noninteractive; . /etc/os-release; dpkg --add-architecture i386; mkdir -pm755 /etc/apt/keyrings; \
    apt-get update -qq; apt-get install -y -qq --no-install-recommends gpg >/dev/null; \
    curl -fsSL --retry 5 https://dl.winehq.org/wine-builds/winehq.key | gpg --dearmor -o /etc/apt/keyrings/winehq-archive.key; \
    s=/etc/apt/sources.list.d/winehq-$VERSION_CODENAME.sources; curl -fsSL --retry 5 -o $s https://dl.winehq.org/wine-builds/ubuntu/dists/$VERSION_CODENAME/winehq-$VERSION_CODENAME.sources; cp $s /tmp/official; \
    install() { apt-get update -qq && apt-get install -y -qq --install-recommends winehq-staging >/dev/null; }; \
    sed -i 's#https://dl.winehq.org/#https://mirrors.tuna.tsinghua.edu.cn/#' $s; install || { cp /tmp/official $s; install; }; \
    cp /tmp/official $s; rm -rf /tmp/official /var/lib/apt/lists/* /var/cache/apt/archives/*.deb; wine --version
# Wine 的附加包 Mono 和 Gecko，官方文章说都要装。平时 Wine 会弹出窗口问，这里没有人看，所以先放好。文件名和校验值都写在 Wine 自己的 appwiz.cpl 里。
RUN set -e; cd /opt/wine-staging/lib/wine; strings() { cat */appwiz.cpl | tr -d '\0' | grep -aoE "$1" | sort -u; }; strings '[0-9a-f]{64}' > /tmp/sums; \
    for f in $(strings 'wine-(mono|gecko)-[0-9.]+-(x86_64|x86)\.msi'); do k=${f#wine-}; k=${k%%-*}; v=${f#wine-$k-}; d=/usr/share/wine/$k; mkdir -p $d; ok=; \
      for s in https://mirrors.tuna.tsinghua.edu.cn/winehq/wine https://dl.winehq.org/wine; do for i in 1 2 3 4 5; do \
        curl -fsSL -C - --speed-limit 1000 --speed-time 60 -o $d/$f $s/wine-$k/${v%%-*}/$f && break; [ -e $d/$f ] || break; done; \
        ! sha256sum $d/$f 2>/dev/null | cut -c1-64 | grep -qxFf /tmp/sums || { ok=1; break; }; rm -f $d/$f; done; [ -n "$ok" ] || { echo "cannot download $f" >&2; exit 1; }; done; rm /tmp/sums; ls /usr/share/wine/*
