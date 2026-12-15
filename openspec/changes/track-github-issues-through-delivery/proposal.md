# Proposal

## Why

A maintainer wants to follow a GitHub issue from the original report to a
verified fix, even when it never appears in their personal queue. Today a
lost reply can leave them unsure whether they have already recorded the work.

## What Changes

- Inspect a GitHub issue URL from the Mission Control CLI without saving it.
  Let the maintainer track it once in the selected project and workspace.
- Keep the item available locally. A maintainer can stop there or promote
  it to a discovery and a Draft product intent in a selected bundle.
- Follow an approved revision into one OpenSpec change. Show the change,
  merge result and matching verification evidence from the original item.

## Capabilities

### New Capabilities

- `app/work-intake` covers explicit source selection, durable tracking,
  promotion and the path back from delivery to the original item.

### Modified Capabilities

None. Existing Today queries, ledger commands, intent synchronization and
factory decisions retain their contracts.

## Tracking

Beads epic `moonbase-3co` covers the three stories in [tasks](tasks.md).
[GitHub integration](https://github.com/moonrockz/mission-control/issues/126)
is related. [Knowledge import](https://github.com/moonrockz/mission-control/issues/128)
has a different goal and remains open.

## Impact

Change `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`
and `moonrockz/mission-control-cli`. Use the existing GitHub CLI adapter
and the existing intent, ledger and factory services. Mission Control owns
the work and its links. No Moon Lander or diagrams.mbt change is required.

Out of scope are the web UI, background synchronization, GitHub writes,
knowledge import, automatic execution and other source kinds. Discussions,
Projects, Actions, Jira and Linear can later use the same tracking contract.
