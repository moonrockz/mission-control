# Assist setup

## Why

A person setting up Moonbase can already read the product charter in Studio. Finding the same product again and deciding what its owner means interrupts setup and risks a duplicate.

## What Changes

- Offer Assist setup from Home and interactive setup on first use, on return and for a new repository. Keep all manual routes.
- Let the person inspect evidence and select a read-only provider before sending a request. Show editable suggestions and focused questions. Apply only reviewed choices to an unsaved draft.
- Use the [approved interaction reference](setup-assist.html) for hierarchy, density, transitions and evidence. Keep this exact file with the change through archive.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/guided-setup` adds optional assistance across the existing checklist.

## Impact

The change affects mission-control-contracts, mission-control-agents, mission-control-server, mission-control-web and mission-control-cli, the embedded UI, tests and guides. It reuses the Account, Persona, directory and Studio model. It adds no RDF kind. Automatic verification, invitations, authority changes, provider writes, installation, periodic scans and automatic saves are out of scope.
