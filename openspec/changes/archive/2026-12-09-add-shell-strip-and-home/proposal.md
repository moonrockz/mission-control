# Proposal

## Why

An agent was off its plan for two hours, and the owner had no place in Mission Control that showed it. The data was there: the Git branches, the ticks in `openspec/changes/*/tasks.md`, the pull requests and the delivery-convergence check. No screen put it together.

This change gives the owner that place. The UI gets a left strip of icons, and Home opens on a Today view that shows the action items of the person and the health of each run in flight. The spike of issue #115 showed that the strip can sit on top of the perspectives of today, and that the server can derive the runs of one repository in about 0.5 s when it reads its sources in parallel.

## What Changes

- **A left strip of icons** in place of the perspective switch of the top bar. The items are Home, Products, Intent, Delivery, a divider, Knowledge, Agents and Process. Settings is at the bottom and moves there from the top bar. Intent opens the `Plan` perspective, Delivery opens `Build`, and Knowledge opens `Knowledge`.
- **Review is a view of Delivery.** Delivery shows a switch between `Build` and `Review`. Review has no strip item.
- **The keys `1` to `7`** select the strip items in their order from the top. **BREAKING** for a person who uses the keys of today: `2`, `3` and `4` no longer select `Build`, `Review` and `Knowledge`.
- **An account item** at the bottom of the strip, as a placeholder. It shows a profile from the identities of this computer: the GitHub login of `gh`, the Git identity and the user of the operating system. A new app command `list_profiles` gives them through one abstraction, so a later account model can replace the sources. The person selects the active profile in a menu.
- **The primary sidebar becomes the list column of the selected strip item.** Home lists its views. Delivery lists the runs. Intent and Knowledge keep the project list of today. Products, Agents and Process show a placeholder.
- **Back and Forward and the URL know the strip.** A step to Home is a step in the history, and `#/home` opens Home.
- **Home opens on Today:** four numbers (Action items, Runs in flight, Off plan, Open pull requests), the table "Work in flight", the panel "Action items" and the panel "Recent".
- **The server derives the runs** of a project from Git, from `openspec/changes/` and from `gh`. It reads the sources in parallel, keeps the `gh` result for 60 s, and calculates the convergence numbers itself from `git log --numstat`. A run is an OpenSpec change, a campaign, a spike or a branch in no flow.
- **Parked runs.** A branch whose pull request merged, or a run with no commit for 3 days, is parked. The server decides it before it reads the commits of the branch, and the reply gives the parked runs apart from the runs. Home and Delivery show them in one closed folder `Parked (N)`, and `run list` prints them after the runs.
- **A new app command `list_runs`** gives the runs of one project. The UI and the CLI use it.
- **A new CLI command `mission-control run list [<project>]`** prints the runs, in text or in JSONL with a new `delivery.run` record. The name `run` is a reserved key of the JSONL lines.

## Out of scope

- Declared runs, products, components and charters. The runs are derived only. Projects 2 and 3 of the product plan bring the declared forms.
- A `git fetch` by the server. The server reads the references that are in the repository. Home shows the time of the last update of the base reference. This changes decision 0025, which said that the server fetches on a timer. See design.md, RUN-4.
- The verdicts of the delivery manager. They are not recorded yet, so Home cannot show them.
- A decision item in "Action items". The open questions of a product bundle are not read yet.
- The other views of Home for each persona. The list column shows them as items without a view.
- The Products, Agents and Process views. Their strip items open a placeholder. The Agents drawer of today stays in the top bar.
- A change of the draft check `checks/drafts/delivery-convergence/check.mbtx`. It keeps its own copy of the counting rules until it can import the published package of the server. The runs count lines under `openspec/changes/archive/` as delivery lines, and the check does not yet. The follow-up that makes the check import the package removes this difference.
- A change of the dock slots other than the primary sidebar.
- An adapter for the GitHub API. This change reads GitHub through one port, and `gh` is its only adapter. Follow-up issue #126 adds the API adapter and its token store, so a person without `gh` gets the pull requests.
- A real account model: sign-in, accounts for a team, and a profile that changes data, such as the author of a comment. Follow-up issue #125.
- The status of the server in the strip. It stays in the status bar of today.

## Capabilities

### New Capabilities
- `app/runs`: How the server derives the runs of a project from Git, OpenSpec changes and pull requests, and how it gives their size, their idle time and their health.
- `app/home`: The Home item of the strip and its Today view.
- `cli/run`: The `mission-control run` command.
- `app/account`: The placeholder account item and its profiles from Git, GitHub and the operating system.

### Modified Capabilities
- `app/workspace-shell`: "Non-overlapping top-bar workspace switcher" no longer names `Settings` in the top bar. "Activity perspectives" changes to the left strip, the Delivery switch and the keys `1` to `7`. "Back and Forward navigation history" includes the strip. "Four-slot workbench dock layout" names the primary sidebar as the list column of the strip item.
- `app/ui`: "Primary sidebar" becomes the list column of the selected strip item.
- `contracts/commands`: new requirements "Runs command", "Profiles command", "Order of runs" and "Order of parked runs", and the `run` noun in "Command tree".
- `cli/jsonl-output`: new requirements "Delivery run record type" for the `delivery.run` record and "Delivery parked run record type" for the `delivery.parked_run` record.

## Tracking

- Project issue: #114, part of #113.
- Spike and its findings: #115.
- Product decisions 0020, 0021, 0023, 0024 and 0025 in `kb/mission-control/decisions/` on the branch `docs/product-knowledge-bundle`.
- Delivery flow: the standard flow. One change, one branch (`feat/shell-home`) and one pull request.

## Impact

Published modules:

- `moonrockz/mission-control-contracts`: the commands `list_runs` and `list_profiles`, the reply types of a run and of a profile, the order of runs, and the `run` words of the CLI contract.
- `moonrockz/mission-control-server`: a new pure package for the run rules, the handler of `list_runs`, the parallel reads, the `gh` cache, `gh pr list` and `gh auth status` as the only allowed uses of `gh`, the profile sources behind one trait, the port `GitHubSource` with its adapter for `gh`, and fixed settings for each tool process (no terminal input, no console window, no prompt).
- `moonrockz/mission-control-cli`: the `run list` command, its usage text, the `delivery.run` and `delivery.parked_run` records and their JSON schemas.
- `moonrockz/mission-control-web`: the account item and its menu, the strip, the list column, Home, the Delivery switch, the keys, the route and the history. New icons in `apps/web/assets/svg/icons/`. The bundle `pkgs/server/ui/bundle.mbt` is made again.

Other effects:

- The server runs `gh` for the first time. Where `gh` is missing or has no login, the runs still come from Git, and the pull request fields show that they are unknown.
- The browser tests of the web UI that press `1` to `4`, or that find the perspective tabs, change.
