# Delta for okf/validation

## ADDED Requirements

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

### Requirement: Extension key prefix
The library SHALL treat frontmatter keys that start with `x-` on concepts and on the root `index.md` as known extension keys that produce no unknown-key finding.

#### Scenario: Extension key with x- prefix
- **WHEN** a concept has `x-acme-owner: data-platform` and the root `index.md` has `x-acme-domain: finance`
- **THEN** neither key produces an unknown-key finding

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

## MODIFIED Requirements

### Requirement: Advisory rules
The library SHALL ship advisory rules that report missing `title` or `description`, unknown `status` values, stale concepts, concepts not indexed, description drift, duplicate titles, broken links, links that escape the bundle and OKF v0.3 field-shape issues. The caller SHALL choose the severity of each advisory rule.

#### Scenario: Broken link as a warning
- **WHEN** a concept has a broken link and the caller sets `link-broken` to warning
- **THEN** the finding for that link has the severity warning
