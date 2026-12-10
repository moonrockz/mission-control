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
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, `workspace`, `run`, and `product` nouns (including `workspace create`, `rename`, `reset`, and `delete`, `run list`, and `product list`), the `desktop` command with `install` and `update`, and the single commands `web`, `status`, `stop`, `serve`, `doctor`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `run`, `product`, `web`, `desktop`, `status`, `stop`, `serve`, `doctor`, `help` and `version`

#### Scenario: Command with verbs
- **WHEN** a caller parses the command paths `desktop`, `desktop install`, `desktop update` and `desktop upgrade`
- **THEN** the results are the command that opens the window, the install command, and two times the update command, whose CLI path is `desktop update`

#### Scenario: Workspace commands
- **WHEN** a caller parses the command paths `workspace list`, `workspace show`, `workspace sources`, `workspace create`, `workspace rename`, `workspace reset`, and `workspace delete`
- **THEN** the Proton IDs are `mission-control.workspace.list`, `mission-control.workspace.show`, `mission-control.workspace.sources`, `mission-control.workspace.create`, `mission-control.workspace.rename`, `mission-control.workspace.reset`, and `mission-control.workspace.delete`

#### Scenario: Doctor command
- **WHEN** a caller parses the command path `doctor`
- **THEN** the result is `Doctor` with CLI path `doctor` and Proton ID `mission-control.doctor`

#### Scenario: Run command
- **WHEN** a caller parses the command path `run list`
- **THEN** the result has the CLI path `run list` and the Proton ID `mission-control.run.list`

#### Scenario: Product command
- **WHEN** a caller parses the command path `product list`
- **THEN** the result has the CLI path `product list` and the Proton ID `mission-control.product.list`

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

### Requirement: Agent CLI command tree
The contracts SHALL include the `agent` noun in the command tree with the verbs `agent providers`, `agent start`, `agent send`, `agent sessions`, `agent show`, and `agent cancel`, mapping to Proton IDs `mission-control.agent.providers`, `mission-control.agent.start`, `mission-control.agent.send`, `mission-control.agent.sessions`, `mission-control.agent.show`, and `mission-control.agent.cancel`.

#### Scenario: Agent command paths parse to typed commands
- **WHEN** a caller parses `agent providers`, `agent start`, `agent send`, `agent sessions`, `agent show`, and `agent cancel`
- **THEN** each path parses to its typed `Agent` command variant with CLI path `agent <verb>` and Proton ID `mission-control.agent.<verb>`

### Requirement: Agent session contract commands, watermarks, and events
The contracts SHALL define typed commands `list_agent_providers` (with `effective_allowed_mutations`), `list_agent_sessions`, `read_agent_session` (with `last_committed_sequence`), `start_agent_session` and `send_agent_turn` (with optional `client_request_id` and `start_sequence`), and `cancel_agent_session`, plus the `agent_session_event` event, using constructor-wrapper union encoding on all four targets.

#### Scenario: Agent session DTOs and watermarked replies round-trip through JSON
- **WHEN** the server encodes `AgentProviderStatus` (with `effective_allowed_mutations`), `AgentSessionSummary`, `AgentSessionDetail` (with `last_committed_sequence`), `StartAgentSessionRequest` (with `client_request_id`), `SendAgentTurnRequest`, and `AgentSessionEvent` as JSON and a client decodes them
- **THEN** every decoded value equals the original value and no union uses `"kind"` or `"type"` discriminator fields

### Requirement: Versioned agent CLI JSONL wire contract
The contracts SHALL define four-target codecs for the `v: "0.1.0"` agent CLI JSONL records (`agent.provider`, `agent.session`, `agent.event`, `agent.turn.result`, `agent.error`) using constructor-wrapper payload union encoding, preserving non-ASCII text and embedded newlines, and mapping terminal statuses (`Completed`, `Failed`, `Cancelled`, `Interrupted`) to deterministic CLI exit codes.

#### Scenario: Independent literal JSONL fixtures decode identically across all targets
- **WHEN** a test decodes literal `v: "0.1.0"` JSONL fixtures containing non-ASCII text, embedded newlines, cancellation, unknown record types, and a stream truncated before `agent.turn.result`
- **THEN** all known fixtures decode to the exact expected typed records on `wasm`, `wasm-gc`, `js`, and `native`, unknown records are handled cleanly, and truncation without `agent.turn.result` is reported as an incomplete stream error

### Requirement: Authoring CLI paths and backward-compatible start request
The contracts SHALL add `agent actions` (`mission-control.agent.actions`) and `agent apply` (`mission-control.agent.apply`) to the command tree, and SHALL extend `StartAgentSessionRequest` with optional `action` and `target` (`AgentActionTarget` including server-resolvable `FindingRef`) fields that default to `General` and `Workspace` when decoding Wave A requests or session logs.

#### Scenario: Wave A start request decodes with default General action
- **WHEN** a decoder reads a JSON `StartAgentSessionRequest` produced by Wave A without `action` or `target` fields
- **THEN** decoding succeeds with `action = General` and `target = Workspace`

