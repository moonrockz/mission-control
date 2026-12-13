## ADDED Requirements

### Requirement: Select rule subjects
The library SHALL match built-in and custom rules against exact bundle labels (`bundle:`), resource kinds (`kind:`), workspace subtrees (`tree:`) and workspace path patterns (`path:`). The library SHALL compare case-sensitive slash-separated segments, with `*` for zero or more characters within one segment and a full segment `**` for zero or more segments.

#### Scenario: Glob at the root
- **WHEN** the path pattern is `path:**/README.md`
- **THEN** it matches both `README.md` and `apps/cli/README.md`

### Requirement: Target and exclusion precedence
The library SHALL accept any matching target or all subjects when targets are absent, and reject any shared or rule exclusion. The library SHALL treat an empty target list as selecting nothing and a missing attribute as no match.

#### Scenario: Boundary and exclusion
- **WHEN** targets contain `tree:kb` and exclusions contain `path:kb/**/generated/*.md`
- **THEN** the rule checks `kb/a.md` and skips `kb2/a.md`, `kb/generated/b.md` and `kb/x/generated/b.md`

### Requirement: Apply selection to findings
The library SHALL select eligible inputs for each subject check and eligible emitted file findings before counts, limits and scores. The library SHALL retain reference context and diagnostics about the configuration or plan.

#### Scenario: Custom finding
- **WHEN** a custom check emits a finding for an excluded document
- **THEN** the finding contributes no count or penalty

### Requirement: Scope of a replacement rule
WHEN a rule replaces another rule, the library SHALL require each subject to pass the effective selection of both rules.

#### Scenario: Disjoint selections
- **WHEN** the original rule targets only `tree:kb/design` and its replacement targets only `tree:kb/notes`
- **THEN** the replacement gives no finding
