---
title: Workflows and scoring
summary: Check what a workflow stage requires and trace a score or a failed gate to its source.
order: 2
---
# Workflows and scoring

Press `3` to open **Intent** and choose a project. Start in **Plan** to see
which stage a change has reached. For a score on a specific document, open
the document in **Review** or **Knowledge Base** and select **Scoring**.

## Inspect a stage in Process

You can check another stage without changing the work you selected in **Plan**.

1. Press `3` and select a change on the **Board**. Press `Escape` to close the inspector.
2. Select the workflow name above the board to open **Process → Workflow**.
   You can also select a lane name to go straight to that stage.
3. Choose **State Machine** or **BPMN 2.0**. Select a stage to see its full
   name, required **Inputs** and expected **Outputs**. Use the arrow keys to move between
   stages and `Enter` or `Space` to select one.
4. Switch diagrams to see the same stage. Use **Zoom in**, **Zoom out** or
   **Fit diagram** to adjust the view. On a narrow screen, scroll down the stages.
5. Close the details or press `Escape` to return focus to the stage.
   **Navigate Back** (`Alt+Left`) returns to the same Plan view and change.

![Process showing Share a resource with the review stage selected and its inputs and outputs below the diagram](/assets/screenshots/process-workflow.png)

Each enabled stage appears once. A number on a stage counts active changes.
A stage with no changes still has a contract. Status and file paths appear
only for the selected change in its own stage. If the workflow has problems,
you can see the count, messages and sources above the diagram.

### Read the contract

Each entry names an artifact kind and its producer, if specified.
For the selected change, look for these statuses.

| Status | Meaning |
| --- | --- |
| `Present` | Mission Control found the artifact. The panel shows its path in the workspace. |
| `Stale` | The artifact is there, and it is not valid now. |
| `Missing` | The change does not have the artifact. When the stage expects it from one producer, the panel names that producer. |
| `Not tracked` | Mission Control has no source for this kind. The artifact can exist. |

The panel names the layer and source of each entry, such as `Preset` and
`openspec-sdlc-v1`. Entries that share a source list it once. If a layer
lacked permission to make a change, the entry shows the file and the reason.

- **Workflow that does not have the stage of a change:** The panel names the
  stage and the workflow, and shows no entry. This occurs when the selected
  workflow is for a different method, such as `lid-v1` for an OpenSpec change.
- **Workflow unavailable** — If loading fails, check the message in Process.
  Check that the workspace is available and reconnect if necessary.
- **Name of the workflow:** The Plan header shows the effective workflow and the
  score floor that the gates use.
- **Workflow of your own:** `Settings` lists three built-in workflows
  (`openspec-sdlc-v1`, `regulated-bpmn-v1`, `lightweight-rfc-v1`) plus
  `Custom Project Diagram`. When `.mission-control/workflow.toml` selects
  another workflow (a workspace or policy pack, or `lid-v1`), `Settings` shows
  its name first and keeps it when you save a different setting.

The [workflow packs guide](workflow-packs.md) has the format of a pack, the
layers and their permits, and each problem of a workflow.

## Scorecards, gates and the Scoring tab

Mission Control scores documents, live intent items and workspaces from
validation facts and rule weights, and evaluates SDLC workflow gates in Rego.

![Mission Control Review view with the Scoring inspector tab open showing the document score, scored parts, findings, container summary, and rubric explanation](/assets/screenshots/scoring-tab.png)

- **The Scoring tab:** In both Review (`Metadata`, `Comments`, `Scoring`) and
  the Knowledge Base reader (`Links`, `Comments`, `Scoring`), the **Scoring**
  inspector tab appears after **Comments**. It loads the open document's
  scorecard on demand when you select the tab, and stays selected as you open
  other documents in the same perspective. Documents from a mounted folder
  outside the workspace tree show that a score is not available.
- **Exact scores and shown scores:** Inside the **Scoring** tab, every score
  appears as the exact decimal text from the server (such as `97.17` or
  `89.99`). Outside the tab (on the Plan board, Change & Gate Inspector,
  **Metadata** gates card, and workspace summary), scores are cut to one decimal
  place with no rounding up (so `89.99` displays as `B · 89.9` and `92` displays
  as `92`). Unscored targets show `No score` and no grade letter.
- **Rule problems and the Error Findings gate:** When a scoring rule cannot run
  or a policy file fails to load, the **Scoring** tab lists the count and each
  rule problem before the scored parts and states that the score is not
  complete. The default workflow policy includes an **Error Findings** gate that
  fails when an item has any error finding or rule problem. An unscored item
  passes the score floor gate with `no score`.
- **Jump to source:** Activating a finding or scored part that has a file line
  switches the reader to **Source** mode, scrolls that line into view (including
  lines normally collapsed in long files), and keeps the **Scoring** tab
  selected. Controls are active only while the scorecard fingerprint matches the
  loaded document text; if the file changed, the page reloads both once and
  shows a notice if the fingerprints still differ. Findings do not add
  highlights or pins to the prose; clicking a comment mark still opens the
  **Comments** tab.

### Read the score for an intent item

- **Container drill-down and rubric:** When a document belongs to a live intent
  item, the **Scoring** tab shows the item's score with a button to view the
  item's scorecard (each member, the lowest member, and the count of scored
  members) and return to the document. At the end of the tab, the rubric shows
  the formula, the grade bands, each weighted rule with its source and layer,
  and the digest (a label, not a proof of equal rules).
- **Configuration.** Server scores read only the committed project files of
  the workspace. They ignore settings
  from `mission-control.local.*`, user or system files, or environment
  variables, so a personal setting can make `mission-control kb validate` differ
  from the **Scoring** tab. A rule pack or Rego policy of a bundle layer must
  live inside the folder of that bundle.
- **Upgrading the server (breaking contract change):** `evaluate_workspace_sdlc`
  and `save_workspace_workflow` now return decimal outcomes instead of integer
  scores, and `read_scorecard` and `read_rule_plan` are new. Load each open
  page of the web UI again after upgrading a server; if an open page receives a
  reply it cannot decode, it shows a notice naming the command and asking you
  to load the page again.

## Next steps

- [Inspect the rules behind a score](workspace-checks.md#inspect-rules-in-the-rules-view) or [read and comment on a document](review-documents.md).
- [Manage live workflow runs](project-commands.md#manage-live-workflow-runs) from the terminal.