#### Scenario: Authoring CLI command paths parse to typed commands
- **WHEN** a caller parses `agent actions` and `agent apply`
- **THEN** they parse to `AgentActions` (`mission-control.agent.actions`) and `AgentApply` (`mission-control.agent.apply`)

### Requirement: Authoring action RPCs, typed apply reply, and proposal lifecycle events
The contracts SHALL define `list_agent_actions`, `apply_agent_proposal`, typed `ApplyAgentProposalReply` (`Applied`, `StaleConflict`, `BlockedByVerification`, `AlreadyApplied`, `NotFound`, `OutOfScope`), four-target authoring DTOs (including `FindingRef` and exact string-encoded decimal `ScoreDelta`), and `(turn_id, proposal_id)`-scoped `VerificationAttached`, `ProposalApplyStarted`, and `ProposalApplied` wire events using constructor-wrapper union encoding.

#### Scenario: Proposal lifecycle events and typed ApplyAgentProposalReply round-trip through JSON
- **WHEN** the server encodes `VerificationAttached` (with `turn_id`, `proposal_id`, and `ScoreDelta` `before = "92.5"`, `after = "93.75"`, `delta = "1.25"`), `ProposalApplied`, and each `ApplyAgentProposalReply` variant (`Applied`, `StaleConflict`, `BlockedByVerification`, `OutOfScope`) as JSON and a client decodes them
- **THEN** every decoded value equals the server value with exact decimal precision preserved and constructor-wrapper union encoding

### Requirement: Discriminated union JSON wire encoding
WHEN the contracts encode a discriminated union to JSON, the contracts SHALL encode a payload variant as a single-key object using the exact MoonBit constructor name, and SHALL encode a payloadless variant as a string with that exact constructor name. The contracts SHALL NOT add a `kind`, `type`, or `state` discriminator field unless an external format requires it and its doc comment names that format.

#### Scenario: Payload variant uses wrapper object with constructor name
- **WHEN** the contracts encode `Position::OnLine(line="main", revision=rev)` as JSON
- **THEN** the JSON is `{"OnLine":{"line":"main","revision":"<rev>"}}` with no `kind` field

#### Scenario: Payloadless variant uses constructor name string
- **WHEN** the contracts encode `Position::Unversioned`, `WireIntentStatus::Archived`, and `Surface::Desktop` as JSON
- **THEN** the JSON values are `"Unversioned"`, `"Archived"`, and `"Desktop"`

#### Scenario: Single positional payload variant wraps the payload value
- **WHEN** the contracts encode `ProjectWorkspaces::Populated(set)` or `BundleLocation::Subpath(path)` as JSON
- **THEN** the JSON values are `{"Populated":<set>}` and `{"Subpath":"<path>"}`

#### Scenario: Ordinary data field named kind stays unchanged
- **WHEN** the contracts encode a `WireDictionaryConcept` or `BundleSource` struct with a `kind` field
- **THEN** the struct keeps its `"kind"` property and encodes the field's enum value in wrapper form

#### Scenario: Contract error union uses wrapper form
- **WHEN** the contracts encode `UnixMillisError::BelowZero(-1L)` or `WorkspaceSetError::NoWorkspace` as JSON
- **THEN** the JSON values are `{"BelowZero":"-1"}` and `"NoWorkspace"`

### Requirement: Legacy union wire encoding refused
WHEN a contract JSON decoder receives a discriminated union encoded with a legacy discriminator field (`kind`, `state`, or `limit_kind`), a legacy lower-case or snake-case tag name, or a derived array tag (`["Ctor", ...]`), the contracts SHALL refuse the value with a JSON decode error.

#### Scenario: Legacy kind-tagged object refused on decode
- **WHEN** a caller decodes `{"kind":"on_line","line":"main","revision":"<rev>"}` as `Position`
- **THEN** decoding fails with a JSON decode error

#### Scenario: Legacy state-tagged object refused on decode
- **WHEN** a caller decodes `{"state":"silent"}` as `InstanceRuntimeState`
- **THEN** decoding fails with a JSON decode error

#### Scenario: Legacy lower-case unit enum string refused on decode
- **WHEN** a caller decodes `"desktop"` as `Surface` or `"present"` as `FolderState`
- **THEN** decoding fails with a JSON decode error

#### Scenario: Legacy derived array error refused on decode
- **WHEN** a caller decodes `["BelowZero","-1"]` as `UnixMillisError`
- **THEN** decoding fails with a JSON decode error

### Requirement: Runs command
The contracts SHALL give one typed definition of the command `list_runs`, which takes a project ID and returns the runs of that project or the reason that they are unavailable.

#### Scenario: Runs reply round-trip
- **WHEN** the server encodes a `list_runs` reply, available or unavailable, as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: One definition for the UI and the CLI
- **WHEN** the UI and the CLI ask for the runs of the same project at the same time
- **THEN** both get the same runs from the same server operation

