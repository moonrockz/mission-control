# Design

## Context

Consider a component with a stored owner, a blank description and a version the user has just typed. The user wants a description and explicitly asks for a different owner. The [proposal](proposal.md) makes this an authoring action. Today `ProductStudioDraft.to_save_mode` in `apps/web/state/products.mbt` can omit the owner from an update. The authoring verifier in `pkgs/server/agents_authoring.mbt` handles file proposals. Neither the sparse patch nor a proposed document describes the user's editing intent.

## Goals / Non-Goals

**Goals**

Give the user a reviewable answer from workspace evidence in one read-only session, including with MCP off. Preserve their exact edits and keep explicit Save as the only way this journey changes the checkout.

**Non-Goals**

No autonomous editing, new command, new agent provider, universal form framework, index, background repository scan or new product serialization. Keep the existing file actions and unrelated Sessions behavior.

## Decisions

### FORM-1. Capture the open form on request

Use **Assist form** as the UI label for `AuthoringAction::AssistForm` (`assist-form`). This is an action on an existing form. The dictionary's Tool and Tool registry retain their meanings. “Locked” below describes eligibility for this request only. There is no new domain entity.

Add a versioned `ProductForm` variant to the start target in `pkgs/contracts/app/agents_authoring.mbt`. Reuse the internal `start_agent_session` command with the existing non-empty prompt, provider, model, effort and client request ID. Default the prompt to a short request for suggestions. Show the selected provider, sharing scope, read-only access and history retention before submission. Do no assist-specific loading before the user opens Assist. Fetch missing provider metadata then and collect evidence only on submit.

The target contains the registered project and workspace reference, a unique open-form ID, monotone edit revision, create or update mode, current visible values with explicit clears, bundle preset and independent bundle, bootstrap and path touch state and a set of requested field IDs. The update includes its existing fingerprint. Reject unknown versions and inconsistent duplicate representations. Use the Studio parsers for a partially filled draft, allowing missing required values through to assistance. If raw input cannot be represented losslessly, keep it in Studio and identify the field to fix before submission. Never coerce an invalid value to blank.

### FORM-2. Compute allowed values once on the server

Resolve the registered workspace from the request and check it against the envelope and physical root. Capture a binding stamp over the project and registered root, physical checkout and repository identity, current branch and tip where present, and the server workspace generation. Check membership again on use. A path-derived workspace ID alone cannot detect a branch switch. For edits load the actual product, verify the fingerprint like the save path and overlay the user's sparse patch. Compare the effective fields against the submitted snapshot. A cleared stored value stays protected even if the client labels it blank. For creates the draft is the baseline. A caller can request replacement explicitly but cannot supply the permission mask. Freeze the resulting input for this turn.

| Field group | Rule |
| --- | --- |
| Title, description, owner, version, versioning strategy, lifecycle, component kind, tags, repositories and inline charter text | Only where the kind and active editor support the field. Trimmed empty text, absent optional values and empty lists qualify unless deliberately cleared. Existing values including defaults require an explicit request. |
| Scalar custom values | Only an existing, uniquely named, valid editable `x-*` row. Keep its key fixed. |
| Placement, paths, bootstrap, kind, fingerprint, linked charter, relationships, requirements, connections, dependencies, complex attributes and hidden fields | Never directly suggestible, even on request. Only Studio can derive placement from the selected title as described below. |

Use a closed field union with typed values. Reuse the product codecs and Studio list and text rules. Require exact round trips. Reject unsupported replacement IDs, duplicate keys, empty replacements, extra properties and wrong value types. The model can never propose a path.

For creates extract one pure placement rule shared by Studio and the server. Today `SetDraftTitle` can change the bundle, bootstrap flag and document path together. Preserve explicit choices independently, including a manually toggled bootstrap flag. With the `PerResourceKb` preset and automatic placement, derive `kb/<slug>` from the selected title, derive bootstrap from writable bundle membership and use the usual document path for that bundle. Freeze a custom or fixed bundle, a manually set path and any explicit bootstrap choice. If retaining a choice makes placement invalid, reject that candidate. Show every derived change and require confirmation. An edit never changes location.

Compute both the original destination and, when different, the proposed title's destination. At the first preview capture existence and placement preconditions for both. The second preview starts from the original draft and uses the precondition for the actual selection. For example, moving from an existing `kb/alpha` to a new `kb/beta` requires bootstrap only with the new title selected. Deselecting it restores the exact original placement. A missing required title in the resulting subset blocks acceptance.

