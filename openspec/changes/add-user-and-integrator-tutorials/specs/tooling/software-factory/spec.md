# Spec Delta

## ADDED Requirements

### Requirement: One rule for the documentation of a change
The user-documentation item of section 7 of the code review checklist (`.agents/skills/code-review/SKILL.md`), with the `user-docs` skill (`.agents/skills/user-docs/SKILL.md`), SHALL be the one rule for the documentation of a change that a user or an integrator sees. The checklist item SHALL count a guide (`docs/guides/`), a tutorial (`docs/tutorials/`) or a package guide (the `README.md` or `README.mbt.md` of a module or a package) as a user-documentation update.

#### Scenario: New option of a command
- **WHEN** a pull request adds an option to `mission-control kb validate`, and changes no guide, no tutorial and no package guide, and has no explicit note
- **THEN** the code review reports a finding with the user-documentation item of the checklist and the page to update

#### Scenario: Change that nobody sees
- **WHEN** a pull request changes only private code of a package, a test or a task script
- **THEN** the checklist item does not apply

### Requirement: Change that an integrator sees
WHEN a change alters the public API of a package, the extension contract or a guest kit of `kits/`, the user-documentation item of the code review checklist SHALL apply to it as to a change of visible UI or of a CLI command.

#### Scenario: Change only to the extension contract
- **WHEN** a pull request changes only the extension contract, and changes no guide, no tutorial and no package guide, and has no explicit note
- **THEN** the code review reports a finding with the user-documentation item of the checklist

### Requirement: Documentation of a change in the campaign flow
WHEN a change uses the campaign flow, the user-documentation item of the code review checklist SHALL let its update land in the integration pull request of its wave and not in the release pull request, and SHALL tell a reviewer of a working branch to report a missing update as a finding that closes before that integration pull request opens, with an update on the working branch or on the integration branch.

#### Scenario: Review of a working branch in the campaign flow
- **WHEN** a reviewer reads the diff of a working branch whose change alters the output of `kb rules test`, and the diff has no update of a guide or a tutorial
- **THEN** the reviewer reports a finding that closes before the integration pull request of the wave opens, and the update does not wait for the release pull request

### Requirement: Page that already describes a change
The explicit note of the user-documentation item of the code review checklist SHALL be able to name the page and the section that already describe the new behavior, in place of an update. The checklist item SHALL keep the finding open for a note that says a page describes the behavior and names no page and no section.

#### Scenario: Fix that agrees with the guide
- **WHEN** a pull request fixes a command so that it does what a guide already describes, and its explicit note names that page and its section
- **THEN** no page needs a change, and the code review reports no finding for this item

#### Scenario: Claim without a page
- **WHEN** the author states that a page already describes the new behavior, and the note names no page and no section
- **THEN** the code review reports a finding for this item
