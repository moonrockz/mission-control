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
The contracts SHALL list the commands as a tree covering the `kb`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`, `tool`, `decision`, `attest`, `release`, and `flag` nouns, the `desktop` command with `install` and `update`, and the single commands `web`, `token`, `status`, `stop`, `serve`, `mcp`, `doctor`, `dry`, `help`, and `version`.

#### Scenario: Help lists the nouns
- **WHEN** the CLI prints its help text
- **THEN** the text lists `kb`, `config`, `project`, `workspace`, `run`, `product`, `dictionary`, `agent`, `tool`, `decision`, `attest`, `release`, `flag`, `web`, `token`, `desktop`, `status`, `stop`, `serve`, `mcp`, `doctor`, `dry`, `help` and `version`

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
- **WHEN** a caller parses the command paths `product list`, `product create`, `product update`, `product archive`, `product restore`, `product bin`, `product trash`, and `product purge`
- **THEN** the Proton IDs are `mission-control.product.list`, `mission-control.product.create`, `mission-control.product.update`, `mission-control.product.archive`, `mission-control.product.restore`, `mission-control.product.bin`, `mission-control.product.trash`, and `mission-control.product.purge`

#### Scenario: Token command
- **WHEN** a caller parses the command path `token`
- **THEN** the result has the CLI path `token` and the Proton ID `mission-control.token`

#### Scenario: Dictionary commands
- **WHEN** a caller parses the command paths `dictionary show`, `dictionary add`, `dictionary alias`, `dictionary deprecate`, `dictionary audit` and `dictionary format`
- **THEN** the Proton IDs are `mission-control.dictionary.show`, `mission-control.dictionary.add`, `mission-control.dictionary.alias`, `mission-control.dictionary.deprecate`, `mission-control.dictionary.audit` and `mission-control.dictionary.format`

#### Scenario: Dictionary noun without a verb
- **WHEN** a caller parses the command path `dictionary`
- **THEN** the parse raises the missing verb error with the noun `dictionary`, as it does for `kb`

#### Scenario: Tool commands parse with canonical Proton IDs
- **WHEN** a caller parses the command paths `tool list`, `tool describe`, and `tool call`
- **THEN** their Proton IDs are `mission-control.tool.list`, `mission-control.tool.describe`, and `mission-control.tool.call`

#### Scenario: Tool noun without a verb raises MissingVerb
- **WHEN** a caller parses the command path `tool`
- **THEN** the parse raises the missing verb error with the noun `tool`

#### Scenario: MCP command parses with canonical Proton ID
- **WHEN** a caller parses the command path `mcp`
- **THEN** the result is `Mcp` with CLI path `mcp` and Proton ID `mission-control.mcp`

#### Scenario: Decision commands parse with canonical Proton IDs
- **WHEN** a caller parses the command paths `decision evaluate` and `decision replay`
- **THEN** their Proton IDs are `mission-control.decision.evaluate` and `mission-control.decision.replay`

#### Scenario: Attest, release, and flag commands parse with canonical Proton IDs
- **WHEN** a caller parses `attest record`, `attest verify`, `release promote`, and `flag evaluate`
- **THEN** their Proton IDs are `mission-control.attest.record`, `mission-control.attest.verify`, `mission-control.release.promote`, and `mission-control.flag.evaluate`

### Requirement: Build channel
The contracts SHALL give the channel of the build as a channel value: `dev`, `nightly`, `insiders`, `preview`, or `stable`, each mapped to a `ChannelGrade` (`NonProduction` for `dev`, `nightly`, `insiders`, and `preview`; `Production` for `stable`). The channel of a build from the repository SHALL be `stable`.

#### Scenario: Channel of a release
- **WHEN** a caller asks the contracts for the channel of the build
- **THEN** the value is `stable` with grade `Production`

#### Scenario: Non-production channel values and instance names
- **WHEN** a caller parses `Dev` and `Preview` from JSON and derives their channel grades and default instance names
- **THEN** both map to `NonProduction` with valid instance names `dev` and `preview`

### Requirement: One operation for the UI and the CLI
WHEN the CLI calls an app command, the server SHALL use the same definition, the same checks and the same operation as for a call from the UI.

#### Scenario: Same refusal
- **WHEN** a user adds a path that does not exist in the UI and then with `mission-control project add`
- **THEN** both give the same message

### Requirement: Shared app commands
The contracts SHALL give one typed definition of each command and event that the server and the UI exchange, including workspace inspection and mutation, intent, dictionary, SDLC, product inspection, authoring, and lifecycle, and comments commands plus the `workspaces_changed` event.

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
- **WHEN** the server encodes a `WorkspaceIntent` reply containing live intent items, reading packet documents, requirements, tasks, and diagnostics as JSON and the UI decodes it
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
The contracts SHALL define the typed command `read_rule_plan`, taking a workspace and scope and returning either the plan (scope, bundles, policies, rules with steps, findings, and optional declarative definition kind, gate policy, problems, and completeness) or a plan-too-large result, using the union encoding of the coding standards.

#### Scenario: Rule plan reply round-trip
- **WHEN** the server encodes a reply with three policies, a rule with a refused replacement, a rule with two findings, a problem and an incomplete result, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

### Requirement: Rule definition command
The contracts SHALL define the command `read_rule_definition` with a workspace and a discriminated rule or gate target, returning `Source`, `BuiltInEngine`, `NotFound`, or `Unavailable`, registered in `tool_registry` as `ReadOnly`, `WorkspaceScoped`, and `HostedAndExternal`.

#### Scenario: Rule definition request and reply round-trip
- **WHEN** a caller encodes a `read_rule_definition` request for a rule or gate target and the server encodes a `Source`, `BuiltInEngine`, `NotFound`, or `Unavailable` reply
- **THEN** decoding restores an equal value and rejects blank targets, control characters, non-positive start lines, and inverted line spans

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
The contracts SHALL give one typed definition of the command `list_runs`, which takes a project ID and returns repository-wide runs of that project or the reason that they are unavailable.

#### Scenario: Runs reply round-trip
- **WHEN** the server encodes a `list_runs` reply, available or unavailable, as JSON and the UI decodes it
- **THEN** the decoded value equals the server value

#### Scenario: One definition for the UI and the CLI
- **WHEN** the UI and the CLI explicitly request repository activity for the same project at the same time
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

### Requirement: Wire form of the role of a requirements specification
The contracts SHALL encode the role of a requirements specification as the wrapper object `{"RequirementsSpecification": "Proposed"}` or `{"RequirementsSpecification": "Current"}`. IF the JSON of a role is the string `SpecDelta` or the string `MainSpec`, THEN the contracts SHALL fail the decode with an error that names that string.

#### Scenario: Round trip of the two baselines
- **WHEN** the server encodes a reading packet document with the role of a requirements specification and the baseline `Proposed`, and a second document with the baseline `Current`, and the UI decodes them
- **THEN** the JSON of the roles is `{"RequirementsSpecification":"Proposed"}` and `{"RequirementsSpecification":"Current"}`, and each decoded value equals the server value

#### Scenario: Role string of an earlier version
- **WHEN** a client decodes a reading packet document whose role is the string `SpecDelta`
- **THEN** the decode fails with an error that names `SpecDelta`

### Requirement: Wire form of the change of a requirement
The contracts SHALL encode the change of a requirement as the member `change`: the string `Added`, `Modified` or `Removed`, or the wrapper object `{"Renamed": {"from": <earlier title>}}`. The contracts SHALL write no member `change` for a requirement that has no change, and SHALL read a requirement without that member, or with the value `null`, as a requirement that has no change. The contracts SHALL write no member `kind` for a requirement.

#### Scenario: Modified requirement
- **WHEN** the server encodes the requirement `Score floor` with the change `Modified` and no scenario
- **THEN** the JSON has the members `change` with the value `Modified`, `title`, `text` and `scenarios`, and no member `kind`

#### Scenario: Requirement without a change
- **WHEN** the server encodes a requirement that has no change, and the UI decodes it
- **THEN** the JSON has no member `change`, and the decoded requirement has no change

#### Scenario: Null change
- **WHEN** a client decodes a requirement whose member `change` is `null`
- **THEN** the decoded requirement has no change

#### Scenario: Renamed requirement
- **WHEN** the server encodes the requirement `Score floor` with the change `Renamed` and the earlier title `Minimum score`, and the UI decodes it
- **THEN** the member `change` of the JSON is `{"Renamed":{"from":"Minimum score"}}`, and the decoded value equals the server value

#### Scenario: Renamed string of an earlier version
- **WHEN** a client decodes a requirement whose member `change` is the string `Renamed`
- **THEN** the decode fails with an error that names `Renamed`

### Requirement: Member kind of an earlier version
IF the JSON of a requirement has the member `kind`, THEN the contracts SHALL fail the decode with an error that names the member `kind` and the member `change`.

#### Scenario: Requirement of an earlier version
- **WHEN** a client decodes a requirement with the member `kind` and the value `Modified`, and no member `change`
- **THEN** the decode fails with an error that names `kind` and `change`, and the client gets no requirement without a change

#### Scenario: Requirement in a reading packet document
- **WHEN** a client decodes a reading packet document that has one requirement with the member `kind`
- **THEN** the decode of the document fails with an error that names `kind`

### Requirement: Effective workflow on the wire
The contracts SHALL give each `WorkspaceSdlc` reply one effective workflow, with its name, its title, its score floor, its stages in the order of the definition, its transitions, its gates and its problems. Each stage SHALL have its identifier, its label, the fact whether it is on, its mark `overridable`, its merge steps, and the entries of its required kinds and of its produced kinds. The score floor SHALL have its value, its mark and its merge steps.

#### Scenario: Effective workflow round-trip
- **WHEN** the server encodes a `WorkspaceSdlc` reply whose effective workflow has six stages, one stage that is off, five transitions, five gates and one problem, and the UI decodes it
- **THEN** the decoded value is equal to the value that the server had

#### Scenario: Reply of the release before this change
- **WHEN** a caller decodes a `WorkspaceSdlc` reply without an effective workflow, as the release before this change writes it
- **THEN** JSON decoding fails with a validation error

#### Scenario: Reply to a save of the workflow settings
- **WHEN** the server encodes the reply of `save_workspace_workflow`
- **THEN** the reply has an effective workflow in the same form as the reply of `evaluate_workspace_sdlc`

### Requirement: Contract entries on the wire
The contracts SHALL give each entry of a contract on the wire with its artifact kind, which has the IRI and the label of the kind, with its producer when the entry has one, with its mark `overridable`, with the fact whether it is waived, and with its merge steps. The contracts SHALL write a producer as the text of the OKF actor.

#### Scenario: Entry with a producer
- **WHEN** the server encodes the entry `security-sign-off` with the producer team `security`, without the mark and with one step of the preset layer
- **THEN** the JSON of the entry has `"artifact_kind":{"iri":"https://mission-control.local/ns/artifact-kind#security-sign-off","label":"Security sign off"}`, `"producer":"team:security"`, `"overridable":false` and `"waived":false`

#### Scenario: Entry without a producer
- **WHEN** the server encodes an entry that has no producer
- **THEN** the JSON of the entry has no producer, and the UI decodes an entry without a producer

### Requirement: Merge steps on the wire
The contracts SHALL write each merge step with its layer, its source, its change and its result. The layer SHALL be a union of `Preset`, `PolicyRoot` and `Workspace`. The source SHALL be a union of `BuiltIn` with the name of a pack, `PackFile` with a workspace path, and `Setting` with a file and a key. The result SHALL be a union of `Applied`, `Refused` with a reason and `NotApplied` with a reason. The contracts SHALL write each of these unions in the union encoding of the coding standards.

#### Scenario: Step of a refused setting
- **WHEN** the server encodes the step of the setting `min_scorecard` of `.mission-control/workflow.toml` that gives the score floor 60 and that the merge refused because the score floor is not overridable
- **THEN** the JSON is `{"layer":"Workspace","source":{"Setting":{"file":".mission-control/workflow.toml","key":"min_scorecard"}},"change":{"ScoreFloorSet":60},"result":{"Refused":"NotOverridable"}}`

#### Scenario: Step of a built-in pack
- **WHEN** the server encodes the step with which the pack `openspec-sdlc-v1` defines an entry
- **THEN** the JSON is `{"layer":"Preset","source":{"BuiltIn":"openspec-sdlc-v1"},"change":"Defined","result":"Applied"}`

#### Scenario: Step with a tag field
- **WHEN** a caller decodes a step whose source is `{"kind":"setting","file":".mission-control/workflow.toml","key":"min_scorecard"}`
- **THEN** JSON decoding fails with a JSON decode error

### Requirement: Changes and reasons of a merge step on the wire
The contracts SHALL write the change of a merge step as a union of `Defined`, `EntryAdded`, `ProducerSet` with the text of the producer, `Waived`, `ScoreFloorSet` with the value, `StageTurnedOn`, `StageTurnedOff` and `MarkSet` with the mark. The contracts SHALL write the reason of a refused step as a union of `NotOverridable`, `MarkNotPermitted` and `InitialStage`, and the reason of a step that is not applied as `SameValue`.

#### Scenario: Refused mark of the workspace layer
- **WHEN** the server encodes the step of a workspace pack that gives an entry the mark `overridable` and that the merge refused
- **THEN** the JSON of the step has `"change":{"MarkSet":true}` and `"result":{"Refused":"MarkNotPermitted"}`

#### Scenario: Setting with the same value
- **WHEN** the server encodes the step of the setting `min_scorecard` that gives the score floor that the workflow already has
- **THEN** the JSON of the step has `"result":{"NotApplied":"SameValue"}`

#### Scenario: Change that is not known
- **WHEN** a caller decodes a step with `"change":"Removed"`
- **THEN** JSON decoding fails with a validation error

### Requirement: Problems of an effective workflow on the wire
The contracts SHALL give each problem of an effective workflow one code and one message. The code SHALL be a union of `OverrideRefused`, `ChangeRefused`, `ChangeNotApplied`, `NameConflict`, `NotUsable`, `PolicyNotApplied` and `PackInvalid`. The contracts SHALL give with a problem the source of the change when the problem has one. IF a problem has a code that is not one of these, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Problems round-trip
- **WHEN** the server encodes an effective workflow with one problem of each code, and the UI decodes it
- **THEN** each decoded problem has the code, the message and the source that the server gave

#### Scenario: Problem code that is not known
- **WHEN** a caller decodes an effective workflow in which a problem has the code `Other`
- **THEN** JSON decoding fails with a validation error

### Requirement: Contract of an item on the wire
The contracts SHALL give each item evaluation of a `WorkspaceSdlc` reply the contract of the stage of the item, as a union of `StageNotInWorkflow` and `Evaluated`, which has the status entries of the required kinds and of the produced kinds. Each status entry SHALL have the artifact kind, the status as a union of `Present`, `Stale`, `Missing` and `NotTracked`, and the artifacts that count for the entry.

#### Scenario: Evaluated contract
- **WHEN** the server encodes the contract of an item whose one required kind `proposal` is present with the file `openspec/changes/add-status/proposal.md` and the built-in origin, and that has no produced kind
- **THEN** the JSON is `{"Evaluated":{"requires":[{"artifact_kind":{"iri":"https://mission-control.local/ns/artifact-kind#proposal","label":"Proposal"},"status":"Present","artifacts":[{"iri":"https://mission-control.local/files/workspace/openspec/changes/add-status/proposal.md","path":"openspec/changes/add-status/proposal.md","origin":"BuiltIn"}]}],"produces":[]}}`

#### Scenario: Stage that the workflow does not have
- **WHEN** the server encodes the contract of an item whose stage the effective workflow does not have
- **THEN** the JSON is the string `"StageNotInWorkflow"`

### Requirement: Detail of a status entry on the wire
WHEN the evaluation gives a detail for a status entry, the contracts SHALL write the detail as the union case `ProducerExpected` with the text of the expected producer. IF a status entry has a detail and a status that is not `Missing`, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Missing entry with an expected producer
- **WHEN** the server encodes a status entry of the kind `security-sign-off` with the status `missing` and the expected producer `team:security`
- **THEN** the JSON of the entry has `"status":"Missing"`, `"artifacts":[]` and `"detail":{"ProducerExpected":"team:security"}`

#### Scenario: Status entry without a detail
- **WHEN** the server encodes a status entry that has no detail
- **THEN** the JSON of the entry has no detail, and the UI decodes an entry without a detail

#### Scenario: Detail with a status that is not missing
- **WHEN** a caller decodes a status entry with `"status":"Present"` and `"detail":{"ProducerExpected":"team:security"}`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Item evaluation of the release before this change
- **WHEN** a caller decodes an item evaluation without a contract, as the release before this change writes it
- **THEN** JSON decoding fails with a validation error

### Requirement: Artifacts of a status entry on the wire
The contracts SHALL give each artifact of a status entry with its IRI, with its workspace path when it is a file of the workspace, and with the origin of its fact in the form of the requirement `Fact origin on the wire`. IF an artifact has an IRI that is not an absolute IRI, or an origin that is not valid, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Artifact that is not a file of the workspace
- **WHEN** the server encodes an artifact with the IRI `https://example.org/pull/12`, no workspace path and the origin of the policy root
- **THEN** the JSON is `{"iri":"https://example.org/pull/12","origin":"PolicyRoot"}`, and the UI decodes an artifact without a path

