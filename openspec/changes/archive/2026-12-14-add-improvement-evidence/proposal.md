# Proposal

## Why

A retry of the same check can appear in the run log and in CI. The owner needs to distinguish repeated delivery from a second failure.

## What Changes

- Collect workflow, delivery, automation and CI evidence. Accept feedback from people.
- Keep stable source references and group related facts without counting a replay twice.
- Link trial outcomes to the same evidence and enforce project and source access.

## Capabilities

### New Capabilities

- `app/improvement-evidence` — Capture and retrieve observations with their evidence.

### Modified Capabilities

## Tracking

[Mission Control #119](https://github.com/moonrockz/mission-control/issues/119), Project 5 of #113. Change 1 of 5 in the improvement loop campaign.

## Impact

Affected modules include `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`.

No inference, plan or trial starts here.
