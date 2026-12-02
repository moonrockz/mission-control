# Spec Delta

## ADDED Requirements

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
