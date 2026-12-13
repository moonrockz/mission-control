## ADDED Requirements

### Requirement: Inspect the effective selection
The UI SHALL show effective targets and exclusions in Rule and their origins, accepted changes and refusals in Layers. The server SHALL count and list only eligible findings.

#### Scenario: Shared exclusion
- **WHEN** the project excludes a generated tree for all rules
- **THEN** Rule shows the exclusion and Layers identifies the project file

### Requirement: Open a finding
WHEN a user activates a finding by pointer, Enter or Space, the UI SHALL resolve its typed subject and line as Problems does, including when destination lists are cold. The UI SHALL show subjects without a destination as text.

#### Scenario: Cold reader
- **WHEN** a user presses Enter on a specification finding at line 14 before opening Problems
- **THEN** Review opens in Source mode at line 14 after the text loads

#### Scenario: Stray file
- **WHEN** a user clicks a stray file finding with no specific destination
- **THEN** the read-only workspace source reader opens that file

#### Scenario: Stray file with a known reader
- **WHEN** a user opens a stray finding for a current specification from Findings or Problems
- **THEN** Review opens the specification in both cases
