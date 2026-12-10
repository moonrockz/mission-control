# Design

## Context

See [proposal.md](proposal.md) for motivation and scope.

Mission Control is a MoonBit monorepo (pre-1.0; `0.8.0` when this change was written, `0.12.0` when it was rebased onto `main` on 2026-12-09) built across four targets (`wasm`, `wasm-gc`, `js`, `native`; `apps/web` is `js`-only). Four surfaces share one wire contract package (`pkgs/contracts/app`):

- `pkgs/server` handles SignalR hub RPC commands, broadcasts events, and serves HTTP control routes (`/control/call`, `/control/link`, `/control/code`, `/control/status`).
- `apps/web` is a Rabbita web UI that calls `@proton_client.Client` using `@app.*` typed commands and events. It has zero hand-written JSON decoders for contract types. Its compiled JavaScript bundle is embedded directly into `pkgs/server/ui/bundle.mbt` via `mise run web:bundle`.
- `apps/cli` calls the server via `@server.RunningServer::call` and writes versioned JSONL records (`apps/cli/output`) validated against draft-07 JSON Schemas (`apps/cli/schemas/**`) by `tests/cli-laws/schema_wbtest.mbt`.
- `apps/desktop-host` is a native Proton shell that imports `pkgs/contracts/app` and `pkgs/server` directly, embeds the same server and web UI bundle, and has zero hand-written JSON decoders.

Today, hand-written union codecs in `pkgs/contracts/app` and `apps/cli/output` emit flat objects with `"kind"`, `"state"`, or `"limit_kind"` discriminator fields and lower-case unit enum strings. This design defines the wrapper-object migration across the monorepo, classifies every `"kind"` occurrence, and plans a clean lockstep cutover.

## Goals / Non-Goals

**Goals:**

- Migrate every in-scope discriminated union JSON codec to the wrapper form defined by the union encoding rule in `CODING_STANDARDS.md`.
- Keep JSON wire encodings strictly decoupled from TOML/YAML user configuration formats, HTTP URL query parameters, and UI display labels.
- Preserve strict draft-07 JSON Schema validation for CLI JSONL output by advancing compatibility lines and extending the schema validator to support `oneOf`.
- Enforce both lossless round-trip laws and explicit refusal of legacy discriminator-tagged forms across all four MoonBit targets.

**Non-Goals:**

- Changing user-authored TOML/YAML files (`mission-control.toml`, `mission-control.local.toml`, `projects.toml`) or `cli/configuration` keys.
- Changing external-format JSON emitters (OPA Rego input in `pkgs/okf/packs/rego_input.mbt`, W3C JSON-LD in `pkgs/rdf/jsonld.mbt` and `apps/web/state/mockup.mbt`, OPA Rego AST JSON in `pkgs/rego/builtins/rand_uuid_template.mbt`).
- Supporting a long-lived dual-format RPC or JSONL transition period before 1.0.

## Decisions

### WIRE-1. Wrapper-object JSON grammar and shared codec helpers

Every discriminated union JSON codec follows one mechanical grammar derived directly from the MoonBit `enum` declaration:

1. **No-payload variant** (`Unversioned`, `Archived`, `Desktop`): encodes as a JSON string equal to the exact MoonBit constructor name (`"Unversioned"`, `"Archived"`, `"Desktop"`).
2. **Single positional payload variant** (`Populated(WorkspaceSet)`, `Subpath(TreePath)`, `Failed(String)`): encodes as a single-key JSON object whose key is the exact constructor name and whose value is the encoded inner payload directly (`{"Populated":{...}}`, `{"Subpath":"openspec"}`, `{"Failed":"boom"}`).
3. **Labelled-field payload variant** (`OnLine(line~ : LineName, revision~ : RevisionId)`, `Okf(version~ : String)`): encodes as a single-key JSON object whose key is the exact constructor name and whose value is a JSON object with those field names (`{"OnLine":{"line":"main","revision":"..."}}`, `{"Okf":{"version":"0.3"}}`).
4. **Strict decoding**: a union decoder inspects the JSON tag first:
   - If the value is `Json::String(name)`, match only payloadless constructors with that exact name.
   - If the value is `Json::Object(map)`, require `map.length() == 1`, take its sole `(key, payload)` pair, and match only payload-carrying constructors with that exact key. Advance `@json.DecodeContext` with `path.add_key(key)` before decoding `payload`.
   - Reject any object with 0 keys or more than 1 key (which automatically refuses legacy `{"kind":"on_line","line":"main",...}` and `{"state":"running",...}` objects), and reject any legacy single-key object such as `{"kind":"unversioned"}` or `{"state":"silent"}` because `"kind"` and `"state"` are not constructor names.

Worked example tracing `SourceProblem::DiscoveryLimitReached`:

- **Old wire JSON**: `{"kind":"discovery_limit_reached","strategy":"okf-scan","container":{"kind":"workspace"},"limit":32,"limit_kind":"depth"}`
- **New wire JSON**: `{"DiscoveryLimitReached":{"strategy":"okf-scan","container":"Workspace","limit":{"Depth":32}}}`
- **New CLI JSONL line**: `{"v":"0.3.0","workspace.source.problem":{"workspace":"urn:mc:ws:payments-a1b2c3d4","problem":{"DiscoveryLimitReached":{"strategy":"okf-scan","container":"Workspace","limit":{"Depth":32}}}}}`

