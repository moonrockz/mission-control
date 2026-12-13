# Proposal

## Why

A person who selects **New rule pack** must scan two provider cards, five actions, a repeated file path and three permissions before they can type. The **Agents** strip item opens a placeholder, so reading an earlier conversation takes space away from the rule under review.

## What Changes

- Put the prompt first in one compact composer. Show the selected agent, model and effort on its lower edge. Keep the action, target and permission visible in a short context line. Expand details on demand.
- Keep the drawer for work beside a document or rule. Open a full Agents view from the strip or key `6`, with searchable Sessions with Active and Archived tabs in the list column and a conversation or new prompt in the main area.
- Load sessions for the active workspace. Keep reversible archive choices in the local profile. Identify Claude Code and Codex by their brand marks. Keep one selection and draft when moving between the drawer and the full view.
- Carry model and supported effort choices through the server to the local agent for each turn. Keep provider defaults available. Preserve the difference between retrying a failed turn and replaying an unconfirmed request.

Out of scope are a new chat store, cross-workspace search, deleting or renaming sessions, new providers, changes to workflow model policy, and new terminal commands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/workspace-shell` opens Agents in the existing shell.
- `app/command-palette` routes agent actions to the visible surface.
- `app/agent-ui` covers the shared composer, history and conversation.
- `contracts/commands` carries optional turn choices, provider options and target labels for history.
- `app/agents` resolves turn choices and orders workspace history.
- `agents/cli-dialects` maps explicit effort choices to local command arguments.

## Tracking

[Implementation tasks](tasks.md) track this change. No Beads issue is assigned.

## Impact

The shared web and desktop interface uses `moonrockz/mission-control-web`. The change also affects `moonrockz/mission-control-contracts`, `moonrockz/mission-control-agents`, `moonrockz/mission-control-server` and the request construction and fixtures in `moonrockz/mission-control-cli`. **BREAKING** for MoonBit callers that construct changed public records by field name. Older wire requests keep their defaults. The work includes tests, the web guide, screenshots and the generated bundle. It adds no dependency or session log migration.
