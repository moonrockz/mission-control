# Agent Instructions

This is a [MoonBit](https://docs.moonbitlang.com) monorepo for Mission Control. Read [README.md](README.md) for the layout.

## Toolchain

- `mise` installs and pins every tool (`.config/mise/config.toml`). Run `mise trust` and then `mise install` once.
- The MoonBit version is pinned there. Change it in the version field and in each URL together.
- `moon.work` lists the workspace members. `moon build`, `moon test`, `moon check` and `moon fmt` at the root act on all of them.

## Task scripts

Write task and automation scripts in MoonBit, as standalone `.mbtx` scripts, not as bash or PowerShell. One script then works on every platform, and it uses the toolchain that mise already installs.

- Put the script in `scripts/` and run it with `moonx scripts/<name>.mbtx`.
- Declare its mise task in `.config/mise/config.toml`: `run = "moonx scripts/<name>.mbtx"`.
- Pin the version of each import: `"moonbitlang/async@0.22.10/process"`. Use `moonbitlang/async` for processes (`@process.run`, `@process.collect_output`), files (`@fs`) and `@stdio`; `moonbitlang/core/env` for `@env.args()`, environment variables and `@env.exit`.
- `@env.args()` has the script binary at index 0. Task arguments start at index 1 (`mise run task -- arg`).
- Put the `import { ... }` block in frontmatter, between two `----` lines at the start of the file, and put the doc comment after it. MoonBit 0.10.18 warns (`unfenced_import`) about an import block outside frontmatter, and `--deny-warn` makes the warning an error. Frontmatter needs MoonBit 0.10.17+d971670cd or later.
- A `.mbtx` file cannot start with a shebang line, so a mise file task cannot be a `.mbtx` file. Keep the toml task declaration.
- Exit with 1 for a failure and 2 for a usage error, through the script's copy of the `ExitCode` enum. Do not print and continue. `scripts/test-scripts.mbtx` checks that every copy of `ExitCode` is the same.
- Parse arguments and inputs once into types, such as a backend or a release trigger, and stop with a usage error for an argument that the script does not know.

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

## Development style

- Prioritize functional programming. Use a functional core for domain rules and transformations, with an imperative shell for I/O, external services and orchestration. Pass dependencies and inputs explicitly; return values and decisions from the core for the shell to act on.
- Model the domain with meaningful types, as the Domain types section below requires.
- Prefer immutable domain values and public contracts. Hide representations and use smart constructors to establish invariants. Validate external data at boundaries, then pass validated values through the core.
- Use MoonBit's custom constructor functions for APIs we own: `fn Foo::Foo(...) -> Foo`, or `fn Fallible::Fallible(...) -> Fallible raise MyErrorType` for fallible construction. Prefer these over `::new`; call them as `Foo(...)` or `Foo::Foo(...)` when qualification is needed. Keep smart constructor validation and representation hiding in place. Use dependency APIs as provided.
- Protect immutability through the whole value graph. Do not expose mutable maps, arrays or other aliases that let callers invalidate a domain value. Use immutable views or defensive copies where needed.
- Avoid shared mutable state in the core. Express state changes as explicit transitions that produce new values; keep ownership and data flow clear.
- Use functional domain modeling and algebraic data types. Represent alternatives with enums and related data with structs. Make invalid states unrepresentable and handle alternatives with exhaustive pattern matching.
- Use typestate when operations depend on lifecycle or validation state. Give states distinct types and expose valid transitions through their APIs, so the compiler enforces operation order. Avoid boolean flag combinations and repeated runtime guards for facts already established by a type. Keep runtime checks for conditions that types cannot guarantee.
- Imperative algorithms and local mutation are allowed inside implementations for performance. Keep that mutation encapsulated, prevent mutable aliases from escaping, and preserve the observable behavior and invariants of the functional API.

## Domain types

Do not use primitive obsession. Parse, do not validate. Make invalid states
unrepresentable. These rules come before convenience, and the `code-reviewer`
agents check them first.

- When a value has rules, make a type for it. Do not use a raw `String`, `Int`,
  `Array` or `Map` for it. Examples: names, labels, keys, paths, identifiers, limits,
  levels, durations and exit codes.
- Give each type a smart constructor in this repository's constructor style, for
  example `fn AppName::AppName(text : String) -> AppName raise NameError`. Keep the
  fields private, so the constructor is the only way to make a value. Do not use a
  `pub(all)` struct or a public tuple struct for a value that has rules.
- Parse one time, at the boundary where the raw value enters. After the parse, pass
  the type, not the raw value. Do not check the same rules again later.
- Use an enum for a fixed set of cases, not a string or an integer code.
- When a value is valid by construction, give a constructor that cannot fail, for
  example a constant (`ExitCode::success()`) or a value derived from another valid
  value.
- A parse failure is a typed `suberror` that names the input and the rule it breaks.
- Test each rule of a smart constructor with values on each side of the limit.
- Free text that has no rules, such as a title, a description or a message, can stay
  a `String`. Say so in the doc comment when the choice is not obvious.

## Testing style

- Write acceptance tests with `moonrockz/moonspec`, using Gherkin features and step definitions under `tests/<area>-acceptance/`. Exercise public APIs and describe observable behavior. Keep scenario state local to each World.
- Use `moonrockz/expect` for assertions. Group related independent assertions with `expect_all` and use the supplied scope's `s.expect` so one failure does not hide the others. Keep prerequisite checks outside the soft assertion group when later checks require their values.
- Establish domain and traversal laws with property-based tests under `tests/<area>-laws/`, using Expect's `for_all` and MoonBit QuickCheck. Generate valid domain inputs by construction, supply shrinkers that preserve validity, and set explicit seeds, case counts and size limits so failures are reproducible.
- Keep focused unit and implementation regression tests beside the package. Acceptance tests and laws belong to the unpublished `tests` workspace module. Declare target restrictions per package in `moon.pkg`; the test task discovers packages recursively.

## Review guidelines

Review each change against this file. The full checklist is the skill
`.agents/skills/code-review/SKILL.md`. It is the one source for every agent tool:
the `code-reviewer` agents in `.claude/agents/`, `.cursor/agents/`, `.codex/agents/`
and `.github/agents/` only point to it. A tool without one of these formats, such as
Grok Build or Muse, reads the skill file directly. Change the checklist only in the
skill. Report these as problems:

- A raw primitive for a domain value that has rules, a check that repeats rules after
  a parse, or a public way to make a value that breaks its rules (Domain types).
- I/O outside the boundary code (task scripts, apps, the OKF store packages,
  `pkgs/server` without its package `core`, and tests), or mutable public state.
- Behavior, a public API or a requirement that changes without an OpenSpec change,
  or code that disagrees with the spec, the design or the ticked tasks.
- Library code that does not build and test on `wasm`, `wasm-gc`, `js` and `native`
  without a comment in `moon.pkg` that gives the reason for its target limit, or a
  `warnings` override without a comment that gives the reason and when to remove it.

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
- Each agent reads the skills from its own folder:

  | Agent | Skills | Start a change |
  | --- | --- | --- |
  | Claude Code | `.claude/skills/` | `/openspec-propose` |
  | Codex | `.agents/skills/` | `$openspec-propose` |
  | Cursor | `.agents/skills/` | `/openspec-propose` |
  | Grok Build | `.grok/skills/` | `/openspec-propose` |
  | GitHub Copilot | `.agents/skills/`, `.github/agents/openspec.agent.md` | `/openspec-propose` |
  | Muse | `.agents/skills/` | the `openspec-propose` skill |

- The Copilot coding agent runs `.github/workflows/copilot-setup-steps.yml`, which installs the pinned toolchain with the shared setup action.
- `mise run openspec:setup` checks the schema and regenerates the core agent skills with isolated global preferences.
- Do not edit the generated skill files. To upgrade OpenSpec, change its version in `.config/mise/config.toml` and run `mise install`. Then run `openspec update`, which regenerates the files for every agent.
- Run `mise run validate:openspec` before you push a change to `openspec/`. `mise run validate` includes it.
- Write each requirement sentence in EARS form, such as `WHEN <trigger>, the <system> SHALL <response>`. The OKF OpenSpec profile checks this (`openspec-requirement-not-ears`) in `tests/okf-openspec-acceptance`. When a requirement names its subject without a determiner, such as `Text comparison SHALL ...`, add the system noun to `openspec/ears.yaml`.
- Write designs in Markdown, as `design.md`. The schema is `moonrockz-design`, in `openspec/schemas/moonrockz-design/`. The tools release packages this directory for other projects. When you change guidance that fits both this schema and `html-design`, change both. Some archived changes have a `design.html` from the earlier `html-design` schema. Keep those files as they are.

## Shared OpenSpec extension

Other repositories use this extension. Mission Control does not use it for its own changes.

- `apps/openspec-ext` owns the portable html-design schema and templates. Edit `bundle.mbt`, then run
  `mise run openspec:install`, which updates the installed copy in `tests/openspec-ext-fixtures/`. Do not edit the
  managed files there.
- `mise run openspec:check` verifies the lock and the files of that copy. Both tasks run `apps/tools` from
  source. See `apps/openspec-ext/README.md`.
- `apps/tools` (`moonrockz/mission-control-tools`) is the `mission-control-tools` command that consumers pin
  with mise. Its migration guide for consumers is `apps/tools/README.md`.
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
- `apps/web` (`moonrockz/mission-control-web`) is the Rabbita page. It is JavaScript only and mounts into the element `app`. The server has its script in `pkgs/server/ui/bundle.mbt` (`mise run web:bundle`).
- `apps/desktop` (`moonrockz/mission-control-desktop`) has the pure rules of the desktop app: the arguments, the file that names the instance of an installed app, the identifier, the title, the list of a release, and the traits `DesktopProvider` and `ReleaseSource`. It builds on four targets and does not import Proton.
- `apps/desktop-host` (`moonrockz/mission-control-desktop-host`) is the desktop app: a Proton window on the server, which it starts with its own executable and `serve`. It is not published and is not in the root `moon.work`, because a member with Proton makes each build need the CEF SDK. It has its own `moon.work`. `mise run format`, `mise run lint` and `mise run validate:versions` include it, `moon build`, `moon test` and `moon check` at the root do not. The type check needs no CEF SDK with `PROTON_CEF_SETUP_BOOTSTRAP=1`. `mise run desktop:package` builds the app and writes the files of a release. `mise run desktop:install` does the same and installs them with `mission-control desktop install --from`, for the instance `dev` or for another one with `-- --instance NAME`, in `desktop/<instance>` below the base folder (on macOS in `~/Applications`, with a link there). `mission-control desktop` starts it. On Linux, the task does not make a package of Proton: the apps share one engine in `desktop/_engine.<name>`, and Proton has an engine for x64 only. Put each rule that a test can check in `apps/desktop`. For a trial, use a temporary `MISSION_CONTROL_HOME` and also an instance with its own name, because the app has one window for each instance name. Start it from a terminal: the Explorer does not give it the variables of the terminal, so it would use the real base folder. See `apps/desktop-host/README.md`.

`apps/web` sets `supported_targets = "js"` in `moon.mod` and in `moon.pkg`. `scripts/test.mbtx` reads the `moon.pkg` line and skips the package on other targets.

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
