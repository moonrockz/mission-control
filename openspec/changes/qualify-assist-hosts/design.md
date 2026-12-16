# Design

## Context

Assist setup uses Claude Code in a private scratch directory. The host guard refuses Windows and WSL because a Linux file check cannot establish the absence of Windows policy. The same issue applies to a request about Calendar #42.

## Goals / Non-Goals

Let both clients use a verified local provider on each supported host. Keep trusted configuration, no endpoint override, an isolated test account for live checks and the existing manual path. Do not use a general agent session.

## Decisions

Use the server process platform and resolve a native executable outside protected roots. For WSL require Linux execution and establish Windows policy status separately. Check registry policy in both user and machine scopes and the applicable system managed files, directories and MCP policy, including legacy locations. Require a trusted system probe with a positive result for absence. Treat missing probe support, unreadable state, timeout or malformed output as unknown. Do not read policy values. Reject wrappers that can inherit user startup settings.

Share the setup turn boundary. Before sending, check the trusted provider configuration, isolated executable, trusted account, read-only policy, required flags and fresh scratch path. Set a minimal environment, private home and scratch, no automatic discovery, tools, MCP or session persistence. Pass only bounded selected data over stdin. Validate structured results and recheck the source and permissions. Discard a late or failed reply. Clean up on every exit.

## Risks / Trade-offs

Conservative refusal can exclude managed devices. A platform label or a version string cannot establish capability. Exercise the native process, policy refusal, cancellation, failure and approved successful request separately for each client and host. Record the revision, environment and version. Keep test doubles and missing access visible. Use tests for OS behavior that a pure proof cannot establish.

## Migration Plan

Keep existing setup contracts. Share the restricted runner with issue assistance. Removing the new hosts must leave manual entry available.

## Open Questions

Live checks require explicit test access. Keep them pending until approved.

Require readable kernel identity on Linux. Detect WSL even without interop or environment markers. Refuse an inconclusive host before any provider process starts.