#### Scenario: Origin that is not valid
- **WHEN** a caller decodes an artifact with `"origin":"Adapter"`
- **THEN** JSON decoding fails with a validation error

### Requirement: Validation of an effective workflow on decode
IF an effective workflow on the wire has a name or a stage identifier that is not a valid name of `okf/workflow-packs`, two stages with one identifier, a score floor that is not from 0 through 100, a transition with an end that is not a stage of the workflow, or an artifact kind whose IRI is not an absolute IRI, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Transition to a stage that the workflow does not have
- **WHEN** a caller decodes an effective workflow with the stages `explore` and `propose` and a transition from `propose` to `review`
- **THEN** JSON decoding fails with a validation error

#### Scenario: Score floor out of range
- **WHEN** a caller decodes an effective workflow with the score floor 150
- **THEN** JSON decoding fails with a validation error

#### Scenario: Kind that is not an IRI
- **WHEN** a caller decodes a contract entry whose artifact kind has the IRI `task list`
- **THEN** JSON decoding fails with a validation error

### Requirement: Workspace problems command
The contracts SHALL give one typed definition of the command `list_workspace_problems`, of its request with the workspace, and of its reply with the problems, the numbers of errors, warnings and infos, and the number of omitted problems. The contracts SHALL name the command in the list of the server commands. Each problem SHALL have a severity, a source, a subject, an optional line and a message.