To keep all codecs uniform and eliminate hand-written boilerplate, add package-private helpers in `pkgs/contracts/app`:

- `union_variant(name : String, payload : Json) -> Json`
- `expect_union_object(json : Json, path : @json.DecodeContext) -> (String, Json) raise @json.JsonDecodeError`
- `decode_unit_case(json, path, cases, ctor_name)` (replacing `case_of_name` with exact constructor names)

**Alternatives considered:**

- *Wrap single positional payloads in a nested named object (for example `{"Populated":{"set":{...}}}`)*: Rejected because it invents arbitrary wrapper key names (`set`, `mount`, `source`, `id`, `reason`, `message`) that do not exist in the MoonBit constructor signature and diverges from the standard wrapper form.
- *Use MoonBit `#derive(ToJson, FromJson)` on enums*: Rejected because MoonBit's derived enum JSON format uses JSON arrays (`["Ctor", payload]`), not wrapper objects (`{"Ctor": payload}`).

#### Complete Verified Inventory

Counts by package (in-scope codecs planned for migration):

| Package | Payload enums | Unit-only enums | Derived `suberror`s | Total types |
| --- | ---: | ---: | ---: | ---: |
| `pkgs/contracts` | 0 | 1 | 0 | 1 |
| `pkgs/contracts/app` | 19 | 28 | 20 | 67 |
| `apps/cli/output` | 3 record schemas bumped (`workspace`, `workspace.source`, `workspace.source.problem`) | 1 record schema bumped (`project`) | 0 | 4 record types |
| `pkgs/server/core` | 2 (`ServerRecord`, `StartFailure` in `server.json`, as `format: 2`) | 0 | 0 | 2 |
| `apps/web` | 0 (uses `pkgs/contracts/app`) | 0 | 0 | 0 |
| `apps/desktop-host` | 0 (uses `pkgs/contracts/app` & `pkgs/server`) | 0 | 0 | 0 |

##### `pkgs/contracts` (`pkgs/contracts/contract.mbt`)

| Type | File | Category | Old JSON form | New JSON form |
| --- | --- | --- | --- | --- |
| `Channel` | `pkgs/contracts/contract.mbt` | Unit enum | `"stable"`, `"insiders"`, `"nightly"` | `"Stable"`, `"Insiders"`, `"Nightly"` |

##### `pkgs/contracts/app` — Payload-carrying discriminated unions (19 types)

