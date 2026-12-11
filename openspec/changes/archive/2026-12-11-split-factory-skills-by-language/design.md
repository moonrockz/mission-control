# Design

## Context

See [proposal.md](proposal.md) for motivation. Wave A (`tools-v0.3.0`) delivered the managed bundle engine (`apps/openspec-ext/bundle`, `apps/openspec-ext/host`), the `factory install` / `factory check` / `factory converge` commands (`apps/tools`), and the first consumer skill (`mission-control`). Campaign #141 then landed the CI-optimized campaign flow and the `domain-language` skill (`.agents/skills/domain-language/SKILL.md`) on `main`.

Two observed facts in the current codebase shape this design:

1. **Existing `Selection` wire format (`apps/openspec-ext/bundle/lock.mbt:169`):** Every entry of `"selection"` in `.config/factory.lock.json` is an `Array[String]` of unique non-empty values. `tools-v0.3.0` ignores unknown keys in snapshot checks (`UnknownChoice::Key`), so recording `"profile": ["scala3-sbt-kyo"]` as a one-element array keeps `0.4.0` locks readable by `0.3.0` snapshot checks without bumping lock format 1.
2. **Real `moonrockz/eventing-scala` toolchain:** Inspection of `moonrockz/eventing-scala` (`build.sbt`, `.config/mise/config.toml`) shows that it uses **sbt 2.1.2**, **`kyo-test`** (`kyo-test-runner` + `kyo-test-prop` across JVM, Scala.js, and Scala Native), **`scalafmt` 3.11.5**, and **Kyo 1.0.0-RC7**, with no MUnit. The `scala3-sbt-kyo` profile must therefore map roles to `sbt` 2 / `kyo-test` / `scalafmt` / `mise` commands rather than MUnit.

## Goals / Non-Goals

**Goals:**
- Keep Mission Control's `.agents/skills/<skill>/` as the single source of truth for the five shared skills (`test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`), embedded directly into `mission-control-tools` without hand copies.
- Separate language-neutral method (core skills), language/toolchain rules (`.agents/factory/profile.md`), and repository-specific catalogs/overrides (consumer-owned `.agents/factory/local.md`).
- Preserve 100% of Mission Control's existing verification, review, proof, and scarce-runner instructions across core skills + `moonbit` profile + `.agents/factory/local.md`.
- Maintain strict forward and backward cross-version compatibility between `tools-v0.3.0` and `tools-v0.4.0` factory locks.
- Enforce deterministic tests that reject any MoonBit command inside core skills and keep `.agents/factory/profile.md` synchronized with the `moonbit` profile.

**Non-Goals:**
- Generating tool-specific agent definition files (`.claude/agents/`, `.codex/agents/`, `.cursor/agents/`, `.github/agents/`, `.opencode/agents/`).
- Rendering or interpolating templates into installed `SKILL.md` files.
- Managing a consumer's `SOFTWARE_FACTORY.md` file directly (we ship a managed reference template instead).

## Decisions

### Worked journeys: consumer adoption and `0.3.0` -> `0.4.0` upgrade

**Journey A — adopting `tools-v0.4.0` in `moonrockz/eventing-scala` (no factory lock yet):**
At `origin/main` (`c67e5d0`), `moonrockz/eventing-scala` pins `mission-control-tools` at `0.1.4` and main `mission-control` at `0.13.0`, has no `.config/factory.lock.json`, keeps hand-copied skills under `.agents/skills/` (including `mission-control`), and uses `.claude/skills/<skill>` symlinks (mode `120000`).

1. The maintainer bumps `mission-control-tools` to `0.4.0` (and main `mission-control` to `>= 0.15.0` for `mission-control dictionary`), moves repo-specific rules into `.agents/factory/local.md` and `AGENTS.md`, and removes the hand-copied skills (`mission-control`, `test-director`, `code-review`, `adversarial-review`, `delivery-manager`) and their `.claude/skills/<skill>` symlinks so the symlink guard does not refuse the install.
2. The maintainer runs `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo`. The CLI installs the six core skills (`.agents/skills/<skill>/...`), the six Claude Code skill wrappers (`.claude/skills/<skill>/SKILL.md`), `.agents/factory/profile.md` (`scala3-sbt-kyo`), and `.agents/factory/SOFTWARE_FACTORY.template.md`, and writes `.config/factory.lock.json` with `"selection": {"agents": ["claude", "codex"], "profile": ["scala3-sbt-kyo"]}`.

