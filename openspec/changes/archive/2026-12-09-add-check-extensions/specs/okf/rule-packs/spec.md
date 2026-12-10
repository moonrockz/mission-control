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

### Requirement: Part selectors of a rule
WHERE the selector of a pack rule has the key `part` with a mapping of facts, the library SHALL select, in each document that matches the other keys of the selector, each part that has every one of those facts among the facts that the rule counts. Each finding of the rule SHALL have the path of the document and the key of the part.

#### Scenario: Requirements of spec deltas
- **WHEN** a rule has `select: { type: Spec Delta, part: { type: Requirement } }` and a spec delta has two parts of the type `Requirement`
- **THEN** the rule has two targets in that document, one for each requirement

#### Scenario: Two parts on one line
- **WHEN** a rule selects a list and its first list item, which start on one line, and reports each of them
- **THEN** the two findings have the same line and different part keys

#### Scenario: Part with a selector in a named scheme
- **WHEN** a provider gives a part with the scheme `office.selector/1`, and a rule that selects that part reports it
- **THEN** the finding has the path of the document and the key of the part, and it has no line

#### Scenario: Part key with a text value
- **WHEN** a rule has `select: { part: intro }`
- **THEN** the library matches `part` as a frontmatter field, as it did before this change

## ADDED Requirements

### Requirement: Line of a finding on a part
A finding of a rule with a part selector SHALL have the line where its part starts WHEN the part has a range of text, or a line of that part WHEN an extension check gives that line. A finding of such a rule SHALL have no line WHEN its part has a selector in a named scheme.

#### Scenario: Line where a requirement starts
- **WHEN** a rule with the check `parts` reports the requirement `Score floor`, whose part starts on line 12 and ends on line 20
- **THEN** the finding has the line 12

#### Scenario: Line that an extension check gives
- **WHEN** an extension check gives a finding object with `"part": "0.0"` and `"line": 8`, and the part `0.0` has the lines 6 to 9
- **THEN** the finding has the part `0.0` and the line 8

#### Scenario: Line outside the part
- **WHEN** an extension check gives a finding object with `"part": "0.0"` and `"line": 12`, and the part `0.0` has the lines 6 to 9
- **THEN** the rule reports no finding of that reply
