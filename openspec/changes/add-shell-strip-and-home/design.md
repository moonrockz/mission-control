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
    C[ls-tree base openspec/changes/]
  end
  G[GitHubSource: gh, cache 60 s]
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

The rules of a run are a functional core: they take the text that Git and `gh` print and return the runs. They go into a new package `moonrockz/mission-control-server/runs` with no I/O. It holds the parse of `git log --numstat` output, the kind of a file (requirement or delivery), the sizes after the last delivery commit, the count of tasks, the kind of a run and the health.

A file under `openspec/changes/archive/` is a delivery file, and an archive folder is not a change folder. An archive commit moves a whole change, so with `--no-renames` it adds all the lines of the change again. As requirement lines, a normal archive of a 2,500-line change would be `Off plan`, and one archive would name two changes and make a `Campaign`. This repository has 14 branches that change `openspec/changes/archive/`. The draft check still counts these lines as requirements. The follow-up that makes the check import this package removes the difference.

The kind uses the first rule that applies: `Spike`, `Campaign`, `Change`, `Branch` (spec "Kind of a run"). `Stuck` needs at least one task, so a change with no `tasks.md` is never stuck. `Drifting` needs the pull request state `Known`, so a machine with no `gh` does not mark each branch as drifting.

The health thresholds are named constants in one place: 5 commits and 2,000 lines for `Off plan`, 3 commits and 1,000 lines for `Drifting`, and 3 days for `Idle`. Decision 0021 calls them a first guess, so a later change can tune them in one place. The place is `pkgs/contracts/app/runs.mbt`, not the package `runs`: the UI draws the size of a run against the limits of `Off plan`, and the web UI imports only the contracts.

The server computes the health, not the UI. The order of runs is a function in `pkgs/contracts/app/runs.mbt`, because the server orders the runs of one project and Home merges the runs of several projects. The CLI and the UI thus show the same result, and the tests of the rules run on all four targets.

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
    S->>Git: symbolic-ref --short refs/remotes/origin/HEAD, rev-parse base
    S->>Git: reflog -1 --date=unix --format=%gd base
    S->>Git: for-each-ref --no-merged=base refs/heads refs/remotes/origin
    S->>Git: ls-tree -d --name-only base openspec/changes/
    S->>GH: pr list open, pr list merged (when the cache is old)
  end
  par Phase 2, 8 at a time
    S->>Git: merge-base base-sha tip-sha
    S->>Git: log --no-merges --no-renames --numstat base-sha..tip-sha
    S->>Git: ls-tree --name-only tip-sha -- openspec/changes/<c>/tasks.md ...
    S->>Git: show tip-sha:openspec/changes/<c>/tasks.md (listed files only)
    S->>Git: ls-tree --name-only base-sha -- openspec/changes/<c>/tasks.md (change with no branch)
    S->>Git: show base-sha:openspec/changes/<c>/tasks.md (change with no branch, listed file only)
    S->>Git: log -1 --format=%ct base-sha -- openspec/changes/<c>/ (change with no branch)
  end
  S-->>UI: ProjectRuns
