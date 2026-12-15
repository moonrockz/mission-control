# Proposal

## Why

A board loses space to the sidebars. A reader can lose the playback controls when they scroll. A user who needs stronger contrast cannot set it separately from the color scheme.

## What Changes

- Let users focus on the current task in Zen or read a managed document in Reading. Keep Read Aloud in reach.
- Add nine labeled color swatches and independent contrast in Settings. Move Warm Editorial users to Claude Code.
- Follow the [approved interactive design](zen-and-reading.html) for hierarchy, behavior, spacing, swatches and theme semantics. Open it locally and use Back to Workspace to inspect both views. Exclude the prototype controls and example content from the product.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/ui` covers focus modes, document navigation, voice playback and accessible appearance preferences.

## Tracking

Beads issue `moonbase-1yq` tracks this change.

## Impact

Change `moonrockz/mission-control-web` and the embedded UI of `moonrockz/mission-control-server`, browser preferences, tests and the web guide. Server APIs, document storage, speech services and desktop host controls are out of scope.
