# Tasks

## 1. Documents and terms

- [x] 1.1 Add `Counterpart` and `GitHub milestone` to the project dictionary, the second with `skos:closeMatch` to Milestone, and correct the scope note of Milestone. Verify `dictionary show` for each term and the canonical form.
- [x] 1.2 Read `maps_to` in `pkgs/knowledge/planning` into typed addresses. Verify one text, a list, an equal address two times, an empty field, an unknown platform and a `Release Gate` on the four targets.
- [x] 1.3 Add `maps_to` to the vocabulary of the profile and add the rule `milestone-invalid-mapping`. Verify that a correct address gives no finding, also not `frontmatter-unknown-key` (finding 6). Verify each form that the rule refuses, and verify that a milestone with no mapping has no finding in `kb validate` and in the server.
- [x] 1.4 Add the pure edit of `maps_to`. Verify with laws in `tests/okf-laws/` that each other byte stays the same for LF, CRLF, a BOM, a block list and comments, and that a second edit with the same list changes nothing.

## 2. Platforms

- [x] 2.1 Add the trait `CounterpartSource` and its neutral types to the server core. Verify the standard form of each address on the four targets, with capital letters, a `/` at the end and a query (finding 7).
- [x] 2.2 Add the GitHub reader with the fixed query, the pages and the limits. Verify with recorded answers: one page, three pages, more than 1,000 items, no such milestone, no such repository, a new name of the repository, exit code 1 with a reason in the output (finding 9), no login, no `gh`, and an answer that is not complete.
- [x] 2.3 Admit only the exact arguments of the reader in `tool_refusal`, with the limit of 30 seconds. Verify that a changed query, a mutation, an added option, a wrong owner, `-F` for a text, a value that starts with `@` and a wrong cursor are refused (finding 8).
- [x] 2.4 Verify the reader one time with the real `gh` command, read only, on a public repository, and record the result in the pull request.

## 3. Counts and refresh

- [x] 3.1 Let the walk of the ledger start also from the items of a counterpart. Verify an issue that is tracked and mapped, one tracked in a second workspace, a pull request of a campaign, work for a mapped issue, two counterparts with one item, and a circle. Add a law: the order of the items does not change the counts.
- [x] 3.2 Add the counterparts to the planning data and the command `refresh_counterparts` with the store in memory. Verify each state of the diagram in SRV-2, a refresh during a read, the calls to `gh` of parallel refreshes, 60 counterparts in two refreshes (finding 4), the end after 45 seconds (finding 1), the example project, and a damaged ledger.
- [x] 3.3 Verify that a plan with no mapping starts no `gh` process and that its JSON has the same bytes as before.
- [x] 3.4 Verify that a closed counterpart with only closed issues does not reach a milestone.
- [x] 3.5 Add the acceptance test with a second platform (SRC-1), from the list of choices to the counts (finding 5), and one with a `Release Gate`.

## 4. Change of a mapping

- [x] 4.1 Add the commands for the choices, the preview and the save to the contracts and the server. Verify a save, a document that changed after the preview, a mount, a symbolic link, a workspace without the permission to write, an address that nobody could check, a closed counterpart in the list (finding 11), and the removal of the last address.
- [x] 4.2 Verify that the tool lists for agents do not have the new commands.

## 5. Commands

- [x] 5.1 Show the counterparts in `planning list` in the text and in the JSONL record `0.1.1` with its schema. Verify the scenarios of `cli/planning`, an earlier server (finding 3), a slow platform with exit code 0 (finding 1), the description of the counts (finding 10), and that an older record still obeys the schema.
- [x] 5.2 Add `planning map`, `planning unmap` and `planning counterparts`. Verify with the real command the preview, the write with its fingerprint, a document that changed after the preview, the last address, an unknown milestone and no GitHub repository.

## 6. View

- [x] 6.1 Make a mockup of the detail, the panel and each failure in the light and the dark theme, and get the decision of the owner before the code of the view.
- [ ] 6.1a Move planning to Delivery with suite scope, project filtering and direct run navigation. Verify scope changes, no open project and independent milestones.
- [ ] 6.1b Show a numbered progress line and expandable summaries. List contributing work and pull requests in Milestones, including mapped item titles and states. Verify shared milestones, filters, unknown status, duplicates and return navigation.
- [ ] 6.2 Show the counterparts and the refresh in the view `Roadmap`. Verify with browser tests no mapping, a first read, a failed read, earlier facts and an unknown platform.
- [ ] 6.3 Add the panel with the list, the address, the preview and the confirmation. Verify it with browser tests, the keyboard and the accessibility checks.
- [ ] 6.4 Run `mise run web:bundle`. Verify with `mise run validate:web-assets` and `mise run validate`.

## 7. Documentation

- [ ] 7.1 Add the mapping to `docs/guides/planning.md`, with the case of no outside platform first, and update the screenshots. Verify each command of the guide.
- [ ] 7.2 Add the milestone `Create a GitHub milestone from the plan` to the documents of the plan, below `milestones-from-github`, for the owner to order. Verify with `kb validate`.

## Workflow follow-up

- Run the code review, the UI and UX review, and the product review on the complete change.
- Ask the owner for approval before the merge. Do not start a release.
- Archive the change in the same pull request when the tasks are complete.
- After the merge, the owner records the result of `milestones-from-github`. No agent does it.
