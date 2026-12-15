# Design

## Context

In moonbase, long stage names overlap and the two diagrams compete with planning tasks. See the [proposal](proposal.md).

## Goals / Non-Goals

Open Workflow from the Plan workflow name. Switch between State Machine and BPMN 2.0 without losing selection. Return to the same work. Retain Automation and Improvements. Changes to workflow execution or Studio syntax are out of scope.

## Decisions

### NAV-1. Follow the original observation

The current route identifies a project or workspace. Preserve those links. Map old diagram actions and problem targets into Workflow. Store the diagram choice and inspected stage separately from the selected work. Keep the history entry for Plan and its focus target. Switch diagrams in place so Back returns to Plan. Clear invalid selections on workspace changes.

### NAV-2. Preserve the return path

Render the effective enabled stages and real issues in reply order. Use the node as the keyboard control. Allow long labels to wrap or scroll, with full wording on selection. Show inputs and outputs for empty stages without item status. Use demo data only in an explicit demonstration workspace. With no live reply, show loading, failure or an empty state. Keep the existing Automation editor, drafts, refresh, workbench and direct links intact.

Match the [Process reference](mockups/process-workflow.html) faithfully with native Rabbita and rui controls, semantic theme tokens, all schemes, appearances and contrast modes, keyboard operation, focus recovery and narrow layouts. Preserve spacing and hierarchy. Omit redundant labels and unnecessary copy. Use live data and actions. Exclude demonstration chrome, fixtures and empty stand-ins.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Changing the inspected stage could replace the selected work | Test the round trip with two items and with an empty stage. |
