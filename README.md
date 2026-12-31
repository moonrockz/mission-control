# Mission Control

Mission Control is an app for your projects, in the browser or in a desktop window, with a command for the terminal. This MoonBit monorepo also has the knowledge and specification libraries that the command uses. The documentation is at <https://moonrockz.github.io/mission-control/>.

## Apps and tools

| Path | Module | Purpose |
|------|--------|---------|
| `apps/cli` | `moonrockz/mission-control-cli` | The `mission-control` command |
| `apps/web` | `moonrockz/mission-control-web` | Web UI written with [Rabbita](https://github.com/moonbit-community/rabbita). The server contains its script |
| `apps/desktop-host` | `moonrockz/mission-control-desktop-host` | The desktop app: a [Proton](https://github.com/moonbit-community/proton) window on the server. It is not published |
| `apps/desktop` | `moonrockz/mission-control-desktop` | The rules of the desktop app: its arguments, its instance, its releases and the traits that install it |
| `apps/tools` | `moonrockz/mission-control-tools` | The `mission-control-tools` command for consumer repositories, released separately as `tools-vX.Y.Z` |
| `apps/openspec-ext` | `moonrockz/openspec-ext` | Shared OpenSpec schemas, safe installation, drift checks and agent setup |

## Composable libraries

| Path | Module | Purpose |
|------|--------|---------|
| `pkgs/okf` | `moonrockz/okf` | Open Knowledge Format (OKF v0.3, with v0.2 compatibility) bundles, links, indexes, queries and edits |
| `pkgs/knowledge` | `moonrockz/mission-control-knowledge` | Profiles, resource views, validation, scoring, workflows and stores |
| `pkgs/ears` | `moonrockz/ears` | Typed EARS requirements, plain-text parsing and Markdown/MDC extraction |
| `pkgs/mdc` | `moonrockz/mdc` | Markdown with YAML frontmatter, cursors, visitors, folds and reduction |
| `pkgs/numerics` | `moonrockz/numerics` | Pure four-target exact arbitrary-precision decimal arithmetic with no dependency outside the MoonBit core library |
| `pkgs/agents` | `moonrockz/mission-control-agents` | Event-sourced AI agent session runtime, pure Claude/Codex streaming dialects, and local CLI provider supervision |
| `pkgs/rego` | `moonrockz/rego` | Rego v1 policy engine without I/O: parser, compiler, evaluation, test runner and policy modules for OPA Wasm hosts |
| `pkgs/resource` | `moonrockz/resource` | Resources without I/O: identifiers of documents that do not come from their paths, the binding log, the repair of a binding after a move, and comments on a document or a range of its text as W3C Web Annotations |
| `pkgs/resource-extism` | `moonrockz/resource-extism` | The extension host for the native target: it loads the WebAssembly module of an extension with `moonrockz/extism` and runs its calls with no capability of the machine and inside limits |
| `pkgs/contracts` | `moonrockz/mission-control-contracts` | Commands shared by the CLI, the web UI and the desktop shell |
| `pkgs/server` | `moonrockz/mission-control-server` | The Mission Control server, the functions that find, start and stop it, and the rules for instances, projects and the login |

`tests` (`moonrockz/mission-control-tests`) has the acceptance suites and property laws. `tests/extension-guests` has the guests of the extension host tests, which are MoonBit packages for the wasm target. It is not published.

`kits/contract` has the conformance fixtures of the extension contract of `moonrockz/resource/extension`. `kits/typescript` and `kits/scala` are the guest kits: the source files with which a team writes an extension in that language. `kits/examples/release-notes` is one example extension in each of these languages, with shared cases. No folder of `kits` is a MoonBit module. `mise run test:extension-kits` tests the kits and runs the example modules through the extension host. The guide [Extensions](docs/guides/extensions.md) has the declaration of an extension, the permit for the extensions of a project, the limits and the programs that have a host.

`moon.work` lists the workspace members. The desktop host uses its own `apps/desktop-host/moon.work` so only Proton builds need the CEF SDK.

## Install

Install the `mission-control` command with [mise](https://mise.jdx.dev/) from a GitHub release:

```shell
mise use -g github:moonrockz/mission-control
mission-control version
```

v0.6.0 and earlier releases have no file for Windows on ARM, and mise installs a wrong file there. Give mise the name of the x64 file, which also runs on ARM:

```powershell
mise use -g "github:moonrockz/mission-control[asset_pattern=mission-control-windows-x64.zip]"
```

Run the CLI module from mooncakes.io without a native binary:

```shell
moonx moonrockz/mission-control-cli@latest version
```

Open the web UI with the current folder as a project:

```shell
mission-control web .
```

`mission-control desktop . --instance dev` opens the same page in its own window. This needs the desktop app: `mission-control desktop install --instance dev` downloads and installs it on Windows x64, macOS on Apple silicon and Linux x64. See [Desktop window](docs/guides/desktop.md).

A server then runs in the background until `mission-control stop`. A `project` command, such as `mission-control project list`, also starts it. See [Project commands](docs/guides/project-commands.md) for terminal examples and [Web UI and projects](docs/guides/web-ui.md) and [Separate copies and recovery](docs/guides/instances.md) for instances, ports and files.

Use the contracts in a MoonBit project:

```shell
moon add moonrockz/mission-control-contracts
```

Each GitHub release has these assets. Only the name of the Rego engine has a version. For the other assets, `releases/latest/download/<name>` is a stable URL.

| Asset | Content |
|-------|---------|
| `mission-control-linux-x64.tar.gz` | `mission-control` for Linux x86-64 with glibc 2.31 or later, such as Ubuntu 20.04 or Debian 11 |
| `mission-control-linux-x64-musl.tar.gz` | `mission-control` for each other Linux x86-64, such as Alpine (static musl). It cannot download the desktop app |
| `mission-control-linux-arm64.tar.gz` | `mission-control` for Linux arm64 (static musl) |
| `mission-control-darwin-arm64.tar.gz` | `mission-control` for macOS on Apple silicon |
| `mission-control-darwin-x64.tar.gz` | `mission-control` for macOS on Intel |
| `mission-control-windows-x64.zip` | `mission-control.exe` for Windows x86-64 (built on Windows) |
| `mission-control-windows-arm64.zip` | The same x86-64 program, for Windows on ARM, which runs it with its emulation. Each release after v0.6.0 has this file |
| `mission-control.wasm` | The CLI for the MoonBit `wasm` target |
| `desktop.json`, `mission-control-desktop-*.tar.gz` | The desktop app for Windows x64, macOS on Apple silicon and Linux x64. `mission-control desktop install` uses them, see [the guide](docs/guides/desktop.md) |
| `rego-engine-vX.Y.Z.wasm` | The engine for Rego policy modules, in each release after v0.6.0. See [docs/guides/rego-wasm.md](docs/guides/rego-wasm.md) |
| `checksums.txt` | SHA-256 of the other assets |

The binary is at the root of each archive of the command. Check a download with `sha256sum -c checksums.txt`.

`mission-control.wasm` is not a WASI program. It imports MoonBit host functions from the module `__moonbit_fs_unstable`. A runtime must provide these functions. `wasmtime` cannot run it alone. Releases from 0.3.0 have no `mission-control-gc.wasm`: the CLI's async `main` and its file store have no wasm-gc backend.

## Ecosystem

Mission Control builds on packages from these orgs:

- **moonbitlang.** The toolchain, `moonbitlang/core` and `moonbitlang/x`.
- **moonbit-community.** [Rabbita](https://github.com/moonbit-community/rabbita) `0.17.2` and [rui](https://github.com/moonbit-community/rui) `0.5.3` for the web UI. [Proton](https://github.com/moonbit-community/proton) `proton_contract` `0.11.1` for the commands between the server and its views. Only `apps/desktop-host` uses `proton` `0.11.1`, which links CEF. See [apps/desktop-host/README.md](apps/desktop-host/README.md).
- **moonrockz.** `signalr` `0.15.0` connects the web UI to the server. `zig-cross` `0.4.1` cross-builds the release binaries. `moonspec` and `expect` test the task scripts.
- **moonstack.** No package from moonstack is pinned. Add one when its release matches the MoonBit version in `.config/mise/config.toml`.

### Planned Scala port

The [shared Scala roadmap](https://github.com/moonrockz/moonbase/blob/main/kb/plans/scala-ports.md)
sets full functional parity as the goal for `moonrockz/mission-control-scala`.
This repository remains the reference for product behavior. Start with a
pinned capability inventory, including deferred web and desktop journeys.
Use one small repository fixture for three equally important first deliveries.

| Journey | First comparison with this repository |
| --- | --- |
| Tooling | Validate OpenSpec, factory bundles, port status and a changed lock. Compare output, diagnostics and exit codes. |
| CLI | Register and list a project, validate its knowledge and report a bad document. Reopen the saved state in a new process. |
| Enterprise headless server | Start on an approved JVM without the UI, connect the CLI, exercise permitted and denied operations concurrently, then restart with state intact. |

Plan for Scala 3, sbt 2, Kyo effects and tests, Scala CLI automation and
Cucumber-Scala. Adopt Moon-Lander Scala configuration and hosting as the
contracts become available. Exercise bounded Kyo concurrency, cancellation,
resource cleanup and independent progress during failures and shutdown.

Keep the standard JVM distribution usable without guest engines. Evaluate
optional GraalWasm, GraalJS for JavaScript and compiled TypeScript, and
GraalPy. Check permissions, limits, cancellation and diagnostics with the
same fixtures. Verify Extism imports and calling conventions explicitly.
Later, compare Endive against GraalWasm with the same guests. Track web,
desktop and all remaining capabilities through to parity.

Use the [comparison plan](tests/README.md#planned-cross-language-comparisons)
before migrating each consumer command. Released Mission Control binaries
can support the transition. The final enterprise exercise must run the
tools, CLI and server without the MoonBit toolchain or MoonBit-built binaries.

## Prerequisites

- [mise](https://mise.jdx.dev/). It installs every other tool: the pinned MoonBit toolchain, Node.js and yamllint.

## Setup

```shell
git clone https://github.com/moonrockz/mission-control.git
cd mission-control
mise trust
mise install
```

The mise binary archive of MoonBit omits the core library and `moonx`. If `moon version --all` does not show `moonc`, complete the toolchain into the mise install directory:

```shell
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | MOON_HOME="$(mise where http:moonbit)" bash -s -- "$(mise current http:moonbit)"
```

Then install the git hooks, which [lefthook](https://lefthook.dev/) manages from `lefthook.yml`:

```shell
mise run hooks:install
```

Before a commit, `mise run format:staged` checks the staged contents of MoonBit sources (`.mbt`), scripts (`.mbtx`) and literate tests (`.mbt.md`). Other files skip the formatter. If a check fails, format the file with `moonfmt -w <file>`, review the diff and stage the changes you want to commit.

Before a push, `mise run lint` checks formatting and types across the workspace and desktop host. The hook also runs `mise run validate`.

## Tasks

Every task is a MoonBit script in `scripts/*.mbtx`, run with `moonx`, so one script works on every platform. Run `mise tasks` for the list.

```shell
mise run check                 # lint, validate, test, test:launch, test:rego-wasm, test:extension-kits, test:tutorials, build
mise run lint                  # yamllint, moon fmt --check, moon check
mise run format                # moon fmt
mise run validate              # package structure, versions and the UI bundle
mise run web:bundle            # put the web UI in the server package
mise run desktop:package       # build the desktop app and write the files of a release
mise run desktop:install       # build the desktop app and install it for the instance dev
mise run test                  # all targets
mise run build                 # all targets
mise run build:native          # native release build
mise run build:release         # 5 native binaries (zig), 2 wasm files, dist/
mise run build:binary -- darwin-x64 # one native binary, into _build/binaries/
mise run release:status        # main, tags, GitHub release and mooncakes.io agree
mise run hooks:install         # git hooks (lefthook)
```

Without mise: `moonx scripts/<name>.mbtx [args]`.

### Try auto-mate locally

Run lint and validation together before you push. Keep mise installed
for the pinned tools. Git hooks and CI still use their usual mise commands.

On macOS or Linux, [stage auto-mate](https://moonrockz.github.io/auto-mate/)
with JDK 25 and sbt 2.1.2. Use a revision that includes
[Scala task composition](https://github.com/moonrockz/auto-mate/pull/5).
Add the staged launcher to your `PATH`, then return to the Mission Control root.

```sh
auto-mate plan verify
auto-mate run verify
```

The plan should name both `.config/mise/config.toml` and
[automate.scala](automate.scala). Look for `lint:yaml`, `lint:moonbit`
and the tasks in `validate`. If the launcher cannot find `verify`, update
your auto-mate checkout and run `sbt stage` there again.

| Goal | Command |
| --- | --- |
| Check YAML only | `auto-mate run lint:yaml` |
| Check YAML, MoonBit formatting and types | `auto-mate run lint` |
| Run just the validation group | `auto-mate run validate` |
| Preview the web build without running it | `auto-mate plan web:bundle` |
| Embed the SVG and CSS assets and write the bundle and icon | `auto-mate run web:bundle` |

**If a check fails**, fix the first error and rerun that task. To use
the original runners, run `mise run lint` and `mise run validate`, or
`mise run web:bundle` for regeneration. The older `mise run lint -- --auto-mate`
route still delegates only YAML lint. Start it directly with mise to
avoid nesting two auto-mate runs.

## Layout

```text
mission-control/
├── .config/mise/config.toml   # tools and tasks
├── .github/workflows/ci.yml   # lint, build and test
├── .github/workflows/release.yml # plan, validate, build, smoke, publish, release
├── apps/cli/                  # mission-control command (moonrockz/mission-control-cli)
├── apps/web/                  # Rabbita UI (moonrockz/mission-control-web)
├── apps/desktop/              # rules of the desktop app (moonrockz/mission-control-desktop)
├── apps/desktop-host/         # desktop app with Proton, with its own moon.work
├── pkgs/contracts/            # shared commands (moonrockz/mission-control-contracts)
├── pkgs/server/               # server and its rules (moonrockz/mission-control-server)
├── pkgs/mdc/                  # Markdown with frontmatter (moonrockz/mdc)
├── pkgs/ears/                 # EARS specifications (moonrockz/ears)
├── pkgs/okf/                  # Open Knowledge Format (moonrockz/okf)
├── pkgs/knowledge/            # Knowledge integrations (moonrockz/mission-control-knowledge)
├── pkgs/numerics/             # Exact decimal arithmetic (moonrockz/numerics)
├── pkgs/rego/                 # Rego v1 policy engine (moonrockz/rego)
├── tests/                     # acceptance suites and domain laws, unpublished
├── openspec/                  # requirements and change proposals (OpenSpec)
├── scripts/*.mbtx             # task scripts, run with moonx
├── moon.mod                   # workspace root module
└── moon.work                  # workspace members
```

## Shared OpenSpec setup

Mission Control writes its designs in Markdown with the `moonrockz-design` schema in `openspec/schemas/`.
The tools release includes `moonrockz-design.zip` for other repositories. The
[tools guide](apps/tools/README.md#use-the-markdown-schema) explains how to install it.
`mise run openspec:setup` checks the schema and regenerates the core agent skills.

[OpenSpec extensions](apps/openspec-ext/README.md) owns the portable `html-design` bundle for repositories
that use HTML designs. Both tasks below run the tools CLI from source.

- **Check** the installed copy in `tests/openspec-ext-fixtures/` with `mise run openspec:check`.
- **Update** the copy with `mise run openspec:install`.

Other repositories pin the released `mission-control-tools` binary with mise. The install entry, the
commands and the migration from `scripts/openspec-ext.mbtx` are in
[apps/tools/README.md](apps/tools/README.md).

## Release

All modules except the tools CLI (`apps/tools`, see its README) share one version. The root `moon.mod` is the source of truth. `mise run validate:versions` fails when a module, a sibling import or the contract version text (`current_version` in `pkgs/contracts`) has another version.

`mise run release:prepare [X.Y.Z]` computes the next version with git-cliff, sets the version, writes the UI bundle, prepends a section to `CHANGELOG.md`, commits `chore(release): vX.Y.Z` on `release/vX.Y.Z`, pushes it and opens a draft pull request. `--local` stops before the push. Replace the highlights comment, push, then run `mise run release:refresh`. Merge that pull request. The Release workflow publishes the modules to mooncakes.io and creates the GitHub release. A pull request run and a manual run with `dry_run` do not publish.

The first push of this repository does not run the release plan. `CHANGELOG.md` has no section until `release:prepare` writes one.

## Adding a package

1. Create `pkgs/<name>/moon.mod` (module `moonrockz/mission-control-<name>`) and a `moon.pkg`.
2. Add `"./pkgs/<name>"` to `moon.work`.
3. Add the module to `publish_list` in `scripts/publish.mbtx` and `scripts/release.mbtx` when it should be published.
4. Run `mise run validate`.

## License

Apache-2.0. See [LICENSE](LICENSE).
