# app/problems Specification

## Purpose

Give a user one list of the problems of the open workspace, with the number of errors and warnings always in view, so that the user does not open each view to find what is wrong.

Running example: the workspace `main` has three problems. The requirement on line 14 of `openspec/changes/add-status/specs/status/spec.md` is not in EARS form (rule `openspec-requirement-not-ears`, a warning). The file `mission-control.toml` changes the severity of the rule `link-brokn`, which no layer defines (a rule plan problem, an error). The document `openspec/changes/add-status/proposal.md` uses the non-preferred label `workflow state` (a Prose Term Audit finding, a warning). The status bar shows 1 error and 2 warnings, and the `Problems` tab shows three groups.

A matching problem is a problem that the severity toggles and the text filter of the `Problems` tab do not hide. A problem in a collapsed group is a matching problem.

## Requirements

### Requirement: Workspace problem list
WHEN an authenticated view invokes `list_workspace_problems` for a workspace, the server SHALL return the problems of that workspace from its rule findings, rule plan problems, configuration and source problems, Prose Term Audit findings and workflow problems. Each problem SHALL have a severity, a source, a subject and a message, and SHALL have a line when its check gave one.

#### Scenario: Three kinds of problem in one reply
- **WHEN** the workspace `main` has a requirement that is not in EARS form on line 14 of `openspec/changes/add-status/specs/status/spec.md`, a setting in `mission-control.toml` that changes the severity of the rule `link-brokn`, which no layer defines, and the non-preferred label `workflow state` in `openspec/changes/add-status/proposal.md`, and a view invokes `list_workspace_problems`
- **THEN** the reply has three problems: a `Warning` of the rule `openspec-requirement-not-ears` for that document on line 14, an `Error` of the rule plan for the configuration file `mission-control.toml`, and a `Warning` of the Prose Term Audit for `openspec/changes/add-status/proposal.md` with no line

#### Scenario: Workspace with no problem
- **WHEN** no check of the workspace reports a problem, and a view invokes `list_workspace_problems`
- **THEN** the reply has no problem, and the numbers of errors, warnings and infos are 0

#### Scenario: Request without a session
- **WHEN** a client calls `list_workspace_problems` without a valid session cookie and view key
- **THEN** the server refuses the request with status 403

### Requirement: Equal reports that are about no document
WHEN two or more checks of a workspace report problems that have the same severity, source, subject, line and message, and the subject is not a document, the server SHALL return one problem for them. The server SHALL return one problem for each rule finding whose subject is a document.

#### Scenario: Rule pack that two bundles use
- **WHEN** the rule pack `rules/bad.yaml` of the policy root is not valid, and the validation of the bundle `openspec` and of the bundle `design` each report the same finding for that pack
- **THEN** the reply has one problem for `rules/bad.yaml`

#### Scenario: Two equal findings in one document
- **WHEN** a rule reports the same message two times for `docs/guides/flow.md`, each time with no line
- **THEN** the reply has two problems of that rule for `docs/guides/flow.md`

### Requirement: Rule findings of each document
The server SHALL return a problem for each rule finding of each document of each bundle of the workspace, and of each Markdown file outside the bundles when the workspace has at least one OKF bundle. The server SHALL include the findings of a document that is in no live change. IF the workspace has no document, THEN the server SHALL return the findings of the policy root that are about no document. The server SHALL give each of these problems the severity that the rule plan gives the rule.

#### Scenario: Document outside the live changes
- **WHEN** the current specification `openspec/specs/status/spec.md` is in no live change and has one finding of `openspec-requirement-no-scenario` on line 9
- **THEN** the reply has a problem of that rule for that document on line 9

#### Scenario: Workspace with no document
- **WHEN** the workspace has no bundle and no Markdown file, and the rule pack `rules/bad.yaml` of the policy root is not valid
- **THEN** the reply has a problem of `rule-pack-invalid` for `rules/bad.yaml`

#### Scenario: Rule with more than 50 findings
- **WHEN** `openspec-requirement-not-ears` reports 120 findings in the workspace
- **THEN** the reply has 120 problems of that rule

#### Scenario: Severity that a layer changed
- **WHEN** the policy root changes the severity of `openspec-requirement-not-ears` from `Warning` to `Error` in the running example
- **THEN** the problem of `openspec-requirement-not-ears` on line 14 has the severity `Error`

