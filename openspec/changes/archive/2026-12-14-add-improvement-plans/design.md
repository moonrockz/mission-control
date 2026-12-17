# Design

## Context

The checked-in product lifecycle and the built-in pack have an Improve stage with a release input and issue output. They do not yet declare the improvement child. `pkgs/server/runs/live_decider.mbt` checks the declared nesting. The run contracts also support a root Change with a target.

See the [proposal](proposal.md) and [requirements](specs/app/improvement-plans/spec.md).

## Goals / Non-Goals

**Goals**

Use one workflow for both entry points. Keep evidence, human decisions and draft history linked to its run.

**Non-Goals**

Do not reopen old runs or add trial authority to any draft command.

## Decisions

### LRN-1. Review a specific claim

A rule counts two distinct failed attempts on A within its configured window. It proposes that a short trigger cooldown may cause unnecessary retries. Compute the proposal key from the rule revision, subject, window and evidence set. A retry of the same window must retain a dismissal. Agent proposals cite a permitted observation selection. A person can also select and group facts.

Use the [learning lifecycle](#learning-lifecycle). Persist every version with actor, origin and citations. Refinement creates a pending revision. Merge creates a new pending claim that links both histories and replaces the pending inputs. Only a verified human reviewer can accept the exact revision after inspecting the evidence. Editing an accepted claim creates a successor for review. Existing decisions keep their original references. This avoids changing what an earlier approval meant.

#### Learning lifecycle

```mermaid
stateDiagram-v2
  [*] --> Pending: cite observations
  Pending --> Pending: refine or combine
  Pending --> Dismissed: human dismisses
  Pending --> Accepted: human accepts this revision
  Accepted --> Pending: propose successor
```

### RUN-1. Start the same workflow in two contexts

Add the built-in `improvement-v1` pack and declare it under Improve in both lifecycle sources. Retain the release input and issue output. Keep the child optional. Validate the same project, active stage, declared child, parent version and absence of cycles at commit. For an independent start use a root Change with a valid product or work target. Keep completed runs as references. Older pinned parents without the declaration can use the independent path by explicit choice.

Run the plan through draft, trial decision, trial evaluation and promotion decision. Project run events through the existing dashboard and trigger path. Persist the accepted learning revisions, proposed change, baseline measure and decision links as plan artifacts. For example, the plan proposes raising the cooldown from one minute to five and measuring requests per active hour. A rejected proposal stays available for revision or closure.

### RUN-2. Retain the resolved workflow at its pin

The server currently resolves live files and checks the digest on advance. The digest covers nested definitions. Adding a child changes that digest even for a parent still in Deliver. A digest alone cannot reconstruct a workflow.

Persist an immutable, versioned copy of the complete resolved definition, including nested packs and provenance, in private project state before committing each new start or adoption. Bind it to the run and pin. Verify the binding, content and digest when loading it for stage changes, steps and parent checks. Preserve independently adopted trigger state. Always apply current authorization. Retain referenced copies across restart and until no live run or recovery operation needs them.

Before switching lifecycle packs, capture definitions for active legacy runs from the old resolver, including the previous built-in definitions. On upgrade, recover a missing copy only from inputs that reproduce the recorded digest. If no match exists, return a typed refusal with recovery guidance. Never silently replace the pin. See the [run contract](specs/app/runs/spec.md).

### DRF-1. Limit each producer to drafting

Use a common draft request for human input, structured agent output and the [workflow action](specs/okf/workflow-packs/spec.md). The typed action names a mode, target and learning references. Resolve them at execution and retain the exact accepted revisions. For a child, bind the parent to the current lifecycle run. Validate the workflow change and measure from a configured draft template or submitted content. Return a clear refusal if inputs are incomplete.

Persist a request key and stable run ID before starting a run. Recover by that ID after an interruption. Bind trigger requests to the original attempt, propagate cause and block recursive starts. A separate scheduler would bypass existing replay and pause controls. Require current Allow for the actor and applicable grant, target and evidence. Filter agent input and verify returned citations. Recheck before committing. No service, agent or pre-authorization can make a human decision.

### TST-1. Exercise every combination

Cross both starts with the three producers. Inject a stale stage, revoked access, a fabricated citation and an interrupted start. Verify one draft per request and no trial.

Review and start decisions depend on current permissions and persisted revisions. Use generated laws and boundary fixtures for these checks. A pure `moon prove` model would omit those effects. Reserve `declare` for separately agreed API signatures. This design specifies behavior.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Rules repeat noisy proposals | Count distinct occurrences and retain the review decision on replay. |
| A custom pack lacks the child | Explain the missing declaration without changing the selected mode. |

## Migration Plan

Capture legacy pins before installing the new definitions. Install the pack and parser before enabling the new action. Keep existing run snapshots. On downgrade disable new drafts, preserve reviews and runs and remove uses of the new action from active source through review before using an older parser.
