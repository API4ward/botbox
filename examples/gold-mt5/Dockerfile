# System software that this team needs on top. It must begin with FROM botbox, and it cannot COPY files of the package; code belongs in code/.
FROM botbox
RUN [ "$(dpkg --print-architecture)" = amd64 ] || { echo "MetaTrader 5 needs a computer with an Intel or AMD processor (x86_64)" >&2; exit 1; }
# Wine runs MT5, a Windows program, on Linux. As in MetaQuotes' own script mt5linux.sh, this is the newest staging version of WineHQ. The packages come from a mirror first and else from WineHQ, and are checked with WineHQ's key both times.
RUN set -e; export DEBIAN_FRONTEND=noninteractive; . /etc/os-release; dpkg --add-architecture i386; mkdir -pm755 /etc/apt/keyrings; \
    apt-get update -qq; apt-get install -y -qq --no-install-recommends gpg >/dev/null; \
    curl -fsSL --retry 5 https://dl.winehq.org/wine-builds/winehq.key | gpg --dearmor -o /etc/apt/keyrings/winehq-archive.key; \
    s=/etc/apt/sources.list.d/winehq-$VERSION_CODENAME.sources; curl -fsSL --retry 5 -o $s https://dl.winehq.org/wine-builds/ubuntu/dists/$VERSION_CODENAME/winehq-$VERSION_CODENAME.sources; cp $s /tmp/official; \
    install() { apt-get update -qq && apt-get install -y -qq --install-recommends winehq-staging >/dev/null; }; \
    sed -i 's#https://dl.winehq.org/#https://mirrors.tuna.tsinghua.edu.cn/#' $s; install || { cp /tmp/official $s; install; }; \
    cp /tmp/official $s; rm -rf /tmp/official /var/lib/apt/lists/* /var/cache/apt/archives/*.deb; wine --version
# Mono and Gecko, two additions to Wine that the official article asks for. Wine would open a window to ask, which nobody sees here, so they are put in place first. Wine's own appwiz.cpl has their names and checksums.
RUN set -e; cd /opt/wine-staging/lib/wine; strings() { cat */appwiz.cpl | tr -d '\0' | grep -aoE "$1" | sort -u; }; strings '[0-9a-f]{64}' > /tmp/sums; \
    for f in $(strings 'wine-(mono|gecko)-[0-9.]+-(x86_64|x86)\.msi'); do k=${f#wine-}; k=${k%%-*}; v=${f#wine-$k-}; d=/usr/share/wine/$k; mkdir -p $d; ok=; \
      for s in https://mirrors.tuna.tsinghua.edu.cn/winehq/wine https://dl.winehq.org/wine; do for i in 1 2 3 4 5; do \
        curl -fsSL -C - --speed-limit 1000 --speed-time 60 -o $d/$f $s/wine-$k/${v%%-*}/$f && break; [ -e $d/$f ] || break; done; \
        ! sha256sum $d/$f 2>/dev/null | cut -c1-64 | grep -qxFf /tmp/sums || { ok=1; break; }; rm -f $d/$f; done; [ -n "$ok" ] || { echo "cannot download $f" >&2; exit 1; }; done; rm /tmp/sums; ls /usr/share/wine/*
