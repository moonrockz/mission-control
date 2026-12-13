# Spec Delta

## ADDED Requirements

### Requirement: Request suggestions in Products Studio
WHILE creating or editing a product, suite or component, the UI SHALL offer Assist form for supported blanks and individually requested replacements, show what will be shared and start a read-only turn only on explicit submission.

#### Scenario: Incomplete create
- **WHEN** the user opens a draft with a blank title, a default lifecycle and a prefilled owner
- **THEN** no assist session or evidence collection begins on open
- **AND** the user can request a title before Save is enabled while the lifecycle and owner stay protected by default

#### Scenario: Intentional replacement
- **WHEN** the user requests a replacement for one existing scalar custom attribute
- **THEN** only that named value becomes eligible among the populated attributes and complex attributes stay protected

### Requirement: Review and accept individual fields
WHEN verified suggestions arrive for the current draft, the UI SHALL present current and proposed values, supporting sources, omissions and findings inline, support keyboard selection and dismissal, and merge only selected values into the unsaved draft after a successful preview of that selection.

#### Scenario: Review a subset
- **WHEN** the user selects the description, dismisses a proposed owner and confirms
- **THEN** only the description changes after a current successful preview, the owner and other edits remain intact and the user still has to choose Save to persist the draft

#### Scenario: A create title controls automatic placement
- **WHEN** a proposed title changes an automatically derived bundle, bootstrap choice or document path
- **THEN** Studio shows the resulting destination and requires confirmation of the change, preserving every explicit placement choice
- **AND** excluding the title previews the original destination and cannot apply a placement change

#### Scenario: A subset is invalid
- **WHEN** the full candidate passes but the selected subset fails validation or preview is unavailable
- **THEN** no value changes and the UI explains how to revise the selection or retry

#### Scenario: No usable suggestions
- **WHEN** the turn returns no suggestions, needs input, fails or is cancelled
- **THEN** the UI announces the outcome, preserves the draft and provides a way to start again

### Requirement: Protect live edits from late responses
WHEN the workspace, open form, draft revision, binding, selection or pending request changes, the UI SHALL prevent obsolete turns and previews from changing the draft or replacing a newer review.

#### Scenario: Typing while waiting
- **WHEN** the user writes an owner after submission or edits a field while confirming a selection
- **THEN** the delayed reply cannot overwrite any value and a fresh request can use the new draft

#### Scenario: Return to a similar form
- **WHEN** the user switches workspace and returns or closes and reopens the same product
- **THEN** the old result is ineligible even if the visible values match
