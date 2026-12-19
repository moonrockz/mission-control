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

Once delivery starts across multiple repositories or overlapping planning groups, record effort groups, typed links, observations, and corrections in the project's single owning link stream (`g_links`). Linking a live run to an **effort** (epic, sprint, spree, campaign, workstream, or [a kind of your own](#use-your-own-kinds-of-effort)) never alters that live run's execution parent.

### Register overlapping planning groups and link two repositories

```shell
# Register overlapping effort groups
mission-control ledger effort epic-search --effort-kind epic --title "Offline Search Epic" --producer pm:alex --rationale "Multi-quarter search initiative"
mission-control ledger effort sprint-14 --effort-kind sprint --title "Sprint 14" --producer pm:alex --rationale "Current sprint commitment"
mission-control ledger effort search --effort-kind workstream --title "Search" --producer pm:alex --rationale "All work on search"
mission-control ledger effort camp-offline --effort-kind campaign --title "Offline Search Campaign" --producer pm:alex --rationale "Shared library and CLI delivery"

# Connect the shared campaign into both the epic and sprint, and both into the workstream
mission-control ledger link l-camp-epic --from effort:campaign:camp-offline --to effort:epic:epic-search --relation contributes-to --producer pm:alex --rationale "Campaign belongs to search epic"
mission-control ledger link l-camp-sprint --from effort:campaign:camp-offline --to effort:sprint:sprint-14 --relation contributes-to --producer pm:alex --rationale "Campaign active in Sprint 14"
mission-control ledger link l-epic-search --from effort:epic:epic-search --to effort:workstream:search --relation contributes-to --producer pm:alex --rationale "The epic is work on search"
mission-control ledger link l-sprint-search --from effort:sprint:sprint-14 --to effort:workstream:search --relation contributes-to --producer pm:alex --rationale "Sprint 14 is work on search"

# Link two live run attempts and two PR #12s in distinct repositories
mission-control ledger link l-run1-camp --from run:run-1 --to effort:campaign:camp-offline --relation executes-for --producer ci:runner --rationale "Library attempt"
mission-control ledger link l-run2-camp --from run:run-2 --to effort:campaign:camp-offline --relation executes-for --producer ci:runner --rationale "CLI attempt"
mission-control ledger link l-run1-pr --from run:run-1 --to pr:github.com/acme/search-lib#12 --relation produces-artifact --producer ci:github --source github.com --rationale "Library PR #12"
mission-control ledger link l-run2-pr --from run:run-2 --to pr:github.com/acme/search-cli#12 --relation produces-artifact --producer ci:github --source github.com --rationale "CLI PR #12"
```

Querying `mission-control ledger links --effort search` deduplicates across overlapping paths while distinguishing repositories: `search` reports **2 distinct runs** and **2 distinct PRs** (`github.com/acme/search-lib#12` and `github.com/acme/search-cli#12`). Removing a link with `mission-control ledger unlink` excludes it from active counts while preserving both creation and removal facts in history.

> [!NOTE]
> The kind `feature-push` accepts no new effort. Use `epic` or `campaign` for the
> work, and a [milestone](planning.md) for the result. Efforts of this kind from
> earlier versions stay in the ledger, and you can still link work to them.

### Link work to a milestone

A campaign, a work item, a pull request or a release can contribute to a
milestone. The milestone is a document, so its `id` must exist before the link:

```shell
mission-control ledger link l-camp-beta --from effort:campaign:camp-offline --to milestone:search-beta --relation contributes-to --producer pm:alex --rationale "The beta needs the offline index"
mission-control ledger observe --observation outcome --subject milestone:search-beta --status achieved --summary "Two teams search offline" --producer pm:alex --rationale "Checked each condition"
```

[Roadmaps and milestones](planning.md) shows the documents, the view and the
command `mission-control planning list`. A milestone in the shared journal has
only its `id`. The path and the text of its document stay in the repository.

> [!WARNING]
> Mission Control v0.18.0 and earlier cannot read a ledger or a shared journal
> that has a milestone or a workstream. Update Mission Control for each person who
> uses the project before you record the first one.

### Use your own kinds of effort

A team can give a kind of effort its own name. Declare the name as a subclass of
`mc:Effort`, or of a built-in kind such as `mc:Epic`.

