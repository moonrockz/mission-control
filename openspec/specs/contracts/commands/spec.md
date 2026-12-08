# contracts/commands Specification

## Purpose
Keep the commands and the version that the CLI, the web UI and the desktop shell share as typed values in one place.

## Requirements

### Requirement: Version value
The contracts SHALL give the workspace version as a version value with three non-negative integer parts and no leading zeros.

#### Scenario: Version text
- **WHEN** a caller renders the contract version
- **THEN** the text equals the version of the root `moon.mod`

### Requirement: Commands
The contracts SHALL parse a command path, which is a noun and a verb such as `kb validate` or a single word such as `version`, into a command value, and SHALL raise an unknown command error that names the input for any other path. Each command SHALL give its CLI path and its Proton ID.

#### Scenario: Unknown command
- **WHEN** a caller parses the command name `nope`
- **THEN** the parse raises the unknown command error with the name `nope`

#### Scenario: Proton ID
- **WHEN** the desktop shell asks the version command for its Proton ID
- **THEN** the ID is `mission-control.version`

#### Scenario: Noun and verb
- **WHEN** a caller parses the command path `kb validate`
- **THEN** the result is the validate command of the `kb` noun, its CLI path is `kb validate` and its Proton ID is `mission-control.kb.validate`

#### Scenario: Unknown verb
- **WHEN** a caller parses the command path `kb nope`
- **THEN** the parse raises the unknown command error with the path `kb nope`

