# Design

## Context

The product lifecycle pack moves from intake through exploration and refinement to delivery, release and improvement. The dictionary defines a workflow as a definition, a work item as what moves through it and a live run as a durable execution outside Git. The existing factory branch validates change-specific paths. The [proposal](proposal.md) adds a separate history of selected facts.

## Goals / Non-Goals

**Goals** — Find why a team delivered a particular revision, follow one decision across repositories and keep useful history available after a campaign closes.

**Non-goals** — The ledger never authorizes a transition, replaces an OpenSpec change or alters a live run. The issue, PR, immutable run audit, intent documents and factory evidence retain their current responsibilities.

## Decisions

### TERM-1. Link the work without changing the execution tree (Call)

A researcher records the idea of offline search. It can remain a discovery, be deferred or become product intent. Give the discovery an identity before a document exists. When adopted, link it to the existing portable intent identity and its exact revision. Keep the original reason even if no change follows.

Use the dictionary meanings of campaign, workflow, live run, work item and artifact. An effort is a proposed planning group with a stable identity. An epic, sprint, spree or feature push can classify a group. These labels imply no new gate or automatic schedule. An existing campaign retains its identity when used for grouping. A campaign can have more than one run. Review these proposed terms against the dictionary before making them public.

Dictionary review decision (Task 1.1): recorded `Workflow ledger`, `Discovery`, `Intent handoff`, and `Effort` in `.mission-control/dictionary/local.ttl`. `Intent handoff` (`local:intent-handoff`) is named distinctly from the existing trigger `Handoff` (`local:handoff` in `delivery-model.ttl`). `Work item` (`delivery:WorkItem`), `Campaign` (`factory:campaign`), and `Live run` (`delivery:LiveRun`) keep their existing definitions and remain distinct from `Effort` and `Discovery`.

Use explicit typed relationships with producer, observation time, source revision, effective time when known and correction history. Qualify identifiers by project and source. A reference to PR 12 includes the forge and repository. A group can span repositories through approved references without importing private data or inferring read access. Count distinct identities across paths. The existing parent rules still apply to live runs. A single parent tree for all links would lose overlapping memberships.

### INT-1. Offer a revision for delivery (Call)

Revision 3 of offline search passes the applicable ready gate. Record the portable intent URI, revision digest, workflow digest, decision, producer and evidence references. Reuse the intent adapter's exact-byte token for the source check. Recheck the revision and gate under the existing source coordination rules before recording the handoff. Imported observations never bypass that check. If the source changes after acceptance, mark the historic decision as applying to revision 3 only.

The search campaign delivers revision 3 through a library change and a CLI change. A new revision 4 adds ranking. The delivery report still points to revision 3. The backlog lists revision 4 once it is ready. A new observation after release links a battery complaint to the release and begins exploration again. A merge alone cannot prove that offline search achieved its goal.

