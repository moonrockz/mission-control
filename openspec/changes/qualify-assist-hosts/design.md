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

The [earlier diagnostics reference](assist-usage-method.html) supplies diagnostic examples only. The owner replaced its in-activity selector with Preferences. Preserve the reference through archive. Show the chosen method, host, what was verified, usage source and one recovery step. Keep technical detail collapsed. Do not use the demo state selector. Preserve drafts across retry, cancellation and a deliberate switch.

The isolated API process receives only its approved key. Keep bare mode, disabled tools and isolated storage. A configured key does not prove acceptance, credit balance or a charge. Report explicit provider signals separately for authentication, billing, limits and network failure. A 429 alone is inconclusive about credit. Redact output and omit account identifiers.

Bare mode excludes subscription login. For the approved external route the person checks `claude auth status --text` in the same terminal and environment, resolves conflicting keys or unsupported login and runs unmodified Claude Code themselves. A key can take precedence in noninteractive mode. Show exact minimal anonymous input before transfer. Warn that external permissions and billing cannot be verified. Never read a token, start a session or inspect the user's login. Bind the return to a local request, source selection and unchanged draft. Check size, shape, allowed fields and references, permissions and freshness. Keep results editable and require a separate save.

See [Claude Code bare mode](https://code.claude.com/docs/en/headless#start-faster-with-bare-mode), [authentication](https://code.claude.com/docs/en/authentication), [usage terms](https://code.claude.com/docs/en/legal-and-compliance) and [API errors](https://platform.claude.com/docs/en/api/errors).

A Subscription handoff is an external assistance exchange. It does not create a trigger Subscription or a delivery Handoff. Recheck permission and source revisions immediately before every export, on return and before application. If access changed, release no content and require a new preview.

## Claude Code preferences

Use the existing Preferences settings overlay under Application and the interactive `mission-control config claude` command. Keep the selection in a private server record bound to the individual account and provider host. Before first setup, establish the instance account on deliberate save under the existing setup lock. Keep credentials out of the preference. Trusted agent policy still applies. Keep method checks local. Describe a detected key without claiming authentication or credit. In a separate session, the user verifies the active login.

Read the saved method on entry. Leave it unset until explicitly saved. Keep diagnosis and method changes in configuration. A missing or unhealthy preference offers settings and manual continuation. Return to the draft. Bind each preview to the saved revision and recheck it before transfer, on return and before application. A switch, clear or switch back invalidates earlier consent.

Use the [approved Claude Code settings](claude-connection-settings.html) for placement, diagnostic hierarchy, Edit, Save and Cancel. It supersedes [the earlier example](assist-usage-method.html). Opening settings never sends or resumes a request. Keep the activity draft and require a fresh review when the saved connection changes.

## Enterprise compatibility

Add the third choice only in Settings → Application → Claude Code and `mission-control config claude`. See the [Bedrock guide](https://code.claude.com/docs/en/amazon-bedrock) and [bare mode](https://code.claude.com/docs/en/headless#start-faster-with-bare-mode). Bind approval to the host route, region, model and saved revision. A generic third-party status cannot identify Bedrock. Distinguish host configuration from a successful request and leave billing unverified.

Use the same isolated turn for an explicit Bedrock route with region, model and environment credentials. Allow only the required AWS variables, disable metadata lookup and preserve policy checks. Never import a profile, run a credential helper, refresh SSO or inspect credential stores. For permitted profile or SSO configurations that need an external session, explain that limitation before the person confirms a guided transfer. Keep that result separate from native use. Reject unknown, conflicting and changed configurations. Preserve the draft and point to Settings with safe IAM, login, model or region checks where supported by evidence.

Preserve the ordinary Agents and Studio launcher, including probes, trusted configuration, model, session resume, policy, MCP, allowed environment, home and working directory. Compare the Agents panel against 7f37fa34 and f7af71c4 with synthetic data and no Anthropic key. Gate delivery on a streamed reply and same-session follow-up before configuration and after each saved choice.

For real enterprise verification the owner attests the build, host and workflow separately for Agents, native assistance and external transfer. Record pending, confirmed or failed. Historical success establishes the baseline only. On failure offer an editable, discardable summary for manual feedback. Allow only public build and platform labels, surface, stage, safe reason codes and expected and observed outcomes. Never attach raw logs, prompts, replies, identifiers, environment values, endpoints or paths. Never submit automatically.

## Account default and assistance override

The [shared Claude Code provider](claude-provider-connections.html) supersedes the earlier preference hierarchy. Retain the earlier settings reference for diagnostics. Preserve all references through archive. Bind reusable connections to stable account, provider, host and profile identities. Keep the existing trusted Claude Code configuration as the inherited connection on upgrade. Agents, Studio, setup and issue assistance resolve the same account default. Only an explicit saved assistance override changes the latter two. Keep that override pinned across default changes until the person resets it. Show the affected surfaces before saving in Settings or CLI configuration. Cancel preserves the current choices.

An inherited connection grants no additional permissions or consent to spend. Keep the old launcher on its original route and check stricter assistance requirements separately. If a selected route is missing, unsupported or cannot be established, stop or allow a permitted guided transfer on that same route. Never rebind a session silently. Invalidate stale previews and check the binding before transfer, on return and before application. Never send merely because a setting changed.

### Owner decision

On 2026-12-16 Damian approved the shared provider design and the revised reference (SHA-256 `d0856355e9700e83b046f7c5768935ee5a04c2e03127901edce9bd9797974325`). The dictionary distinguishes the Account default from a pinned Assistance override within the Claude Code preference. Existing sessions and enterprise permissions stay intact. This decision authorizes no live calls, spending, merge, release or deployment.