1. Create the file `.mission-control/dictionary/efforts.ttl` in the main folder
   of the project:

   ```turtle
   @prefix mc: <urn:mc:vocab#> .
   @prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
   @prefix acme: <https://acme.example/terms#> .

   acme:DiscoveryTrack a rdfs:Class ;
     rdfs:label "Discovery Track" ;
     rdfs:subClassOf mc:Effort .
   ```

2. Register an effort with the label, and link work to it:

   ```shell
   mission-control ledger effort E1 --effort-kind "Discovery Track" --title "Offline Search" --producer pm:alex --rationale "Find out what field engineers need"
   mission-control ledger link l-track --from work:bead-1 --to "effort:Discovery Track:E1" --relation contributes-to --producer pm:alex --rationale "First interview"
   ```

3. Show the efforts:

   ```shell
   mission-control ledger links
   ```

   The list has the line `[Discovery Track] E1 (Offline Search)  work_items=1`.

You can also write the IRI of the kind, as in
`effort:https://acme.example/terms#DiscoveryTrack:E1`. The last colon divides
the kind and the identifier.

- If no file declares the kind, the ledger refuses the registration and names
  the kinds that it accepts.
- The ledger records the IRI, the label and the nearest built-in kind at the
  registration. Old efforts keep their kind when you change or remove the
  declaration.
- Each link and each observation must give the kind of the registration. The
  ledger accepts the recorded label, the current label and the IRI. It refuses
  another kind, also for a built-in kind.
- Declarations come from the main folder of the project. A declaration that is
  only in a worktree has no effect on the ledger.
- The ledger does not publish a kind whose IRI or label has a local path. The
  preview names the effort and the reason `PrivatePath`.

> [!WARNING]
> Mission Control v0.18.0 and earlier cannot read a ledger or a shared journal
> that has a declared kind. They report a corrupt event. Update Mission Control for each person who uses the
> project before you register the first one.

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

Configure `[state_store]` (recommended consolidated orphan branch `__mission-control__`) or legacy `[workflow_ledger]` in the repository's `mission-control.toml` (or `.config/mission-control/config.toml`):

```toml
[state_store]
enabled = true
branch = "__mission-control__"
```

Legacy repositories with an explicit `[workflow_ledger]` branch continue working unchanged when `[state_store]` is not enabled:

```toml
[workflow_ledger]
enabled = true
branch = "workflow-ledger"
```

| Setting | Default | Rule |
| --- | --- | --- |
| `enabled` | `false` | Publication stays disabled until explicitly set to `true`. All read commands remain local-only when disabled. |
| `branch` | `"__mission-control__"` (`[state_store]`) or `"workflow-ledger"` (legacy `[workflow_ledger]`) | Must be `1..128` ASCII letters, digits, `-`, or `_`, starting with an ASCII letter or `_`. Reserved primary and factory branches (`factory-ledger`, `main`, `master`, `HEAD`, `develop`, `trunk`) are always refused case-insensitively, an empty `branch = ""` fails closed, and enabling `[state_store]` alongside a disagreeing `[workflow_ledger].branch` fails closed with `ConflictingJournalBranchConfig`. See [Consolidated out-of-band state store](state-store.md). |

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
- **Read commands never publish:** `ledger show`, `ledger list`, `ledger links`, `ledger check`, `ledger publish preview`, and `ledger publish status` never write to Git refs, remote branches, or external issues.

Use `--format jsonl` to read versioned `workflow.ledger_publication_preview` and `workflow.ledger_publication_status` records (`v 0.1.0`); see the [preview schema](../../apps/cli/schemas/workflow.ledger_publication_preview/0.1.json) and [status schema](../../apps/cli/schemas/workflow.ledger_publication_status/0.1.json).

### Rollback and pausing publication

Because your private outside-Git workflow ledger store remains the local source of truth and publication never modifies `main` or `factory-ledger`, rolling back or pausing shared publication is non-destructive:

