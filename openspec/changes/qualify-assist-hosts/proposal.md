# Proposal

## Why

Assist setup refuses native Windows and WSL. Users need the same protections and choices wherever the provider runs.

## What Changes

Qualify each local provider host before use. Share a restricted turn between setup and issue work. Keep the manual path available when qualification fails.

## Capabilities

### New Capabilities

### Modified Capabilities

- `app/guided-setup` requires independent qualification and evidence for each host.

## Tracking

Beads moonbase-egr.1.

## Impact

mission-control-server and mission-control-agents handle provider isolation for mission-control-web and mission-control-cli. Exclude remote execution, policy overrides, alternate endpoints and implicit fallback.

## Usage method

Configure Claude Code in Preferences or interactive CLI configuration. Keep the [earlier method reference](assist-usage-method.html) for its diagnostics only. Keep API requests isolated. Support subscription use through an explicit handoff to the person's own Claude Code session. Never handle subscription credentials or switch methods automatically.

Use the [approved Claude Code settings](claude-connection-settings.html) for placement, diagnostic hierarchy, Edit, Save and Cancel. It supersedes [the earlier example](assist-usage-method.html). Opening settings never sends or resumes a request. Keep the activity draft and require a fresh review when the saved connection changes.

## Existing Claude Code connections

Add “Use existing Claude Code connection” to the [saved preference](claude-connection-settings.html). Support Amazon Bedrock without an Anthropic key. Preserve ordinary Agents and Studio sessions on upgrade. Require a passing Agents panel regression before release and record owner attestation separately for each real enterprise workflow.

## Account default and assistance override

The [shared Claude Code provider](claude-provider-connections.html) supersedes the earlier preference hierarchy. Retain the earlier settings reference for diagnostics. Preserve all references through archive. Bind reusable connections to stable account, provider, host and profile identities. Keep the existing trusted Claude Code configuration as the inherited connection on upgrade. Agents, Studio, setup and issue assistance resolve the same account default. Only an explicit saved assistance override changes the latter two. Keep that override pinned across default changes until the person resets it. Show the affected surfaces before saving in Settings or CLI configuration. Cancel preserves the current choices.

An inherited connection grants no additional permissions or consent to spend. Keep the old launcher on its original route and check stricter assistance requirements separately. If a selected route is missing, unsupported or cannot be established, stop or allow a permitted guided transfer on that same route. Never rebind a session silently. Invalidate stale previews and check the binding before transfer, on return and before application. Never send merely because a setting changed.
