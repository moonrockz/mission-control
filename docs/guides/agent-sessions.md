---
title: Agent sessions
summary: Start a conversation about a rule, review a reply and return to previous sessions.
order: 3
---
# Agent sessions

Press `3` or select **Agents** in the strip. Check the workspace name above
**Sessions** before starting work. If there is no workspace, select a project
first. Sessions with the latest activity appear first. Search by filename,
action, agent, model, or session ID. The last characters of the ID distinguish
similar sessions. Select a row to load its conversation.

![Sessions for the active workspace showing Edit Product: kb/billing and New Product Assist form sessions with Sonnet 4.6 and Fresh context provenance badges](/assets/screenshots/agents-sessions.png)

## Start beside a rule

In [**Rules**](workspace-checks.md#inspect-rules-in-the-rules-view), select **Enlist agent** to work on an existing rule pack. Check
the filename and **Read-only** above the prompt. With **Read-only** you can
review a verified proposal before you apply it. **Workspace write** lets the
agent edit files directly when the workspace permits it.

![Rule pack prompt with Claude Code, a model, effort and the send arrow](/assets/screenshots/agents-composer.png)

Choose the agent, **Model** and **Effort** below the prompt. **Default** uses
the configured model. Select **Custom…** to enter another model ID. A suggested
model may require access from your provider. **Auto** leaves effort to the
agent. Other levels appear when the installed command and model support them.

## Send a prompt and read the reply

Press **Enter** to start a session or send a follow-up. **Ctrl+Enter** and
**Cmd+Enter** also send. Use **Shift+Enter** for a new line. Press **Escape**
to close the agent list. You can also select the arrow to send.

While the agent replies, you see the text as it arrives. When the reply ends,
headings, lists and tables appear. Use the controls above code to wrap long
lines or copy the code. Zoom in on a diagram or open it full screen. A link
to a known workspace document can open it in the Knowledge Base.

Use **Open in Agents** for more space.
Your draft follows you. **New session** brings back any unsent starting prompt.
A follow-up keeps the session’s agent, action, target and permissions. You can
change model and effort for that turn. Drafts stay in this page until you
reload or switch workspaces.

## Archive or resume

**Active** includes running sessions and conversations you can continue.
Select **Archive session** on a ready or failed conversation to move it to
**Archived**. Select **Restore session** to continue. Closed sessions stay
read-only. Archiving saves only session IDs in this browser or desktop profile.
If local storage is unavailable, the choice lasts until you reload.

## Retry a turn

- **Retry** sends a failed or interrupted prompt as a new turn with the current
  model and effort. It keeps any other follow-up draft.
- **Retry safely** appears if the connection dropped and Mission Control could
  not confirm the result. It sends the same request ID, prompt, model and
  effort again so the server can recognize a turn it already accepted.

## Session provenance

Each session card and transcript header shows compact badges for the session's
**latest committed provenance** once recorded. Historical sessions recorded
before provenance tracking have no provenance badges.

- **Model badge:** Appears when a model ID was recorded for the latest turn,
  displaying its friendly label (such as `Sonnet 4.6` or `GPT-5.4`) or the raw
  custom model ID.
- **Context badge:** Shows **Fresh context** (verified fresh session start),
  **Inherited context** (resumed external session), or **Unknown context** (a
  follow-up or historical turn without a fresh-context proof).

Provenance badges never include private reasoning text or raw internal proof
references.

## Review Assist form history

`Assist form` turns from **Products** Studio appear in the active workspace's
**Sessions** list with a short structural label (`New Product`,
`New Product Suite`, `New Component`, or `Edit Product: <name>`) alongside the
**Assist form** action label and latest provenance badges. Create labels never
store unsaved titles or placement paths, and edit labels come only from the
verified resource on disk. Select a row to inspect its status, provider, prompt,
token usage, read-only tool activity and reasoning, and the verified outcome
summary (per-field review cards live in **Products** Studio).

- While a turn is running, you can select **Cancel** in the Studio Assist panel
  or **Cancel turn** in the **Sessions** drawer/view.
- Finished `Assist form` turns are **history-only**: Mission Control omits the
  follow-up composer, **Retry**, file proposal **Apply**, and historical merge
  controls. To ask for fresh suggestions against your current draft, return to
  **Products** Studio and select **Assist form**.

## Find work for a milestone

**Find work with an agent** in the [Roadmap view](planning.md#ask-an-agent) starts a
read-only session with the action **Link work**. Each suggestion has the controls
**Link** and **Not this**. The session stays in **Sessions**, and Mission Control
reads the list of work again for each reply.

## Find what was lost in a damaged ledger

**Find what was lost with an agent** on the [Repair records screen](damaged-records.md#find-what-was-lost-with-an-agent)
starts a read-only session with the action `repair-records`. Damaged and set-aside
record text appears in the editable prompt box so you can redact any private paths
before sending. Validated effort, link, and withdrawal suggestions can be added
once the repair is confirmed.

## Next steps

- [Repair damaged ledger records](damaged-records.md) covers checking, repairing, and undoing private workflow ledger repairs.
- [Review the rule definition](workspace-checks.md#three-panes) in the workspace.
- [Request product field suggestions](products.md#assist-form-read-only-ai-suggestions) in Products Studio.