| # | Type | File | Old JSON form | New JSON form |
| ---: | --- | --- | --- | --- |
| 1 | `Position` | `pkgs/contracts/app/workspace.mbt` | `{"kind":"unversioned"}`, `{"kind":"unborn","line":...}`, `{"kind":"on_line","line":...,"revision":...}`, `{"kind":"detached","revision":...}` | `"Unversioned"`, `{"Unborn":{"line":...}}`, `{"OnLine":{"line":...,"revision":...}}`, `{"Detached":{"revision":...}}` |
| 2 | `UnavailableReason` | `pkgs/contracts/app/workspace.mbt` | `{"kind":"store_missing"}`, `{"kind":"backend_not_known","backend":...}`, `{"kind":"tool_missing"}`, `{"kind":"timed_out"}`, `{"kind":"failed","message":...}` | `"StoreMissing"`, `{"BackendNotKnown":<BackendId>}`, `"ToolMissing"`, `"TimedOut"`, `{"Failed":<String>}` |
| 3 | `ProjectWorkspaces` | `pkgs/contracts/app/workspace.mbt` | `{"kind":"empty"}`, `{"kind":"populated","set":...}`, `{"kind":"unavailable","reason":...,"remembered":[...]}` | `"Empty"`, `{"Populated":<WorkspaceSet>}`, `{"Unavailable":{"reason":...,"remembered":[...]}}` |
| 4 | `AddedTarget` | `pkgs/contracts/app/workspace.mbt` | `{"kind":"workspace_root","workspace":...}`, `{"kind":"repository_only"}` | `{"WorkspaceRoot":<WorkspaceId>}`, `"RepositoryOnly"` |
| 5 | `BundleKind` | `pkgs/contracts/app/bundles.mbt` | `{"kind":"okf","version":...}`, `{"kind":"folder"}` | `{"Okf":{"version":...}}`, `"Folder"` |
| 6 | `BundleContainer` | `pkgs/contracts/app/bundles.mbt` | `{"kind":"workspace"}`, `{"kind":"mount","source":...}` | `"Workspace"`, `{"Mount":<SourceId>}` |
| 7 | `BundleLocation` | `pkgs/contracts/app/bundles.mbt` | `{"kind":"root"}`, `{"kind":"subpath","path":...}` | `"Root"`, `{"Subpath":<TreePath>}` |
| 8 | `BundleStatus` | `pkgs/contracts/app/bundles.mbt` | `{"kind":"available"}`, `{"kind":"escapes_container"}`, `{"kind":"unavailable","reason":...}` | `"Available"`, `"EscapesContainer"`, `{"Unavailable":<String>}` |
| 9 | `DiscoveryLimit` | `pkgs/contracts/app/bundles.mbt` | Flattened in `SourceProblem` as `"limit":n,"limit_kind":"folders"\|"depth"\|"names"` | `{"Folders":<Int32>}`, `{"Depth":<Int32>}`, `{"Names":<Int32>}` (direct `ToJson`/`FromJson`) |
| 10 | `InTreeLocation` | `pkgs/contracts/app/sources.mbt` | `{"kind":"workspace_root"}`, `{"kind":"subpath","path":...}` | `"WorkspaceRoot"`, `{"Subpath":<TreePath>}` |
| 11 | `InTreeStatus` | `pkgs/contracts/app/sources.mbt` | `{"kind":"available"}`, `{"kind":"escapes_workspace"}`, `{"kind":"unavailable","reason":...}` | `"Available"`, `"EscapesWorkspace"`, `{"Unavailable":<String>}` |
| 12 | `ResolvedMountStatus` | `pkgs/contracts/app/sources.mbt` | `{"kind":"available"}`, `{"kind":"missing"}`, `{"kind":"unavailable","reason":...}` | `"Available"`, `"Missing"`, `{"Unavailable":<String>}` |
| 13 | `MountRefusalReason` | `pkgs/contracts/app/sources.mbt` | `{"kind":"invalid_path","error":{"text":...,"rule":...}}`, `{"kind":"write_access_not_allowed"}`, `{"kind":"escapes_workspace"}`, `{"kind":"shadows_trusted_mount"}`, `{"kind":"unknown_mount_kind","mount_kind":...}`, `{"kind":"invalid_entry","message":...}` | `{"InvalidPath":{"InvalidTreePath":{"text":...,"rule":...}}}`, `"WriteAccessNotAllowed"`, `"EscapesWorkspace"`, `"ShadowsTrustedMount"`, `{"UnknownMountKind":<MountKind>}`, `{"InvalidEntry":<String>}` |
| 14 | `MountedSource` | `pkgs/contracts/app/sources.mbt` | `{"kind":"resolved","mount":...}`, `{"kind":"refused","mount":...}` | `{"Resolved":<ResolvedMount>}`, `{"Refused":<RefusedMount>}` |
| 15 | `WorkspaceSource` | `pkgs/contracts/app/sources.mbt` | `{"kind":"in_tree","source":...}`, `{"kind":"mounted","source":...}`, `{"kind":"bundle","source":...}` | `{"InTree":<InTreeSource>}`, `{"Mounted":<MountedSource>}`, `{"Bundle":<BundleSource>}` |
| 16 | `SourceProblem` | `pkgs/contracts/app/sources.mbt` | `{"kind":"config_read_failed",...}` through `{"kind":"discovery_scope_unreadable",...}` (8 variants, with `"limit"`/`"limit_kind"`) | `{"ConfigReadFailed":{"origin":...,"reason":...}}`, `{"ConfigParseFailed":{"origin":...,"reason":...}}`, `{"ConfigTooLarge":{"origin":...}}`, `{"InvalidMountName":{"origin":...,"name":...,"rule":...}}`, `{"InvalidBundleEntry":{"origin":...,"name":...,"reason":...}}`, `{"InvalidDiscoverySetting":{"origin":...,"key":...,"reason":...}}`, `{"DiscoveryLimitReached":{"strategy":...,"container":...,"limit":<DiscoveryLimit>}}`, `{"DiscoveryScopeUnreadable":{"strategy":...,"container":...,"reason":...}}` |
| 17 | `WireArtifactRole` | `pkgs/contracts/app/intent.mbt` | `{"kind":"proposal"}`, `{"kind":"design"}`, `{"kind":"spec_delta"}`, `{"kind":"tasks"}`, `{"kind":"main_spec"}`, `{"kind":"custom","id":...}` | `"Proposal"`, `"Design"`, `"SpecDelta"`, `"Tasks"`, `"MainSpec"`, `{"Custom":<String>}` |
| 18 | `WireIntentStatus` | `pkgs/contracts/app/intent.mbt` | `{"kind":"active"}`, `{"kind":"ready_to_verify"}`, `{"kind":"archived"}`, `{"kind":"blocked","reason":...}` | `"Active"`, `"ReadyToVerify"`, `"Archived"`, `{"Blocked":<String>}` |
| 19 | `InstanceRuntimeState` | `pkgs/contracts/app/activity.mbt` | `{"state":"running","version":...,"address":...,"total_views":...,"browser_views":...,"desktop_views":...}`, `{"state":"silent"}`, `{"state":"newer_format","format":...}` | `{"Running":{"version":...,"address":...,"total_views":...,"browser_views":...,"desktop_views":...}}`, `"Silent"`, `{"NewerFormat":<Int32>}` |

##### `pkgs/contracts/app` — Unit-only enums (28 types)

