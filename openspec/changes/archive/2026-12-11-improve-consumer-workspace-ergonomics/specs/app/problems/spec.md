# Spec Delta: app/problems

## MODIFIED Requirements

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
WHEN a user activates a rule plan or policy file problem, the UI SHALL open the `Rules` view with the matching policy (and rule when present) selected. WHEN a user activates a configuration problem for a resolved scope, the UI SHALL open that scope in the configuration editor (at the line when present). WHEN a user activates a workflow problem, the UI SHALL open the Plan workflow view. Each other problem SHALL show as text with no control.

#### Scenario: Rule plan problem
- **WHEN** a user activates the rule plan problem of `mission-control.toml` in the running example
- **THEN** the Knowledge perspective shows the `Rules` view with the policy root entry selected

#### Scenario: Policy file problem with a rule source
- **WHEN** a user activates a `PolicyFile` problem whose source is `Rule("rule-pack-invalid")`
- **THEN** the Knowledge perspective shows the `Rules` view with that policy and rule selected

#### Scenario: Configuration problem
- **WHEN** the list has a problem with the source `Configuration` for a workspace configuration file matching the active `Project` editor target and a user activates it
- **THEN** the main canvas opens the `Project` scope in the configuration code editor

#### Scenario: User configuration problem opens user scope editor
- **WHEN** a user activates a problem with source `Configuration` and subject `Other("User configuration")`
- **THEN** the main canvas opens the `User` scope in the configuration code editor

#### Scenario: Configuration problem with a line positions the editor
- **WHEN** a user activates a problem routed to a configuration editor scope that carries a line number
- **THEN** the configuration code editor positions its cursor and viewport on that line once the file loads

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

## ADDED Requirements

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
