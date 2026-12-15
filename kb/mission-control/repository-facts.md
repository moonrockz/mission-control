---
type: Design Note
title: Repository facts
status: draft
tags: [facts, gaps, repository]
stale_after: "2027-01-09T00:00:00Z"
description: What the code and the specifications had on 2026-12-09 and on 2026-12-15, checked against each point of the model.
---

# Repository facts

An agent checked the facts of 2026-12-15 against `main` at commit `60c086a9`. The facts go out of date when the code changes, so check a fact again before you build on it.

## Each point of the model

| Point of [the model](/product-model.md) | On 2026-12-09 | On 2026-12-15 |
| --- | --- | --- |
| 1. Knowledge | The knowledge base, the RDF and SKOS dictionary, the rules and the facts about documents exist. | The same, and the data dictionary is the single source of the domain terms. A type that a team adds in RDF does not get the behavior of its parent. |
| 2 and 3. Product and components | No type has the name Product or Component. | The types, their rules, the Products view and the product commands exist. This repository declares no product. |
| 4. The intent pipeline | No stage exists before an OpenSpec change exists. | Product intent can exist before a change. A person can adopt, materialize and reconcile it. |
| 5. Delivery | The delivery flows are text in `SOFTWARE_FACTORY.md`. | The flows are workflow packs, with live runs and a ledger. |
| 6. Agents and the factory | The agent runtime and its CLI providers exist. | The same, with a model policy, agent sessions in the UI and triggers. |
| 7. Scorecards and checks | No stage of a workflow has them. | A stage has requirements, and a transition has a gate. |
| 8. Monitoring | Nothing watches the work. | Home shows the runs and their health, and triggers act on them. |
| 9. The CLI and the server | The workflow commands do not obey the rule. | Most of them do. Two commands have no form in `apps/cli`. See [Each operation is a contract command](/decisions/0004-each-operation-is-a-contract-command.md). |

## The facts on 2026-12-09

This part is a record of the start, at commit `ae113be9`. Much of it is not true any more. Do not build on it.

### The UI

- `Perspective` in `apps/web/state/shell_types.mbt` has the values Plan, Build, Review and Knowledge. These are activities in a folder. No product, stage or role is behind them.
- The top bar holds the perspective switch. The shell has four dock slots around the main canvas, which are the primary sidebar, the navigation pane, the inspector and the secondary sidebar. The primary sidebar shows the projects.
- Workflow Studio in Settings shows stage contracts and diagram source. Its own text says that this is local preview state. It saves nothing.

### The workflow

- `.mission-control/workflow.toml` saves three settings, which are a preset, a scorecard floor and a security gate flag.
- `save_workspace_workflow` and `evaluate_workspace_sdlc` are in `pkgs/contracts/app/sdlc.mbt`.
- `apps/cli` has no workflow command.
- The requirement "One operation for the UI and the CLI" is in `openspec/specs/contracts/commands/spec.md`.

### Intent

- `IntentStatus` in `pkgs/intent/model.mbt` has the values Active, ReadyToVerify, Archived and Blocked.
- `IntentAdapter` in `pkgs/intent/adapter.mbt` is an open trait for SDD adapters. Its comment names OpenSpec and BMAD. It only reads, because its one operation changes files into an `IntentProjection`.
- Only the OpenSpec adapter exists. No trait writes the artifacts of a framework.
- An `IntentId` comes from the workspace URN. Two checkouts of one repository give two identifiers for the same change.
- The authoring actions of `agents/authoring` let an agent write a document as a verified proposal that a person applies.

### Knowledge and bundles

- A resource identifier has the form `urn:mc:res:<ulid>`. The system makes it one time and does not derive it from a path.
- Bundle discovery finds the bundles in the tree of a workspace and in its knowledge base mounts.
- A mount from project or local configuration is read-only and stays inside the workspace root. A user or system mount can be outside it, and is also read-only.
- The specifications use "resource" and "concept". They do not use "entity".

### The factory

- `SOFTWARE_FACTORY.md` holds the delivery flows, the stages of a change, the check lifecycle and the metrics as text.
- `scripts/factory-metrics.mbtx` measures CI and pull requests from GitHub. The product does not have these measurements.
- A spike is in no rule and in no type. The word is only in the mock data of the web UI.

### The check of this bundle

- `mission-control kb validate` stops on Windows with the message "does not support Windows yet". The rule is in `apps/cli/command/execute.mbt`, and it applies to each `kb` command. The owner works on Windows, so a check with the CLI was not possible there. The command supports Windows now.
- An agent checked this bundle with the Linux release 0.12.0 in WSL, on a copy in the Linux file system. The result with `--strict` was 0 errors, 0 warnings and 41 info findings in 30 documents. Each info finding is about one of the keys `state`, `decided` and `asked`, which are not in the OKF vocabulary.
- The same Linux release found no bundle when the folder was on a Windows drive that WSL mounts. It also found none for a fixture bundle of the repository there. The cause is not known.

### Charters and vocabulary

- No document in the repository is a charter. `README.md` says what Mission Control is, and does not say why it exists.
- `CONTEXT.md` has a title and one empty heading.
