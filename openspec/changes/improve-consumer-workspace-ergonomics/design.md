# Design: Consumer Workspace Ergonomics and Direct Problem Navigation

## Overview

A team opens a multi-language consumer repository such as `moonrockz/eventing-scala` (Scala 3, sbt 2, `openspec/`, `.agents/`, `.beads/`, and no OKF bundle) in Mission Control. Today, four seams break that journey:

1. Asking the CLI for help on any command group (`mission-control kb help`, `mission-control kb --help`, `mission-control help kb`) returns a usage error (`exit 2`) or ignores the group.
2. Running `mission-control kb validate openspec` or `mission-control kb validate .` fails with `no OKF bundle is at or above ...` unless the caller adds `--use openspec` and names `openspec` directly.
3. Opening the workspace in the web UI shows 150 warnings in `Problems`, most of them false-positive `stray-markdown` warnings inside `.agents/`, `.claude/`, `.codex/`, `.cursor/`, `.beads/`, and `.github/`, root `stray-markdown` warnings despite having no OKF bundle, and `concept-missing-description` warnings on every OpenSpec Markdown file.
4. Clicking a problem row in `Problems` can fail to scroll to the target line when document text loads asynchronously, treats configuration and dictionary files as unclickable text, opens `Rules` without selecting the relevant policy or rule, and loses document destinations when opened from views whose `intent` or `knowledge` lists have not yet loaded.

This design traces one concrete journey through those four seams and settles each boundary cleanly across the functional core and imperative shell.

---

## Journey 1: Uniform CLI Group Help (`CLI-1`)

A developer runs `mission-control kb help`, `mission-control kb --help`, `mission-control help kb`, or `mission-control kb rules help` to discover subcommands.

### Design Decision `CLI-1`: Typed `HelpTarget` parser without breaking `Command`