#### Scenario: Problems reply round-trip
- **WHEN** the server encodes a reply with a `Warning` of the rule `openspec-requirement-not-ears` for a document on line 14, an `Error` of the rule plan for the configuration file `mission-control.toml` and a `Warning` of the Prose Term Audit with no line, as JSON, and the UI decodes it
- **THEN** the decoded value equals the server value, and only the first problem has a line

#### Scenario: Empty reply
- **WHEN** the server encodes a reply with no problem, the numbers 0, 0 and 0, and 0 omitted problems
- **THEN** the decoded value equals the server value

### Requirement: Problem source and subject on the wire
The contracts SHALL write the source of a problem as one case of a discriminated union: a rule with its name, the rule plan, the configuration, the Prose Term Audit, or a workflow problem with its code. The contracts SHALL write the subject of a problem with the subject kinds of a rule finding. The contracts SHALL write the severity of a problem as `Error`, `Warning` or `Info`.

#### Scenario: JSON of each source
- **WHEN** the contracts encode the sources of a rule finding of `link-broken`, a rule plan problem, a configuration problem, a Prose Term Audit finding and a workflow problem with the code `NotUsable`
- **THEN** the JSON values are `{"Rule":{"rule":"link-broken"}}`, `"RulePlan"`, `"Configuration"`, `"TermAudit"` and `{"Workflow":{"code":"NotUsable"}}`, and no value has a `kind` field

