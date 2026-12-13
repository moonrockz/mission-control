# Tasks

## 1. Capture product forms and enforce field eligibility (moonbase-lyt.15)

- [x] 1.1 Add the versioned ProductForm target, closed field and suggestion types and verified outcomes in FORM-1. Verify old requests, unknown versions, Unicode, explicit clears, typed lists and sparse edits with independent JSON fixtures and four-target round trips in tests/agents-laws.
- [x] 1.2 Implement FORM-2 for all three resource kinds. Prove locked fields survive arbitrary suggestion sets in tests/products-laws. Cover defaults, changed and unchanged values, deliberate clears, unsupported fields, duplicate keys, complex attributes and title-derived placement.
- [x] 1.3 Block title assistance on review finding P2 (creation destination) until shared placement tests in tests/products-laws prove the selected and deselected title produce the correct destinations for existing and new bundles, bootstrap transitions, explicit overrides and manually chosen paths.
- [x] 1.4 Document supported fields and compatibility in the authoring contract guide. Check the examples against the fixtures and regenerate public package interfaces. Keep Assist unadvertised until a verified turn can run.

## 2. Prepare evidence and enrich product parameters (moonbase-lyt.16)

- [x] 2.1 Implement CTX-1 collection from the registered workspace. In tests/agents-acceptance exercise every source class, physical boundaries, missing sources, cancellation and the candidate and read limits with instrumented loaders.
- [x] 2.2 Implement the pure packet selector. In tests/agents-laws verify deterministic ranking, Unicode byte limits, required-target overflow, optional omissions, citation membership and hostile document text.
- [x] 2.3 Implement RDF-1 for bound preview and form parameters. In tests/tool-registry-laws and tests/tool-registry-acceptance check nested terms, competing intrinsic definitions, missing or ambiguous definitions, isolation between workspaces and unchanged schema validation and exposure.
- [x] 2.4 Document evidence selection, limits and fallback in the agent guide. Compare its example against a fixture with a truncated mount and MCP off.

## 3. Verify read-only form turns and selected previews (moonbase-lyt.17)

- [x] 3.1 Implement TURN-1 start validation and replay binding. Verify concurrent starts across instances, mismatched request IDs, partial commits, restart, older session records and rollback readers in tests/agents-acceptance. Test unsupported policies, unregistered workspaces and an unsafe history location before provider invocation.
- [x] 3.2 Block provider launch on review finding P1 (temporary writes) until instrumented tests/agents-acceptance observe zero writes throughout startup, turns, cancellation and cleanup with unsafe history, temporary and MCP locations including aliases into the checkout, Git directory and mounts.
- [x] 3.3 Block form answers on review finding P1 (answer channel) until provider fixtures prove private input arrives only over stdin, a strict structured bridge final succeeds and direct, malformed or dual-channel bridge replies fail before conversion. Check both providers, attachment and automatic fallback.
- [x] 3.4 Pass the packet and typed answer contract through both hosted modes. Test restricted shell-free completion, batching, denied writes, fallback, required attachment failure and malformed or oversized answers with deterministic provider fixtures in tests/agents-acceptance.
- [x] 3.5 Implement CHECK-1 candidate overlay and profile verification. Test workspace overrides, additional files, unavailable preview, warnings, errors and changed targets in tests/products-acceptance. Compare checkout, Git and mount snapshots before and after each outcome.
- [x] 3.6 Add the optional preview precondition and corresponding tool schema. Verify normal requests still decode, cache entries cannot cross preconditions and stale edit and create targets fail in tests/tool-registry-laws and tests/products-acceptance. Exercise both title selections and a changed bootstrap destination.
- [x] 3.7 Publish the action and persist only the authoritative outcome alongside normal history. Test cancellation races, interrupted turns, session replay, generic CLI target parsing, rejected follow-ups and Apply, and unchanged file authoring with tests/agents-acceptance and launch scenarios. Verify documented CLI behavior against the built command.

## 4. Review suggestions in Products Studio (moonbase-lyt.18)

- [x] 4.1 Add on-demand form capture and read-only provider choices. Test default locks, explicit replacements, incomplete inputs, disconnected state and zero assist reads on ordinary navigation in web state tests and tests/web-laws.
- [x] 4.2 Implement UI-1 request, cancellation and reconnect handling. Exercise late starts, duplicate terminal events, workspace A to B to A, reopened forms, history-only viewing and preservation of an unrelated drawer prompt in tests/web-laws.
- [x] 4.3 Render inline suggestions, sources and findings. Verify keyboard navigation, focus, dismissal, subset preview, intervening typing, changed selection, confirmed placement changes, explicit Save and independent Markdown preview in web state tests and browser scenarios for create and edit.
- [x] 4.4 Update Products and Sessions guides and screenshots, including what leaves the workspace and what history retains. Check the published examples and screenshots against the UI, rebuild with `mise run web:bundle` and verify freshness with `mise run validate`.

## 5. Verify the integrated landing wave (moonbase-lyt.19)

- [x] 5.1 Run an end-to-end create and edit with MCP off and a connected adapter. Verify equivalent reviewed values, no checkout or mount changes before Save, bounded reads on a large fixture and no new background work on the performance wave's workspace switching journeys.
- [x] 5.2 Complete independent code, wire-format and boundary reviews, documentation review and delivery checks. Verify corrections with regressions and pass Strict checks including `mise run check`, `mise run test:browser`, site checks and `mise run validate:openspec`.

## Workflow follow-up

- Archive the reviewed change, validate the merged specs and close the corresponding Beads tasks with evidence.
- Use one Wave B integration pull request. Keep the campaign release subject to owner approval.
