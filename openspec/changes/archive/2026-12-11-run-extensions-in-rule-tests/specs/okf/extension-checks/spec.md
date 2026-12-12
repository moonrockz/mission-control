# Spec Delta

## ADDED Requirements

### Requirement: Extension check in a rule pack test case
WHEN a test case of a rule pack runs a rule with an extension check, the library SHALL call the extension for each document of the fixture that the rule selects, and SHALL give the comparison each finding that the reply gives, with the name of the rule, the path and the line. IF such a call fails or its reply is not valid, THEN the test case SHALL have a fault with the message of the failure, and the comparison SHALL NOT count that failure as a finding.

#### Scenario: Two fixes of a release note
- **WHEN** the fixture has `/releases/1.4.md` with the open ticket `PAY-1042` in the first fix and no ticket in the second fix, and the test case expects the two findings of `release-note-fix-has-ticket` on that path
- **THEN** the test case passes

#### Scenario: Guest error
- **WHEN** the guest reports the error `ticket table is absent` for `/releases/1.5.md` of the fixture
- **THEN** the test case has a fault whose message is `/releases/1.5.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent`, and it does not pass
