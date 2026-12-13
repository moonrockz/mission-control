---
title: Workflows and scoring
summary: Check what a workflow stage requires and trace a score or a failed gate to its source.
order: 2
---
# Workflows and scoring

Press `3` to open **Intent** and choose a project. Start in **Plan** to see
which stage a change has reached. For a score on a specific document, open
the document in **Review** or **Knowledge Base** and select **Scoring**.

## See the workflow and its contracts in Plan

**Plan** has five views: `Board`, `Intents`, `Specifications`, `State Machine`
and `BPMN 2.0`. The last two draw the workflow of the workspace and show what
each stage needs.

![Mission Control Plan State Machine view showing the five stages of the workflow with Propose active, one workflow problem for a refused waiver, and the State Contract panel with Proposal present and Task list missing](/assets/screenshots/plan-state-machine.png)

| Part | What it shows |
| --- | --- |
| Diagram | One node for each stage of the workflow that is on, in order, with the number of changes in the stage. A workflow with more than six stages scrolls sideways. |
| Stage controls | One button for each stage, below the diagram. A stage with a change opens its first change. A stage without a change shows its contract with no status. |
| **State Contract** panel | The **Required Inputs** and the **Expected Outputs** of the stage of the selected change. |
| **Workflow problems** | The number of problems of the workflow, and each problem with its message and its source. It shows only when there is a problem. |

Each entry of the panel has the label of its artifact kind and, when the
workflow names one, its producer. For the selected change, an entry also has a
status as text:

| Status | Meaning |
| --- | --- |
| `Present` | Mission Control found the artifact. The panel shows its path in the workspace. |
| `Stale` | The artifact is there, and it is not valid now. |
| `Missing` | The change does not have the artifact. When the stage expects it from one producer, the panel names that producer. |
| `Not tracked` | Mission Control has no source for this kind. The artifact can exist. |

Below each entry, the panel names the layer and the file that set it, such as
`Preset` and `openspec-sdlc-v1`. When a layer tried a change that it has no
permit for, the entry shows that refused step with its file and its reason.

- **Workflow that does not have the stage of a change:** The panel names the
  stage and the workflow, and shows no entry. This occurs when the selected
  workflow is for a different method, such as `lid-v1` for an OpenSpec change.
- **Reply that did not load:** The panel says that the workflow is not loaded,
  and shows no entry.
- **Name of the workflow:** The top bar and the project facts show the title of
  the effective workflow and the score floor that the gates use.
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