1. **Inspect any pending or conflicted batches first:** run `mission-control ledger publish status --format jsonl` and save the output if you want an audit record of unpushed local batches.
2. **Disable opt-in publication:** set `enabled = false` under `[workflow_ledger]` in `mission-control.toml` (or remove the `[workflow_ledger]` section). Immediately afterward, `ledger show`, `ledger list`, and `ledger links` continue working locally (`LocalOnly`), while `ledger publish preview|confirm|sync` refuse with `JournalNotConfigured` and perform zero Git writes.
3. **Preserve history for audit:** leave the existing `workflow-ledger` branch (and any remote copy on `origin`) intact rather than force-pushing or rewriting it. Other clones retain their private outside-Git stores and can resume reading locally without data loss.
4. **If retiring an experimental journal branch entirely:** only after every collaborator has disabled `[workflow_ledger]`, archive or tag the branch tip (`git tag archive/workflow-ledger origin/workflow-ledger`) before deleting the remote branch so historical receipts remain verifiable.

## Check the private records

An editor, a full disk or a synchronization tool can damage a file of the
ledger. Mission Control then stops and names the first damaged record. To see
all of them, run the check:

```shell
mission-control ledger check
```

In this example, half of the line of record 12 is gone:

```text
The private ledger of search has 1 problem. 39 records are readable.

Links, record 12: damaged
  Where: line 12 of g_links--64a0e6cccd0f6004.jsonl
  Cause: the line stops in the middle of the record
  Text: {"v":1,"global_position":12,"stream_id":"g_links","stream_version":12
  Choices: restore the record, if the project published it
           set the record aside, so that the other records stay readable
```

The check reads all private ledger files of the project and changes none of
them.

| The check says | What it means |
| --- | --- |
| damaged, missing | The record is not readable, or no line has its position. |
| there two times, in a wrong place | The record is good. Only its line is wrong. |
| two different records with one position | Two lines say that they are the same record. |
| possibly from a newer version of Mission Control | Update Mission Control first. The record is probably good. |
| unfinished write | A process stopped while it wrote. The record was never saved. The next read removes this part and keeps a copy. |

> [!CAUTION]
> Do not delete a damaged line by hand. The records after it would have wrong
> positions, and Mission Control could not read them.

### Use the check in a script

The exit code is 0 when all records are good. It is 1 when a record is damaged
or possibly newer. Use `--format jsonl` to read one versioned
`workflow.ledger_check` record; see the
[check schema](../../apps/cli/schemas/workflow.ledger_check/0.1.json). The check
also lists previous repairs with their identifier, time, producer, and saved
copy folder.

### Repair damaged private records

For the full web UI walkthrough, automatic repair rules, read-only agent assistance, and worked terminal example (including stopping an earlier server first), see [Repair damaged ledger records](damaged-records.md).

Preview the repair plan first. The preview changes no file, shows the planned
choices, projected post-repair links, outcomes, and discoveries, and prints the
exact confirmation command with its SHA-256 digest:

```shell
mission-control ledger repair preview --producer pm:alex
```

Override the choice for one finding with `--choice TARGET=ACTION` (for example
`--choice g_links--64a0e6cccd0f6004.jsonl:12=set-aside`,
`--choice g_links--64a0e6cccd0f6004.jsonl@12=restore`,
`--choice g_links--64a0e6cccd0f6004.jsonl:12=keep:13`, or
`--choice manifest.json=rebuild`). Then run the confirmation command printed by
the preview with the same choices and `--digest`:

```shell
mission-control ledger repair confirm --digest sha256:... --producer pm:alex
```

Before changing any file, Mission Control acquires the project and store locks,
recomputes the digest against the current files and local shared records, saves
immutable before-copies and `plan.json` under `repairs/<repair_id>/`, replaces
each file atomically (`publication_receipts.json` last), and verifies the new
bytes on disk. If any file or shared record changed since the preview, `confirm`
changes nothing, reports that the preview is old, and exits with 1.

To restore the original bytes after a repair (as long as no new record was
written to the affected files), find the repair identifier in `ledger check` and
run:

```shell
mission-control ledger repair undo <repair_id> --producer pm:alex
```

