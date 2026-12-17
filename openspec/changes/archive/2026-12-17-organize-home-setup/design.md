# Design

## Context

Today currently returns the repository or checklist view before it draws its header. Home also bypasses the perspective workbench. The active change show-each-fact-once-in-home-and-review put Resume setup beside the persona. The two Home deltas now share the same opening requirement so either archive order keeps the new placement.

## Goals / Non-Goals

Protect the space for work, keep setup close and retain every existing journey. Keep application settings separate. Do not add a second wizard.

## Decisions

### UI-1. Keep the Home frame

Implementers and reviewers must follow [Home with the Setup tab](home-setup-comparison-963362b4.html) for Today and the sidebars. Follow [Project setup](../2026-12-17-resolve-project-products/home-setup-product-association.html) for the checklist, association and review. Keep both originals unchanged. Use Mission Control controls, themes, appearance, contrast, scaling and accessible interaction. Example data and selections are illustrative only.

Compose the Home canvas and the two panels in the shell using the existing slot controls and persisted sizes. Keep unrelated perspective assignments intact. Show the tracked scope in the activity panel with discovery, last reply and base age. Keep the scope selector at the end of the tab row, available with either panel closed. On Setup it selects the Project. Retain the real persona question and drafts when sample behavior differs. Use Resume setup until required completion, then Manage setup. Use the existing responsive behavior and reachable reveal controls when space runs out. Hide the summary while Setup is active without writing a new visibility preference. Keep the action list, selected detail, work in flight, recent items, alerts and repository entry points accessible. Do not copy the preview switcher.

### NAV-1. Keep the return destination

Extend HomeView, command availability, tab focus and navigation together. Select Setup for the first-use checklist, Resume and the selected project. Keep the project and workspace identity with drafts. Preserve Today scope, selected work and review state when changing tabs. Restore the prior destination and focus on back. Keep deliberate deep links and Finish later behavior. Preserve cancellation and permission checks for repository actions. Use transition laws and browser checks because a type alone cannot verify focus.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A hidden panel traps an action | Check both toggles, keyboard, narrow screens, scaling and Zen transitions. |
| A refresh changes the editing context | Test project changes, pending replies and drafts on both return paths. |
