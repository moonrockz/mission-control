# Design

## Context

See [the proposal](proposal.md). In Rules, Sam selects **New rule pack** to check that accepted proposals have a decision date. Sam wants to draft a rule beside the policy, then compare the result with an earlier session in the same workspace.

The drawer already owns the composer, live transcript and verification controls. The strip maps Agents to `NotReady` in `apps/web/chrome/list_column.mbt`. In `pkgs/server/agents.mbt`, start accepts a model and send selects the configured default. Neither accepts effort. Session summaries have an action and ID but no title.

## Goals / Non-Goals

Keep the rule, permission and next action easy to find at drawer width. Give the same session more space in Agents. Keep the active workspace name visible. Use one transcript, one event subscription and one submit path. Keep drafts in memory. Do not add a new session store or change the permissions that an agent can obtain.

## Approved mockup

[Explore Sessions, the Rules drawer and a new session](mockups/sessions.html). The examples use local sample data.

## Decisions

### UI-1. Write beside the rule

Sam sees **Author Rego Rule** and **Read-only** on one line above the prompt. A file control inside the prompt shows `rules/custom-rules.yaml` once. It opens the existing choice of pack, file type and path. Replace the collapsed label while editing. Keep an invalid path open with its error. Hide target controls for General. Offer an explanation for an unavailable action or agent in its picker.

Anchor agent, model and effort along the lower edge of the text area. One send arrow has the accessible name **Start session** or **Send follow-up**. Use compact labeled selectors with a visible focus ring. The path can wrap. At 320 CSS pixels the toolbar can break onto a second line. Keep write access explicit even when the picker closes. A single settings menu would hide that decision.

Reuse the Moonrockz theme roles for background, panel, foreground, muted text and the active control. Use the shell font for labels and monospace for paths. Reserve the strongest accent for Send. Keep long version strings and descriptions in the choices. Escape dismisses the innermost editor first. Use the existing focus effects to return to the trigger.

### RPC-1. Send the choices Sam can see

**Agent** selects a CLI provider. **Effort** requests a reasoning level for this turn. The project dictionary has a Model catalog and Model policy for workflows. Neither proves which models a local login can use. Keep these UI labels separate from workflow policy.

Extend provider status with optional model suggestions, each with a list of effort levels, and a separate list for the default model. Filter suggestions by provider from the existing catalog in `pkgs/server/runs/live_policy.mbt`. Treat IDs as suggestions, retain a custom ID input and make no claim about account access. Combine a tested provider and model mapping with the installed command probe. For an unknown combination offer only **Auto**, which omits the override. Explain this by the control. An unavailable model can still fail at the provider. Keep the draft on refusal.

Sam chooses a suggested model and High. Map the optional wire choices to a validated model name and a closed effort type in the agent core. Pass both through start, send, the provider copies of the turn request and the pure argument builders. Recheck the options after the existing duplicate request lookup and before committing a new turn. Check the effective mutation policy separately. Clear both overrides on an agent change and invalid effort on a model change.

Local help for Claude Code 2.1.346 lists `--effort`. Codex CLI 0.177.4 lists `-c model_reasoning_effort` in exec and resume help and marks `-c` deprecated. Verify the mappings with isolated provider fixtures. Help alone cannot confirm that a model accepts a level. Omit flags for defaults and retain the current prompt separator and resume order.

### UI-2. Expand the conversation

