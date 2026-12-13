---
title: Web UI and projects
summary: Open Mission Control in a browser, add project folders, and run and stop its server.
order: 2
---
# Web UI and projects

Mission Control shows your projects in a browser. A project is a folder on your
computer. A small server on the same computer gives the page and keeps the
project list.

## Open Mission Control

```shell
mission-control web              # open the browser
mission-control web .            # add the current folder as a project, and open it
mission-control web --no-open    # only print the link
```

The first command starts the server, and a later one uses the server that runs.
The server continues in the background when the command and the terminal end.

Without a folder, `web` chooses the deepest registered checkout or plain
folder containing the current directory. If none matches, it opens your last
project. To register the checkout you are in, run `mission-control web .`.

> [!WARNING]
> The link gives access to Mission Control, so do not share it. It works for 10
> minutes. A page that is open continues to work until the server stops.

In an SSH session no browser opens, and the command only prints the link. The
environment variable `BROWSER` selects another browser.

Press Ctrl+K (Cmd+K on macOS) in the page to find a project or a command.

![Mission Control command palette open over the Intent board showing projects and workspace commands](/assets/screenshots/command-palette.png)

In a workspace, press Ctrl+B (Cmd+B on macOS) to hide or show the primary
sidebar. Home uses the whole canvas. When you return to a workspace, the
sidebar keeps its width and visibility.

`mission-control desktop` opens the same page in its own window, after
`mission-control desktop install`. See [Desktop window](desktop.md).

## Find your way with the strip

The strip of icons at the left edge selects what the page shows. Each item has a
key, and its tooltip shows its name and its key. A key does nothing while a text
field or a dialog has the focus.

| Item | Key | List in the primary sidebar | Main area |
| --- | --- | --- | --- |
| **Home** | `1` | None | **Today** and **My reviews** tabs, pending review count and revision comparison |
| **Products** | `2` | **Catalog** / **Capabilities** switch, search, kind filters, **Landscape Graph**, suites, products, **Standalone Components**, **Archive**, and **Recycle bin** (or the projects when none is open) | Landscape Graph, **Overview** / **Graph**, **Capabilities**, **Policy & Applicability**, in-place authoring studio, **Archive**, or **Recycle bin** |
| **Intent** | `3` | the projects | **Plan** of the open project |
| **Delivery** | `4` | the runs of the open project | **Build** or **Review** of the open project |
| **Knowledge** | `5` | the projects | **Knowledge** of the open project |
| **Agents** | `6` | **Sessions** for the active workspace, or projects when none is open | New session or the selected conversation |
| **Process** | `7` | the name of the item | a text that says the view is not ready |

> [!NOTE]
> The keys changed. Before, `1` to `4` selected **Plan**, **Build**, **Review**
> and **Knowledge**. Now `3` selects **Intent** (Plan), and `4` selects
> **Delivery**.

