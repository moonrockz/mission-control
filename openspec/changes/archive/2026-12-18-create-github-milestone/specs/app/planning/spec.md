## ADDED Requirements

### Requirement: Review a new GitHub milestone
WHEN a person starts creation from a milestone in Delivery, the system SHALL prefill the editable title, description and target date. The system SHALL let the person clear the description or date. IF the target is a month, THEN the system SHALL require a day or an empty date. The review SHALL show the GitHub login, destination repository on github.com and exact fields to send. The system SHALL NOT send plan text to GitHub during review.

#### Scenario: Work across projects
- **WHEN** a person opens a milestone of a declared subtype from Milestones with no repository selected
- **THEN** the person can enter the owner and repository and review the new milestone without leaving Delivery

#### Scenario: Choose the date to publish
- **WHEN** a milestone has a title, a description and the target month 2027-03
- **THEN** the form shows all three and the person can choose a specific date or clear the month before review

#### Scenario: No publication
- **WHEN** a person cancels the review or only refreshes the plan
- **THEN** the system creates nothing and keeps the plan as it was

### Requirement: Confirm one external write
WHEN a person confirms a current review, the server SHALL create one open GitHub milestone with only the reviewed fields. IF the review has expired, was used, or the source document, permission, destination, login or fields have changed, THEN the server SHALL refuse that confirmation before the write. The system SHALL NOT expose creation as an agent tool or a general GitHub command.

#### Scenario: Repeated confirmation
- **WHEN** two requests confirm the same review
- **THEN** the server submits at most one creation request

#### Scenario: Change accounts
- **WHEN** the active GitHub login changes before confirmation
- **THEN** the system refuses to create the milestone and requires a fresh review

#### Scenario: Source changed
- **WHEN** the document changes between review and confirmation
- **THEN** the system requires a new review and sends no creation request

#### Scenario: Restricted workspace
- **WHEN** the project is a demo or the person cannot edit the source
- **THEN** creation is unavailable and the system gives the reason

### Requirement: Map a created GitHub milestone
WHEN GitHub confirms creation, the system SHALL give the address and offer the existing mapping preview. The system SHALL require separate confirmation to change the document and SHALL preserve the milestone result. IF the response is uncertain, THEN the system SHALL direct the person to check GitHub before another attempt and SHALL NOT retry the write automatically.

#### Scenario: Save the mapping
- **WHEN** GitHub returns number 7 for acme/billing and the person confirms the local preview
- **THEN** the document includes `https://github.com/acme/billing/milestone/7` and the usual refresh counts the work

#### Scenario: Keep the address
- **WHEN** creation succeeds but the local edit fails or is cancelled
- **THEN** the user can use the returned address to map later without creating a second GitHub milestone

#### Scenario: Lost response
- **WHEN** the request times out after submission
- **THEN** the system reports uncertainty, names the repository and leaves the document unchanged
