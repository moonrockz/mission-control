## REMOVED Requirements

### Requirement: Delivery Review Finding, Compare source, and Scoring rules views
**Reason**: The requirement and its scenarios have the old names of the screen and its tabs in their titles.
**Migration**: `Delivery checks in Review` and `Delivery checks of the open change` below have the behaviors of this requirement with the new names. The digests and the factors of the analyzer stay, in a different order.

## ADDED Requirements

### Requirement: Delivery checks in Review
WHILE Review shows **Delivery checks**, the UI SHALL load `read_workspace_decision` guarded by a per-workspace epoch and SHALL show the tabs `Results`, `Repeated code` and `Compare source` in this order. The UI SHALL mark each dimension without an assessment, SHALL keep `Results` complete without a `[dry]` section, and SHALL let a user operate the tabs with the keyboard.

#### Scenario: A change on hold with repeated code
- **WHEN** a user opens `Results` for a change with a missing approval in a workspace with a configured DRY snapshot
- **THEN** `Results` shows `Hold`, then each required check with the missing approval and its reason first, then the advice about repeated code, and then the policy and input digests of the decision replay
- **AND** `Results` shows the DRY score by dimension, and no advice changes `Hold` or `Allow`

#### Scenario: From the finding to the source
- **WHEN** the snapshot has non-ASCII comments and CRLF line ends, its files changed on disk after the assessment, and a user selects `Repeated code` and then `Compare source`
- **THEN** `Repeated code` shows the paths of the two sites, the confidence bars (`80` / `92`) and the points of each factor of the analyzer, and `Compare source` shows the exact excerpts of the snapshot

#### Scenario: Workspace without a DRY snapshot
- **WHEN** the configuration has no `[dry]` section
- **THEN** `Results` shows the required checks and `Allow` or `Hold`, and `Repeated code` tells how to configure the snapshot and shows no score

#### Scenario: Keyboard roving focus and narrow viewport without overflow
- **WHEN** a user moves across the three tabs with the Left and Right arrow keys at a viewport width of 390 px or 320 px
- **THEN** the focus and the selection move together, and no panel is wider than the viewport

#### Scenario: Words of the screen
- **WHEN** a user opens the landing page of Review and then **Delivery checks**
- **THEN** the entry and the screen say `Can this change be delivered, and does it repeat existing code?`, and the first use of `DRY` in each tab has its words, `do not repeat yourself`

### Requirement: Delivery checks of the open change
WHEN a user opens **Delivery checks** from the landing page or from the header of a document, the UI SHALL select the tab `Results`. WHEN that document belongs to an active change, the UI SHALL select that change. WHEN a user opens the screen from a work item in Today, the UI SHALL select the tab of the chosen action.

#### Scenario: Two changes with different results
- **WHEN** the change `add-status` is on hold, the change `add-search` is allowed and was selected last, and a user opens **Delivery checks** from a document of `add-status`
- **THEN** the screen shows `add-status` with `Hold`

#### Scenario: Return after a different tab
- **WHEN** a user left **Delivery checks** at the tab `Compare source` and opens it again from the landing page of the same or a different workspace
- **THEN** the tab `Results` is selected

#### Scenario: Actions of a work item in Today
- **WHEN** a user selects `Find reusable code`, `Compare source` or `Explain the score` for a work item in Today
- **THEN** **Delivery checks** opens with the tab `Repeated code`, `Compare source` or `Results`
