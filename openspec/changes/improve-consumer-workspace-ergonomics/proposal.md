# Proposal

## Why

A live trial of Mission Control (`0.15.0`) on `moonrockz/eventing-scala` (an sbt and Scala 3 workspace with `openspec/` and no OKF bundle) showed that core OpenSpec review, delivery runs, and rules already work without an OKF bundle, while four concrete usability problems block day-to-day use:

1. Every command group (`mission-control kb help`, `project help`, `workspace help`, `product help`, `run help`) fails with `unknown command`, `mission-control kb --help` exits with `2`, and `mission-control help kb` ignores `kb`.
2. `mission-control kb validate openspec` and `mission-control kb validate .` fail with `no OKF bundle is at or above ...` unless the caller passes `--use openspec` and names `openspec` directly, even though the server already discovers `openspec/` automatically.
3. The `Problems` drawer reports 150 false-positive warnings on `eventing-scala`: `should_skip_walk_dir` scans inside `.agents/`, `.claude/`, `.codex/`, `.cursor/`, `.beads/`, and `.github/`; the outside-bundles `stray-markdown` scan runs even when a workspace has zero OKF bundles; and `concept-missing-description` fires on every profile-derived OpenSpec document that has no YAML frontmatter.
4. Clicking a problem row in `Problems` fails to reach the exact location in several common cases: scrolling to a source line races with asynchronous document-text loading, configuration problems (`mission-control.toml`, `User configuration`, `System configuration`) have no destination even though the built-in config editor exists, rule-plan and policy-file problems open `Rules` without selecting the matching rule or policy, dictionary file problems have no destination, and document links become unclickable when `intent` or `knowledge` lists have not yet loaded on views such as `Products`.

Solving these four gaps makes multi-language, non-OKF consumer repositories clean and actionable in both the CLI and web UI without inventing synthetic product models.

## What Changes

- **Uniform CLI group help:** Accept `<group> help`, `<group> --help`, `<group> -h`, and `help <group>` across every command group (`kb`, `kb rules`, `kb profiles`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`, `desktop`), printing group usage to stdout and exiting `0`. Preserve exit code `2` on stderr for a bare group with no verb.
- **Automatic `openspec/` discovery in `kb validate`:** Discover an OpenSpec tree at, above, or directly under a directory target (for example `.` or `openspec`) and activate the built-in `openspec` profile for that tree automatically, matching server discovery.
- **Noise-free `Problems` evaluation on consumer workspaces:**
  - Skip hidden agent, tooling, and build directories (`.agents`, `.claude`, `.codex`, `.cursor`, `.gemini`, `.grok`, `.opencode`, `.github`, `.beads`, `.bsp`, `.bloop`, `.metals`) during workspace Markdown walks.
  - Run the outside-bundles `stray-markdown` scan only when the workspace has at least one OKF bundle.
  - Restrict `concept-missing-description` to concepts with written YAML frontmatter so profile-derived documents (such as OpenSpec `spec.md`, `proposal.md`, `design.md`, `tasks.md`) do not emit unactionable warnings.
- **Direct problem-link navigation in the web UI:**
  - Replay pending source-line scroll after asynchronous document-text load completes so clicking a document problem from any perspective scrolls directly to and highlights the target line in `Source` mode.
  - Ensure `intent` and `knowledge` destination indexes load when the `Problems` drawer is active so document problems stay clickable from `Products` or other views.
  - Route configuration problems (`mission-control.toml`, local override, `User configuration`, `System configuration`) to the main-canvas configuration code editor (`ConfigEditorSurface`) and jump the editor cursor/viewport to the problem line when present.
  - Route `RulePlan` and `PolicyFile` problems to `Knowledge -> Rules` with the matching rule or policy selected.
  - Route `.mission-control/dictionary/` problems to `Knowledge -> Data Dictionary`, and preserve structured-view navigation (Products / Review / KB) when a problem has no source line or targets a declared product or structured item.

### Out of Scope

- Parsing `build.sbt` or other build-tool files (`Cargo.toml`, `package.json`, Gradle) into `Products` or a module inventory.
- UI views for `.beads/` issues or `openspec/port.yaml` parity reports.
- A Scala structure provider extension (`kits/scala`) or a general source-code file browser in `apps/web`.

## Capabilities

### New Capabilities

### Modified Capabilities

- `contracts/commands`: Accept `<group> help`, `<group> --help`/`-h`, and `help <group>` across every command group with exit code `0`.
- `cli/kb-validate`: Automatically discover an `openspec/` tree at, above, or under a directory target and activate the built-in `openspec` profile for it without requiring `--use openspec`.
- `okf/validation`: Restrict `concept-missing-description` to concepts that carry written frontmatter so profile-derived documents without frontmatter do not trigger false warnings.
- `app/problems`: Skip hidden agent/tooling/build directories during workspace scans, suppress outside-bundles `stray-markdown` reporting when a workspace has no OKF bundle, and route problem activations directly to the target line in source/config editors or the matching item in structured views (`Rules`, `Data Dictionary`, `Products`, `Review`, `Knowledge Base`, `Plan`).

## Tracking

- GitHub issue: [#148](https://github.com/moonrockz/mission-control/issues/148) (standard flow; trial findings recorded in `#148` comment `issuecomment-7643942054`).

## Impact

- **Published modules affected:**
  - `moonrockz/mission-control-contracts` (`pkgs/contracts/`)
  - `moonrockz/okf` (`pkgs/okf/`)
  - `moonrockz/mission-control-server` (`pkgs/server/`, including rebuilt `pkgs/server/ui/bundle.mbt`)
  - `moonrockz/mission-control-cli` (`apps/cli/`)
  - `moonrockz/mission-control-web` (`apps/web/`)
- **Tests affected:** `apps/cli/command/`, `pkgs/contracts/`, `pkgs/okf/`, `pkgs/server/`, `apps/web/`, `tests/launch-browser/`, and `tests/okf-acceptance/`.
- **Compatibility:** Additive and bug-fix behavior; no breaking wire contract changes.