### Requirement: Markdown files outside the bundles
WHEN a workspace has at least one OKF bundle and a Markdown file of the workspace outside skipped tooling and build directories is in no bundle, the server SHALL return one problem for each rule finding of that file, also when the validation of more than one bundle reports the same finding. WHEN a workspace has no OKF bundle, the server SHALL NOT report `stray-markdown` findings for Markdown files outside bundles.

#### Scenario: Markdown file outside the bundles
- **WHEN** the workspace has an OKF bundle and the file `README.md` is in no bundle
- **THEN** the reply has one problem of `stray-markdown` for `README.md` with no line

#### Scenario: Broken link in a file outside the bundles
- **WHEN** the file `README.md` is in no bundle and has a broken link on line 12, and the workspace has the bundles `openspec` and `kb`
- **THEN** the reply has one problem for `README.md`, of the rule `stray-markdown`, and no problem of `link-broken` for it, because no rule reads the text of a file that is in no bundle

#### Scenario: Non-OKF workspace with openspec and root Markdown
- **WHEN** the workspace has `openspec/` and `README.md` and has no OKF bundle
- **THEN** the reply has no `stray-markdown` problem for `README.md`

#### Scenario: Hidden agent, tooling, and build directories are skipped
- **WHEN** a workspace contains Markdown files under `.agents/`, `.claude/`, `.codex/`, `.cursor/`, `.gemini/`, `.grok/`, `.opencode/`, `.github/`, `.beads/`, `.bsp/`, `.bloop/`, or `.metals/`
- **THEN** workspace Markdown scans skip those directories and report no `stray-markdown` problem for files inside them

### Requirement: One problem for a fault that two checks report
WHEN the Prose Term Audit reports a term of a document, the server SHALL return one problem with the source `TermAudit` for that finding, and SHALL return no problem of the rules `dictionary-deprecated-synonym` and `dictionary-synonym-normalization`, which report the same terms. WHEN a setting names a rule that no layer defines, the server SHALL return one rule plan problem for that setting, and SHALL return no problem of the rule `validation-config-unknown-rule` for that rule name.

#### Scenario: Deprecated term
- **WHEN** the dictionary has the deprecated label `workflow state` with the preferred label `workflow status`, and `openspec/changes/add-status/proposal.md` uses `workflow state`
- **THEN** the reply has one problem for that term: a `Warning` with the source `TermAudit` and the message ``Use `workflow status` in place of `workflow state`.``

#### Scenario: Setting that names no rule
- **WHEN** `mission-control.toml` changes the severity of the rule `link-brokn`, which no layer defines, and the workspace has the bundles `openspec` and `docs`
- **THEN** the reply has one problem for `mission-control.toml`: an `Error` with the source `RulePlan`

### Requirement: Severity of problems that are not rule findings
The server SHALL give a rule plan problem the severity `Error` and a Prose Term Audit finding the severity `Warning`. The server SHALL give a configuration or source problem the severity `Error`, except for a discovery limit and a discovery scope that it cannot read, which SHALL have the severity `Warning`. The server SHALL give a workflow problem the severity `Error` when the server does not use the selected workflow or one of its packs, and `Warning` in each other case.

#### Scenario: Discovery limit
- **WHEN** a discovery strategy stops at its limit in a container
- **THEN** the reply has a `Warning` with the source `Configuration`

#### Scenario: Workflow that the server does not use
- **WHEN** the workspace selects a workflow whose pack chain has a cycle, so that the merge reports `NotUsable`, and a layer asks for a change that the merge reports as `OverrideRefused`
- **THEN** the reply has an `Error` with the workflow code `NotUsable` and a `Warning` with the workflow code `OverrideRefused`

### Requirement: Scan limit of a folder
IF the server stops the scan of the Markdown files of a bundle, or of the Markdown files outside the bundles, at its file limit, THEN the server SHALL return a `Warning` with the source `Configuration` that names the folder and the limit.

#### Scenario: Bundle with more files than the limit
- **WHEN** the bundle `docs` has more Markdown files than the file limit of a scan
- **THEN** the reply has a `Warning` with the source `Configuration` and the subject `docs`, and its message has the limit