| # | Type | File | Old JSON form | New JSON form |
| ---: | --- | --- | --- | --- |
| 1 | `BackendIdRule` | `pkgs/contracts/app/workspace.mbt` | `"length"`, `"first_character"`, `"characters"` | `"Length"`, `"FirstCharacter"`, `"Characters"` |
| 2 | `LineNameRule` | `pkgs/contracts/app/workspace.mbt` | `"empty"`, `"too_long"`, `"whitespace_or_control"` | `"Empty"`, `"TooLong"`, `"WhitespaceOrControl"` |
| 3 | `RevisionIdRule` | `pkgs/contracts/app/workspace.mbt` | `"length"`, `"characters"` | `"Length"`, `"Characters"` |
| 4 | `StrategyIdRule` | `pkgs/contracts/app/bundles.mbt` | `"empty"`, `"too_long"`, `"invalid_char"`, `"invalid_dash"` | `"Empty"`, `"TooLong"`, `"InvalidChar"`, `"InvalidDash"` |
| 5 | `SourceNameRule` | `pkgs/contracts/app/sources.mbt` | `"empty"`, `"too_long"`, `"invalid_start"`, `"invalid_char"` | `"Empty"`, `"TooLong"`, `"InvalidStart"`, `"InvalidChar"` |
| 6 | `OpenIdRule` | `pkgs/contracts/app/sources.mbt` | `"length"`, `"first_character"`, `"characters"` | `"Length"`, `"FirstCharacter"`, `"Characters"` |
| 7 | `TreePathRule` | `pkgs/contracts/app/sources.mbt` | `"empty"`, `"too_long"`, `"control_char"`, `"backslash_not_allowed"`, `"colon_not_allowed"`, `"absolute_path"`, `"empty_segment"`, `"dot_segment"`, `"path_traversal"` | `"Empty"`, `"TooLong"`, `"ControlChar"`, `"BackslashNotAllowed"`, `"ColonNotAllowed"`, `"AbsolutePath"`, `"EmptySegment"`, `"DotSegment"`, `"PathTraversal"` |
| 8 | `SourceRole` | `pkgs/contracts/app/sources.mbt` | `"intent"`, `"knowledge-base"`, `"dictionary"`, `"policy"` | `"Intent"`, `"KnowledgeBase"`, `"Dictionary"`, `"Policy"` |
| 9 | `SourceAccess` | `pkgs/contracts/app/sources.mbt` | `"read-only"`, `"read-write"` | `"ReadOnly"`, `"ReadWrite"` |
| 10 | `TrustTier` | `pkgs/contracts/app/sources.mbt` | `"project_mount"`, `"local_mount"`, `"user_mount"`, `"system_mount"` | `"ProjectMount"`, `"LocalMount"`, `"UserMount"`, `"SystemMount"` |
| 11 | `WireRequirementDeltaKind` | `pkgs/contracts/app/intent.mbt` | `"added"`, `"modified"`, `"removed"`, `"renamed"` | `"Added"`, `"Modified"`, `"Removed"`, `"Renamed"` |
| 12 | `DictionaryTermKind` | `pkgs/contracts/app/dictionary.mbt` | `"concept"`, `"class"`, `"property"` | `"Concept"`, `"Class"`, `"Property"` |
| 13 | `WireKnowledgeDocKind` | `pkgs/contracts/app/knowledge.mbt` | `"root_index"`, `"sub_index"`, `"concept"`, `"log"`, `"document"` | `"RootIndex"`, `"SubIndex"`, `"Concept"`, `"Log"`, `"Document"` |
| 14 | `WireKnowledgeTrustTier` | `pkgs/contracts/app/knowledge.mbt` | `"unverified"`, `"machine_confirmed"`, `"human_reviewed"` | `"Unverified"`, `"MachineConfirmed"`, `"HumanReviewed"` |
| 15 | `Addition` | `pkgs/contracts/app/commands.mbt` | `"new"`, `"already_listed"` | `"New"`, `"AlreadyListed"` |
| 16 | `Surface` | `pkgs/contracts/app/surface.mbt` | `"browser"`, `"desktop"` | `"Browser"`, `"Desktop"` |
| 17 | `SingleLineRule` | `pkgs/contracts/app/project.mbt` | `"empty"`, `"too_long"`, `"padding"`, `"control_character"` | `"Empty"`, `"TooLong"`, `"Padding"`, `"ControlCharacter"` |
| 18 | `UrnRule` | `pkgs/contracts/app/project.mbt` | `"prefix"`, `"length"`, `"first_character"`, `"characters"` | `"Prefix"`, `"Length"`, `"FirstCharacter"`, `"Characters"` |
| 19 | `FolderState` | `pkgs/contracts/app/project.mbt` | `"present"`, `"missing"` | `"Present"`, `"Missing"` |
| 20 | `InstanceNameRule` | `pkgs/contracts/app/instance.mbt` | `"length"`, `"first_character"`, `"characters"` | `"Length"`, `"FirstCharacter"`, `"Characters"` |
| 21 | `DiagnosticSource` | `pkgs/contracts/app/diagnostics.mbt` | `"server_lifecycle"`, `"rpc_command"`, `"server_event"`, `"auth_session"`, `"client_action"`, `"client_connection"` | `"ServerLifecycle"`, `"RpcCommand"`, `"ServerEvent"`, `"AuthSession"`, `"ClientAction"`, `"ClientConnection"` |
| 22 | `DiagnosticSeverity` | `pkgs/contracts/app/diagnostics.mbt` | `"info"`, `"warn"`, `"error"` | `"Info"`, `"Warn"`, `"Error"` |
| 23 | `ConfigFileScope` | `pkgs/contracts/app/config_files.mbt` | `"project"`, `"local-override"`, `"user"`, `"global"` | `"Project"`, `"LocalOverride"`, `"User"`, `"Global"` |
| 24 | `ConfigFileFormat` | `pkgs/contracts/app/config_files.mbt` | `"toml"`, `"yaml"` | `"Toml"`, `"Yaml"` |
| 25 | `DockSlot` | `pkgs/contracts/app/ui_config.mbt` | `"navigation"`, `"inspector"`, `"secondary"` | `"Navigation"`, `"Inspector"`, `"Secondary"` |
| 26 | `NavPanelPlacement` | `pkgs/contracts/app/ui_config.mbt` | `"left-nav"`, `"right-nav"`, `"right-secondary"` | `"LeftNav"`, `"RightNav"`, `"RightSecondary"` |
| 27 | `UiConfigScope` | `pkgs/contracts/app/ui_config.mbt` | `"local-project"`, `"user"`, `"global"` | `"LocalProject"`, `"User"`, `"Global"` |
| 28 | `UiConfigSourceKind` | `pkgs/contracts/app/ui_config.mbt` | `"default"`, `"global"`, `"user"`, `"project"`, `"local-project"`, `"env"` | `"Default"`, `"GlobalFile"`, `"UserFile"`, `"ProjectFile"`, `"LocalProjectFile"`, `"Environment"` |

