## Why

Activity shows server instances and views. When a workspace read waits, the operator cannot tell whether a child is starting, working, or waiting to restart.

## What Changes

- Show supervised analysis slots and hosted provider processes for the current server in Diagnostics → Activity.
- Sample a bounded, redacted local snapshot independently of peer discovery and analysis requests.
- Read fixed and elastic pools through Moon-Lander's managed pool API. Preserve the in-process executor.

## Capabilities

### New Capabilities

### Modified Capabilities

- `app/diagnostics` — inspect supervised processes and analysis demand.
- `contracts/commands` — read a typed local snapshot.

## Impact

The internal command catalog, server process owners, web state and view, embedded bundle, tests and web guide change together. The process protocol and scheduling policy stay unchanged.

The affected modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-agents`, `moonrockz/mission-control-server` and `moonrockz/mission-control-web`. System process discovery and process control are out of scope.