Use `--format jsonl` on `ledger repair preview`, `confirm`, and `undo` to read
versioned `workflow.ledger_repair_preview`, `workflow.ledger_repair_confirm`,
and `workflow.ledger_repair_undo` records; see the
[preview schema](../../apps/cli/schemas/workflow.ledger_repair_preview/0.1.json),
[confirm schema](../../apps/cli/schemas/workflow.ledger_repair_confirm/0.1.json),
and [undo schema](../../apps/cli/schemas/workflow.ledger_repair_undo/0.1.json).

## Build local reports and inspect history

Mission Control derives four read-only workflow history reports from the private outside-Git workflow ledger store and, when configured, the published Git journal branch. Report queries never publish, never push or fetch `origin`, and never modify Git references, the factory ledger, live runs, or external issue trackers.

### Report commands

```sh
# Ready backlog, handed-off revisions, blockers, and unresolved decisions
mission-control ledger report handoffs --format text
mission-control ledger report handoffs --discovery offline-search --format jsonl

# Effort progress with cross-group deduplication and multi-path attribution
mission-control ledger report progress --effort search --format jsonl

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

- **Cross-group deduplication:** When a pull request, work item, live run, or artifact contributes to a parent effort through multiple overlapping sub-efforts (for example, both `camp-lib` and `camp-cli` feeding `search`), the parent counts each identity once (`distinct_pr_count`, `distinct_work_count`, `distinct_run_count`, `distinct_artifact_count`) and lists every contributing path under `paths`.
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

## Retention, verified archiving, local compaction, and recovery

Workflow retention is opt-in and independent of pull request merges or live run completion. Without an explicit `[workflow_ledger.retention]` policy, Mission Control never archives or evicts any local detail (`NoPolicy`).

### Retention stages

Every discovery and effort follows four distinct stages tracked in the project's private `g_retention` stream:

1. **`Active`:** Ongoing work. Merging a pull request never moves an effort or linked intent out of `Active`; record an explicit completion disposition with `mission-control ledger archive complete` when the work is finished.
2. **`Completed`:** Finished with an explicit disposition (`Delivered`, `Withdrawn`, `Deferred`, `Cancelled`, or `Superseded`), or a discovery withdrawn via `ledger withdraw`. All local detail remains available.
3. **`Archived`:** A versioned, digest-verified summary (`archive_schema_version = 1`) is sealed into `g_retention` with identity, disposition, decisions, rationale, revision links, workflow digests, evidence references, deduplicated PR/run/work/release counts, outcomes, missing evidence, covered stream prefixes, and retained source locators.
4. **`LocallyCompacted`:** Recoverable local execution-attempt detail (`local_detail/<archive_id>.json`) has been evicted **only** after verifying a retained source outside the eviction set and verifying exact report equivalence across a trial rebuild.

### Configuring retention policy

Add `[workflow_ledger.retention]` to `mission-control.toml` (or override locally in `mission-control.local.toml`):

```toml
[workflow_ledger.retention]
allow_archive = true
allow_local_compaction = true
allow_withdrawn_without_delivery = true
min_completed_age_ms = 0
scopes = ["private", "published"]
detail_classes = ["summary-only", "local-attempt-detail"]
```

When `[workflow_ledger.retention]` is absent, `ledger archive preview` reports `policy_configured = false` and `NoPolicy`, and `confirm` and `compact` refuse while leaving all local detail intact.

### Archiving, compacting, and restoring an effort

```sh
# 1. Record explicit completion disposition (merges alone never archive an effort)
mission-control ledger archive complete \
  --effort camp-lib \
  --disposition delivered \
  --producer pm:alex \
  --rationale "Library campaign delivered"

# 2. Optional: place or release a named retention hold
mission-control ledger archive hold place hold-audit \
  --effort camp-lib \
  --producer legal:pat \
  --rationale "Hold until quarterly audit finishes"

mission-control ledger archive hold release hold-audit \
  --effort camp-lib \
  --producer legal:pat \
  --rationale "Audit complete"

# 3. Preview eligibility, blockers, and digest (strictly read-only; mutates nothing)
mission-control ledger archive preview \
  --effort camp-lib \
  --scope private \
  --detail-class local-attempt-detail \
  --format jsonl

# 4. Seal the verified archive summary and write an immutable retained snapshot
mission-control ledger archive confirm \
  --effort camp-lib \
  --scope private \
  --expected-digest sha256:<preview-digest> \
  --retain-snapshot \
  --format jsonl

