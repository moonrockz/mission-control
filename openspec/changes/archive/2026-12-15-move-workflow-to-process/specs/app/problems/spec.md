## MODIFIED Requirements

### Requirement: Open the view of a problem without a document
WHEN a user activates a rule plan or policy problem, the UI SHALL select its policy and available rule in Rules. WHEN a configuration scope resolves, the UI SHALL open its editor at the reported line if present. WHEN a user activates a workflow problem, the UI SHALL open Workflow in Process and keep the selected problem in the open drawer. WHEN a document has no specific destination, the UI SHALL open workspace source. The UI SHALL show remaining problems as text without a control.

#### Scenario: Rule plan problem
- **WHEN** a user activates the rule plan problem of `mission-control.toml` in the running example
- **THEN** the Knowledge perspective shows the `Rules` view with the policy root entry selected

#### Scenario: Policy file problem with a rule source
- **WHEN** a user activates a `PolicyFile` problem whose source is `Rule("rule-pack-invalid")`
- **THEN** the Knowledge perspective shows the `Rules` view with that policy and rule selected

#### Scenario: Clicking a rule source pill on a document finding
- **WHEN** a user clicks the rule name pill on a document finding row in a live workspace
- **THEN** the click does not open the document, the Knowledge perspective shows the `Rules` view with that rule selected (switching to the owning bundle scope when the rule comes from a bundle layer), and the `Problems` tree keeps one tab stop

#### Scenario: Configuration problem
- **WHEN** the list has a problem with the source `Configuration` for a workspace configuration file matching the active `Project` editor target and a user activates it
- **THEN** the main canvas opens the `Project` scope in the configuration code editor

#### Scenario: User configuration problem opens user scope editor
- **WHEN** a user activates a problem with source `Configuration` and subject `Other("User configuration")`
- **THEN** the main canvas opens the `User` scope in the configuration code editor

#### Scenario: Configuration problem with a line positions the editor
- **WHEN** a user activates a problem routed to a configuration editor scope that carries a line number
- **THEN** the configuration code editor positions its cursor and viewport on that line once the file loads

#### Scenario: Return to Knowledge after inspecting a workflow problem
- **WHEN** a user activates a workflow problem from Knowledge and then selects Back in Process
- **THEN** the UI returns to the same Knowledge view with the Problems drawer open and the same row selected
