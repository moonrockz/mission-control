---
title: Getting started
summary: Install the Mission Control CLI, add its MoonBit libraries, or build the workspace from source.
order: 1
---
# Getting started

Mission Control publishes native CLI binaries, Wasm artifacts and composable
MoonBit libraries from one monorepo.

## Install the CLI

Install the `mission-control` binary with [mise](https://mise.jdx.dev/) from a
GitHub release:

```shell
mise use -g github:moonrockz/mission-control
mission-control version
```

You can also run the CLI module directly from mooncakes.io with `moonx`:

```shell
moonx moonrockz/mission-control-cli@latest version
```

To open the web UI, run `mission-control web`. See
[Web UI and projects](web-ui.md). To use a window and not the browser, see
[Desktop window](desktop.md).

## Add libraries to a MoonBit project

Add only the modules that your project needs:

```shell
moon add moonrockz/okf
moon add moonrockz/ears
moon add moonrockz/mdc
moon add moonrockz/mission-control-contracts
moon add moonrockz/mission-control-server
```

| Module | Purpose | Guide |
| --- | --- | --- |
| `moonrockz/okf` | Read, query, validate and edit OKF v0.3 and v0.2 bundles | [OKF guide](../../pkgs/okf/README.md) |
| `moonrockz/ears` | Parse EARS requirements and extract specifications | [EARS guide](../../pkgs/ears/README.md) |
| `moonrockz/mdc` | Markdown with YAML frontmatter, cursors and folds | [MDC guide](../../pkgs/mdc/README.md) |
| `moonrockz/mission-control-contracts` | Shared CLI, web and desktop command contracts | [Contracts guide](../../pkgs/contracts/README.md) |
| `moonrockz/mission-control-server` | The Mission Control server, and the functions that find, start and stop it | [Server guide](../../pkgs/server/README.md) |
| `moonrockz/openspec-ext` | Shared `html-design` OpenSpec schema and setup | [OKF and OpenSpec](okf-and-openspec.md) |

## Develop in the workspace

Clone the repository and install the pinned toolchain with `mise`:

```shell
git clone https://github.com/moonrockz/mission-control.git
cd mission-control
mise trust
mise install
mise run hooks:install
```

Run the standard verification tasks from the repository root:

```shell
mise run check         # lint, validate, test, test:launch and build
mise run test          # run tests across wasm, wasm-gc, js and native
mise run test:scripts  # run MoonBit task script tests
mise run build:site    # build this documentation site into _site/
```

See the [Architecture overview](../design/overview.md) for how the libraries and
applications fit together.