##### `pkgs/contracts/app` — Derived `suberror` types with `ToJson`/`FromJson` (20 types)

| File | Types | Old derived form | New wrapper form |
| --- | --- | --- | --- |
| `pkgs/contracts/app/sources.mbt` | `TreePathError` (on wire via `MountRefusalReason::InvalidPath`), `SourceIdError`, `SourceNameError`, `AdapterIdError`, `MountKindError`, `ConfigOriginError` | `["InvalidTreePath",{"text":...,"rule":...}]` | `{"InvalidTreePath":{"text":...,"rule":...}}` (same pattern for each error constructor) |
| `pkgs/contracts/app/workspace.mbt` | `WorkspaceIdError`, `BackendIdError`, `WorkspaceNameError`, `LineNameError`, `RevisionIdError`, `WorkspaceSetError` | `["InvalidWorkspaceId",{...}]`, `["NoWorkspace"]`, `["DuplicateWorkspace",...]` | `{"InvalidWorkspaceId":{...}}`, `"NoWorkspace"`, `{"DuplicateWorkspace":...}` |
| `pkgs/contracts/app/project.mbt` | `ProjectIdError`, `ProjectTitleError`, `ProjectCaptionError`, `UnixMillisError` | `["InvalidProjectId",{...}]`, `["BelowZero","-1"]` | `{"InvalidProjectId":{...}}`, `{"BelowZero":"-1"}` |
| `pkgs/contracts/app/instance.mbt` | `InstanceNameError` | `["InvalidInstanceName",{...}]` | `{"InvalidInstanceName":{...}}` |
| `pkgs/contracts/app/bundles.mbt` | `StrategyIdError` | `["InvalidStrategyId",{...}]` | `{"InvalidStrategyId":{...}}` |
| `pkgs/contracts/app/comments.mbt` (added on `main` before the rebase) | `CommentIdError`, `ResourceIdError` | `["InvalidCommentId",{...}]` | `{"InvalidCommentId":{...}}` |

##### `pkgs/server/core` (`pkgs/server/core/server_record.mbt`)

| Type | File | Old JSON form (`format: 1`) | New JSON form (`format: 2`) |
| --- | --- | --- | --- |
| `ServerRecord` | `pkgs/server/core/server_record.mbt` | `{"format":1,"state":"running","port":...,"version":...,"secret":...}` / `{"format":1,"state":"failed","at":...,"failure":...}` | `{"format":2,"record":{"Running":{"port":...,"version":...,"secret":...}}}` / `{"format":2,"record":{"Failed":{"at":...,"failure":<StartFailure>}}}` |
| `StartFailure` | `pkgs/server/core/server_record.mbt` | Flattened `"failure":"port_in_use"\|"bad_project_file"\|"other"` + sibling fields | `{"PortInUse":<Int32>}`, `{"BadProjectFile":{"path":...,"message":...}}`, `{"Other":<String>}` |

##### Classified Non-Union `"kind"` / `"type"` Occurrences and External-Format Exceptions (Unchanged)

| Location | Field / Symbol | Classification | Action |
| --- | --- | --- | --- |
| `pkgs/contracts/app/bundles.mbt` | `BundleSource.kind : BundleKind` | Ordinary struct data field | Keep `"kind"` key; value becomes wrapper `BundleKind` |
| `pkgs/contracts/app/intent.mbt` | `WireRequirementDelta.kind : WireRequirementDeltaKind` | Ordinary struct data field | Keep `"kind"` key; value becomes `WireRequirementDeltaKind` |
| `pkgs/contracts/app/intent.mbt` | `WireIntentDiagnostic.kind : String` | Ordinary string data field | Unchanged |
| `pkgs/contracts/app/dictionary.mbt` | `WireDictionaryConcept.kind : DictionaryTermKind` | Ordinary struct data field | Keep `"kind"` key; value becomes `DictionaryTermKind` |
| `pkgs/contracts/app/dictionary.mbt` | `WireTermAuditFinding.kind : String` | Ordinary string data field | Unchanged |
| `pkgs/contracts/app/knowledge.mbt` | `WireKnowledgeDocument.kind : WireKnowledgeDocKind` | Ordinary struct data field | Keep `"kind"` key; value becomes `WireKnowledgeDocKind` |
| `pkgs/contracts/app/sources.mbt` | `ResolvedMount.kind : MountKind`, `RefusedMount.kind : MountKind?` | Validated open string slug (`"folder"`) | Unchanged |
| `pkgs/server/core/mount_config.mbt` | `[workspace.mounts.<name>]` `kind`, `role`, `access` | User-authored TOML/YAML config (`cli/configuration`) | Unchanged |
| `apps/cli/settings/mounts.mbt` | `config show` `"kind": spec.kind.to_json()` | Data field (`MountKind`) | Keep `"kind"`; use config names for `role`/`access` (see WIRE-2) |
| `pkgs/server/core/ui_config.mbt` | `[ui] nav_panel`, `[ui.panels]` | User-authored TOML/YAML config | Unchanged (keep `of_wire_name` / `wire_name` separate from JSON) |
| `pkgs/okf/packs/rego_input.mbt` | `documents[_].kind`, `documents[_].type`, `links[_].kind` | External format: OPA Rego policy input (`okf/rego-rules`) | Unchanged (verify doc comment names OPA Rego policy input) |
| `pkgs/rdf/jsonld.mbt` & `apps/web/state/mockup.mbt` | `@type`, `@id`, `@value`, `@language` | External format: W3C JSON-LD 1.1 | Unchanged (verify doc comment names JSON-LD) |
| `pkgs/rego/builtins/rand_uuid_template.mbt` | `ast_term_to_json_value` `"type"` | External format: OPA Rego AST JSON | Unchanged (verify doc comment names OPA AST JSON) |

