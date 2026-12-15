# Design

## Context

At `7fd39b4e`, Mission Control can track an issue or a Discussion and
save Project observations on an issue. A Project needs an existing issue.
A failed GitHub Actions attempt can be the first report of a defect.
It needs its own identity. A Mission Control run still means execution
of a local workflow or work in flight in a repository.

## Goals / Non-Goals

Let Maya save one failure, find it offline and decide if the product
needs a change. Keep the [proposal](proposal.md) in Mission Control.
Leave job diagnosis, automatic monitoring and GitHub mutations out of scope.

## Decisions

### CLI-1. Select one failure

In the [calendar journey](#calendar-journey), the first test for a
reminder at midnight fails. A rerun passes. The score describes Maya's
experience and has no effect on the workflow.

#### Calendar journey

```mermaid
journey
    title Investigate a missed midnight reminder
    section Save the failure
      See the calendar test fail: 2: Maintainer
      Inspect attempt 1: 4: Maintainer
      Track the failure: 5: Maintainer
    section Decide after a passing rerun
      Reopen the original failure offline: 4: Maintainer
      Review the reminder requirement: 4: Maintainer, Engineer
      Approve a Draft: 5: Maintainer
```

Use the existing verbs. The commands below are proposed examples.
Copy the reference from inspection and the item ID from tracking.

```shell
run=https://github.com/example/calendar/actions/runs/9001
mission-control work inspect "$run"
mission-control work track "$run" --expect REFERENCE
mission-control work list
mission-control work show WORK_ID
```

A run ID stays fixed across reruns. The attempt number increases.[^ids]
A run URL selects the latest attempt at each read. If another attempt
starts before confirmation, refuse the old reference. To select the
original failure, inspect and track `"$run/attempts/1"`. Keep the explicit
attempt URL as the source in either case. Do not infer the attempt from
a job, the workflow run number or the commit. Two failed attempts can
have the same commit. Only a separate confirmation saves another item.

### GH-1. Read only the selected attempt

Accept the two HTTPS forms above with the existing repository component
rules. Permit only canonical positive decimal run IDs and attempts in
the signed 64-bit range. Limit the final attempt URL to 256 characters
so that it fits the ledger source reference. Reject credentials, ports,
queries, fragments, extra components and encoded separators. Check local
read access before inspection and read and write access before tracking.

Add a typed reader beside `IssueSource`. Use the run or attempt GET
endpoint with Actions read access.[^rest] Build one argument vector for
`gh` and reconstruct it at the machine boundary. The endpoint is either
`repos/OWNER/REPO/actions/runs/ID` or that path plus `/attempts/N`.
Use exactly `gh api --hostname github.com --method GET ENDPOINT`.[^cli]
Read the raw response. In a local test with GitHub CLI 2.105.0, a
`--jq` filter changed ID 9007199254740993 to 9007199254740992 and
discarded the first of two conclusion fields. Raw output preserved both.

Reuse the bounded process path in `pkgs/server/machine.mbt`. Require
empty input, successful exit, the existing timeout and at most 32768
bytes per pipe. Keep diagnostics out of replies. Require one UTF-8 JSON
object. Use `@json.parse` with `reject_duplicate_keys=true` and
`preserve_number_repr=true`. Read the original number tokens of `id`,
`repository.id`, `run_attempt` and `workflow_id` as canonical positive
decimal integers in the signed 64-bit range.
Reject strings, fractions, exponents and overflow. Keep exact decimal
strings in records and JSONL. Never derive IDs from floating point.

Check `html_url` and `repository.full_name` against the request ignoring
case in owner and repository only. Allow the base run URL in an attempt
response. Require the exact run ID and any requested attempt. Ignore
global node IDs. A change of their format must not duplicate work.[^nodes]
Require a full 40-digit hexadecimal `head_sha`. Use the workflow ID as a
label if `name` is null. Reject missing fields, blank names, unsafe text
and names over 256 characters.
Require `completed` and `failure` for a selection. Do not fetch logs,
jobs or artifacts. Retain only the displayed metadata and identity fields.

### WRK-1. Save one immutable observation

Use the existing workspace scope. Derive `work-actions-` plus the SHA-256
of a versioned JSON array of the workspace reference, numeric GitHub
repository ID, run ID and attempt number. Use decimal strings.
This makes a second attempt distinct even when it fails on the same SHA.

Derive the preview reference from a second versioned array. Bind the
instance folder hash, work ID, canonical attempt URL, workflow ID and
label, commit, status and conclusion. Exclude the clock. Use the same
function after one fresh read. Reject a changed selection before saving.
Recheck access under the intake lock. Reuse private file replacement and
store containment. On a matching retry return the original record with
its approval and delivery intact. Refuse conflicting metadata for a saved
identity. Do not overwrite history. A retry of a bare URL after a rerun
can fail. Use offline list or inspect the explicit attempt to recover.

Use schema 3 and a separate `actions-` file prefix with the workspace
hash and work ID hash. Validate the file name, scope, source, ID and
reservations on read. Extend the common work model and its list, lookup,
promotion and publication paths. Keep the Project lookup issue-only.

The current `WorkSource` decoder rejects unknown tags. Register a new
query and change RPC pair for mixed work. Keep both old pairs restricted
to their supported kinds on **every** operation, including lookup and
mutation by ID. Apply these filters at the RPC boundary. The internal
lookup after publication in `pkgs/server/intake_delivery.mbt` must use
the mixed reader. Reject a contract version mismatch before dispatch.
For a matching version, extend the command-specific 404 handling in
`pkgs/server/running.mbt` to the new pair. Request a server upgrade for
an unsupported command. Never replay a write.

Add `work.actions` 0.1.0 JSONL with `item.actions`, the common work
fields and a reference on
previews only. Label saved observations in text. List in stable order.

### INT-1. Keep promotion optional

Maya can stop after tracking. If she decides that users need reliable
reminders, she previews a product decision offline.

```shell
mission-control work promote WORK_ID --bundle kb/calendar \
  --slug midnight-reminders --producer pm:maya \
  --title "Deliver reminders at midnight" \
  --rationale "Send one reminder when the local date changes"
```

Require an explicit valid `--title` for Actions promotion. Check the title
on the server for both preview and approval, before any write. Issues
and Discussions keep their current title defaults.

Keep the explicit attempt URL in the discovery. Include that URL and
the observed commit in the Draft source section. This binds both to
the existing approval digest. Repeat the preview command with
`--apply --plan-digest DIGEST` for the first write. Resume from the
original reservation on retry. Keep the verified Ready handoff and the
factory checks for the selected revision unchanged.

#### A9001. A passing rerun

Bind this scenario to the [work intake requirements](specs/app/work-intake/spec.md).

```gherkin
Feature: Investigate a failed calendar check
  Scenario: A9001 A passing rerun
    Given attempt 1 of calendar run 9001 failed on the midnight reminder test
    When Maya inspects the run and confirms tracking
    Then one work item records attempt 1 and its commit without creating intent
    When attempt 2 passes and Maya opens the item offline after restart
    Then attempt 1 is still failed and delivery is unverified
    When Maya previews and approves the midnight reminder request
    Then one discovery refers to attempt 1 and one Draft also names its commit
    And the passing rerun does not authorize publication
```

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A retry now points to another attempt | Show the explicit attempt URL before confirmation. |
| A large response exceeds 32 KiB | Refuse it without saving. Do not log or persist raw data. |
| A repository is renamed or deleted | Preserve the last observation. Refuse mismatched online reads. |
| A failure suggests a product defect without proof | Require a separate title, rationale and approval. |

## Migration Plan

Add the new reader and RPC pair before switching the CLI. No bulk
migration is needed. Roll back the client and server together. Earlier
servers ignore the new prefix. Test both directions against `7fd39b4e`,
including mixed work and interrupted operations.

[^ids]: [GitHub run and attempt identifiers](https://docs.github.com/en/actions/reference/workflows-and-actions/variables)
[^rest]: [GitHub REST API for workflow runs](https://docs.github.com/en/rest/actions/workflow-runs)
[^cli]: [GitHub CLI API command](https://cli.github.com/manual/gh_api)
[^nodes]: [GitHub global ID formats](https://docs.github.com/en/graphql/guides/migrating-graphql-global-node-ids)