#### Scenario: Subject of a configuration problem
- **WHEN** the contracts encode a problem whose subject is the configuration file `mission-control.toml`
- **THEN** the JSON of the subject is `{"Configuration":{"path":"mission-control.toml"}}`

#### Scenario: Source that is not known
- **WHEN** a caller decodes a problem with the source `"Lint"`
- **THEN** JSON decoding fails with a validation error

### Requirement: Valid problems reply
IF a problems reply has more than 1,000 problems, a line that is less than 1, a number that is less than 0, or a message that is longer than 4,096 bytes in UTF-8, THEN the JSON decoder of the contracts SHALL fail with a validation error.

#### Scenario: Line zero
- **WHEN** a caller decodes a reply in which a problem has the line 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Message that is too long
- **WHEN** a caller decodes a reply in which a problem has a message of 4,097 bytes
- **THEN** JSON decoding fails with a validation error

#### Scenario: Reply at the limit
- **WHEN** a caller decodes a reply with 1,000 problems (40 errors, 900 warnings and 60 infos), 240 omitted problems, and the numbers 40, 900 and 300
- **THEN** the decoded reply has 1,000 problems and 240 omitted problems

### Requirement: Counts of a problems reply
IF a problems reply has omitted problems and fewer than 1,000 problems, a number for a severity that is less than the number of its problems of that severity, numbers whose sum is not the number of its problems plus the number of omitted problems, or a problem of a lower severity while it omits a problem of a higher severity, THEN the JSON decoder of the contracts SHALL fail with a validation error. The decoder SHALL calculate the sums in 64 bits.

