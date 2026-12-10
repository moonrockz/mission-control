# syntax=docker/dockerfile:1
#
# The Linux container of the local CI proxy: `mise run ci:local -- --linux` builds and runs it with
# `.config/ci-local/compose.yaml`. See scripts/ci-local.mbtx.
#
# The image does the steps of .github/actions/setup/action.yml in the same order, so it has the toolchain of CI.
# Keep MISE_VERSION equal to the value of that action: scripts/features/ci_local.feature tests it. The tool
# versions come from .config/mise/config.toml, which is the only list of them.
#
# The container runs as root. It reads the Git directory of the repository at /source.git (read-only), clones the
# commit under test into /work, and writes its report to /report/linux.json.

FROM ubuntu:24.04

# A failed download in a pipe, such as `curl ... | sh`, fails its layer.
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG MISE_VERSION=v2026.12.0

ENV DEBIAN_FRONTEND=noninteractive \
    MISE_EXPERIMENTAL=true \
    MISE_LOCKFILE=0 \
    MOON_HOME=/opt/moonbit \
    PATH=/opt/moonbit/bin:/root/.local/share/mise/shims:/root/.local/bin:$PATH

# The packages that the tasks need besides the tools of mise: Git, a C compiler for the native target, and the
# programs that mise and the MoonBit installer use.
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        build-essential ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/*

# Install mise and pinned tools (the first step of the setup action).
RUN curl -fsSL https://mise.run | MISE_VERSION="$MISE_VERSION" sh

WORKDIR /opt/ci-local
COPY .config/mise/config.toml /opt/ci-local/.config/mise/config.toml

# The optional build secret `github_token` keeps mise under the rate limit of GitHub. An empty secret gives no token.
# First the tools of the project, in their own layer.
RUN --mount=type=secret,id=github_token,required=false \
    token="$(cat /run/secrets/github_token 2>/dev/null || true)"; \
    if [ -n "$token" ]; then export GITHUB_TOKEN="$token" MISE_GITHUB_TOKEN="$token"; fi; \
    mise --version \
    && mise trust \
    && mise install \
    && mise reshim

# Then the tools of the tasks. yamllint installs through uv, which only the lint task sets. Outside that task the
# shim of uv has no version, so the image sets the version of uv from config.toml as the global version first.
RUN --mount=type=secret,id=github_token,required=false \
    token="$(cat /run/secrets/github_token 2>/dev/null || true)"; \
    if [ -n "$token" ]; then export GITHUB_TOKEN="$token" MISE_GITHUB_TOKEN="$token"; fi; \
    uv_version="$(sed -n 's/.*[{ ]uv = "\([^"]*\)".*/\1/p' .config/mise/config.toml | head -n 1)" \
    && test -n "$uv_version" \
    && mise use --global "uv@$uv_version" \
    && mise reshim \
    && mise install --include-task-tools \
    && mise reshim

# Complete the MoonBit toolchain: the archive that mise installs has no core library and no moonx.
RUN moonbit_dir="$(mise where http:moonbit)" \
    && moonbit_version="$(mise current http:moonbit)" \
    && curl -fsSL https://cli.moonbitlang.com/install/unix.sh | MOON_HOME="$moonbit_dir" bash -s -- "$moonbit_version" \
    && chmod +x "$moonbit_dir"/bin/* \
    && ln -s "$moonbit_dir" /opt/moonbit

# Report versions and update the registry.
RUN moon version --all && moon update

# The browsers of the pinned Playwright and their system libraries, for test:browser.
RUN playwright install --with-deps chromium webkit firefox

COPY scripts/ci-local.mbtx /opt/ci-local/ci-local.mbtx

ENTRYPOINT ["moonx", "/opt/ci-local/ci-local.mbtx", "--in-container"]
