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

## 6. Connect work, live runs, pull requests, and release feedback

Once delivery starts across multiple repositories or overlapping planning groups, record effort groups, typed links, observations, and corrections in the project's single owning link stream (`g_links`). Linking a live run to an **effort** (epic, sprint, spree, feature push, or campaign) never alters that live run's execution parent.

### Register overlapping planning groups and link two repositories

```shell
# Register overlapping effort groups
mission-control ledger effort epic-search --effort-kind epic --title "Offline Search Epic" --producer pm:alex --rationale "Multi-quarter search initiative"
mission-control ledger effort sprint-14 --effort-kind sprint --title "Sprint 14" --producer pm:alex --rationale "Current sprint commitment"
mission-control ledger effort push-q3 --effort-kind feature-push --title "Q3 Feature Push" --producer pm:alex --rationale "Q3 launch push"
mission-control ledger effort camp-offline --effort-kind campaign --title "Offline Search Campaign" --producer pm:alex --rationale "Shared library and CLI delivery"

# Connect the shared campaign into both the epic and sprint, and both into Q3 push
mission-control ledger link l-camp-epic --from effort:campaign:camp-offline --to effort:epic:epic-search --relation contributes-to --producer pm:alex --rationale "Campaign belongs to search epic"
mission-control ledger link l-camp-sprint --from effort:campaign:camp-offline --to effort:sprint:sprint-14 --relation contributes-to --producer pm:alex --rationale "Campaign active in Sprint 14"
mission-control ledger link l-epic-push --from effort:epic:epic-search --to effort:feature-push:push-q3 --relation contributes-to --producer pm:alex --rationale "Epic feeds Q3 push"
mission-control ledger link l-sprint-push --from effort:sprint:sprint-14 --to effort:feature-push:push-q3 --relation contributes-to --producer pm:alex --rationale "Sprint 14 feeds Q3 push"

# Link two live run attempts and two PR #12s in distinct repositories
mission-control ledger link l-run1-camp --from run:run-1 --to effort:campaign:camp-offline --relation executes-for --producer ci:runner --rationale "Library attempt"
mission-control ledger link l-run2-camp --from run:run-2 --to effort:campaign:camp-offline --relation executes-for --producer ci:runner --rationale "CLI attempt"
mission-control ledger link l-run1-pr --from run:run-1 --to pr:github.com/acme/search-lib#12 --relation produces-artifact --producer ci:github --source github.com --rationale "Library PR #12"
mission-control ledger link l-run2-pr --from run:run-2 --to pr:github.com/acme/search-cli#12 --relation produces-artifact --producer ci:github --source github.com --rationale "CLI PR #12"
```

Querying `mission-control ledger links --effort push-q3` deduplicates across overlapping paths while distinguishing repositories: `push-q3` reports **2 distinct runs** and **2 distinct PRs** (`github.com/acme/search-lib#12` and `github.com/acme/search-cli#12`). Removing a link with `mission-control ledger unlink` excludes it from active counts while preserving both creation and removal facts in history.

### Keep unknown outcomes unknown and link post-release feedback

Merging pull requests or shipping a release does not mark a product goal achieved. Until you record an explicit outcome assessment (`--observation outcome`), the release outcome stays `Unknown`.

```shell
# Record authoritative PR merge (duplicate deliveries are idempotent no-ops)
mission-control ledger observe --observation pr --pr pr:github.com/acme/search-lib#12 --state merged --authoritative --producer forge:github --source github.com --rationale "Merged search-lib PR #12"

# Publish release v1.4.0 delivering offline-search revision 3 (outcome stays Unknown)
mission-control ledger observe --observation release --release release:github.com/acme/search-cli@v1.4.0 --delivered discovery:offline-search@r3 --producer release:bot --source github.com --rationale "Published v1.4.0"

# Link post-release battery complaints back to v1.4.0 and revision 3
mission-control ledger observe --observation feedback --release release:github.com/acme/search-cli@v1.4.0 --origin-discovery offline-search --origin-revision 3 --followup-discovery battery-indexing --summary "Field engineers report battery drain during background indexing" --producer support:pat --source support-desk --rationale "Capture post-release feedback"
```

### Discrepancies never authorize a gate

When a non-authoritative claim (`--claim`) conflicts with authoritative forge state, or when a fact is marked `disputed` via `mission-control ledger correct`, Mission Control surfaces a discrepancy with `can_authorize_gate: false` without overwriting authoritative forge evidence. Attempting `mission-control ledger handoff` with `--evidence` citing a disputed or retracted fact is refused with `GateNotSatisfied`.

Use `--format jsonl` with `mission-control ledger links` to read versioned `workflow.ledger_links` records (`v 0.1.0`); see the [links record schema](../../apps/cli/schemas/workflow.ledger_links/0.1.json).

## Supported target matrix

The workflow ledger domain core, property laws, local `EntityManager` (`moonrockz/moon-lander-eventing@0.24.0`), and private JSONL host storage follow this verified target matrix:

| Layer / capability | `native` | `js` | `wasm` | `wasm-gc` |
| --- | --- | --- | --- | --- |
| Pure ledger deciders, projections, and JSON codecs (`pkgs/server/workflow_ledger`) | Supported | Supported | Supported | Supported |
| Property-based ledger & link laws (`tests/workflow-ledger-laws`) | Supported | Supported | Supported | Supported |
| Local `EntityManager` (`DiscoveryEntityManager`, `ProjectLinksEntityManager`) parallel activation, restart, and conflict retry (`moonrockz/moon-lander-eventing/actors@0.24.0`) | Supported | Supported | Supported | Compiles (async `entity_manager_test.mbt` excluded on `wasm-gc`) |
| Private outside-Git JSONL store (`JsonlWorkflowLedgerStore`) and server RPCs (`pkgs/server`) | Supported | Not supported (`native+wasm` host store) | Supported (`native+wasm` host store) | Not supported (`native+wasm` host store) |
| End-to-end CLI & server acceptance suite (`tests/workflow-ledger-acceptance`) | Supported | Not supported (requires native server/FS) | Not supported (requires native server/FS) | Not supported (requires native server/FS) |

## Next steps

- [Intent synchronization](intent-sync.md) explains how `mission-control intent` adopts, materializes, and reconciles Ready product intent with OpenSpec and Superpowers.
- [Workflow packs](workflow-packs.md) covers configuring `product-lifecycle-v1` and `refine -> deliver` exit gates.
- [Record and audit domain terms](domain-terms.md) explains how Mission Control keeps `Workflow ledger`, `Discovery`, `Intent handoff`, `Effort`, `Work item`, `Campaign`, and `Live run` distinct in `.mission-control/dictionary/`.
