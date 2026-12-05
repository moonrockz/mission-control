# Agent Instructions

This is a [MoonBit](https://docs.moonbitlang.com) monorepo for Mission Control. Read [README.md](README.md) for the layout.

## Read on demand (progressive disclosure)

Keep context focused by reading these references when your task enters their area:

| When your task involves | Read |
| --- | --- |
| Writing, designing, or refactoring MoonBit code, tests, or `.mbtx` scripts | [CODING_STANDARDS.md](CODING_STANDARDS.md) |
| Reviewing a diff, branch, or pull request | [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md) |
| Repository layout and module overview | [README.md](README.md) |
| Server trial runs and web UI architecture | [docs/guides/web-ui.md](docs/guides/web-ui.md) |
| Desktop shell builds and trials | [apps/desktop-host/README.md](apps/desktop-host/README.md) |
| Tools CLI release and consumer migration | [apps/tools/README.md](apps/tools/README.md) |

## Toolchain

- `mise` installs and pins every tool (`.config/mise/config.toml`). Run `mise trust` and then `mise install` once.
- The MoonBit version is pinned there. Change it in the version field and in each URL together.
- `moon.work` lists the workspace members. `moon build`, `moon test`, `moon check` and `moon fmt` at the root act on all of them.

## Coding standards and task scripts

All MoonBit architecture, domain modeling, error handling, testing, property-based law, and `.mbtx` script rules live in [CODING_STANDARDS.md](CODING_STANDARDS.md). Read it before designing or writing code.

- **Core principles (summary):** Functional core / imperative shell; Domain Modeling Made Functional (no primitive obsession; parse, do not validate; smart constructors; discriminated unions and typestate; keep serializable wire/persistence DTOs distinct from core business types; open-closed traits); MoonBit custom constructors (`fn Foo::Foo(...)`); immutable value graphs; property-based laws under `tests/<area>-laws/` and Gherkin acceptance tests under `tests/<area>-acceptance/`.
- **Task scripts:** Write task and automation scripts in MoonBit as standalone `.mbtx` files under `scripts/` (never bash or PowerShell), run via `moonx scripts/<name>.mbtx`, and declared in `.config/mise/config.toml`. Follow the `.mbtx` rules in [CODING_STANDARDS.md](CODING_STANDARDS.md#4-task-scripts).

## Pre-push checks

`mise run lint` and `mise run validate` must pass before a push. `mise run test:browser` runs the OKF browser store checks, the checks of the web UI and the Rego policy modules in headless Chromium, WebKit and Firefox (`-- --install` installs the three browsers first). `mise run test:launch` runs the launch scenarios with the real `mission-control` command, native and wasm; `mise run test` does not run them. `mise run test:rego-wasm` runs Rego policy modules in the OPA SDKs for npm and Java and compares them with `opa build`; `mise run test` does not run it. The git hooks are managed by [lefthook](https://lefthook.dev/) and defined in `lefthook.yml`. Install them once with `mise run hooks:install`. The pre-commit hook runs `moon fmt --check` and `moon check --deny-warn`. The pre-push hook runs lint, validate and test. `mise run check` runs lint, validate, test, test:launch, test:rego-wasm and build, which is what CI runs.

`pkgs/server/ui/bundle.mbt` is the minified script of `apps/web`. `mise run web:bundle` makes it. Run it after each change of `apps/web`, of a package that it uses, or of the MoonBit or Bun version, and commit the file with the change. `mise run validate` fails when the file is old. A comment can also change the script, because it has the line numbers of some calls. Do not edit the file, and do not merge it by hand: run the task again. The task also writes the page icon into `pkgs/server/ui/icon.mbt`, from `docs/assets/brand/icons/favicon-32.png`.

## CI checks

- `ci-ok` is the only check that a merge into `main` needs. It includes each CI job except the smoke tests on macOS, because GitHub often has no free macOS machine. Add each new job of `ci.yml` to `needs` of `ci-ok`. `scripts/ci-scope.mbtx` tests this list.
- `.github/workflows/smoke-tests.yml` has the tests that are different on each system. CI runs them for Linux and Windows in `smoke-tests`, and for macOS in `smoke-tests-macos`. A failure on macOS does not stop a merge, but it stops the next release. Look at it before you merge.
- A run without new code runs only lint and validate, and skips each other job. A run has no new code when it changes only `openspec/changes/`, `openspec/specs/` or `openspec/ears.yaml`, or when the same code already passed in the same pull request. `.github/actions/scope` decides this, and each job reads the answer in its `if`. A pull request from a fork with code always runs in full.
- After a revert on `main`, update each open branch that has the reverted commits before you merge it. Its old result can be from a light run.
- Push a tick in `tasks.md` after the checks of the code passed, not before. A new push cancels the older run, and code without a result runs again.
- A test that reads the real `openspec/` folder must be in `mise run validate:openspec`, because no other test runs for a change of only requirements.
- An administrator can merge a pull request without `ci-ok`, for example when GitHub has no Windows machine. Only the owner of the repository decides this. An agent must not do it without a request.

## Working rules

- Commits use Conventional Commits, in plain English, with no AI attribution and no `Co-Authored-By` lines.
- Run `mise run format` before you commit MoonBit code.
- Production modules go under `pkgs/` for libraries or `apps/` for executables. Acceptance and law suites go under `tests/`. Add every module to `moon.work`.

## Standards enforcement and code review

Review each change against [CODING_STANDARDS.md](CODING_STANDARDS.md) and this file before opening a pull request. The single source of truth for the review checklist is [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md). Every agent wrapper and per-tool skill only points to it; change rules only in `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md`.

| Agent | Reviewer agent | Review skill |
| --- | --- | --- |
| Claude Code | `.claude/agents/code-reviewer.md` | `.claude/skills/code-review/SKILL.md` |
| Codex | `.codex/agents/code-reviewer.toml` | `.agents/skills/code-review/SKILL.md` |
| Cursor | `.cursor/agents/code-reviewer.md` | `.cursor/skills/code-review/SKILL.md` |
| GitHub Copilot | `.github/agents/code-reviewer.agent.md` | `.github/skills/code-review/SKILL.md` |
| Antigravity | `code-review` skill (read-only subagent) | `.agents/skills/code-review/SKILL.md` |
| Gemini CLI | `code-review` skill | `.gemini/skills/code-review/SKILL.md` |
| Grok Build | `code-review` skill | `.grok/skills/code-review/SKILL.md` |
| OpenCode | `.opencode/agents/code-reviewer.md` | `.opencode/skills/code-review/SKILL.md` |
| Muse | `code-review` skill | `.agents/skills/code-review/SKILL.md` |

## Working documents

`.dev/` is a gitignored area for AI-assisted work: specs, plans, brainstorming notes, scratch scripts and their output. Nothing in it is committed.

- Specs: `.dev/docs/superpowers/specs/YYYY-MM-DD-<topic>-design.md`.
- Plans: `.dev/docs/superpowers/plans/YYYY-MM-DD-<topic>-plan.md`.
- Scratch scripts and output: `.dev/scripts/`, `.dev/out/`.
- Write these documents in Markdown, not HTML. Use Mermaid or text diagrams.
- A plan for an OpenSpec change is scratch work that argues from that change. The requirements and `tasks.md` of the change win when they and the plan disagree, and `tasks.md` is the record of progress. Name the OpenSpec task in each task of the plan, and tick it in `tasks.md` when its work is complete and reviewed.
- Never put a spec or plan under `docs/`, and never `git add` anything under `.dev/`.

## Requirements and design (OpenSpec)

`openspec/` holds the committed requirements (`openspec/specs/`) and change proposals (`openspec/changes/`). mise pins the OpenSpec CLI. `openspec/config.yaml` gives the project context and the rules for each artifact. Use OpenSpec for requirements and design that the team keeps. Use `.dev/` only for scratch work.

- Start a change with the `openspec-propose` skill, then use `openspec-apply-change` and `openspec-archive-change`. The other skills are `openspec-explore`, `openspec-update-change` and `openspec-sync-specs`.
- Each agent reads skills from its own folder:

  | Agent | Skills | Start a change |
  | --- | --- | --- |
  | Antigravity | `.agents/skills/` | the `openspec-propose` skill |
  | Claude Code | `.claude/skills/` | `/openspec-propose` |
  | Codex | `.agents/skills/` | `$openspec-propose` |
  | Cursor | `.agents/skills/` | `/openspec-propose` |
  | Gemini CLI | `.agents/skills/` | the `openspec-propose` skill |
  | GitHub Copilot | `.agents/skills/`, `.github/agents/openspec.agent.md` | `/openspec-propose` |
  | Grok Build | `.grok/skills/` | `/openspec-propose` |
  | Muse | `.agents/skills/` | the `openspec-propose` skill |
  | OpenCode | `.opencode/skills/` | the `openspec-propose` skill |

- The Copilot coding agent runs `.github/workflows/copilot-setup-steps.yml`, which installs the pinned toolchain with the shared setup action.
- `mise run openspec:setup` checks the schema and regenerates the core agent skills with isolated global preferences.
- Do not edit the generated skill files. To upgrade OpenSpec, change its version in `.config/mise/config.toml` and run `mise install`. Then run `openspec update`, which regenerates the files for every agent.
- Run `mise run validate:openspec` before you push a change to `openspec/`. `mise run validate` includes it.
- Write each requirement sentence in EARS form, such as `WHEN <trigger>, the <system> SHALL <response>`. The OKF OpenSpec profile checks this (`openspec-requirement-not-ears`) in `tests/okf-openspec-acceptance`. When a requirement names its subject without a determiner, such as `Text comparison SHALL ...`, add the system noun to `openspec/ears.yaml`.
- Write designs in Markdown, as `design.md`. The schema is `moonrockz-design`, in `openspec/schemas/moonrockz-design/`. The tools release packages this directory for other projects. When you change guidance that fits both this schema and `html-design`, change both. Some archived changes have a `design.html` from the earlier `html-design` schema. Keep those files as they are.

## Shared OpenSpec extension

Other repositories use this extension. Mission Control does not use it for its own changes.

- `apps/openspec-ext` owns the portable html-design schema and templates. Edit `bundle.mbt`, then run `mise run openspec:install`, which updates the installed copy in `tests/openspec-ext-fixtures/`. Do not edit the managed files there.
- `mise run openspec:check` verifies the lock and the files of that copy. Both tasks run `apps/tools` from source. See `apps/openspec-ext/README.md`.
- `apps/tools` (`moonrockz/mission-control-tools`) is the `mission-control-tools` command that consumers pin with mise. Its migration guide for consumers is `apps/tools/README.md`.
- Repository tracking policy belongs in this file and project config, not the shared bundle.

## Product layout

- `pkgs/contracts` (`moonrockz/mission-control-contracts`) holds the commands the CLI, the web UI and the desktop shell share. `version()` gives the workspace version as a `Version` value.
- `pkgs/server` (`moonrockz/mission-control-server`) is the server process, with the functions that find, start, call and stop it. The root package is boundary code and builds on `native` and `wasm`. Its pure package `core` has no I/O and builds on four targets: it has the rules for instance folders, ports, folder paths, the project list and the login. The ports are 3090 (`stable`), 3091 (`insiders`), 3092 (`nightly`) and 3093 (`dev`); each other instance gets a free port. A build from the repository uses `stable`, which can be the server of the user. For a trial, set `MISSION_CONTROL_HOME` to a temporary folder, use `--port 0` and `--no-open`, and stop the server after it. See `docs/guides/web-ui.md`.
- `pkgs/mdc` (`moonrockz/mdc`) adds YAML frontmatter to cmark documents and exposes immutable cursors, visitors, folds and bottom-up reduction for downstream format modules such as OKF.
- `pkgs/ears` (`moonrockz/ears`) parses immutable EARS requirements and extracts specifications from plain text, Markdown and existing MDC documents, retaining diagnostics and source origins.
- `pkgs/rego` (`moonrockz/rego`) is the Rego v1 policy engine, without I/O. Its packages `policy` (a policy with entrypoints and host builtins), `abi` (the OPA Wasm ABI 1.3) and `bundle` (makes a `policy.wasm`) build on four targets. `wasm` is the engine module of a `policy.wasm`. It builds on `wasm-gc` only and has no rules of its own. `mise run rego:engine` builds it and completes it with Binaryen, as `_build/rego-engine/rego-engine.wasm`. Only this task and the ones that use the engine install Binaryen. When you change the payload format, change `payload_version` and the name of the marker export in `wasm` and in `scripts/rego-engine.mbtx` together.
- `pkgs/okf` (`moonrockz/okf`) reads, queries, validates and edits OKF v0.3 bundles (with v0.2 compatibility) on top of `moonrockz/mdc`. The core is pure and synchronous; storage, index and search providers are async traits in `moonrockz/okf/provider`, with in-memory, file system (`fs`, native and wasm), Node.js (`fs/node`), browser (`fs/browser`) and IndexedDB (`idb`) stores. Producer conventions go in profiles; `moonrockz/okf/openspec` is the shipped OpenSpec profile. The morphir profile exists only in `tests/okf-acceptance`.
- `tests` (`moonrockz/mission-control-tests`) contains acceptance suites and property laws. It is a workspace member and is excluded from both publish lists.
- `apps/cli` (`moonrockz/mission-control-cli`) is the `mission-control` command. `preferred_target` is `wasm`, so `moonx` runs it. Its packages `command`, `request` and `output` are pure: `command` gets the server and the desktop app through the trait `Launcher`. The module imports `apps/desktop` for the arguments of the app, and it does not import Proton. Its package `downloads` makes each connection for a download, with the proxy and the certificates of the user. Write to standard output and standard error with `moonbitlang/core/async/stdio`, because the log uses it too, and `moonbitlang/async/stdio` has another lock. Its package `archives` installs the desktop app from the archives of a release (`ArchiveProvider`). It is boundary code, and the rules are in `apps/desktop`. The name of the package has no `install`, `setup` or `update`, because Windows asks for administrator rights for a test program with such a name.
- `apps/web` (`moonrockz/mission-control-web`) is the Rabbita page. It is JavaScript only (`supported_targets = "js"` in `moon.mod` and `moon.pkg`) and mounts into the element `app`. The server has its script in `pkgs/server/ui/bundle.mbt` (`mise run web:bundle`).
- `apps/desktop` (`moonrockz/mission-control-desktop`) has the pure rules of the desktop app: the arguments, the file that names the instance of an installed app, the identifier, the title, the list of a release, and the traits `DesktopProvider` and `ReleaseSource`. It builds on four targets and does not import Proton.
- `apps/desktop-host` (`moonrockz/mission-control-desktop-host`) is the desktop app: a Proton window on the server, which it starts with its own executable and `serve`. It is not published and is not in the root `moon.work`, because a member with Proton makes each build need the CEF SDK. It has its own `moon.work`. `mise run format`, `mise run lint` and `mise run validate:versions` include it, `moon build`, `moon test` and `moon check` at the root do not. The type check needs no CEF SDK with `PROTON_CEF_SETUP_BOOTSTRAP=1`. `mise run desktop:package` builds the app and writes the files of a release. `mise run desktop:install` does the same and installs them with `mission-control desktop install --from`, for the instance `dev` or for another one with `-- --instance NAME`, in `desktop/<instance>` below the base folder (on macOS in `~/Applications`, with a link there). `mission-control desktop` starts it. On Linux, the task does not make a package of Proton: the apps share one engine in `desktop/_engine.<name>`, and Proton has an engine for x64 only. Put each rule that a test can check in `apps/desktop`. For a trial, use a temporary `MISSION_CONTROL_HOME` and also an instance with its own name, because the app has one window for each instance name. Start it from a terminal: the Explorer does not give it the variables of the terminal, so it would use the real base folder. See `apps/desktop-host/README.md`.

## Release process

Mission Control publishes to mooncakes.io and GitHub Releases, and records every release in `CHANGELOG.md`. The published modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mdc`, `moonrockz/ears`, `moonrockz/okf`, `moonrockz/mission-control-desktop`, `moonrockz/mission-control-cli`, `moonrockz/openspec-ext` and `moonrockz/mission-control-web`. The GitHub release also has the desktop app for three platforms.

- `mise run release:status` checks that main, the tags, the GitHub release and mooncakes.io agree. Each problem it prints names the command that fixes it.
- All modules except `apps/tools` share one version, also `apps/desktop-host`. The root `moon.mod` is the source of truth. `mise run validate:versions` fails when a module, a sibling import or the contract version text (`current_version` in `pkgs/contracts`) has another version. `moonx scripts/versions.mbtx set X.Y.Z` rewrites them. The first release is `0.0.1`.
- To release, run `mise run release:prepare [X.Y.Z]` on a clean working tree. It computes the next version with git-cliff (`cliff.toml`), sets the version everywhere, writes the UI bundle, prepends the section to `CHANGELOG.md`, commits `chore(release): vX.Y.Z` on `release/vX.Y.Z`, pushes it and opens a draft pull request. `--local` stops before the push.
- Replace the highlights comment in `CHANGELOG.md` with a few sentences. Push, then run `mise run release:refresh`. Then merge. Do not bump the version in another pull request.
- The merge changes `moon.mod` on main, so the Release workflow (`.github/workflows/release.yml`) runs. The jobs are `plan`, `validate`, `binaries`, `build-desktop`, `build`, `smoke`, `smoke-desktop`, `smoke-engine`, `smoke-tests`, `publish` and `release`.
- `binaries` (`.github/workflows/binaries.yml`, which CI calls too) builds each native binary in its own job, at the same time, with `moonx scripts/dist.mbtx build-binary TARGET`. Five are built on Linux with `moonx moonrockz/zig-cross@0.4.1`. Windows is built on a Windows runner, because a cross-built Windows binary reads its arguments wrongly. `build` downloads the binaries into `_build/binaries/` and packs them. Add a new native target to the matrix of `binaries.yml` and to `scripts/dist.mbtx` together.
- `build-desktop` builds the app on a machine of each platform, and `mise run release:desktop` adds the files to `dist/` with one `desktop.json`. `smoke-desktop` installs the app from `dist/` with the command of the release and starts its server.
- `build` also makes `rego-engine-vX.Y.Z.wasm`. `smoke-engine` checks the checksums of `dist/` and runs Rego policy modules with this engine in the OPA SDK for npm.
- `smoke-tests` runs the launch scenarios and the desktop checks on macOS and Windows, because a pull request can be merged without the macOS result.
- `publish` needs the `MOONCAKES_USER_TOKEN` org secret. It runs after `smoke`, `smoke-desktop`, `smoke-engine` and `smoke-tests`. A mooncakes.io version is permanent.
- A pull request that changes a release file, and a manual run with `dry_run`, run the jobs before `publish` only. They never publish and never create a release. A pull request does not run them again for the same code after they passed.
- A new push to a pull request cancels its older CI and Release runs. Runs on main, manual runs and releases are never cancelled this way.
- **Re-run failed jobs.** After a transient failure, use "Re-run failed jobs" on the run. `publish` skips a version that is already published. `release` uploads only the missing assets.
- Write commit and pull request titles for the changelog: the squash-merge title is the changelog line.

The tools CLI (`apps/tools`) has its own GitHub releases. They include native binaries and the `moonrockz-design.zip` schema archive:

- Its version is in `apps/tools/moon.mod`, not the root. `mise run validate:versions` checks both families; `moonx scripts/versions.mbtx set` does not change the tools family, and `set-tools X.Y.Z` changes only that family.
- Its tags are `tools-vX.Y.Z` and its changelog is `apps/tools/CHANGELOG.md`. A merge that changes either file on main runs `.github/workflows/release-tools.yml`, which releases a version that has a changelog section with highlights and no complete release. A tools release is never marked latest.
- The workflow has no pull request trigger. Use `gh workflow run release-tools.yml -f dry_run=true` for a dry run; it builds, attests and smoke checks all five platforms.
- `mise run release:tools-status` checks the tag, the release and the latest release. The steps are in `apps/tools/README.md`.

The two copies of the publish list, in `scripts/publish.mbtx` and `scripts/release.mbtx`, must stay equal. A script test checks that.
