# Proposal

## Why

A campaign can refer to a proposal, several changes and a final pull request. After the proposal changes or the branches disappear, a maintainer needs to know which intent revision the team approved, what it delivered and what remains open.

## What Changes

- Record discovery, refinement, decisions, readiness and subsequent delivery against stable intent revisions. Record deferred ideas even when delivery never starts.
- Link work items, live runs, campaigns and artifacts across repositories. Support overlapping planning groups without changing the execution hierarchy.
- Add opt-in publication of selected facts to a dedicated Git branch. Keep live execution records private and preserve the existing situation ledger.
- Build local SQLite reports for handoff, delivery, outcomes and history. Archive closed work with verifiable summaries and explicit retention rules.

## Capabilities

### New Capabilities

- `app/workflow-ledger` — Record intent and delivery facts, relationships and publication state.
- `app/workflow-history` — Rebuild reports, verify archives and recover retained detail.

### Modified Capabilities

None. Existing intent sync, factory verification, workflow gates and live run storage retain their contracts.

## Tracking

Epic: `moonbase-1yb` (stories `moonbase-1yb.1` through `moonbase-1yb.5`). Coordinate with `moonrockz/eventing` change `add-git-journal-and-archives` and `moonrockz/moon-lander` change `add-event-sourced-entity-manager` (`lander-cp3`).

## Impact

Extend `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server` and `moonrockz/mission-control-cli`. Use the existing intent and factory models as inputs. Start with native Git and SQLite adapters and portable reports. Preserve issue and pull request records required by the software factory.

Out of scope are replacing GitHub or Beads, changing private session storage, automatic issue edits, moving RDF or OKF, a new UI, destructive retention, PostgreSQL deployment and cloud databases.
