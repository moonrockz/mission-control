# Proposal

## Why

A live trial of Mission Control (`0.15.0`) on `moonrockz/eventing-scala` (an sbt and Scala 3 workspace with `openspec/` and no OKF bundle) showed that core OpenSpec review, delivery runs, and rules already work without an OKF bundle, while four concrete usability problems block day-to-day use:

1. Every command group (`mission-control kb help`, `project help`, `workspace help`, `product help`, `run help`) fails with `unknown command`, `mission-control kb --help` exits with `2`, and `mission-control help kb` ignores `kb`.
2. `mission-control kb validate openspec` and `mission-control kb validate .` fail with `no OKF bundle is at or above ...` unless the caller adds `--use openspec` and names `openspec` directly, even though the server already discovers `openspec/` automatically.
3. The `Problems` drawer reports 150 false-positive warnings on `eventing-scala`: `should_skip_walk_dir` scans inside `.agents/`, `.claude/`, `.codex/`, `.cursor/`, `.beads/`, and `.github/`; the outside-bundles `stray-markdown` scan runs even when a workspace has zero OKF bundles; and `concept-missing-description` fires on every profile-derived OpenSpec document that has no YAML frontmatter.
4. Clicking a problem row in `Problems` fails to reach the right location in several common cases: scrolling to a source line races with asynchronous document-text loading, configuration problems (`mission-control.toml`, `User configuration`, `System configuration`) have no destination even though the built-in config editor exists, rule-plan and policy-file problems open `Rules` without selecting the matching policy or rule, product documents without a line do not open the `Products` view, and document links become unclickable when `intent`, `knowledge`, or `products` lists have not yet loaded on views such as `Products`.

Solving these four gaps makes multi-language, non-OKF consumer repositories clean and actionable in both the CLI and web UI without inventing synthetic product models.

## What Changes

- **Uniform CLI group help:** Accept `<group> help`, `<group> --help`, `<group> -h`, and `help <group>` across every noun command group (`kb`, `kb rules`, `kb profiles`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`), plus `help <command>` for full commands (including `help desktop`), printing usage to stdout and exiting `0`. Preserve exit code `2` on stderr for a bare group with no verb, preserve `desktop <folder>` (so `desktop help` still means open folder `help`), and reject unknown help targets (`help nope`) with exit code `2`.
- **Automatic `openspec/` discovery in `kb validate`:** Discover a directory named `openspec` (containing `specs/`, `changes/`, or `config.yaml`) at, directly under, or enclosing a target and activate the built-in `openspec` profile on the policy root layer for it without requiring `--use openspec`, matching server discovery.
- **Noise-free `Problems` evaluation on consumer workspaces:**
  - Skip hidden agent, tooling, and build directories (`.agents`, `.claude`, `.codex`, `.cursor`, `.gemini`, `.grok`, `.opencode`, `.github`, `.beads`, `.bsp`, `.bloop`, `.metals`) during workspace Markdown walks.
  - Run the outside-bundles `stray-markdown` scan only when the workspace has at least one OKF bundle.
  - Restrict `concept-missing-description` to concepts with written YAML frontmatter so profile-derived documents (such as OpenSpec `spec.md`, `proposal.md`, `design.md`, `tasks.md`) do not emit unactionable warnings.
- **Direct problem-link navigation in the web UI:**
  - Replay pending source-line scroll when `DocumentTextRead` arrives so clicking a document problem from any perspective scrolls directly to and highlights the target line in `Source` mode.
  - When the `Problems` drawer is open, ensure `intent`, `knowledge`, and `products` lists load so document and product problem rows resolve their destinations from any starting view.
  - Route configuration problems (`Configuration(path)` and the `Other` labels `User configuration`, `System configuration`, and `Workspace configuration`) to the matching scope in the main-canvas configuration code editor (`ConfigEditorSurface`), jumping the CodeMirror cursor/viewport to `line` whenever a problem carries one, and keep `F8`/`Shift+F8` working while the `Problems` drawer is open on the configuration editor.
  - Route `RulePlan` and `PolicyFile` problems to `Knowledge -> Rules` selecting the matching policy (and rule when `WireProblemSource::Rule(rule)` carries a rule name).
  - Route document problems with no line whose document is a declared Product, Product Suite, or Component to that item in the `Products` view.

### Out of Scope

- Parsing `build.sbt` or other build-tool files (`Cargo.toml`, `package.json`, Gradle) into `Products` or a module inventory.
- Adding line numbers to `SourceProblem` on the wire (configuration problems open the editor scope and jump to a line only when a problem carries `line: Some(n)`).
- UI views for `.beads/` issues or `openspec/port.yaml` parity reports.
- A Scala structure provider extension (`kits/scala`) or a general source-code file browser in `apps/web`.

## Capabilities

### New Capabilities

### Modified Capabilities

- `contracts/commands`: Accept `<group> help`, `<group> --help`/`-h`, `help <group>`, and `help <command>` with exit code `0`, and reject unknown help targets (`help nope`) with exit code `2`.
- `cli/kb-validate`: Automatically discover an `openspec/` tree at, directly under, or enclosing a target and activate the built-in `openspec` profile on the policy root layer without requiring `--use openspec`.
- `okf/validation`: Restrict `concept-missing-description` to concepts that carry written frontmatter so profile-derived documents without frontmatter do not trigger false warnings.
- `app/problems`: Skip hidden agent/tooling/build directories during workspace scans, restrict outside-bundles `stray-markdown` reporting to workspaces with at least one OKF bundle, and route problem activations directly to the target line in source/config editors or the matching item in structured views (`Rules`, `Products`, `Review`, `Knowledge Base`, `Plan`) without trapping `F8`.

## Tracking

- GitHub issue: [#148](https://github.com/moonrockz/mission-control/issues/148) (standard flow; trial findings recorded in `#148` comment `issuecomment-7643942054`).

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/`)
  - `moonrockz/okf` (`pkgs/okf/`)
  - `moonrockz/mission-control-server` (`pkgs/server/`, including rebuilt `pkgs/server/ui/bundle.mbt`)
  - `moonrockz/mission-control-cli` (`apps/cli/`)
  - `moonrockz/mission-control-web` (`apps/web/`)
- **Tests affected:** `pkgs/contracts/`, `apps/cli/command/` (including `validate_test.mbt`), `pkgs/okf/`, `pkgs/server/`, `apps/web/state/` (including `problems_wbtest.mbt`), `tests/launch-browser/launch.spec.cjs`, and `tests/okf-acceptance/`.
- **Compatibility:**
  - No breaking wire contract changes.
  - `mission-control help <unknown>` changes from printing top-level help with exit `0` to reporting an unknown command error with exit `2`.
  - `mission-control kb validate .` in a mixed workspace (containing both an OKF bundle and an `openspec/` directory) now also validates `openspec/` automatically, which can add OpenSpec findings and affect `--strict` or error exit codes.
