# Design

## Context

Process currently opens a placeholder. Today counts visible action items across projects. Delivery selects a run and its workspace. See the [proposal](proposal.md) and [requirements](specs/app/automation/spec.md).

## Goals / Non-Goals

**Goals**

Help the owner answer three questions. What needs me now? What happened to this run? What rule should change?

**Non-Goals**

Keep existing navigation keys and use the shared editor commands without introducing a second workflow parser in the browser.

## Decisions

### UI-1. Start from a decision

A branch exceeds its budget. Today shows the verdict beside the run. For an owner question, expose one item with the question and the action to answer it. A continue verdict adds no task. Retain existing pull request and health entries. Keep parked runs out of the active count and make their history available in Delivery.

Follow the stable run reference into Delivery. Show time, observation, reason, policy outcome, actor, input and output references and result in reading order. Group records by attempt. Link to accessible artifacts and the effective rule. Respect separate permissions for audit detail and the basic run summary.

### UI-2. Use Process for Automation

Reuse the strip and its shortcut. In the list column show project, trigger name, status and next due time. In the main pane put the selected rule and its source above the most recent outcome. Use the existing theme, readable text labels for status and aligned times. Preserve the selection across refresh by project and rule ID. Show a project-specific error where observation is unavailable.

### UI-3. Review a visual edit

Choose When, Where, If, Then and Permissions. Show only relevant fields and mark inherited limits with their source. For the budget example choose Off plan, the bound branch and the delivery manager. For a report, choose the permitted root alias and relative pattern. Preview sample inputs, the match explanation and intended action. Keep the diff beside the form on wide windows and after it on narrow windows.

Save for future runs by default. Offer adoption separately with no preselected runs. Preview exact changes and obsolete requests before confirmation. Give pause a separate control with scope and already started work. Never present a resumed trigger as a replay of every missed event.

Use pure Rabbita state transitions and shared commands through effects. Key responses by project, selection and edit generation. Ignore stale replies, guard dirty navigation, restore focus on dialog close and associate validation errors with fields. Announce asynchronous results without moving focus. Preserve keyboard order and use the existing mobile sheet conventions.

### TST-1. Verification choice

Check draft isolation with state transition tests. Browser tests exercise keyboard focus, stale replies and responsive controls that pure state proofs cannot establish.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A stale response can replace another project's draft. | Check reply identity and keep drafts separate from the last committed projection. |

## Migration Plan

Show availability per server. Keep Home and Delivery functional without trigger data. Restore the placeholder on rollback without changing definitions or pending work.
