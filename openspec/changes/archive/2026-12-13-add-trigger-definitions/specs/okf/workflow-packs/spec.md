# Spec Delta

## ADDED Requirements

### Requirement: Trigger declarations in packs
The library SHALL accept an optional `triggers` list with unique IDs, one source, optional conditions, one typed action, an execution policy and an optional cooldown. The library SHALL accept a debounce duration only in a file source. The library SHALL preserve the result of packs without triggers.

#### Scenario: Existing pack
- **WHEN** a pack has stages but no triggers
- **THEN** its effective trigger list is empty and its workflow digest stays the same

#### Scenario: Bad declaration
- **WHEN** a trigger repeats an ID in the same pack, names an unknown action or has a negative duration
- **THEN** the parser reports the line, field and reason and returns no partial pack

#### Scenario: Conflicting debounce settings
- **WHEN** a file rule supplies `on.debounce` and a second `debounce` at trigger level
- **THEN** the parser rejects the trigger-level key and identifies its line

### Requirement: Supported events and actions
The library SHALL match the arguments of each event and action to its kind. The library SHALL support live run events, health and budget changes, pull request check changes, file changes and time, with actions `run_check`, `enlist_agent`, `create_action_item` and `open_issue`.

#### Scenario: Budget review
- **WHEN** a rule selects entry into Off plan and names the delivery manager role
- **THEN** the result includes the transition and the role

#### Scenario: Missing target
- **WHEN** a file rule gives no path pattern or a check action supplies a shell string instead of a check ID
- **THEN** the library rejects the rule

### Requirement: Effective trigger permissions
WHEN the library resolves a workflow, the library SHALL report each trigger with its layer, file and revision and report each refused override with its reason. The library SHALL prevent a workspace from expanding authority or replacing a protected trigger.

#### Scenario: Local override
- **WHEN** a workspace replaces a protected review with issue creation
- **THEN** the protected review stays effective and the override has a refusal reason

#### Scenario: Local rule
- **WHEN** a workspace adds a rule for an external folder
- **THEN** the definition gives no permission to observe that folder

### Requirement: Trigger revision identity
WHEN an effective trigger changes, the library SHALL change its revision independently of the stage and step digest. The library SHALL ignore comments and mapping order for revision identity.

#### Scenario: Edit a filter
- **WHEN** the file pattern alone changes
- **THEN** the trigger revision changes and the structural workflow digest stays the same

#### Scenario: Edit a stage
- **WHEN** a required stage entry changes
- **THEN** the existing workflow digest check still detects the change
