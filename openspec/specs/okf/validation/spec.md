# okf/validation Specification

## Purpose
Check OKF bundles against the OKF v0.3 and v0.2 conformance rules and against rules that profiles and callers add, and report the results as structured findings.

## Requirements

### Requirement: Findings
The library SHALL report each validation result as a finding with a severity (error, warning or information), a rule name, a document path, an optional line, a message, an optional hint and optional points.

#### Scenario: Finding fields
- **WHEN** a concept at `/tables/orders.md` has no `type`
- **THEN** the finding has the severity error, the rule `concept-missing-type` and the path `/tables/orders.md`

#### Scenario: Finding with points
- **WHEN** an extension check gives a finding object with `"points": "2"`
- **THEN** the finding has the points 2, and a finding of a check that gives no points has no points

### Requirement: Finding order
The library SHALL sort findings by severity, then by subject (the validation config, then profiles by name, then documents of bundles by bundle label and path, then stray files by path), then by line, then by part, then by rule name, then by message, then by hint, then by points, so that the same input always gives the same order.

#### Scenario: Stable order
- **WHEN** a caller validates the same bundle two times
- **THEN** both runs return the same findings in the same order

#### Scenario: Findings that differ only in the hint
- **WHEN** a rule reports two findings with an equal severity, subject, line, part and message, one with the hint `a` and one with the hint `b`, in each of the two possible orders
- **THEN** the two reports have the finding of the hint `a` before the finding of the hint `b`

#### Scenario: Findings that differ only in the points
- **WHEN** a rule reports two findings that are equal except that one has 2 points and one has no points, in each of the two possible orders
- **THEN** the two reports have the finding with no points before the finding with 2 points

### Requirement: OKF v0.2 conformance rules
The library SHALL ship a rule set for OKF v0.2 conformance. It SHALL report an error for each concept without parseable frontmatter, for each concept without a non-empty `type`, and for each `index.md` or `log.md` that does not follow its format.

#### Scenario: Conformant bundle
- **WHEN** every concept has valid frontmatter with a non-empty `type`
- **THEN** the conformance rule set reports no error

#### Scenario: Empty type
- **WHEN** a concept has `type: ""`
- **THEN** the conformance rule set reports an error for that concept

### Requirement: OKF v0.3 conformance rules
The library SHALL ship a rule set for OKF v0.3 conformance alongside `okf_v02_conformance()`. It SHALL report an error for each invalid frontmatter block in any Markdown file under the bundle root, for each sub-index with frontmatter, for each `log.md` with frontmatter, and for each `log.md` section heading that is not a real `YYYY-MM-DD` date. It SHALL NOT report a conformance error for a Markdown file without frontmatter or without `type`.

#### Scenario: Non-concept Markdown file is conformant in v0.3
- **WHEN** a v0.3 bundle contains `README.md` with no frontmatter and valid concept files
- **THEN** the v0.3 conformance rule set reports no error

#### Scenario: Invalid frontmatter in non-concept Markdown file
- **WHEN** a v0.3 bundle contains `notes.md` with broken YAML frontmatter and no `type`
- **THEN** the v0.3 conformance rule set reports a `frontmatter-invalid` error for `notes.md`

#### Scenario: Log with frontmatter fails v0.3 conformance
- **WHEN** a v0.3 bundle has a `log.md` that starts with `---`
- **THEN** the v0.3 conformance rule set reports a `log-has-frontmatter` error

### Requirement: Tolerated content
The library SHALL not report an error for missing optional fields, unknown types, unknown keys, broken links or a missing `index.md`.

#### Scenario: Unknown type and broken link
- **WHEN** a concept has `type: Playbook` and a broken link
- **THEN** the conformance rule set reports no error for that concept

### Requirement: Extension key prefix
The library SHALL treat frontmatter keys that start with `x-` on concepts and on the root `index.md` as known extension keys that produce no unknown-key finding.

#### Scenario: Extension key with x- prefix
- **WHEN** a concept has `x-acme-owner: data-platform` and the root `index.md` has `x-acme-domain: finance`
- **THEN** neither key produces an unknown-key finding

### Requirement: Advisory rules
The library SHALL ship advisory rules that report missing `title` or `description`, unknown `status` values, stale concepts, concepts not indexed, description drift, duplicate titles, broken links, links that escape the bundle and OKF v0.3 field-shape issues. The library SHALL apply `concept-missing-description` only to concepts with written frontmatter, not to profile-derived concepts that have no frontmatter block. The caller SHALL choose the severity of each advisory rule.

#### Scenario: Broken link as a warning
- **WHEN** a concept has a broken link and the caller sets `link-broken` to warning
- **THEN** the finding for that link has the severity warning

#### Scenario: Written concept without description
- **WHEN** an OKF concept has written YAML frontmatter with `type` and `title` but no `description`, and the caller runs the advisory rules
- **THEN** validation reports a `concept-missing-description` warning for that concept

#### Scenario: Profile-derived OpenSpec document without frontmatter
- **WHEN** an OpenSpec specification or proposal has no YAML frontmatter and its metadata is derived by the `openspec` profile, and the caller runs the advisory rules
- **THEN** validation reports no `concept-missing-description` finding for that document

