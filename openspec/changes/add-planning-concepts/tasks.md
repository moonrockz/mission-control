# Tasks

Create the tracker items after the owner approves the proposal, and add the ID to each group.

## 1. Vocabulary and documents

- [ ] 1.1 Add `mc:Milestone`, `mc:Roadmap`, `mc:Workstream` and the contribution property to the intrinsic vocabulary and the reserved names. Verify the dictionary reply, and verify that a workspace class with the same label gives one report and that its recorded efforts keep their kind.
- [ ] 1.2 Add a pure package for the planning documents to `pkgs/knowledge` that reads a milestone, a workstream and a roadmap into typed values. Verify it on all four targets with the document of the spec, with each invalid field, with an own confidence word, and with a declared subtype of each type.
- [ ] 1.3 Add the profile `planning` with its rules and links. Verify each rule with a document that breaks it and one that does not, and verify that `product` and `planning` have no conflict together.
- [ ] 1.4 Use the profile in `[kb] use`, in the server and in `mission-control kb validate`. Verify in `tests/cli-acceptance/` that both give the same findings with the profile on and off, also for a `Release Gate`.
- [ ] 1.5 Add laws in `tests/okf-laws/`: the order of the files does not change a result, and the order of a roadmap is always the order of its document. Verify that they pass on native and wasm.

## 2. Ledger

- [ ] 2.1 Add the entity `Milestone` to the ledger types, the stored form, the wire form and the reference text `milestone:<id>`. Verify a round trip for links and outcomes with fixed JSON, and verify that records of v0.18.0 and of declared kinds have the same bytes as before.
- [ ] 2.2 Allow a milestone only as the target of `contributes-to` and as the subject of an outcome. Verify each refused combination in `tests/workflow-ledger-acceptance/`.
- [ ] 2.3 Check the identifier against the active documents for each new record. Verify a spelling mistake, two documents with one identifier, and a document that a user removes after the link.
- [ ] 2.4 Count the work of a milestone with the walk of an effort. Verify two paths to one pull request, a withdrawn link, a circle and an effort with no registration.
- [ ] 2.5 Add the kind `workstream`, and the ancestor `Workstream` for declared kinds. Verify a campaign in a workstream and the kind `Platform Stream`.
- [ ] 2.6 Refuse a new `feature-push`. Verify a repeated registration, a link to a feature push of v0.18.0 and a declared subclass of `mc:FeaturePush`.
- [ ] 2.7 Publish the records of a milestone without the path or the text of its document. Verify the exported bytes and the planning data of a second clone.

## 3. Planning data and command

- [ ] 3.1 Add the planning query to the contracts and the reader to the server. Verify a milestone on no roadmap, a workstream with no document, a mounted roadmap, a new document with no restart, and a damaged ledger.
- [ ] 3.2 Calculate the result and the overdue mark with a clock that the test controls. Verify the day of the target, a late result, a retracted outcome and merged work with no outcome.
- [ ] 3.3 Add `mission-control planning list` with `--roadmap`, `--type` and `--format jsonl`, and the published schemas. Verify the scenarios of `cli/planning` with the real command, and verify that the records and the server reply agree.

## 4. Roadmap view

- [ ] 4.1 Make a mockup of the view with the workflow of the UI designer, in the light and the dark theme, and get the decision of the owner before the code.
- [ ] 4.2 Add the view `Roadmap` to Products with the list, the detail and the empty state. Verify it with browser tests in the three engines, with the keyboard and with the accessibility checks.
- [ ] 4.3 Open the document of each item and go back to the same milestone. Verify it with a browser test.

## 5. First use and documentation

- [ ] 5.1 Add one acceptance workspace with a roadmap, a milestone, a `Release Gate`, a workstream, a campaign and an outcome. Verify that the view data, `planning list`, `kb validate` and the ledger report agree.
- [ ] 5.2 Write the guide for planning, and update the guides for the ledger and for products. Verify each command of the guide, and replace each `feature-push` example.
- [ ] 5.3 Write the first roadmap, milestones and workstream of this repository in `kb/mission-control` with the owner. Verify that `kb validate` has no errors and no warnings.
- [ ] 5.4 Update decision 0026, the glossary entries and the steps for callers in `proposal.md` from the generated interfaces. Verify the version of the next release.

## Workflow follow-up

- Follow AGENTS.md for review, archive, tracker closure and release approval.
