# Design

## Context

Review and Knowledge Base already render documents and use a shared browser speech session. The shell stores preferences separately. Follow the [approved interactive design](zen-and-reading.html) for hierarchy, behavior, spacing, swatches and theme semantics. Inspect Settings, Back to Workspace, both contexts and all three layouts. Keep prototype controls, sample data and HTML out of the application.

## Goals / Non-Goals

Let the user make space for a task, read and listen, and return to the same work. Keep existing formats, tools, settings, renderer and speech engine. Do not add routes, server preferences or a second document parser.

## Decisions

### UI-1. Enter Zen and Reading

A user chooses Source in Review, enters Zen and then opens Reading. Zen and Reading are temporary layouts. Workspace is the normal layout. These labels introduce no new stored project objects. Keep the workspace mounted and hide surrounding regions with a layout attribute. Changing saved panel values would lose the prior arrangement. Use a typed return mode for Reading. Keep the underlying format and render the selected document as rendered prose while in Reading.

```mermaid
stateDiagram-v2
  Workspace --> Zen
  Zen --> Workspace : Exit Zen
  Workspace --> Reading
  Zen --> Reading
  Reading --> Zen : entered from Zen
  Reading --> Workspace : entered from Workspace
```

### UI-2. Navigate and listen

Keep Contents, Read Aloud, text settings and Exit above the scroll area. Use the document order in the current list. Disable navigation at its ends and both directions when a filter excludes the selection. Use browser effects for scroll and focus. Dismiss the top dialog or popover before leaving a layout. Return focus to the opener when available. Cancel speech on document changes and exit. Use the existing speech session IDs to discard late callbacks. Keep reading available if speech fails.

### UI-3. Choose a palette

Use typed theme tokens for the nine schemes. Keep Halloween black with an orange accent in Dark, Monokai pink for selection and cyan for links with restrained lime, and Claude Code warm. Use a check and a separate focus outline. Resolve System with live media queries. Give forced colors precedence over author colors. Keep the existing appearance shortcut separate from Settings-only swatches and contrast.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Reflow moves the selection or hides speech controls | Check scroll, keyboard return and narrow widths in browser tests. |
| Accent colors fail as text | Test semantic pairs for all 36 combinations and adjust text independently of decorative colors. |
| Browser emulation misses OS behavior | Report real Windows forced colors as a separate check. |

## Migration Plan

Read `warm-editorial` as Claude Code, the closest warm scheme. Write the canonical value for the scheme only. Unknown values fall back independently. An older bundle ignores the contrast key and uses its default for unknown schemes.