### Requirement: OKF v0.3 advisory checks
The library SHALL ship advisory checks for OKF v0.3 field shape, lifecycle and computation rules: non-concept Markdown files, malformed `stale_after`, invalid or date-only comparison timestamps, invalid actors, incomplete or outdated `verified` events, incomplete `generated` or `sources` entries, unresolved citations, `superseded_by` without `deprecated`, v0.2 path-field fallbacks, invalid root `license` values and incomplete Attested Computations.

#### Scenario: Non-concept Markdown warning
- **WHEN** a bundle contains `README.md` with no frontmatter and the caller runs the advisory rules
- **THEN** validation reports a `markdown-not-concept` warning for `README.md`

#### Scenario: Malformed stale_after warning
- **WHEN** a concept has `stale_after: "soon"` and the caller runs the advisory rules
- **THEN** validation reports a `stale-after-malformed` warning for that concept

#### Scenario: Superseded without deprecated status
- **WHEN** a concept has `status: stable` and `superseded_by: /metrics/new.md`
- **THEN** validation reports a `superseded-by-not-deprecated` warning

### Requirement: Rule sets
The library SHALL run validation as a composition of rule sets. A caller or a profile SHALL be able to add a rule set, and to turn off a rule by name.

#### Scenario: Turn off a rule
- **WHEN** a caller turns off `duplicate-title`
- **THEN** validation reports no `duplicate-title` finding

#### Scenario: Profile rule set
- **WHEN** a profile adds a rule set with the rule `decision-no-id`
- **THEN** validation reports `decision-no-id` findings together with the core findings

### Requirement: Deterministic inputs
WHEN a rule needs the current date or time, the library SHALL get it from the clock provider that the caller supplies, and SHALL not read the system clock in the core.

#### Scenario: Fixed clock
- **WHEN** a caller validates with a clock fixed at `2026-10-23T00:00:00Z`
- **THEN** staleness findings use that instant

### Requirement: Validation summary
The library SHALL give the number of findings for each severity, and SHALL say whether the result fails for a given strictness: errors fail always, and warnings fail only in strict mode.

#### Scenario: Strict mode
- **WHEN** validation finds warnings and no errors, and the caller selects strict mode
- **THEN** the summary says that the result fails

### Requirement: Rule names
The library SHALL represent rule names as values that are not empty and are in kebab case, and SHALL report a validation config that overrides or turns off a rule name that no active rule set and no built-in rule defines. The config SHALL turn off and change the severity of the built-in rules `profile-invalid` and `validation-config-unknown-rule` as it does for other rules.

#### Scenario: Misspelled rule
- **WHEN** a caller turns off `link-broke` and no rule has that name
- **THEN** validation reports that the config names an unknown rule

#### Scenario: Built-in rule turned off
- **WHEN** a caller turns off `validation-config-unknown-rule` and also turns off `link-broke`
- **THEN** validation reports no finding for either name

### Requirement: Finding subjects
A finding SHALL name its subject as a document of a bundle (a bundle label and a bundle path) or as a stray file (a store path), not as raw text.

#### Scenario: Stray file
- **WHEN** validation reports a stray Markdown file
- **THEN** the finding has a stray subject with the store path of the file

### Requirement: Invalid profiles
The library SHALL report a profile whose definitions break a rule of a value type, such as a rule name that is not in kebab case, as a `profile-invalid` error, for each profile method that can fail. The library SHALL use none of the definitions that fail, and SHALL keep the definitions of the other profiles.

#### Scenario: Severity for a rule name with spaces
- **WHEN** a profile gives a severity for the rule name `Not Kebab`
- **THEN** validation reports `profile-invalid` for that profile

#### Scenario: Invalid vocabulary
- **WHEN** a profile raises an error when it gives its vocabulary
- **THEN** validation reports `profile-invalid` for that profile

#### Scenario: Registers of a valid profile
- **WHEN** one profile has an invalid register and another profile defines the register that a record reference names
- **THEN** the record reference resolves

### Requirement: Report for a set of documents
WHEN a caller restricts a report to a set of documents, the library SHALL keep each finding whose subject is one of those documents and each finding whose subject is not a document of a bundle, and SHALL count the severities and decide the fail result from the kept findings only.

#### Scenario: Finding outside the set
- **WHEN** a report has an error for `/a.md` and a warning for `/b.md`, and a caller restricts it to `/b.md`
- **THEN** the restricted report has one warning, no error, and does not fail without strict mode

#### Scenario: Configuration finding is kept
- **WHEN** a report has a `validation-config-unknown-rule` finding and a caller restricts it to any set of documents
- **THEN** the restricted report keeps that finding

### Requirement: Rule pack finding subject
The library SHALL name a rule pack as the subject of a finding about that pack, with the path of the pack file, and SHALL sort these findings after the validation config and before the profiles.

#### Scenario: Pack subject
- **WHEN** validation reports a `rule-pack-invalid` finding for `rules/decisions.yaml`
- **THEN** the subject of the finding is the rule pack at `rules/decisions.yaml`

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

### Requirement: Explain how to index a concept

WHEN the library reports `concept-not-indexed`, the library SHALL explain that an entry is a list item that starts with a link and give an example relative to a named index.

#### Scenario: A paragraph links to a product
- **WHEN** the root index links to `products/moonbase/product.md` only in a paragraph
- **THEN** the warning identifies the missing list entry and gives a copyable bullet with the product title, relative path and description

#### Scenario: Apply the suggested entry
- **WHEN** a contributor adds the suggested entry to the indicated index and validates again
- **THEN** the concept has no missing entry or description drift warning
