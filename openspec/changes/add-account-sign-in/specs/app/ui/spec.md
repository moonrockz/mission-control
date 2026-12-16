# Spec Delta

## MODIFIED Requirements

### Requirement: Stop from the UI

WHERE a personal operator has stop authority, the UI SHALL have a control that stops Mission Control and asks for confirmation. WHEN the operator confirms, each view SHALL say that Mission Control stopped and SHALL NOT try to connect. WHERE a client uses shared access, the UI SHALL offer sign-out and omit the stop control.

#### Scenario: Stop in a browser
- **WHEN** an authorized personal operator selects `Stop Mission Control` in the browser and confirms
- **THEN** the server ends, and the page says that Mission Control stopped

#### Scenario: User does not confirm
- **WHEN** an authorized personal operator selects `Stop Mission Control` and then cancels
- **THEN** the server continues

#### Scenario: Leave a shared instance

- **WHEN** an administrator signs out from the shared UI
- **THEN** the server continues and other users remain connected
