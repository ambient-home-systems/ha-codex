# Build settings live in this file rather than build.yaml, which Home Assistant
# retired in April 2026 (Supervisor logs a deprecation warning when it finds
# one). The base image is Home Assistant's multi-arch manifest, so this one
# FROM serves both amd64 and aarch64.
ARG BUILD_FROM=ghcr.io/home-assistant/base:3.24
FROM ${BUILD_FROM}

# Supervisor passes BUILD_ARCH. BuildKit sets TARGETARCH, which lets a plain
# local "docker build" work without extra arguments.
ARG BUILD_ARCH
ARG TARGETARCH
# Pinned versions. The Codex auto-update workflow bumps CODEX_VERSION.
ARG TTYD_VERSION="1.7.7"
ARG TRZSZ_VERSION="1.2.1"
ARG CODEX_VERSION="0.177.1"

ENV LANG=C.UTF-8 \
    LC_ALL=C.UTF-8 \
    TERM=xterm-256color

# Codex is installed from a pinned GitHub release (CODEX_VERSION) rather than the
# always-latest installer, so a new Codex release cannot change the add-on's
# behavior until the pin is bumped. ttyd provides the terminal that Home
# Assistant exposes through Ingress. trzsz supplies the trz/tsz commands; ttyd's
# bundled client turns them into a browser file picker so files can be attached
# to (and downloaded from) the terminal.
#
# BUILD_ARCH is the Home Assistant architecture name (amd64, aarch64); BuildKit's
# TARGETARCH spells Arm as arm64. Each upstream spells the CPU architecture
# differently in its release assets, so it is mapped per project.
RUN case "${BUILD_ARCH:-${TARGETARCH}}" in \
      amd64) TTYD_ARCH=x86_64; TRZSZ_ARCH=x86_64; CODEX_TARGET=x86_64-unknown-linux-musl ;; \
      aarch64|arm64) TTYD_ARCH=aarch64; TRZSZ_ARCH=aarch64; CODEX_TARGET=aarch64-unknown-linux-musl ;; \
      *) echo "Unsupported architecture: BUILD_ARCH='${BUILD_ARCH}' TARGETARCH='${TARGETARCH}'" >&2; exit 1 ;; \
    esac \
  && apk add --no-cache \
      bash \
      bubblewrap \
      ca-certificates \
      curl \
      git \
      grep \
      gzip \
      jq \
      nginx \
      nodejs \
      ripgrep \
      setpriv \
      tar \
      tmux \
  && update-ca-certificates \
  && addgroup -S ha-codex-ha \
  && adduser -S -D -H -h /nonexistent -s /sbin/nologin -G ha-codex-ha ha-codex-ha \
  && curl -fsSL "https://github.com/tsl0922/ttyd/releases/download/${TTYD_VERSION}/ttyd.${TTYD_ARCH}" -o /usr/local/bin/ttyd \
  && chmod 0755 /usr/local/bin/ttyd \
  && curl -fsSL "https://github.com/trzsz/trzsz-go/releases/download/v${TRZSZ_VERSION}/trzsz_${TRZSZ_VERSION}_linux_${TRZSZ_ARCH}.tar.gz" -o /tmp/trzsz.tar.gz \
  && mkdir -p /tmp/trzsz \
  && tar -xzf /tmp/trzsz.tar.gz -C /tmp/trzsz \
  && find /tmp/trzsz -type f \( -name trz -o -name tsz -o -name trzsz \) -exec install -m 0755 {} /usr/local/bin/ \; \
  && rm -rf /tmp/trzsz /tmp/trzsz.tar.gz \
  && trz --version \
  && curl -fsSL "https://github.com/openai/codex/releases/download/rust-v${CODEX_VERSION}/codex-${CODEX_TARGET}.tar.gz" -o /tmp/codex.tar.gz \
  && mkdir -p /tmp/codex \
  && tar -xzf /tmp/codex.tar.gz -C /tmp/codex \
  && install -m 0755 "$(find /tmp/codex -type f -name 'codex*' ! -name '*.sigstore' | head -n 1)" /usr/local/bin/codex \
  && rm -rf /tmp/codex /tmp/codex.tar.gz \
  && curl -fsSL "https://github.com/openai/codex/releases/download/rust-v${CODEX_VERSION}/codex-code-mode-host-${CODEX_TARGET}.tar.gz" -o /tmp/codex-code-mode-host.tar.gz \
  && mkdir -p /tmp/codex-code-mode-host \
  && tar -xzf /tmp/codex-code-mode-host.tar.gz -C /tmp/codex-code-mode-host \
  && set -- $(find /tmp/codex-code-mode-host -type f -perm /111 -name 'codex-code-mode-host*' \
      ! -name '*.sigstore' ! -name '*.sha256' ! -name '*.checksum'); \
     [ "$#" -eq 1 ] \
  && install -m 0755 "$1" /usr/local/bin/codex-code-mode-host \
  && rm -rf /tmp/codex-code-mode-host /tmp/codex-code-mode-host.tar.gz \
  && codex --version \
  && command -v codex-code-mode-host \
  && test -x /usr/local/bin/codex-code-mode-host \
  && codex-code-mode-host --help \
  && command -v node \
  && node --version

COPY run.sh /run.sh
COPY session.sh /usr/local/bin/ha-codex-session
COPY ha-codex-ha /usr/local/bin/ha-codex-ha
COPY ha-codex-ha-broker.cjs /usr/local/lib/ha-codex/ha-codex-ha-broker.cjs
COPY tmux.conf /etc/ha-codex-tmux.conf
COPY nginx.conf /etc/ha-codex-nginx.conf
RUN chmod 0755 /run.sh /usr/local/bin/ha-codex-session /usr/local/bin/ha-codex-ha \
  && chmod 0644 /usr/local/lib/ha-codex/ha-codex-ha-broker.cjs /etc/ha-codex-nginx.conf \
  && nginx -t -c /etc/ha-codex-nginx.conf \
  && mkdir -p /homeassistant /config/codex

WORKDIR /homeassistant

# No Docker HEALTHCHECK: Docker runs it as root with the full container
# environment, Supervisor token included, using programs that Codex can
# replace. Supervisor's watchdog (config.yaml) checks the add-on from outside.

CMD [ "/run.sh" ]
