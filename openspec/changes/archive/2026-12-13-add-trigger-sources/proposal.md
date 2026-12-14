# Proposal

## Why

A completed check or a missing artifact can leave a run waiting until someone opens Home. The server needs to detect changes even when the browser is closed.

## What Changes

- Observe live events, branch conditions, pull request checks, files and time.
- Support project worktrees and external folders that the owner permits.
- Record progress for restart. Exclude inbound webhooks and execution of actions.

## Capabilities

### New Capabilities

- `app/trigger-sources` — Report changes and due times for a particular run.

### Modified Capabilities

## Tracking

[Mission Control #118](https://github.com/moonrockz/mission-control/issues/118), change 2 of 6 in the CI-optimized campaign.

## Impact

This change requires `add-trigger-definitions`. The affected module is `moonrockz/mission-control-server`.