#### Scenario: Counts that do not agree
- **WHEN** a caller decodes a reply with two problems, 0 omitted problems, and the numbers 1, 0 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Omitted problems below the limit
- **WHEN** a caller decodes a reply with no problem, 5 omitted problems, and the numbers 5, 0 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Counts that contradict the problems
- **WHEN** a caller decodes a reply with two `Error` problems, 0 omitted problems, and the numbers 0, 2 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Omitted error with a warning in the reply
- **WHEN** a caller decodes a reply with 100 `Error` and 900 `Warning` problems, 10 omitted problems, and the numbers 110, 900 and 0
- **THEN** JSON decoding fails with a validation error

#### Scenario: Sum that does not fit in 32 bits
- **WHEN** a caller decodes a reply with no problem, 0 omitted problems, and the numbers 2,147,483,647, 2,147,483,647 and 2
- **THEN** JSON decoding fails with a validation error

### Requirement: Group help forms
The contracts SHALL recognize `<group> help`, `<group> --help`, `<group> -h`, and `help <group>` for every noun command group, and `help <command>` for every full command path, returning a typed help target so the CLI prints usage to standard output and exits with 0. IF a help target is unknown, THEN the contracts SHALL raise an unknown command error so the CLI exits with 2.

#### Scenario: Group help subcommand
- **WHEN** a user runs `mission-control kb help` or `mission-control project help`
- **THEN** the CLI prints the usage of that command group to standard output and exits with 0

