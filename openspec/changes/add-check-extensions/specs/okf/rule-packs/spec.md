# Spec Delta

## MODIFIED Requirements

### Requirement: Checks of a rule with a part selector
IF a pack rule has a part selector and a check that cannot read a part, THEN the parse SHALL raise a typed error that names the rule and the check. The check `parts` SHALL read a part and SHALL read a document. The check `extension` SHALL read a part and SHALL read a document.

#### Scenario: Unique check on parts
- **WHEN** a rule has `select: { part: { type: Requirement } }` and `unique: title`
- **THEN** the parse raises an error that names the rule and `unique`

#### Scenario: Extension check on parts
- **WHEN** a rule has `select: { type: Release Note, part: { type: Fix } }` and `extension: team-checks`
- **THEN** the pack parses, and each part of the type `Fix` in a release note is a target of the rule
