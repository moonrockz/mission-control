## ADDED Requirements

### Requirement: Release draft readiness

WHEN the release script refreshes a draft with completed highlights, the release script SHALL verify that the pushed head matches the reviewed candidate and contains the freshly fetched target tip before marking the pull request ready. IF the comparison fails, THEN the release script SHALL leave the draft unready and explain how to update it.

#### Scenario: Main advances after preparation
- **WHEN** the author integrates the latest main locally but the pushed release branch still lacks that change
- **THEN** refreshing the release leaves the pull request in draft until the verified update is pushed

#### Scenario: Ready candidate
- **WHEN** the release notes are complete and the verified remote candidate contains the latest fetched target
- **THEN** the script can mark the pull request ready without changing the publication gates
