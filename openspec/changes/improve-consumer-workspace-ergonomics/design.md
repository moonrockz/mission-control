# Design: Consumer Workspace Ergonomics and Direct Problem Navigation

## Overview

A team opens a multi-language consumer repository such as `moonrockz/eventing-scala` (Scala 3, sbt 2, `openspec/`, `.agents/`, `.beads/`, and no OKF bundle) in Mission Control. Four seams break that journey:

1. Asking the CLI for help on any noun command group (`mission-control kb help`, `mission-control kb --help`, `mission-control help kb`) returns a usage error (`exit 2`) or ignores the group.
2. Running `mission-control kb validate openspec` or `mission-control kb validate .` fails with `no OKF bundle is at or above ...` unless the caller adds `--use openspec` and names `openspec` directly.
3. Opening the workspace in the web UI shows 150 warnings in `Problems`, driven by `should_skip_walk_dir` scanning `.agents/`, `.claude/`, `.codex/`, `.cursor/`, `.beads/`, and `.github/`, by running `stray-markdown` on a workspace with zero OKF bundles, and by `concept-missing-description` firing on every OpenSpec Markdown file.
4. Clicking a problem row in `Problems` can fail to scroll to the target line on a cold document load, treats configuration files as unclickable text, opens `Rules` without selecting the matching policy or rule, does not open `Products` for declared product documents without a line, and loses document links when opened from views whose `intent`, `knowledge`, or `products` lists have not yet loaded.

This design traces each seam across the functional core and imperative shell and records each settled decision (`CLI-1`, `KB-1`, `PROB-1`, `OKF-1`, `NAV-1`, `NAV-2`, `NAV-3`).

---

## Journey 1: Uniform CLI Group Help (`CLI-1`)

A developer runs `mission-control kb help`, `mission-control kb --help`, `mission-control help kb`, `mission-control kb rules help`, or `mission-control help kb validate` to discover commands.

### Design Decision `CLI-1`: Typed `HelpTarget` parser without breaking `Command`

