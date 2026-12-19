# okf/planning Specification

## Purpose

Defines the documents that say what a team aims for: a milestone is a target, a workstream is a line of work with no planned end, and a roadmap puts milestones in order.

This is a milestone in the bundle of a team:

```markdown
---
type: Milestone
title: Outside work is traceable to delivery
id: traceable-intake
owner: Intake team
target: 2027-01-31
workstream: /workstreams/work-intake.md
products: [/mission-control/product.md]
---

## Conditions

- A person can follow a GitHub issue from the report to the release.
- The release notes name each issue that the release closes.
```

## Requirements

### Requirement: Types of planning documents
WHEN Mission Control reads a document with the type `Milestone`, `Roadmap` or `Workstream`, the system SHALL give it the meaning of that type without regard to case. WHEN the type is a declared subclass of one of them, the system SHALL use the meaning of the nearest built-in ancestor and SHALL keep the exact type.

#### Scenario: Declared kind of milestone
- **WHEN** a workspace declares `Release Gate` as a subclass of `Milestone` and a roadmap lists a document of that type
- **THEN** the entry is valid, and each view shows the type `Release Gate`

#### Scenario: Declared kind of workstream
- **WHEN** a workspace declares `Platform Stream` as a subclass of `Workstream` and a milestone names a document of that type in `workstream`
- **THEN** the link is valid, and the milestone belongs to that workstream

### Requirement: Opt-in planning rules
WHERE a workspace uses the profile `planning`, the system SHALL check its active planning documents. WHILE the profile is not in use, the system SHALL show planning documents and report no planning finding.

#### Scenario: Profile is off
- **WHEN** a workspace does not use the profile `planning` and has a milestone without an owner
- **THEN** the milestone shows in the planning view, and validation reports no finding for the owner

#### Scenario: Both profiles
- **WHEN** a workspace uses the profiles `product` and `planning`
- **THEN** validation reports no profile conflict, and the rules of both profiles apply

#### Scenario: Same answer in the command and the server
- **WHEN** a user runs `mission-control kb validate` for a workspace that the server shows
- **THEN** both report the same planning findings

#### Scenario: Command for one bundle
- **WHEN** a user runs `mission-control kb validate` for one bundle, and a milestone in it names a workstream in a mounted bundle of the workspace
- **THEN** the command finds the workstream, as the server does, and reports findings only for the selected bundle

### Requirement: Name of the planning profile
WHEN `[kb] use` has the name `planning`, the system SHALL use the built-in profile. IF a rule pack or a policy file is at the path `planning`, THEN the system SHALL report that the name selects the profile and that `./planning` selects the file.

#### Scenario: Pack with the same name
- **WHEN** a workspace has `use = ["planning"]` and a rule pack at that path from an earlier version
- **THEN** the report tells the user to write `./planning`, and with that text the rules of the pack run as before

### Requirement: Content of a milestone
WHERE the profile `planning` is in use, the system SHALL report `milestone-missing-owner` for a milestone with no `owner`, and `milestone-missing-conditions` for a milestone with no list item in a section `Conditions`. IF `target` is not a date `YYYY-MM-DD` or a month `YYYY-MM`, THEN the system SHALL report `milestone-invalid-target`. Each rule SHALL have the severity warning.

#### Scenario: Complete milestone
- **WHEN** a milestone has an owner, one condition and no target date
- **THEN** the planning rules report no finding for it

#### Scenario: Text in place of a date
- **WHEN** a milestone has `target: end of Q1`
- **THEN** the system reports `milestone-invalid-target` at the line of `target`, and shows the milestone with no target date

#### Scenario: Declared type cannot drop a rule
- **WHEN** a document of the declared type `Release Gate` has no conditions
- **THEN** the system reports `milestone-missing-conditions` for it

### Requirement: Identifier of a planning document
The identifier of a milestone or of a workstream SHALL be the text of `id`, with 1 to 64 ASCII letters, digits, `-` or `_`, and a letter or a digit first. WHERE the profile `planning` is in use, the system SHALL report `planning-invalid-id` when the text does not obey this rule or is not present.

#### Scenario: File is moved
- **WHEN** a user moves a milestone to a different folder and keeps its `id`
- **THEN** its links in the ledger still count

#### Scenario: Wrong first character
- **WHEN** a milestone has the id `_beta`
- **THEN** the system reports `planning-invalid-id`, and the ledger refuses the same text

### Requirement: Permanent identifier
An identifier SHALL name one milestone or one workstream of a project for all time. WHERE the profile `planning` is in use, the system SHALL report `planning-duplicate-id` with each file when two milestones or two workstreams that the workspace can read have the same identifier, also when one of them is archived.

#### Scenario: Same identifier in a mount
- **WHEN** a milestone in the workspace and a milestone in a mounted bundle have the id `beta`
- **THEN** the system reports `planning-duplicate-id` with both files, and does not count work for one of them by a guess

#### Scenario: Identifier of an archived milestone
- **WHEN** a user archives the milestone `beta` after it was reached and writes a different milestone with the id `beta`
- **THEN** the system reports `planning-duplicate-id`, and the new milestone does not show as reached

#### Scenario: Merge of two branches
- **WHEN** two branches each add a milestone with the id `beta` and a user merges them
- **THEN** the system reports `planning-duplicate-id` with both files

