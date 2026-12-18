## Why

A team can map a milestone to an existing GitHub milestone. When the repository has none, a person has to leave Delivery, retype the title and bring back the address. The person should be able to review what GitHub will receive, create the milestone and use the returned address in the existing mapping preview.

## What Changes

- Offer creation alongside the choice of an existing GitHub milestone in Delivery and in the planning CLI.
- Require a person to review the repository and fields and explicitly confirm the external write. Keep the plan independent and ask separately before changing its document.
- Report the new address even if a person cannot finish the mapping. Give a way to check GitHub after an uncertain response without repeating the write.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/planning` — preview and confirm creation, then offer a mapping.
- `cli/planning` — preview, confirm and recover from the command line.

## Impact

The affected modules are `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`, `moonrockz/mission-control-cli` and `moonrockz/mission-control-web`.

The planning contracts, server, GitHub adapter, Delivery view, CLI, tests and guide change. This introduces a narrowly scoped external write through the GitHub CLI. Existing reads, mapping, storage, results and agent tools keep their behavior. There is no migration, background synchronization or update to an existing GitHub milestone.
