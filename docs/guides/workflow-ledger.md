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

## 7. Publish selected facts to a shared Git journal

By default, every workflow ledger fact stays strictly local in private outside-Git storage (`publication_state: LocalOnly`). When a team opts in, Mission Control exports only an explicit allowlist of shareable facts to a dedicated orphan Git branch using `moonrockz/eventing-git@0.6.0` without touching working trees, `main`, `factory-ledger`, or private live run stores.

### Opt-in branch setup

Configure `[workflow_ledger]` in the repository's `mission-control.toml` (or `.config/mission-control/config.toml`):

```toml
[workflow_ledger]
enabled = true
branch = "workflow-ledger"
```

| Setting | Default | Rule |
| --- | --- | --- |
| `enabled` | `false` | Publication stays disabled until explicitly set to `true`. All read commands remain local-only when disabled. |
| `branch` | `"workflow-ledger"` (when enabled) | Must be a valid Git branch name. Reserved primary and factory branches (`factory-ledger`, `main`, `master`, `HEAD`, `develop`, `trunk`) are always refused case-insensitively, and an empty `branch = ""` fails closed. |

> [!IMPORTANT]
> Protect the `workflow-ledger` branch on your Git remote so only authorized writers can push to it and non-fast-forward force pushes are blocked. If the remote branch history is replaced externally, Mission Control refuses publication with `HistoryReplaced` instead of silently overwriting shared history.

### Preview, confirm with digest, sync, and inspect status

Every publication requires a read-only preview followed by an explicit confirmation bound to the preview's SHA-256 `selection_digest`:

```shell
# 1. Preview shareable facts (read-only: creates no Git refs and performs no pushes)
mission-control ledger publish preview --format jsonl

# 2. Confirm publication bound to the exact preview selection digest
mission-control ledger publish confirm \
  --digest sha256:<preview-selection-digest> \
  --format jsonl

# 3. Queue locally while offline without pushing yet, then sync once back online
mission-control ledger publish confirm \
  --digest sha256:<preview-selection-digest> \
  --queue-only \
  --format jsonl
mission-control ledger publish sync --format jsonl

# 4. Inspect publication receipts, pending queue, and conflicts (read-only)
mission-control ledger publish status --format text
mission-control ledger publish status --format jsonl
```

Key safety guarantees enforced on every call:

- **Explicit allowlist (`LocalDraft` and `PrivatePath` excluded):** Local `Draft` revisions, private filesystem paths, raw live run execution logs, prompts, and environment variables are structurally excluded from both preview and the published Git tree.
- **Digest-bound confirmation (`SelectionDigestMismatch`):** If any local fact, pending batch, or published head changes between `preview` and `confirm`, confirmation is refused with zero writes so you must review a fresh preview.
- **Branch scope guard (`PermissionScopeMismatch`):** Passing `--branch` that does not match the configured `[workflow_ledger].branch` is refused with zero writes.
- **Interrupted acknowledgement recovery:** If a network drop interrupts local receipt acknowledgement after the commit reaches `origin/workflow-ledger`, running `mission-control ledger publish sync` reconciles by deterministic `export_id` and records one unique `Published` receipt with zero duplicate commits.
- **Conflicting decisions across clones:** When two isolated clones record incompatible decisions on the same discovery stream (for example, one advances while another withdraws), the conflicting batch is rejected from the shared branch (`Conflict`) while remaining locally recoverable in the pending queue and private store.
- **Read commands never publish:** `ledger show`, `ledger list`, `ledger links`, `ledger publish preview`, and `ledger publish status` never write to Git refs, remote branches, or external issues.

Use `--format jsonl` to read versioned `workflow.ledger_publication_preview` and `workflow.ledger_publication_status` records (`v 0.1.0`); see the [preview schema](../../apps/cli/schemas/workflow.ledger_publication_preview/0.1.json) and [status schema](../../apps/cli/schemas/workflow.ledger_publication_status/0.1.json).

### Rollback and pausing publication

Because your private outside-Git workflow ledger store remains the local source of truth and publication never modifies `main` or `factory-ledger`, rolling back or pausing shared publication is non-destructive:

1. **Inspect any pending or conflicted batches first:** run `mission-control ledger publish status --format jsonl` and save the output if you want an audit record of unpushed local batches.
2. **Disable opt-in publication:** set `enabled = false` under `[workflow_ledger]` in `mission-control.toml` (or remove the `[workflow_ledger]` section). Immediately afterward, `ledger show`, `ledger list`, and `ledger links` continue working locally (`LocalOnly`), while `ledger publish preview|confirm|sync` refuse with `JournalNotConfigured` and perform zero Git writes.
3. **Preserve history for audit:** leave the existing `workflow-ledger` branch (and any remote copy on `origin`) intact rather than force-pushing or rewriting it. Other clones retain their private outside-Git stores and can resume reading locally without data loss.
4. **If retiring an experimental journal branch entirely:** only after every collaborator has disabled `[workflow_ledger]`, archive or tag the branch tip (`git tag archive/workflow-ledger origin/workflow-ledger`) before deleting the remote branch so historical receipts remain verifiable.

