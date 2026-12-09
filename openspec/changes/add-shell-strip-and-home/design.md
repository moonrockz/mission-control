# Design

## Context

See [proposal.md](proposal.md) for the reason. The spike of issue #115 built a rough strip and Home and measured the data sources. These facts from the spike and from the code shape the design:

- The web UI has one `Perspective` enum (`apps/web/state/shell_types.mbt`) with `Plan`, `Build`, `Review` and `Knowledge`. Only 37 places in the production code of `apps/web` read `model.perspective`. The type is used outside `apps/web/state` in 7 files. The spike put a `StripItem` on top of it with about 70 changed lines and no change to `plan/`, `build/`, `review/` or `knowledge/`.
- `NavTarget` (`state/shell_types.mbt`) records the route, the perspective, the Plan view, the review document and the Knowledge view. The route has two forms: `#/projects/<urn>` and `#/projects/<urn>/workspaces/<urn>`. The keys `1` to `4` are in `state/shortcuts.mbt`.
- An app command is a `@proton_contract.command` in `pkgs/contracts/app/commands.mbt`, listed in `server_commands`, served from the `operations` table in `pkgs/server/operations.mbt`, called by the web through `apps/web/connection/rpc.mbt`, and called by the CLI through `Host::call` in `apps/cli/command/launch.mbt`. `list_workspaces` is the model for this change.
- The server runs tools through `RealMachine::run` (`pkgs/server/machine.mbt`), which allows only `git` and has a default timeout of 5 s. Backends describe tool calls as pure `@core.Inquiry` values, which run one after the other.
- The counting rules of the delivery-convergence check are inline in `checks/drafts/delivery-convergence/check.mbtx`. A `.mbtx` script can import only published packages.
- Measured on this repository with 55 local branches and 21 worktrees: one `git` call takes 5 to 70 ms, `gh pr list` takes 0.55 to 1.1 s, and the whole derivation takes 4.3 to 4.7 s one source after the other and 0.49 to 0.64 s with 8 sources at a time.

## Goals / Non-Goals

**Goals:**

- One derivation of the runs on the server, used by Home, Delivery and the CLI, so that the three show the same health.
- A reply in less than 1 s for this repository when the `gh` cache is warm, and in less than 2 s when it is cold.
- The strip on top of the perspectives of today, with no change to the four perspective views.

**Non-Goals:**

- A push of the runs from the server. The UI asks again on a timer.
- A shared package for the check and the server in this change. The check keeps its copy.
- A run model that another forge than GitHub can fill.

## Decisions

The decisions follow one journey. The owner opens Mission Control in the morning. Home shows that the run `feat/structure-provider-extensions` is off plan. The owner selects it, and Delivery opens its workspace on Build.

#### Data flow of the runs

```mermaid
flowchart LR
  subgraph Git
    R[for-each-ref --no-merged]
    L[log --numstat per branch]
    T[show tip:tasks.md]
    C[ls-tree base openspec/changes]
  end
  G[gh pr list, cache 60 s]
  R --> P[Pure rules: kind, size, tasks, health, order]
  L --> P
  T --> P
  C --> P
  G --> P
  P --> Q[list_runs reply]
  Q --> H[Home]
  Q --> D[Delivery list column]
  Q --> X[run list in the CLI]
```

### RUN-1. Pure rules in a new package of the server

The rules of a run are a functional core: they take the text that Git and `gh` print and return the runs. They go into a new package `moonrockz/mission-control-server/runs` with no I/O. It holds the parse of `git log --numstat` output, the kind of a file (requirement or delivery), the sizes after the last delivery commit, the count of tasks, the kind of a run, the health and the order of the rows.

The health thresholds are named constants in one place: 5 commits and 2,000 lines for `Off plan`, 3 commits and 1,000 lines for `Drifting`, and 3 days for `Idle`. Decision 0021 calls them a first guess, so a later change can tune them in one place.

The server computes the health and the order, not the UI. The CLI and the UI thus show the same result, and the tests of the rules run on all four targets.

Alternatives: put the rules in `apps/web/state` (the CLI cannot use them), or in `pkgs/factory` (that package is an event-sourced ledger, and this is a read model with no events). A shared package with the check is better, but the check can import only a published version. After the next release, a follow-up can change the check to import `runs`.

### RUN-2. Two phases of reads, with 8 tools at a time

In the morning journey, the server first needs to know which branches are runs, and then reads each of them. So the reads have two phases.

#### Reads of one request