### Requirement: Subject of a configuration problem
The server SHALL give the subject of a problem of a configuration file in the workspace as the path of that file from the workspace root, with `/` between its parts. The server SHALL give a problem of a configuration file of the user the subject `User configuration`, and a problem of a configuration file of the system the subject `System configuration`. The server SHALL put no path of the host in the subject of a problem.

#### Scenario: Workspace on Linux
- **WHEN** the workspace root is `/code/payments`, and the mount `Bad Name` of `/code/payments/mission-control.toml` has a name that is not valid
- **THEN** the subject of the problem is the configuration file `mission-control.toml`

#### Scenario: Workspace on Windows
- **WHEN** the workspace root is `C:\code\payments`, and the mount `Bad Name` of `C:\code\payments\.mission-control\mission-control.toml` has a name that is not valid
- **THEN** the subject of the problem is the configuration file `.mission-control/mission-control.toml`

#### Scenario: Configuration file of the user
- **WHEN** the file `/home/ada/.config/mission-control/mission-control.toml` of the user is not valid TOML
- **THEN** the subject of the problem is `User configuration`, and no field of the subject has the text `/home/ada`

### Requirement: Workspace configuration file outside the workspace root
IF a configuration file of the workspace layer is not below the workspace root, THEN the server SHALL give its problem the subject `Workspace configuration`.

#### Scenario: Configuration file above the workspace root
- **WHEN** the workspace root is `/code/payments/services/api`, and the server reads the workspace layer from `/code/payments/mission-control.toml`, which has a mount with a name that is not valid
- **THEN** the subject of the problem is `Workspace configuration`

### Requirement: Paths in the message of a configuration problem
WHEN the reason of a configuration problem names its configuration file by a path of the host, the server SHALL give the name of that file in place of the path. WHEN the reason names a path below the workspace root, the server SHALL give that path from the workspace root.

#### Scenario: Parse error of the configuration file of the user
- **WHEN** the file `/home/ada/.config/mission-control/mission-control.toml` of the user is not valid TOML, and the reason of the parser names that path
- **THEN** the message of the problem has the text `mission-control.toml` and does not have the text `/home/ada`

### Requirement: One problem for a configuration file that does not load
IF the server cannot read or parse a configuration file, THEN the server SHALL return one problem with the source `Configuration` for that file, and SHALL return no rule plan problem for the same file.

#### Scenario: Configuration file that does not parse
- **WHEN** `mission-control.toml` of the workspace is not valid TOML
- **THEN** the reply has one problem for `mission-control.toml`: an `Error` with the source `Configuration`

### Requirement: Length of a problem message
IF the message of a check is longer than 4,096 bytes in UTF-8, THEN the server SHALL return the start of that message with the mark `…` at its end. The returned message SHALL NOT be longer than 4,096 bytes, and SHALL NOT have a part of a character. The server SHALL replace each control character of a message with a space before it measures the message.

#### Scenario: Long message of a rule
- **WHEN** a rule reports a finding with a message of 20,000 bytes
- **THEN** the message of the problem is not longer than 4,096 bytes and ends with `…`

#### Scenario: Reply with 1,000 long messages
- **WHEN** the workspace has 1,000 problems, and the message of each check has 20,000 bytes
- **THEN** the JSON of the reply is smaller than the 16 MiB frame limit of the analysis workers

#### Scenario: Message with control characters
- **WHEN** a rule reports a finding whose message has a line feed, a tab, the character U+0001 and the character U+007F
- **THEN** the message of the problem has one space in place of each of these four characters

#### Scenario: Reply with 1,000 messages of control characters
- **WHEN** the workspace has 1,000 problems, and the message of each check has 20,000 characters U+0001
- **THEN** the JSON of the reply is smaller than the 16 MiB frame limit of the analysis workers

### Requirement: Order of problems in the reply
The server SHALL return the problems in one fixed order: by subject, then by line with a problem without a line first, then by severity from `Error` to `Info`, then by source, then by message. The server SHALL return equal replies for two calls that read the same files.

#### Scenario: Two findings in one document
- **WHEN** `proposal.md` of the change `add-status` has a `Warning` on line 3 and an `Error` on line 20
- **THEN** the reply has the problem of line 3 before the problem of line 20

#### Scenario: Same files, same reply
- **WHEN** a view invokes `list_workspace_problems` two times and no file changed between the calls
- **THEN** the two replies are equal

