# Tasks

Epic: moonbase-rig

## 1. Vocabulary and documents

Tracker: moonbase-rig.1

- [x] 1.1 Add `mc:Milestone`, `mc:Roadmap`, `mc:Workstream` and the contribution property to the intrinsic vocabulary and the reserved names. Verify the dictionary reply. Verify a class with the same label with a built-in ancestor, a class without one and a SKOS concept, and that recorded efforts keep their kind (finding 9).
- [x] 1.2 Add a pure package for the planning documents to `pkgs/knowledge` that reads a milestone, a workstream and a roadmap into typed values. Verify it on all four targets with the document of the spec, with each invalid field, with an own confidence word, and with a declared subtype of each type. Use one set of valid and invalid identifiers for the document, the wire and the ledger (finding 10).
- [x] 1.3 Add the profile `planning` with its rules and links. Verify each rule with a document that breaks it and one that does not, and verify that `product` and `planning` have no conflict together. Verify the identifier for an archived milestone, a moved file, a restored file and a merge of two branches (finding 2).
- [x] 1.4 Use the profile in `[kb] use`, in the server and in `mission-control kb validate`. Verify in `tests/cli-acceptance/` that both give the same findings with the profile on and off, also for a `Release Gate`, for a link into a mount and for a duplicate in a mount (finding 6). Verify the report for a pack at the path `planning`, and that `./planning` runs its rules (finding 7).
- [x] 1.5 Add laws in `tests/okf-laws/`: the order of the files does not change a result, and the order of a roadmap is always the order of its document. Verify that they pass on native and wasm.

## 2. Ledger

Tracker: moonbase-rig.2

- [x] 2.1 Add the entity `Milestone` to the ledger types, the stored form, the wire form and the reference text `milestone:<id>`. Verify a round trip for links and outcomes with fixed JSON, and verify that records of v0.18.0 and of declared kinds have the same bytes as before. Verify each row of the table in LED-1 with the released v0.18.0 program and with a build of `125b1c12`, in the private store and in the journal (finding 1).
- [x] 2.2 Allow a milestone only as the target of `contributes-to` and as the subject of an outcome. Verify each refused combination in `tests/workflow-ledger-acceptance/`.
- [x] 2.3 Check the identifier against the active and the archived documents for each new record, with the profile on and off. Verify a spelling mistake, two documents with one identifier, an identifier of an archived milestone, and a document that a user removes after the link (finding 2).
- [x] 2.4 Count the work of a milestone with the walk of an effort. Verify two paths to one pull request, a withdrawn link, a circle and an effort with no registration.
- [x] 2.5 Add the kind `workstream`, and the ancestor `Workstream` for declared kinds. Verify a campaign in a workstream and the kind `Platform Stream`.
- [x] 2.6 Refuse a new `feature-push`. Verify a repeated registration, a link to a feature push of v0.18.0, a link to an effort that no record has, an effort with links and no registration, and a declared subclass of `mc:FeaturePush` (finding 8).
- [x] 2.7 Publish the records of a milestone without the path or the text of its document. Verify the exported bytes and the planning data of a second clone, also for a link that a user published and then withdrew (finding 4). The tracker item for a withdrawal that is published first must be closed before this task.

## 3. Planning data and command

Tracker: moonbase-rig.3

- [x] 3.1 Add the planning query to the contracts and the reader to the server. Verify a milestone on no roadmap, a workstream with no document, a mounted roadmap, a new document with no restart, and a damaged ledger. Verify the private and the shared scope in two clones, with private work and a retraction that is not published (finding 5).
- [x] 3.2 Calculate the result and the overdue mark with a clock that the test controls. Verify the day of the target, a target that is a month, a late result, a retracted outcome and merged work with no outcome.
- [x] 3.3 Add `mission-control planning list` with `--roadmap`, `--type`, `--scope` and `--format jsonl`, and the published schemas. Verify the scenarios of `cli/planning` with the real command, and verify that the records and the server reply agree. Verify that `--type` with a declared type gives only that exact type (finding 3).

## 4. Roadmap view

Tracker: moonbase-rig.4

- [x] 4.1 Make a mockup of the view with the workflow of the UI designer, in the light and the dark theme, and get the decision of the owner before the code. The owner approved it on 2026-12-16, with the links, the agent and the result in the view.
- [x] 4.2 Add the list of work for a milestone, the change of its links in one step and the record of its result to the contracts and the server. Verify each scenario with a controlled ledger, and verify that a refusal records nothing.
- [x] 4.3 Add the action `link-work` to the server. Verify with a scripted provider the context of two turns, an invented reference, an answer with no suggestion, and a write policy.
- [x] 4.4 Add the view `Roadmap` to Products with the list, the detail, the empty state and a ledger that cannot be read. Verify it with browser tests in the three engines, with the keyboard and with the accessibility checks.
- [x] 4.5 Add the panel for links, the form for the result and the suggestions of the agent to the view. Verify link, new campaign, refusal and undo with a browser test.
- [x] 4.6 Open the document of each item and go back to the same milestone. Verify it with a browser test.

## 5. First use and documentation

Tracker: moonbase-rig.5

- [x] 5.1 Add one acceptance workspace with a roadmap, a milestone, a `Release Gate`, a workstream, a campaign and an outcome. Verify that the view data, `planning list`, `kb validate` and the ledger report agree.
- [x] 5.2 Write the guide for planning, and update the guides for the ledger and for products. Verify each command of the guide, and replace each `feature-push` example.
- [ ] 5.3 Write the first roadmap, milestones and workstream of this repository in `kb/mission-control` with the owner. Verify that `kb validate` has no errors and no warnings.
- [x] 5.4 Update decision 0026, the glossary entries and the steps for callers in `proposal.md` from the generated interfaces. Verify the version of the next release.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
