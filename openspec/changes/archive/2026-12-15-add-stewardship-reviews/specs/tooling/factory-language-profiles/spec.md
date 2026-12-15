## MODIFIED Requirements

### Requirement: Language-neutral core skills
The shared factory skills `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, `performance-reviewer`, `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`, and `continuous-improvement` and their references SHALL define their method, verification modes, gates, and report formats by command role, using `.agents/factory/profile.md` for language mappings and `.agents/factory/local.md` if present for local rules.

#### Scenario: Core skill names a command by role
- **WHEN** an agent reads `.agents/skills/test-director/references/strict-mode.md`, `.agents/skills/code-review/SKILL.md`, or `.agents/skills/performance-auditor/SKILL.md`
- **THEN** the skill names command roles such as format check, type check, unit tests, and full check, and points to `.agents/factory/profile.md` and optional `.agents/factory/local.md` for concrete commands

#### Scenario: Core skill stays free of MoonBit commands
- **WHEN** the repository tests inspect every file of the thirteen shipped factory skills in the embedded factory bundle
- **THEN** no file contains a `moon` subcommand (`moon build`, `moon test`, `moon check`, `moon fmt`, `moon run`, `moon update`, `moon add`, `moon info`, `moon install`, `moon prove`), the word `moonx`, or `.mbtx`

### Requirement: Single-source embedding of canonical core skills
The bundle embed script (`mise run tools:bundles`) SHALL embed `test-director`, `code-review`, `adversarial-review`, `delivery-manager`, `domain-language`, `performance-auditor`, `performance-reviewer`, `ui-ux-auditor`, `ui-ux-reviewer`, `product-auditor`, `product-reviewer`, and `continuous-improvement` directly from `.agents/skills/<skill>/` alongside the consumer-only files in `apps/openspec-ext/factory_bundle/files/`, without a second copy.

#### Scenario: Canonical skill edit invalidates bundle freshness
- **WHEN** a maintainer edits `.agents/skills/code-review/SKILL.md` or `.agents/skills/performance-auditor/SKILL.md` and does not run `mise run tools:bundles`
- **THEN** `mise run validate:tools-bundles` fails and names `apps/openspec-ext/factory_bundle/content.generated.mbt`