# 5. Re-preview compaction eligibility and compact recoverable local detail
mission-control ledger archive preview \
  --effort camp-lib \
  --scope private \
  --detail-class local-attempt-detail \
  --format jsonl

mission-control ledger archive compact <archive-id> \
  --detail-class local-attempt-detail \
  --expected-digest sha256:<compaction-preview-digest> \
  --format jsonl

# 6. Inspect sealed summary, late corrections, and detail availability
mission-control ledger archive show <archive-id> --include-attempts --format jsonl

# 7. Restore compacted local detail later from the verified retained source
mission-control ledger archive restore <archive-id> --format jsonl
```

### Retention blockers, limits, and recovery guarantees

- **Named blockers on preview:** `ledger archive preview` never mutates state and names every applicable blocker: `NoPolicy`, `NotCompleted`, `OpenChildEffort`, `LinkedIntentInRefinement`, `UnresolvedEvidence` (discrepancies, failed runs, or running runs), `UnresolvedConflict`, `PendingExport`, `ActiveHold`, `MinimumAgeNotMet`, `NoRetainedSource`, `RetainedSourceMismatch`, or `TrialRebuildDiverged`.
- **Withdrawn ideas without delivery:** When `allow_withdrawn_without_delivery = true`, a withdrawn discovery can be archived directly; its sealed summary preserves its rationale and source references with zero deliveries.
- **Immutable sealed summaries with late corrections:** Corrections recorded after an archive is sealed never mutate the sealed summary or its `summary_digest`. Instead, `ledger archive show` returns the original summary alongside `late_corrections`, overlaying each post-archive correction once.
- **Strict retention limits (`remote_storage_reclaimed = false`):** Local compaction removes **only** recoverable local attempt detail under `<ledger_dir>/projects/<project>/local_detail/`. Authoritative private event streams (`d_*.jsonl`, `g_links.jsonl`, `g_retention.jsonl`), Git history, live run audit records, and required factory evidence are never deleted or rewritten. Every compaction report explicitly sets `remote_storage_reclaimed: false` and makes no claim of reclaiming remote or Git storage.
- **Verification before eviction:** Before removing local detail, `ledger archive compact` re-checks the preview digest and policy under the project lock, verifies every retained source byte-for-byte (SHA-256 of `RetainedArchiveCopy` or verified `GitJournal` stream prefix), and runs a trial rebuild verifying exact equivalence across all four reports (`handoffs`, `progress`, `outcomes`, `history`) plus sealed summary distinct counts. Any missing source, hash mismatch (`UnrecoverableInput`), trial divergence (`TrialRebuildDiverged`), or mid-operation failure refuses and leaves local detail intact.
- **Recovery after compaction or lost index cache:** Requesting attempt detail on a compacted archive returns the sealed summary paired with `DetailUnavailable` naming the archive ID, summary digest, and verified retained sources. Run `mission-control ledger archive restore <archive-id>` to verify the retained source hash and restore local attempts. If `reports_index.sqlite` is deleted after archiving and compacting, the next report query or `ledger report rebuild-index` rebuilds equivalent handoffs, progress, outcomes, and history reports from the verified sources.

### Archive JSONL records

| Command | JSONL record key | Primary fields |
| --- | --- | --- |
| `ledger archive complete` | `workflow.ledger_archive_completion` | `project`, `subject`, `disposition`, `producer`, `rationale`, `completed_at` |
| `ledger archive hold` | `workflow.ledger_archive_hold` | `hold_id`, `subject`, `status` (`"Active"` or `{"Released": ...}`), `producer`, `rationale`, `placed_at` |
| `ledger archive preview` | `workflow.ledger_archive_preview` | `project`, `scope`, `detail_class`, `policy_configured`, `candidates` (each with `current_stage`, `disposition`, `active_holds`, `eligibility`, `compaction` (`"Eligible"` or `{"Blocked": ...}`), `preview_digest`), `evaluated_at` |
| `ledger archive confirm` | `workflow.ledger_archive_summary` | `archive_schema_version`, `archive_id`, `project`, `subject`, `scope`, `stage`, `disposition`, `title`, `rationale`, `source_refs`, `revision_links`, `workflow_digests`, `evidence_refs`, `decision_fact_ids`, deduplicated entity arrays & counts, `outcomes`, `missing_evidence`, `covered_prefixes`, `retained_sources`, `summary_digest`, `sealed_at` |
| `ledger archive compact` | `workflow.ledger_archive_compaction` | `project`, `archive_id`, `subject`, `detail_class`, `local_detail_removed`, `retained_sources_verified`, `trial_rebuild_verified`, `remote_storage_reclaimed` (`false`), `scope_note`, `compacted_at` |
| `ledger archive show` | `workflow.ledger_archive_detail` | `summary`, `late_corrections`, `detail_availability` (`"NotRequested"`, `{"Available": ...}`, or `{"DetailUnavailable": ...}`) |
| `ledger archive restore` | `workflow.ledger_archive_restoration` | `project`, `archive_id`, `subject`, `restored_attempts_count`, `verified_source`, `restored_at` |

## Supported target matrix

The workflow ledger domain core, property laws, portable report folds, verified retention and archiving core, local `EntityManager` (`moonrockz/moon-lander-eventing@0.24.0`), private JSONL host storage, native SQLite report index (`moonbitstack/moonsqlite@0.4.3`), and opt-in Git journal adapter (`moonrockz/eventing-git@0.6.0`) follow this verified target matrix:

| Layer / capability | `native` | `js` | `wasm` | `wasm-gc` |
| --- | --- | --- | --- | --- |
| Pure ledger deciders, projections, publication allowlist/replay core, portable report folds, retention evaluation, archive digests, trial-rebuild verification, and JSON codecs (`pkgs/server/workflow_ledger`) | Supported | Supported | Supported | Supported |
| Property-based ledger, link, publication, report, and archive laws (`tests/workflow-ledger-laws`) | Supported | Supported | Supported | Supported |
| Local `EntityManager` (`DiscoveryEntityManager`, `ProjectLinksEntityManager`) parallel activation, restart, and conflict retry (`moonrockz/moon-lander-eventing/actors@0.24.0`) | Supported | Supported | Supported | Compiles (async `entity_manager_test.mbt` excluded on `wasm-gc`) |
| Private outside-Git JSONL store (`JsonlWorkflowLedgerStore`), archive snapshots, local compaction/restoration, and server RPCs (`pkgs/server`) | Supported | Not supported (`native+wasm` host store) | Supported (`native+wasm` host store) | Not supported (`native+wasm` host store) |
| Local report index (`SqliteWorkflowLedgerReportIndex` / `PortableWorkflowLedgerReportIndex`) | Supported (`Sqlite` cache + portable verification) | Portable folds directly | Supported (`PortableFold` directly; `rebuild-index` refuses with `AdapterUnavailable`) | Portable folds directly |
| Opt-in Git journal publication adapter (`moonrockz/eventing-git@0.6.0`) | Supported (`NativeEventingGitJournal`) | Not supported | Refuses with `AdapterUnavailable` and zero fallback writes (`UnsupportedGitJournalAdapter`) | Not supported |
| End-to-end CLI, SQLite index, archive/compaction, and two-clone Git journal acceptance suites (`tests/workflow-ledger-acceptance`, `pkgs/server`) | Supported | Not supported (requires native Git/FS) | Local-only, archive/compaction & unsupported-target refusal verified | Not supported (requires native Git/FS) |

## Next steps

- [Repair damaged ledger records](damaged-records.md) walks through checking damaged private files, repairing in the web UI or terminal, undoing a repair, and asking a read-only agent what was lost.
- [Consolidated out-of-band state store](state-store.md) covers `__mission-control__`, namespace quotas, epoch rollover, and branch rulesets.
- [Intent synchronization](intent-sync.md) explains how `mission-control intent` adopts, materializes, and reconciles Ready product intent with OpenSpec and Superpowers.
- [Workflow packs](workflow-packs.md) covers configuring `product-lifecycle-v1` and `refine -> deliver` exit gates.
- [Record and audit domain terms](domain-terms.md) explains how Mission Control keeps `Workflow ledger`, `Discovery`, `Intent handoff`, `Effort`, `Work item`, `Campaign`, and `Live run` distinct in `.mission-control/dictionary/`.
