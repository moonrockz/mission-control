# Design

## Context

The [proposal](proposal.md) follows a maintainer who reports a missing calendar
reminder. Today displays actor-filtered rows from configured work sources.
Its GitHub assignment reader can omit an unassigned issue. A queue row can
disappear when an assignment changes. The existing `WorkItemRef` can identify
work independently of a live run.

The [workflow ledger](../../../../docs/guides/workflow-ledger.md) records a
discovery, revisions and a verified handoff. General relationships and reports
remain open in [ledger story 2](../2026-12-15-add-workflow-ledger/tasks.md). This slice
can use a local reference to a handoff without waiting for those reports.

## Goals / Non-Goals

**Goals**

Follow one issue in one registered project workspace from inspection to a
verified result. Every write has a visible owner and a recovery path.
The [acceptance scenarios](specs/app/work-intake/spec.md) cover each stop.

**Non-Goals**

Keep source access read-only. Leave Today, the meaning of Ready, the live
run hierarchy and the factory's authority over evidence unchanged. The first
delivery uses a single bundle and change in the same workspace.

## Decisions

### CLI-1. Inspect one issue

The maintainer pastes the URL for issue 42. The [journey](#issue-42) uses
illustrative scores. A score has no effect on a workflow gate.

#### Issue 42

```mermaid
journey
    title From a GitHub issue to verified delivery
    section Intake
      Inspect the issue: 4: Maintainer
      Track the issue: 5: Maintainer
      Draft product intent: 3: Maintainer
    section Delivery
      Refine the intent: 3: Maintainer, Engineer
      Create an OpenSpec change: 4: Engineer
      Deliver the fix: 4: Engineer
    section Verification
      Check the result from the original work item: 5: Maintainer
```

These are proposed commands. Use the existing project and workspace resolution,
permission checks, typed server requests and text or versioned JSONL replies.
The example assumes the current project has one workspace.

```shell
mission-control work inspect https://github.com/example/calendar/issues/42
mission-control work track https://github.com/example/calendar/issues/42 --expect ISSUE_ID
mission-control work list
mission-control work show ITEM
```

The GitHub adapter accepts an HTTPS github.com issue path with two repository
components and a positive issue number. Reject other hosts, extra components,
query strings and fragments before any read. Use typed arguments through a
single-issue read capability on the GitHub adapter. Follow the pure inquiries
in `pkgs/server/core/github.mbt`. Keep existing implementations of the public
`GitHubSource` trait source compatible. Use a narrow companion trait implemented
by `GhCliSource` and a recorded fixture. The proposed adapter requests the
[individual issue](https://docs.github.com/en/rest/issues/issues#get-an-issue)
with [gh api](https://cli.github.com/manual/gh_api) and explicit
`--hostname github.com --method GET`. Build the endpoint from validated
components only. Reject responses with a `pull_request` field, a missing
issue ID, an unexpected repository or number, or an invalid response.
Use a fixed projection of the issue's opaque `node_id`, repository URL,
canonical link, number, title, state and pull request marker. Preserve the
node ID as text. The proposed `--expect` value identifies this source.

The current `tool_refusal` in `pkgs/server/machine.mbt` rejects this request.
Add exactly one read operation for the validated owner, repository and
positive number with a fixed host, method, argument order, endpoint and
projection. Require empty standard input and bounded text output. Test
production dispatch with a local fake `gh`. A fixture at the provider layer
alone would miss a refusal at the machine boundary.

An assignment search would miss this report. Explicit inspection needs no
Today configuration. A preview contains only display fields and the provider
identity. Check the identity with another read on confirmation. A changed
title is a new observation of the same issue. A different identity needs
a new preview. Treat all text as data and omit bodies and comments.

### WRK-1. Save the issue once

The maintainer tracks the issue. A local write succeeds and the reply is
lost. A repeated request must find the same item even after a restart.
The [retry](#retry-after-a-lost-reply) is the first executable test.

#### Retry after a lost reply

```gherkin
Feature: Track a GitHub issue

  @issue-delivery.track @R1
  Scenario: Retry after the first reply is lost
    Given I tracked issue 42 from "example/calendar" in this workspace
    And the reply was lost after the work item was saved
    When I track the same issue again
    Then I receive the original work item
    And exactly one work item tracks that issue in this workspace
```

Bind R1 with MoonSpec and test the same rule directly with generated retries.
Both checks must detect an extra item even when the original ID is returned.
This example is unverified until the checks run.

Within one Mission Control instance, use `WorkspaceRef` (project and
workspace) plus provider, host, kind and provider-issued issue ID as the
uniqueness key. Two base folders have independent stores. A different
workspace identity after relocation is a separate scope. Store the canonical
URL and repository number as display fields. A moved issue keeps its item
when inspection at the new URL returns the same provider ID. A reused URL
with a new ID cannot redirect the earlier item.

Add a small private project store outside Git, following the containment and
locking rules in `pkgs/server/workflow_ledger_store.mbt`. Use one versioned
record per key. Under the project lock, read or create a record with a local
`WorkItemRef` and a bounded snapshot. Commit by atomic replacement before
replying. Concurrent processes must share the lock. Compare the full key
on every lookup. Never infer identity from a title or a filename alone.
List and show read local records even offline. If a retry cannot contact
GitHub, use local list and show to recover the saved identity. Never write
from a failed lookup.

Tracking alone creates no discovery. The maintainer may decide the reminder
problem needs no product change. A discovery created on inspection would
place that decision in the product backlog too soon.

### INT-1. Choose product intent

The maintainer asks for a proposed Draft.

```shell
mission-control work promote ITEM --bundle BUNDLE --slug fix-reminders \
  --producer pm:maya --rationale "Recover missed reminders"
```

Preview the destination and all fields. Validate the title, producer,
rationale, URL and slug with their destination types before reserving
anything. For a title longer than the ledger limit of 160 characters, allow
an explicit `--title` override and a new preview. Keep the original on the
work item. Bind the digest to the item, workspace, destination, contents
and expected file state. Repeat the command with `--apply --plan-digest DIGEST`
to approve the preview. Write only to a user-selected,
writable bundle after normal containment and write checks. Create a valid
Draft from the reviewed title, rationale and source link. The user chooses
what leaves private storage.

Reserve one discovery ID and one destination on the work record. Store the
approved input and expected Draft digest before effects. Use the existing
ledger discovery command and record the canonical URL as its source.
Create the file only if absent and record the link. On retry, compare the
reserved discovery, file and digest before resuming. Report the last durable
step on failure. A conflicting destination or a different promotion plan
requires review. A completed retry returns the existing link and preserves
later edits. Independent stores cannot commit together, so each step is
conditional and repeatable.

The team refines the Draft in the bundle. Use existing `ledger revise` and
`ledger handoff` with the linked discovery and local document path. The
existing gate checks the actual workflow and source. GitHub closure cannot
supply this decision.

### DEL-1. Create the change and return to its evidence

The engineer requests one change.

```shell
mission-control work materialize ITEM --revision 3 --slug fix-reminders \
  --capability calendar/reminders --require-check test
```

A discovery is project-wide. A later revision can name a different source.
Compare the active discovery, current revision, reserved workspace, document
path, portable identity and exact source digest with the handoff. Reject a
different source even if its bytes match. Check the effective workflow
digest and the live gate again. A handoff alone does not authorize delivery.

For fresh publication acquire canonical workspace and intent index locks
first, then the ledger project lock. Re-read the selected facts under
these locks. Hold them through [OpenSpec publication](../../../../docs/guides/intent-sync.md).
Extract the existing locked operation for reuse. Never call a command that
reacquires a held lock. Reserve the work operation before this sequence
and release the work lock before waiting. Persist a plan under its reservation
with a conditional update. No writer may acquire the other locks while
holding the work lock. A racing revision either wins first and stops this
publication or follows it without rebinding the change.

Reserve the target, handoff and planned output digests before publication.
Also reserve a fresh factory
stream ID, the selected required checks and the local factory store in this
workspace. Refuse an occupied stream. Keep these values fixed on retries. Include intent sync metadata in
the expected post-write bytes. This distinguishes publication's own metadata
update from a user edit. Repair an interrupted link only when the planned
files and portable back-link match. A mismatch stops recovery. Never repeat
a successful write or move the link when revision 4 appears.

Store the handoff reference, workspace, OpenSpec slug, portable intent URI
and output identities on the item. This narrow link can later feed ledger
relationships. Do not copy the ledger or start a run.

### EVD-1. Verify before closing the factory record

The engineer uses the reserved stream ID from the materialization result.
For the first slice, use only the workspace's existing local factory layout
(`--storage local`, default path `.dev/factory`). A reused OpenSpec slug is
insufficient to identify a delivery. Never search other stores for a match.
The proposed walkthrough uses the [factory commands](../../../../docs/guides/factory-ledger.md)
in the same workspace.

```shell
mission-control-tools factory open "$STREAM" --storage local --base-branch main \
  --openspec-change fix-reminders --require-check test
```

Deliver the change through the normal repository workflow. After merge, check
out the exact merged commit in the same workspace. Run the required checks
on the clean tree. For a successful test, record the actual result before
closing the stream. Use the full merge commit ID for both commands.

```shell
mission-control-tools factory record-evidence "$STREAM" --storage local \
  --evidence-id ev-test --check test --kind behavioral --revision "$MERGE" \
  --outcome passed --command "mise run test"
mission-control-tools factory close "$STREAM" --storage local --merged "$MERGE"
mission-control work show ITEM
```

Closure is terminal. If the record closed before the matching checks, it
remains unverified. A branch pass cannot prove a later squash merge.

The server needs a scoped read adapter. Add the existing
`moonrockz/mission-control-factory` dependency to the server. Follow
`apps/tools/factory_host.mbt` for containment, locking, manifest checks,
decoding, owner policy and stream validation. Use the same input digest rules
as `apps/tools/factory_inputs.mbt` without overrides. Read validated events
because the brief omits the opening slug and tested revisions. Test parity against the
tools. Do not initialize a store, fetch, switch branches or edit it on read.

Match the workspace, repository, reserved stream, opening slug and exact
nonempty required-check set. Show merge or abandonment separately from
GitHub state. Resolve the merge and tested revisions to full Git commit identities
in the bound repository. Reject short or ambiguous identifiers and mutable
names as proof. Require a clean checkout of the recorded merge and the latest
evidence for each required check at that full revision. Use the factory's
`evaluate_check` against independently computed inputs. Only all Fresh
results qualify. Name the check, tested revision and evidence ID. A later
checkout retains historical results but cannot assert current verification.
Report a matching failure as failed. Missing, ambiguous, stale or inaccessible
evidence leaves verification unknown. Never infer proof from an issue closure.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A private issue title reaches a shared bundle | Show the proposed text and destination before the explicit write. Omit issue bodies. |
| A crash leaves a partially promoted item | Persist the reservation first. Compare each effect and expose conflicts. |
| A squash merge has a different revision from the tested branch | Run checks on the actual merge before closing the stream. |

## Migration Plan

Add commands and private records only. Do not backfill Today or change
existing ledger streams. An older client can ignore the new store. On
rollback retain the records, product documents and changes. Never undo
reviewed edits or send a compensating write to GitHub.