#### Scenario: Group help flag
- **WHEN** a user runs `mission-control kb --help` or `mission-control kb -h`
- **THEN** the CLI prints the usage of the `kb` command group to standard output and exits with 0

#### Scenario: Nested group help
- **WHEN** a user runs `mission-control kb rules help` or `mission-control help kb rules`
- **THEN** the CLI prints the usage of `kb rules` to standard output and exits with 0

#### Scenario: Help followed by a command group or full command
- **WHEN** a user runs `mission-control help kb`, `mission-control help kb validate`, or `mission-control help desktop`
- **THEN** the CLI prints the usage of `kb`, `kb validate`, or `desktop` to standard output and exits with 0

#### Scenario: Desktop folder argument stays unchanged
- **WHEN** a caller parses `desktop help`
- **THEN** the result is `Desktop(Open)` with folder argument `help`, while `desktop --help` prints desktop usage and exits with 0

#### Scenario: Bare group remains a usage error
- **WHEN** a user runs `mission-control kb` with no verb and no help flag
- **THEN** the CLI prints the usage of `kb` to standard error and exits with 2

#### Scenario: Unknown help target
- **WHEN** a user runs `mission-control help nope`
- **THEN** the CLI reports an unknown command error naming `nope` on standard error and exits with 2

### Requirement: Product authoring and lifecycle command contracts
The contracts SHALL define typed DTOs and constructor-wrapper JSON codecs for `preview_product_draft`, `save_product_resource`, `archive_product_resource`, `restore_product_resource`, `bin_product_resource`, and `purge_product_trash`, and SHALL decode legacy `ProductsReport`, `DeclaredProduct`, and `DeclaredComponent` JSON payloads that omit the new optional fields.

#### Scenario: Authoring and lifecycle payloads round-trip with union encoding
- **WHEN** a client encodes `SaveProductResourceRequest`, `ArchiveProductResourceRequest`, `RestoreProductResourceRequest`, `BinProductResourceRequest`, `PurgeProductTrashRequest`, and each variant of `ProductMutationReply` as JSON and the server decodes them
- **THEN** every decoded value equals its original value and every union uses constructor-wrapper or bare string encoding with no `"kind"` or `"type"` discriminator field

#### Scenario: Legacy ProductsReport JSON decodes with empty defaults
- **WHEN** a client decodes a `ProductsReport` JSON payload from an older server that omits `archived_products`, `archived_components`, `trashed_items`, `writable_bundles`, and `document_fingerprint`
- **THEN** decoding succeeds with empty lists for the new arrays and `None` for `document_fingerprint`

### Requirement: Session labels for history
The contracts SHALL allow a session summary to carry an optional short target label that identifies a file, finding or dictionary graph without including prompt text.

#### Scenario: Existing summary
- **WHEN** a client reads a session summary without a target label
- **THEN** the client can still display the action and session identifier

### Requirement: Optional model and effort choices
The contracts SHALL accept optional model and effort overrides on both `start_agent_session` and `send_agent_turn`, treat absent or null overrides as defaults and reject malformed choices. The contracts SHALL allow provider replies to supply model suggestions with supported effort levels and the levels for the provider default.

#### Scenario: Older clients and providers
- **WHEN** a decoder receives a start request with only a model override, a follow-up without overrides or a provider reply without options
- **THEN** the start keeps its model, the follow-up uses defaults and the provider offers no explicit effort levels

#### Scenario: Round trip and reject unknown input
- **WHEN** the codecs run on native, JS, wasm and wasm-gc
- **THEN** model identifiers and the effort values `Low`, `Medium` and `High` round trip on both requests and in provider options
- **AND** a request with an unknown effort value fails to decode

