# Design

## Context

A user asks about a rule from the drawer and later reads the same session in Agents. Both surfaces share a composer and turn card. The server may fall back from MCP to a batched JSON catalog.

## Goals / Non-Goals

Support this conversation across surfaces and providers. Preserve existing policy, session storage and tool permissions.

## Decisions

### UI-1. Send through the existing action

Use the same validity and action as the arrow. Handle composition and prevent native newline only for handled submissions at the browser boundary. Keep Shift+Enter native. Close menus before outer Escape handlers.

### UI-2. Render at turn completion

Keep active text as escaped preformatted text to avoid reparsing every delta. Pass the existing diagram host and view state to the shared preview when settled. Scope scrolling to wide content. Use existing link resolution only where a workspace destination is known.

### CTX-1. Ground each hosted turn

Add an optional view_context string to StartAgentSessionRequest for the launch screen and selected item. Old clients omit it. Quote it as data, limit its size, and never use it for permissions or as an authoring target. Only the bound target persists across turns. Use server-owned workspace and action metadata and supplied target data, quoting untrusted labels as data. Add short guidance for inspecting live state through the available catalog or MCP, never promising unavailable CLI access. Use ordered complete sections with UTF-8 accounting and a small orientation cap. Preserve advisory paths when space allows. Do not load referenced files. Preserve required authoring content, schema and omission metadata. Charge the UTF-8 prompt and system content against 65,536 bytes, with at most 1,024 extra bytes of orientation. Recheck each replacement bridge prompt before adding guidance. The tool protocol owns its schema and catalog transport separately. If required content fills the allowance, omit optional orientation.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Slow diagrams during streaming | Defer rich controls to completion |
| Auto fallback changes tool transport | Bind guidance to actual provider invocation |
| Large labels crowd out context | Omit sections and preserve the prompt |
