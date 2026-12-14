# Proposal

## Why

A read for one workspace can wait behind a build for an unrelated workspace. The server needs to add capacity under sustained demand without losing workspace affinity or leaving callers waiting during shutdown.

## What Changes

Use Moon-Lander to run each analysis slot. Use its pool supervisor and rendezvous hashing for process-backed analysis. Start at one logical slot and add or retire slots within a host budget. Keep explicit fixed sizing available. Reject late calls. Keep workspace affinity, the interactive tier, version checks, process cleanup and journey measurements.

Bound pending analysis in both fixed and elastic pools. Accept work only within a request deadline. Use Moon-Lander readiness after Hello and preserve the workspace owner when other workers are free. Report overload through the existing refusal path and preserve the next required cache refresh.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/analysis-workers` covers bounded admission, deadlines, readiness, cache refresh, shutdown, workspace ownership and elastic sizing.

## Tracking

Epic `moonbase-h0j`.

## Impact

The published module `moonrockz/mission-control-server` depends on `moonrockz/moon-lander-actors`. The worker protocol, cache freshness rules and in-process fallback stay in place. The default process pool can now grow beyond one slot in the proposed design. Keep the existing analysis operations keyed. Future cross-workspace scatter-gather, sharing analysis replies between callers, remote workers, automatic replay and UI changes are out of scope.