### Requirement: Limit and counts of the problem list
The reply SHALL give the numbers of errors, warnings and infos of all problems of the workspace. IF the workspace has more than 1,000 problems, THEN the server SHALL return 1,000 problems, SHALL omit no problem of a higher severity while the reply has a problem of a lower severity, and SHALL give the number of problems that it omitted.

#### Scenario: More problems than the limit
- **WHEN** the workspace has 40 errors, 900 warnings and 300 infos
- **THEN** the reply has the 40 errors, the 900 warnings and 60 infos, gives the numbers 40, 900 and 300, and gives 240 as the number of omitted problems

#### Scenario: Fewer problems than the limit
- **WHEN** the workspace has 12 problems
- **THEN** the reply has 12 problems and gives 0 as the number of omitted problems

### Requirement: Current files and unchanged files
The server SHALL build the reply of `list_workspace_problems` from the files of the workspace and the configuration files of the user and of the system at the time of the call. WHEN no file changed after the last evaluation of the rules of the workspace, the server SHALL answer the call without a new evaluation of the rules.

#### Scenario: Problem that a user corrected
- **WHEN** a user changes the requirement on line 14 to EARS form in a text editor, and a view then invokes `list_workspace_problems`
- **THEN** the reply has no problem of `openspec-requirement-not-ears` for that line

#### Scenario: Markdown file outside the bundles changes
- **WHEN** the workspace has an OKF bundle, a view invokes `list_workspace_problems`, a user then adds the file `NOTES.md` outside the bundles and changes no other file, and the view invokes the command again
- **THEN** the second reply has a problem of `stray-markdown` for `NOTES.md`

#### Scenario: Markdown file outside the bundles is removed
- **WHEN** the workspace has an OKF bundle and the reply has a problem of `stray-markdown` for `NOTES.md`, a user then removes that file, and a view invokes the command again
- **THEN** the reply has no problem for `NOTES.md`

#### Scenario: Only a configuration file changes
- **WHEN** a view invokes `list_workspace_problems`, a user then gives a mount of the configuration file of the user a name that is not valid and changes no other file, and the view invokes the command again
- **THEN** the second reply has a problem with the source `Configuration` and the subject `User configuration`

#### Scenario: Second call without a change
- **WHEN** a view invokes `list_workspace_problems` after `evaluate_workspace_sdlc` for the same workspace, and no file changed between the calls
- **THEN** the count of scorecard computations of the server stays the same

### Requirement: No list when the checks fail
IF the server cannot evaluate the checks of the workspace, THEN the server SHALL refuse `list_workspace_problems` with the reason, and SHALL NOT return a list without the problems of the failed checks.

#### Scenario: Scoring error
- **WHEN** the evaluation of the rules of the workspace fails with a scoring error
- **THEN** the server refuses the call with the text of the error, and returns no list

### Requirement: Problems tab in the bottom drawer
The UI SHALL provide a `Problems` tab in the bottom drawer, before the tabs `Events` and `Activity`. WHILE the tab is selected, the UI SHALL show the problems of the open workspace in groups, with one group for each subject. The UI SHALL show for each problem its severity, its message, its source, and its line when it has one. The drawer SHALL have the accessible name `Bottom panel`.

#### Scenario: Groups of the running example
- **WHEN** the reply for the open workspace has the three problems of the running example, and a user selects the `Problems` tab
- **THEN** the tab shows three groups with the headers `mission-control.toml`, `openspec/changes/add-status/proposal.md` and `openspec/changes/add-status/specs/status/spec.md`, and the third group has one row with the warning mark, the message of the finding, `openspec-requirement-not-ears` and `Ln 14`

#### Scenario: Diagnostics tabs stay
- **WHEN** a user selects `Events` after `Problems`
- **THEN** the drawer shows the event stream with its filters, and the tab `Problems` stays in the tab list

#### Scenario: Name of the drawer for assistive technology
- **WHEN** a screen reader reads the region of the open drawer
- **THEN** it reads `Bottom panel`

### Requirement: Order of groups and rows
The UI SHALL show a group whose matching problems have an error first, then a group with a warning and no error, then a group with only infos. The UI SHALL order groups of the same class by the text of the subject without regard to case, then with regard to case, then by the kind of the subject in the order of the reply. The UI SHALL order the rows of a group by line with a row without a line first, then by severity, then by source, then by message.

