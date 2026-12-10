---
type: Guide
title: UI Architecture Notes
description: Explains internal layout layers without documenting end-user clicks.
has_ui: false
---
# UI Architecture Notes

The web UI separates the sidebar, top bar, command palette, drawer, and dialog state into pure state transitions.

## State flow

- Pure transitions update the sidebar and dialog models.
- Shell adapters bind toolbar events to actions.
