# Proposal

## Why

One local verification pass for the trigger campaign took almost 89 minutes. A second pass after merging unrelated work delayed feedback again, even though the pull request still had to pass CI.

## What Changes

- Select checks from the intended outcome and the actual change. Keep rapid feedback while editing, require focused local evidence before landing and leave shared integration coverage to required CI.
- Fetch and verify the current target just before a merge-ready push. Batch intervening upstream changes and reuse successful checks when their inputs remain valid.
- Give documentation corrections and exact release preparation edits their own checks. Keep full publication checks on the actual release candidate.
- Exercise the standard workflow on this change and make verification decisions visible with the intent, branch, revision, results and reasons for retries.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tooling/software-factory` — Plan local delivery and synchronize before the merge-ready push.
- `tooling/change-verification` — Select the gate and decide which evidence still applies.
- `tooling/release` — Check the remote release candidate before marking a draft ready.
- `tooling/ci` — Classify documentation and release preparation precisely and retain required checks.

## Impact

Update the delivery guide, agent instructions, test-director guidance, standard and campaign workflow packs, CI scope script, job selection, release draft readiness and their tests. The existing release version writer defines the allowed edits. No published module API changes. Refresh the distributed factory guidance through the existing bundle process if affected.

Out of scope are weakening branch protection, changing release authorization, adding a new workflow engine, changing the triggers campaign, or publishing a release.
