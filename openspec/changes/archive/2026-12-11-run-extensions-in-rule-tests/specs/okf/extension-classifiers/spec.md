# Spec Delta

## ADDED Requirements

### Requirement: Extension classifier in a rule pack test case
WHEN a test case of a rule pack runs a classifier rule with the key `extension`, the library SHALL call the extension for each document of the fixture that the classifier applies to, and the rules of the pack SHALL count its facts as in a validation with a rule plan. IF such a call fails or its reply is not valid, THEN the test case SHALL have a fault with the cause of the fact `classifier-problem`.

#### Scenario: Fact that a rule needs
- **WHEN** the pack has the extension classifier `release-note-fixes` that names `team-facts` and the rule `note-needs-fix` with `parts: { of: { type: Fix }, min: 1 }`, the fixture has a release note with the ticket `PAY-1042`, and the test case expects no finding
- **THEN** `team-facts` gives the fact `type: Fix` to the paragraph, `note-needs-fix` reports nothing, and the test case passes

#### Scenario: Release note without a ticket
- **WHEN** the fixture has a release note without a ticket, and the test case expects one finding of `note-needs-fix` on its path
- **THEN** the test case passes

#### Scenario: Guest error in a classifier
- **WHEN** the call of `release-note-fixes` ends with the guest error `bad ticket table` for `/releases/1.4.md` of the fixture
- **THEN** the test case has a fault whose message names `release-note-fixes`, `team-facts` and `bad ticket table`, and it does not pass