#### Scenario: Group with an error comes first
- **WHEN** `docs/a.md` has one warning and `docs/z.md` has one error
- **THEN** the group `docs/z.md` is before the group `docs/a.md`

#### Scenario: Filter changes the class of a group
- **WHEN** `docs/a.md` has one warning, `docs/z.md` has one error and one warning, and a user sets the toggle `Errors` to off
- **THEN** the group `docs/a.md` is before the group `docs/z.md`

#### Scenario: Two rows with the same line and severity
- **WHEN** a group has two warnings with no line, one of the rule `link-broken` and one of the rule `frontmatter-missing`
- **THEN** the row of `frontmatter-missing` is before the row of `link-broken`

### Requirement: Severity that does not use color only
The UI SHALL show the severity of each problem and of each count with an icon that has a different shape for `Error`, `Warning` and `Info`, and SHALL give each icon a text label for assistive technology.

#### Scenario: Row for a screen reader
- **WHEN** a screen reader reads the row of the warning on line 14
- **THEN** it reads the word `Warning`, the message, the source and the line

### Requirement: Filters of the Problems tab
The `Problems` tab SHALL provide the toggles `Errors`, `Warnings` and `Infos`, each with the number of problems of its severity, and one text filter. WHILE a toggle is off, the UI SHALL hide the problems of that severity. WHILE the text filter has text, the UI SHALL show only the problems whose message, source or subject contains that text, without regard to case. The UI SHALL hide a group that has no matching problem.

#### Scenario: Only errors
- **WHEN** a user sets the toggles `Warnings` and `Infos` to off in the running example
- **THEN** the tab shows one group, `mission-control.toml`, and the group `openspec/changes/add-status/proposal.md` is not in view

#### Scenario: Text of a rule
- **WHEN** a user types `EARS` in the text filter
- **THEN** the tab shows only the problem of `openspec-requirement-not-ears`

#### Scenario: Counts do not follow the text filter
- **WHEN** a user types `EARS` in the text filter in the running example
- **THEN** the toggle `Errors` shows 1 and the toggle `Warnings` shows 2

### Requirement: Collapse of groups
WHEN a user activates the header of a group, the UI SHALL collapse the group, or expand it when it is collapsed. The header SHALL show the subject and the number of matching problems of the group. WHEN a user activates `Collapse all`, the UI SHALL collapse each group.

#### Scenario: Collapse one group
- **WHEN** a user activates the header of the group `mission-control.toml`
- **THEN** the rows of that group are not in view, the header shows `1`, and the other groups stay expanded

### Requirement: Open the document of a problem
WHEN a user activates a problem whose subject is a document of a live change, a current specification or a Knowledge Base document, the UI SHALL open that document in its reader. WHEN that problem has a line, the UI SHALL select the `Source` mode of the reader and SHALL move the Source view to that line once the document text is rendered, including after asynchronous text loading. The UI SHALL keep the drawer open and the focus on the row.

#### Scenario: Finding of a live change
- **WHEN** a user in the Plan perspective activates the problem on line 14 of `openspec/changes/add-status/specs/status/spec.md`
- **THEN** Review shows that document of the change `add-status` in `Source` mode with line 14 in view, the drawer stays open, and the row keeps the focus

#### Scenario: Cold document text load preserves source line jump
- **WHEN** a user activates a document problem with line 42 before that document's text has been fetched from the server
- **THEN** once the document text arrives, the Source view highlights line 42 and scrolls line 42 into view

#### Scenario: Knowledge Base document without a line
- **WHEN** a user activates a problem with no line of the Knowledge Base document `docs/guides/flow.md` that is not a declared product
- **THEN** the Knowledge Base reader shows that document, and the reading mode does not change

#### Scenario: Prose Term Audit finding of a live change
- **WHEN** a user activates the Prose Term Audit problem of `openspec/changes/add-status/proposal.md`
- **THEN** Review shows the proposal of the change `add-status`, and the reading mode does not change

### Requirement: Open the view of a problem without a document
WHEN a user activates a rule plan or policy problem, the UI SHALL select its policy and available rule in Rules. WHEN a configuration scope resolves, the UI SHALL open its editor at the reported line if present. WHEN a user activates a workflow problem, the UI SHALL open Workflow in Processes and keep the selected problem in the open drawer. WHEN a document has no specific destination, the UI SHALL open workspace source. The UI SHALL show remaining problems as text without a control.

