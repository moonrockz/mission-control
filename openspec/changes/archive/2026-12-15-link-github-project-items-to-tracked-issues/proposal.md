# Proposal

## Why

The release board marks calendar issue 42 as Done. The support board still
lists it as In progress. A maintainer needs both observations on the work
item that already holds the fix and its delivery evidence.

## What Changes

- Start with a tracked GitHub issue. Inspect its visible, unarchived GitHub
  Project items. Show the project link, title and available Status value.
- Let the maintainer confirm one selection. Save it in the current workspace
  and show it offline. Repeat the same steps to refresh it.
- Keep one work item across multiple GitHub Projects. Keep issue state,
  each board's Status and verified delivery separate.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/work-intake` gains selected GitHub Project links on a tracked issue.
  Apply the issue and Discussion changes first. Both currently define this
  capability in their change folders.

## Tracking

Beads epic `moonbase-cvm` covers the two [stories](tasks.md). This change
builds on `moonbase-3co` and `moonbase-9bx`.

## Impact

Change `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`
and `moonrockz/mission-control-cli`. Reuse the GitHub CLI. Add separate local
storage and commands for these links. Keep existing records readable.

Exclude bulk import, discovery of untracked issues, draft issues, pull
requests, Discussions as project content, automatic updates, GitHub writes,
custom field mapping, link deletion, Today and web UI changes. Keep this
work in Mission Control. No provider registry or Moon Lander change is needed.
