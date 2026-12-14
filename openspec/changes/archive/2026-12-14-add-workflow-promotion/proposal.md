# Proposal

## Why

A successful trial does not change the workflow source. After review, participants and other active runs need different ways to adopt the resulting revision.

## What Changes

- Preview the effect of promotion and obtain a separate owner decision. Confirm the reviewed merge against the authoritative source.
- Move matching active trial participants automatically. Give other runs an explicit selection and preview.
- Check authority and revisions again for each run. Record applied and skipped changes.

## Capabilities

### New Capabilities

- `app/workflow-promotion` — Promote a trial through review and control adoption by existing runs.

### Modified Capabilities

## Tracking

[Mission Control #119](https://github.com/moonrockz/mission-control/issues/119), Project 5 of #113. Change 4 of 5 in the improvement loop campaign.

## Impact

Affected modules include `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-knowledge`.

Depends on add-workflow-trials. Repository administration and changes to merge rules are out of scope.