### Requirement: Registered activity query
WHEN a client calls `list_tracked_runs` with a project ID, the server SHALL return the runs associated with its registrations or a reason for unavailability. WHEN there are no eligible branches, the server SHALL return an empty tracked result without requiring a base reference. The contracts SHALL keep the project ID argument and repository-wide behavior of `list_runs`.

#### Scenario: Both scopes coexist
- **WHEN** the project has registered branch A and unregistered branch B and each has an active run
- **THEN** the tracked reply contains A and the existing list_runs reply contains A and B

### Requirement: Typed registration and discovery commands
WHEN a client requests checkout choices, a pending legacy selection, launch resolution, path binding, existing-branch checkout, selection confirmation or forgetting, the server SHALL use typed contract commands with one matching internal Tool Registry entry each. The server SHALL classify discovery and resolution as reads and registration changes as mutations and SHALL NOT expose the new commands to hosted or external tools.

#### Scenario: Read-only discovery
- **WHEN** a user requests checkout choices and cancels
- **THEN** no registration, timestamp, project file or Git reference changes

#### Scenario: Existing branch has a distinct request
- **WHEN** a user selects an existing branch without a checkout
- **THEN** the client sends `bind_existing_branch` with the project, local branch, expected tip and destination and cannot fall back to `create_workspace`

#### Scenario: Contract parity
- **WHEN** the contracts encode and decode each new request and success or refusal reply including an empty tracked result
- **THEN** each value survives the round trip and every new command including list_tracked_runs has exactly one internal registry entry

### Requirement: Product form start and result contract
WHEN a caller uses `start_agent_session` for `AssistForm`, the contracts SHALL carry a versioned product form target with workspace, draft identity and revision, create or edit baseline, visible field values, deliberate clears and requested replacements, and expose a versioned, server-verified outcome on the corresponding completed turn.

#### Scenario: Typed round trip
- **WHEN** a client exchanges a create form or a sparse update with an expected fingerprint and reads the resulting session
- **THEN** all four targets preserve the constructor wrappers, Unicode values, revision, binding and distinctions between unchanged, cleared and requested fields
- **AND** the outcome distinguishes reviewable suggestions with source references, omissions and findings from no suggestions, missing input and refusal

#### Scenario: Old sessions and unsupported versions
- **WHEN** an older request or session lacks form fields
- **THEN** it retains its previous meaning
- **AND** an unsupported form version grants no ability to use a result

### Requirement: Bound assist retries and durable history
WHEN a form start supplies a client request ID, the server SHALL bind retries to the original input, preserve a single logical session across retries and prevent a different input from receiving the original result as its own.

#### Scenario: Connection lost during start
- **WHEN** concurrent identical starts or a retry after restart use the same request ID
- **THEN** they identify the same session and turn without a second provider invocation
- **AND** reusing that ID with another draft revision or requested field set fails

#### Scenario: Reading history
- **WHEN** a caller reads a completed form session after restart
- **THEN** the committed outcome remains associated with the original workspace, session, turn and draft revision
- **AND** neither the full start target nor the assembled evidence packet is stored as the session subject or user prompt

### Requirement: Conditional preview of selected values
WHEN a product preview request carries an assist precondition, the server SHALL require the original workspace binding and unchanged target state before returning a usable preview, with existing behavior preserved for ordinary previews.

#### Scenario: The selected fields change the destination
- **WHEN** a user excludes a proposed title that would have selected another bundle
- **THEN** the precondition applies to the actual selected destination including bundle existence, bootstrap state and document path

#### Scenario: A file changes during review
- **WHEN** the edited file changes or a creation path becomes occupied between the first preview and confirmation
- **THEN** the conditional preview reports a conflict and the user can refresh without changing the draft

### Requirement: Shared review routing and response commands
The shared app commands SHALL declare `list_workspace_reviews` and `submit_review_response` (returning `Accepted`, `Duplicate`, `StaleRevision`, `IdempotencyConflict`, `AuthorityDenied`, or `Unavailable`) with deterministic constructor-wrapper JSON codecs across all four compilation targets.

#### Scenario: Review contract commands round-trip JSON deterministically
- **WHEN** a caller serializes and deserializes `WorkspaceReviewsReport` and every variant of `SubmitReviewResponseReply`
- **THEN** every field, role, status, and history entry round-trips identically across all compilation targets

### Requirement: Shared workspace decision command and mutually exclusive CLI input modes
The shared app contracts SHALL declare `read_workspace_decision` (`WorkspaceRef -> WorkspaceDecisionReport`, carrying per-item decisions and workspace fallback replay) with deterministic constructor-wrapper JSON codecs across all four targets. The CLI SHALL treat `--workspace` (calling `read_workspace_decision` without reading stdin) and `--stdin` on `decision evaluate` as mutually exclusive.

