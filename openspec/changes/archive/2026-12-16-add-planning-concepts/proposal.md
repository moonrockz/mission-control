# Proposal

## Why

A team can follow its campaigns and epics in Mission Control, but it cannot say what they are for. No document or record answers these questions: which result must be true by the end of January, which work moves toward it, and what comes after it?

The glossary already defines Milestone, Roadmap and Workstream. Only the glossary knows them. This change makes them work, and a team can extend each of them in RDF from the first day.

An example from this repository: the workstream `Work intake` runs the campaign for GitHub issues. The campaign contributes to the milestone `Outside work is traceable to delivery`. That milestone is the first one on the roadmap for the first quarter.

## What Changes

- A team writes milestones, workstreams and roadmaps as documents in a knowledge bundle, as it writes products.
- **Milestone** is a target with an owner, conditions and an optional date. Efforts contribute to it.
- **Workstream** becomes a built-in kind of Effort. It has no planned end, and its document gives its owner and its area of work.
- **Roadmap** puts milestones in order and gives the confidence of each one. It does not own them.
- The workflow ledger accepts a milestone as the target of a link and as the subject of an outcome.
- Mission Control counts the work for a milestone from the ledger. Only a person records that a milestone is reached.
- A new view `Roadmap` in Products shows the roadmaps, the milestones and the work for each one. `mission-control planning list` gives the same data.
- The view also corrects what it shows. A person links work to a milestone and records its result there. An agent that starts with the data of the milestone can suggest the links, and a person accepts each one.
- An opt-in profile `planning` checks the documents.
- **BREAKING** The ledger refuses a new effort of the kind `feature-push`. A feature is a result and not a kind of work. Efforts of that kind that the ledger has stay readable, and they accept links.

### Concepts

These are the concepts that exist, and the relationship of each new one to them.

| New concept | Considered first | Relationship |
| --- | --- | --- |
| Milestone | Effort | Different. An effort is work and a milestone is a target, so an effort can end without the target. An effort contributes to a milestone |
| Milestone | Release | Different. A release is a version that a team shipped. A release can help to reach a milestone |
| Workstream | Effort | A kind of Effort, with one `rdfs:subClassOf` statement |
| Roadmap | A list of efforts | Different. A roadmap puts milestones in order and has no work of its own |

A workspace extends each concept with one `rdfs:subClassOf` statement and with no change to the code. For example, a document of the declared type `Release Gate`, a subclass of `Milestone`, can be on a roadmap, gets the rules of a milestone and shows the name `Release Gate`.

### Out of scope

- GitHub Milestones, Jira and Linear as sources of milestones. The next change adds GitHub Milestones.
- Feature as a concept of the product model. It needs its own proposal, because it changes the relationship between products and capabilities.
- A form that creates or edits a planning document. A person uses an editor or an agent.
- A repair of damaged records of the ledger. The view says what is wrong. The next change adds the repair, because it writes the stored history again and needs its own plan. The owner decided this on 2026-12-16, and v0.19.0 does not wait for it.
- A chart with a time axis, and reports about a changed date or scope.
- One total across the ledgers of more than one project.
- SHACL validation, as before.

## Capabilities

### New Capabilities

- `okf/planning`: The documents for milestones, workstreams and roadmaps, their links and their rules.
- `app/planning`: The planning data of a workspace, and the view that shows it.
- `cli/planning`: The command that lists the planning data.
- `agents/link-work`: The agent action that suggests work for a milestone.

### Modified Capabilities

- `app/workflow-ledger`: A milestone is an entity of the ledger, Workstream is a kind of effort, and `feature-push` accepts no new effort.
- `app/data-dictionary`: The built-in vocabulary defines Milestone, Roadmap and Workstream.

## Tracking

The model comes from [decision 0026](../../../../kb/mission-control/decisions/0026-the-vocabulary-is-open.md) and from `.mission-control/dictionary/local.ttl`. The change `honor-declared-subtypes` (#256) built the mechanism for subtypes. Create the tracker items after the owner approves this proposal, and add their IDs to `tasks.md`.

## Impact

| Module | Change |
| --- | --- |
| `moonrockz/mission-control-knowledge` | A package for the planning documents, and the built-in profile `planning` |
| `moonrockz/mission-control-contracts` | The planning query, the milestone reference, the kind `Workstream` and the command `planning list` |
| `moonrockz/mission-control-server` | The vocabulary, the planning reader and the ledger |
| `moonrockz/mission-control-cli` | `planning list`, and milestones in the ledger commands |
| `moonrockz/mission-control-web` | The view `Roadmap` in Products, the links, the result and the suggestions of the agent |

| Part | Effect |
| --- | --- |
| Documents | A document that has the type `Milestone`, `Roadmap` or `Workstream` today shows in the new view. It gets new findings only when the workspace uses the profile `planning` |
| Declared types | `Milestone`, `Roadmap` and `Workstream` become names of built-in types. A workspace that declared its own class with one of these labels gets the warning `declared-type-invalid` |
| Stored ledger and shared journal | An earlier version cannot read a ledger after the first link or outcome for a milestone, or after the first effort with a declared subclass of `Workstream`. v0.18.0 also cannot read an effort of the kind `Workstream`. Other records do not change |
| Rule pack with the name `planning` | `[kb] use = ["planning"]` selects the built-in profile from this version. A workspace with a pack at that path writes `./planning`. Mission Control reports the conflict |
| MoonBit source | New cases in public enums, and one changed function. See the steps for callers |

### Steps for callers of the MoonBit packages

The list comes from the generated interfaces, compared with v0.18.0. The next release is v0.19.0, because this change is breaking.

| Package | Change | Step |
| --- | --- | --- |
| `moonrockz/mission-control-contracts/app` | `Workstream` in `WireEffortKind` and `EffortKindAncestor` | Add the case to each exhaustive `match` |
| `moonrockz/mission-control-contracts/app` | `Milestone` in `WireLedgerEntityRef` | Add the case. A milestone is only the target of a link or the subject of an outcome |
| `moonrockz/mission-control-contracts/app` | `InvalidMilestoneId` in `WorkflowLedgerWireError` | Add the case to each exhaustive `catch` |
| `moonrockz/mission-control-contracts` | `Planning` in `Command` and in `Noun` | Add the case to each exhaustive `match` |
| `moonrockz/mission-control-knowledge/packs` | `Planning` in `BuiltinProfile` | Add the case to each exhaustive `match` |
| `moonrockz/mission-control-server/workflow_ledger` | `Workstream` in `EffortKind`, `Milestone` in `LedgerEntityRef`, `InvalidMilestoneId` in `WorkflowLedgerError` | Add the cases |
| `moonrockz/mission-control-server/workflow_ledger` | `NoNewFeaturePush`, `InvalidMilestoneLink` and `UnknownMilestone` in `LedgerLinkRejection` | Add the cases. Each one has a text for a person |
| `moonrockz/mission-control-server/workflow_ledger`, `moonrockz/mission-control-server/core` | New optional parameters: `milestones` in `decide_links` and `planning` in `build_server_policy_layer` | None for a direct call that records no milestone. Without `milestones`, `decide_links` refuses each new milestone record. Change the type of a variable that holds one of these functions |
