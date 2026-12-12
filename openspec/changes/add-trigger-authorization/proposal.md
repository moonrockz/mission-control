# Proposal

## Why

A worker can reach a queued action after its owner withdraws permission. A saved workflow cannot tell the worker whether permission is still current.

## What Changes

- Evaluate scoped grants, approval requests and revocation before each effect.
- Use Moon-Lander for entitlement decisions and keep application policy and audit records in Mission Control.
- Exclude a new identity provider, sign-in screens and general account administration.

## Capabilities

### New Capabilities

- `app/trigger-authorization` — Control trigger operations and record decisions.

### Modified Capabilities

## Tracking

[Mission Control #118](https://github.com/moonrockz/mission-control/issues/118), change 4 of 6 in the CI-optimized campaign.

## Impact

This change requires `add-trigger-execution` and the released Moon-Lander authorization package. The affected module is `moonrockz/mission-control-server`.
