# Proposal

## Why

Mission Control finds problems in a workspace in many places, and shows each kind in a different view: rule findings in the `Scoring` tab of one document and in the `Rules` view, configuration problems in Settings, Prose Term Audit findings in the Data Dictionary, and workflow problems in the Plan perspective. A user who wants to know "what is wrong in this workspace now" must open each view. No view gives the number of errors of the workspace.

Example: a workspace has an OpenSpec requirement that is not in EARS form, a setting that changes a rule that no layer defines, and a workflow pack that the merge cannot use. Today the user finds the first problem only after they open that document, the second only in the `Rules` view, and the third only in the Plan perspective.

The owner asked for a problems view as a collapsible bottom panel, similar to Diagnostics and to the Problems panel of editors such as VS Code.

## What Changes

- The server gets the command `list_workspace_problems`. It returns one list of the problems of a workspace, built from the checks that the server already runs. Each problem has a severity, the check that reported it, the resource that it is about, an optional line, and a message.
- The contracts get one wire type for a problem, for the request and for the reply. The union types use the wrapper form of `contracts/commands`.
- The bottom drawer of the web UI gets a `Problems` tab, before the tabs `Events` and `Activity`. The tab shows the problems in groups, one group for each resource, with filters for the severity and for text, and with a control to collapse each group.
- The status bar gets a `Problems` control with the number of errors and the number of warnings of the open workspace. The control opens the drawer on the `Problems` tab.
- A user can open the resource of a problem at its line, and can go to the next or the previous problem with the keyboard.
- The command palette gets actions to show and hide the `Problems` tab, to go to the next and the previous problem, and to refresh the list.
- The browser keeps the state of the bottom drawer (open or closed, the selected tab, the height) for the next page.
- The first slice has these sources: rule findings (which include the EARS and OpenSpec rules), rule plan problems, configuration and source problems, Prose Term Audit findings, and workflow problems.

## Out of scope

- A second bottom panel. The `Problems` tab uses the drawer that Diagnostics has.
- A push event for new problems. The server has no component that watches the files of a workspace. See design SRV-2.
- Problems of these sources, which come in a later change: resource view problems, product findings, intent adapter diagnostics, and the text problems of the knowledge base, the comments and the Data Dictionary. See design SRC-2.
- Comment threads. An open thread is a conversation, not a problem.
- A fix for a problem from the list (a quick fix), and a command to send a problem to an agent.
- A CLI command for the list. `mission-control kb validate` and `mission-control dictionary audit` stay as they are.
- A change to the rules, the scores or the gates. This change reads their results.

## Capabilities

### New Capabilities

- `app/problems`: the list of the problems of a workspace, from the server command to the `Problems` tab, its filters, its navigation and its status-bar control.

### Modified Capabilities

- `app/analysis-workers`: the requirement `Hub and worker analysis boundary` names `list_workspace_problems` as the ninth analysis command.
- `app/command-palette`: new requirement for the problems actions in the palette. The requirement `Diagnostics toggle in the palette` changes: the entry is `Open Diagnostics` also while the drawer shows the `Problems` tab.
- `app/diagnostics`: new requirements for the state of the bottom drawer that the browser keeps, for the `Diagnostics` control of the status bar when the drawer shows the `Problems` tab, and for the diagnostics calls, which the UI makes only for the diagnostics tabs.
- `contracts/commands`: new requirements for the command `list_workspace_problems` and for the problem values on the wire.

## Tracking

Campaign `delivery-visibility`, tracking issue https://github.com/moonrockz/mission-control/issues/141. Beads tracks the implementation tasks. Make the issue of the change with `bd` when the work starts, and link it here.

This change starts after the changes `add-workflow-contracts` and `add-project-domain-language` are on the integration branch. Design SRC-3 tells how their problems join the list.

## Impact

- Published modules: `moonrockz/mission-control-contracts` (new wire types and one command), `moonrockz/mission-control-server` (the projection and the command), `moonrockz/mission-control-web` (state, views, status bar, palette).
- Server: `pkgs/server/core` gets the pure projection. `pkgs/server` gets the command behind the `AnalysisExecutor` boundary. The worker protocol gets one more call. The cached evaluation of a workspace also reads the Markdown files outside the bundles, and its digest gets these files and the problems of the configuration (design SRV-1).
- Web UI: `apps/web/state`, `apps/web/chrome`, `apps/web/browser`, `apps/web/assets` (one icon), `apps/web/theme` (styles of the tab), and the generated `pkgs/server/ui/bundle.mbt`.
- Tests: `tests/server-laws`, `tests/web-laws`, `tests/launch-acceptance`, the browser checks of `tests/launch-browser`, and the check `checks/baseline/analysis-boundary`.
- Documentation: `docs/guides/web-ui.md`, one new screenshot in `site/assets/screenshots/`, and a new capture of each screenshot there that shows the status bar. The command lists of `pkgs/server/README.md` and `docs/guides/product-layout.md` get the new command.
- No change to a file format on disk. The wire change adds one command and its types, and changes no existing reply.
