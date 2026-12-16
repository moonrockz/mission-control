# Proposal

## Why

A maintainer with a proposal must currently choose between tracking the issue and adopting the proposal as Ready. They need one place to review the scope and see what still needs proof.

## What Changes

Add the [approved journey](issue-to-today-assisted.html) in the web shell and interactive CLI. Let a person create or select a proposal, import a Draft, review the revision and use the same change for delivery. Keep the KB-first route, scripted commands and adoption behavior. Offer explicit assistance at each decision.

## Capabilities

### New Capabilities

### Modified Capabilities

- `app/work-intake` adds proposal-first work and reviewed assistance.
- `app/home` joins assigned or followed issues to the selected work and evidence.

## Tracking

Beads moonbase-egr.2. See the [delivery brief](issue-to-today-assisted.md.txt).

## Impact

mission-control-contracts, mission-control-server, mission-control-web and mission-control-cli share the existing Work item, Issue, Discovery and Intent handoff. A link adds no artifact kind. Preserve RDF extension behavior. Exclude GitHub writes, automatic assignment, automatic execution and the demo controls.

## Usage method

Offer the [approved method choice](assist-usage-method.html) in both clients. Keep API requests isolated. Support subscription use through an explicit handoff to the person's own Claude Code session. Never handle subscription credentials or switch methods automatically.