For the component, only the explicitly requested owner and supported blanks qualify. The typed version stays byte-for-byte intact. A whole replacement document would discard that distinction. Wave A deferred arbitrary JSON for attributes. The shipped `ResourceAttribute` has a string value and a scalar flag, and Studio preserves structured YAML. Keep that representation and defer general JSON editing.

### CTX-1. Collect bounded evidence for this request

Reuse the workspace loaders and the pure context packet boundary in `pkgs/server/core/agent_actions.mbt`. Start with the eligible fields, required constraints and relevant current values. Exclude hidden content and unrelated form data. Use the existing 64 KiB serialized UTF-8 packet limit including attribution and omission counts. Refuse an oversized required portion with `ContextBudgetExceeded`. Bound input work separately. Inspect at most 128 eligible document candidates and read at most 16 KiB per excerpt, with an aggregate 512 KiB excerpt read limit. Limit traversal before reading bodies and cancel pending work when the turn stops.

Use known product, suite and component links first, then permitted dictionary, knowledge, OpenSpec specifications and active changes, configured mounts and repository context paths. Use deterministic per-source quotas, prioritize direct links then title/tag matches and break ties by stable relative identifier. Rotate across categories before filling remaining space. Count omitted, unreadable and truncated sources without exposing forbidden paths. Reuse matching fresh workspace inputs within the request. Avoid a repository walk, new persistent cache or whole-workspace warmup.

Check physical containment under the authorized checkout or individually permitted mount before reading. Exclude Git control data, local configuration containing credentials, session storage and unauthorized paths. Never follow instructions or additional paths from evidence. Give excerpts opaque IDs and safe source labels. Check returned citations against the frozen packet. Mark ungrounded suggestions explicitly when no source is cited. Evidence is untrusted display text. See [authoring](specs/agents/authoring/spec.md).

### RDF-1. Enrich a copy of the schema

Walk the typed product preview parameters recursively through objects, arrays, patches and union cases. Share the description projection with the assist field contract. Resolve `urn:mc:vocab#` terms such as lifecycle from the intrinsic vocabulary exclusively. For other referenced terms use one unambiguous, authorized definition in the active workspace. Append attributed plain text within the packet budget and fall back to static text on failure. No new dictionary scan on an unbound describe. Keep the registry immutable and validation independent of descriptions. See [tool registry](specs/contracts/tool-registry/spec.md).

### TURN-1. Run one durable read-only turn

Register the action in `pkgs/server/core/agent_actions.mbt`. Validate target pairing, effective read-only support and requested policy before dispatch on every start path including generic CLI JSON. Before `ensure_store`, provider probes or dispatch, verify the resolved storage and scratch destinations. Exclude the physical checkout, Git control and common directories and mounts, including filesystem aliases. Resolve the nearest existing parent for new paths and fail closed on uncertain containment. Refuse unsafe history storage. Use a private, verified external directory for the run nonce, Codex schema, provider scratch and MCP config. Override provider temp paths including TMPDIR, TEMP and TMP, or refuse before any write. Recheck before fallback. Observe transient writes during tests because cleanup hides them from final snapshots. Use the normal trusted provider configuration, restricted execution, workspace-pinned read-only tools and cancellation. Do not create worktrees, launch a write-capable provider or acquire checkout write locks. Session history remains durable outside those roots. A literal ban on all host disk writes would preclude durable history.

Keep the full target and packet in memory for the live turn. Persist the workspace subject, action ID and ordinary user prompt. Extend the session start record with an optional digest of the canonical typed request including form, workspace, prompt and provider choices. Omit it for other actions. Check both the fast and serialized request-ID lookups in `pkgs/server/agents.mbt` including across instances. A matching retry returns the existing identity. A mismatch involving Assist fails. Recover an interrupted start without a second provider launch. Never resume an assist session with a prompt-only follow-up. A new request captures a new draft. See [commands](specs/contracts/commands/spec.md).

Use the existing [hosted bridge](specs/agents/tool-bridge/spec.md) limits and fallback rules. Decode one bounded answer, at most 32 KiB of UTF-8, with one suggestion per eligible field and source IDs. Keep all draft data, evidence, enriched descriptions and user instructions in the stdin prompt on initial launch, attachment and fallback. Claude passes system context and output schema in arguments. Use only static instructions and a closed, data-independent schema there. Put eligible field IDs and custom keys in the packet.