```mermaid
sequenceDiagram
  participant UI as UI or CLI
  participant S as Server
  participant Git as git
  participant GH as gh (cache)
  UI->>S: list_runs(project)
  par Phase 1
    S->>Git: symbolic-ref origin/HEAD, rev-parse base
    S->>Git: for-each-ref --no-merged=base refs/heads refs/remotes/origin
    S->>Git: ls-tree -d base openspec/changes
    S->>GH: pr list open, pr list merged (when the cache is old)
  end
  par Phase 2, 8 at a time
    S->>Git: merge-base base branch
    S->>Git: log --no-merges --no-renames --numstat base..branch
    S->>Git: show tip:openspec/changes/<c>/tasks.md
  end
  S-->>UI: ProjectRuns
```

Phase 1 finds the base (RUN-4), the candidate branches and the change folders of the base. `git for-each-ref --no-merged=<base>` drops each branch with no new commit in one call, so the server does not read the 30 stale branches of a large repository one by one. Phase 2 reads each candidate: its merge base (an orphan branch has none and is dropped), its log with the added lines of each file, and the `tasks.md` of each change that it names.

The pure core makes the plan of each phase as a list of independent `@core.Inquiry` values. The handler runs the list with an async task group of at most 8 at a time. The core then folds the answers into the reply. This keeps the I/O in the shell and makes the plan testable with a fake machine.

Alternatives: one sequential `Inquiry` (4.5 s, measured), or one `git log` for all branches together (it cannot tell which branch a commit belongs to when branches share commits).

Failure: when a call of phase 1 fails, the reply is unavailable with the reason. When a call of phase 2 fails for one branch, the reply is also unavailable, so a run never shows a wrong size. A timeout is a failure. The timeout of each call stays at the default of 5 s.

### RUN-3. `gh` with a cache of 60 s

The server adds `gh` to the allowed tools. It runs two calls in the project folder:

```text
gh pr list --state open --limit 100 --json number,title,headRefName,isDraft,url
gh pr list --state merged --limit 20 --search "merged:>=<UTC date of yesterday>" --json number,title,mergedAt,url
```

The `App` keeps the result of each project for 60 s, as it keeps `observed_workspaces`. It keeps a failure for 60 s too, so a machine with no `gh` does not start a process for each refresh. The reply gives the pull request state as `Known` or `Unknown(reason)`: not installed, no login (exit code 4 of `gh`), or failed.

The server does not set a token and does not read one. `gh` uses its own login. The server sets no prompt: `gh` gets no terminal and exits when it needs input. Assumption to verify in the first task: `@process.collect_output` can set `GH_PROMPT_DISABLED=1` for the child process. If it cannot, the empty standard input is sufficient, because `gh` does not prompt without a terminal.

Alternatives: the GitHub REST API from the server (it needs a token store, which is a new security boundary), or no pull requests (Home then cannot show reviews or merges).

### RUN-4. The base and no fetch

The base is the target of `refs/remotes/origin/HEAD`, or `origin/main`, or `main`. The reply gives the time of the last update of the base from `git reflog -1 --format=%ct <base>`, or the committer time of its tip when it has no reflog.

The server does not run `git fetch`. Decision 0025 said that the server fetches on a timer. This design changes that: a fetch writes references and takes the locks of the repository, so it can make a `git fetch` or `git pull` of the user or of an agent fail at the same time. The server is read-only (spec "Read-only derivation"). Home shows the age of the base, so the owner sees when the data is old. The product bundle records this change of decision 0025.

### RUN-5. Contract of `list_runs`

```text
list_runs : Command[ProjectId, ProjectRuns]

ProjectRuns  = Available(RunsReport) | Unavailable(String)
RunsReport   = { base, base_updated_at, pull_requests : PullRequestState,
                 runs : Array[Run], recent_merges : Array[Merge] }
PullRequestState = Known | Unknown(String)
Run          = { name, kind : RunKind, branch : String?, changes : Array[ChangeTasks],
                 size : RunSize?, last_commit_at, pull_request : PullRequest?,
                 health : RunHealth }
RunSize      = { commits, requirement_lines, delivery_lines,
                 commits_after_delivery, requirement_lines_after_delivery }
```

The reply types are in `pkgs/contracts/app/runs.mbt` with JSON codecs and round-trip laws. The runs are in the order of Home, so each client shows them as they come. Time values use `@app.UnixMillis`.

The name of a run is the change name for a `Change` run, the part after `campaign/` for a campaign, and the branch name otherwise.

### UI-1. The strip sits on top of the perspectives

In the morning journey, the owner sees Home, then selects Delivery. The UI keeps `Perspective` and adds `StripItem` (`Home`, `Products`, `Intent`, `Delivery`, `Knowledge`, `Agents`, `Process`) to `apps/web/state`. `Model` gets a field `strip`. A new message selects a strip item. For `Intent`, `Delivery` and `Knowledge`, the step sends the `SetPerspective` action of today, so the history, the inspector rules and the effects do not change. `SetPerspective` also sets `strip` from the perspective, so a jump of today (for example from the Plan inspector to Review) keeps the strip correct.

