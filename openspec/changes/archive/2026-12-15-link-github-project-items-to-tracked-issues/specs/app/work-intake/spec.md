# Spec Delta

## ADDED Requirements

### Requirement: Inspect GitHub Projects for a tracked issue

WHEN a maintainer inspects the GitHub Projects of a tracked issue, the system SHALL show the visible unarchived project items for that issue with a separate confirmation reference for each selection and no saved changes.

#### Scenario: Choose from two boards
- **WHEN** the release and support boards both contain calendar issue 42
- **THEN** inspection shows each project ID, title, URL, item ID, issue identity, observation time and available Status separately
- **AND** the maintainer can distinguish the boards even if their titles match

#### Scenario: No visible items or no Status
- **WHEN** the issue has no visible active items or a visible item has no usable single-select field named Status
- **THEN** the first result is an empty selection and the second shows that item with Status unavailable

#### Scenario: Refuse a partial answer
- **WHEN** GitHub returns partial errors, another issue, invalid content, ambiguous identities, more than 20 active items or an incomplete page
- **THEN** the command explains the refusal and issues no confirmation reference

#### Scenario: Check local access first
- **WHEN** the work item is missing, belongs to another workspace, is a Discussion or lacks the required access
- **THEN** the command refuses the operation before it contacts GitHub or saves data

### Requirement: Confirm one GitHub Project item

WHEN a maintainer confirms an inspected GitHub Project item with write access, the system SHALL recheck the selection and save only the selected observation against the existing issue in that instance, project and workspace.

#### Scenario: Save one selection
- **WHEN** the maintainer confirms the release board alone
- **THEN** only that link is saved, the reply identifies the original work item and no issue, work item, intent, run or GitHub write is created

#### Scenario: Reject a stale selection
- **WHEN** the fresh read omits the selection, shows an archived item, fails access or differs from the preview in an identity, project URL, title or Status
- **THEN** confirmation fails without changing any saved link and asks for a new inspection

#### Scenario: Status changes back between reads
- **WHEN** release changes from Done to Open and back to Done between reads, all selected values match and no newer local save exists
- **THEN** confirmation accepts the observation without claiming that Status stayed constant

#### Scenario: Retry and refresh
- **WHEN** a reply is lost after a successful save and the same selection is confirmed again after a restart with unchanged GitHub data
- **THEN** the same link and work item return once with the original save time
- **AND** a fresh inspection and confirmation after a board change updates only that project's observation

#### Scenario: Concurrent changes
- **WHEN** confirmations overlap for two boards and one writer also retries an older observation of the release board
- **THEN** both distinct links survive, each project has at most one link and an older confirmation cannot overwrite a newer save

### Requirement: Keep GitHub Project observations separate from delivery

WHEN a maintainer lists saved GitHub Project links offline, the system SHALL show each last confirmed observation and its time for the selected work item independently of issue state, intent approval and delivery evidence.

#### Scenario: P42 Two boards disagree
- **WHEN** the release board says Done and support says In progress for the same open issue with no verified merge
- **THEN** both saved values appear after restart, the issue stays open, the work list contains the original item once and delivery remains unverified

#### Scenario: Preserve existing work
- **WHEN** a maintainer links a project during an interrupted promotion or publication, resumes the operation and then refreshes the project
- **THEN** the approval and published revision remain usable with the original evidence and each operation completes once

#### Scenario: Retain the last observation
- **WHEN** a later inspection omits the saved project or fails, or a local write fails before replacement
- **THEN** the previous observation remains available offline with its original time and no claim of current membership

### Requirement: Preserve existing work clients

WHEN a maintainer uses the GitHub Project commands, the system SHALL support text and versioned JSONL output while preserving existing work commands and their stored and public record formats.

#### Scenario: Read project records
- **WHEN** the maintainer requests JSONL for inspection, confirmation or offline listing
- **THEN** each result uses the registered `work.project` version `0.1.0` with the original work ID and distinguishes a preview from a saved observation

#### Scenario: Older client or server
- **WHEN** an old client lists work after a link is saved or a new client sends a project command to an old server
- **THEN** the old client reads the same issues and Discussions and the new client reports an unsupported command without replaying a write
