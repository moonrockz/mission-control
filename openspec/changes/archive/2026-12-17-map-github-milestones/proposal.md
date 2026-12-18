# Proposal

## Why

A milestone of the plan counts only the work that a person links by hand. A team that also plans with GitHub milestones must link each issue a second time, and the two lists drift apart.

A milestone is a concept of Mission Control. An outside platform can have an equivalent concept: GitHub has milestones, and Jira and Linear have their own. This change lets a person map a milestone to its equivalent on a platform, so that the work there counts. GitHub is the first platform.

An example: the milestone `Corrections without support` has three conditions, an owner and a target date. The team keeps its 14 issues in the GitHub milestone `2027-02`. A person maps one to the other. The plan then shows the 14 issues, and 9 of them are closed. The team adds an issue in GitHub, and the plan has it after a refresh.

The mapping is optional. A milestone with no mapping is complete, and a team that uses no outside platform sees no difference.

## What Changes

- A milestone can have the field `maps_to` in its document, with one address or more. Each address names a **counterpart**: the equivalent of the milestone on an outside platform.
- The issues and the pull requests of a counterpart count as work for the milestone, one time each, also when a person linked the same item in the ledger.
- Delivery shows ordered roadmaps with expandable work summaries and a Milestones tab for the full list of attached work. Both views open without choosing a repository.
- The milestone detail and `mission-control planning list` show each counterpart with its title, its state and its closed and merged items.
- A refresh reads the platform again. The plan never waits for a platform. When a read fails, the view says which counterpart it is, why, and from when its numbers are.
- A closed counterpart never reaches a milestone. Only a person records that result, as before.
- A person adds and removes a counterpart in the view or with `mission-control planning map` and `planning unmap`. Mission Control shows the exact change of the document and writes it only after the person confirms.
- The view and `mission-control planning counterparts` list the open milestones of the GitHub repository that a person can select.

### Concepts

| New concept | Considered first | Relationship |
| --- | --- | --- |
| Counterpart | Milestone | Different. A milestone is the target of the team, with conditions and an owner. A counterpart is a record on a platform that the team maps to it. A milestone can have none |
| Counterpart | Work source | Different. A work source supplies personal work to `Today` from the configuration of a workspace. A counterpart belongs to one milestone and its address is in the document |
| Counterpart | Link of the ledger | Different. A link says that one item contributes, with a producer and a time. A mapping says that the team keeps two records of one target |
| GitHub milestone | Counterpart | A kind of counterpart, with `skos:closeMatch` to Milestone in the project dictionary. This is the form that the dictionary has for the terms of BMAD and Spec Kit |

A workspace extends Milestone in RDF with no change to the code. A document of the declared type `Release Gate`, a subclass of `Milestone`, can have counterparts, counts their work and accepts a mapping in the view and in the command.

A new platform needs a reader, because a class in RDF cannot say how to read Jira. The reader is one implementation of an open trait. The document, the contracts, the counts, the view and the commands use only the trait and the words that it gives. A test with a second platform proves it. The GitHub reader alone knows what a repository is. An address of a platform that has no reader stays in the document and in the view.

### Out of scope

- Creating a GitHub milestone from a milestone of the plan. The owner decided on 2026-12-16 that this is the next change. The design names what it uses from this one.
- Readers for Jira, Linear and other platforms, and GitHub Enterprise Server.
- Making a milestone document from a GitHub milestone.
- Writing to GitHub: no issue, milestone, title or date changes there.
- An `Undo` of a mapping. A person removes the mapping or uses Git.
- Copying the title, the text or the due date of a counterpart into the document. The two can differ, and the view shows both titles.
- Counterparts of a workstream or of a roadmap.
- A read in the background with no person at the view or at the command.
- The GitHub API without the GitHub command (#126).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `okf/planning`: A milestone can name its counterparts, and a rule checks the form of the addresses.
- `app/workspace-shell`: Delivery opens Roadmaps with a project filter, Milestones, Build and Review.
- `app/planning`: The work of a counterpart counts, the view shows and refreshes it, and a person changes the mapping there.
- `cli/planning`: The list has the counterparts, and new commands map, unmap and list them.

## Tracking

The milestone `milestones-from-github` of the plan ([document](../../../kb/mission-control/plans/milestones-from-github.md)) asks for this change. The owner confirmed its three conditions on 2026-12-16 and made these decisions on 2026-12-16 and 2026-12-17:

| Question | Decision of the owner |
| --- | --- |
| Where does the mapping live? | In the document of the milestone |
| Who writes it? | Mission Control writes this one field, after the person sees the exact change and confirms |
| What is a milestone? | A concept of Mission Control. It lives with no connection to GitHub, and having none is acceptable |
| Which platforms? | GitHub has a concept that maps to it. Other platforms with an equivalent concept, such as Jira and Linear, can follow |
| When does Mission Control create a GitHub milestone? | In the next pull request |

The names `maps_to` and `counterpart`, the limits and the commands are proposals of this change.

## Impact

| Module | Change |
| --- | --- |
| `moonrockz/mission-control-knowledge` | The field `maps_to`, its rule and the edit of the document |
| `moonrockz/mission-control-contracts` | The counterparts in the planning data, and the commands to list, preview and save a mapping |
| `moonrockz/mission-control-server` | The port for platforms, the GitHub reader, the counts and the write of the field |
| `moonrockz/mission-control-cli` | `planning map`, `planning unmap` and `planning counterparts`, the list and its published schema |
| `moonrockz/mission-control-web` | Roadmaps and Milestones in Delivery, attached work and mappings |

| Part | Effect |
| --- | --- |
| Stored data | One optional field in a document. No record of the ledger changes, so `repair-ledger-records` has no conflict with this change |
| GitHub | One more fixed read with the login of the person. No new permission |
| Earlier versions | An earlier server keeps the field and ignores it. An earlier command with a newer server shows counts that have the work of the counterparts, and does not say so. A newer command with an earlier server shows the plan and says that this server cannot read counterparts |
| Documentation | `docs/guides/planning.md` and the screenshots of the view |