```

Phase 1 finds the base (RUN-4), the candidate branches and the change folders of the base. The path of `git ls-tree` ends with `/`: without it, Git lists only the folder `openspec/changes` and no change in it. `git for-each-ref --no-merged=<base>` drops each branch with no new commit in one call, so the server does not read the 30 stale branches of a large repository one by one. Phase 2 reads each candidate: its merge base, its log with the added lines of each file, and the `tasks.md` of each change that it names. It also reads, for each change of the base with no branch, its `tasks.md` and the time of its last commit.

Each command of phase 2 gets object IDs from phase 1, not branch names, so a branch name that starts with `-` cannot become an option. Each `git` call gets the fixed settings of the draft check (`check.mbtx`, `log_args`): `-c core.quotePath=true -c log.showSignature=false --no-color --no-ext-diff --no-textconv`, and `--` before each path. A setting of the user, such as `log.showSignature=true`, thus cannot change the output that the rules parse.

The pure core makes the plan of each phase as a list of independent `@core.Inquiry` values. The handler runs the list with an async task group of at most 8 at a time. The core then folds the answers into the reply. This keeps the I/O in the shell and makes the plan testable with a fake machine.

Alternatives: one sequential `Inquiry` (4.5 s, measured), or one `git log` for all branches together (it cannot tell which branch a commit belongs to when branches share commits).

Expected states are not failures. `git merge-base` exits with 1 when a branch has no common commit with the base (this repository has 7 such orphan branches): the server drops the branch. A change can have no `tasks.md` at a commit (30 pairs of a branch and a change on this repository). Before it reads a `tasks.md`, the server lists the `tasks.md` files that exist at that commit with `git ls-tree --name-only <sha> -- <tasks paths>`. This call exits with 0 and lists only the paths that exist. A change whose `tasks.md` is not listed has 0 of 0 tasks, and the server does not call `git show` for it. `git show` reads only the listed files, so each non-zero exit of `git show` is a failure. The rules decide only by the exit code and by the listed paths. They never read the error text of a tool; the error text goes only into the reason of an unavailable reply.

Failure: when a call of phase 1 fails, the reply is unavailable with the reason. When another call of phase 2 fails, the reply is also unavailable, so a run never shows a wrong size. A timeout is a failure. The timeout of each call stays at the default of 5 s.

### RUN-3. `gh` with a cache of 60 s

The server adds `gh` to the allowed tools, but `RealMachine::run` accepts `gh` only when its first two arguments are `pr list` or `auth status` (ACC-1). Each other use of `gh` is refused as a tool outside the list. It runs two calls in the project folder:

```text
gh pr list --state open --limit 100 --json number,title,headRefName,isDraft,isCrossRepository,url
gh pr list --state merged --search sort:updated-desc --limit 100 --json number,title,headRefName,isCrossRepository,mergedAt,url
```

A pull request attaches to a branch run only when `isCrossRepository` is false and its `headRefName` is the branch name. A pull request from a fork with the same branch name thus does not attach to a local branch. The reply also lists every open pull request of the project, with or without a run, so Home counts a pull request whose branch the repository has not fetched. The pure rules keep only the merges whose `mergedAt` is in the 24 hours before the request, and the parked runs use the same list (RUN-6).

The `App` keeps the result of each project for 60 s, as it keeps `observed_workspaces`. It keeps a failure for 60 s too, so a machine with no `gh` does not start a process for each refresh. The reply gives the pull request state as `Known` or `Unknown(reason)`: not installed, no login (exit code 4 of `gh`), or failed.

The server does not set a token and does not read one. `gh` uses its own login. Today `RealMachine::run` passes no standard input, no environment and no console setting to `@process.collect_output`, so a child process gets the terminal of `mission-control serve`. `@process.collect_output` accepts `stdin`, `extra_env` and `no_console_window`. `RealMachine::run` sets them for each tool: an empty standard input, `GH_PROMPT_DISABLED=1` and `GIT_TERMINAL_PROMPT=0`, and no console window on Windows, as each other process call of the server already does. A tool thus cannot wait for input, and a refresh each 30 s opens no window on Windows.

Alternatives: the GitHub API in this change (GH-1 gives the reason to wait), or no pull requests (Home then cannot show reviews or merges).

### GH-1. One port for GitHub, with `gh` as its first adapter

Each read from GitHub goes through one port in the server core, the trait `GitHubSource`. It has three operations: the open pull requests of a repository, the pull requests that merged after a time, and the login of the active account. The rules of RUN-3 and ACC-1 (fork filter, 24-hour filter, default profile) work on the values of the port, not on the output of a tool. The cache of 60 s and the `Unknown` state belong to the port, so each adapter gets them.

This change has one adapter, `GhCliSource`, which runs `gh pr list` and `gh auth status` and parses their JSON. It needs no token store, because `gh` keeps its own login.

`gh` is a stepping stone. A person without `gh` must also get the pull requests, so a later change adds `GitHubApiSource`, which calls the REST or GraphQL API over HTTPS. `moonbitlang/async` has `http` and `tls` packages for the native server. That adapter needs a token, and a token store is a new security boundary: where the token is kept (the key store of the operating system), how the person gives it (a device flow or a personal access token), its scopes, GitHub Enterprise hosts, and the rate limit. It needs its own change and its own adversarial review. Issue #126 tracks it.

The server selects one adapter for each host: the API adapter when it has a token for the host, otherwise `gh` when `gh` has a login, otherwise none and the state `Unknown`. The reply names the adapter that it used, so Home can say where the data comes from.

Alternative: write the API adapter in this change. It doubles the security work of the change, and the first need of the owner, a place that shows the runs, does not wait for it.

### RUN-4. The base and no fetch

The base is the target of `refs/remotes/origin/HEAD`, or `origin/main`, or `main`. The reply gives the time of the last update of the base from `git reflog -1 --date=unix --format=%gd <base>`, which prints `origin/main@{1796839893}`. The format `%ct` is wrong here: it gives the time of the commit, not of the update. When the base has no reflog, the reply gives the committer time of its tip and says so.

`git symbolic-ref origin/HEAD` fails with "not a symbolic ref". The server uses the full name: `git symbolic-ref --short refs/remotes/origin/HEAD`.

The server does not run `git fetch`. Decision 0025 said that the server fetches on a timer. This design changes that: a fetch writes references and takes the locks of the repository, so it can make a `git fetch` or `git pull` of the user or of an agent fail at the same time. The server is read-only (spec "Read-only derivation"). Home shows the age of the base, so the owner sees when the data is old. The product bundle records this change of decision 0025.

### RUN-5. Contract of `list_runs`

```text
list_runs : Command[ProjectId, ProjectRuns]