**Settings** and **Account** are at the bottom of the strip. Account shows
the initials of your GitHub login when `gh` has one, your Git name or your
user name. Choosing a profile changes only the initials and profile details.
The [Home perspective](#switch-today-perspectives) picker is in the same menu.

**Delivery** has a switch between **Build** and **Review** in the top bar. The Left
and Right arrow keys move between the two. Delivery opens the last of the two
that you used.

Press `6` for [Sessions](#agent-sessions). The **Agents** button in the top bar
opens the drawer while you work elsewhere. In Agents it focuses the session search.

### Home

The page opens on **Home**, with the view **Today**, when the address has no
project. The address of Home is `#/home`. Home keeps the open project, so a
return to **Delivery** shows the same project and workspace.

Use **Find** in the toolbar to open the Command Palette. On a wide, tall
screen the strip shows labels under its icons. In smaller windows the icons
keep the same shortcuts. **Stop** sits just above **Account**.

![Today in the Engineer perspective with the project scope, health summary, selected assignment and linked resources](/assets/screenshots/home-today.png)

#### Switch Today perspectives

Open **Account** (your initials at the bottom of the left strip). Choose **Home perspective**
to change the question and the order of **Action items**. With the keyboard,
press `Enter` on Account and tab to the picker. You can also open the Command
Palette and search for **Today perspective**.

The breadcrumb shows your current perspective. Switching keeps your selection,
profile and permissions.

![The Account button and the Home perspective picker above the profile list](/assets/screenshots/home-perspective.png)

| Perspective | Header question | Action items ordering |
| --- | --- | --- |
| **Product owner** | Are we building the right things? | Capability- and product-linked work first, then other assignments, pull requests, off-plan runs and stuck runs |
| **Engineering director** | Where are the delivery risks and policy gaps? | Off-plan and stuck runs first, then connected work and pull requests |
| **Architect** | Are our implementations consistent with our architecture? | Component- and document-linked work first, then other assignments, off-plan runs, pull requests and stuck runs |
| **Engineering lead** | What is blocked or waiting on review right now? | Stuck runs, then off-plan runs, assignments and pull requests |
| **Engineer** | What should I work on, and what can I reuse? | Assignments or pull requests first, then stuck and off-plan runs |

#### Connect personal work sources

Add an optional `[work]` table to `mission-control.toml` or
`mission-control.local.toml` (kept separate from `.mission-control/workflow.toml`
so saving workflow presets never overwrites work settings). Setting
`github_assignments = true` lists open GitHub issues and pull requests assigned
to you. It excludes pull requests that only await your review.
`jira_fixture` reads a local JSON fixture in the workspace. See [Configure work sources, capabilities, and risk policies](capabilities-and-policy.md)
for the complete `[work]` and JSON fixture format.

- Choose a row in **Action items** to see its details. Follow a product,
  capability, component or document link even before a run exists. Choose
  **< Back · ID in focus** to return to that row.
- The main button follows your perspective when the link is available.
  Engineers can open a capability, product owners a product and architects a
  component. Directors can inspect a capability with policy details. Leads
  go to the source first. You can still follow the other links in the panel.
  An item without a destination shows its details only.
- If a configured source is unavailable or no verified actor exists, **Today**
  shows an explicit outage or read-only banner without hiding other healthy
  sources or widening permissions.

#### Tracked activity

Use **Home scope** beside the tabs to see **Entire suite** or one project.
The summary, assignments, runs, recent events, review queue and pending count
follow this choice. To change scope during a review, submit your response
or clear your note, then choose **All reviews**.

**Tracked activity** shows work on the local branches checked out in the
[workspaces you added](#choose-your-workspaces). Switching branches in a
checkout changes what appears on the next refresh. A missing folder, a
detached HEAD or a branch without a commit contributes no branch activity.

Choose **Discover repository activity** for one project to see other branches,
changes on the base and runs without a checkout. This loads one report and
leaves your workspace list alone. **Back to tracked activity** restores the
usual view. Opening **My reviews** also ends discovery. Delivery has the same
controls for its open project. Select a discovered run there and choose **Add
workspace…** to review its checkout or local branch before adding it.

##### Parked runs

The server parks two kinds of runs to keep active work easy to find.

- a branch whose pull request merged, and that has no open pull request. GitHub
  merges a pull request with a squash, so Git still finds the commits of its
  branch. The row says `merged #96`.
- a branch with no commit in the last 3 days, or a change on the base with the
  health **Idle**. The row says `idle`.

#### Read the Today panels

The first action starts selected. The details appear beside the list or below
it on a narrow screen. Select a different row with a click, `Enter` or `Space`.

- **Action items** counts the rows. With personal sources configured, the list
  shows your assignments. Otherwise it shows non-draft open pull requests.
  Both lists include active **Stuck** and **Off plan** runs. Choose **Show in
  Delivery** to inspect a run.
- The strip under the question counts **Runs in flight** with a branch, runs
  **Off plan** and **Open pull requests**. Parked runs do not add to the run
  counts. Select the run count to jump to **Work in flight**. The strip also
  counts blocked assignments and open findings when a source reports them.
  A dash and a note explain when the pull request count is unknown.
- The table **Work in flight**, with one row for each active run: its name and
  branch, its tasks (the column **Tasks**), its size after the last delivery
  commit against its budget, its idle time and its health. A full red bar means
  that the run is above the budget of 2,000 requirement lines or 5 commits. When
  the list has more than one project, each row names its project.
- The folder **Parked (N)** at the end of the table. It is closed when you open
  the page for the first time. Select it, or press `Enter` or `Space` on it, to
  show one row for each parked run with its branch, its reason and the time
  since its last commit. The browser keeps your choice, and the same choice
  applies to the folder in **Delivery**.
- The panel **Recent**: the 10 newest merges of the last 24 hours and the last
  commits of the runs, the newest first.

Below the table, Today shows the time of the last reply and the time since the
last update of the base, such as `origin/main`. The server does not fetch, so
run `git fetch` to see new work of other people. Tracked activity refreshes every
30 seconds while Home is visible and connected. Discovery is a one-time read.

#### My reviews and Approval

Switch between **Today** and **My reviews** using the tabs at the top of Home.
Click a tab, use the Left and Right arrow keys on a tab or use the Command
Palette (`Home: Today`, `Home: My reviews`).

Open **My reviews** to answer *"What changed, and what evidence supports it?"*.
The badge on the tab counts pending requests in your scope (`Informed`
notices never inflate the count).

![Mission Control Home My reviews view showing the Today and My reviews sub-tabs, Review requests queue with Advise, Review, and Decide badges, Recent informed notices, and detail panel](/assets/screenshots/home-my-reviews.png)

- **Review requests** lists revision-bound requests routed to you by RACI role:
  **Advise** (`Consulted`), **Review** (`Responsible`), and **Decide**
  (`Accountable`). Select any row to inspect its workflow trail, requester,
  expandable **Assignment details** (including the participation rule), question,
  progress effect, and linked product.
- **Recent** lists non-blocking `Informed` notices with zero action controls.
- Changing **Home perspective** in **Account** while in **My reviews** preserves
  your selected review, open comparison view, draft note, and actor permissions.

Choose **Compare revisions** to open the **Approval revision-comparison** view:

![Mission Control Approval revision-comparison view showing Previous revision vs Requested change, historical prior-revision decision badge, independence verification card with policy floor, and role-appropriate response actions](/assets/screenshots/home-review-approval.png)

| Region | What it shows |
| --- | --- |
| **‹ All reviews** | Returns to the **My reviews** list and restores keyboard focus to the selected request row. |
| **Revision comparison** | Compares the **Previous revision** summary against the active **Requested change**, alongside linked **Capability** and **Component** cards. |
| **Decision history** | Marks prior-revision decisions as historical (`Does not fulfill <rev>`) so earlier approvals never satisfy a newer revision. |
| **Independence** | Displays the required assurance tier (raising a **Policy floor** badge when workspace or catalog policy strengthens it) and three-valued checks (`Verified`, `Failed`, `Unverified`). The participation rule summary appears under **Assignment details**. |
| **Your response** | Shows role-appropriate controls (**Approve** / **Return for revision** for `Accountable`, **Approve** / **Request changes** for `Responsible`, **Send advice** for `Consulted`). If the active revision advances before you submit, an alert preserves your draft note, refreshes the revision, and requires explicit confirmation without auto-submitting. |

Configure `[reviews]` in `mission-control.toml` or `mission-control.local.toml`
to connect a local review routing fixture and persist decisions to
`.mission-control/reviews-history.jsonl`. See
[Configure work sources, capabilities, and risk policies](capabilities-and-policy.md#configure-review-routing-and-approvals)
for the `[reviews]` configuration and fixture schema.

### Runs in Delivery

In **Delivery**, the primary sidebar lists the active runs of the open project,
in the order of Home, each with its name, its branch (or **On the base** for a
change with no branch), its kind and its health, and then the folder
**Parked (N)** of Home. Two runs of one change have the same name, and their
branches tell them apart. Select a run to open the peer
workspace of its branch. When no workspace has the branch, the page marks the
run and shows its numbers above the view, and the open workspace does not
change.

### Products

Select **Products** in the strip (or press `2`) to inspect, author, archive, and
manage the products, product suites, and components declared in the open
workspace's knowledge bundles.

![Mission Control Products view showing the catalog sidebar with search, kind filters, Archive and Recycle bin links, and the Billing product overview with Policy and Applicability, Charter, Requirements, and Components cards](/assets/screenshots/products-catalog.png)

#### Browse capabilities and policy

- **Catalog | Capabilities switch:** Toggle between **Catalog** (suites,
  products, and components) and **Capabilities** (read-only declared
  `type: Capability` documents with `available`/`proposed` badges and component
  counts) in the canvas header (or press the Left and Right arrow keys on the
  tab bar).
  - Selecting a capability shows its outcome, clickable **Contributing
    components** (an owned component opens its parent product or suite in
    **Catalog**; a standalone component opens directly), declared
    `source_paths`, clickable **Linked documents** (opening PRDs, ADRs, or
    charters directly in **Knowledge**), and its **Policy & Applicability**
    summary.
  - When you navigate to **Products** or **Knowledge** from a focused work item
    in **Today**, a **< Back · `<ID>` in focus** banner returns you to **Today**
    with the same work item selected and keyboard focus restored.
  - See [Configure work sources, capabilities, and risk policies](capabilities-and-policy.md)
    for document formats and [Trial catalog and dictionary migration](product-layout.md#trial-catalog-and-dictionary-migration)
    for migrating trial `x-*` keys.

![Mission Control Products Capabilities view showing the Catalog and Capabilities switcher, capability outcome, contributing components, declared source paths, linked documents, Policy and Applicability card, and Back focus return control](/assets/screenshots/products-capabilities.png)

#### Inspect and author the catalog

- **Catalog sidebar:** Search by title, path, owner, or component kind and
  filter with **All**, **Suites**, **Products**, and **Components** chips.
  Validation problem badges appear beside affected items, and **Archive** and
  **Recycle bin** remain reachable even when a filter is active or the active
  catalog is empty.
- **Detail views (`Overview` | `Graph`):** Each product, suite, and component
  organizes its metadata into scannable cards:

| Card or tab | What it shows |
| --- | --- |
| **Policy & Applicability** | Effective and proposed minimum assurance tiers, classification status, mandatory obligations, contributing authorities, conflicts, and `[policy.baseline]` in catalog-free repositories |
| **Charter & Requirements** | Inline or linked charter (with **Open in Knowledge**), versioned requirements linked directly to **Knowledge**, and custom `x-*` **Attributes** |
| **Components & Shared components** | Owned **Components** and separate suite-owned **Shared components** (so cascading a member product never archives shared modules), declared `source_paths`, and **Contributing capabilities** |
| **Connections, Graph & Findings** | Workspace Landscape Graph, scoped **Component Interaction Graph**, accessible **Connections** tables, and `ProductProfile` **Validation Findings** |
- **In-place authoring studio:** Use **+ New** (**New Product**, **New Product
  Suite**, **New Component**), contextual triggers (**+ New member product**,
  **+ Add component**, **Write charter**, **Edit**), or the empty-workspace
  creation buttons to open the studio right in the main canvas.
  - Toggle **Form | OKF Markdown** to preview the exact generated or losslessly
    patched Markdown and live `ProductProfile` findings before writing to disk.
  - Edit identity, placement, versioning, lifecycle, suite members, inline or
    linked charters (switching to **None** removes both the frontmatter
    `charter` key and any inline `## Charter` section while leaving neighboring
    sections untouched), linked or scaffolded `type: Requirements` documents
    (requirements linked from another bundle display their bundle badge beside
    the path input and preserve that target bundle when edited, unless you enter
    a `..` relative path to point elsewhere), connections, and custom `x-*`
    attributes (reserved OKF keys are blocked in the footer, and untouched
    structured YAML attributes stay byte-identical).
  - Creating the first product in a repository without an OKF bundle defaults to
    the canonical workspace bundle `kb` (scaffolding `kb/index.md` with
    `okf_version: "0.3"` and placing products at `/products/<slug>/product.md`,
    suites at `/suites/<slug>/suite.md`, and components at
    `/components/<slug>.md`). The studio uses a grouped **Bundle directory**
    picker (**Existing bundles**, **Canonical locations** `kb` / `kb/<slug>` /
    `docs/kb`, and **Custom path…**) so workspaces with zero or many bundles
    stay scannable. Subsequent resources reuse `kb` (or create sibling
    `kb/<slug>` bundles when a repo already uses per-product bundles). Edits use
    file fingerprints so external edits are never silently overwritten.

![Mission Control Products in-place authoring studio open on Billing showing the Form and OKF Markdown toggle, Assist form button, structured metadata fields, and live validation footer](/assets/screenshots/products-studio.png)

#### Assist form (read-only AI suggestions)

Select **Assist form** in the studio header while creating or editing a
**Product**, **Product Suite**, or **Component** to ask an installed read-only
agent for field suggestions grounded in your workspace. Opening **Products** or
switching workspaces runs zero assist reads until you open the panel.

- **Fixed read-only access:** Only providers that enforce read-only turns appear
  in the **Provider (Read-only)** selector, alongside **Model** (dropdown or
  `Provider default` input) and **Effort** when the provider supports it.
  Mission Control writes zero workspace files during the turn; nothing changes
  on disk until you select **Create …** or **Save changes**.
- **Default locks and explicit replacement:** Blank supported fields appear
  under **Blank fields included automatically:**. Existing values, pre-filled
  defaults, and fields you explicitly cleared stay locked unless you opt in
  under **Populated fields (protected by default — check any field you want
  replaced):**, then select **Run Assist form**. Structural fields (bundle
  directory, document path, parent suite, requirements, connections) and
  structured non-scalar `x-*` attributes stay excluded.
- **Inline review and placement checks:** Each verified suggestion appears
  inline under its field with cited source badges (or an **Ungrounded** badge),
  a current/proposed diff, rationale, and per-field **Include suggestion** or
  **Dismiss** controls, alongside an expandable **Sources (N) & omissions (M)**
  panel. Selecting **Apply selected (N) to draft** runs a conditional preview
  check and updates only the in-memory form draft. If a selected **Title**
  suggestion would change a new resource's bundle directory, bootstrap state,
  or document path, select **Confirm destination placement change** before
  applying. Toggle **OKF Markdown** at any time to inspect the resulting
  document and `ProductProfile` findings independently before saving.

| Boundary | What is included | What stays out |
| --- | --- | --- |
| **Leaves the workspace to the provider** | The current form snapshot, your optional guidance, a bounded read-only evidence packet (product catalog, Data Dictionary, README, `mission-control.toml`, `CODEOWNERS`, manifests, nearby OKF docs, OpenSpec specs/changes, and permitted mounted sources), and read-only tool calls (via MCP when attached, or via Hosted Non-MCP Mode when `mcp_mode = "off"` or on fallback) | `.git`, local secret/credential files, session storage, symlink escapes, unrequested locked-field mutations, and write-capable tools |
| **Retained in session history** | Session metadata, prompt, token usage, read-only tool activity and reasoning, and the final verified outcome summary | The full form snapshot, assembled workspace evidence packet, unverified or rejected final suggestion answers, and unsaved draft edits |

![Mission Control Products authoring studio showing the read-only Assist form review bar with Apply selected (6) to draft and Sources (35) & omissions (0), plus an inline suggestion card under Summary with Include suggestion, cited source badge, and Dismiss control](/assets/screenshots/products-studio-assist.png)

For full field eligibility rules, evidence byte limits, and fallback behavior,
see [Product Form Assistance Contract](tool-registry.md#product-form-assistance-contract-productform).

#### Archive and Recycle bin

Mission Control replaces bare destructive deletes with two explicit lifecycle
stages:

| Stage | Storage | Behavior | Recovery |
| --- | --- | --- | --- |
| **Archive** | Committed in Git (`archived: true` in place) | Keeps the file path and `.mission-control/resources.jsonl` comment bindings intact while excluding the resource from active graphs and gates | **Restore to active** removes `archived` fields in place; **Move to bin** stages it locally |
| **Recycle bin** | Local gitignored `.mission-control/trash/` | Removes the file from the workspace while staging exact original bytes and paths in `manifest.json` | **Restore** returns the exact bytes; **Delete permanently** and **Empty bin** require two-step confirmation |

When you archive or bin a **Product Suite** with active member products or a
**Product** with active components, Mission Control pauses and lists the active
children so you can choose **Archive together** / **Move all to bin**, **Keep
children active** (detaching parent links), or **Cancel**.

> [!NOTE]
> Resources loaded from read-only or mounted external sources show disabled
> **Edit**, **Archive**, and **Move to bin** controls so local mutations stay
> confined to the active workspace.

### Intrinsic concepts in Data Dictionary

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

## Add a project

Add a folder from a terminal or from the page. The list is the same, and each
open page shows a change at once.

![Mission Control Intent Plan board showing added projects in the primary sidebar and an active OpenSpec change card in the Implement lane](/assets/screenshots/intent-plan.png)

| Where | Path that it accepts |
| --- | --- |
| `mission-control project add FOLDER`, `mission-control web FOLDER` | a complete path, or a relative path from the current folder, such as `.` or `../docs` |
| **Add project…** in the page | a complete path only, such as `/home/ana/docs` or `C:\code\docs` |

You must type or paste the path in the page. A browser does not give a page the
path of a folder that you pick, so the dialog has no button for this. Only the
[desktop window](desktop.md) has one. On Windows, you can paste the result of
**Copy as path** with its quotation marks.

## Choose your workspaces

Adding a folder inside a Git checkout registers that checkout in this instance.
Your other worktrees stay out of the sidebar until you add them. A plain folder
has one workspace. A bare repository can start with none.

1. In the sidebar, focus the project or point at its card. Choose **Add workspace…**.
2. Paste the absolute path of an existing checkout. To pick from Git instead,
   leave the path blank and choose **Discover checkouts and branches**.
3. Select a checkout, or select a local branch and enter a new folder for it.
   Choose **Add workspace**. Check the active branch in the sidebar.

![Add workspace dialog with the existing checkout folder field and the option to discover checkouts and branches](/assets/screenshots/workspace-add.png)

**Forget workspace** removes the registration and keeps your files, including
uncommitted changes. **Delete** removes a linked worktree from disk. The
primary checkout and the current default are protected. Open another workspace
first if the one you want to delete is the default.

### Use the terminal

For a project called `payments`, add an existing checkout, then copy its
workspace ID from the list. Replace `WORKSPACE_ID` with that ID to forget it.

```shell
mission-control workspace add payments ../payments-billing
mission-control workspace list payments
mission-control workspace list payments --format jsonl
mission-control workspace forget payments/WORKSPACE_ID
```

If Git cannot read the repository, use the remembered ID to forget a missing
checkout. If the server does not recognize a command, upgrade and restart the
instance with the matching version.

### Choose what to keep after an upgrade

In **Choose workspaces**, select the checkouts you want and choose **Save
selection**. Cancel to decide later when you reopen the project. Until you
confirm, the old list is only a set of suggestions.

The first save keeps the old instance file as `projects.toml.v1` next to
`projects.toml`. To roll back, stop the instance, keep a copy of the new
file, restore the backup as `projects.toml` and start the old version.
Registrations made since the upgrade are only in the new file.

### When data refreshes

Intent opens the board first. Open Build for workflow scores, Review for
comments, and Knowledge for its selected collection. A blank count can mean
the view has yet to load. Returning to a recent checkout can show the previous
board while Mission Control checks for edits. Return to the browser tab or
reload the page to pick up changes from another editor.

## Use projects from a terminal

```shell
mission-control project add .       # add the current folder
mission-control project list
mission-control project show        # the project that contains the current folder
mission-control project show 1      # the project with the ID 1
mission-control project remove 1    # remove it from the list, and keep its files
```

`show` and `remove` accept an ID, a path or a name:

| Argument | Meaning |
| --- | --- |
| Only digits, such as `1` | an ID |
| `.`, `..` or a text with a separator, such as `./docs` | a path |
| Another text, such as `docs` | a name. If two projects have it, the command lists them and changes nothing. |

> [!NOTE]
> The server owns the project list. So each `project` command, also `list`, starts
> the server if it does not run, and the server continues after the command.

### List the runs of a project

`run list` shows the work in flight of a project: each OpenSpec change, campaign,
spike and branch across the repository. Without an argument, the
command uses the project that contains the current folder. It accepts an ID, a
path or a name, as `project show` does.

```shell
mission-control project add .
mission-control run list
```

```console
HEALTH    KIND      RUN                           BRANCH                      TASKS  SIZE AFTER DELIVERY   IDLE  PULL REQUEST  PARKED
Off plan  Campaign  extensions-wave-a             campaign/extensions-wave-a  7/128  237 lines, 6 commits  6m    #121 draft    -
Stuck     Change    add-factory-situation-ledger  -                           13/13  -                     1d    -             -
-         -         feat/old                      feat/old                    -      -                     12d   -             merged #96
-         -         add-docx-format-adapter       -                           -      -                     14d   -             idle
```

The runs come in the order of health, then the newest commit first. The parked
runs come after them, the newest commit first. The server does not read the
commits of a parked branch, so its row has `-` in the columns of the numbers.

| Column | Meaning |
| --- | --- |
| `TASKS` | the ticked tasks and all tasks of the changes of the run |
| `SIZE AFTER DELIVERY` | the requirement lines and the commits after the last commit with delivery lines |
| `IDLE` | the time since the last commit |
| `PULL REQUEST` | the open pull request of the branch. `unknown` when the server cannot read the pull requests. |
| `PARKED` | `merged #N` for a branch whose pull request merged, `idle` for a run with no recent work, or `-` for an active run |

`--format jsonl` writes one `delivery.run` record for each run (schema
`apps/cli/schemas/delivery.run/0.2.json`, carrying an optional `live` overlay
when matched to a durable live workflow run), then one `delivery.parked_run`
record for each parked run (schema
`apps/cli/schemas/delivery.parked_run/0.2.json`), and then one
`delivery.live_run` record (schema
`apps/cli/schemas/delivery.live_run/0.1.json`) for each project live run that is
not overlaid on a derived Git run (such as a container campaign run).

When a project has live runs, the text table appends `WORKFLOW`, `STAGE`, and `LIVE`
columns and prints live-only runs after parked runs. When `gh` is missing or has
no login, or when the live run store is unavailable, the command still lists the
derived runs, writes the reason to standard error, and exits with 0. When the
folder of the project is not a Git repository, the command writes the reason and
exits with 1. These are the same four derived runs, read on 9 December 2026 at
10:00 UTC:

```console
$ mission-control run list --format jsonl
{"v":"0.2.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"extensions-wave-a","kind":"Campaign","health":"OffPlan","branch":"campaign/extensions-wave-a","tasks":[{"change":"add-a","ticked":4,"total":100},{"change":"add-b","ticked":3,"total":28}],"size":{"commits":12,"requirement_lines":400,"delivery_lines":900,"commits_after_delivery":6,"requirement_lines_after_delivery":237},"last_commit_at":"2026-12-09T09:54:00.000Z","pull_request":{"Open":{"number":121,"title":"Extensions wave A","draft":true,"url":"https://github.com/acme/docs/pull/121"}}}}
{"v":"0.2.0","delivery.run":{"project":"urn:mc:proj:docs-01234567","name":"add-factory-situation-ledger","kind":"Change","health":"Stuck","tasks":[{"change":"add-factory-situation-ledger","ticked":13,"total":13}],"last_commit_at":"2026-12-08T09:30:00.000Z","pull_request":"NotOpen"}}
{"v":"0.2.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"feat/old","branch":"feat/old","last_commit_at":"2026-11-27T10:00:00.000Z","reason":{"Merged":96}}}
{"v":"0.2.0","delivery.parked_run":{"project":"urn:mc:proj:docs-01234567","name":"add-docx-format-adapter","last_commit_at":"2026-11-25T10:00:00.000Z","reason":"Idle"}}
```

### Manage live workflow runs

Mission Control persists durable **live runs** as append-only JSONL event
streams outside Git repositories (under the instance data folder's `runs/`
directory). A live run binds a resolved effective workflow (pinned by SHA-256
digest at start time), optional hierarchy links (`Campaign -> Wave -> Change`
and declared `SubWorkflow`), optional target bindings (`--branch`, `--change`,
`--work-item`, `--product`), and monotonic model-policy narrowing layers:

```shell
mission-control run start --workflow standard-flow --stage propose --level campaign --work-item issue:117 --exclude-model "*-preview*"
mission-control run advance lr-campaign-1 --stage deliver --gate-satisfied ready
mission-control run record-step lr-change-3 --stage propose --step design --actor role:architect --available-model claude/claude-sonnet-4.6 --outcome succeeded
mission-control run show lr-campaign-1
mission-control run audit lr-change-3 --format jsonl
```

- `run start` enforces binding rules (`Campaign` requires an explicit target;
  `SubWorkflow` requires `--parent` and `--parent-stage` declared in the parent
  workflow), pins the workflow digest, and refuses any `PolicyLayer` that widens
  a workspace, workflow, or parent ceiling.
- `run advance` validates declared stage transitions and exit gates (such as
  `--gate-satisfied ready`), applies narrowing policy updates (which propagate
  dynamically to subsequent child step evaluations), resolves fail-closed
  blocked action items (`--resolve-block` with `--resolution`), or completes /
  cancels the run (refusing parent completion while children remain open).
- `run record-step` sends only step and candidate availability context; the
  server authoritatively evaluates the composed model policy stack
  (`workspace -> workflow_chain -> stage -> step -> parent_run_chain -> run`)
  and persists either a `ModelAuditRecord` or a fail-closed `BlockedActionItem`.
- `run show` prints the run binding, pinned digest (noting workflow drift),
  active policy, open blocked items, and nested child hierarchy tree.
- `run audit` prints every sequenced audit event as text rows or
  `delivery.run_audit` JSONL records (schema
  `apps/cli/schemas/delivery.run_audit/0.1.json`).

A field with a fixed set of values is a text, such as `"Idle"`, or an object
with one key that names the value, such as `{"Merged":96}`:

| Field | JSON forms |
| --- | --- |
| `kind` | `"Spike"`, `"Campaign"`, `"Change"` or `"Branch"` |
| `health` | `"OffPlan"`, `"Stuck"`, `"Drifting"`, `"OnPlan"` or `"Idle"` |
| `pull_request` | `"NotOpen"` when the branch has no open pull request, `{"Unknown":"<reason>"}` when the server cannot read the pull requests, or `{"Open":{...}}` with the number, the title, the draft flag and the URL |
| `reason` of a parked run | `{"Merged":<number>}` or `"Idle"` |

The head branch of an open pull request is the `branch` of the run. A change on
the base has no `branch` and no `size`. The schemas
[`delivery.run`](../../apps/cli/schemas/delivery.run/0.2.json) and
[`delivery.parked_run`](../../apps/cli/schemas/delivery.parked_run/0.2.json)
give each field.

These records have the version `0.2.0`. Mission Control 0.14.0 wrote them with
the version `0.1.0` and other names, such as `"kind":"campaign"` and
`"reason":"merged"`. `mission-control kb validate --stdin` refuses a line of
these types at version `0.1.x` with an unsupported version error and exits
with 2.

When `gh` is missing or has no login, the command still lists the runs, writes
the reason to standard error, and exits with 0. When the folder of the project
is not a Git repository, the command writes the reason and exits with 1.

### Author and manage products from a terminal

The `mission-control product` command family shares the same server operations,
lossless OKF patcher, Archive semantics, and Recycle bin safety checks as the
**Products** web view. Without a project argument, each subcommand targets the
project that contains the current folder (or accepts an ID, path, or name).

```shell
mission-control product list
mission-control product list --include-archived --include-baseline --format jsonl
mission-control product create --kind product --title "Billing" --version 2.4.0 --versioning-strategy semver --owner finance
mission-control product update --bundle kb --path /products/billing/product.md --version 2.5.0 --attr x-tier=tier-1
mission-control product archive --bundle kb --path /products/billing/product.md --children detach
mission-control product restore --bundle kb --path /products/billing/product.md
mission-control product bin --bundle kb --path /products/spike/product.md
mission-control product trash
mission-control product purge --all --yes
```

```console
NAME                KIND        VERSION  LIFECYCLE  OWNER         COMPONENTS  REQS  CHARTER  PROBLEMS  BUNDLE
Billing             product     2.1.0    active     finance-team  2           3     ok       0         kb/billing
payments-api        component   -        active     payments      0           1     ok       1         kb/payments-api
Review risk policy  capability  -        proposed   -             2           1     -        0         kb/billing
```

| Subcommand | Purpose |
| --- | --- |
| `product list [--include-archived] [--include-baseline]` | Lists active products, suites, standalone components, and capabilities; adds archived items with `--include-archived` and the workspace `[policy.baseline]` summary with `--include-baseline` |
| `product create` | Creates a product, suite, or component (defaulting to canonical workspace bundle `kb` with `/products/<slug>/product.md` when `--bundle` is omitted), scaffolding `index.md` (`okf_version: "0.3"`) when bootstrapping a new bundle |
| `product update` | Applies a sparse lossless patch to an editable product, suite, or component (untouched frontmatter keys, comments, and Markdown sections stay intact; capabilities are read-only) |
| `product archive` | Marks a resource `archived: true` in place (`--children refuse\|cascade\|detach`) |
| `product restore` | Restores an archived resource (`--bundle <bundle> --path <path>`) or a Recycle bin entry (`--trash-id <id>`) |
| `product bin` | Stages one resource (and optional cascaded children) in gitignored `.mission-control/trash/` |
| `product trash` | Lists restorable entries currently in `.mission-control/trash/` |
| `product purge --yes` | Permanently deletes one entry (`--trash-id <id>`) or empties the bin (`--all`); requires `--yes` |

#### Product records in JSON Lines

With `--format jsonl`, `product list` writes one
[`product`](../../apps/cli/schemas/product/0.2.json) record (`v: "0.2.0"`) for
each declared product, suite, or standalone component (including its evaluated
`policy_summary`), followed by one
[`product.capability`](../../apps/cli/schemas/product.capability/0.2.json)
record for each declared capability. When `--include-baseline` is passed, it
appends a
[`product.policy_baseline`](../../apps/cli/schemas/product.policy_baseline/0.2.json)
record (even when the catalog is empty). Mutation subcommands write
[`product-mutation`](../../apps/cli/schemas/product-mutation/0.1.json) records,
and `product trash` writes
[`product-trash`](../../apps/cli/schemas/product-trash/0.1.json) records. These
are the two product rows from the table above:

```console
$ mission-control product list --format jsonl
{"v":"0.2.0","product":{"project":"urn:mc:proj:lunar-docs-2b56cb85","workspace":"urn:mc:ws:lunar-docs-d1c8492f","kind":"Product","title":"Billing","description":"Customer invoicing and payment collection","bundle_label":"kb/billing","document_path":"/product.md","version":"2.1.0","versioning_strategy":"SemVer","lifecycle":"Active","owner":"finance-team","member_products":[],"attributes":[{"key":"x-tier","value":"enterprise"}],"charter":{"Present":{"source":"InlineSection","title":"Billing","preamble":"### Why it exists\nBilling manages customer invoicing and payment collection.\n\n### Who it serves\nFinance teams and customers.\n\n### What it does not do\nCard authorization.","body":"### Why it exists\nBilling manages customer invoicing and payment collection.\n\n### Who it serves\nFinance teams and customers.\n\n### What it does not do\nCard authorization.","why_it_exists":"Billing manages customer invoicing and payment collection.","who_it_serves":"Finance teams and customers.","what_it_does_not_do":"Card authorization."}},"requirements":[{"title":"Audit Trail","bundle_label":"kb/billing","document_path":"/req-3.md","date":"2026-06-01"},{"title":"Billing Spec v2","bundle_label":"kb/billing","document_path":"/req-1.md","version":"2.1.0"},{"title":"Tax Spec","bundle_label":"kb/billing","document_path":"/req-2.md","version":"2.0.0"}],"connections":[{"target_title":"payments-api","target_bundle":"kb/payments-api","target_path":"/component.md","target_kind":"Component","relation":"calls","protocol":"HTTPS"}],"components":[{"title":"Invoicing Engine","description":"Monthly PDF invoices","bundle_label":"kb/billing","document_path":"/invoicing/component.md","problem_count":0,"kind":"service","lifecycle":"Active","owner":"finance-team"},{"title":"Ledger Service","description":"Double-entry financial records","bundle_label":"kb/billing","document_path":"/ledger/component.md","problem_count":0,"kind":"service","lifecycle":"Active","owner":"finance-team"}],"problem_count":0,"policy_summary":{"effective_minimum":"SeparateActors","obligations":[],"classification":"NotRequired","unknown_classification":false,"matched_rules":[],"conflicts":[]}}}
{"v":"0.2.0","product":{"project":"urn:mc:proj:lunar-docs-2b56cb85","workspace":"urn:mc:ws:lunar-docs-d1c8492f","kind":"Component","title":"payments-api","description":"Card authorizations","bundle_label":"kb/payments-api","document_path":"/component.md","lifecycle":"Active","owner":"payments","member_products":[],"attributes":[],"charter":{"Present":{"source":"InlineSection","title":"payments-api","preamble":"### Why it exists\nProcesses card authorizations.\n\n### Who it serves\nBilling and the shop.\n\n### What it does not do\nInvoices.","body":"### Why it exists\nProcesses card authorizations.\n\n### Who it serves\nBilling and the shop.\n\n### What it does not do\nInvoices.","why_it_exists":"Processes card authorizations.","who_it_serves":"Billing and the shop.","what_it_does_not_do":"Invoices."}},"requirements":[{"title":"Payments SLA","bundle_label":"kb/payments-api","document_path":"/req.md","version":"1.0.0"}],"connections":[],"components":[],"problem_count":1,"policy_summary":{"effective_minimum":"SeparateActors","obligations":[],"classification":"NotRequired","unknown_classification":false,"matched_rules":[],"conflicts":[]}}}
```

As in `run list`, a field with a fixed set of values is a text, such as
`"Active"`, or an object with one key that names the value, such as
`{"Custom":"yearly"}`:

| Field | JSON forms |
| --- | --- |
| `kind` | `"Product"`, `"Suite"` or `"Component"` (a standalone component) |
| `versioning_strategy` | `"SemVer"`, `"CalVer"`, `"DateBased"` or `{"Custom":"<text>"}` |
| `lifecycle` | `"Experimental"`, `"Active"`, `"Deprecated"` or `{"Custom":"<text>"}` |
| `charter` | `"Missing"`, or `{"Present":{...}}` with the source, the title, the preamble and the body |
| `source` of a charter | `"InlineSection"` for a `## Charter` section, or `{"LinkedDocument":{"bundle_label":"...","document_path":"..."}}` for a linked `type: Charter` document |
| `target_kind` of a connection | `"Product"` for a product or a suite, `"Component"`, or `"Unresolved"` when the server cannot find the target |

The text table shows the kind and the lifecycle in lower case, such as
`component` and `active`, or the custom text. These fields are text as the
frontmatter gives them:

- the `version` and the `owner`
- the `kind` of a component, such as `ui` or `service`
- the `relation` of a connection
- the `version`, the `date` and the `status` of a requirements document

A standalone component has no `suite`, and its `member_products` and
`components` are empty. The schema
[`product`](../../apps/cli/schemas/product/0.2.json) gives each field.

The record has the version `0.2.0`. Mission Control 0.14.0 wrote it with the
version `0.1.0` and other names, such as the kind in lower case and a charter
with a `status` field. `mission-control kb validate --stdin` refuses a
`product` line at version `0.1.x` with an unsupported version error and exits
with 2.

To validate a knowledge bundle against the built-in product rules from the
terminal without running the server, pass `--use product` to
`mission-control kb validate`, or inspect the profile rules with
`mission-control kb profiles show product`.

## Read documents

Review and the Knowledge Base show a document in three reading modes. Select the
mode above the document:

| Mode | What it shows |
| --- | --- |
| **Structured** (the default) | a card for each `##` section, with its diagrams and code. In Review, a specification also has a card for each requirement. |
| **Preview** | the formatted text, as one page |
| **Source** | the lines of the file, with line numbers |

The cards of the Knowledge Base do not show the frontmatter of the document.
**Source** shows it.

![Mission Control Review reading packet in Structured mode showing a requirement card of a proposed requirements specification with highlighted EARS clauses and the Scorecard and Rego Gates panel](/assets/screenshots/review-packet.png)

### Read an HTML design

Open a change in **Review** and select **Design**. If the design is an HTML
page, you can follow its table of contents and expand sections in the preview.
Choose **Source** to see the original HTML with line numbers.

A proposal or design can also link to an example. Select the link to open
the example inside the same review. Check the file name and revision above
the page. **Back to document** returns you to the link you followed.

The preview starts with scripts off. If a page needs a script to draw its
contents, check the screen captures supplied with the document. You can
still open **Source**. When a file is missing, the reader keeps its
description and explains why it could not load. Choose **Refresh files**
after restoring the file.

#### Try an example

Choose **Expand preview** for more room when a page is visible. If you
see only screen captures, open **Source** to inspect the page.

In a browser, choose **Start interactive preview** to try a supported
example. A sample approval changes only the example. **Reset** starts it
again. **Close** stops it and shows the static page. The preview can use
local images and styles. It cannot use the network, the project or the
desktop folder picker. Examples that need a full browser environment may
only work in part. The desktop app keeps scripts off.

![A linked review queue example with Back to document, Source, Reset and Close above the preview](/assets/screenshots/html-review.png)

### Resource views, cards and tags

In **Structured** mode, the server builds a resource view for a document in the
workspace tree: an outline of its parts and the facts that classifiers attach to
each part or text range. The page loads the document text and the view together
and pairs them only when their fingerprints match.

- **Cards from parts:** Each level-2 section part with body text below its
  heading becomes a section card. Consecutive blocks that sit outside any
  section part (such as an introduction before the first heading) form an
  **Overview** card. Frontmatter and the document title heading do not make
  cards.
- **Tags:** A section card shows one tag for each `type` fact attached to its
  part (for example, `Purpose` or `Delta Section`).
- **Requirements in Review:** Review names each specification file a
  **Requirements specification** and shows its baseline: **Current** for an
  accepted specification, and **Proposed** for a specification that a change
  proposes. Each trusted `Requirement` part with a `name` renders as a
  requirement card with its EARS pattern badge, highlighted EARS role spans,
  marks for sentences that do not parse as EARS, and scenario cards with one row
  per clause. Any prose before the first requirement of a section stays in a
  section card above those requirement cards. The Knowledge Base reader renders
  the same file as section cards with tags only.
- **Change badges:** A requirement card of a proposed requirements
  specification shows the badge **Added**, **Modified** or **Removed**, from
  the built-in `requirement-change` fact about its part. A requirement of a
  current requirements specification, and a requirement outside each delta
  section, has no change badge.

#### One OpenSpec reader across Plan, Build, Review, and `kb validate`

The server OpenSpec adapter builds its requirements, scenario clauses, task
items, and diagnostics from the same `ResourceView` projections (including
the built-in Rego classifiers `openspec-renames` and `openspec-tasks`) that
Review cards and `kb validate` read. A heading without a name (`### Requirement:`)
or a section tagged `type: Requirement` only by a workspace pack produces no
requirement card and is not counted. If a Rego classifier fails or exceeds a
host limit, the view records a `classifier-problem` fact and the intent
projection records a `ParseProblem` diagnostic for that document.

| Text | Before | After |
| --- | --- | --- |
| `## added requirements` in lower case | Not read | Read |
| `### Requirement:` before the first delta section or under another level-2 heading | Not read | Read, with no change badge |
| `### Requirement:` with no name | Card titled `Requirement` | No card and not counted |
| A requirement heading or task line in a fenced code block | Read | Not read |
| `- WHEN ...` without `**` marks | Read | Not read |
| `- **when** ...` in lower case or `- **GIVEN** ...` | Not read | Read as a WHEN clause |
| Two `- **WHEN**` clauses in one scenario | Joined with a space | Joined with ` AND ` |
| `* [x] 2.1 ...` and `- [~] 2.2 ...` | Not a task | Read as tasks (the second is not done) |
| `- [ ] 1. Write the docs` | Code `1.` | Empty code; label keeps `1.` |
| A proposed requirements specification with only renames | `EmptySpec` diagnostic | No `EmptySpec` diagnostic |

For the full table of intended differences from the removed line parsers, see
[OKF and OpenSpec](okf-and-openspec.md#one-reader-for-openspec-files).
- **Documents without a view:** While the first view is loading, **Structured**
  mode shows untagged section cards from the document lines. Documents from a
  mounted folder outside the workspace tree also use those untagged section
  cards and show no notice. If the server cannot build a view or an outline, or
  the page cannot decode the reply, a notice explains why above the fallback
  cards. If the view is built with a partial input problem (such as an invalid
  `openspec/ears.yaml` lexicon or a symlinked `.mission-control/resources.jsonl`),
  the cards, tags and highlights of the view still appear below a notice that
  names each skipped input.

## Comments on documents

A comment is a remark on a document of a project, or on a range of its text. A
reply makes a thread, and a thread is open or resolved.

- The **Comments** tab of the inspector shows the threads of the open document,
  next to the **Links** tab of the Knowledge Base and the **Metadata** tab of
  Review. The number on the tab is the number of open threads. Add a comment or a
  reply there, and resolve or reopen a thread.
- To add a comment on a range, open the document in **Source** mode, select the
  text and select **Add comment**. A form opens below the last selected line, so
  you can write the comment where you read. **Cancel** closes the form. A mark
  shows the range of each thread. When the text of a range is no longer in the
  document, the thread says so and keeps the quote. Select a mark to show its
  thread in the **Comments** tab.
- **Structured** and **Preview** show the marks too. When the quote of a thread
  occurs once in its paragraph, list item, table cell or heading, that text is
  highlighted. Else a pin in the margin of the block, or of the card title,
  counts its threads. Select a highlight or a pin to show the thread in the
  **Comments** tab. When the file changed after the document was loaded, these
  modes show no marks until the next load.
- In **Structured** mode, each card has a **Comment** button. It opens a form at
  the end of the card for a comment on the whole document. Only one form is open
  at a time; a form that moves to another card keeps its text.
- **Comments** in Review shows the comments of the whole project, with the counts of
  the threads, of the open threads and of the detached documents. It does not
  need an open document.

### Comment on a preview

Open **Comments** to comment on the HTML page. Describe
the screen and the steps you took, or select text in **Source**. The thread
records the page, the document you opened it from and the revision of its
local files. Even a change to a style sheet can make a draft out of date.
If the save fails, copy your draft before refreshing. Compare the new
preview before you submit it again. Earlier threads stay in the history
without highlighting text on the new preview.

### Find comments after a move

A comment stays with its document when you move or rename the file, for example
when OpenSpec archives a change. When Mission Control cannot find the file, the
document is detached: **Comments** shows its threads and the files that it can be,
and you select the file to attach it to.

Mission Control writes the comments into the project, so they go into Git with the
files:

| File | Content |
| --- | --- |
| `.mission-control/comments.jsonl` | the comments and the states of the threads, one event on each line |
| `.mission-control/resources.jsonl` | where each document with comments is, one event on each line |
| `.mission-control/.gitattributes` | `*.jsonl text eol=lf merge=union`, so that Git merges the comments of two branches with no conflict. Mission Control keeps your other lines in it. |

Mission Control only adds lines to the two logs. A comment is a
[W3C Web Annotation](https://www.w3.org/TR/annotation-model/). The author of a
comment is the `user.email` of `git config`, or `human:local` when the project has
none. A comment can be on a file of at most 2 MiB, and its text has at most 16384
bytes.

Mission Control 0.9 kept the comments in `.mission-control/notes.jsonl`. When a
project has this file, Mission Control does not show its comments and does not
save a new comment. Select **Convert** in the **Comments** tab, or in **Comments**
in Review. Mission Control adds the comments of the old file to
`.mission-control/comments.jsonl` with their identifiers, and then removes the
old file. Commit the two files together.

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
| The effective workflow, or a workflow pack | The **State Machine** view in **Plan** |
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

## Agent sessions

Press `6` or select **Agents** in the strip. Check the workspace name above
**Sessions** before starting work. If there is no workspace, select a project
first. Sessions with the latest activity appear first. Search by filename,
action, agent or session ID. The last characters of the ID distinguish similar
sessions. Select a row to load its conversation.

![Sessions for the active workspace with a rule conversation and an unsent follow-up](/assets/screenshots/agents-sessions.png)

### Start beside a rule

In **Rules**, select **Enlist agent** to work on an existing rule pack. Check
the filename and **Read-only** above the prompt. With **Read-only** you can
review a verified proposal before you apply it. **Workspace write** lets the
agent edit files directly when the workspace permits it.

![Rule pack prompt with Claude Code, a model, effort and the send arrow](/assets/screenshots/agents-composer.png)

Choose the agent, **Model** and **Effort** below the prompt. **Default** uses
the configured model. Select **Custom…** to enter another model ID. A suggested
model may require access from your provider. **Auto** leaves effort to the
agent. Other levels appear when the installed command and model support them.

### Send a prompt and read the reply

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

### Archive or resume

**Active** includes running sessions and conversations you can continue.
Select **Archive session** on a ready or failed conversation to move it to
**Archived**. Select **Restore session** to continue. Closed sessions stay
read-only. Archiving saves only session IDs in this browser or desktop profile.
If local storage is unavailable, the choice lasts until you reload.

### Retry a turn

- **Retry** sends a failed or interrupted prompt as a new turn with the current
  model and effort. It keeps any other follow-up draft.
- **Retry safely** appears if the connection dropped and Mission Control could
  not confirm the result. It sends the same request ID, prompt, model and
  effort again so the server can recognize a turn it already accepted.

### Review Assist form history

`Assist form` turns from **Products** Studio appear in the active workspace's
**Sessions** list labeled **Assist form**. Select a row to inspect its status,
provider, prompt, token usage, read-only tool activity and reasoning, and the
verified outcome summary (per-field review cards live in **Products** Studio).

- While a turn is running, you can select **Cancel** in the Studio Assist panel
  or **Cancel turn** in the **Sessions** drawer/view.
- Finished `Assist form` turns are **history-only**: Mission Control omits the
  follow-up composer, **Retry**, file proposal **Apply**, and historical merge
  controls. To ask for fresh suggestions against your current draft, return to
  **Products** Studio and select **Assist form**.

## See and stop the server

```shell
mission-control status    # the servers that run, with their addresses
mission-control stop
```

**Stop Mission Control** in the page also stops the server. The projects stay in
the list. After the next start, use a new link: the old pages do not work.

To run the server in a terminal and not in the background, use `serve`. It prints
a link and opens no browser. Ctrl+C stops it.

```shell
mission-control serve
```

## Separate copies

An instance is one copy of Mission Control. It has its own server, login and
project list. The option `--instance` selects it, and then the environment
variable `MISSION_CONTROL_INSTANCE`. Without them, a command uses the instance of
its release channel, which is `stable` for a normal release and for a build from
the repository.

| Instance | Port |
| --- | --- |
| `stable` | 3090 |
| `insiders` | 3091 |
| `nightly` | 3092 |
| `dev` | 3093 |
| another name, such as `review-42` | a free port |

```shell
mission-control web --instance review-42
mission-control stop --instance review-42
```

A name has 1 to 32 lower-case letters, digits and hyphens, and starts with a
letter. `status` shows all instances, unless you give `--instance`.

If another program uses the port, the command says so and stops. Then select
another port with `--port 4000`, or a free one with `--port 0`. Only `web` and
`serve` have this option. The server of the
desktop app takes a free port itself when another program uses the fixed one.

### Files

The files of an instance are in `instances/<name>` below the base folder. Only
your user can read them.

| System | Base folder |
| --- | --- |
| Windows | `%LOCALAPPDATA%\moonrockz\mission-control` |
| macOS | `~/Library/Application Support/moonrockz/mission-control` |
| Linux | `$XDG_DATA_HOME/moonrockz/mission-control`, or `~/.local/share/moonrockz/mission-control` |

| File | Content |
| --- | --- |
| `projects.toml` | the project list |
| `server.json` | the port, the version and the secret of the server that runs. Do not share it. |
| `server.log` | the output of the last start in the background |
| `server.lock` | nothing. The server locks it, so an instance has one server only. |

The desktop app of an instance is in `desktop/<name>` below the base folder, if you
[installed one](desktop.md). The log of these installations is in `logs`.

### Use another base folder

`MISSION_CONTROL_HOME` is the complete path of another base folder. Use it for a
trial that must not change your projects. With `--port 0`, the trial also does not
need the port of your own server.

```shell
MISSION_CONTROL_HOME=/tmp/mission-control-trial mission-control web --port 0
MISSION_CONTROL_HOME=/tmp/mission-control-trial mission-control stop
```

In PowerShell:

```text
$env:MISSION_CONTROL_HOME = "$env:TEMP\mission-control-trial"
mission-control web --port 0
mission-control stop
Remove-Item Env:MISSION_CONTROL_HOME
```

Each command needs the same value. Without it, `stop` stops your own server.

## Use the commands in a script

`--format jsonl` writes JSON records to standard output, and messages for people
go to standard error. `web --no-open` writes only the link to standard output. See
[the record schemas](../../apps/cli/schemas/README.md).

```shell
mission-control project list --format jsonl
mission-control web --no-open --format jsonl
```
