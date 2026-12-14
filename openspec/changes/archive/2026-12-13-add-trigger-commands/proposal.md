# Proposal

## Why

A user who approves a request in a terminal needs to see the same pending work and result in Home. Scripts also need a safe way to test a rule.

## What Changes

- Expose shared commands for inspection, simulation, evaluation, editing, adoption and decisions.
- Provide terminal commands with text and versioned JSONL output.
- Exclude rendering of the editor and any client-side execution of actions.

## Capabilities

### New Capabilities

- `cli/triggers` — Operate triggers and approvals through one server contract.

### Modified Capabilities

## Tracking

[Mission Control #118](https://github.com/moonrockz/mission-control/issues/118), change 5 of 6 in the CI-optimized campaign.

## Impact

This change requires `add-trigger-authorization`. The affected modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server` and `moonrockz/mission-control-cli`.