Sam selects the robot in the strip or **Open in Agents** in the drawer. Preserve the current workspace, rule path, prompt and choices. The [surface transitions](#surface-transitions) use the existing strip selection and drawer visibility. The root composes the Agents body and passes the Sessions view into chrome as content or a callback. This avoids a dependency between layer 4 siblings. Keep notifications and transport in `connection`.

#### Surface transitions

```mermaid
stateDiagram-v2
    Other --> Drawer: Enlist agent on a rule
    Drawer --> Agents: Select Agents
    Drawer --> Other: Close
    Other --> Agents: Select Agents or press 6
    Agents --> Agents: Select a session or New session
    Agents --> Other: Select another strip item
```

Only one surface mounts the prompt. In Agents the top bar and palette focus Sessions, revealing a collapsed column or opening the small-screen sheet. Elsewhere they open the drawer and restore focus on close. The drawer can still show its session list. In Agents, open a new General prompt on first entry without a draft or selection. Keep a separate new session draft and a follow-up draft per session in the current workspace. A contextual action must not silently replace an unsent prompt. Offer to keep or replace the draft when its target differs.

### HIST-1. Find an earlier session

Sam sees the workspace name above Sessions, filters by agent or action and selects a row. Show a short target label from the summary target, such as a rule filename, with the action as fallback. Show the agent, status, turn count and a unique session ID suffix. Extend the suffix on collision. Search the full ID, label, action and agent locally. No prompt text enters the list. Load a transcript only on selection.

The existing list operation takes the first occurrence of each stream in the global log. Traverse the scan in reverse and take each stream once to order by latest activity. Apply the workspace filter. A session sequence only orders events inside one session. Never infer dates from IDs. Refresh on entry, on demand, after submit and on reconnect. Update known rows on committed events without reloading the list for every text fragment.

Key catalog requests, results and errors by workspace and refresh generation. Invalidate selection, filters, drafts and outstanding reads on workspace change. Drop late events for other workspaces or unknown sessions. Retain an outstanding frozen submission separately with its original workspace. Reconcile it only there. Without a workspace, offer project selection and skip all list calls.

### UI-4. Organize sessions in the active workspace

Show Active and Archived under Sessions. Archive and Restore change a workspace preference in this browser or desktop profile. Store only session IDs. Ready and Failed sessions can move between tabs without losing drafts. Always show Running and Cancelling sessions in Active. Show Closed in Archived with no restore or write controls. Archived conversations are read-only until restored. If storage is unavailable keep the choice in memory for this page. Preserve a selected session as it moves.

Use the Claude Code pixel mark and the white OpenAI knot for Codex in dark mode, with a dark knot in light mode. Keep the name beside the decorative icon in the picker, prompt, transcript and session rows. Keep the neutral robot for the strip.

### UI-3. Continue and recover

Keep the agent, action, target and mutation policy fixed for a follow-up. Seed model and effort from the last choices for that session in this page, or use the defaults on a fresh load. Keep the transcript scrollable above the composer. Preserve the existing verification, apply, cancel and failed-turn controls.

Extend reconnect handling beyond `agents.open` to the full Agents view. Keep the current session ID and read generation checks and the committed sequence watermark. **Retry safely** replays the exact frozen request. **Retry** starts a new turn with the failed prompt and current choices and leaves any other draft intact.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Changing a record breaks MoonBit callers | Update all constructors and generated interfaces together. Exercise old payloads on four targets. |
| Effort support varies by model and command version | Start with verified combinations. Use Auto when evidence is absent. Report provider errors. |
| The history scan grows with the event log | Reuse the current scan. Filter in memory and avoid separate transcript requests for each row. |
| A reply arrives after navigation | Test out-of-order list, submit and detail replies across workspaces, including A to B to A. |

## Review and verification

The independent adversarial review of the proposal on `fa2dd017` identified three cases. For HIST-1 compare registered workspace references so path and URN starts appear together across restart. For RPC-1 check committed request IDs before mutable provider checks and repeat the lookup under the commit lock. Project the old provider and session fields explicitly in CLI JSONL. Cover these cases in native server tests and four-target codec tests. Use generated interface checks and laws for the wire choices. A formal proof would not exercise process arguments, storage or navigation.

## Migration Plan

Ship the server and embedded UI together. An older reply with no options offers default effort only. Keep the CLI JSONL format and stored events unchanged. Roll back the server with its matching bundle. A page reload clears unsent drafts. No event rewrite is necessary.
