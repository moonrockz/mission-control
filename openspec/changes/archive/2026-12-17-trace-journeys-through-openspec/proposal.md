# Proposal

## Why

A maintainer retries tracking a GitHub issue after losing the first reply.
Our shared design guidance asks for that story, but a reviewer can reach
the tasks without seeing which test would catch a second work item.

## What Changes

- Carry one user or system goal through the proposal, design, specification
  and tasks in both shared OpenSpec schemas.
- Give authors a small example that connects an EARS rule to a Gherkin
  scenario and later to a check. Allow a direct test of the rule too.
- Keep the guidance optional. A short example can cover a small change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `openspec-extensions` gives authors the same journey guidance in Markdown
  and offline HTML projects.

## Tracking

Use the tasks of this change. GitHub issue
[#128](https://github.com/moonrockz/mission-control/issues/128) supplies
the intake context. Its knowledge import remains separate work.

## Impact

The published modules are `moonrockz/openspec-ext` and
`moonrockz/mission-control-tools`. Update both schema sources, embedded
content, installation fixtures and tests. Keep the managed file set.
This change does not implement a tracker, a workflow importer, a diagram
renderer, a test runner or a new validation gate.
