# Proposal

## Why

An empty repository fails strict validation immediately after product creation. The generated index has only a heading.

## What Changes

Include one list entry for the new product in the preview and save plan. Keep existing text and index entries.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/products` — Include one list entry for the new product in the preview and save plan. Keep existing text and index entries.

## Tracking

[Issue #219](https://github.com/moonrockz/mission-control/issues/219) in [campaign #222](https://github.com/moonrockz/mission-control/issues/222).

## Impact

The product writer in `moonrockz/mission-control-server` and its tests change. Updates, deletes and automatic repair of existing products are outside this change.
