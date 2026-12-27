# One image for the project containers and the credential proxy.
# To upgrade, change the versions here and run ./box up. The checksums of Orca, one for each processor:
#   curl -s https://api.github.com/repos/stablyai/orca/releases/tags/v1.4.322 | jq -r '.assets[] | .name + " " + .digest' | grep .deb
ARG ORCA=1.4.322
ARG ORCA_SHA_ARM64=5269d010d5970e6a9b606d7e871ceeb2a9160bf1287ae5d91d4ae95c0ab853c3
ARG ORCA_SHA_AMD64=a2698da5ac00bf70bcb21aeffea724e0deffc3a036b6e9ca2aa0f3b4621f6028
ARG CLAUDE=2.1.358
ARG CODEX=0.180.0
# From the npm package @opencode/cli-linux-..., where version 2 is; the package opencode-ai ends with version 1. The checksums, first AMD64, then ARM64, without sha512-:
#   for a in x64 arm64; do npm view @opencode/cli-linux-$a@2.6.7 dist.integrity; done
ARG OPENCODE=2.6.7
ARG OPENCODE_SHA_ARM64=AorHS/AjYMOe28JI/EWBVpNLf7eQSMpU8sGf8rK8SENixtiKGtYxPRGdwPvNUVtyf+5tuVgiwmmOiZdiS4K1Ug==
ARG OPENCODE_SHA_AMD64=4pfpm0qmYurFPWJe30ev/hw6BTub0mgdLkBgqukTsQxwOh/DIF0erJsB0mSbT6VSMJS8i/ZyHlMOQVAvSfbvRA==
ARG PNPM=11.13.0
# Brings its own Chromium, for browser tests: 1.66.1 has build 1260.
ARG PLAYWRIGHT=1.66.1

FROM ubuntu:24.04 AS base
ARG APT_MIRROR=http://mirrors.aliyun.com
RUN sed -Ei "s#http://(ports|archive|security)\.ubuntu\.com/(ubuntu(-ports)?)/?#$APT_MIRROR/\2/#" /etc/apt/sources.list.d/ubuntu.sources

FROM base AS orca
ARG ORCA ORCA_SHA_ARM64 ORCA_SHA_AMD64 TARGETARCH
RUN apt-get update -qq && apt-get install -y -qq --no-install-recommends curl ca-certificates >/dev/null
# On a slow line the download breaks off; -C goes on where it stopped.
RUN mkdir /in; until curl -fsSL --speed-limit 1000 --speed-time 60 -C - -o /in/app.deb "https://github.com/stablyai/orca/releases/download/v$ORCA/orca-ide_${ORCA}_$TARGETARCH.deb"; do n=$((n + 1)); [ $n -lt 100 ] || exit 1; sleep 2; done; \
    case $TARGETARCH in arm64) sha=$ORCA_SHA_ARM64 ;; amd64) sha=$ORCA_SHA_AMD64 ;; esac; echo "$sha /in/app.deb" | sha256sum -c
# The desktop app, because only that can run plugins. Without the server that it would install on other computers over SSH.
RUN set -e; dpkg-deb --fsys-tarfile /in/app.deb | tar -x -C / --exclude=./opt/Orca/resources/orcad-template ./opt/Orca; \
    test -f /opt/Orca/resources/app.asar.unpacked/out/renderer/web-index.html; chown -R root:root /opt/Orca; chmod -R go-w /opt/Orca
ARG OPENCODE OPENCODE_SHA_ARM64 OPENCODE_SHA_AMD64 NPM_REGISTRY=https://registry.npmmirror.com
RUN case $TARGETARCH in arm64) a=arm64 sha=$OPENCODE_SHA_ARM64 ;; amd64) a=x64 sha=$OPENCODE_SHA_AMD64 ;; esac; n=0; \
    until curl -fsSL --speed-limit 1000 --speed-time 60 -C - -o /in/opencode.tgz "$NPM_REGISTRY/@opencode/cli-linux-$a/-/cli-linux-$a-$OPENCODE.tgz"; do n=$((n + 1)); [ $n -lt 100 ] || exit 1; sleep 2; done; \
    [ "$(openssl dgst -sha512 -binary /in/opencode.tgz | base64 -w0)" = "$sha" ] && mkdir /opt/opencode && tar -xzf /in/opencode.tgz -C /opt/opencode --no-same-owner --strip-components=2 package/bin/opencode