See the [ledger contract](specs/app/workflow-ledger/spec.md) and [data paths](#data-paths).

#### Data paths

```mermaid
flowchart LR
  I[Discovery and intent revisions] --> D[Local decision and observation streams]
  R[Private live runs] -->|Selected facts| D
  F[Factory evidence and forge references] --> D
  D --> P[Publication preview]
  P -->|Explicit selection| G[Workflow journal branch]
  G -->|Verified prefixes| V[Published projections]
  D --> L[Private projections]
  V --> H[Historical report]
  A[Verified archives] --> H
```

### PUB-1. Share only approved facts (Call)

Keep local records in private project storage outside repositories. Use Eventing stores and scoped Moon-Lander entity managers for local decisions. Serialize by stream, keep linking decisions in a single owning stream and recheck referenced versions. Use the existing live run APIs for execution. A local fact has a stable ID. Re-observing the same source revision is idempotent. A correction names the earlier fact and preserves provenance.

Use a separate opt-in orphan branch, proposed name `workflow-ledger`. The existing `factory-ledger` tree rejects unknown paths. Sharing that branch would require all existing consumers to upgrade together. Leave its schema and synchronization unchanged.

Build a new export record from an allowlist of safe fields. A local draft, raw execution event, environment value, prompt, private path or unrestricted diagnostic never passes through wholesale. Preview the exact selection, destination and digest. Bind confirmation to that digest and permission scope. Refuse changed inputs. Preserve an explicit mapping from the export ID to its local source for idempotent retries. Local-only records stay outside Git. Publish a self-contained stream of selected facts with its own versions, so unpublished local events create no gaps.

Use the proposed Eventing Git journal for remote exchange. Published batches are authoritative for shared reports. Same-stream conflicts require a domain decision. Only independent observations with satisfied references can be automatically reconciled. An offline acceptance never establishes shared readiness. A lost response is resolved by looking up the export ID. Show unconfirmed and conflicting work separately. Keep forge and issue updates manual.

### IDX-1. Make reports reproducible (Call)

Use an application-owned local SQLite index with separate access scopes for private and published views. Key rows by project, source, identity and revision. Index both ends of each typed link. One refresh transaction writes derived rows, processed identities, source coverage and a projection schema version. Use an ordered store position for each local journal that supplies one. Use the verified Git revision and per-stream digests for published facts. Never compare these clocks numerically. Rebuild into a new index and switch only after verification if lineage or projection schema changes.

Offer CLI reports for ready intent, progress by group, release outcomes and history, in text and versioned JSON. Include filters, coverage, last verified source and pending conflicts. Keep the portable folds usable without SQLite. Missing inputs produce an explicit incomplete result. A dashboard may consume these contracts later. See [history requirements](specs/app/workflow-history/spec.md).

### ARC-1. Keep decisions longer than attempts (Call)

The campaign closes while ranking stays open. Completion records a disposition. An independent archive preview evaluates each subject against policy, open dependencies, obligations and holds. A closed campaign can link to a later revision without closing that revision. A withdrawal can be archived without a PR. No retention period is implied by a merge.

| Stage | Visible behavior | Retained information |
| --- | --- | --- |
| Active | Included in current work | Events, links and progress |
| Completed | Available for retrospective | Full detail and recorded disposition |
| Archived | Excluded from the default active list | Verified summary and retained source |
| Locally compacted | Historical queries use the summary | Summary, source locator and recoverable detail elsewhere |

For offline search retain decisions and reasons, revision 3, workflow digest, evidence references, both PR identities, timestamps, outcome, missing evidence, counts and metric inputs. Bind the summary to the exact vector of covered stream prefixes, projection schema and retained source digests. Keep identities needed for distinct counts. Adding per-group totals would double count a PR linked twice. Snapshots accelerate recovery of a writer. They cannot replace these reports.

Verify a trial rebuild against the complete supported reports before evicting any duplicate detail. Require a retained copy outside the eviction set and recheck holds under lock. On failure keep the previous index and detail. A later correction overlays the sealed prefix once. A report that needs individual attempts must restore them or identify the missing coverage. A local-only idea can have a summary while its sole copy stays intact. Removing cached data does not shrink reachable Git history.

### LINK-1. Keep linked data optional (Call)

Store typed relationships and stable references. A later RDF projection could expose provenance from intent through a release without making RDF the journal format. Keep vocabulary, mapping and OKF policy with the product. The existing `moonrockz/rdf` module is an independent extraction candidate. Moving OKF would also involve MDC, EARS, numerics, Rego and resource dependencies. Require a separate consumer and release plan before moving either package. Neither move blocks these proposals.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A report exposes private data | Build public rows only from the verified published source. Test an export with private canaries. |
| Two offline decisions conflict | Preserve both proposals, show the last shared decision and request reconciliation. |
| A cold index takes too long | Measure fresh rebuild, incremental update and archived reads on the same fixture. |
| Database and adapter target sets differ | Bind Git and SQLite only in supported native hosts. Exercise portable rules on all four targets. |

## Migration Plan

1. Start with an isolated offline search fixture. Record one handoff and one outcome before enabling real publication. Compare with existing intent and run views.
2. Enable an explicit native pilot per project. Pin compatible released versions of the two upstream libraries. Test two clones and a rebuild from an empty index. Preserve existing issue recording and factory checks.
3. Enable archive preview before allowing local eviction. To roll back, disable the new commands and jobs, keep pending exports and the shared branch, and retain private sources. No automatic import of old comments or destructive backfill.
4. A future PostgreSQL deployment can supply its own store and projection sink. Cloud databases and permanent retention changes require separate proposals.

See [implementation tasks](tasks.md).
