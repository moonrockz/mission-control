# Spec Delta: okf/validation

## MODIFIED Requirements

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
