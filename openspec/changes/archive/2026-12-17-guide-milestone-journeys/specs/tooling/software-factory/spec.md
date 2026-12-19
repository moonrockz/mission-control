## ADDED Requirements

### Requirement: Milestones follow user journeys
WHEN a team plans a milestone, the guide SHALL instruct the team to name the owner, link the user journey and define observable conditions for the result.

#### Scenario: One journey crosses repositories
- **WHEN** two repositories contribute to one outcome
- **THEN** the guide links their work to the same milestone and identifies the evidence and tested revision for each condition

#### Scenario: A successful build leaves a broken download
- **WHEN** all changes land but the user cannot run the download
- **THEN** the guide keeps the milestone open, records the missing or failed evidence and calls for a repeat check before the owner records acceptance

#### Scenario: Small independent fix
- **WHEN** a single fix has no milestone
- **THEN** the guide allows the issue or change to state the outcome and check without a new milestone or mandatory document set
