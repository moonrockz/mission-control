# Spec Delta

## ADDED Requirements

### Requirement: Share equivalent pending reads
WHEN concurrent callers request the same read of the same verified workspace snapshot, arguments and permissions, the server SHALL share one analysis and deliver the appropriate reply to each caller. IF an input changes, THEN a later caller SHALL NOT receive an earlier result. WHEN a read fails or all callers leave, the server SHALL permit a fresh retry.

#### Scenario: Two views of one workspace
- **WHEN** two views request the same intent during one pending analysis and one disconnects
- **THEN** one computation serves the remaining view and the disconnected view cannot block completion

#### Scenario: A write during a read
- **WHEN** an analysis is pending and a file changes before the next request
- **THEN** the next caller gets the updated content after validation even if the old analysis finishes last

### Requirement: Workspace journey performance evidence
WHEN maintainers measure launch, Home refresh, switching, document open and return, the benchmark SHALL report cold and warm time to usable content, request counts, Git calls, checkout probes, queue wait, analysis work, cache reuse and rendering time on repeatable fixtures without capturing file content or credentials.

#### Scenario: Unrelated worktrees
- **WHEN** maintainers repeat a switch with the same two registrations and increase unrelated worktrees from zero to 22
- **THEN** each run has zero worktree listings, zero unrelated checkout probes and no increase in workspace requests

#### Scenario: Edited input
- **WHEN** the benchmark changes one document after a warm run
- **THEN** the next read shows the edit and reports its rebuild cost separately from the unchanged journey
