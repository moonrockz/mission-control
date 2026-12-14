# Proposal

## Why

A team can declare required artifacts but cannot say what should happen when a report arrives. An owner needs a rule that reviewers can read with the workflow.

## What Changes

- Add an optional list of typed triggers and report the source of each effective rule.
- Separate trigger revisions from the workflow digest that protects stage and step changes.
- Keep existing packs valid. Observation and execution belong to later changes.

## Capabilities

### New Capabilities

### Modified Capabilities

- `okf/workflow-packs` — Parse, resolve and identify trigger definitions.

## Tracking

[Mission Control #118](https://github.com/moonrockz/mission-control/issues/118), change 1 of 6 in the CI-optimized campaign.

## Impact

This change starts the campaign. The affected modules are `moonrockz/okf` and `moonrockz/mission-control-server`.
