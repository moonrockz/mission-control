# app/people Specification

## Purpose

Find people and groups across projects, record scoped roles and trace responsibility.

## Requirements

### Requirement: Shared directory
WHEN a user opens People from the strip, shortcut 8 or command palette, the UI SHALL offer Directory, Teams, Organization, Roles and Responsibilities with the instance records from Config DB. The UI SHALL keep Account personal and support reviewed directory edits without a project.

#### Scenario: Empty instance
- **WHEN** a user selects People by strip, shortcut or palette with no open project
- **THEN** the user can add an Individual

#### Scenario: Find an owner
- **WHEN** the user creates a team in People and links an Individual and product to it
- **THEN** Teams shows the member and Responsibilities shows the team as owner across projects

#### Scenario: Review context
- **WHEN** the user opens Responsibilities with available review requests
- **THEN** the UI shows visible RACI requests, read-only status and delegated decision history separately from ownership

### Requirement: Scoped leadership
The system SHALL define Director of Engineering, Director of Product, Team Lead and Engineering Lead in intrinsic Knowledge and the workflow role vocabulary. WHEN a user records a leadership role, the system SHALL require an Individual and an existing group, preserve other assignments and grant no permissions, membership, persona or review authority.

#### Scenario: Two roles
- **WHEN** a user adds Team Lead and Engineering Lead for one Individual in the same team and then removes Team Lead
- **THEN** the Engineering Lead assignment remains and the default persona stays the same

#### Scenario: Unreviewed edit
- **WHEN** a caller submits a direct Record with a leadership role or a stale directory snapshot
- **THEN** the server refuses the edit

#### Scenario: Invalid scope
- **WHEN** a user submits a role with a missing group or an Individual as scope
- **THEN** the server refuses the change and retains the directory
