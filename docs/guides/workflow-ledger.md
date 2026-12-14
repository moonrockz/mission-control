---
title: Trace an idea in the workflow ledger
summary: Record product discoveries, refine intent revisions, and verify Ready intent handoffs with mission-control ledger without requiring a branch or live run.
order: 14
---
# Trace an idea in the workflow ledger

Teams often explore product ideas weeks before opening a Git branch or starting a live run. The **workflow ledger** records each discovery, intent revision, deferral, withdrawal, and verified **intent handoff** in private outside-Git project storage so you can always answer which intent revision a team approved for delivery and why.

> [!NOTE]
> The workflow ledger records history and checks gate evidence before recording an intent handoff. It never authorizes a workflow transition, replaces an OpenSpec change, alters a live run, or publishes implicitly to Git.

## How the offline search lifecycle flows

In this walkthrough, a product team traces **offline search** from an initial field research note through three revisions, hands off revision 3 for delivery, and later refines revision 4 to add result ranking without disturbing revision 3's handoff.

```mermaid
flowchart LR
  D["Discovery: offline-search"] --> R1["r1 Draft"]
  R1 --> R2["r2 Draft"]
  R2 --> R3["r3 Ready"]
  R3 -->|"Verified ready gate + digests"| H3["Intent handoff (r3)"]
  R3 --> R4["r4 Ready (ranking)"]
  H3 -.->|"Intact after r4"| Delivery["Delivery references r3"]
```

## Before you start

- A registered Mission Control project (for example `search-project`).
- For **discovery and deferral**, no Git branch, OpenSpec change, or live run is required.
- For **intent handoff**, a workspace configured with a workflow pack (such as `preset = "product-lifecycle-v1"` in `.mission-control/workflow.toml`), a `Ready` product intent document, and the artifacts required by the active `refine -> deliver` `ready` exit gate.

## 1. Record a discovery before delivery starts

Give the idea a stable identity, producer, source reference, and rationale. Nothing is written inside the project folder or Git repository.

```shell
mission-control ledger discover offline-search \
  --title "Offline Search" \
  --producer researcher:maya \
  --source notes/offline-search.md \
  --rationale "Field engineers lose signal underground"
```

If the team decides not to pursue the idea yet, defer or withdraw it while keeping the full rationale in history:

```shell
mission-control ledger defer offline-search \
  --producer pm:alex \
  --rationale "Defer until local index storage budget lands"
```

No delivery run or Git branch is created. Both the discovery and deferral remain queryable with `mission-control ledger show offline-search`.

## 2. Refine intent revisions 1 through 3

As the team drafts and refines `kb/search/offline-search.md`, record each revision in order. When you omit `--source-digest`, Mission Control reads the file from the workspace and binds the revision to its exact-byte digest (`fnv1a64:<hex>:<bytes>`), portable `mc-intent:` URI, and current status (`Draft` or `Ready`).

```shell
# Revision 1 (Draft)
mission-control ledger revise offline-search \
  --source kb/search/offline-search.md \
  --producer pm:alex \
  --rationale "Initial offline search draft"

# Revision 2 (Draft, supersedes r1)
mission-control ledger revise offline-search \
  --source kb/search/offline-search.md \
  --producer pm:alex \
  --rationale "Refined storage footprint"

# Revision 3 (Ready, supersedes r2)
mission-control ledger revise offline-search \
  --source kb/search/offline-search.md \
  --producer pm:alex \
  --rationale "Ready for library and CLI delivery"
```

Every earlier revision remains addressable by number, and each new revision records the revision it supersedes.

## 3. Offer revision 3 for delivery

When `kb/search/offline-search.md` is `Ready` and its `refine` stage artifacts (`design`, `requirements-specification`, `task-list`, `review-verdict`) are present in the OKF bundle, record the **intent handoff**:

```shell
mission-control ledger handoff offline-search \
  --revision 3 \
  --producer pm:alex \
  --rationale "Offer revision 3 for delivery"
```

Before recording the handoff, the server rechecks four conditions live:

| Check | What fails if violated | Refusal code |
| --- | --- | --- |
| Current revision | A newer revision (such as r4) already replaced the requested revision | `StaleRevision` |
| Exact-byte source digest | The document on disk changed after the revision was recorded | `StaleSourceDigest` |
| Intent status | The document status is `Draft` rather than `Ready` | `IntentNotReady` |
| Active workflow gate | Any required `refine -> deliver` `ready` exit gate artifact is missing | `GateNotSatisfied` |

> [!TIP]
> Self-declared frontmatter lists (such as `x-ready-artifacts`) never satisfy the `ready` exit gate. The server evaluates real workspace and OKF bundle artifacts before binding the handoff to the exact source digest and effective workflow digest.

## 4. Refine revision 4 without altering revision 3

After delivery begins on revision 3, the product team edits `kb/search/offline-search.md` to add result ranking and records revision 4:

```shell
mission-control ledger revise offline-search \
  --source kb/search/offline-search.md \
  --producer pm:alex \
  --rationale "Add result ranking in revision 4"
```

Revision 3 retains its recorded intent handoff (with revision 3's exact source digest, workflow digest, portable URI, and gate evidence). Revision 4 records `supersedes: 3` and has no handoff until it passes its own readiness decision. Requesting a handoff for revision 3 after revision 4 is refused with `StaleRevision`.

## 5. Query the ledger in text or versioned JSONL

All `ledger show` and `ledger list` commands are read-only. They report source freshness (`local_sequence`, `publication_state`, `journal_configured`, and `verified_at`) and leave Git references, the factory ledger, live runs, and external forge records unchanged.

### Human-readable text output

```shell
mission-control ledger show offline-search --format text
```

```text
Discovery: offline-search (Offline Search)
Project: urn:mc:proj:search-project-...
Lifecycle: Active
Producer: researcher:maya  Source: notes/offline-search.md
Rationale: Field engineers lose signal underground
Freshness: seq=6  publication=LocalOnly  journal=disabled  verified_at=2026-12-14T12:00:00.000Z

Revisions:
  - r1 [Draft]
  - r2 [Draft] (supersedes r1)
  - r3 [Ready] (supersedes r2) [handed off: product-lifecycle-v1 @ sha256:...]
  - r4 [Ready] (supersedes r3)
```

### Versioned JSONL output

Use `--format jsonl` to read `workflow.ledger_discovery` records (`v 0.1.0`) in scripts or automation:

```shell
mission-control ledger show offline-search --format jsonl
mission-control ledger list --format jsonl
```

Each JSONL line wraps the record under `"workflow.ledger_discovery"` with `"v": "0.1.0"`, including `revisions`, `handoffs`, `decisions`, and `freshness`. See the [record schema](../../apps/cli/schemas/workflow.ledger_discovery/0.1.json) for every field.

## Next steps

- [Intent synchronization](intent-sync.md) explains how `mission-control intent` adopts, materializes, and reconciles Ready product intent with OpenSpec and Superpowers.
- [Workflow packs](workflow-packs.md) covers configuring `product-lifecycle-v1` and `refine -> deliver` exit gates.
- [Record and audit domain terms](domain-terms.md) explains how Mission Control keeps `Workflow ledger`, `Discovery`, `Intent handoff`, `Effort`, `Work item`, `Campaign`, and `Live run` distinct in `.mission-control/dictionary/`.
