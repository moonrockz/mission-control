# Spec Delta

## ADDED Requirements

### Requirement: Pull request pass in an Insiders build
WHERE the reuse mode of CI is `reuse`, WHEN the fast-track workflow builds a commit that has a proven pull request pass, the fast-track workflow SHALL count the passed jobs of that pull request run as checked, and SHALL link that run on the release page.

#### Scenario: Insiders build after a short run on main
- **WHEN** the run on `main` skipped the Linux jobs because of a pull request pass
- **THEN** the build does not repeat those Linux checks, and the release page links the pull request run

#### Scenario: No proof
- **WHEN** the commit has no proven pull request pass and no direct pass
- **THEN** the release page shows the missing checks as not checked, and the workflow runs them as before

#### Scenario: Nightly failure for the same commit
- **WHEN** the nightly run failed a job for the commit, and the pull request run passed that job
- **THEN** the workflow does not use the pull request run, and the release page has the warning, the failed check and the status `failed`

### Requirement: Nightly result as direct evidence
The fast-track workflow SHALL read a scheduled run of `ci.yml` for the exact commit as a direct run, with its passed and failed jobs.

#### Scenario: Nightly pass
- **WHEN** only the nightly run passed the Linux jobs for the commit
- **THEN** the workflow counts those jobs as checked