#### Scenario: Rule plan problem
- **WHEN** a user activates the rule plan problem of `mission-control.toml` in the running example
- **THEN** the Knowledge perspective shows the `Rules` view with the policy root entry selected

#### Scenario: Policy file problem with a rule source
- **WHEN** a user activates a `PolicyFile` problem whose source is `Rule("rule-pack-invalid")`
- **THEN** the Knowledge perspective shows the `Rules` view with that policy and rule selected

#### Scenario: Clicking a rule source pill on a document finding
- **WHEN** a user clicks the rule name pill on a document finding row in a live workspace
- **THEN** the click does not open the document, the Knowledge perspective shows the `Rules` view with that rule selected (switching to the owning bundle scope when the rule comes from a bundle layer), and the `Problems` tree keeps one tab stop

#### Scenario: Configuration problem
- **WHEN** the list has a problem with the source `Configuration` for a workspace configuration file matching the active `Project` editor target and a user activates it
- **THEN** the main canvas opens the `Project` scope in the configuration code editor

#### Scenario: User configuration problem opens user scope editor
- **WHEN** a user activates a problem with source `Configuration` and subject `Other("User configuration")`
- **THEN** the main canvas opens the `User` scope in the configuration code editor

#### Scenario: Configuration problem with a line positions the editor
- **WHEN** a user activates a problem routed to a configuration editor scope that carries a line number
- **THEN** the configuration code editor positions its cursor and viewport on that line once the file loads

#### Scenario: Return to Knowledge after inspecting a workflow problem
- **WHEN** a user activates a workflow problem from Knowledge and then selects Back in Processes
- **THEN** the UI returns to the same Knowledge view with the Problems drawer open and the same row selected

### Requirement: Keyboard use of the problem list
The problem list SHALL be one tab stop. WHILE the list has the focus, the keys `ArrowDown` and `ArrowUp` SHALL move the focus between the headers and the rows of the expanded groups, `Home` and `End` SHALL move it to the first and the last, `ArrowLeft` SHALL collapse a group, `ArrowRight` SHALL expand a group, and `Enter` SHALL activate the header or the row.

#### Scenario: Move and collapse with the keyboard
- **WHEN** the header of the first group has the focus, and a user presses `ArrowDown` and then `ArrowLeft`
- **THEN** the first row has the focus after the first key, and after the second key the group is collapsed and its header has the focus

#### Scenario: Collapsed group in the middle
- **WHEN** the second of three groups is collapsed, its header has the focus, and a user presses `ArrowDown`
- **THEN** the header of the third group has the focus

### Requirement: Next and previous problem
WHEN a user presses `F8`, the UI SHALL select the next matching problem in the order of the list, and SHALL go from the last problem to the first. WHEN a user presses `Shift+F8`, the UI SHALL select the previous matching problem, and SHALL go from the first problem to the last. WHEN a user presses one of these keys while no problem is selected, the UI SHALL select the first matching problem for `F8` and the last matching problem for `Shift+F8`.

#### Scenario: Next from the last problem
- **WHEN** the last matching problem is selected, and a user presses `F8`
- **THEN** the first matching problem is selected

#### Scenario: No selection
- **WHEN** the list has three matching problems and no problem is selected, and a user presses `Shift+F8`
- **THEN** the third matching problem is selected

### Requirement: What the problem keys show
WHEN the UI selects a problem for `F8` or `Shift+F8`, the UI SHALL show the `Problems` tab, SHALL expand the group of that problem, SHALL bring its row into view, and SHALL open the document or the view of the problem when it has one.

#### Scenario: Closed drawer
- **WHEN** the drawer is closed, and a user presses `F8`
- **THEN** the drawer opens on `Problems`, the first matching problem is selected and in view, and its document opens

#### Scenario: Problem in a collapsed group
- **WHEN** the next matching problem is in a collapsed group, and a user presses `F8`
- **THEN** the UI expands that group and selects the problem

#### Scenario: Problem with no document and no view
- **WHEN** the next matching problem has no destination, such as an unmapped `Other` label or scan-limit warning, and a user presses `F8`
- **THEN** the problem is selected and in view, and the active view does not change

