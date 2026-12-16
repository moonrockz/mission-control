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

## Choose a usage method

Follow the [diagnostics reference](assist-usage-method.html) in setup and issue work. Preserve the reference through archive. Show the chosen method, host, what was verified, usage source and one recovery step. Keep technical detail collapsed. Do not use the demo state selector. Preserve drafts across retry, cancellation and a deliberate switch.

The isolated API process receives only its approved key. Keep bare mode, disabled tools and isolated storage. A configured key does not prove acceptance, credit balance or a charge. Report explicit provider signals separately for authentication, billing, limits and network failure. A 429 alone is inconclusive about credit. Redact output and omit account identifiers.

Bare mode excludes subscription login. For the approved external route the person checks `claude auth status --text` in the same terminal and environment, resolves conflicting keys or unsupported login and runs unmodified Claude Code themselves. A key can take precedence in noninteractive mode. Show exact minimal anonymous input before transfer. Warn that external permissions and billing cannot be verified. Never read a token, start a session or inspect the user's login. Bind the return to a local request, source selection and unchanged draft. Check size, shape, allowed fields and references, permissions and freshness. Keep results editable and require a separate save.

See [Claude Code bare mode](https://code.claude.com/docs/en/headless#start-faster-with-bare-mode), [authentication](https://code.claude.com/docs/en/authentication), [usage terms](https://code.claude.com/docs/en/legal-and-compliance) and [API errors](https://platform.claude.com/docs/en/api/errors).

A Subscription handoff is an external assistance exchange. It does not create a trigger Subscription or a delivery Handoff. Recheck permission and source revisions immediately before every export, on return and before application. If access changed, release no content and require a new preview.