FROM base
ARG CLAUDE CODEX PNPM PLAYWRIGHT
ARG NPM_REGISTRY=https://registry.npmmirror.com BROWSER_MIRROR=https://cdn.npmmirror.com/binaries/playwright
# poppler-data: without it pdftotext finds no text in Chinese, Japanese and Korean PDFs that do not contain their fonts.
# The mirror can break off in the middle; the next try goes on with what is there.
RUN apt-get update -qq && set -- iptables iproute2 e2fsprogs ca-certificates python3 \
      git gh curl less procps openssh-client ripgrep jq unzip build-essential python3-venv libnss-myhostname xvfb libgtk-3-0t64 fonts-noto-cjk fonts-noto-color-emoji poppler-utils poppler-data \
      libasound2t64 libatk-bridge2.0-0t64 libatk1.0-0t64 libatspi2.0-0t64 libcairo2 libcups2t64 libdbus-1-3 libdrm2 libgbm1 libglib2.0-0t64 libnspr4 libnss3 \
      libpango-1.0-0 libx11-6 libxcb1 libxcomposite1 libxdamage1 libxext6 libxfixes3 libxkbcommon0 libxrandr2 \
 && until DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends "$@" >/dev/null; do n=$((n + 1)); [ $n -lt 6 ] || exit 1; done \
 && rm -rf /var/lib/apt/lists/* && userdel -r ubuntu 2>/dev/null; sed -i '/^if \[ -d "\$HOME/,/^fi/d' /etc/skel/.profile; \
    useradd -m -u 1000 -s /bin/bash dev && install -d -o dev -g dev /home/dev/project
COPY --from=node:24-bookworm-slim /usr/local/ /usr/local/
RUN npm install -g --registry "$NPM_REGISTRY" --no-fund --no-audit @anthropic-ai/claude-code@$CLAUDE @openai/codex@$CODEX pnpm@$PNPM && npm cache clean --force
# There is no Google Chrome for arm64; the link is where Playwright looks for its channel "chrome". See also start.
# The mirror first; Playwright's own server can be a hundred times slower.
RUN install() { PLAYWRIGHT_BROWSERS_PATH=/opt/ms-playwright npx -y --registry "$NPM_REGISTRY" playwright-core@$PLAYWRIGHT install chromium >/dev/null; }; \
    { PLAYWRIGHT_DOWNLOAD_HOST=$BROWSER_MIRROR install || install; } && rm -rf /root/.npm /opt/ms-playwright/.links \
 && mkdir -p /opt/google/chrome && ln -s /opt/ms-playwright/chromium-*/chrome-linux*/chrome /opt/google/chrome/chrome && /opt/google/chrome/chrome --version
COPY --from=orca /opt/Orca /opt/Orca
COPY --from=orca /opt/opencode /opt/opencode
COPY rootfs/ /
# "npm i -g" and "pip install --user" go to ~/.local, which comes last in PATH, so nothing there can stand in for claude or codex.
ENV PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/home/dev/.local/bin NPM_CONFIG_PREFIX=/home/dev/.local \
    CLAUDE_CONFIG_DIR=/home/dev/.claude LANG=C.UTF-8 ORCA_TELEMETRY_DISABLED=1 DO_NOT_TRACK=1
# init fills in the project's key.
RUN for f in /etc/claude-code/managed-settings.json /etc/codex/requirements.toml /etc/opencode/opencode.json; do install -D $f /run/box/${f##*/} && mv $f /opt/box/ && ln -s /run/box/${f##*/} $f || exit 1; done
# Claude Code ignores its policy if dev cannot read the folder, so set the modes and prove it here.
RUN chown -R root:root /etc/claude-code /etc/codex /etc/opencode /etc/orca /opt/box && chmod -R u=rwX,go=rX /etc/claude-code /etc/codex /etc/opencode /etc/orca /opt/box \
 && install -d -m 700 /etc/box && ln -s /opt/Orca/resources/bin/orca-ide /usr/local/bin/orca-ide && ln -s orca-ide /usr/local/bin/orca \
 && ln -sf /opt/box/guard /usr/local/bin/claude && ln -sf /opt/box/guard /usr/local/bin/codex && ln -s /opt/box/guard /usr/local/bin/opencode \
 && su dev -c 'cat /etc/claude-code/managed-settings.json /etc/codex/*.toml /etc/opencode/opencode.json >/dev/null && claude --version && codex --version && opencode --version' && rm -rf /tmp/.bun* /tmp/opencode
WORKDIR /home/dev
ENTRYPOINT ["/opt/box/init"]