### WIRE-2. Unit-only enums and decoupling from TOML, URL query, and UI strings

Inspection revealed that several unit-only enums currently reuse one helper (`wire_name()` / `of_wire_name()` or `ToJson`/`FromJson`) for multiple unrelated boundaries:

1. **HTTP query string boundary (`pkgs/server/control.mbt`)**: `surface_of(text)` parses `?surface=browser` and `?surface=desktop` by calling `@json.from_json(Json::string(text))`, while `pkgs/server/running.mbt` hard-codes `"browser"` and `"desktop"` in URL query strings. Changing `Surface::from_json` to expect `"Browser"` / `"Desktop"` would immediately break `/control/link` and `/control/code`. **Decision**: decouple `surface_of(text)` in `pkgs/server/control.mbt` so it matches `"browser"` and `"desktop"` directly as URL query tokens.
2. **TOML/YAML user configuration boundary (`pkgs/server/core/mount_config.mbt`, `pkgs/server/core/ui_config.mbt`, `apps/cli/settings/mounts.mbt`)**: `SourceRole::of_wire_name`, `SourceAccess::of_wire_name`, `DockSlot::of_wire_name`, and `NavPanelPlacement::of_wire_name` parse user-authored kebab-case TOML values (`"knowledge-base"`, `"read-only"`, `"navigation"`, `"left-nav"`). `apps/web` also uses `.wire_name()` for HTML `id` and `data-*` attributes. **Decision**: keep `wire_name()` / `of_wire_name()` returning kebab-case config/DOM strings, and implement `ToJson` / `FromJson` via a separate exact-constructor-name mapping so TOML config files, DOM IDs, and `config show` display values never change. Update `apps/cli/settings/mounts.mbt` to emit `spec.role.wire_name()` and `spec.access().wire_name()` in `config show`.

**Alternatives considered:**

- *Change TOML config values and URL query parameters to PascalCase too*: Rejected because TOML files are written by humans (`cli/configuration`) and URL query parameters are not JSON unions.

### WIRE-3. Derived `suberror` codecs in `pkgs/contracts/app`

All 20 `#derive(ToJson, FromJson)` `suberror` types in `pkgs/contracts/app` currently serialize as MoonBit's derived JSON arrays (`["InvalidTreePath",{"text":...,"rule":...}]`, `["BelowZero","-1"]`, `["NoWorkspace"]`). Replace `#derive(ToJson, FromJson)` on all 20 types with hand-written wrapper-object `ToJson`/`FromJson` implementations (`{"InvalidTreePath":{"text":...,"rule":...}}`, `{"BelowZero":"-1"}`, `"NoWorkspace"`). This lets `MountRefusalReason::InvalidPath(err)` delegate directly to `err.to_json()` and keeps every JSON union in `pkgs/contracts/app` under one uniform rule, while refusing legacy array forms on decode.

### SHIP-1. Lockstep cutover across server, web UI, CLI, and desktop shell

