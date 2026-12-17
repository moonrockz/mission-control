---
title: Getting started
summary: Install Mission Control, open your projects in the app, add its MoonBit libraries, or build the workspace from source.
order: 1
---
# Getting started

Mission Control is an app for your projects, a command for the terminal and a set
of MoonBit libraries. They come from one repository.

> [!TIP]
> New to Mission Control? [Where to start](../tutorials/start-here.md) gives the
> pages to read, in order, for your work.

## Install the command

Install the `mission-control` binary with [mise](https://mise.jdx.dev/) from a
GitHub release:

```shell
mise use -g github:moonrockz/mission-control
mission-control version
```

v0.6.0 and earlier releases have no file for Windows on ARM, and mise installs a
wrong file there. Give mise the name of the x64 file, which also runs on ARM:

```powershell
mise use -g "github:moonrockz/mission-control[asset_pattern=mission-control-windows-x64.zip]"
```

You can also run the CLI module directly from mooncakes.io with `moonx`:

```shell
moonx moonrockz/mission-control-cli@latest version
```

## Open a checkout that already has a product

From the checkout, run `mission-control version` and `mission-control setup --help`.
The project can pin a different version from the one you installed globally.

- **0.17.0 and later** — If the help lists setup options, run
  `mission-control setup .`. Choose **Product association** (**Product catalog**
  in older versions) and select the existing Product.
  [Resume setup](project-commands.md#resume-setup) explains how to
  review the link.
- **0.16.0** — The CLI reports an unknown command for `setup`.
  [Register the checkout and list its products](project-commands.md#register-a-checkout-without-guided-setup)
  with the project and product commands.

## Open the app

Go to the folder of a project, and open it in the browser:

```shell
mission-control web .
```

This starts a small server on your computer, adds the folder to the project list
and opens the page. The server continues in the background. `mission-control stop`
ends it.

| App or tool | What it does | Guide |
| --- | --- | --- |
| `mission-control web` | Opens your projects in the browser | [Web UI and projects](web-ui.md) |
| `mission-control desktop` | Opens the same page in its own window, on Windows, macOS and Linux x64. `mission-control desktop install` gets the app. | [Desktop window](desktop.md) |
| `mission-control project` | Adds, lists, shows and removes projects in a terminal | [Use projects from a terminal](project-commands.md#use-projects-from-a-terminal) |
| `mission-control kb` | Checks OKF knowledge bundles, also with your own rules | [Validate knowledge bundles](validate-knowledge.md) |
| `mission-control dictionary` | Manages project domain terms in `.mission-control/dictionary/` and audits Markdown prose | [Record and audit domain terms](domain-terms.md) |
| `mission-control-tools` | Installs and checks the shared OpenSpec schema and manages the `factory` situation ledger. It has its own releases. | [OKF and OpenSpec](okf-and-openspec.md), [Factory situation ledger](factory-ledger.md) |

## Add libraries to a MoonBit project

Add only the modules that your project needs:

```shell
moon add moonrockz/okf
moon add moonrockz/ears
moon add moonrockz/mdc
moon add moonrockz/rego
moon add moonrockz/mission-control-contracts
moon add moonrockz/mission-control-server
```

| Module | Purpose | Guide |
| --- | --- | --- |
| `moonrockz/okf` | Read, query and edit OKF v0.3 and v0.2 bundles | [OKF guide](../../pkgs/okf/README.md) |
| `moonrockz/mission-control-knowledge` | Apply profiles, validate, score and store documents | [Knowledge guide](../../pkgs/knowledge/README.md) |
| `moonrockz/ears` | Parse EARS requirements and extract specifications | [EARS guide](../../pkgs/ears/README.md) |
| `moonrockz/mdc` | Markdown with YAML frontmatter, cursors and folds | [MDC guide](../../pkgs/mdc/README.md) |
| `moonrockz/rego` | Compile and evaluate Rego v1 policies without I/O | [Rego guide](../../pkgs/rego/README.mbt.md) |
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
mise run check         # lint, validate, test, test:launch, test:rego-wasm, test:extension-kits, test:tutorials and build
mise run test          # run tests across wasm, wasm-gc, js and native
mise run test:scripts  # run MoonBit task script tests
mise run build:site    # build this documentation site into _site/
```

See the [Architecture overview](../design/overview.md) for how the libraries and
applications fit together.
