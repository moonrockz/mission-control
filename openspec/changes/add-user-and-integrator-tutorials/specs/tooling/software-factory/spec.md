# Spec Delta

## ADDED Requirements

### Requirement: Guides and tutorials of a change
WHEN a change alters what a user or an integrator sees (a CLI command or its output, a configuration key, the web UI, the extension contract, or the public API of a published module), the guide SHALL tell the contributor to update a guide, a package guide or a tutorial in the same pull request, and the code review checklist SHALL report a change without such an update.

#### Scenario: New option of a command
- **WHEN** a pull request adds an option to `mission-control kb validate`, and changes no page below `docs/guides/` or `docs/tutorials/`
- **THEN** the code review reports a finding with the rule of `SOFTWARE_FACTORY.md` and the page to update

#### Scenario: Change in the campaign flow
- **WHEN** a change of a campaign alters the output of `kb rules test`
- **THEN** the update of the guide or the tutorial is in the integration pull request of its wave, with the code, and not in the release pull request

#### Scenario: Fix that agrees with the guide
- **WHEN** a pull request fixes a command so that it does what a guide already describes
- **THEN** no page needs a change, and the code review reports no finding for this rule

#### Scenario: Change that nobody sees
- **WHEN** a pull request changes only private code of a package, a test or a task script
- **THEN** the rule does not apply
