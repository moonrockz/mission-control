# Spec Delta

## ADDED Requirements

### Requirement: Comment on a reviewed HTML page
WHEN the server accepts a preview comment, the server SHALL persist the item, referring document, page identity, revision, page digest, identities and digests of the displayed local dependencies and any Source anchor with the thread. WHEN the server reads the thread, the server SHALL return that context and distinguish it from a later rendering. The server SHALL keep existing comments without this context readable.

#### Scenario: Changed style sheet after restart
- **WHEN** a reviewer comments on a Source range, the server restarts and only the local style sheet changes
- **THEN** the thread retains the earlier revision, referring document, dependencies and range in history and does not appear as a comment on the new rendering

#### Scenario: Ordinary comment from an earlier release
- **WHEN** the server reads a document comment that has no preview context
- **THEN** the thread keeps its document target and has no inferred preview revision

### Requirement: Stale preview submission
WHEN a reviewer submits a preview comment, the server SHALL verify the selected page and its local dependencies against the authorized snapshot for that comment before writing. IF any reference is stale, unavailable or no longer permitted, THEN the server SHALL refuse the write with a reason and leave both the comment and resource logs unchanged.

#### Scenario: Unchanged quotation with a new style sheet
- **WHEN** only the style sheet changes in a live workspace before the reviewer sends a comment and the selected HTML text still matches
- **THEN** the server refuses the stale submission, writes nothing and the UI keeps the draft for the earlier revision
