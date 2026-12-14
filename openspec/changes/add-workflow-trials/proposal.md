# Proposal

## Why

An owner needs to test a workflow change on selected runs without changing the source or interrupting other work. A restart must not let an expired action start.

## What Changes

- Bind explicit human approval to the reviewed change, runs and time limit. Collect comparable results.
- Restore prior configuration on cancellation or expiry. Prevent queued work from starting and preserve work in progress.
- Show effects that need attention. Require separate human authorization for each compensation.

## Capabilities

### New Capabilities

- `app/workflow-trials` — Run bounded trials and recover safely on rollback.

### Modified Capabilities

## Tracking

[Mission Control #119](https://github.com/moonrockz/mission-control/issues/119), Project 5 of #113. Change 3 of 5 in the improvement loop campaign.

## Impact

Affected modules include `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-knowledge`.

Depends on add-improvement-plans. Changing the permanent workflow and undoing work automatically are out of scope.