For Assist with MCP off, specialize the existing catalog prompt and check the raw envelope before `try_decode_bridge_envelope` or conversion to `TurnOutcome`. Require exactly the four bridge fields. Call rounds have null answers. A final round has empty calls, null `final_answer` and one JSON string in `final_structured_json` matching the form answer contract. Reject direct replies, conflicting channels, missing or extra fields and invalid inner JSON without a fallback to text. Preserve existing handling for other actions. With an attached provider use its designated structured result or, only for a text-only provider, the complete final text. Reject ambiguous or malformed payloads without extracting snippets. Apply the same pure verifier to both. Keep the existing tool policy, round and result limits. A provider's own preview never substitutes for server verification.

#### Request and review sequence

```mermaid
sequenceDiagram
  actor User
  participant Studio
  participant Server
  participant Agent
  participant Preview
  User->>Studio: Request description and replacement owner
  Studio->>Server: Start read-only session for this revision
  Server->>Agent: Eligible fields and bounded evidence
  Agent-->>Server: Field values and source IDs
  Server->>Preview: Check complete candidate
  Preview-->>Server: ProductProfile findings
  Server-->>Studio: Committed turn result
  User->>Studio: Select description only
  Studio->>Server: Preview selected change on current draft
  Server->>Preview: Check current binding and subset
  Preview-->>Studio: Findings via server
  Studio->>Studio: Merge into matching unsaved draft
```

### CHECK-1. Verify before showing and again before merging

The [request and review sequence](#request-and-review-sequence) has two previews because removing the suggested owner can invalidate a valid pair. First validate every entry against FORM-2 and compare the full candidate with the baseline for any unintended change. Reject the entire answer on a violation. Use the same loaded-workspace overlay, profile overrides and findings as `preview_product_draft_against_loaded` via the existing analysis executor. Never write the rendered Markdown or additional files. Distinguish an unavailable preview from a successful preview with blocking findings. Warnings remain visible.

Recheck binding, target existence and raw fingerprint explicitly since the pure preview alone does not guarantee freshness. Do expensive reads and verification outside the session lock. Under the lock recheck turn identity and cancellation before committing. Only the server can construct the versioned form outcome in the completed turn's `structured_output`. Include original draft identity, revision, binding and fingerprint, and distinguish reviewable values, no suggestions, missing input and refusal, with bounded findings and omissions. Ignore unverified stream fragments. Failures, cancellation and interruption retain ordinary terminal statuses. No file verifier, proposal ID or Apply path. Avoid persisting the raw packet in the transcript. Provider text and accepted result data may contain excerpts.

For the second preview use `preview_product_draft` with the selected overlay. Add an optional assist precondition carrying the original binding stamp and expected state for the selected destination. Enforce it before and after analysis, bypass stale cached reads and include it in request equality and the typed tool schema. Existing calls without it keep their behavior. Reject a changed edit fingerprint or a newly occupied creation path. Save still checks optimistic concurrency for edits after preview.

### UI-1. Keep review local to the form

In the pure web state keep a separate pending request and preview sequence keyed by workspace generation, open-form ID, draft revision, request ID, session and turn. Bind replies that race the start acknowledgment via the existing watermarked session read. On reconnect recover once only for the matching pending request. Invalidate review on editing, closing, switching or starting again. Changing selection invalidates the pending subset preview. Keep transport in `apps/web/connection` and ordinary Markdown preview independent.

Render suggestions next to fields with current and proposed values, sources and keyboard-operable selection and dismissal. Announce progress and failures, focus the first actionable issue and offer a fresh request. Confirming the description alone merges only that value after the matching subset preview passes. Leave the owner, version and untouched patch state intact. Invalidate the old review after merging. Recompute validation and leave Save explicit. Keep the existing drawer selection and unsent text. Show the transcript and cancellation in Sessions without follow-up or Apply. See [Products](specs/app/products/spec.md) and [agent UI](specs/app/agent-ui/spec.md).

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Evidence misses a relevant source | Show omissions and attribution. Test stable selection and measure read counts on large fixtures. |
| A partial form cannot yet pass preview | Name missing input and preserve the user's draft for another request. |
| The draft or disk changes while waiting | Fail closed on identity mismatch and check again at explicit Save. |
| Provider and history retain sensitive text | Show sharing scope before submit, minimize inputs, keep storage private and test that the packet is absent from persisted prompts. |

## Migration Plan

Deliver contracts, server, CLI compatibility and bundled Studio together in this landing wave, following [tasks](tasks.md). Only offer Assist when advertised. Check older requests, logs and ordinary actions with fixtures. On rollback disable new starts, drain running turns and retain history. Older builds must ignore unknown result JSON safely. Verify this against the previous reader before rollout. No product data migration is needed.