### Requirement: Command tree
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, and `workspace` nouns (including `workspace create`, `rename`, `reset`, and `delete`), the `desktop` command with `install` and `update`, and the single commands `web`, `status`, `stop`, `serve`, `doctor`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `web`, `desktop`, `status`, `stop`, `serve`, `doctor`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list`, `workspace show`, `workspace sources`, `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete`
- **THEN** the Proton IDs are `mission-control.workspace.list`, `mission-control.workspace.show`, `mission-control.workspace.sources`, `mission-control.workspace.create`, `mission-control.workspace.rename`, `mission-control.workspace.reset`, and `mission-control.workspace.delete`

#### Scenario: Doctor command
- **WHEN** a caller parses the command path `doctor`
- **THEN** the result is `Doctor` with CLI path `doctor` and Proton ID `mission-control.doctor`

### Requirement: Build channel
The contracts SHALL give the channel of the build as a channel value: `stable`, `insiders` or `nightly`. The channel of a build from the repository SHALL be `stable`.

#### Scenario: Channel of a release
- **WHEN** a caller asks the contracts for the channel of the build
- **THEN** the value is `stable`

### Requirement: One operation for the UI and the CLI
WHEN the CLI calls an app command, the server SHALL use the same definition, the same checks and the same operation as for a call from the UI.

#### Scenario: Same refusal
- **WHEN** a user adds a path that does not exist in the UI and then with `mission-control project add`
- **THEN** both give the same message

### Requirement: Shared app commands
The contracts SHALL give one typed definition of each command and each event that the server and the UI exchange, including workspace inspection, lifecycle mutation (`create_workspace`, `rename_workspace`, `reset_workspace`, `delete_workspace`), intent, dictionary, SDLC, and comments (`list_workspace_comments`, `read_document_text`, `add_comment`, `set_thread_state`, `attach_resource`, `convert_notes_log`) commands plus the `workspaces_changed` event.

#### Scenario: JSON form
- **WHEN** the server writes a reply as JSON and the UI reads it
- **THEN** the value is equal to the value that the server had

#### Scenario: Workspace reply round-trip
- **WHEN** the server encodes a `ProjectWorkspaces` reply (`Empty`, `Populated`, or `Unavailable`) as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Invalid populated default rejected on decode
- **WHEN** a caller decodes a `Populated` workspace set whose default workspace ID is not a member of the workspace list
- **THEN** JSON decoding fails with a validation error

#### Scenario: Workspace sources reply round-trip
- **WHEN** the server encodes a `WorkspaceSources` reply containing an in-tree source, a resolved mount, a refused mount, and a config problem as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace intent reply round-trip
- **WHEN** the server encodes a `WorkspaceIntent` reply containing live intent items, reading packet documents, requirement deltas, tasks, and diagnostics as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace dictionary reply round-trip
- **WHEN** the server encodes a `WorkspaceDictionary` reply containing named graphs, SKOS concepts, audit findings, and problems as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace SDLC reply round-trip
- **WHEN** the server encodes a `WorkspaceSdlc` reply containing rollup score, workflow configuration, document scorecards, and Rego gate checks as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace mutation reply round-trip
- **WHEN** the server encodes a `WorkspaceMutation` reply as JSON and a client decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Workspace notes reply round-trip
- **WHEN** the server encodes a `WorkspaceComments` reply containing a bound document `openspec/changes/archive/2026-12-06-add-thing/proposal.md` with a `"Resolved"` range thread carrying `TextQuoteSelector` and `TextPositionSelector`, a detached resource with last path `openspec/changes/add-thing/proposal.md` and candidate files, a detached resource with no last path, a log problem, and each `notes_log` case (`NoNotesLog`, `NotesLogFound`, `NotesLogBlocked`) as JSON, and the UI decodes it
- **THEN** the decoded value equals the server value, and `notes_log` is a bare string

#### Scenario: Document text command and reply round-trip
- **WHEN** the UI encodes a `read_document_text` request for workspace `"main"` and path `"openspec/changes/add-thing/proposal.md"`, the server decodes it, and the server encodes a `DocumentText` reply with fields `text` and `fingerprint` (`"fnv1a64:9f3c0a17b2d44e01"`) as JSON and the UI decodes it
- **THEN** both the decoded request and the decoded `DocumentText` reply equal their original values

#### Scenario: Notes command request union encoding round-trip
- **WHEN** the UI encodes a `list_workspace_comments` request, `add_comment` targets `{"Document":{"path":"openspec/changes/add-thing/proposal.md"}}`, `{"Range":{"path":"openspec/changes/add-thing/proposal.md","start":412,"end":432,"exact":"SHALL be at least 80"}}`, and `{"Reply":{"comment":"urn:mc:comment:01jf2m00000000000000000003"}}`, `set_thread_state` states `"Open"` and `"Resolved"`, an `attach_resource` request, and a `convert_notes_log` request as JSON, and the server decodes them
- **THEN** each decoded value equals the original value and each union uses the `{"ConstructorName":{...}}` wrapper or bare string encoding with no `"kind"` or `"type"` discriminator

### Requirement: Diagnostics contract commands and events
The contracts SHALL define typed `list_diagnostics` command and `diagnostic_recorded` event payloads (`DiagnosticSource`, `DiagnosticSeverity`, `DiagnosticEntry`, `DiagnosticsSnapshot`) that round-trip losslessly through JSON across all targets.

#### Scenario: Diagnostics snapshot and entry round-trip
- **WHEN** the server encodes a `DiagnosticsSnapshot` containing `DiagnosticEntry` records across `RpcCommand`, `ServerEvent`, and `AuthSession` sources and the UI decodes it
- **THEN** the decoded snapshot equals the original value

### Requirement: Activity monitor contract commands
The contracts SHALL define typed `list_activity`, `stop_instance`, and `instance_launch_link` commands and their request/response DTOs (`ActivityMonitorSnapshot`, `StopInstanceRequest`, `StopInstanceResult`, `LaunchInstanceLinkRequest`, `LaunchInstanceLinkResult`) that round-trip losslessly through JSON across all targets.

#### Scenario: Activity monitor snapshot and instance control round-trip
- **WHEN** the server encodes an `ActivityMonitorSnapshot`, `StopInstanceResult`, and `LaunchInstanceLinkResult` and the UI decodes them
- **THEN** each decoded value equals the original value

### Requirement: Resource view command
The contracts SHALL give one typed definition of the command `read_resource_view`, of its request with a workspace and the path of a document, and of its reply with the subject, the fingerprint, the parts, the facts and the problems of a resource view. The contracts SHALL write each union of these types in the union encoding of the coding standards.

#### Scenario: Resource view reply round-trip
- **WHEN** the server encodes a reply with a bound subject, three parts and facts about the full resource, a part and a range, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Part key that is not valid
- **WHEN** a caller decodes a reply in which a part has the key `0..1`
- **THEN** JSON decoding fails with a validation error

### Requirement: Fact origin on the wire
The contracts SHALL give each fact of a resource view reply one time, with the list of the origins of the fact. IF a fact of a reply has an empty list of origins or an origin that is not valid, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Origins round-trip
- **WHEN** the server encodes a reply with a fact that has the built-in origin and a fact that has the origins of the policy root and of the bundle layer of `team-x`, and the UI decodes it
- **THEN** each decoded fact has the origins that the server gave

#### Scenario: Fact without an origin
- **WHEN** a caller decodes a reply in which a fact has `"origins": []`
- **THEN** JSON decoding fails with a validation error

### Requirement: Asserted origins on the wire
The contracts SHALL give each fact about the full resource in a resource view reply the list of the origins under which a classifier or a caller asserted it, which is empty for a fact only from the metadata. IF that list has an origin that is not an origin of the fact, or a fact that is not about the full resource has it, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Metadata and an equal assertion
- **WHEN** the server encodes a reply with the derived field `bundle: design` only, and a reply with that field and an equal fact of a caller with the built-in origin, and the UI decodes the two
- **THEN** the first fact has no asserted origin, the second has the asserted origin `BuiltIn`, and the asserted values of the two decoded views after the trust filter of the policy root are equal to those of the server

#### Scenario: Asserted origin that the fact does not have
- **WHEN** a caller decodes a reply in which a fact has `"origins": ["BuiltIn"]` and `"asserted": ["PolicyRoot"]`
- **THEN** JSON decoding fails with a validation error

### Requirement: Problem kinds of a resource view reply
The contracts SHALL give each problem of a resource view reply one kind: no outline, with a reason, or an input that the server did not use, with the path of the input and a reason. IF a problem of a reply has a kind that is not one of these, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Problems round-trip
- **WHEN** the server encodes a reply with a problem of the kind no outline, and a reply with a problem of an input that the server did not use with the path `openspec/ears.yaml`, and the UI decodes them
- **THEN** each decoded problem has the kind, the path and the reason that the server gave

#### Scenario: Problem kind that is not known
- **WHEN** a caller decodes a reply in which a problem has the kind `Other`
- **THEN** JSON decoding fails with a validation error

### Requirement: Scorecard commands
The contracts SHALL give one typed definition of the command `read_scorecard`, of its request for a document, a live intent item or the workspace, and of its reply with the outcome, the fingerprint of the scored text of a document, the entries, the findings with their points, the rule problems, and the rubric.

#### Scenario: Scorecard reply round-trip
- **WHEN** the server encodes the scorecard of a document with three scored parts, two findings, one rule problem, a fingerprint and a rubric as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: Request for each kind of target
- **WHEN** a caller encodes a request for the document `openspec/changes/add-status/proposal.md`, a request for a live intent item and a request for the workspace
- **THEN** each request decodes to the value that the caller encoded

#### Scenario: Rule problem without a rule
- **WHEN** the server encodes a rule problem for a policy file that did not load, with no rule name
- **THEN** the JSON of the rule problem has no rule name, and the UI decodes a rule problem without a rule name

#### Scenario: Entry of a part without a line
- **WHEN** the server encodes an entry of a scored part that has no line
- **THEN** the JSON of the entry has no line, and the UI decodes an entry without a line

### Requirement: Scorecard values on the wire
The contracts SHALL write each score, each points value and each weight as a JSON string with the canonical text of the decimal, which has no exponent for such a value. The contracts SHALL write an outcome as a union of a scored case, with the score and the grade, and an unscored case. IF a score, a points value or a weight is not from zero through 100, has more than 6 decimal places, or is a text that the decimal reader refuses, THEN the decode SHALL fail with a validation error.

#### Scenario: Decimal score as text
- **WHEN** the server encodes an outcome with the score 97.17 and the grade A
- **THEN** the JSON is `{"Scored":{"score":"97.17","grade":"A"}}`

#### Scenario: Unscored outcome
- **WHEN** the server encodes the outcome of a target that has no score
- **THEN** the JSON is the string `"Unscored"`

#### Scenario: Smallest score
- **WHEN** a part has one finding with 99.999999 points, and the server encodes its score
- **THEN** the JSON string of the score is `"0.000001"`, and the UI decodes a value that is equal to the server value

#### Scenario: Score out of range refused on decode
- **WHEN** a caller decodes an outcome with the score text `120`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Score with seven decimal places refused on decode
- **WHEN** a caller decodes an outcome with the score text `97.1234567`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Score text with too many digits refused on decode
- **WHEN** a caller decodes an outcome whose score text has 10000001 digits `9`
- **THEN** JSON decoding fails with a validation error, and the caller gets no outcome

#### Scenario: Evaluation reply with decimal scores
- **WHEN** the server encodes a `WorkspaceSdlc` reply whose item has the score 95.54, the lowest member score 85, four scored members and one error finding
- **THEN** the UI decodes a value that is equal to the server value

#### Scenario: Reply of the release before this change
- **WHEN** a caller decodes a `WorkspaceSdlc` reply in which an item has the integer score `94` and no outcome, as the release before this change writes it
- **THEN** JSON decoding fails with a validation error

#### Scenario: Reply to a save of the workflow settings
- **WHEN** the server encodes the reply of `save_workspace_workflow`
- **THEN** the reply has the same form as the reply of `evaluate_workspace_sdlc`, with an outcome for each score

### Requirement: Rule plan commands
The contracts SHALL give one typed definition of the command `read_rule_plan`, of its request with a workspace and a scope, and of its reply: the plan with the scope, the bundles, the policies, the rules with their steps and findings, the gate policy, the problems and whether the reply is complete, or a result that says that the plan is larger than the reply limit. The contracts SHALL write each union of these types in the union encoding of the coding standards.

#### Scenario: Rule plan reply round-trip
- **WHEN** the server encodes a reply with three policies, a rule with a refused replacement, a rule with two findings, a problem and an incomplete result, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Suite that ran in part
- **WHEN** the server encodes a policy whose tests have one passed test and one test that did not run because of the limit, and the UI decodes it
- **THEN** the decoded tests have 1 passed test and 1 test that did not run with the reason of the limit

#### Scenario: Policy that is too large on the wire
- **WHEN** the server encodes `rules/huge.yaml` in the state too large with the size 262145 and the limit 262144, and the UI decodes it
- **THEN** the decoded policy has the path, the size and the limit, and has no check, no tests and no digest

#### Scenario: Policy that is unreadable on the wire
- **WHEN** the server encodes `rules/missing.yaml` in the state unreadable with a reason, and the UI decodes it
- **THEN** the decoded policy has the path and the reason, and has no check, no tests and no digest

#### Scenario: Plan that is too large on the wire
- **WHEN** the server encodes the result that the plan is too large, with the limit 8388608, the size 9300000, 40 policies and 40 rules, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Request for each scope
- **WHEN** a caller encodes a request with the scope of the policy root and a request with the scope of the bundle with the source ID `urn:mc:src:design-3f9a12c0`
- **THEN** the scopes are `"PolicyRoot"` and `{"Bundle":{"source":"urn:mc:src:design-3f9a12c0"}}`, and each request decodes to the value that the caller encoded

### Requirement: Rule plan values on the wire
The contracts SHALL write each weight and each points value of a rule plan reply as a JSON string in plain notation, with the limits of the scorecard values. IF a reply has a weight or a points value out of those limits, a severity, a state, a layer, a policy kind, a subject or a step that is not known, or a negative number of findings, THEN the decode SHALL fail with a validation error.

#### Scenario: Weight as text
- **WHEN** the server encodes a rule with the default weight 0.25 and the effective weight 0.5
- **THEN** the JSON of the rule has `"default_weight":"0.25"` and `"weight":"0.5"`

#### Scenario: Weight out of range refused on decode
- **WHEN** a caller decodes a rule with the weight text `120`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Step that is not known
- **WHEN** a caller decodes a step with the change `Rename`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Refused change on the wire
- **WHEN** the server encodes a step of the bundle layer of `design` with a refused lower severity of a rule that is not overridable
- **THEN** the JSON of the step names the layer as `{"BundleLayer":{"label":"design"}}` and the result as `{"Refused":"NotOverridable"}`

#### Scenario: Rule that names itself on the wire
- **WHEN** the server encodes the step of `self-check` with its replacement of itself, and the UI decodes it
- **THEN** the JSON of the result is `{"NotApplied":"TargetIsSelf"}`, and the decoded step is equal to the step that the server had

### Requirement: Rule plan references on the wire
IF a rule names a policy key that is not in the reply, two policies have the same key, or a policy names a bundle that is not in the bundles of the reply, THEN the decode SHALL fail with a validation error. IF the number of findings of a rule is not the smaller of its finding count and 50 in a reply that omits no findings, or is larger than that number in a reply that omits findings, THEN the decode SHALL fail with a validation error.

#### Scenario: Policy key that is not in the reply
- **WHEN** a caller decodes a reply with one policy whose key is `root:rules/decisions.yaml`, and a rule whose policy key is `root:rules/other.yaml`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Finding counts
- **WHEN** a caller decodes replies that omit no findings, one of them with omitted tests, with a rule whose finding count is 0, 50 and 51, with 0, 50 and 50 findings
- **THEN** each reply decodes

#### Scenario: Finding count lower than the findings
- **WHEN** a caller decodes a reply that omits no findings, with a rule whose finding count is 0 and which has one finding
- **THEN** JSON decoding fails with a validation error

#### Scenario: Findings that are missing
- **WHEN** a caller decodes a reply that omits tests and no findings, with a rule whose finding count is 51 and which has 49 findings
- **THEN** JSON decoding fails with a validation error

#### Scenario: Findings that the size limit omits
- **WHEN** a caller decodes a reply that omits findings, with a rule whose finding count is 51 and which has 49 findings
- **THEN** the reply decodes

#### Scenario: Bundle of a policy that is not in the reply
- **WHEN** a caller decodes a reply whose policy `okf-v0.2` names the bundle `urn:mc:src:old-00000001` in its plans, and the bundles of the reply do not have that ID
- **THEN** JSON decoding fails with a validation error

### Requirement: Rule finding subjects on the wire
The contracts SHALL write the subject of a rule finding as a document with its path relative to the workspace, a policy file with its path, a configuration file with its path, or a different subject with a label, and SHALL write the line of a finding as an optional field for each kind of subject.

#### Scenario: Subjects and lines round-trip
- **WHEN** the server encodes a finding of a document with no line, a finding of the pack `rules/team-design.yaml` on line 3 and a finding of `mission-control.toml`, and the UI decodes them
- **THEN** the decoded findings are equal to the values that the server had, and only the finding of the pack has a line