## Build local reports and inspect history

Mission Control derives four read-only workflow history reports from the private outside-Git workflow ledger store and, when configured, the published Git journal branch. Report queries never publish, never push or fetch `origin`, and never modify Git references, the factory ledger, live runs, or external issue trackers.

### Report commands

```sh
# Ready backlog, handed-off revisions, blockers, and unresolved decisions
mission-control ledger report handoffs --format text
mission-control ledger report handoffs --discovery offline-search --format jsonl

# Effort progress with cross-group deduplication and multi-path attribution
mission-control ledger report progress --effort push-q3 --format jsonl

# Release and effort outcomes (unknown stays Unknown with explicit missing evidence)
mission-control ledger report outcomes --release v1.0.0 --format jsonl

# Full chronological discovery, effort, and provenance timeline
mission-control ledger report history --discovery offline-search --format jsonl

# Query only published shared facts (never reads private local drafts)
mission-control ledger report history --scope published --format jsonl

# Rebuild the native SQLite index into a staged file, verify against portable folds, and swap atomically
mission-control ledger report rebuild-index --scope private --format jsonl
```

Every report command accepts `--scope private|published` (default `private`), `--workspace WS`, `--project PROJECT`, `--instance NAME`, and `--format text|jsonl`.

### JSONL record types and fields

Each `--format jsonl` command emits one versioned JSONL line (`"v": "0.1.0"`) validated by the schemas under `apps/cli/schemas/`:

| Command | JSONL record key | Primary fields |
| --- | --- | --- |
| `ledger report handoffs` | `workflow.ledger_report_handoffs` | `project`, optional `filter_discovery`, `ready_backlog`, `handed_off` (with `delivered_by_efforts`, `delivered_in_releases`, `superseded_by_revision`, `blockers`), `unresolved_decisions`, `freshness` |
| `ledger report progress` | `workflow.ledger_report_progress` | `project`, optional `filter_effort`, `efforts` (each with `contributing_efforts`, `delivered_revisions`, `distinct_work_items`, `distinct_runs`, `distinct_prs`, `distinct_artifacts`, `distinct_*_count`, `blockers`, `discrepancies`), `freshness` |
| `ledger report outcomes` | `workflow.ledger_report_outcomes` | `project`, optional `filter_release` / `filter_effort`, `releases` (with `delivered_revision`, `goal_status`, `assessments`, `missing_evidence`, `feedback`), `efforts`, `freshness` |
| `ledger report history` | `workflow.ledger_report_history` | `project`, optional `filter_discovery` / `filter_effort`, `discoveries`, `efforts`, `timeline` (chronological `source_stream`, `sequence`, `fact_id`, `fact_kind`, `producer`, `recorded_at`, `summary`, `corrected_by`), `unresolved_decisions`, `freshness` |
| `ledger report rebuild-index` | `workflow.ledger_report_index` | `project`, `scope`, `index_backend`, `projection_schema_version`, `rebuilt`, `processed_fact_count`, `indexed_entity_count`, `indexed_link_count`, `elapsed_ms` (decimal string), `freshness` |

Key modeling guarantees in the JSON payload:

- **Cross-group deduplication:** When a pull request, work item, live run, or artifact contributes to a parent effort through multiple overlapping sub-efforts (for example, both `camp-lib` and `camp-cli` feeding `push-q3`), the parent counts each identity once (`distinct_pr_count`, `distinct_work_count`, `distinct_run_count`, `distinct_artifact_count`) and lists every contributing path under `paths`.
- **Ready backlog vs delivered revisions:** A later Ready revision (such as revision 4) appears in `ready_backlog` until linked to delivery, while an earlier handed-off revision (such as revision 3) stays intact in `handed_off` with `superseded_by_revision`.
- **Unknown outcomes stay unknown:** Releases and efforts without recorded outcome assessments report `goal_status: "Unknown"` and populate `missing_evidence` rather than inferring success from merged pull requests or published tags.

### Freshness, coverage, and SQLite index recovery

Every report embeds a `freshness` object:

- `scope`: `"Private"` (local outside-Git store plus optional published journal status) or `"Published"` (strictly reconstructed from the verified published Git journal; private drafts never enter `Published` tables or snapshots).
- `index_backend`: `"Sqlite"` on native hosts (application-owned cache at `<ledger_dir>/projects/<project>/reports_index.sqlite`, verified strictly outside any Git repository) or `"PortableFold"` on targets without SQLite (such as `wasm`).
- `projection_schema_version`: Positive integer schema version committed atomically alongside derived rows and progress clocks.
- `coverage`: Constructor-wrapped union — `"Complete"`, `{"Incomplete":{"missing":[...]}}` (for example, when querying `--scope published` with `[workflow_ledger]` disabled), or `{"Stale":{"reason":"..."}}` (when the projection schema version changes or a published Git stream prefix changes lineage at the same or earlier version).
- `stream_progress`: Array of separate clocks — `{"LocalStream":{"stream":"...","sequence":"..."}}` for private JSONL streams and `{"PublishedStream":{"stream_id":"...","version":"...","digest":"..."}}` for published Git streams. Local sequences and published Git versions are never compared numerically.
- `published_commit_id`, `pending_conflicts`, and `verified_at` (Unix epoch milliseconds encoded as a decimal string).

