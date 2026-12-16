# Proposal

## Why

A person on Today needs a safe way to try Mission Control or to set up a real project. They need to see what setup found and what it will add before it writes anything.

## What Changes

- Start guided setup from Today or a selected project. Offer the same choices in the CLI. Follow the [approved design](mockups/sidebar-and-repository-setup.html).
- Offer a local starter, an isolated demo, or additions to an existing repository. Review each target, choice, conflict and change before confirmation.
- Follow Orbit Calendar reminder #42 through all eight perspectives. Identify sample activity and support a safe reset and exit.
- Remote provisioning, copying private content, running agents and changing existing history or relationships are out of scope.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/guided-setup` — choose, inspect, review and apply repository setup, then explore or leave sample work.

## Tracking

Beads moonbase-31u.2 in moonbase-31u.

## Impact

The change affects `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli` and `moonrockz/mission-control-web`, the dictionary, tests and guides. Starter and demo describe how setup creates a repository. Both use existing project, product, team, work and resource types. A team can specialize a resource in RDF and keep the behavior of its built-in parent. A term cannot confer permission to reset a project.
