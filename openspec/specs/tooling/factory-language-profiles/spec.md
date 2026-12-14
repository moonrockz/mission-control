# tooling/factory-language-profiles Specification

## Purpose

Split the shared software-factory skills (`test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, and `performance-reviewer`) into language-neutral core skills and selectable language profiles, so that a consumer repository in any language installs and checks the same factory skills without rewriting them by hand.

Each core skill stays under `.agents/skills/<skill>/` and names commands only by role (for example, format check, type check, unit tests, full check). A language profile installed at `.agents/factory/profile.md` maps each role to commands and states the language targets, suite layout, file kinds, and review checklist. A repository can add optional local overrides and workspace catalogs in `.agents/factory/local.md`, which `factory install` does not manage. Example: `moonrockz/eventing-scala` runs `mission-control-tools factory install --agents claude,codex --profile scala3-sbt-kyo`, receives the eight skills, the Claude Code wrappers, `.agents/factory/profile.md` (`scala3-sbt-kyo`), and `.agents/factory/SOFTWARE_FACTORY.template.md`, and keeps its own module list in `.agents/factory/local.md`.

## Requirements

### Requirement: Language-neutral core skills
The shared factory skills `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, and `performance-reviewer` (including their reference files) SHALL define their method, verification modes, gates, and report formats by command role, directing agents to `.agents/factory/profile.md` for language mappings and `.agents/factory/local.md` (when present) for local rules.

#### Scenario: Core skill names a command by role
- **WHEN** an agent reads `.agents/skills/test-director/references/strict-mode.md`, `.agents/skills/code-review/SKILL.md`, or `.agents/skills/performance-auditor/SKILL.md`
- **THEN** the skill names command roles such as format check, type check, unit tests, and full check, and points to `.agents/factory/profile.md` and optional `.agents/factory/local.md` for concrete commands

#### Scenario: Core skill stays free of MoonBit commands
- **WHEN** the repository tests inspect every file of the eight shipped factory skills in the embedded factory bundle
- **THEN** no file contains a `moon` subcommand (`moon build`, `moon test`, `moon check`, `moon fmt`, `moon run`, `moon update`, `moon add`, `moon info`, `moon install`, `moon prove`), the word `moonx`, or `.mbtx`

### Requirement: Documented language profile format
The factory SHALL document the section contract of `.agents/factory/profile.md` (profile identity, command-role table, targets and build rules, suite kinds and zero-test/isolation rules, file kinds and formatting, and language-specific code-review checklist) so that a consumer in another language can author its own profile with `--profile custom`.

#### Scenario: Built-in profiles satisfy the profile contract
- **WHEN** tests inspect `apps/tools/factory_bundle/files/profiles/moonbit.md` and `apps/tools/factory_bundle/files/profiles/scala3-sbt-kyo.md`
- **THEN** both profiles contain every required section heading and map all fourteen standard command roles (`format`, `format-check`, `type-check`, `lint`, `validate`, `unit-tests`, `filtered-tests`, `property-laws`, `acceptance-tests`, `build`, `full-check`, `wave-gate`, `clean-build`, `contracts-and-proofs`)

### Requirement: MoonBit profile and Mission Control parity
The `moonbit` profile SHALL map every command role to MoonBit and `mise` commands, document the four targets (`wasm`, `wasm-gc`, `js`, `native`), `.mbtx` rules, and MoonBit `declare`/`moon prove` contracts, and Mission Control's `.agents/factory/profile.md` SHALL match the embedded `moonbit` profile byte for byte while `.agents/factory/local.md` preserves Mission Control's workspace test catalog and repository-specific rules.

#### Scenario: Mission Control profile stays synchronized
- **WHEN** a maintainer edits `.agents/factory/profile.md` without updating the `moonbit` profile source (or vice versa)
- **THEN** `mise run test` fails and names the drift between `.agents/factory/profile.md` and the embedded `moonbit` profile

#### Scenario: Mission Control preserves existing verification rules
- **WHEN** an agent in Mission Control reads `.agents/skills/test-director/SKILL.md`, `.agents/factory/profile.md`, and `.agents/factory/local.md`
- **THEN** the combined guidance still provides `mise run check`, `mise run ci:local`, `test:launch`, `test:browser`, `test:rego-wasm`, `test:extension-kits`, `test:scripts`, `declare`/`moon prove`, and the scarce-runner rules

### Requirement: Scala 3 sbt Kyo profile
The `scala3-sbt-kyo` profile SHALL map every command role to sbt 2, `kyo-test`, `scalafmt`, and `mise` commands verified against `moonrockz/eventing-scala`, SHALL cover the JVM, Scala.js, and Scala Native cross-project targets, and SHALL contain no MoonBit or MUnit commands.

#### Scenario: Scala profile commands match eventing-scala
- **WHEN** tests inspect `apps/tools/factory_bundle/files/profiles/scala3-sbt-kyo.md`
- **THEN** the profile maps `format`, `format-check`, `type-check`, `build`, `unit-tests`, `full-check`, and `clean-build` to verified `sbt` 2 / `scalafmt` / `kyo-test` / `mise` commands (`sbt "scalafmtAll; scalafmtSbt"`, `sbt "scalafmtCheckAll; scalafmtSbtCheck"`, `sbt Test/compile`, `sbt testFull`, `sbt shutdown`, `mise run check`), notes the zero-test `kyo-test` count rule, and contains no MoonBit commands or MUnit test/dependency commands

### Requirement: Managed software factory skeleton template
The factory bundle SHALL include `.agents/factory/SOFTWARE_FACTORY.template.md` as a managed reference skeleton covering the parts table, stages of a change, delivery checkpoints, standard and campaign delivery flows (including every heading anchor that a shipped core skill links to, such as `Delivery checks` and `Work during a wait`), execution environments, and differences-from-upstream table, without managing the consumer's `SOFTWARE_FACTORY.md` file directly.

#### Scenario: Consumer edits SOFTWARE_FACTORY.md
- **WHEN** a consumer copies `.agents/factory/SOFTWARE_FACTORY.template.md` to `SOFTWARE_FACTORY.md`, customizes it, and runs `mission-control-tools factory check --bundle`
- **THEN** `factory check --bundle` exits with 0 and reports no drift for `SOFTWARE_FACTORY.md`

#### Scenario: Core skill anchor exists in the template
- **WHEN** tests check every `SOFTWARE_FACTORY.md#<anchor>` link inside the shipped core skills
- **THEN** every anchor resolves to a heading slug in the embedded `.agents/factory/SOFTWARE_FACTORY.template.md`

### Requirement: Single-source embedding of canonical core skills
The bundle embed script (`mise run tools:bundles`) SHALL embed `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, and `performance-reviewer` directly from `.agents/skills/<skill>/` alongside the consumer-only files in `apps/tools/factory_bundle/files/`, so that no hand copy of a canonical core skill exists in `apps/tools/factory_bundle/files/`.

#### Scenario: Canonical skill edit invalidates bundle freshness
- **WHEN** a maintainer edits `.agents/skills/code-review/SKILL.md` or `.agents/skills/performance-auditor/SKILL.md` and does not run `mise run tools:bundles`
- **THEN** `mise run validate:tools-bundles` fails and names `apps/tools/factory_bundle/content.generated.mbt`