- **Choice:** Keep `Command` in `pkgs/contracts/contract.mbt` backwards-compatible (`Command::Help` stays unchanged) and add a typed `HelpTarget` discriminated union (`TopLevel`, `Group(Noun)`, `CommandHelp(Command)`) with a pure parser `Command::parse_help(args : ArrayView[String]) -> HelpTarget?`.
- **Recognized help forms (all exit `0` on stdout):**
  - `[]`, `["help"]`, `["--help"]`, `["-h"]` -> `TopLevel`
  - `["help", <noun...>]` -> `Group(noun)` (for `kb`, `kb rules`, `kb profiles`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`) or `CommandHelp(cmd)` when a full command path follows `help` (for example `help kb validate` or `help desktop`).
  - `[<noun...>, "help" | "--help" | "-h"]` -> `Group(noun)`.
  - `[<command...>, "--help" | "-h", ...]` (before `--`) -> existing `Request::CommandHelp(command)`.
- **Preserved error forms (exit `2` on stderr):**
  - Bare noun without a verb (`["kb"]`, `["kb", "rules"]`, `["dictionary"]`) still raises `MissingVerb(noun)` and exits `2` on stderr.
  - Unknown word after `help` (`["help", "nope"]`) or unknown verb (`["kb", "nope"]`) still raises `UnknownCommand` and exits `2` on stderr.
- **Alternative considered:** Adding `Help` variants to every `*Command` enum (`KbCommand::Help`, `ProjectCommand::Help`, etc.). Rejected because it widens every exhaustive `match` across `apps/cli`, `apps/desktop-host`, and `pkgs/contracts` and pollutes Proton desktop command IDs.

---

## Journey 2: Automatic `openspec/` Discovery in `kb validate` (`KB-1`)

A developer in `eventing-scala` runs `mission-control kb validate .` or `mission-control kb validate openspec` with no `mission-control.toml` and no `--use openspec` flag.

### Design Decision `KB-1`: Implicit OpenSpec tree discovery aligned with the server

- **Choice:** In `apps/cli/command/validate.mbt` (`roots_of`), discover OpenSpec trees automatically without requiring `--use openspec` up front:
  1. For a `DirTarget(dir)` that is not inside an enclosing OKF bundle and contains no OKF bundles under it: check `is_openspec_root(store, dir)`, then `enclosing_openspec_root(store, dir)`, and finally a direct child `dir/openspec` (`is_openspec_root(store, child)`).
  2. When a workspace directory contains **both** OKF bundles and a child `openspec/` tree (or when a `FileTarget` lies inside `enclosing_openspec_root`), also include that `openspec/` root.
  3. Record which discovered roots are OpenSpec trees (`openspec_roots : Set[String]`). When building the rule plan for a discovered OpenSpec root (or when `kb validate` loads one), automatically activate the built-in `openspec` profile on that root if not already configured—matching server discovery in `pkgs/server/scorecards.mbt` (`discover_workspace_bundles_for_scoring`).
- **Windows and path safety:** Reuse the existing `StoreDir` / `store_text` path boundary in `apps/cli/command/paths.mbt`; no raw host path joins.
- **Alternative considered:** Only printing a hint ("run with `--use openspec`"). Rejected because the server already treats `openspec/` as a first-class source automatically, so CLI and server should behave consistently.

---

## Journey 3: Clean `Problems` on Non-OKF Consumer Workspaces (`PROB-1`, `OKF-1`)

The developer opens `eventing-scala` in Mission Control. The workspace has `openspec/specs/` (17 specs), `.agents/skills/`, `.claude/`, `.codex/`, `.cursor/`, `.beads/`, `README.md`, `PORTING.md`, and `SOFTWARE_FACTORY.md`, and zero OKF bundles (`index.md`).

### Design Decision `PROB-1`: Skip hidden tooling/build dirs and gate `stray-markdown` on OKF bundle presence

1. **Tooling and build directory skip list (`pkgs/server/scorecards.mbt`):**
   - Extend `should_skip_walk_dir` (and verify any mirrored skip list in `pkgs/server/analysis_cache.mbt` / `pkgs/server/problems.mbt` shares the single function) to skip:
     - Existing: `.git`, `node_modules`, `_build`, `.mooncakes`, `target`, `.mission-control`, `.dev`.
     - Added: `.agents`, `.claude`, `.codex`, `.cursor`, `.gemini`, `.grok`, `.opencode`, `.github`, `.beads`, `.bsp`, `.bloop`, `.metals`.
   - This prevents workspace scans in both OKF and non-OKF repos from flagging installed factory skill bundles, wrapper files, issue tracker READMEs, or Scala/sbt/Metals build outputs as stray knowledge documents.
2. **OKF-bundle gate on `stray-markdown` (`pkgs/server/problems.mbt` / `pkgs/server/analysis_executor.mbt`):**
   - `markdown_paths_outside_bundles` runs **only when the workspace has at least one OKF bundle** (`has_okf_bundle = !okf_roots.is_empty()` or configured OKF bundle roots).
   - When a workspace has zero OKF bundles (for example, an `openspec/`-only consumer repo), `outside_bundles` is empty and no `stray-markdown` warning is emitted for `README.md`, `PORTING.md`, or `SOFTWARE_FACTORY.md`.
   - When a workspace has at least one OKF bundle (such as `kb/index.md`), `markdown_paths_outside_bundles` runs exactly as before (minus the skipped hidden tooling directories), preserving every existing `app/problems` requirement and cache invalidation behavior.
- **Alternative considered:** Disabling `stray-markdown` globally by default. Rejected because repositories that adopt OKF bundles intentionally rely on `stray-markdown` to catch unbundled documentation.

### Design Decision `OKF-1`: Restrict `concept-missing-description` to written frontmatter

- **Choice:** In `pkgs/okf/rules.mbt`, `check_missing_description` checks `doc.written_metadata() is Some(_) && doc.metadata().description() is None` instead of `has_metadata(doc) && doc.metadata().description() is None`.
- **Why:** `has_metadata(doc)` is `doc.written_metadata() is Some(_) || doc.is_derived()`. Profile-derived concepts (such as OpenSpec `spec.md`, `proposal.md`, `design.md`, and `tasks.md`) have no YAML frontmatter block by format design (`doc.written_metadata() is None`), so asking the author for a frontmatter `description` key is unactionable noise. Every OKF concept with written frontmatter continues to emit `concept-missing-description` when `description` is omitted.
- **Check against `check_missing_title`:** Keep `check_missing_title` unchanged (`OpenSpecProfile` always derives `title`, so it does not falsely fire, and custom profiles that forget to derive `title` are still caught).
- **Alternative considered:** Synthesizing a fake `description` inside `OpenSpecProfile::derive_metadata`. Rejected because synthetic descriptions would pollute concept metadata and hide real missing descriptions in profiles that do carry written frontmatter.

---

## Journey 4: Direct Problem-Link Navigation in the Web UI (`NAV-1`, `NAV-2`, `NAV-3`)

The user clicks any row in the `Problems` drawer (or presses `F8` / `Shift+F8`) from any perspective (`Products`, `Intent`, `Delivery`, `Knowledge`, or `Home`).

```text
Problem row activated
  |
  +-- Document(path)
  |     +-- ChangeDocument / SpecDocument / KnowledgeDocument
  |     |     +-- line = Some(n)  --> Open in Source mode + focus line (n-1)
  |     |     |                       + replay ScrollToSourceLine on DocumentTextReplied
  |     |     +-- line = None     --> If declared Product/Suite/Component -> open Product view
  |     |                             Else open in Review/KB preserving current view mode
  |     +-- path under .mission-control/dictionary/ --> Open Knowledge -> Data Dictionary
  |
  +-- Configuration(path)
  |     +-- source = RulePlan     --> Open Knowledge -> Rules (select policy/rule if matched)
  |     +-- source != RulePlan    --> Open ConfigEditorSurface(scope)
  |                                   + move CodeMirror cursor & scroll to line (n-1)
  |
  +-- PolicyFile(path) or source = RulePlan
  |     --> Open Knowledge -> Rules
  |         + select matching PolicyChoice / SelectedRule (or apply once rule plan loads)
  |
  +-- source = Workflow(..)
  |     --> Open Plan -> State Machine (effective workflow view)
  |
  +-- Other / unresolved
        --> Non-interactive text row (NoDestination)
```

### Design Decision `NAV-1`: Eliminate async scroll-to-line and destination-loading races

1. **Replay source-line scroll on text arrival (`apps/web/state/model.mbt`, `apps/web/state/scoring.mbt`):**
   - `open_problem` sets `scorecards.focused_source_line = Some((key, line_index))` and emits `ScrollToSourceLine(line_index)`.
   - When `DocumentTextReplied` / `DocumentTextLoaded` completes for `key`, if `self.scorecards.focused_source_line == Some((key, line_index))` and the reader is in `Source` mode (`ReadMode::Source` or `KbReadMode::KbSource`), also emit `ScrollToSourceLine(line_index)` so the browser scrolls immediately after the source lines render in the DOM.
2. **Ensure destination indexes load when `Problems` opens (`apps/web/state/problems.mbt`, `apps/web/state/model.mbt`):**
   - When the `Problems` drawer opens (or receives a reply) for an active workspace, trigger `ensure_workspace_intent`, `ensure_workspace_knowledge`, and `ensure_workspace_products` if they are still `NotLoaded`, so `document_destinations` resolves Review, KB, and Product links even if the user started on `Products` or `Home`.

### Design Decision `NAV-2`: Jump configuration problems directly into the CodeMirror config editor

- **Choice:** Add `ConfigEditorTarget(scope~ : @app.ConfigFileScope)` to `ProblemDestination`.
- **Scope mapping (`config_scope_for_subject` pure helper in `apps/web/state/problems.mbt`):**
  - `"User configuration"` -> `Some(User)`
  - `"System configuration"` -> `Some(Global)`
  - Paths ending with `mission-control.local.toml` or `mission-control.local.yaml` -> `Some(LocalOverride)`
  - `"Workspace configuration"` or workspace-relative `mission-control.toml`, `mission-control.yaml`, `.mission-control/mission-control.toml`, `.mission-control/mission-control.yaml` -> `Some(Project)`
- **Precedence:** Keep `problem.source is RulePlan` routing to `RulesView` (preserving the existing `app/problems` scenario for `RulePlan` on `mission-control.toml`). All other `Configuration(path~)` problems (such as TOML/YAML syntax errors, invalid mounts, or workspace config errors) route to `ConfigEditorTarget(scope~)`.
- **Line jump in CodeMirror (`apps/web/state/model.mbt`, `apps/web/browser/code_editor.mbt`):**
  - Track `focused_config_line : (@app.ConfigFileScope, Int32)?` (and an incrementing `config_line_request : Int32` token) in `Model`, cleared when switching away or editing.
  - When `sync_config_editor` mounts or syncs the `Editor` for that scope and `model.config_editor_text(scope)` is loaded, clamp `line_index` to `[0, cm.line_count() - 1]`, call `cm.set_cursor(@cm_core.Pos(line_index, 0))` (which scrolls the line into view in CodeMirror 5), and apply a highlight class via `cm.add_line_class` (clearing any prior highlight line).
- **Failure path:** If the scope file is empty or unreadable, the config editor still opens on that scope and displays its existing error banner without throwing on out-of-range lines.

### Design Decision `NAV-3`: Select exact items in structured views (`Rules`, `Data Dictionary`, `Products`)

1. **`RulesView` deep selection (`apps/web/state/problems.mbt`, `apps/web/state/rules.mbt`):**
   - Extend `ProblemDestination::RulesView(policy_path~ : String?, rule_name~ : String?)`.
   - When opening `RulesView`, store a pending selection target (cleared once applied) and apply immediately if the workspace rule plan is already loaded, or on `RulePlanReplied` when it arrives:
     - If `policy_path` matches a policy entry's path/source in the rule plan, select that `PolicyChoice`.
     - If `rule_name` matches a planned rule (either from `WireProblemSource::Rule(rule~)` or parsed from a `PolicyFile` finding), select that `SelectedRule` and emit `ShowElement(rules_rule_option_id(selected))`.
     - Reset the rule filter to `All` if the target rule would otherwise be hidden by a narrowed filter chip.
2. **`DictionaryView` (`apps/web/state/problems.mbt`):**
   - Add `ProblemDestination::DictionaryView` for `Document(path~)` under `.mission-control/dictionary/` (when not already claimed by a document reader), switching to `Knowledge -> Data Dictionary`.
3. **Structured `ProductItem` for product documents without a line (`apps/web/state/problems.mbt`):**
   - When `problem.subject is Document(path~)`, `problem.line is None`, and `self.products` contains an active product, suite, or component whose `source_path == path`, route to `ProductItem(product_id~)` (switching to the `Products` strip item and selecting that product's structured view). When `problem.line is Some(line)`, keep routing to `KnowledgeDocument` in `Source` mode at that exact line so the user lands directly on the source line.

---

## Verification Strategy

- **Contracts & CLI unit/acceptance tests (`wasm` + `native`):**
  - `pkgs/contracts/contract_wbtest.mbt` and `apps/cli/command/command_test.mbt`: `<group> help`, `<group> --help`, `<group> -h`, `help <group>`, `help <command>`, bare `<group>` still exit `2`, unknown help targets exit `2`.
  - `apps/cli/command/validate_test.mbt`: `kb validate openspec`, `kb validate .` in a repo with `openspec/` and no OKF bundle, `kb validate openspec/specs/a/spec.md`, and mixed OKF + OpenSpec workspaces.
- **OKF & Server unit/acceptance tests (`wasm` + `native`):**
  - `pkgs/okf/`: `concept-missing-description` does not fire on derived-only concepts (`doc.written_metadata() is None`), still fires on written-frontmatter concepts missing `description`.
  - `pkgs/server/operations_wbtest.mbt` & `pkgs/server/analysis_cache_wbtest.mbt`:
    - Workspace with only `openspec/` + `.agents/` + `README.md` emits `0` `stray-markdown` and `0` `concept-missing-description` warnings while still reporting real `openspec-requirement-not-ears` findings.
    - Workspace with an OKF bundle (`kb/index.md`) still reports `stray-markdown` on `README.md` and `notes/todo.md`, while skipping `.agents/`, `.claude/`, `.codex/`, `.cursor/`, `.beads/`, `.github/`, `.bsp/`, `.bloop/`, `.metals/`.
- **Web UI pure state tests (`apps/web/state/`, `js`) + Playwright browser tests (`tests/launch-browser/launch.spec.cjs`):**
  - Pure state tests: async `DocumentTextReplied` replays `ScrollToSourceLine`; `Problems` load triggers missing `intent`/`knowledge`/`products` fetches; `Configuration` problems map to `ConfigEditorTarget(scope)` with `focused_config_line`; `RulePlan`/`PolicyFile` problems select the target policy/rule; `.mission-control/dictionary/*.ttl` opens Data Dictionary; Product document without line opens Product view while with line opens Source at that line.
  - Real browser tests (`mise run test:browser`): clicking a document problem with a line scrolls the Source view to that line even on first open (cold text cache); clicking a `mission-control.toml` configuration problem opens the CodeMirror config editor at the target line; clicking a rule-plan problem opens `Rules` with the matching rule/policy selected.
- **Bundle & validation:** Rebuild `pkgs/server/ui/bundle.mbt` via `mise run web:bundle` and verify `mise run lint`, `mise run validate`, `mise run test`, `mise run test:browser`, and an isolated live trial on `moonrockz/eventing-scala`.
