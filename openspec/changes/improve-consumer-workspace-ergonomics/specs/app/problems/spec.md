# Spec Delta: app/problems

## MODIFIED Requirements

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

### Requirement: Open the document of a problem
WHEN a user activates a problem whose subject is a document of a live change, a current specification or a Knowledge Base document, the UI SHALL open that document in its reader. WHEN that problem has a line, the UI SHALL select the `Source` mode of the reader and SHALL move the Source view to that line once the document text is rendered, including after asynchronous text loading. The UI SHALL keep the drawer open and the focus on the row.

#### Scenario: Finding of a live change
- **WHEN** a user in the Plan perspective activates the problem on line 14 of `openspec/changes/add-status/specs/status/spec.md`
- **THEN** Review shows that document of the change `add-status` in `Source` mode with line 14 in view, the drawer stays open, and the row keeps the focus

#### Scenario: Cold document text load preserves source line jump
- **WHEN** a user activates a document problem with line 42 before that document's text has been fetched from the server
- **THEN** once the document text arrives, the Source view highlights line 42 and scrolls line 42 into view

#### Scenario: Knowledge Base document without a line
- **WHEN** a user activates a problem with no line of the Knowledge Base document `docs/guides/flow.md`
- **THEN** the Knowledge Base reader shows that document, and the reading mode does not change

#### Scenario: Prose Term Audit finding of a live change
- **WHEN** a user activates the Prose Term Audit problem of `openspec/changes/add-status/proposal.md`
- **THEN** Review shows the proposal of the change `add-status`, and the reading mode does not change

### Requirement: Open the view of a problem without a document
WHEN a user activates a rule plan or policy file problem, the UI SHALL open the `Rules` view and SHALL select the matching policy or rule when identified. WHEN a user activates a configuration problem for a workspace, local, user, or system configuration file, the UI SHALL open that scope in the configuration editor at the problem line when present. WHEN a user activates a workflow problem, the UI SHALL open the Plan workflow view. Each other unmapped problem SHALL show as text with no control.

#### Scenario: Rule plan problem
- **WHEN** a user activates the rule plan problem of `mission-control.toml` in the running example
- **THEN** the Knowledge perspective shows the `Rules` view with the matching policy or rule selected when identified

#### Scenario: Configuration problem
- **WHEN** the list has a problem with the source `Configuration` for `mission-control.toml` on line 7 and a user activates it
- **THEN** the main canvas opens the `Project` scope in the configuration code editor with the cursor and viewport positioned on line 7

#### Scenario: User configuration problem opens user scope editor
- **WHEN** a user activates a problem with source `Configuration` for `User configuration`
- **THEN** the main canvas opens the `User` scope in the configuration code editor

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

## ADDED Requirements

### Requirement: Open structured Product and Dictionary problem targets
WHEN a user activates a problem with no line whose subject is a declared Product, Product Suite, or Component document, the UI SHALL open that item in the `Products` view. WHEN a user activates a problem whose subject is a file under `.mission-control/dictionary/`, the UI SHALL open the `Data Dictionary` view.

#### Scenario: Product document without a line opens Products view
- **WHEN** a user activates a problem with no line whose subject is a declared Product document
- **THEN** the UI opens the `Products` view with that product selected

#### Scenario: Dictionary file problem opens Data Dictionary view
- **WHEN** a user activates a problem whose subject is `.mission-control/dictionary/local.ttl`
- **THEN** the Knowledge perspective opens the `Data Dictionary` view

### Requirement: Load problem destinations from any starting view
WHEN the `Problems` drawer is open or receives a problem list for the active workspace, the UI SHALL ensure the workspace intent, knowledge, and product lists are loaded so document and product problem rows resolve their destinations from any starting perspective.

#### Scenario: Activate specification problem from Products view
- **WHEN** a user opens a workspace directly on the `Products` view, opens the `Problems` drawer, and activates an EARS warning on `openspec/specs/status/spec.md` line 12
- **THEN** the row resolves to that specification and opens it in `Review` in `Source` mode at line 12