#### Scenario: WorkspaceDecisionReport round-trips JSON deterministically
- **WHEN** a caller serializes and deserializes `WorkspaceDecisionReport` containing per-item Rego replay evidence, DRY findings, snapshot snippets, and rubric contributions
- **THEN** every field round-trips identically across all compilation targets

#### Scenario: Decision evaluate with --workspace never reads stdin
- **WHEN** a caller invokes `mission-control decision evaluate --workspace main`
- **THEN** the CLI calls `read_workspace_decision` without reading standard input, and passing both `--workspace` and `--stdin` exits with usage error code `2`

### Requirement: Rule selection in the plan
The server SHALL include the effective selection and its layer history in `read_rule_plan`.

#### Scenario: No settings
- **WHEN** no layer sets a scope
- **THEN** the reply indicates all targets and no exclusions

### Requirement: Read workspace source
WHEN an authorized client invokes `read_workspace_source` with a workspace reference and relative file path, the server SHALL return text only for a permitted regular UTF-8 file without NUL inside that workspace, up to the smaller of the workspace text limit and 1048576 bytes. IF access, containment, type, encoding or size checks fail, THEN the server SHALL return a refusal without file contents.

#### Scenario: Outside link
- **WHEN** the path resolves outside the workspace
- **THEN** the server refuses the request without reading the file

#### Scenario: Oversize file
- **WHEN** the file exceeds the limit by one byte
- **THEN** the server returns no partial text

### Requirement: Session provenance summary contract
The contracts SHALL allow `AgentSessionSummaryDto` to carry an optional `provenance` summary (`model_id`, strict constructor-wrapper `AgentContextPreparationDto`, and optional `supervisor`) with zero private reasoning or restricted evidence fields, and SHALL allow live `AgentSessionEventPayload::ProvenanceRecorded` updates while keeping CLI JSONL `v: "0.1.0"` output unchanged.

#### Scenario: Round trip and strict decoding across all targets
- **WHEN** `AgentSessionSummaryDto`, `AgentSessionDetailDto`, and `ProvenanceRecorded` with `FreshContext`, `InheritedContext(parent_session=Some(_))`, `InheritedContext(parent_session=None)`, and `UnknownContext` encode and decode on native, JS, wasm, and wasm-gc
- **THEN** every decoded value equals its original value using constructor-wrapper or bare string encoding with no `"kind"` or `"type"` discriminator field
- **AND** ambiguous multi-key objects, unknown variants, and blank `proof_ref` strings fail to decode

#### Scenario: Older payloads omit provenance and CLI JSONL stays stable
- **WHEN** a decoder receives an `AgentSessionSummaryDto` JSON payload that omits `"provenance"` or sets it to `null`
- **THEN** decoding succeeds with `provenance: None`
- **AND** `AgentSessionSummaryDto::cli_json` omits `provenance` and `target_label`

#### Scenario: Reasoning text and restricted references excluded
- **WHEN** `AgentSessionProvenanceDto` encodes to JSON
- **THEN** the object contains only `model_id`, `context_preparation`, and optional `supervisor` and never contains private reasoning text or `restricted_evidence_refs`

### Requirement: Form assist target label summary
The contracts SHALL allow `AgentSessionSummaryDto.target_label` to carry a bounded short structural label for `AssistForm` sessions derived solely from create mode and resource kind or from a verified stored edit identity, without including unsaved draft values, placement inputs, or prompt text.

#### Scenario: Legacy form session without label
- **WHEN** a client reads a completed `AssistForm` session started before target labels were recorded
- **THEN** `target_label` decodes as `None` and the client falls back to the action name and session identifier

### Requirement: Local process activity contract

WHEN an authenticated view invokes `list_process_activity`, the server SHALL return a typed, bounded snapshot of the current server's supervised activity with role, runtime, state, available PID, timing and workload data. The server SHALL exclude paths, raw workspace identifiers, arguments, environment, requests, output, failure text and credentials from the snapshot.

#### Scenario: Elastic observation round trip

- **WHEN** the server encodes an elastic pool with a revision, admission counters and unavailable CPU and RSS data
- **THEN** the decoded snapshot preserves the counters and distinguishes missing values from zero

#### Scenario: Sensitive input

- **WHEN** an operation contains sensitive paths or request fields
- **THEN** the snapshot identifies work by operation, priority and opaque workspace reference only