### Requirement: When the problem keys do nothing
WHILE a dialog, a diagram overlay, or the Settings page is open, or the drawer is maximized, or a configuration editor is open with the `Problems` tab closed, the keys `F8` and `Shift+F8` SHALL do nothing. WHILE a configuration editor is open and the `Problems` tab is visible, the UI SHALL let `F8` and `Shift+F8` step through matching problems. IF the list has no matching problem, THEN the keys SHALL do nothing.

#### Scenario: Settings page is open
- **WHEN** the Settings page is open and the list has three matching problems, and a user presses `F8`
- **THEN** the Settings page stays open, and the selection of the list does not change

#### Scenario: Configuration editor open without Problems tab
- **WHEN** the configuration editor is open while the `Problems` tab is closed, and a user presses `F8`
- **THEN** the configuration editor stays open and the selection of the list does not change

#### Scenario: F8 advances past a configuration problem
- **WHEN** a user presses `F8` onto a configuration problem (opening the configuration editor with the `Problems` tab visible) and presses `F8` again
- **THEN** the UI selects the next matching problem and opens its destination

#### Scenario: Filters hide each problem
- **WHEN** the text filter hides each problem, and a user presses `F8`
- **THEN** the UI selects no problem and opens no document

### Requirement: Problems control in the status bar
WHILE a workspace is open and its problem list is loaded, the status bar SHALL show a `Problems` control with the numbers of errors and of warnings of the workspace, without regard to the filters. WHEN a user activates the control, the UI SHALL show the drawer with the `Problems` tab, or SHALL close the drawer when it shows that tab. WHILE no list is loaded, the control SHALL show no number.

#### Scenario: Counts of the running example
- **WHEN** the list of the running example is loaded and the toggle `Errors` is off
- **THEN** the control shows 1 error and 2 warnings, and its accessible name is `Problems: 1 error, 2 warnings`

#### Scenario: Control with the drawer on Events
- **WHEN** the drawer shows `Events`, and a user activates the `Problems` control
- **THEN** the drawer stays open and shows `Problems`

#### Scenario: No open workspace
- **WHEN** the strip item `Home` is in view and no project is open
- **THEN** the control shows the word `Problems` and no number

### Requirement: Load and refresh of the problem list
WHEN the Problems tab becomes visible for a workspace without current results, the UI SHALL request its problem list once. WHILE the `Problems` tab is in view, the page is visible and the UI is connected, the UI SHALL invoke the command each 30 seconds. WHILE the drawer is closed or shows a different tab, the UI SHALL make no timed call. WHEN a user activates `Refresh` in the tab, the UI SHALL invoke the command.

#### Scenario: Workspace opens
- **WHEN** a user opens the workspace `main` with the drawer closed
- **THEN** the UI makes no problem list request and the status bar shows no count until results exist

#### Scenario: Timer only with the tab in view
- **WHEN** the drawer shows `Events` for two minutes
- **THEN** the UI invokes `list_workspace_problems` zero times in that period

#### Scenario: Closed drawer
- **WHEN** the drawer is closed for two minutes, and the UI does not reload the analysis of the workspace
- **THEN** the UI invokes `list_workspace_problems` zero times in that period, and the counts of the status bar do not change

#### Scenario: Open the tab and refresh
- **WHEN** the user opens Problems with no current list and the first request still runs after 30 seconds
- **THEN** one request is pending, the timer skips that tick and the status bar shows the counts after success

#### Scenario: Explicit retry
- **WHEN** a user activates Refresh after a failure
- **THEN** the UI retries for the active workspace and keeps the previous counts marked stale until the reply arrives

### Requirement: One timed call at a time
WHILE a call of `list_workspace_problems` for a workspace is in progress, the UI SHALL keep the last list of that workspace in view, and SHALL start no timed call for that workspace. WHEN a reply comes for a call that is not the last call that the UI started for that workspace, the UI SHALL ignore that reply.

#### Scenario: List stays during a refresh
- **WHEN** the tab shows three groups and the timer starts a call
- **THEN** the three groups stay in view until the reply comes, and the selection and the collapsed groups do not change

#### Scenario: Timer during a call
- **WHEN** a call for the workspace is in progress for 40 seconds with the `Problems` tab in view
- **THEN** the UI starts no second call in that period

