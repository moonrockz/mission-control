# Proposal

## Why

A team lead must open product configuration to find colleagues. Give people, teams and their responsibilities a place of their own.

## What Changes

- Promote the shared directory to People. Keep Account personal.
- Record four leadership roles with a group scope. Let workflows name each role explicitly.
- Add Director of Product and Team Lead to Today. Rename Engineering director to Director of Engineering and retain Engineering Lead.

## Capabilities

### New Capabilities

- `app/people` covers the directory, scoped roles and responsibility views.

### Modified Capabilities

- `app/workspace-shell` adds People to navigation.
- `app/home` adds the persona choices.

## Tracking

See the tasks in this change.

## Impact

This affects moonrockz/mission-control-contracts, moonrockz/mission-control-server, moonrockz/mission-control-cli and moonrockz/mission-control-web. The directory stays in Config DB. Account provisioning, changes to review authority, an interactive chart and a responsibility matrix are outside this change.