#### Scenario: Document is restored
- **WHEN** a user removes the document of `beta` and later adds a document with the id `beta`
- **THEN** the system treats it as the same milestone, with its earlier links and results

#### Scenario: Different types
- **WHEN** a milestone and a workstream have the id `intake`
- **THEN** the system reports no finding, because the two identifiers are of different types

### Requirement: Links of a milestone
WHEN a milestone names a document in `workstream` or in `products`, the system SHALL resolve the path as it does for products, and SHALL also accept the name of a bundle or of a bundle in a mount before the path. WHEN a run has both bundles, the system SHALL add the link to the graph. IF the target is missing, archived or of a different type, THEN the profile `planning` SHALL report `planning-invalid-link`.

#### Scenario: Shared workstream
- **WHEN** a milestone names `shared:streams:/intake.md`, a workstream in the bundle `streams` of the mount `shared`
- **THEN** the link is valid, and the planning view shows the milestone and the workstream with the link to each other

#### Scenario: Wrong type
- **WHEN** the field `workstream` of a milestone names a product
- **THEN** the system reports `planning-invalid-link` with the target

### Requirement: Entries of a roadmap
The system SHALL read the field `milestones` of a roadmap as an ordered list in which each entry has a `milestone` path and an optional `confidence`. The system SHALL recognize the confidence values `high`, `medium` and `low`, and SHALL keep and show each other value.

#### Scenario: Order comes from the document
- **WHEN** a roadmap lists a milestone with the target March before a milestone with the target January
- **THEN** each view keeps the order of the roadmap

#### Scenario: Own word for the confidence
- **WHEN** an entry has `confidence: committed`
- **THEN** each view shows `committed`, and validation reports no finding

#### Scenario: Short entry
- **WHEN** an entry of the list is only a path
- **THEN** the entry is valid and has no confidence

#### Scenario: Milestone on two roadmaps
- **WHEN** a product roadmap and an organization roadmap list one milestone
- **THEN** both show the same milestone with the same work, and each shows its own confidence

### Requirement: Invalid entries of a roadmap
WHERE the profile `planning` is in use, the system SHALL report `roadmap-invalid-milestone` for an entry whose target is missing, archived or not a milestone, and for a milestone that the roadmap lists more than one time.

#### Scenario: Entry names an effort
- **WHEN** a roadmap lists a workstream as an entry
- **THEN** the system reports `roadmap-invalid-milestone` with the target, and the other entries stay in order

### Requirement: Planning documents state the plan only
The system SHALL NOT read the progress or the result of a milestone from its document. WHEN a planning document has a field that the system does not know, the system SHALL keep the field.

#### Scenario: Progress in the document
- **WHEN** a milestone has the field `progress: 80%`
- **THEN** the planning view shows the work from the ledger, and the field stays in the file

### Requirement: Counterparts of a milestone
WHERE a milestone has the field `maps_to`, the system SHALL read it as a list of addresses in which each one names a counterpart: the equivalent of the milestone on an outside platform. The system SHALL accept one address with no list, SHALL use two addresses of one counterpart as one, and SHALL keep an address of a platform that it does not know.

#### Scenario: One address
- **WHEN** a milestone has `maps_to: https://github.com/acme/billing/milestone/7`
- **THEN** the milestone has one counterpart

#### Scenario: Two repositories
- **WHEN** a milestone lists the addresses of one GitHub milestone in each of two repositories
- **THEN** the milestone has two counterparts, in the order of the document

#### Scenario: Two forms of one address
- **WHEN** a milestone lists `https://github.com/Acme/Billing/milestone/7` and `https://github.com/acme/billing/milestone/7/`
- **THEN** each view and command shows one counterpart

#### Scenario: Profile knows the field
- **WHEN** a workspace uses the profile `planning` and a milestone has a correct address in `maps_to`
- **THEN** validation reports no finding for the field

#### Scenario: Platform without a reader
- **WHEN** a milestone has an address of a platform that Mission Control cannot read
- **THEN** the address stays in the document and shows as a counterpart that Mission Control cannot read, and validation reports no finding for it

#### Scenario: Declared kind of milestone
- **WHEN** a workspace declares `Release Gate` as a subclass of `Milestone` and a document of that type has `maps_to`
- **THEN** the document has the counterparts, and the rule for an address applies to it

### Requirement: A mapping is optional
The system SHALL treat a milestone with no counterpart as complete. The planning rules SHALL report no finding because a milestone has no counterpart.

#### Scenario: Milestone with no outside platform
- **WHEN** a milestone has an owner and one condition, and has no field `maps_to`
- **THEN** the planning rules report no finding for it

#### Scenario: Empty field
- **WHEN** a milestone has `maps_to: []` or the field with no value
- **THEN** the milestone has no counterpart, and the planning rules report no finding

### Requirement: Form of an address
WHERE the profile `planning` is in use, the system SHALL report `milestone-invalid-mapping`, with the severity warning, for each entry of `maps_to` that is not an `https` address with a host and a path and with no user name or password.

#### Scenario: Title in place of an address
- **WHEN** a milestone has `maps_to: Sprint 12`
- **THEN** the system reports `milestone-invalid-mapping` at the line of `maps_to`, and the milestone has no counterpart

#### Scenario: Correct and wrong entry
- **WHEN** a list has one correct address and one text that is not an address
- **THEN** the system reports the text, and the milestone has the counterpart of the correct address
