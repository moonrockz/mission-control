# Proposal

## Why

A calendar user asks how to silence reminders at night. The accepted answer
says to mute the device. The maintainer still wants quiet hours for calendar
reminders. Today the maintainer must copy the request or create a GitHub
issue to follow the work in Mission Control.

## What Changes

- Inspect a repository Discussion by URL. Show whether it has an accepted
  answer. Let the maintainer save the link and title for later review.
- List issues and Discussions together. Keep existing issue IDs, saved
  approvals and delivery links usable across the upgrade.
- Let the maintainer promote the request into a Draft, review it and follow
  the selected revision to a verified merge. An accepted answer supplies
  no review or delivery evidence.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/work-intake` gains a second source and rules for mixed work lists.
  The change `track-github-issues-through-delivery` introduces
  this capability. Apply its spec first. This change adds requirements only.

## Tracking

Beads epic `moonbase-9bx` covers the two [stories](tasks.md). It builds on
the issue implementation in `moonbase-3co`.

## Impact

Change `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`
and `moonrockz/mission-control-cli`. Mission Control owns the GitHub read and
the link to the workflow ledger. Use the existing GitHub CLI installation.

Exclude organization Discussions, individual comments, full thread import,
GitHub writes, automatic promotion, background updates and web UI changes.
Keep other providers, a general plugin system, Moon Lander and diagrams.mbt
outside this change.