Delivery remembers whether `Build` or `Review` was last, in a field of the model, so that a return to Delivery opens the same view.

Alternative: replace `Perspective` with `StripItem`. It changes 37 reads and the routing of the four views for no gain to the user, and the spike showed that the overlay works.

### UI-2. List column for each strip item

`chrome/chrome.mbt` chooses the content of the primary sidebar from `model.strip`:

| Strip item | List column | Main area |
| --- | --- | --- |
| Home | Today and the persona views with `No view yet` | Today |
| Products, Agents, Process | The name of the item | Placeholder |
| Intent, Knowledge | The projects and workspaces of today | The perspective of today |
| Delivery | The runs of the open project | Build or Review |

The rules of today for the primary sidebar (hide with Ctrl+B or Cmd+B, the width, the sheet on a small window) apply to each list column. The Agents drawer of today stays in the top bar. The strip item `Agents` shows a placeholder and does not open the drawer, so that a strip item always selects a view.

In Delivery, the list column needs the runs of the open project. The UI uses the same `list_runs` reply as Home and keeps it in the model for each project.

A run of the morning journey has the branch `feat/structure-provider-extensions`. When a peer workspace of the open project has that branch, the UI opens the workspace with the route of today. When no workspace has the branch, the UI marks the run and shows its numbers in the main area above the Build view.

### UI-3. Keys, route and history

The keys `1` to `7` select the strip items in their order (decision 0024). They replace the keys `1` to `4` in `state/shortcuts.mbt`, with the same guard: no key works while a text field or a dialog has the focus. The palette gets one action for each strip item, and the actions "Switch to Plan" and the others stay for the four perspectives.

The route gets the form `#/home`. The other strip items have no route of their own in this change: a project route opens the strip item of the perspective in the model. `NavTarget` gets the field `strip`, so Back from Delivery returns to Home.

### UI-4. Refresh while visible

When Home becomes visible, the UI sends one `list_runs` call for each project in the list. While Home stays visible, a timer subscription sends them again each 30 s. The subscription exists only while `model.strip` is `Home` and the page is not hidden, so a hidden tab costs nothing. Delivery asks for the runs of the open project when it opens, with no timer.

For this repository the server reads Git each 30 s while Home is visible: about 0.5 s of work for each refresh. A slow reply does not start a second call: the UI sends a new call for a project only when the last one has returned.

### UI-5. Icons and accessibility

New 24x24 SVG files in `apps/web/assets/svg/icons/` for Home, Products, Intent, Agents and Process. Delivery and Knowledge use the `Branch` and `BookOpen` icons of today. The strip is a `nav` with the label `Main`. Each item is a button with an accessible name, a tooltip with its name and key, and `aria-current="page"` when it is selected. A health has text next to its color, so color is not the only signal. Each pair of colors keeps the contrast of the theme laws.

### CLI-1. The `run list` command

The command follows `workspace list`: the words in the contract (`Run(List)`), the parse in `apps/cli/request`, the call in `apps/cli/command`, the usage text, a `Run` record in `apps/cli/output/record.mbt` and the schema `apps/cli/schemas/run/0.1.json`. The text form is one row for each run, in the order of the reply. A reply with `Unknown` pull requests writes its reason to standard error and exits with 0.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A repository with hundreds of remote branches makes phase 2 slow. | `--no-merged` drops merged branches in one call. The reply time is measured in the acceptance tests on a repository with 60 branches, and the limit of 8 tools at a time keeps the load bounded. |
| Process start is slower on Windows, and CI does not measure it. | The smoke tests on Windows run `run list` on a small repository and report the time. A slow result opens an issue, not a failure. |
| `gh` has a rate limit of the GitHub API. | Two calls each 60 s for each project are far below the limit of 5,000 calls each hour. |
| The health rules are a first guess and can mark good work as off plan. | The thresholds are constants in one place, and the CLI shows the numbers behind each health. |
| The keys `2` to `4` change their meaning. | The release notes and `docs/guides/web-ui.md` say it. The tooltip of each item shows its key. |
| The browser tests that click the perspective tabs break. | The same change updates them, in the group of the strip. |
| A local branch and its remote copy differ, and the UI shows the older work. | The rule uses the tip with the later commit. |

## Migration Plan

No data on disk changes. The new reply type is a new command, so an older UI does not call it. A newer UI with an older server gets an unknown-command error for `list_runs`, and Home shows the message of today for an upgraded server. Rollback is a revert of the change.

## Open Questions

- The persona views of Home. They are items with `No view yet` until the open question of the product bundle has an answer.
- A key for each view of the Delivery switch. The arrow keys of the tab list are sufficient for now.
