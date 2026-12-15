---
title: Workspace checks
summary: Inspect dictionary terms, trace a rule and jump from a problem to the affected file.
order: 2
---
# Workspace checks

Select **Knowledge** or press `5` to inspect a workspace. Use **Data Dictionary**
for the terms it recognizes and **Rules** for the checks it runs. To start
from a reported problem, [open the Problems panel](#see-the-problems-of-a-workspace).

## Intrinsic concepts in Data Dictionary

Every workspace Data Dictionary includes Mission Control's read-only built-in
`mc:` (`<urn:mc:vocab#>`) vocabulary, with concepts such as `mc:Product`,
`mc:ProductSuite`, `mc:Component`, `mc:Charter`, `mc:RequirementsDocument`,
`mc:Connection`, `mc:Resource`, and `mc:KnowledgeBundle`.

- By default, `[ui.dictionary] show_intrinsic` is `false`, so intrinsic
  concepts are hidden from **Knowledge** → **Data Dictionary** and the `@`
  Command Palette search (and never trigger Prose Term Audit findings).
- Select **Show intrinsic (N)** in the Data Dictionary graph bar or empty state
  to toggle visibility immediately (saving only `[ui.dictionary]` to the local
  project override when writable, or to the user configuration otherwise).
- Open **Settings** → **Data Dictionary** to configure **Show intrinsic
  concepts** (**Hidden** / **Shown**), inspect the active provenance
  (**Default**, **Global**, **User**, **Project**, **Local Project**, or
  **Environment**), and save to a chosen **Save Scope** (**Local Project**,
  **User**, or **Global**).

![Mission Control Knowledge Data Dictionary with Show intrinsic selected, listing the read-only Mission Control Intrinsic concepts and the Charter concept in the detail pane](/assets/screenshots/data-dictionary-intrinsic.png)

To add, edit, format, and audit project terms from the terminal, see
[Record and audit domain terms](domain-terms.md).

## Inspect rules in the Rules view

In the **Knowledge** perspective, select **Rules** after **Data Dictionary** and
**Knowledge Base** (or open the command palette with Ctrl+K / Cmd+K and run
`Navigation: Open Rules`) to inspect the exact rule plan that the server uses
for validation and scoring in a live workspace.

![Mission Control Knowledge Rules three-pane inspector showing the Policies list, a project rule pack with filter chips including With definition and digest, and the Definition tab rendering the selected YAML rule in the syntax-highlighted code viewer](/assets/screenshots/knowledge-rules.png)

### Three panes

- **Policy list (navigation dock):** Lists **All rules** first, then the
  **Policy root** group (committed project configuration, built-in profiles and
  rule sets, `merge`, and policy-root rule packs and Rego policies), one group
  for each bundle that declares a bundle layer, and **Gates** (`mc.gates`).
- **Rule list (first canvas column):** Shows the header of the selected policy
  (kind, layer, check result, test counts, short 7-hex digest with the full
  `fnv1a64:...` fingerprint as accessible name and tooltip, score note, and
  declared vs. in-plan rule counts when they differ), the **Refresh** button,
  a scope selector when viewing **All rules** or a bundle-only policy, filter
  chips, and the rules in merge order.
- **Rule detail (second canvas column):** Shows the selected rule's name, pills
  (effective severity, weight or `no weight` / `no points`, inactive state,
  `overridable`, `replacement refused`), and up to four tabs:
  - **Rule:** Description, inactive or refused-replacement note based on final
    rule states, canonical YAML flow selector and check text, defining policy
    and layer, counted facts, severity with default, and weight with default.
  - **Definition** *(shown for rules backed by a workspace YAML rule pack or
    standalone `.rego` policy)*: Fetches the exact YAML rule entry or Rego rule
    block on demand via `read_rule_definition`, showing its workspace file
    path, 1-based line span, file digest, and syntax-highlighted source in the
    code viewer (with word-wrap toggle and copy action). Built-in engine rules
    omit this tab. Selecting a gate in **Gates (`mc.gates`)** shows **Gate**
    and **Definition** tabs so you can inspect each built-in gate's Rego rule
    directly.
  - **Layers:** The defining policy's defaults followed by each layer step in
    the current scope, naming every requested change, its source (`<key> of
    <file>`, `definition in <path>`, `default of <policy>`, or `option`), and
    whether the merge applied it, refused it, or did not apply it. In the
    policy root scope, no bundle steps appear and a hint prompts you to select a
    bundle scope to inspect its layer.
  - **Rule scope** in **Rule** shows the targets and exclusions. **Layers**
    shows where each list came from and whether it took effect. See
    [Choose which files a rule checks](validate-knowledge.md#choose-which-files-a-rule-checks).
  - **Findings N:** The rule's current findings (up to 50, ordered by path,
    line, and message, with `and N more` when more exist), each showing its
    subject, optional line, scope of evaluation in the policy root scope, and
    points (or severity for unweighted rules).

### Filters, refused changes, and bundle score notes

- **Filter chips:** **All** shows every rule of the selection; **Scoring**
  shows active rules with effective weight above zero; **Changed** shows rules
  with a change from a `Setting` or a `Replaces`/`ReplacedBy` request (applied,
  refused, or not applied — pack `overridable: true` and built-in default marks
  alone do not count); **With definition** shows rules that have a viewable
  declarative YAML or Rego definition; **Not active** shows rules that are
  turned off or replaced.
- **Refused vs. not applied:** A **refused** change means the layer lacked
  permission (for example, lowering a severity or replacing a rule that the
  policy root did not mark as overridable, giving weight to an unweighted rule
  from a bundle layer, or assigning points to a rule of the merge itself). A
  **not applied** change means the request could not act on a target (target
  absent, target is the rule itself, target is later in merge order, or rule or
  target is already not active).
- **Score note of a bundle source:** Rules defined by a bundle layer always
  have effective weight zero (`no weight`). However, a bundle layer can still
  affect scores by replacing an overridable scoring rule from the policy root
  (the header lists each replaced scoring rule and its weight) or by naming a
  built-in product profile (whose facts keep built-in trust). The header states
  this directly and never claims that a bundle source cannot change a score.

### Author or create rule packs with an agent

Use **New rule pack** in the Rules header (or `Agents: New rule pack with Agent`
in the command palette) to open the Agent Sessions composer in **Author Rego
Rule** mode from **All rules**, built-in profiles, gates, or a workspace that
has no custom rule packs yet. When an existing editable workspace `.yaml`,
`.yml`, or `.rego` policy is selected, **Enlist agent** targets that file
directly while built-in rule sets and gates remain read-only.

In **Author Rego Rule**, select the filename above the prompt to open
**Target rule pack or Rego file**. Pick a file and select **Done** to return
to your draft. The picker groups files by how you want to start.

- **Existing rule packs** (shown when editable workspace rule files exist):
  Editable `.yaml`, `.yml`, and `.rego` files already present in the active
  workspace.
- **Create new rule file:** Canonical presets for a new YAML rule pack
  (`rules/custom-rules.yaml`) or standalone Rego policy
  (`rules/custom-policy.rego`), plus **Custom path…** to enter any
  workspace-relative `.yaml`, `.yml`, or `.rego` path.

The composer validates the relative target path inline before submission so a
missing or invalid path never starts an invalid session.

### Narrow view

When the main area is at most `48rem` wide, the policy list switches to a native
grouped picker (`<select>` with one `<optgroup>` per group) and the rule list
stacks above the rule detail in a single column.

## See the problems of a workspace

The **Problems** tab is one list of what the checks of the open workspace found:
the findings of the rules, the terms that the Prose Term Audit reports, the
problems of the configuration and of the rule plan, and the problems of the
effective workflow. You do not open each view to find what is wrong.

![Mission Control bottom panel open on the Problems tab below a Knowledge Base document, showing the severity toggles, the filter field, the problems in one group for each document with the selected error first, and the counts of the Problems control in the status bar](/assets/screenshots/problems-tab.png)

The count appears after the first check. The tab is in the bottom panel, which opens above the status bar. The panel also
has the tabs **Events** and **Activity** of the diagnostics.

### Open the list

| To do this | Use |
| --- | --- |
| Show or hide the tab | **Problems** in the status bar, or `View: Show Problems` and `View: Hide Problems` in the command palette |
| Go to the next problem | `F8`, or `Navigation: Go to Next Problem` |
| Go to the previous problem | `Shift+F8`, or `Navigation: Go to Previous Problem` |
| Check the workspace again | **Refresh** in the tab, or `View: Refresh Problems` |

**Problems** in the status bar shows the number of errors and the number of
warnings of the open workspace. It shows no number while no workspace is open,
or while Mission Control has no list for the workspace. **Diagnostics**, next
to it, opens the tab **Events** or **Activity**, the one that you used last.

The browser keeps the state of the panel: open or closed, the tab, and the
height. A page that you load again shows the panel as you left it.

> [!NOTE]
> On a Mac keyboard, `F8` is a media key. Press Fn+F8, or run the command from
> the command palette.

### Read and filter the list

Each group is one subject: a document, a configuration file, a policy or
workflow pack file, a workflow name, `User configuration`, `System
configuration`, or a folder. A group with an error is first, then a group with
a warning, then a group with only infos.

Each row shows the severity, the message, the source, and the line (as `Ln 14`)
when the check gave one. The source is the rule name for rule findings, or
`Rule plan`, `Configuration`, `Prose Term Audit`, or a `workflow-*` code for
other checks. Each severity has an icon with its own shape, so you do not need
color alone to read it.

- **Errors**, **Warnings** and **Infos:** Each toggle hides or shows the
  problems of one severity. The number on a toggle counts the problems of the
  workspace, and does not change with the filters.
- **The filter field:** Type a text to keep only the problems whose message,
  source or path contains it. Letter case does not matter.
- **A group header:** Select it to collapse or expand its group. **Collapse
  all** collapses each group.

The list is one tab stop for the keyboard:

| Key | What it does |
| --- | --- |
| `ArrowDown`, `ArrowUp` | Move between the headers and the rows |
| `Home`, `End` | Go to the first and to the last |
| `ArrowLeft`, `ArrowRight` | Collapse and expand a group |
| `Enter`, `Space` | Open the place of a problem, or collapse or expand a group |

### Go to the place of a problem

Select a row, or press `Enter` on it. The panel stays open, so you can go
through the list.

| The problem is about | Mission Control opens |
| --- | --- |
| A document of a change, or a current specification | The document in **Review**. When the problem has a line, the reader changes to **Source** mode and scrolls that line into view once the text loads |
| An active declared product, suite, or standalone component (without a line) | The item in **Products** (when the problem has a line, it opens the Knowledge Base reader in **Source** mode) |
| A Knowledge Base document | The document in the Knowledge Base reader, in **Source** mode at the line when the problem has one |
| A workspace, local override, user, or system configuration file | The configuration code editor on that scope, jumping to and highlighting the line when the problem has one |
| The rule plan, or a rule policy file | The **Rules** view with the matching policy (and rule, when reported) selected |
| The effective workflow, or a workflow pack | **Process → Workflow → State Machine**. Use **Navigate Back** to return with the problem still selected. |
| An in-workspace file outside any bundle (such as an unbundled `AGENTS.md`) | The file in a read-only **Source** view, scrolling to the reported line when present (UTF-8 text up to 1 MiB) |
| A non-file subject, such as a scan limit | Nothing. The row is only text |

On any rule-finding row in a live workspace, you can also click the rule name
pill directly to jump straight to that rule in **Knowledge → Rules** without
opening the document.

`F8` and `Shift+F8` select the next and the previous problem and open its place.
They also open the panel when it is closed. After the last problem, `F8` goes to
the first one. The keys do not go to a problem that the filters hide, and they
do nothing while a dialog, a diagram overlay, or the Settings page is open, or
while the panel is maximized. While a configuration editor is open, `F8` and
`Shift+F8` still advance when the **Problems** tab is visible, and do nothing
when the panel is closed or shows another tab.

### When the list is current

Mission Control gets the list again at these times:

- when you open **Problems** or change workspace with the tab in view
- each 30 seconds while the **Problems** tab is in view, the page is visible and
  the server is connected
- when you select **Refresh**

Each call reads the files as they are at that time. A problem that you corrected
in your editor is not in the next list.

> [!IMPORTANT]
> The list has five limits.
>
> - **The counts can be old while the panel is closed.** Mission Control makes
>   no timed call while the panel is closed or shows a different tab. Opening the
>   **Problems** tab resumes the 30-second timer (and refreshes immediately only
>   if no list is loaded yet). To update cached numbers immediately, select
>   **Refresh** or run `View: Refresh Problems`.
> - **The list has at most 1,000 problems.** When a workspace has more, Mission
>   Control keeps errors first, then warnings, then infos, and shows a line such
>   as `Showing 1,000 of 1,240 problems. Errors show first.` The numbers on the
>   toggles and in the status bar still count every problem in the workspace.
> - **Markdown scans cap at 1,024 files.** Each bundle scan and the outside-bundle
>   scan stop at 1,024 Markdown files (depth 16) and emit a `Configuration`
>   warning naming the folder and limit.
> - **Messages cap at 4,096 bytes (4 KiB).** Control characters are replaced with
>   spaces, and longer messages are truncated with `…`.
> - **Configuration problems** open the configuration editor when Mission Control
>   can identify the scope. The editor moves to the reported line if available.

Select a file in **Problems** or **Knowledge → Rules → Findings** with a
click, Enter or Space. Mission Control opens the matching reader or editor.
If a document has a line number, the reader shows that line in **Source**.
Other workspace files, such as an unbundled `AGENTS.md`, open in a read-only
Source view. Select **Close source** to return. This view accepts UTF-8 text
up to 1 MiB in the workspace. A message without a destination stays as text.

When a call fails and Mission Control has no list, the tab shows the reason and
**Retry**. When it has a list and a call fails or the connection is lost, the
list stays in view with the note `Not current`.

## Next steps

- [Start an agent session beside a rule](agent-sessions.md#start-beside-a-rule) or [check the score of a document](workflows-and-scoring.md#scorecards-gates-and-the-scoring-tab).
- [Validate a knowledge bundle](validate-knowledge.md) from the terminal.