As shown in [Component wire coupling and build lockstep](#component-wire-coupling-and-build-lockstep), all four surfaces compile against the same `pkgs/contracts/app` module at one shared workspace version (`moon.mod`), and `pkgs/server` embeds the minified `apps/web` JavaScript bundle (`pkgs/server/ui/bundle.mbt`) inside the same binary.

#### Component wire coupling and build lockstep

```mermaid
flowchart LR
  C["pkgs/contracts/app (single codec source)"]
  W["apps/web (0 custom decoders)"]
  B["pkgs/server/ui/bundle.mbt (mise run web:bundle)"]
  S["pkgs/server (HTTP + SignalR hub)"]
  CLI["apps/cli (binary embeds server + UI)"]
  DESK["apps/desktop-host (binary embeds server + UI)"]
  OUT["apps/cli/output (JSONL + schemas)"]

  C --> W
  W -->|"compiled into"| B
  C --> S
  B -->|"embedded in"| S
  S --> CLI
  S --> DESK
  C --> OUT
  OUT --> CLI
```

**Decision**: perform a single-release clean cutover with **no dual-decode period** for RPC commands, SignalR events and CLI JSONL. `server.json` is the one exception: it moves to format 2, and the new version still reads format 1 (SRV-1).

- **Server ↔ Web UI**: always ship in the same binary (`pkgs/server/ui/bundle.mbt` served at `/app.js`). An older browser tab from a previous server restart already receives a 403 session invalidation and reloads `/app.js` from the new server. No mixed-version window exists.
- **CLI ↔ Server & Desktop Host ↔ Server**: all workspace modules publish together at one version. If a user upgrades `mission-control` while an older instance server is still running, the new CLI reads that server's format-1 `server.json`, so `mission-control stop` stops it. If an older desktop binary or CLI meets a newer server, it reads `"format": 2` first and reports that the server uses a newer `server.json` format, which `mission-control desktop update` resolves.
- **Pre-1.0 policy**: before 1.0, breaking wire changes are permitted (`feat(contracts)!:`). Refusing old `"kind"`/`"state"`/`"failure"` and derived-array encodings immediately keeps decoders small, prevents silent acceptance of stale fixtures, and satisfies the legacy-refusal test requirement.

**Alternatives considered:**

- *Dual-decode period accepting both `"kind"`-tagged objects and wrapper objects for one minor release*: Rejected because server and web UI never ship independently, dual decoders mask stale tests and external script breakage, and require a second cleanup migration later.

### CLI-1. CLI JSONL schema versioning and record layout

Under `cli/jsonl-output`, before `1.0.0`, every breaking change to a record type increments its minor version (`0.1.0` → `0.2.0`, `0.2.0` → `0.3.0`), publishes a new schema file `<type>/<line>.json`, and keeps every older schema file unchanged.

| Record type | Old version & schema | New version & schema | What changes |
| --- | --- | --- | --- |
| `workspace` | `0.1.0` (`workspace/0.1.json`) | `0.2.0` (`workspace/0.2.json`) | `position` (`@app.Position`) uses wrapper form; `folder` (`@app.FolderState`) uses constructor name (`"Present"`, `"Missing"`). |
| `project` | `0.1.0` (`project/0.1.json`) | `0.2.0` (`project/0.2.json`) | `folder` (`@app.FolderState`) uses constructor name (`"Present"`, `"Missing"`). |
| `workspace.source` | `0.2.0` (`workspace.source/0.2.json`) | `0.3.0` (`workspace.source/0.3.json`) | `location` (`InTreeLocation` / `BundleLocation`) and `refusal` (`MountRefusalReason`) use wrapper form; `role`, `access`, `trust` use constructor names. Flat CLI columns (`origin_kind`, `status`, `bundle_kind`, `okf_version`, `container`) stay flat for `jq` ergonomics. |
| `workspace.source.problem` | `0.2.0` (`workspace.source.problem/0.2.json`) | `0.3.0` (`workspace.source.problem/0.3.json`) | Replaces top-level `"kind"`, `"origin"`, `"reason"`, `"name"`, `"rule"`, `"key"`, `"strategy"`, `"container"`, `"limit"`, `"limit_kind"` with `"problem"` holding `@app.SourceProblem::to_json()` in wrapper form. |

In `apps/cli/output/decode.mbt`:

- Decode `role`, `access`, and `trust` via `@json.from_json` instead of `of_wire_name` so `encode.mbt` and `decode.mbt` stay symmetric.
- Decode `workspace.source.problem`'s `"problem"` field via `@json.from_json` directly into `@app.SourceProblem`, deleting the duplicated 50-line manual `match f.text("kind")` block.
- Update `RecordType::version()` in `apps/cli/output/record.mbt` to return `0.2.0` for `ProjectType` and `WorkspaceType`, and `0.3.0` for `WorkspaceSourceType` and `WorkspaceSourceProblemType`.

`finding` (`0.1.0`), `rule` (`0.1.0`), and `doctor.check` (`0.1.0`) stay unchanged because `cli/jsonl-output` mandates top-level `bundle`/`path` on document findings and these records emit lower-case CLI strings rather than `@app` union types.

### SRV-1. On-disk `server.json` in wrapper form as format 2, with a reader for format 1

`pkgs/server/core/server_record.mbt` currently writes `server.json` with `"format": 1`, `"state": "running"|"failed"`, and `"failure": "port_in_use"|"bad_project_file"|"other"`.

**Decision** (owner, 2026-12-09, replacing the decision of 2026-12-06 to keep format 1): write `ServerRecord` and `StartFailure` in wrapper form under `record_format = 2`, and keep a reader for format 1:

- Running: `{"format":2,"record":{"Running":{"port":3090,"version":"0.8.0","secret":"..."}}}`
- Failed: `{"format":2,"record":{"Failed":{"at":"...","failure":{"PortInUse":3090}}}}` (or `{"BadProjectFile":{"path":...,"message":...}}` / `{"Other":...}`)
- `ServerRecord::of_text` checks `format <= record_format` first, so a format above 2 raises `NewerFormat(format)`. Format 1 is read with the old `"state"`/`"failure"` layout, and format 2 with the `"record"` wrapper. Neither format reads the layout of the other: a format-2 file with `"state"` raises `Damaged(BadField("record"))`, and a format-1 file with `"record"` raises `Damaged(BadField("state"))`.
- The reader for format 1 can be deleted at 1.0.

Why: an older binary checks the format number before any other field. With format 2 it reports "newer server.json format" after its short check of the port (about 1 to 2 seconds). With format 1 kept, it accepted the number, found no `"state"` field, treated the file as damaged, waited 10 seconds for the server and failed with a message that did not name the cause. Without the reader for format 1, the new `mission-control stop` could not read the file of an older server that still runs.

**Alternatives considered:**

- *Keep `record_format = 1` with no reader for the old layout*: Rejected for the two failures above.
- *Format 2 without a reader for format 1*: Rejected because the user would have to stop an older server by hand after an upgrade.
- *A schema IRI in place of the format number*: not decided here. A follow-up issue looks at whether an IRI that names the schema fits `server.json` and `projects.toml` better.

### TEST-1. Verification: round-trip laws, legacy refusal, and draft-07 `oneOf` schema validator

`tests/cli-laws/schema_wbtest.mbt`'s `schema_problems()` currently validates `type`, `enum`, `minimum`, `required`, `properties`, `allOf` (`if`/`then`/`required`), and `items`. Wrapper-form union schemas in draft-07 require `oneOf`, `const`, `additionalProperties: false`, `minProperties`, and `maxProperties` (for example, `Position` is `oneOf` `"Unversioned"` or a 1-property object with key `"Unborn"`, `"OnLine"`, or `"Detached"`).

**Decision**:

1. Extend `schema_problems()` in `tests/cli-laws/schema_wbtest.mbt` to validate `const`, `oneOf` (exactly one sub-schema passes with zero problems), `additionalProperties: false`, `minProperties`, and `maxProperties`.
2. Add unit tests for the new `schema_problems()` checks confirming that legacy `{"kind":"on_line",...}` objects fail against `workspace/0.2.json`, `workspace.source/0.3.json`, and `workspace.source.problem/0.3.json`.
3. Add round-trip and explicit legacy-encoding refusal unit tests for every migrated union codec in `pkgs/contracts/app/app_test.mbt` and `pkgs/contracts/contract_wbtest.mbt`, and round-trip property laws for the workspace, project and source types in `tests/workspace-laws/` and the record schemas in `tests/cli-laws/`. The other unit-only enums and the `suberror` types have a finite set of values, so the unit tests cover each value and no generated law is added for them.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Stale embedded web UI bundle (`pkgs/server/ui/bundle.mbt`) causes runtime decode failure between server and browser | Run `mise run web:bundle` in the same commit; `mise run validate` checks bundle freshness and fails CI if stale. |
| Decoupling omission breaks TOML config loading (`mount_config.mbt`, `ui_config.mbt`) or HTTP query parsing (`control.mbt`) | Keep `wire_name()`/`of_wire_name()` for TOML and DOM attributes; parse `?surface=` explicitly in `control.mbt`; run full acceptance suites (`mise run check`, `mise run test:browser`, `mise run test:launch`). |
| External scripts parsing `mission-control --format jsonl` break silently on upgraded CLI | Advance JSONL record minor versions (`0.1` → `0.2`, `0.2` → `0.3`) and keep older schema files intact so version-aware readers reject incompatible lines cleanly per `cli/jsonl-output`. |
| Running older server collides with newly installed CLI or desktop app after upgrade | Document `mission-control stop` before upgrading and `mission-control desktop update` in the breaking-change release notes (`feat(contracts)!:`). |
| Draft-07 `oneOf` error messages in `schema_wbtest.mbt` can be noisy when a union variant fails | Report the field path and candidate variant keys when zero or multiple `oneOf` branches match, and add dedicated negative tests for `schema_problems()`. |
| Branch merge coordination with `t3/document-traits-scoring` on `pkgs/contracts/README.md` | Keep `CODING_STANDARDS.md` and `.agents/skills/code-review/SKILL.md` untouched here; update only the enum paragraph of `pkgs/contracts/README.md` during implementation after rebasing on `main`. |

## Migration Plan

1. **Implement in one coordinated PR** on branch `feat/union-wrapper-encoding` (rebased from `t3/union-encoding-migration`) using Conventional Commit type `feat(contracts)!:` (no AI attribution):
   - Update `pkgs/contracts` and `pkgs/contracts/app` codecs (19 payload enums, 29 unit-only enums, 20 `suberror` types) and tests.
   - Decouple `pkgs/server/control.mbt`, migrate `pkgs/server/core/server_record.mbt` as format 2 with a reader for format 1 (SRV-1), and update `apps/cli/settings/mounts.mbt`.
   - Update `apps/cli/output` encoders/decoders, add new schemas (`workspace/0.2.json`, `project/0.2.json`, `workspace.source/0.3.json`, `workspace.source.problem/0.3.json`), and update `tests/cli-laws/schema_wbtest.mbt`.
   - Regenerate `pkgs/server/ui/bundle.mbt` with `mise run web:bundle`.
   - Update `pkgs/contracts/README.md` and run `mise run format`.
2. **Verify before merge**: run `mise run check`, `mise run test:browser`, and build `apps/desktop-host`.
3. **User upgrade path**: stop any running pre-migration instance with `mission-control stop`, install the new CLI release, and update the desktop app with `mission-control desktop update`.
4. **Rollback**: revert the single PR and regenerate `pkgs/server/ui/bundle.mbt`; no persistent user config files (`mission-control.toml`, `projects.toml`) are modified by this change.
