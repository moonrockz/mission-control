## ADDED Requirements

### Requirement: Shared feedback operations

The application SHALL use the same durable records and access decisions for the CLI, web and agent feedback paths.

#### Scenario: An agent contributes a report

- **WHEN** an agent contributes a report
- **THEN** an authorized human can inspect it in the workbench. Agent contribution grants no human decision, trial, promotion or merge authority.
