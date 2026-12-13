## ADDED Requirements

### Requirement: Rule scope in validation
WHEN a user runs `kb validate`, the command SHALL intersect the requested targets with each rule's effective selection and use the same workspace-relative paths as the server for the same project.

#### Scenario: Explicit selection
- **WHEN** a user selects two files and the rule excludes one
- **THEN** the excluded file gives no finding for that rule and other rules can check it