On native hosts, every refresh updates derived entities, dual-end typed link indexes (`idx_wl_links_from`, `idx_wl_links_to`), processed fact identities, source progress, and report snapshots inside a single `BEGIN IMMEDIATE` transaction; an interrupted refresh rolls back completely so readers continue seeing the prior consistent snapshot. When `coverage` reports `Stale`, run `mission-control ledger report rebuild-index --scope <private|published>`: Mission Control builds into a staged SQLite file, preserves the sibling scope partition, verifies exact equivalence against the pure portable folds, and swaps the file atomically (leaving the prior index intact if verification fails). On `wasm`, report queries run directly through the portable folds and `ledger report rebuild-index` refuses with `AdapterUnavailable` and zero disk writes.

### Local report index measurements (outside CI)

Measured locally on macOS (Apple Silicon) against the 50-discovery / 101-fact fixture in `pkgs/server/workflow_ledger_index_wbtest.mbt` (non-gating local benchmark outside CI):

| Operation | Measured latency | Behavior |
| --- | --- | --- |
| Cold SQLite build (50 discoveries, 101 facts) | `6 ms` | Folds all streams and commits entities, links, progress, and 4 report snapshots in one transaction |
| Cached query hit (unchanged streams) | `2 ms` | Verifies source signature and reads pre-materialized snapshot with zero re-folding or SQLite writes |
| Incremental refresh (+1 discovery appended) | `4 ms` | Re-materializes forward progress transactionally in one `BEGIN IMMEDIATE` commit |
| Clean staged rebuild + portable-fold verification + swap | `7 ms` | Builds fresh staged DB, verifies all 4 reports against portable folds, and swaps atomically |

## Supported target matrix

The workflow ledger domain core, property laws, portable report folds, local `EntityManager` (`moonrockz/moon-lander-eventing@0.24.0`), private JSONL host storage, native SQLite report index (`moonbitstack/moonsqlite@0.4.3`), and opt-in Git journal adapter (`moonrockz/eventing-git@0.6.0`) follow this verified target matrix:

| Layer / capability | `native` | `js` | `wasm` | `wasm-gc` |
| --- | --- | --- | --- | --- |
| Pure ledger deciders, projections, publication allowlist/replay core, portable report folds, and JSON codecs (`pkgs/server/workflow_ledger`) | Supported | Supported | Supported | Supported |
| Property-based ledger, link, publication, and report laws (`tests/workflow-ledger-laws`) | Supported | Supported | Supported | Supported |
| Local `EntityManager` (`DiscoveryEntityManager`, `ProjectLinksEntityManager`) parallel activation, restart, and conflict retry (`moonrockz/moon-lander-eventing/actors@0.24.0`) | Supported | Supported | Supported | Compiles (async `entity_manager_test.mbt` excluded on `wasm-gc`) |
| Private outside-Git JSONL store (`JsonlWorkflowLedgerStore`) and server RPCs (`pkgs/server`) | Supported | Not supported (`native+wasm` host store) | Supported (`native+wasm` host store) | Not supported (`native+wasm` host store) |
| Local report index (`SqliteWorkflowLedgerReportIndex` / `PortableWorkflowLedgerReportIndex`) | Supported (`Sqlite` cache + portable verification) | Portable folds directly | Supported (`PortableFold` directly; `rebuild-index` refuses with `AdapterUnavailable`) | Portable folds directly |
| Opt-in Git journal publication adapter (`moonrockz/eventing-git@0.6.0`) | Supported (`NativeEventingGitJournal`) | Not supported | Refuses with `AdapterUnavailable` and zero fallback writes (`UnsupportedGitJournalAdapter`) | Not supported |
| End-to-end CLI, SQLite index, and two-clone Git journal acceptance suites (`tests/workflow-ledger-acceptance`, `pkgs/server`) | Supported | Not supported (requires native Git/FS) | Local-only & unsupported-target refusal verified | Not supported (requires native Git/FS) |

## Next steps

- [Intent synchronization](intent-sync.md) explains how `mission-control intent` adopts, materializes, and reconciles Ready product intent with OpenSpec and Superpowers.
- [Workflow packs](workflow-packs.md) covers configuring `product-lifecycle-v1` and `refine -> deliver` exit gates.
- [Record and audit domain terms](domain-terms.md) explains how Mission Control keeps `Workflow ledger`, `Discovery`, `Intent handoff`, `Effort`, `Work item`, `Campaign`, and `Live run` distinct in `.mission-control/dictionary/`.
