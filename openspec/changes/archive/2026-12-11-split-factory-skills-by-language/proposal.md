# Proposal

## Why

The four shared software-factory skills (`test-director`, `code-review`, `adversarial-review`, and `delivery-manager`) and the `domain-language` skill added by #141 embed MoonBit commands, targets (`wasm`, `wasm-gc`, `js`, `native`), `.mbtx` task scripts, and Mission Control's own package catalog. A consumer repository in another language—such as `moonrockz/eventing-scala` (Scala 3.9, sbt 2, `kyo-test`, `scalafmt`, Kyo)—must rewrite those skills by hand and cannot take updates from `mission-control-tools`.

Wave A (`tools-v0.3.0`) delivered the managed bundle engine, `factory install` / `factory check`, `factory converge`, and the first consumer skill (`mission-control`). Campaign #141 has now landed on `main` with the CI-optimized campaign flow and `domain-language`. Splitting the shared factory skills into language-neutral cores and selectable language profiles now lets consumers install and check the full factory skill set with `mission-control-tools factory install --agents <list> --profile <id>`, while Mission Control itself runs on the same core skills with the `moonbit` profile and zero loss of agent guidance.

## What Changes

- Split `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, and `domain-language` into **language-neutral core skills** under `.agents/skills/<skill>/` plus a **composable language profile** installed at `.agents/factory/profile.md` and an optional consumer-owned local override file at `.agents/factory/local.md`.
- Core skills name commands only by role (for example, format check, type check, unit tests, full check) and refer agents to `.agents/factory/profile.md` for language mappings and `.agents/factory/local.md` (when present) for repository-specific suites and rules.
- Ship two built-in language profiles (`moonbit` and `scala3-sbt-kyo`, using sbt 2, `kyo-test`, `scalafmt`, and Kyo as verified against `moonrockz/eventing-scala`) plus `--profile custom` (core skills only; the consumer writes and owns `.agents/factory/profile.md` in the documented profile format).
- Add a managed `SOFTWARE_FACTORY.md` starter skeleton at `.agents/factory/SOFTWARE_FACTORY.template.md` so consumers can adopt or diff upstream factory structure without local edits to `SOFTWARE_FACTORY.md` failing `factory check`.
- Embed all six shared skills (`mission-control`, `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`), the two built-in profiles, and `SOFTWARE_FACTORY.template.md` into the `mission-control-tools` factory bundle directly from their canonical sources (no hand copies).
- Extend `mission-control-tools factory install` with `--profile moonbit|scala3-sbt-kyo|custom`, storing `"profile": ["<id>"]` in `.config/factory.lock.json` (a one-element array so `tools-v0.3.0` snapshot checks stay forward-compatible), requiring `--profile` when the lock has no profile yet (fresh install or first upgrade from `0.3.0`), preserving it on later installs, and retiring `.agents/factory/profile.md` when switching to `custom`.
- Configure Mission Control itself with `.agents/factory/profile.md` (byte-identical to the `moonbit` profile) and `.agents/factory/local.md` (preserving Mission Control's workspace test catalog, browser/launch/Rego/extension-kit suites, scarce-runner rules, and local checks).
- Add deterministic checks that fail if any shipped core skill file contains a MoonBit command (`moon <subcommand>`, `moonx`, `.mbtx`), if `.agents/factory/profile.md` drifts from the `moonbit` profile, or if the `scala3-sbt-kyo` profile omits the verified `sbt` 2 / `kyo-test` / `scalafmt` commands or uses MoonBit/MUnit commands.
- Extend `scripts/smoke-tools.mbtx` to verify `--profile scala3-sbt-kyo` and `--profile custom` without MoonBit on `PATH`.

### Out of Scope

- Generating tool-specific agent definition files (`.claude/agents/`, `.codex/agents/`, `.cursor/agents/`, `.github/agents/`, `.opencode/agents/`). `factory install` manages skills, skill wrappers, `.agents/factory/profile.md`, and `.agents/factory/SOFTWARE_FACTORY.template.md`.
- Template interpolation or dynamic text rendering into `SKILL.md` files at install time.
- Port parity manifests and source-drift checks (Wave C, #147).
- Mission Control workspace discovery for sbt/Scala projects (#148).
- Consumer-side migration edits inside `moonrockz/eventing-scala` (happens after `tools-v0.4.0` releases).

## Capabilities

### New Capabilities
- `tooling/factory-language-profiles`: Language-neutral split of shared factory skills (`test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`), the documented language-profile format, built-in `moonbit` and `scala3-sbt-kyo` profiles, optional consumer `.agents/factory/local.md`, managed `.agents/factory/SOFTWARE_FACTORY.template.md`, single-source embedding, and deterministic no-MoonBit checks on core skills.

### Modified Capabilities
- `tools/factory-bundle`: Add `--profile moonbit|scala3-sbt-kyo|custom` to `factory install`, record `"profile": ["<id>"]` in `.config/factory.lock.json`, enforce single-value profile selection in same-version bundle checks while preserving `0.3.0` lock compatibility, install the six skills plus `.agents/factory/profile.md` and `.agents/factory/SOFTWARE_FACTORY.template.md`, and retire `.agents/factory/profile.md` when switching to `custom`.
- `tools/consumer-skill`: Update `mission-control` skill for `--profile`, the six managed factory skills, `.agents/factory/profile.md`, `.agents/factory/SOFTWARE_FACTORY.template.md`, and the `domain-language` / project data dictionary workflow.
- `tools/distribution`: Extend the cross-platform tools smoke check to install and check `--profile scala3-sbt-kyo` and `--profile custom` with no MoonBit commands on `PATH`.
- `tooling/software-factory`: Align `Scarce-runner testing and review discipline` so core `test-director` and `code-review` state the general scarce-runner rule and Mission Control's `.agents/factory/local.md` holds repository-specific workflow paths and `ci:*` labels.
- `tooling/change-verification`: Align `Single full local gate` and `Compiler contracts and formal proofs` with the core-skill + `moonbit` profile + `.agents/factory/local.md` split so Mission Control agents receive the same verification rules without hardcoding MoonBit commands into core skills.

## Tracking

- Issue: #146 (`Factory skills: a language-neutral core and language profiles (first: Scala 3, sbt, Kyo)`)
- Campaign: #149 (Wave B on `campaign/consumer-factory-b/integration`, CI-optimized campaign flow; releases `tools-v0.4.0` on merge to `main`)

## Impact

- **Published modules affected:**
  - `moonrockz/openspec-ext` (`apps/openspec-ext/bundle`): additive support for single-valued selection rules and same-version required selection keys in `SelectionRule` / `LockLayout` / `check` / `LockTarget` so `"profile"` enforces cardinality on same-version checks while remaining backward-compatible with `tools-v0.3.0` locks. All existing `html-design` and `moonrockz-design` APIs remain compatible.
- **Private / binary modules affected:**
  - `moonrockz/mission-control-tools` (`apps/tools`, `apps/tools/commands`, `apps/tools/factory_bundle`): `--profile` CLI parsing, `Profile` domain type, expanded factory bundle assembly, updated `mission-control` skill, and extended tests.
- **Repository guidance, skills, fixtures, and scripts:**
  - `.agents/skills/{test-director,code-review,adversarial-review,delivery-manager,domain-language}/`
  - `.agents/factory/profile.md` and `.agents/factory/local.md`
  - `AGENTS.md`, `SOFTWARE_FACTORY.md`, `CODING_STANDARDS.md`, `apps/tools/README.md`, `apps/tools/CHANGELOG.md`
  - `scripts/tools-bundles.mbtx`, `scripts/smoke-tools.mbtx`, `scripts/versions.mbtx`, `.gitattributes`, `tests/bundle-fixtures/factory/`
  - `tests/tools-bundle-laws`, `tests/okf-openspec-acceptance`