#### Scenario: Old reply after a new reply
- **WHEN** the timer starts a call, the UI then reloads the analysis of the workspace and starts a second call, the reply of the second call comes with two problems, and the reply of the first call then comes with three problems
- **THEN** the tab shows two problems

### Requirement: States of the tab without problems in view
WHEN the list is loaded and has no problem, the tab SHALL show `No problems in this workspace.` WHEN the list has problems and the filters hide each of them, the tab SHALL show `No problems match the filters.` and a control `Clear filters`. WHILE no workspace is open, the tab SHALL show `Open a workspace to see its problems.` WHEN the reply gives omitted problems, the tab SHALL show how many problems the reply has and how many the workspace has.

#### Scenario: Clean workspace
- **WHEN** the reply for the open workspace has no problem
- **THEN** the tab shows `No problems in this workspace.`, and the status bar shows 0 errors and 0 warnings

#### Scenario: Filters hide each problem
- **WHEN** the list has three problems, and a user types `zzz` in the text filter
- **THEN** the tab shows `No problems match the filters.`, and `Clear filters` shows the three problems again with each toggle on

#### Scenario: Omitted problems
- **WHEN** the reply has 1,000 problems and gives 240 omitted problems, and a user sets the toggle `Warnings` to off
- **THEN** the tab shows `Showing 1,000 of 1,240 problems. Errors show first.`

### Requirement: Failed and old problem lists
IF a call of `list_workspace_problems` fails and the UI has no list for the workspace, THEN the tab SHALL show the reason and a control `Retry`, and SHALL NOT show the text for a workspace without problems. IF a call fails or the UI is not connected while the UI has a list, THEN the UI SHALL keep that list in view and SHALL show that the list is not current.

#### Scenario: First call fails
- **WHEN** the first call for the workspace is refused with a scoring error
- **THEN** the tab shows the text of the error and `Retry`, the tab does not show `No problems in this workspace.`, and the status bar control shows no number

#### Scenario: Connection lost
- **WHEN** the tab shows three groups and the connection to the server is lost
- **THEN** the three groups stay in view with the note `Not current`, and the timer makes no call

### Requirement: Open declared Product targets when no line is given
WHEN a user activates a problem with no line whose subject is a document declaring an active Product, Product Suite, or Component in the workspace, the UI SHALL open the `Products` view with that item selected, taking precedence over the Knowledge Base reader.

#### Scenario: Product document without a line opens Products view
- **WHEN** a user activates a problem with no line whose subject matches a declared Product document
- **THEN** the UI opens the `Products` view with that product selected

#### Scenario: Product document with a line opens Source mode at that line
- **WHEN** a user activates a problem with line 12 whose subject matches a declared Product document
- **THEN** the UI opens that document in the Knowledge Base reader in `Source` mode at line 12

### Requirement: Load problem destinations when the Problems drawer opens
WHEN the `Problems` drawer is open for the active workspace, the UI SHALL ensure the workspace intent, knowledge, and product lists are loaded so document and product problem rows resolve their destinations from any starting perspective without adding background loads while the drawer is closed.

#### Scenario: Activate specification problem from Products view
- **WHEN** a user opens a workspace directly on the `Products` view, opens the `Problems` drawer, and activates an EARS warning on `openspec/specs/status/spec.md` line 12
- **THEN** the row resolves to that specification and opens it in `Review` in `Source` mode at line 12

### Requirement: Governed stray files
WHEN a workspace has an OKF bundle, the server SHALL apply the policy root selection for `stray-markdown` before counting paths against the stray file limit and SHALL invalidate cached results when selection changes.

#### Scenario: Limit of one
- **WHEN** the target is `tree:kb` and the scan encounters `AGENTS.md` before `kb/notes.md` outside all bundles
- **THEN** only `kb/notes.md` consumes the limit and gives a warning

### Requirement: Read-only workspace source
WHEN a user opens an unmatched workspace document, the UI SHALL show escaped read-only source and reveal the reported line after load. The UI SHALL ignore obsolete replies and show a local error on refusal.

#### Scenario: New selection
- **WHEN** a user selects line 9 of `apps/cli/README.md` after selecting `AGENTS.md` and the first reply arrives last
- **THEN** the reader stays on line 9 of the README