### Requirement: Profiles command
The contracts SHALL give one typed definition of the command `list_profiles`, which takes no argument and returns the profiles, each with its source, and the default profile.

#### Scenario: Profiles reply round-trip
- **WHEN** the server encodes a `list_profiles` reply as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

### Requirement: Order of runs
The contracts SHALL give one order of runs: by health in the order `Off plan`, `Stuck`, `Drifting`, `On plan`, `Idle`, then by the time of the last commit, newest first, then by name.

#### Scenario: Health first
- **WHEN** a caller orders an `On plan` run with a commit of today and an `Off plan` run with a commit of last week
- **THEN** the `Off plan` run is first

#### Scenario: Same health and time
- **WHEN** two runs have the same health and the same time of the last commit
- **THEN** the run whose name is first in code-point order is first

### Requirement: Order of parked runs
The contracts SHALL give one order of parked runs: by the time of the last commit, newest first, then by name.

#### Scenario: Newest parked run first
- **WHEN** a caller orders a parked run with a commit of last month and a parked run with a commit of last week
- **THEN** the parked run of last week is first

#### Scenario: Runs reply with parked runs
- **WHEN** the server encodes a `list_runs` reply with one parked run of the reason `Merged` and one of the reason `Idle` as JSON, and the UI decodes it
- **THEN** the decoded value equals the server value

### Requirement: Products command
The contracts SHALL give one typed definition of the command `list_products`, which takes a `WorkspaceRef` and returns `WorkspaceProducts` (`Available` with declared products and suites, standalone components, connections, custom attributes, bundle problems, and `ProductProfile` findings, or `Unavailable` with a reason).

#### Scenario: Products reply round-trip
- **WHEN** the server encodes a `WorkspaceProducts` reply containing a product suite, versioned requirements, typed connections, and custom attributes as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: One products operation for the UI and the CLI
- **WHEN** the UI and the CLI ask for the declared products of the same workspace
- **THEN** both call `list_products` and get the same products from the same server operation

### Requirement: Order of products and components
The contracts SHALL define total orders for declared products, components, connections, and attributes: products and components by title, `bundle_label`, and path; connections by `target_title`, `relation`, `protocol`, `target_bundle`, and `target_path`; attributes by `key`.

#### Scenario: Products ordered by title
- **WHEN** a caller orders declared products titled `Mission Control` and `Billing`
- **THEN** `Billing` is before `Mission Control`

#### Scenario: Components ordered by title, bundle, and path
- **WHEN** two components share title `api` in bundles `kb/auth` and `kb/billing`
- **THEN** `kb/auth` is before `kb/billing`

### Requirement: Transitive order of requirements documents
The contracts SHALL define a transitive total order for `ProductRequirementDoc`: valid ISO dates (`YYYY-MM-DD` or `YYYY-MM`) descending before invalid or undated entries, then SemVer-parsable versions descending before non-SemVer versions descending before unversioned entries, then title, `bundle_label`, and path.

#### Scenario: SemVer and non-SemVer versions stay transitive
- **WHEN** a caller compares undated requirements with versions `2.10.0`, `2.2.0`, and `2.15`
- **THEN** the order is strictly `2.10.0`, `2.2.0`, `2.15` because SemVer-parsable versions form a class before non-SemVer versions

#### Scenario: Valid ISO dates sort before invalid or missing dates
- **WHEN** a product has requirements with dates `Dec 2026`, `2026-11-01`, and `2026-12-09`
- **THEN** `2026-12-09` is first, `2026-11-01` is second, and `Dec 2026` is third

### Requirement: Dictionary display config in UI contracts
The contracts SHALL extend `WorkspaceUiConfig` with `dictionary : DictionaryDisplayConfig` (default `show_intrinsic = false`) plus `dictionary_source_kind` and `dictionary_source_origin` provenance, SHALL extend `UiConfigScopeInfo` with `configured_dictionary`, and SHALL let `SaveUiConfigRequest` save layout and dictionary sections independently so saving `[ui.dictionary]` writes no layout keys.

#### Scenario: UI config with dictionary display and provenance round-trips
- **WHEN** the server encodes a `WorkspaceUiConfig` with `dictionary.show_intrinsic = true` and `dictionary_source_kind = UserFile` as JSON and the UI decodes it
- **THEN** the decoded value matches the server value

#### Scenario: Legacy UI config JSON defaults show_intrinsic to false
- **WHEN** a client decodes a `WorkspaceUiConfig` JSON object that has no `dictionary` field
- **THEN** the decoded value has `dictionary.show_intrinsic = false` and `dictionary_source_kind = Default`

#### Scenario: Save dictionary section without layout keys
- **WHEN** a client sends a `SaveUiConfigRequest` containing only `dictionary` (`show_intrinsic = true`)
- **THEN** the server writes only `[ui.dictionary]` and writes no `ui.nav_panel` or `[ui.panels]` keys
