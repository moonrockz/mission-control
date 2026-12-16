# Spec Delta

## ADDED Requirements

### Requirement: Return to one issue in Today

WHEN a person opens Today, the system SHALL join accessible assignment and private follow facts by workspace and verified issue identity and restore the selected issue on return from its linked records.

#### Scenario: Interest and responsibility
- **WHEN** a person tracks an unassigned issue, follows it and then receives an assignment
- **THEN** tracking alone adds no row, Following shows one private row and the assignment replaces it with one action while unrelated assignments remain distinct

#### Scenario: Unfollow
- **WHEN** the person stops following
- **THEN** all links and independent obligations remain and other people see no private follow state

#### Scenario: Return to evidence
- **WHEN** a person follows a link to Knowledge or Delivery and returns
- **THEN** focus returns to the selected row and the detail distinguishes issue state, progress, handoff, pull request, merge and verification with their evidence

#### Scenario: Only branch evidence
- **WHEN** a required check passed on the branch alone
- **THEN** verification remains pending after merge even if the issue is closed