ProjectRuns  = Available(RunsReport) | Unavailable(String)
RunsReport   = { base, base_updated_at, base_time_source : Reflog | TipCommit,
                 pull_requests : PullRequestState, open_pull_requests : Array[PullRequest],
                 runs : Array[Run], parked : Array[ParkedRun], recent_merges : Array[Merge] }
ParkedRun    = { subject : Branch(LineName) | BaseChange(ChangeName),
                 last_commit_at, reason : ParkedReason }   (RUN-6)
ParkedReason = Merged(PullRequestNumber) | Idle
PullRequest  = { number, title, draft, url, head_branch }
PullRequestState = Known(GitHubAdapter) | Unknown(String)
GitHubAdapter = GhCli          (an API adapter comes with #126)
Run          = { name, kind : RunKind, branch : String?, changes : Array[ChangeTasks],
                 size : RunSize?, last_commit_at, pull_request : PullRequest?,
                 health : RunHealth }
RunSize      = { commits, requirement_lines, delivery_lines,
                 commits_after_delivery, requirement_lines_after_delivery }
```

The reply types and the order of runs (`Run::compare`) are in `pkgs/contracts/app/runs.mbt` with JSON codecs and round-trip laws. The server gives the runs of a project in that order. Home merges the runs of several projects with the same function. Time values use `@app.UnixMillis`.

The name of a run is the change name for a `Change` run, the part after `campaign/` for a campaign, and the branch name otherwise.

### RUN-6. Parked runs, decided before the reads of a branch

On this repository Home showed about 60 runs. Measured on 2026-12-09: `git for-each-ref --no-merged=origin/main` gives 65 branch names, and 24 of them are the head branch of a merged pull request of the same repository. GitHub merged those pull requests with a squash, so their commits are not in the base and Git still counts them. `gh pr list --state merged --limit 400` gives 102 merged pull requests, and the 100 newest name all 24 branches. The owner wants this noise in one closed folder, as the folder groups of the sidebar of the Orca app.

A run is parked when one of two rules applies, and `Merged` wins when both apply:

- `Merged(n)`: the pull request state is `Known`, the branch is the head of the merged pull request `n` of the same repository (`isCrossRepository` is false), and the branch has no open pull request. When more than one merged pull request has the branch as its head, `n` is the newest.
- `Idle`: for a branch, its last commit is older than 3 days (`idle_after_millis`). A branch always has a commit after the base, so this is the rule `Idle` of the health of a branch with no other fact. For a change on the base with no branch, its health is `Idle`.

The server decides this before phase 2 of RUN-2, from cheap facts only: the merged pull requests from the `gh` cache and the committer time of the tip that `git for-each-ref` already gives. For a parked branch, phase 2 runs only `git merge-base`, so an orphan branch stays out of the reply. It does not run `git log --numstat`, `git ls-tree` or `git show`. Phase 2 therefore waits for the pull requests: the cache answers at once, and a cold read of `gh` takes 0.55 to 1.1 s. A branch that is older than 3 days is thus parked as `Idle` also when its numbers would make it `Off plan`. The server does not read those numbers. A change on the base is read as today, because its reads are few, and it moves to the parked runs when its health is `Idle`.

The contract keeps a parked run apart from a run. `RunsReport` gets `parked : Array[ParkedRun]` beside `runs`, and `runs` keeps only the active runs with all their numbers. A `ParkedRun` has no kind, size or tasks, because the server did not read them. `ParkedRun::compare` orders the parked runs by the time of the last commit, newest first, then by name. The report refuses the reason `Merged` when the pull request state is `Unknown`, so with no `gh` only `Idle` applies.

One `gh pr list --state merged --search sort:updated-desc --limit 100 --json number,title,headRefName,isCrossRepository,mergedAt,url` call replaces the call with `--search "merged:>=<date>"`, and the 24-hour filter of the recent merges uses the same list. The server thus runs two `gh` calls for each project, as before, and the cache of 60 s is the same. Without a sort, `gh pr list` sorts by the time of creation, and a pull request that merged today but was opened before the 100 newest merged pull requests would not be in the recent merges. A merge updates a pull request, so `sort:updated-desc` keeps each merge of the last 24 hours in the list. `gh` ignores `sort:merged-desc`. The allow-list of `RealMachine::run` does not change: it already accepts `gh pr list` with each option, and it still refuses `--show-token`.

The UI shows the parked runs of each project in one folder row `Parked (N)` at the end of the table `Work in flight` and of the list column of Delivery. The folder is a disclosure button with `aria-expanded`, closed by default, and renders its rows only when it is open. The browser keeps the choice under `mission-control-parked-folder`, as it keeps the choice of the primary sidebar. The four numbers of Today count only the active runs; `Open pull requests` still counts each open pull request.

`run list` prints the active runs as today and then the parked runs, with the new column `PARKED`. In JSONL, the parked runs are a second record type, `delivery.parked_run`, with its own schema. The record `delivery.run` does not change, so a reader of version 0.1 needs no change, and a parked run has no field of `delivery.run` that it could fill.

Measured on 2026-12-09 with the wall time of `mission-control run list` on this repository (a running server, three calls each, a separate instance): before this decision, 0.47 to 0.49 s with a warm `gh` cache and 1.35 to 1.52 s with a cold one; after it, 0.30 s warm and 1.47 to 1.50 s cold. The reply has 32 active runs and 29 parked runs (24 `Merged`, 5 `Idle`). The cold time does not improve, because phase 2 now waits for `gh`; the warm time, which is each refresh of Home in the 60 s of the cache, falls by about a third.

Alternatives: a field `placement` in `Run` (the parked runs still need all their reads, which is the cost that the owner wants to avoid), a filter in the UI (Home, Delivery and the CLI would each need the rule), or a field `parked` in `delivery.run` (each parked record would need empty values for the required fields of a run).

### UI-1. The strip sits on top of the perspectives

In the morning journey, the owner sees Home, then selects Delivery. The UI keeps `Perspective` and adds `StripItem` (`Home`, `Products`, `Intent`, `Delivery`, `Knowledge`, `Agents`, `Process`) to `apps/web/state`. `Model` gets a field `strip`. The new action `SelectStripItem` selects a strip item. Like each control, the strip sends it in `ActionChosen`.

Today, `SetPerspective` is not the only step that changes the perspective. Eight other steps set the field directly: `JumpToSymbol`, `JumpToSpec`, `JumpToKbDoc`, `SetKnowledgeView`, `LivePacketOpened` (the jump from the Plan inspector to Review), `LiveSpecOpened`, `OpenConceptInDictionary` and `OpenBacklinkInReview`. All nine steps change to call one helper, `Model::with_perspective`, which sets the perspective, the strip item of that perspective and the last view of Delivery. A test for each of the nine steps checks the strip.

The selection of a strip item does not depend on an open project. `SetPerspective` is enabled only when `has_perspectives()` is true, so with no open project the strip action sets `strip` alone, and the main area asks for a project (spec "Strip items open views", scenario "No open project"). With an open project, it calls the helper.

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

The rules of today for the primary sidebar (hide with Ctrl+B or Cmd+B, the width, the sheet on a small window) apply to each list column. Delivery with no open project shows the projects, so the user can open one. The persona views of Home are `Owner` and `Reviewer` until the product bundle names them (a guess, see "Open Questions"). `Settings` moves from the top bar to the bottom of the strip, above the account item (ACC-2). The status of the server stays in the status bar. The Agents drawer of today stays in the top bar. The strip item `Agents` shows a placeholder and does not open the drawer, so that a strip item always selects a view.

In Delivery, the list column needs the runs of the open project. The UI uses the same `list_runs` reply as Home and keeps it in the model for each project.

A run of the morning journey has the branch `feat/structure-provider-extensions`. When a peer workspace of the open project has that branch, the UI opens the workspace with the route of today. When no workspace has the branch, the UI marks the run and shows its numbers in the main area above the Build view.

### UI-3. Keys, route and history

The keys `1` to `7` select the strip items in their order (decision 0024). They replace the keys `1` to `4` in `state/shortcuts.mbt`, with the same guard: no key works while a text field or a dialog has the focus. The palette gets one action for each strip item, and the actions "Switch to Plan" and the others stay for the four perspectives.

The route gets the form `#/home` (`HomeRoute`). The other strip items have no route of their own in this change: a project route opens the strip item of the perspective in the model.

Today `Model::open_id()` reads the project from the route, so a route `#/home` would close the open project. The model therefore keeps the open project apart from the route: a field `open_place` holds the last `ProjectRoute` or `WorkspaceRoute`. `open_id()` and `active_workspace_id()` read `open_place`. `HomeRoute` changes only the strip, and a later selection of Delivery opens `open_place` again.

`NavTarget` gets the field `strip`. `apply_history` pushes a hash when the route or the strip changes, so Back from Delivery to Home writes `#/home`. `HashChanged` treats a change between `HomeRoute` and a project route as a change, also when the project is the same.

A step that opens the open place while the strip shows Home or a placeholder is also a change: the strip goes back to the item of the perspective, and the history gets an entry. The field `start_address` of the model records whether the page read the address that it opened with. Before that, the first entry of the history is a place that the user did not see, so the place of the start address replaces it. After it, each step that opens a place pushes an entry, so Back from a project that the user opened on the first page goes to Home.

In Delivery, the arrow keys move only between `Build` and `Review`. `Perspective::move_tab` gets the list of the tabs that the switch shows. The tab panel is labelled by the tab of the switch in Delivery, and by the strip item in the other items, so `aria-labelledby` never names a missing element.

### UI-4. Refresh while visible

The page opens on Home when the address has no project. An address with no route and no open project changes nothing, so the first page stays on Home.

When Home becomes visible, the UI sends one `list_runs` call for each project in the list. While Home stays visible, a timer subscription sends them again each 30 s. The subscription exists only while `model.strip` is `Home` and the page is not hidden, so a hidden tab costs nothing. Delivery asks for the runs of the open project when it opens, with no timer.

For this repository the server reads Git each 30 s while Home is visible: about 0.5 s of work for each refresh. A slow reply does not start a second call: the UI sends a new call for a project only when the last one has returned. A call that fails, for example on an older server with no `list_runs`, shows the project as unavailable with the reason.

The view keeps no clock. The age of a run and of the base is counted to the time of the reply. The page reads the offset of the local time one time, when it starts, and shows the time of the reply and the times of `Recent` in local time.

### UI-5. Icons and accessibility

New 24x24 SVG files in `apps/web/assets/svg/icons/` for Home, Products, Intent, Agents and Process. Delivery and Knowledge use the `Branch` and `BookOpen` icons of today. The strip is a `nav` with the label `Main`. Each item is a button with an accessible name, a tooltip with its name and key, and `aria-current="page"` when it is selected. A health has text next to its color, so color is not the only signal. Each pair of colors keeps the contrast of the theme laws.

### ACC-1. Profiles behind one abstraction

Mission Control has no user accounts. The strip still gets an account item, so that the layout of decision 0020 is complete and a later account model has a place. The item shows a profile from the identities that this computer already has.

The server core gets a trait `ProfileSource` with one method that returns an `@core.Inquiry` of an optional profile. Three implementations read the sources:

| Source | Read | Gives |
| --- | --- | --- |
| `GitHubProfileSource` | `gh auth status --active --hostname github.com --json hosts` | the `login` of the active account |
| `GitProfileSource` | `git config --global --get user.name` and `user.email` | the name and the email |
| `LocalProfileSource` | the environment variable `USER`, or `USERNAME` on Windows | the user name |

The JSON of `gh auth status` has the fields `active`, `gitProtocol`, `host`, `login`, `scopes`, `state` and `tokenSource`, and no token (measured with `gh` 2.106.1). The server parses only `login` and `state`, and it never passes `--show-token`. The machine accepts `gh auth status` and refuses each other `auth` command.

The handler of `list_profiles` runs the sources in parallel, in the order of the table, and marks the first profile as the default. The reply is cached for 5 minutes. A source that fails gives no profile, not an error, because the `Local` source always gives one.

The contract has `Profile = { id, display_name, detail : String?, source : GitHub | Git | Local }`. The `id` is the source and the identity, for example `github:octocat`, so the UI can keep a choice. A later account model adds a source or replaces the trait. The UI and the contract do not change.

Alternative: read the name from the comment actor of today (`git config user.email` in the workspace). It gives an email and no name, it depends on the open workspace, and it would tie the placeholder to the comments.

### ACC-2. Account item and menu

The account item is the last item of the strip. It shows the initials of the active profile in a circle. Its menu is a `@rui` popover with one radio item for each profile (name, source, email for Git), and the text "Accounts are not ready. A profile only changes this item." The UI keeps the `id` of the chosen profile in browser storage, as it keeps the choice of the primary sidebar. It asks for the profiles one time when the page connects.

The profile changes nothing else (spec "Profile has no effect on data"). The comment author stays the Git identity of the workspace. The follow-up issue #125 decides how an account changes data.

### CLI-1. The `run list` command

The command follows `workspace list`: the words in the contract (`Run(List)`, Proton ID `mission-control.run.list`), the parse in `apps/cli/request`, the call in `apps/cli/command`, the usage text, a `DeliveryRun` record with the key `delivery.run` in `apps/cli/output/record.mbt`, and the schema `apps/cli/schemas/delivery.run/0.1.json`. The key cannot be `run`: the JSONL contract reserves `run` for a later run ID of the command, and `Line::parse` drops a reserved key. The text form is a header and one row for each run, in the order of the reply. The last column is the pull request, or `unknown` when the state of the pull requests is `Unknown`. The `delivery.run` record writes the pull request as an object with `state`: `unknown` with the reason, `none`, or `open` with the number, title, draft state and URL. A reply with `Unknown` pull requests writes its reason to standard error and exits with 0.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A repository with hundreds of remote branches makes phase 2 slow. | `--no-merged` drops merged branches in one call. The reply time is measured in the acceptance tests on a repository with 60 branches, and the limit of 8 tools at a time keeps the load bounded. |
| Process start is slower on Windows, and CI does not measure it. | A step in `.github/workflows/smoke-tests.yml` runs `tests/runs-acceptance` on each system. The suite lists the runs of a repository with 60 branches with real `git` processes and prints the time (task 10.2). Only Linux has a limit of 2 s. On macOS and Windows, a slow result opens an issue, not a failure. |
| `gh` in the allowed tools could run a command that writes to GitHub or prints a token. | `RealMachine::run` accepts `gh` only with `pr list` or `auth status`. Unit tests check that `gh pr merge`, `gh api`, `gh auth token` and `gh auth status --show-token` are refused. |
| The email of the Git identity shows in the page. | The page is the local page of the person, behind the access token of the server. The email shows only in the open menu, not in the tooltip. |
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
