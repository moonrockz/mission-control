# Spec Delta

## MODIFIED Requirements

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
