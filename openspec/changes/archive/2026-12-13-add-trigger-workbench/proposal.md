# Proposal

## Why

A project owner needs to see why work stopped and change a rule without writing YAML by hand. Today the Process view is a placeholder.

## What Changes

- Open Automation from Process and provide a visual editor with a simulation and a reviewable change.
- Connect Home action items to Delivery history and the relevant definition.
- Exclude a new navigation strip item, a general YAML editor and automatic commits.

## Capabilities

### New Capabilities

- `app/automation` — Inspect, create, test and change triggers visually.

### Modified Capabilities

- `app/home` — Include pending work and verdicts in Today.
- `app/workspace-shell` — Open Automation from Process and show run activity in Delivery.

## Tracking

[Mission Control #118](https://github.com/moonrockz/mission-control/issues/118), change 6 of 6 in the CI-optimized campaign.

## Impact

This change requires `add-trigger-commands`. The affected modules are `moonrockz/mission-control-web` and `moonrockz/mission-control-server`.
