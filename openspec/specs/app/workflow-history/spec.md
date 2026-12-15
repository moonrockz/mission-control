# app/workflow-history Specification

## Purpose

Read current and archived workflow reports from a disposable local index. Preserve traceability between discovery, decisions, delivery and outcomes when the active view no longer needs the full history.

## Requirements

### Requirement: Traceable reports
WHEN a user queries a project, the reporting service SHALL provide handoff, progress, outcome and historical views with revision links, source coverage, blockers, unresolved decisions and distinct work and artifact counts.

#### Scenario: Ready backlog
- **WHEN** revision 3 is in delivery and ready revision 4 has no delivery link
- **THEN** the backlog identifies revision 4 and the delivery report identifies revision 3

#### Scenario: Overlapping effort
- **WHEN** two campaigns link to one pull request in a feature push
- **THEN** the feature push counts one distinct pull request and shows both paths

#### Scenario: Missing evidence
- **WHEN** a release has no recorded assessment of its goal
- **THEN** the report shows the outcome as unknown despite the release

### Requirement: Rebuildable local index
WHEN the service refreshes the local SQLite index, the service SHALL commit rows with their source progress, isolate private and published views and rebuild incompatible projections from verified sources.

#### Scenario: Lost cache
- **WHEN** a user removes the index after archiving an effort
- **THEN** a fresh rebuild produces equivalent supported summaries, relationships, totals and coverage

#### Scenario: Partial refresh
- **WHEN** a refresh stops before local commit
- **THEN** readers see the previous complete report with its original progress

#### Scenario: Same version with changed lineage
- **WHEN** synchronization detects a different prefix for an indexed stream
- **THEN** the service marks affected reports stale until verified rebuild or conflict resolution

### Requirement: Independent retention
WHEN a user evaluates retention, the ledger SHALL distinguish active, completed, archived and locally compacted records and require explicit policy eligibility for each scope and class of detail.

#### Scenario: Delivery complete
- **WHEN** a pull request merges while a campaign has an open child and a linked intent remains in refinement
- **THEN** neither the campaign nor the intent is archived by the merge

#### Scenario: Unresolved hold
- **WHEN** a completed effort has unpublished events, an unresolved conflict, an open obligation or a retention hold
- **THEN** the preview names each applicable reason and changes no data

#### Scenario: No policy
- **WHEN** a completed effort has no retention rule
- **THEN** all detail stays available

### Requirement: Verified archive
WHEN a user archives eligible work, the ledger SHALL retain a versioned summary with identity, dispositions, decisions, rationale, revision links, retained evidence, outcomes, metrics, source coverage and digests and verify supported reports before local compaction.

#### Scenario: No delivery
- **WHEN** a team archives a withdrawn idea
- **THEN** the summary keeps its rationale and source references and shows no delivery

#### Scenario: Late observation
- **WHEN** a correction arrives after an archive is sealed
- **THEN** the historical summary remains immutable and the current report includes the correction once

#### Scenario: Missing detail
- **WHEN** an offline user requests an individual attempt after local compaction
- **THEN** the service returns the summary and explicit detail unavailability and can restore the attempt from a verified source later

### Requirement: Retention limits
WHEN a user applies an archive policy, the service SHALL limit removal to recoverable local detail and leave authoritative events, Git history, live run audit records and required factory evidence intact.

#### Scenario: Unrecoverable input
- **WHEN** a retained source cannot be verified or metrics differ after a trial rebuild
- **THEN** the operation reports the reason and preserves local detail

#### Scenario: Scope of savings
- **WHEN** a user requests the result of local compaction
- **THEN** the service identifies local detail removed and makes no claim of remote storage reclaimed
