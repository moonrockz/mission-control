# Design

## Context

Today shows names, but selecting Delivery removes the labels and the Home width class in the strip. The [approved design](mockups/sidebar-and-repository-setup.html) keeps the Home treatment across views.

## Goals / Non-Goals

Keep the eight perspectives recognizable at any window size. Keep the current list column, account controls and routes.

## Decisions

### NAV-1. Present one saved choice

Use a typed presentation value in web state and the existing layout preference path. Use Icons and names for a missing or unknown value. Only an explicit change selects Icons only. In Application under Appearance & Layout, show both choices with examples and an accessible selected state. Apply the choice at once. Keep it for this session if storage fails.

### NAV-2. Size the sidebar by presentation

Use the strip item names, decorative icons, theme tokens and existing selected state. A person who presses 4 sees Delivery selected, with the same label spacing and sidebar width as on Home. Unlike the prototype navigation, Settings leaves the active destination selected. Keep tooltips and accessible names in both modes. The sidebar means the navigation strip here. It does not change the adjacent list. Preserve responsive access and scrolling on short screens, visible focus and the existing Zen and Reading behavior.

### NAV-3. Group destinations by the owner's revised order

On 2026-12-17 Damian updated the order and names shown in the approved mockup. Show Home, Intents, Agents, Delivery and Knowledge above the divider, then Linked Data, Processes and People. Assign shortcuts 1 through 8 from top to bottom in both presentations and use the same order in the command palette. Linked Data is the visible destination for the catalog. Config DB remains the term for the underlying configuration database. Keep the catalog route, records, button identifiers and saved preferences. Intents still opens Plan and Processes opens Workflow in a demo project and Automation elsewhere.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Knowledge or Linked Data clips | Check real font metrics and focus at narrow sizes, including Halloween and high contrast. |
| A saved layout loses other settings | Test reload with other preferences and an older saved value. |

## Migration Plan

Default old profiles to names. Keep the presentation independent of project data.

## Open Questions

None.
