# Proposal

## Why

When a branch exceeds its budget, a verdict in chat cannot guide the next step. The run needs one durable result even if the server restarts.

## What Changes

- Match events, suppress duplicates and loops, and recover pending work.
- Run a check, enlist an agent, create an action item or open an issue through a permitted adapter.
- Keep each trigger revision stable until adoption. Defer permission decisions and user controls to later changes.

## Capabilities

### New Capabilities

- `app/trigger-execution` — Evaluate and dispatch work, store results and control active revisions.

### Modified Capabilities

## Tracking

[Mission Control #118](https://github.com/moonrockz/mission-control/issues/118), change 3 of 6 in the CI-optimized campaign.

## Impact

This change requires `add-trigger-definitions` and `add-trigger-sources`. The affected modules are `moonrockz/mission-control-server` and `moonrockz/mission-control-agents`.