**Journey B — upgrading an existing `tools-v0.3.0` consumer to `0.4.0`, then switching to `custom`:**
1. A repository installed by `0.3.0` (`{"agents": ["claude", "codex"]}`, no `"profile"` key) bumps its pin to `0.4.0` and runs `mission-control-tools factory check --bundle`. The binary reports only `ToolVersion` (no `UnsupportedLock`, because `"profile"` is optional in older-version locks).
2. Running `mission-control-tools factory install` without `--profile` stops before writing because the `0.3.0` lock has no `"profile"` key.
3. Running `mission-control-tools factory install --profile scala3-sbt-kyo` preserves `"agents": ["claude", "codex"]`, installs all six skills + `.agents/factory/profile.md` + `.agents/factory/SOFTWARE_FACTORY.template.md`, and records `"profile": ["scala3-sbt-kyo"]`.
4. Switching later to `mission-control-tools factory install --profile custom` retires `.agents/factory/profile.md` if unedited (or stops with `EditedRetired` if locally edited; the user moves the edited file aside, runs `factory install --profile custom`, and restores it) and records `"profile": ["custom"]`.

See [Factory file composition and lock flow](#factory-file-composition-and-lock-flow) below.

### Factory file composition and lock flow

```mermaid
flowchart LR
  subgraph Sources["Repository sources (single source of truth)"]
    CS[".agents/skills/ (5 shared core skills)"]
    FB["apps/tools/factory_bundle/files/\n(mission-control, profiles/*, template)"]
  end

  Sources -->|"mise run tools:bundles"| GEN["apps/tools/factory_bundle/content.generated.mbt"]
  GEN -->|"factory install --agents ... --profile ..."| INST["Managed install plan"]

  subgraph Consumer["Consumer repository"]
    SK[".agents/skills/<skill>/ + agent wrappers"]
    PR[".agents/factory/profile.md (omitted for custom)"]
    TM[".agents/factory/SOFTWARE_FACTORY.template.md"]
    LK[".config/factory.lock.json"]
    LOC[".agents/factory/local.md (consumer-owned, unlocked)"]
    SF["SOFTWARE_FACTORY.md (consumer-owned, unlocked)"]
  end

  INST --> SK
  INST --> PR
  INST --> TM
  INST --> LK
  SK -. "reads roles from" .-> PR
  SK -. "reads repo extras from" .-> LOC
  TM -. "copied/diffed by user" .-> SF
```

### PRF-1. Static composable layout (`.agents/factory/profile.md` + optional `.agents/factory/local.md`)

**Decision:** Split skills statically into three layers read by agents on demand:
1. **Language-neutral core skills** (`.agents/skills/<skill>/`): method, modes, gates, checklists, and report formats using named **command roles**.
2. **Language profile** (`.agents/factory/profile.md`): managed by `factory install` for named profiles (`moonbit`, `scala3-sbt-kyo`), or consumer-owned for `--profile custom`.
3. **Repository local extension** (`.agents/factory/local.md`): optional, never managed by `factory install`, holding workspace-specific test catalogs, extra CI rules, and local overrides.

**Command-role table (required in every profile):**
Every built-in and custom profile follows one documented Markdown section contract:
1. `# Factory language profile: <id>`
2. `## Command roles` — Markdown table mapping each standard role (`format`, `format-check`, `type-check`, `lint`, `validate`, `unit-tests`, `filtered-tests`, `property-laws`, `acceptance-tests`, `build`, `full-check`, `wave-gate`, `clean-build`, `contracts-and-proofs`) to the concrete command or `n/a` when the toolchain has no separate step.
3. `## Targets and build rules` — supported targets, strict warning flags, and multi-target commands.
4. `## Suites and test invariants` — test framework, zero-test failure rules, property-based testing rules, and isolation rules.
5. `## File kinds and formatting` — source/script file rules and formatting before commit.
6. `## Language review checklist` — language-specific additions to `code-review` (domain types, purity/effects, immutability, idioms, build hygiene).

**Why over template rendering:** Rendering placeholders into `SKILL.md` at install time would require a template DSL, escaping rules, and round-trip tests, and would turn Mission Control's `.agents/skills/` into generated files instead of hand-edited sources of truth. Static composition keeps zero templating code, lets Mission Control edit `.agents/skills/` directly, and gives `--profile custom` consumers a plain Markdown file with zero toolchain friction.

### PRF-2. Splitting the five shared skills and preserving Mission Control parity

**Decision:**
- **`test-director`:**
  - `SKILL.md`, `references/non-negotiables.md`, `references/strict-mode.md`, `references/focused-mode.md`, `references/rapid-prototyping-mode.md`, and `references/contracts-and-proofs.md` become language-neutral core files referencing command roles and pointing to `.agents/factory/profile.md` and optional `.agents/factory/local.md`.
  - Section 6 of `references/non-negotiables.md` keeps both campaign flow exceptions verbatim in structure (using the `full-check` and `wave-gate` roles) so existing `tooling/software-factory` references stay valid.
  - `references/contracts-and-proofs.md` stays at the same path (preserving links from `CODING_STANDARDS.md`, `code-review`, and `adversarial-review`) as the language-neutral discipline, while MoonBit `declare`, `--warn-list '+68'`, and `moon prove` details move to the `moonbit` profile.
  - Mission Control's workspace test catalog (previously `references/test-catalog-and-commands.md`) and repo-specific gates (`test:launch`, `test:browser`, `test:rego-wasm`, `test:extension-kits`, `test:scripts`, `test:site`, `checks/baseline/ci-runner-budget`, `.github/actions/smoke-tests`, `ci:*` PR labels) move to `.agents/factory/local.md`. `references/test-catalog-and-commands.md` is removed so no consumer receives Mission Control's package table.
- **`code-review`:** Core `SKILL.md` keeps the universal DMMF, purity/immutability, testing/laws, public API/errors, cross-platform, scarce-runner discipline, domain-term dictionary item (required by `tooling/domain-language`), specs/docs/commits, and report rules, directing reviewers to `.agents/factory/profile.md` for language-specific items (MoonBit `pub(all)` / `suberror` / `.mbtx` / `moon.pkg` vs Scala `enum` / Kyo effects / `kyo-test` / `build.sbt`) and `.agents/factory/local.md` for repository-specific items (for example, `user-docs` parity and `ci-runner-budget`).
- **Frontmatter neutralization:** Neutralize the frontmatter `description` of all five shared core skills (`test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`) so neither the canonical skills nor generated agent wrappers say "Mission Control" in consumer repositories.
- **Core skill anchors to `SOFTWARE_FACTORY.md`:** Move Mission Control's `checks/` factory-check-lifecycle note out of core `strict-mode.md` into `.agents/factory/local.md`, and include every heading that any core skill links to (such as `Delivery checks` and `Work during a wait`) in `.agents/factory/SOFTWARE_FACTORY.template.md` so consumers adopting the template have zero broken anchors.
- **`adversarial-review`:** Core `SKILL.md` removes Mission Control-only phrasing ("Mission Control proposal", "Rego policies that a user supplies" becomes general untrusted user policy/input examples) while keeping every rule, review limit, finding closure contract, and report format intact.
- **`delivery-manager`:** Core `SKILL.md` and `references/signals.md` name `mission-control-tools factory converge --base <base>` as the primary command and point to `.agents/factory/local.md` (where Mission Control notes `mise run factory -- converge --base <base>` from source).
- **`domain-language`:** Core `SKILL.md` uses `mission-control dictionary <command>` as the primary command (no `moon run`, noting `mission-control >= 0.15.0`), with Mission Control's source-run form (`moon run -q apps/cli -- dictionary`) noted in `.agents/factory/local.md`.
- **`mission-control` (consumer-only skill):** Updated in `apps/tools/factory_bundle/files/skills/mission-control/SKILL.md` to document `--profile`, all six factory skills, `.agents/factory/profile.md`, `.agents/factory/SOFTWARE_FACTORY.template.md`, `.agents/factory/local.md`, switching to `--profile custom` when `profile.md` was edited, `mission-control dictionary`, and the updated `.gitattributes` lines (`.agents/skills/**`, `.agents/factory/**`).

### BND-1. Single-valued selection rules and `0.3.0` lock compatibility (`apps/openspec-ext/bundle`)

**Decision:** Extend `SelectionRule` in `apps/openspec-ext/bundle/layout.mbt` with an additive constructor `SelectionRule::single(key : String, values : Array[String], required_at_same_version~ : Bool = true)` (keeping `SelectionRule::SelectionRule(key, values)` unchanged with default `OneOrMore` arity and not same-version-required).

- **Parsing (`parse_lock`):** Continues to accept any `Array[String]` of unique non-empty values for every selection key; does NOT reject an omitted `"profile"` key so `0.3.0` locks parse cleanly as `Locked(lock)`.
- **Unknown choices:** An unknown profile id (for example, `"profile": ["rust-cargo"]`) records `UnknownChoice::Value(key="profile", value="rust-cargo")`.
- **Cardinality / same-version check (`decide_lock` and `LockTarget`):**
  - On `SnapshotLevel` or `BundleLevel(tool)` with a **different** `tool` (`recorded != tool`): a missing `"profile"` (from `0.3.0`) or unknown `"profile"` value (from `0.5.0`) is accepted; `BundleLevel` reports only `ToolVersion` followed by snapshot problems.
  - On `BundleLevel(tool)` with the **same** `tool` (`recorded == tool`): if any rule with `Single` arity has a missing key (when `required_at_same_version` is true) or `values.length() != 1`, `decide_lock` reports `UnsupportedLock` and returns `locked = None` (so no managed file is read).
  - `LockTarget::LockTarget` enforces the same `Single` arity and `required_at_same_version` check so `lock_text` can never emit a lock without exactly one valid `"profile"`.

**Why:** Directly closes the edge case where a same-version `0.4.0` lock is hand-edited to drop `"profile"`, set `"profile": []`, or list two profiles, without breaking `0.3.0` <-> `0.4.0` cross-version checks.

### CLI-1. `Profile` domain type and `factory install --profile` (`apps/tools`)

**Decision:**
- Add `pub(all) enum Profile { Moonbit; Scala3SbtKyo; Custom }` in `apps/tools/factory_bundle/profiles.mbt` with `Profile::all()`, `Profile::id()`, `Profile::parse(String) -> Profile?`, and `Profile::source_path(self) -> String?` (`Some("profiles/moonbit.md")`, `Some("profiles/scala3-sbt-kyo.md")`, `None`).
- Update `apps/tools/commands/table.mbt`: `factory install` options become `[value("--agents", "LIST"), value("--profile", "PROFILE"), value("--repo", "PATH")]`.
- Update `FactoryBundleCommand::FactoryInstall(ReadOnlyArray[Agent]?, Profile?)` and `UsageError::UnknownProfile(String)` (`"unknown profile '<id>'"`, exit 2 before reading any file).
- Selection resolution in `install_factory` (with `FactoryInstallNeedsProfile` defined as a local `suberror` inside `apps/tools`, NOT added to published `pub(all) suberror Refusal` of `apps/openspec-ext/bundle`, keeping `moonrockz/openspec-ext` strictly additive):
  1. Check lock errors first (`UnsupportedLock`, `SchemaChange`, `UnknownSelection`). Also reject a lock whose `"profile"` array has length `!= 1` when present (`UnsupportedLock(InvalidSelection)`).
  2. Resolve `agents`: `--agents` if given, else lock's `agents`, else refuse with `@bundle.FirstInstallNeedsAgents` (exit 1).
  3. Resolve `profile`: `--profile` if given, else lock's single `profile`, else refuse with `FactoryInstallNeedsProfile` (`"Factory install needs --profile, for example --profile moonbit, --profile scala3-sbt-kyo or --profile custom."`, exit 1).
  4. Build `@bundle.Selection([("agents", agent_ids), ("profile", [profile.id()])])`.
- `bundle_of` in `apps/tools/factory_bundle/bundle.mbt`:
  - Accepts three validated source prefixes:
    - `skills/<skill>/<file...>` → `.agents/skills/<skill>/<file...>` (+ wrappers for selected agents; all wrappers added to `known`).
    - `profiles/<id>.md` → `.agents/factory/profile.md` ONLY for the selected profile (when not `Custom`), and `.agents/factory/profile.md` is ALWAYS in `known` so switching to `Custom` retires it cleanly.
    - `templates/SOFTWARE_FACTORY.template.md` → `.agents/factory/SOFTWARE_FACTORY.template.md`.
- Unknown profile refusal message in `apps/tools/factory_bundle/messages.mbt`:
  - `UnknownSelection(Value(key="profile", value~))` → `"Factory lock selects profile \{value}, which \{release} does not know. Use the tool version that the lock records."`

### EMB-1. Single-source embedding in `scripts/tools-bundles.mbtx`

**Decision:** Extend `BundleTarget` in `scripts/tools-bundles.mbtx` so a target can specify a base source directory plus an explicit list of extra mounted directories (`Array[(RepoPath, String)]`, source repo path + bundle prefix):
- `openspec/schemas/moonrockz-design` → `apps/openspec-ext/internal/moonrockz_design/content.generated.mbt` (unchanged).
- Factory bundle → `apps/tools/factory_bundle/content.generated.mbt` from:
  - `apps/tools/factory_bundle/files` (prefix `""`) — contains `skills/mission-control/SKILL.md`, `profiles/moonbit.md`, `profiles/scala3-sbt-kyo.md`, `templates/SOFTWARE_FACTORY.template.md`.
  - `.agents/skills/adversarial-review` (prefix `"skills/adversarial-review"`)
  - `.agents/skills/code-review` (prefix `"skills/code-review"`)
  - `.agents/skills/delivery-manager` (prefix `"skills/delivery-manager"`)
  - `.agents/skills/domain-language` (prefix `"skills/domain-language"`)
  - `.agents/skills/test-director` (prefix `"skills/test-director"`)
- Duplicate relative path across mounts fails the script immediately.
- In `scripts/versions.mbtx`, extend `set-tools` test copy to include the 5 canonical `.agents/skills/<skill>/` folders so running `tools-bundles.mbtx` in the temp copy succeeds end to end.
- Add `.agents/factory/** text eol=lf` and `.agents/skills/** text eol=lf` (or verify existing `.gitattributes`) so Windows checkouts preserve LF digests.

### TST-1. Deterministic checks, laws, and smoke verification

**Decision:**
- Partition `embedded_files()` in `apps/tools/factory_bundle/skill_text_wbtest.mbt` into four explicit file kinds with an exhaustive coverage guard (failing if any embedded path does not match a known kind):
  1. **Consumer skill** (`skills/mission-control/SKILL.md`): command-name / placeholder check, release-tagged GitHub link/anchor check, and no-MoonBit check.
  2. **Shared core skills** (`skills/{adversarial-review,code-review,delivery-manager,domain-language,test-director}/...`):
     - No-MoonBit check (`moon <subcommand>` including `moon prove`, `moonx`, `.mbtx`) across every file.
     - Frontmatter check on each `SKILL.md`: has `name` and `description`, and `description` does not contain `Mission Control`.
     - Relative-link check (self-contained without reading outside files except embedded targets): links within `.agents/skills/` resolve to embedded skill paths; `SOFTWARE_FACTORY.md#<anchor>` links resolve to heading slugs in embedded `templates/SOFTWARE_FACTORY.template.md`; top-level repo links (`AGENTS.md`, `CODING_STANDARDS.md`, `SOFTWARE_FACTORY.md`, `.agents/factory/profile.md`, `.agents/factory/local.md`) match an explicit allow-list.
  3. **Profiles** (`profiles/moonbit.md`, `profiles/scala3-sbt-kyo.md`):
     - Required 6-section and 14-role table contract check on both profiles.
     - `profiles/scala3-sbt-kyo.md`: no MoonBit commands, no MUnit commands/dependency declarations (allowing a prose ban such as "Do not add MUnit"), and presence of the verified `eventing-scala` commands (`sbt "scalafmtAll; scalafmtSbt"`, `sbt "scalafmtCheckAll; scalafmtSbtCheck"`, `sbt Test/compile`, `sbt testFull`, `sbt shutdown`, `mise run check`).
     - Byte-equality check between Mission Control's committed `.agents/factory/profile.md` and embedded `profiles/moonbit.md`.
  4. **Templates** (`templates/SOFTWARE_FACTORY.template.md`): no-MoonBit check and heading-anchor target for core skills.
- Update `tests/okf-openspec-acceptance/scenario_names_wbtest.mbt` so `factory_bundle_scenarios()` merges `openspec/specs/tools/factory-bundle/spec.md` with any active change delta for `tools/factory-bundle` (OpenSpec 2.3.0 archive order: `MODIFIED` in place, `ADDED` appended in delta order), keeping `mise run validate:openspec` green both on code waves before archive and after archive.
- Extend `tests/tools-bundle-laws/` with property laws for single-valued `SelectionRule::single`:
  - `0.3.0`-style lock (omitting `profile`) passes snapshot check and produces only `ToolVersion` + local drift in cross-version bundle check.
  - Same-version lock omitting `profile` or having 0 or 2 values in `profile` produces `UnsupportedLock` and reads zero managed files.
  - Switching from a named profile to `custom` plans deletion of `.agents/factory/profile.md` when unedited and `EditedRetired` when edited.
- Update `apps/tools/factory_bundle_scenarios_wbtest.mbt` so every scenario of `tools/factory-bundle` matches the merged spec order.
- Update `tests/bundle-fixtures/factory/` to install with `--agents all --profile scala3-sbt-kyo` (proving the Scala consumer layout in `mise run factory:bundle:check`), and update `scripts/smoke-tools.mbtx` to test `--agents all --profile scala3-sbt-kyo`, `--agents claude,codex --profile scala3-sbt-kyo`, and switching to `--profile custom` on Linux, macOS, and Windows with no MoonBit on `PATH`.

## Review Record

- **Adversarial review:** Claude Opus 5.5 (High), revision `0a41d7de`, verdict **holds with conditions** (2 P1, 4 P2, 6 P3).
- **Corrections applied in this revision:**
  - **P1-1:** Added task 2.0 to merge active change deltas in `tests/okf-openspec-acceptance/scenario_names_wbtest.mbt` and aligned task 2.3's scenario names and order with the OpenSpec 2.3.0 archive order.
  - **P1-2:** Added `MODIFIED` blocks for `Selection of agent tools`, `Change of the selection`, and `Unknown selection key` (`tier`) in `specs/tools/factory-bundle/spec.md`.
  - **P2-1:** Kept the domain-term review item in core `code-review/SKILL.md` (PRF-2).
  - **P2-2:** Required `SOFTWARE_FACTORY.template.md` to define every heading anchor linked by core skills and added a negative-control anchor test (PRF-2, TST-1, task 4.2).
  - **P2-3:** Partitioned `embedded_files()` into four checked kinds with an exhaustive coverage guard in TST-1 and task 4.2.
  - **P2-4:** Corrected the `eventing-scala` journey and migration plan (`0.1.4`, no lock, hand-copied `mission-control`, `.claude/skills/*` symlinks, main CLI `>= 0.15.0` for `dictionary`).
  - **P3-1 to P3-6:** Defined `FactoryInstallNeedsProfile` in `apps/tools` (strictly additive `openspec-ext`), neutralized all five core skill descriptions, narrowed MUnit check to commands/dependencies, aligned 14 profile role names across spec/design/proposal, used an explicit allow-list + embedded targets for relative links so `set-tools` needs only the five skill folders + `profile.md`, and documented the edited-`profile.md` -> `--profile custom` workflow.

- **Code review:** Claude Opus 5.5 (High), revision `de332c00`, verdict **approve** (0 P0, 0 P1, 5 non-blocking P2, P3 polish).
- **Code-review polish applied before Wave B squash:**
  - **P2-1:** Updated `profiles/scala3-sbt-kyo.md` with verified `sbt 2` / `kyo-test` commands (`sbt "<module>JVM/testFull"`, `/testFull` for scoped law/acceptance suites, `--filter=**` leaf filter, `;` command joining rule, and `kyo-test: N tests` proof rule) and added `testJVM` as a forbidden negative-control token in `skill_text_wbtest.mbt`.
  - **P2-2:** Added the explicit precedence rule (`.agents/factory/local.md` wins over `.agents/factory/profile.md`) to `test-director/SKILL.md`, `test-director/references/strict-mode.md`, `code-review/SKILL.md`, `SOFTWARE_FACTORY.template.md`, `mission-control/SKILL.md`, and `.agents/factory/local.md`.
  - **P2-3:** Kept `profiles/moonbit.md` generic for any MoonBit repository (moving Mission Control's `wave-gate` override `mise run ci:local -- --level wave` and `scripts/test-scripts.mbtx` references to `.agents/factory/local.md`).
  - **P2-4 (Domain dictionary decision):** Added `Language profile`, `Command role`, `Core skill`, and `Local factory rules` to `.mission-control/dictionary/software-factory.ttl` via `mission-control dictionary add`.
  - **P2-5:** Restored exact Task 3.5 parity notes (`rego:oracle` subcommands, `test:native-zig`, `lint`/`validate` scopes, exact `apps/web/*` package list, and `pkgs/contracts/app`) in `.agents/factory/local.md`.
  - **P3 polish:** Deduplicated `LockTarget` selection arity checks with `selection_valid_at_same_version` and updated `InvalidTargetSelection` text in `layout.mbt`; documented the unreachable literal-key `abort` in `bundle.mbt`; differentiated newer-version multi-valued `profile` lock messages in `factory_bundle_cli.mbt`; linked the six-section contract from `mission-control/SKILL.md` and documented `custom` -> named-profile switching and hand-copy cleanup during `0.3.0 -> 0.4.0` upgrades in `apps/tools/README.md`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Moving Mission Control specifics out of `.agents/skills/` into `.agents/factory/profile.md` and `.agents/factory/local.md` could cause an agent to miss a Mission Control rule. | Every core skill's `Start` section explicitly instructs the agent to read `.agents/factory/profile.md` and `.agents/factory/local.md` (when present); `AGENTS.md` and `SOFTWARE_FACTORY.md` also list both files; task 3.5 audits the diff of every removed rule to confirm it appears in `profile.md` or `local.md`. |
| `checks/baseline/agent-routing/check.mbtx` validates every agent wrapper against `.agents/skills/<skill>/SKILL.md`. | Core skill canonical paths `.agents/skills/<skill>/SKILL.md` do not change, so all existing agent routes remain valid; `mise run validate:factory` verifies every route. |
| `scripts/tools-bundles.mbtx` embedding from `.agents/skills/` could break `scripts/versions.mbtx`'s `set-tools` test if the temp repo omits `.agents/skills/`. | Task 5.3 explicitly updates `scripts/versions.mbtx` to copy the five `.agents/skills/<skill>/` folders into the `set-tools` test fixture and runs `mise run test:scripts`. |
| Older `0.3.0` consumers running `factory install` after bumping to `0.4.0` get a refusal until they pass `--profile`. | The refusal message gives the exact flag and built-in options (`--profile moonbit`, `--profile scala3-sbt-kyo`, `--profile custom`), and `apps/tools/CHANGELOG.md` and `apps/tools/README.md` document the one-time upgrade step clearly. |
| `apps/openspec-ext/bundle` changes a published module (`moonrockz/openspec-ext`). | All changes are strictly additive (`SelectionRule::single`, `required_at_same_version` with default), existing `html-design` and `moonrockz-design` APIs/locks are unchanged, and the additive API note is recorded in `#149`. |

## Migration Plan

1. **Mission Control (in this Wave B PR):**
   - Commit `.agents/factory/profile.md` (copy of `moonbit.md`) and `.agents/factory/local.md`.
   - Split the five shared skills under `.agents/skills/`, regenerate `apps/tools/factory_bundle/content.generated.mbt`, refresh `tests/bundle-fixtures/factory/` with `--agents all --profile scala3-sbt-kyo`, and bump `apps/tools` to `0.4.0` so merging into `main` triggers `tools-v0.4.0`.
2. **Existing consumers (including `moonrockz/eventing-scala` after `tools-v0.4.0` releases):**
   - Update `mission-control-tools` to `0.4.0` in `.config/mise/config.toml` (and main `mission-control` to `>= 0.15.0` if adopting `mission-control dictionary`).
   - Move repo-specific module/task rules into `.agents/factory/local.md` and `AGENTS.md`.
   - Remove hand-copied skills (`mission-control`, `test-director`, `code-review`, `adversarial-review`, `delivery-manager`) under `.agents/skills/` AND remove any per-tool symlinks (for example, `.claude/skills/<skill>`) so the symlink guard does not refuse the install.
   - Run `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo` (or `factory install --profile scala3-sbt-kyo` if upgrading an existing `0.3.0` lock that already records `--agents`).
   - Run `mission-control-tools factory check --bundle`.
   - Optionally migrate `CONTEXT.md` to `.mission-control/dictionary/` using the `domain-language` skill and `mission-control dictionary`.
   - To switch later from a named profile with local edits in `.agents/factory/profile.md` to `--profile custom`: move `.agents/factory/profile.md` aside, run `mission-control-tools factory install --profile custom`, then move the custom file back to `.agents/factory/profile.md`.
3. **Rollback:** Because `0.4.0` writes `"profile": ["<id>"]` as an array, rolling back the binary pin to `0.3.0` leaves `factory check` (snapshot mode) passing; restoring the previous commit restores the prior lock and skill files.
