# Proposal

## Why

Assist setup refuses native Windows and WSL. Users need the same protections and choices wherever the provider runs.

## What Changes

Qualify each local provider host before use. Share a restricted turn between setup and issue work. Keep the manual path available when qualification fails.

## Capabilities

### New Capabilities

### Modified Capabilities

- `app/guided-setup` requires independent qualification and evidence for each host.

## Tracking

Beads moonbase-egr.1.

## Impact

mission-control-server and mission-control-agents handle provider isolation for mission-control-web and mission-control-cli. Exclude remote execution, policy overrides, alternate endpoints and implicit fallback.
