# Spec Delta

## ADDED Requirements

### Requirement: Pull request pass as release evidence
WHERE the reuse mode of CI is `reuse`, WHEN no direct run of `ci.yml` qualifies the candidate commit, the release plan SHALL accept the proven pull request pass of that commit as the `ci.yml` pass for `validate` and `test-browser`, and SHALL record the ID of the pull request run.

#### Scenario: Release of a commit with a short run on main
- **WHEN** an administrator starts a release for a commit whose run on `main` used a pull request pass
- **THEN** the plan names the pull request run as the evidence, and all platform, signing, provenance and publication gates stay the same

#### Scenario: Short run is not evidence
- **WHEN** the run on `main` skipped the Linux jobs and the plan cannot prove the pull request pass
- **THEN** the Release workflow runs its own validation and its own browser job

#### Scenario: Nightly failure of the candidate
- **WHEN** the pull request pass has the tree of the candidate, and the nightly run for the same commit failed
- **THEN** the Release workflow runs its own validation and its own browser job

#### Scenario: Release preparation pull request
- **WHEN** a release pull request ran only the preparation checks and merges into `main`
- **THEN** no pull request pass exists, and the Release workflow runs its own validation and its own browser job

#### Scenario: Report mode
- **WHEN** the mode is `report`
- **THEN** the release plan uses only direct runs of `ci.yml`, as before