- **Choice:** Keep `Command` in `pkgs/contracts/contract.mbt` backwards-compatible (`Command::Help` stays unchanged) and add a typed `HelpTarget` discriminated union (`TopLevel`, `Group(Noun)`, `CommandHelp(Command)`) with a pure parser `Command::parse_help(args : ArrayView[String]) -> HelpTarget? raise CommandError`.
- **Recognized help forms (all exit `0` on stdout):**
  - `[]`, `["help"]`, `["--help"]`, `["-h"]` -> `Some(TopLevel)`
  - `["help", rest..]` -> parses `rest` as a `Noun` (`Group(noun)`) or full `Command` (`CommandHelp(cmd)`), including `help desktop` -> `CommandHelp(Desktop(Open))`; raises `UnknownCommand` if `rest` matches neither (changing `help nope` from exit `0` to exit `2`).
  - `[<noun...>, "help" | "--help" | "-h"]` -> `Some(Group(noun))` for every `Noun` (`kb`, `kb rules`, `kb profiles`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`).
  - `[<command...>, "--help" | "-h", ...]` (before `--`) -> existing `Request::CommandHelp(command)` (exit `0` on stdout).
- **Preserved forms:**
  - `desktop <word>` remains `Desktop(Open)` with folder argument `<word>` (`desktop help` still opens folder `help`, because `Desktop` is a command with optional folder argument, not a `Noun`; `desktop --help`, `desktop -h`, and `help desktop` print desktop usage with exit `0`).
  - Bare noun without a verb (`["kb"]`, `["kb", "rules"]`, `["dictionary"]`) still raises `MissingVerb(noun)` and exits `2` on stderr.
  - Unknown verb (`["kb", "nope"]`) still raises `UnknownCommand("kb nope")` and exits `2` on stderr.
- **Alternative considered:** Adding `Help` variants to every `*Command` enum. Rejected because it widens every exhaustive `match` across `apps/cli`, `apps/desktop-host`, and `pkgs/contracts` and pollutes Proton desktop command IDs.

---

## Journey 2: Automatic `openspec/` Discovery in `kb validate` (`KB-1`)

A developer in `eventing-scala` runs `mission-control kb validate .` or `mission-control kb validate openspec` with no `mission-control.toml` and no `--use openspec` flag.

### Design Decision `KB-1`: Name-matched OpenSpec tree discovery aligned with the server

- **Choice:** Align CLI OpenSpec root recognition with server discovery (`pkgs/server/scorecards.mbt:546`):
  1. **Root predicate (`is_openspec_root` in `apps/cli/command/paths.mbt`):** A directory is an OpenSpec root if and only if its basename is `openspec` (`dir == "openspec" || dir.has_suffix("/openspec")`) and it contains `specs/`, `changes/`, or `config.yaml`. Non-`openspec` directories that happen to hold `specs/` and `config.yaml` no longer match as decoy OpenSpec roots.
  2. **Search order for `DirTarget(dir)` (`roots_of` in `apps/cli/command/validate.mbt`):**
     - First check `enclosing_root(host.store, dir)` (an enclosing OKF bundle).
     - Next check `is_openspec_root(host.store, dir)` (the target itself is `openspec`).
     - Next scan `dir` for OKF bundles (`@okf.discover(set).bundles()`) **and** check direct child `dir/openspec` via `is_openspec_root(host.store, child)`—checking child `openspec/` **before** any upward ancestor walk so an ancestor `openspec/` cannot hijack a repository's own `openspec/` or mask an empty directory.
     - Only if no OKF bundle and no child `dir/openspec` were found, walk upward with `enclosing_openspec_root(host.store, dir)` (which only matches a directory named `openspec`, so running `kb validate .` inside `openspec/specs/status` still finds `openspec/`).
     - If nothing is found, raise `Stop("no OKF bundle is at or above '\{display_path(...)}'")` (preserving the existing error text checked by `command_test.mbt`, `launch_test.mbt`, and `windows.feature`).
  3. **Search order for `FileTarget(file)`:** Check `enclosing_root`, then `enclosing_openspec_root` (matching a directory named `openspec` without requiring `--use openspec`).
  4. **Rule layer for automatic `openspec` profile:** Track whether any discovered root is an OpenSpec tree (`found_openspec_root : Bool`). When `found_openspec_root` is true and the `openspec` profile is not already enabled by configuration or `--use`, activate the built-in `openspec` profile at the **policy root layer** (equivalent to `kb.use` containing `"openspec"` at root policy priority, below `--severity` and `--skip` command-line overrides so CLI overrides still apply normally).
- **Compatibility note:** In a mixed workspace with both an OKF bundle and `openspec/`, `mission-control kb validate .` now validates both, matching server analysis. Existing test `validate_test.mbt:222-237` (which previously asserted exit `2` for `kb validate openspec` without `--use`) is updated to assert automatic discovery.

---

## Journey 3: Clean `Problems` on Non-OKF Consumer Workspaces (`PROB-1`, `OKF-1`)

The developer opens `eventing-scala` in Mission Control. The workspace has `openspec/specs/` (17 specs), `.agents/skills/`, `.claude/`, `.codex/`, `.cursor/`, `.beads/`, `README.md`, `PORTING.md`, and `SOFTWARE_FACTORY.md`, and zero OKF bundles (`index.md`).

### Design Decision `PROB-1`: Skip hidden tooling/build dirs and gate `stray-markdown` on OKF bundle presence

1. **Tooling and build directory skip list (`pkgs/server/scorecards.mbt`):**
   - Extend `should_skip_walk_dir` (shared by `pkgs/server/analysis_cache.mbt` and `pkgs/server/problems.mbt`) to skip:
     - Existing: `.git`, `node_modules`, `_build`, `.mooncakes`, `target`, `.mission-control`, `.dev`.
     - Added: `.agents`, `.claude`, `.codex`, `.cursor`, `.gemini`, `.grok`, `.opencode`, `.github`, `.beads`, `.bsp`, `.bloop`, `.metals`.
2. **OKF-bundle gate on `stray-markdown` (`pkgs/server/problems.mbt`, `pkgs/server/analysis_executor.mbt`):**
   - `markdown_paths_outside_bundles` runs **only when the workspace has at least one OKF bundle** (an in-tree OKF bundle root or configured OKF bundle root; an `openspec/` tree alone does not turn on `stray-markdown`).
   - When a workspace has zero OKF bundles, `outside_bundles` is empty and no `stray-markdown` warning is emitted for `README.md`, `PORTING.md`, or `SOFTWARE_FACTORY.md`.
   - When a workspace has at least one OKF bundle (such as `kb/index.md`), `markdown_paths_outside_bundles` runs as before (minus skipped tooling dirs), preserving every server test in `operations_wbtest.mbt` and `analysis_cache_wbtest.mbt`.
   - Browser test fixture `problems-demo` in `tests/launch-browser/launch.spec.cjs:2270-2279` (which currently has `openspec/` + `README.md` with no `index.md` and asserts a `stray-markdown` row plus a second problem for `F8`) is updated to include an OKF bundle `kb/index.md` so it tests the real OKF stray behavior alongside OpenSpec.

### Design Decision `OKF-1`: Restrict `concept-missing-description` to written frontmatter

- **Choice:** In `pkgs/okf/rules.mbt:251-261`, change `check_missing_description` from `has_metadata(doc) && doc.metadata().description() is None` to `doc.written_metadata() is Some(_) && doc.metadata().description() is None`.
- **Why:** Profile-derived concepts without written frontmatter (`doc.written_metadata() is None && doc.is_derived()`)—including OpenSpec `spec.md`, `proposal.md`, `design.md`, `tasks.md`, and future format profiles—cannot carry a YAML `description:` frontmatter field. Written OKF concepts continue to warn when `description` is absent. `check_missing_title` stays unchanged because `OpenSpecProfile` always derives `title`.

---

## Journey 4: Direct Problem-Link Navigation in the Web UI (`NAV-1`, `NAV-2`, `NAV-3`)

The user clicks any row in the `Problems` drawer (or presses `F8` / `Shift+F8`) from any perspective (`Products`, `Intent`, `Delivery`, `Knowledge`, or `Home`).

```text
Problem row activated
  |
  +-- Document(path)
  |     +-- line = None AND declared Product/Suite/Component in workspace
  |     |     --> Open Products view on SelectedProduct(bundle_label, document_path)
  |     +-- ChangeDocument / SpecDocument / KnowledgeDocument
  |           +-- line = Some(n) --> Open in Source mode + focus line (n-1)
  |           |                      + replay ScrollToSourceLine on DocumentTextRead
  |           +-- line = None    --> Open in Review/KB preserving current read mode
  |
  +-- Configuration(path) or Other("User configuration" | "System configuration" | "Workspace configuration")
  |     +-- source = RulePlan    --> Open Knowledge -> Rules (select policy root entry)
  |     +-- source != RulePlan   --> Map to ConfigFileScope (verify resolved file matches path)
  |                                  --> Open ConfigEditorSurface(scope)
  |                                      + if line = Some(n), move CodeMirror cursor/scroll to (n-1)
  |
  +-- PolicyFile(path) or source = RulePlan
  |     --> Open Knowledge -> Rules
  |         + select PolicyChoice matching policy path (or policy root)
  |         + if source = Rule(rule), select SelectedRule matching rule
  |         + apply immediately if RulePlan Ready, or when RulePlanRead arrives
  |
  +-- source = Workflow(..)
  |     --> Open Plan -> State Machine (effective workflow view)
  |
  +-- Other / unmapped
        --> Non-interactive text row (NoDestination)
```

### Design Decision `NAV-1`: Eliminate async scroll-to-line and cold-destination races

1. **Replay source-line scroll on `DocumentTextRead` (`apps/web/state/model.mbt`, `apps/web/state/scoring.mbt`):**
   - `open_problem` sets `scorecards.focused_source_line = Some((key, line_index))` and emits `ScrollToSourceLine(line_index)`.
   - When `DocumentTextRead` completes for `key` (in `apps/web/state/model.mbt`), if `self.scorecards.focused_source_line == Some((key, line_index))` and the active reader is in `Source` mode (`ReadMode::Source` or `KbReadMode::KbSource`), also emit `ScrollToSourceLine(line_index)` so the post-render scroll succeeds once lines are in the DOM.
2. **Preload destinations only when the `Problems` drawer is open (`apps/web/state/problems.mbt`, `apps/web/state/model.mbt`):**
   - When the user opens the `Problems` drawer (or when `Problems` becomes visible for the active workspace), call `ensure_intent`, `ensure_knowledge`, and `ensure_products` for any list that is still `NotLoaded`.
   - Do **not** trigger these loads on background `problems_replied` while the drawer is closed, avoiding extra RPCs on every workspace open.

### Design Decision `NAV-2`: Jump configuration problems into the CodeMirror config editor without trapping `F8`

- **Choice:** Add `ConfigEditorTarget(scope~ : @app.ConfigFileScope)` to `ProblemDestination`.
- **Complete subject-to-scope mapping (`config_scope_for_subject` pure helper in `apps/web/state/problems.mbt`):**
  - `Other(label="User configuration")` -> `Some(User)`
  - `Other(label="System configuration")` -> `Some(Global)`
  - `Other(label="Workspace configuration")` -> `Some(Project)`
  - `Configuration(path~)`:
    - If filename satisfies local override predicate (`lower.contains(".local.") || lower.contains(".user.")`, matching `pkgs/server/core/config_files.mbt:54`) -> `Some(LocalOverride)`.
    - If `path` is one of the 9 committed project config paths (`mission-control.{toml,yaml,yml}`, `.mission-control/{mission-control,config}.{toml,yaml,yml}`, `.config/mission-control/config.{toml,yaml,yml}`) -> `Some(Project)`.
    - **Target-file agreement guard:** When `self.config_files` is loaded for the workspace and the resolved `ConfigFileEntry` for `scope` has a known path whose workspace-relative suffix differs from `Configuration(path~)`, return `NoDestination` rather than silently opening a different file.
- **Line jump in CodeMirror (`apps/web/state/model.mbt`, `apps/web/browser/code_editor.mbt`):**
  - Configuration-source problems (`SourceProblem`) currently pass `line = None` from the server (`pkgs/server/core/problems.mbt:1037`), so opening them positions the user directly in the matching scope buffer in `ConfigEditorSurface(scope)`.
  - If any problem routed to `ConfigEditorTarget(scope)` carries `line = Some(n)` (for example a rule finding targeting a config file), store `focused_config_line : (@app.ConfigFileScope, Int32, Int32)?` (`(scope, line_index, request_id)`) in `Model`; when `sync_config_editor` mounts or syncs that scope with loaded text, clamp `line_index` to `[0, cm.line_count() - 1]`, call `cm.set_cursor(@cm_core.Pos(line_index, 0))`, and mark the line with `cm.add_line_class`.
- **Avoiding the `F8` trap (`apps/web/state/shortcuts.mbt:185`):**
  - Currently `shortcuts.mbt:185` disables `F8` / `Shift+F8` whenever `main_surface is ConfigEditorSurface(_)`.
  - Change that guard to allow `F8` / `Shift+F8` on `ConfigEditorSurface(_)` **when `self.diagnostics.shows_problems()` is true** (the `Problems` drawer is open on the `Problems` tab, not maximized, with no dialog or Settings overlay). When the user opens the config editor with the `Problems` drawer closed, `F8` still does nothing (preserving `ADV-5` intent while preventing `F8` from getting trapped on a configuration problem).

### Design Decision `NAV-3`: Select exact items in structured views (`Rules` and `Products`) using real wire fields

1. **`RulesView` policy and rule selection (`apps/web/state/problems.mbt`, `apps/web/state/rules.mbt`):**
   - Extend `ProblemDestination::RulesView(policy_path~ : String?, rule_name~ : String?)`:
     - `PolicyFile(path~)` sets `policy_path = Some(path)`.
     - `RulePlan` on `Configuration(path~)` or `Other(..)` sets `policy_path = Some(path)` (matching the policy root configuration entry).
     - `rule_name` is set **only** from `WireProblemSource::Rule(rule~)` (never by parsing free-text messages).
   - Store `pending_rules_target : (String?, String?)?` in `Model` and apply it immediately when the workspace rule plan is already `Ready`, or when `RulePlanRead` arrives (clearing the pending target once applied):
     - Match `policy_path` against `plan.policies` to select the corresponding `PolicyChoice`.
     - If `rule_name` is `Some(name)` and matches a rule in `plan.rules`, select that `SelectedRule`, reset the rule filter to `All` if needed so it is visible, and emit `ShowElement(rules_rule_option_id(selected))`.
2. **Structured `ProductItem` for declared products without a line (`apps/web/state/problems.mbt`, `apps/web/state/products.mbt`):**
   - Add `ProblemDestination::ProductItem(bundle_label~ : String, document_path~ : String)`.
   - Build a workspace-path index of active `DeclaredProduct` records from `self.products` by combining each product's `bundle_label` (resolved against `self.knowledge` bundle root paths) with `product.document_path` (`pkgs/contracts/app/products.mbt:1067`).
   - When `problem.subject is Document(path~)` and `problem.line is None` and `path` matches an active declared product, suite, or component, route to `ProductItem(bundle_label~, document_path~)` (switching to the `Products` view and selecting `SelectedProduct(bundle_label, document_path)`), taking precedence over `KnowledgeDocument`. When `problem.line is Some(line)`, keep routing to `KnowledgeDocument` in `Source` mode at that line.

---

## Verification Strategy

- **Contracts & CLI (`wasm` + `native`):**
  - `pkgs/contracts/contract_wbtest.mbt` & `apps/cli/command/command_test.mbt`: `<group> help`, `<group> --help`, `<group> -h`, `help <group>`, `help <command>`, `desktop help` still opens folder `help`, bare `<group>` exits `2`, `help nope` exits `2`.
  - `apps/cli/command/validate_test.mbt`: update `validate_test.mbt:222-237`; add tests for `kb validate openspec`, `kb validate .` in OpenSpec-only repo, ancestor decoy (`anc/specs` + `anc/config.yaml`) ignored, mixed OKF + OpenSpec parity, and single OpenSpec file without `--use`.
- **OKF & Server (`wasm` + `native`):**
  - `pkgs/okf/` & `tests/okf-acceptance/`: written concept without `description` warns; profile-derived OpenSpec document without frontmatter emits zero `concept-missing-description`.
  - `pkgs/server/operations_wbtest.mbt` & `pkgs/server/analysis_cache_wbtest.mbt`: non-OKF workspace with `openspec/` + `.agents/` + `README.md` emits `0` `stray-markdown` and `0` `concept-missing-description`; OKF workspace still reports `stray-markdown` on `README.md` / `NOTES.md` while skipping all 12 added hidden tooling/build directories.
- **Web UI state (`js`) & Playwright browser (`mise run test:browser`):**
  - `apps/web/state/problems_wbtest.mbt`: table test of `config_scope_for_subject` over all 9 committed filenames, local/user variants, and the 3 `Other` labels; `F8` on a configuration problem followed by `F8` advances to the next problem (and closed-drawer `ADV-5` still does nothing); `DocumentTextRead` replays `ScrollToSourceLine`; drawer-open preloads `ensure_intent`/`ensure_knowledge`/`ensure_products` without loading when closed; `RulesView` selects matching policy/rule on `RulePlanRead`; `ProductItem` matches `DeclaredProduct(bundle_label, document_path)` when `line` is `None` and falls back to `KnowledgeDocument` Source mode when `line` is `Some(n)`.
  - `tests/launch-browser/launch.spec.cjs`: update `problems-demo` fixture (lines 2270-2279) with `kb/index.md` so OKF stray + `F8` tests remain meaningful; add end-to-end tests for cold-cache source line jump, configuration problem opening the CodeMirror config editor, rule-plan policy selection, and activating a spec problem starting from `Products`.
- **Bundle & live consumer trial:** Rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`, pass `Strict` checks (`lint`, `validate`, `test`, `test:browser`, `test:launch`), and re-run the isolated trial on `moonrockz/eventing-scala`.
