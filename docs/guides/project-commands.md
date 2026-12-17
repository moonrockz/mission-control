---
title: Project commands
summary: Register a folder, inspect delivery runs and manage products from the terminal.
order: 2
---
# Project commands

Run these commands from a terminal with [Mission Control installed](getting-started.md).
The CLI and the [web UI](web-ui.md) share a project list. Use the same
[instance and base folder](web-ui.md#separate-copies) in both.

## Register a checkout without guided setup

If `mission-control setup --help` reports an unknown command, run these
commands from the root of a checkout that already contains a product.

```shell
mission-control project add . --instance example
mission-control product list . --instance example
```

Use the same instance name in both commands. The first registers the folder
on your computer. The second lists the products in that folder. For example,
in a Moonbase checkout, look for `Moonbase` in the `kb` bundle. You can use
that product without creating another one. If you started with a clean
checkout, `git status --short` should still print nothing.

To see the same project list in the browser, run
`mission-control web . --instance example`. When you finish, run
`mission-control stop --instance example`.

## Review a repository before setup

Run `mission-control setup --existing .` at your Git root to preview
changes without registration.
**`mission-control setup .` registers the folder immediately** and opens the
[checklist](#resume-setup).

Choose one target. Give each new repository an unused folder name.
The review shows its full path.

| Goal | Command |
| --- | --- |
| Start a Git repository without a remote or sample work | `mission-control setup --starter garden` |
| Try Calendar reminder #42 with simulated activity | `mission-control setup --demo orbit` |
| Inspect the current checkout | `mission-control setup --existing .` |
| Inspect a registered workspace | `mission-control setup --project PROJECT --workspace WORKSPACE` |
| Try a separate Orbit example from the current checkout | `mission-control setup --existing . --demo-copy` |

Replace `PROJECT` and `WORKSPACE` with the full IDs from
`mission-control project show` and `mission-control workspace show`.
You can omit `--workspace` for a project with one workspace.
`--demo-copy` also works with `--project`. The example uses fresh local
sample files. Your checkout, history, settings and credentials stay separate.

### Choose additions and confirm

For a starter or existing project, setup offers a product and knowledge
files by default. It keeps existing files and links. Use `--no-product` to
skip the product or `--no-knowledge` to skip the knowledge files. A new
product still needs `kb/index.md`. Add `--workflow` for OpenSpec and a
local review workflow.

```shell
mission-control setup --starter garden --no-product --workflow --interactive
```

Check the destination and each addition, then type `yes` to apply or press
Enter to cancel. For two separate commands, omit `--interactive`, inspect
the preview, then repeat the command with the printed `--confirm DIGEST`
argument. If a choice or the checkout changes, get a fresh review.

### Recover, reset or exit

- **Interrupted setup** keeps completed files. Review the checkout again
  with `--existing PATH`, including a partially created starter. For an
  interrupted demo, use a fresh name with `--demo`.
- **Reset** with `mission-control setup --reset-demo PROJECT --interactive`.
  Use the demo project ID from setup. You get a fresh example and a new ID.
  Your edits stay in the previous folder shown in the review.
- **Exit** with `mission-control setup --exit-demo PROJECT --interactive`.
  Use the current demo ID. This removes its registration and keeps the files.

## Resume setup

Guided setup starts with 0.17.0. Run `mission-control setup --help` in your
checkout to check the active CLI. For 0.16.0, use the
[registration commands](#register-a-checkout-without-guided-setup).

Use the same instance in the terminal and [Home](home.md#set-up-from-home).
Each saved answer is available when you reopen the checklist.

```shell
mission-control setup
mission-control setup .
mission-control setup --status
```

The first command offers a persona and a numbered checklist. Enter a number
to add a repository, link a product, add a team or review your choices.
Press Enter at the checklist to finish later. Resume here or in [Home](home.md#set-up-from-home)
on the same instance. Both clients show your saved choices.

The second command registers the current folder on this computer. Use
`--status` to inspect saved choices without registering a folder. To check
one registered Project, run `mission-control setup . --status` in its folder.
If you use a separate instance, add `--instance NAME` to each command.

### Link the Products a Project contributes to

1. Choose **Product association**. Use **Search** or **Filter by kind**
   and toggle each Product, Product Suite or Component by number.
   Each selected source keeps its `[x]` mark across searches.
2. Choose **Review links**. Check the Project, direct links and each path.
   A Component leads to its Product or Suite. A Suite leads to its active
   member Products. Each Product counts once, however many paths reach it.
3. Type `y` to save the reviewed links in Config DB. Press Enter instead
   to revise them. To remove a link, toggle it off and review again.
4. Check `mission-control setup . --status`. Setup is complete when a
   registered Project has at least one resolved Product. Optional choices
   can wait. An empty Suite or missing document can reopen this step.

To create a document, choose **Create Product**, **Create Product Suite**
or **Create Component**. Select members or an owner in the current
checkout. Check the file preview and type `y` to create only those files.
Review the links separately. If linking fails, choose **Refresh catalog**
and review again. The files remain available even if you cancel.

### Assist setup

For optional help, choose **Assist setup** at the first persona prompt or
from the checklist. Review the sources and [saved Claude Code connection](assist-setup.md#choose-your-claude-code-connection).
Describe your responsibilities before choosing **Suggest answers** or
reviewing a guided handoff.
[See what the provider receives](assist-setup.md#request-and-review-suggestions). In an interactive
native terminal, press Enter while waiting to cancel the request.

Choose a suggestion to inspect its evidence, change it or leave it for
later. Choose **Review draft**, then **Apply to draft**. Open a link to
review all selected links together. Other steps have their own confirmation.
Creating a Studio product or installing factory files requires another review of the
checkout changes. Leaving setup discards unsaved drafts. The command
`mission-control setup --status` never requests suggestions.

### Checklist choices

- Use **My profile** to [verify your GitHub login](home.md#connect-your-own-account)
  and confirm your own Individual. For device approval, keep the terminal
  open. Press `C` to copy the code or `O` to copy it and open GitHub.
  Clipboard history may retain the code. You can always type it at
  [github.com/login/device](https://github.com/login/device).
  Check your login and **Moonrockz Mission Control** before approving.
  Return to the same terminal to review the link. Press `Q` while waiting to cancel.
- Alternatively, choose **Enter a personal access token (hidden)**.
  Paste your own token only at the hidden prompt. Never pass it as an argument.
  Both options need the native CLI in an interactive terminal. You can also
  use your active GitHub CLI login or continue locally.
- Check the instance, login, numeric ID and Individual before confirming.
  At the final link review, type **B** to choose again or press Enter to cancel.
  Saving a credential requires a separate **y** each time you choose.
  After linking, `mission-control setup --status` shows the login and ID even
  when you used the token once. In **My profile**, choose
  **Check saved credentials and retry cleanup** to reuse a saved credential.
  You can disconnect a login directly from **My profile**. Use **My teams**
  to change memberships.
- Choose **People & teams** to add directory records. Toggle relationships
  by number, review the changes and confirm the save. For an Individual,
  choose a title and group to [record a leadership role](people.md#assign-a-role).
  Selecting a persona separately changes the order of work on Today.
- Choose **Skills & factory** after selecting a repository to choose agents,
  a language profile, an optional OpenSpec schema and `.gitattributes` LF
  rules. Setup shows the exact files it will add, update or remove before
  writing anything.

## Check and repair repository setup

`mission-control doctor` checks the local environment and, when run inside a
repository that has a factory or OpenSpec lock file, checks the managed
factory bundle, OpenSpec schema bundle and `.gitattributes` LF rules.

```shell
mission-control doctor
mission-control doctor --fix
mission-control doctor --fix --force
```

- `mission-control doctor` reports missing managed files, CRLF line-ending
  drift, local edits, outdated lock versions and missing `.gitattributes` LF
  rules. Repositories without lock files pass cleanly.
- `mission-control doctor --fix` restores missing managed files, normalizes
  CRLF line endings, upgrades outdated unmodified bundles, removes unchanged
  retired files and appends missing `.gitattributes` LF rules. It refuses to
  overwrite locally edited managed files.
- `mission-control doctor --fix --force` overwrites locally edited managed
  files to match the installed bundle. Passing `--force` without `--fix` is a
  usage error.

## Use projects from a terminal

```shell
mission-control project add .       # add the current folder
mission-control project list
mission-control project show        # the project that contains the current folder
mission-control project show docs-00000003
```

Replace `docs-00000003` with the short ID from `mission-control project list`.
Both `show` and `remove` also accept a full ID such as
`urn:mc:proj:docs-00000003`, a path such as `./docs`, a project title or a
folder name. A short ID takes precedence over a title or name. If several
projects match, the command lists them and changes nothing.

To remove a registration, check the folder with `project show`, then use
the same ID in `mission-control project remove docs-00000003`. Your files
stay on disk.

> [!NOTE]
> The server owns the project list. So each `project` command, also `list`, starts
> the server if it does not run, and the server continues after the command.

## List the runs of a project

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

## Manage live workflow runs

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

## Author and manage products from a terminal

The `mission-control product` command family shares the same server operations,
lossless OKF patcher, Archive semantics, and Recycle bin safety checks as the
**Product catalog** in **Linked Data**. Without a project argument, each subcommand targets the
project that contains the current folder (or accepts an ID, path, or name).

When you create a product, Mission Control checks the indexes in the OKF
bundle. If no entry points to the product, it adds a list item to the root
`index.md` with the product title and any description you supply. It keeps
existing entries and prose unchanged.

```shell
mission-control product list
mission-control product list --include-archived --include-baseline --format jsonl
mission-control product create --kind product --title "Billing" --version 2.4.0 --versioning-strategy semver --owner finance
mission-control product update --bundle kb --path /products/billing/product.md --version 2.5.0 --attr x-tier=tier-1
mission-control product archive --bundle kb --path /products/billing/product.md --children detach
mission-control product restore --bundle kb --path /products/billing/product.md
mission-control product bin --bundle kb --path /products/spike/product.md
mission-control product trash
```

> [!WARNING]
> Check the contents of the recycle bin before using `mission-control product purge --all --yes`.
> That command permanently deletes every entry in the bin.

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

For milestones, workstreams and roadmaps, use `mission-control planning list`. See
[Read the plan in a script](planning.md#read-the-plan-in-a-script).

### Product records in JSON Lines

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
| `declared_type` | `{"iri":"...","label":"..."}` for a resource of [your own type](products.md#use-your-own-types); absent for a built-in type |

The text table shows the kind and the lifecycle in lower case, such as
`component` and `active`, or the custom text. For a resource of your own type,
the column `KIND` shows the label of that type, such as `Enterprise Suite`, and
the record still has the built-in `kind`. These fields are text as the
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

## Use the commands in a script

`--format jsonl` writes JSON records to standard output, and messages for people
go to standard error. `web --no-open` writes only the link to standard output. See
[the record schemas](../../apps/cli/schemas/README.md).

```shell
mission-control project list --format jsonl
mission-control web --no-open --format jsonl
```

## Next steps

- [Track a GitHub issue through delivery](track-github-issues.md) or save it for later.
- [Link GitHub Projects](link-github-projects.md) to compare board updates on one issue.
- [Track a GitHub Discussion](track-github-discussions.md) from an accepted workaround to a verified fix.
- [Track a failed GitHub Actions run](track-github-actions.md) even if a rerun passes.
- [Add another workspace](web-ui.md#choose-your-workspaces) to track a second checkout.
- [Inspect workflow stages](workflows-and-scoring.md) or [edit a product in the studio](products.md#edit-a-product-in-the-studio).
