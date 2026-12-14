# Design

## Context

`pkgs/server/trigger_sources/events.mbt` describes an observation for trigger dispatch. A reviewer needs a longer record that can also cite a delivery verdict, a CI attempt or a comment. Call the review record an improvement observation. It can cite a trigger observation or exist without a run. Keep the trigger cursor independent. In this campaign, observation means improvement observation unless qualified as a trigger observation.

See the [proposal](proposal.md) and [requirements](specs/app/improvement-evidence/spec.md).

## Goals / Non-Goals

**Goals**

Explain which checks ran twice and where each fact came from. Preserve evidence across restarts and completed runs.

**Non-Goals**

Leave the cause of a failure and the decision to change a workflow to the reviewer.

## Decisions

### EVD-1. Collect facts from committed results

Two checks fail on run A. An owner reports that retries start too soon. Read durable run events, delivery health changes and verdicts, trigger outcomes and CI check attempts through separate adapters. A feedback command records author and subject from a verified request. Retain both the report and the facts. A comment alone cannot establish causality.

Use the [capture path](#capture-path) for both live and replayed events. Store versioned records under the server's private project state. Parse each record into a typed fact. Commit the observation and its source position together before acknowledging input. Replay after interruption. Report a missing range when the source cannot replay it. Polling the latest status alone would erase intermediate attempts.

#### Capture path

```mermaid
flowchart LR
  Runs[Run events] --> Capture
  Health[Delivery verdicts] --> Capture
  Checks[CI and trigger outcomes] --> Capture
  People[Feedback] --> Capture
  Capture --> Ledger[Project observations]
  Ledger --> Review[Authorized review]
```

### EVD-2. Separate identity from correlation

Key each observation by project, source kind, source instance, subject and stable occurrence. Include the check attempt or event sequence. Give feedback a request ID. Compare a canonical payload on replay and report conflicts without replacing prior facts. A time or message hash alone would collapse the two failures.

When CI and a trigger cite the same provider, repository, check and attempt, group their references under that attempt for counts. Keep both facts. If the link is uncertain, leave it unresolved and exclude it from a count that needs verified attempts. Trial records add trial, run, phase and action references, including late outcomes.

### EVD-3. Authorize retrieval separately

Check Moon-Lander authority for collection and again for the reader and the referenced project and source. Only Allow permits access. Limit stored content to necessary facts and protected feedback. Resolve external detail at read time. Restrict derived counts, citations and agent input to allowed data. Show an unavailable source only when its existence can be disclosed. A saved link carries no permission.

### TST-1. Verify replay

Generate duplicates and reorder independent streams in the laws. In acceptance tests, stop between commit and acknowledgement, change access, and replay two attempts plus the report. Expect two failures and one report.

Replay and correlation depend on persistent identities and input histories. Use generated laws and boundary fixtures for these checks. A pure `moon prove` model would omit those effects. Reserve `declare` for separately agreed API signatures. This design specifies behavior.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A provider reuses an ID | Scope it by source and attempt. Report inconsistent replays. |
| A linked log disappears | Preserve the reference and mark the evidence gap for authorized readers. |

## Migration Plan

Start with an empty versioned store per project. Import available committed facts through the same adapters. On disablement stop collectors and retain records and cursors. Refuse unknown versions without overwriting them.
