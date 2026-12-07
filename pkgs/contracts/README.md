# moonrockz/mission-control-contracts

Shared commands for the Mission Control CLI, the Rabbita web UI and the Proton desktop shell.

```shell
moon add moonrockz/mission-control-contracts
```

`version()` gives the workspace version as a `Version` value (three integer
parts; `Version::Version(text)` raises `VersionError` for any other text).
Commands form a tree. `help`, `version`, `web`, `status`, `stop` and `serve` are
single words. The other commands are a noun and a verb:

| Path | Value |
| --- | --- |
| `kb validate` | `Kb(Validate)` |
| `kb rules list`, `show`, `check`, `test` | `Kb(Rules(List))`, ... |
| `kb profiles list`, `show` | `Kb(Profiles(List))`, ... |
| `config show` | `Config(Show)` |
| `project add`, `remove`, `list`, `show` | `Project(Add)`, ... |
| `workspace list`, `show`, `sources` | `Workspace(List)`, ... |

`Command::Command(path)` reads a path such as `kb validate`, or an alias such as
`--version`. `Command::parse(args)` reads the command at the start of the
arguments and returns it with the arguments that follow it. Both raise
`CommandError::UnknownCommand` with the words that were read (`kb nope`), or
`CommandError::MissingVerb` with the `Noun` when the words stop after a noun
(`kb`).

Each command gives its path (`path()` and `path_text()`), its noun (`noun()`),
its Proton command ID (`proton_id()`: the path joined with `.`, such as
`mission-control.version` or `mission-control.kb.validate`) and its help line
(`description()`). `commands` lists every command and `nouns` lists the
top-level nouns, in help order. `Noun::commands()` lists the commands of one
noun.

`Channel::current()` gives the channel of the build: `Stable`, `Insiders` or
`Nightly`. A build from the repository is `Stable`. `Channel::name()` gives the
name, such as `stable`.

## App commands

The package `moonrockz/mission-control-contracts/app` has one typed definition of
each command and event that the server, the web UI, the CLI and the desktop app
exchange. The definitions use `moonbit-community/proton_contract`.

| Command | Request | Reply |
| --- | --- | --- |
| `app_info` | `EmptyRequest` | `AppInfo` |
| `list_projects` | `EmptyRequest` | `Array[Project]` |
| `add_project` | `AddProject` | `AddedProject` |
| `open_project` | `ProjectId` | `Project` |
| `remove_project` | `ProjectId` | `Project` |
| `show_project` | `ShownProject` | `Project` |
| `list_workspaces` | `ProjectId` | `ProjectWorkspaces` |
| `open_workspace` | `WorkspaceRef` | `Workspace` |
| `list_workspace_comments` | `WorkspaceRef` | `WorkspaceComments` |
| `read_document_text` | `ReadDocumentText` | `DocumentText` |
| `add_comment` | `AddComment` | `WorkspaceComments` |
| `set_thread_state` | `SetThreadState` | `WorkspaceComments` |
| `attach_resource` | `AttachResource` | `WorkspaceComments` |
| `stop_app` | `EmptyRequest` | `Stopping` |
| `choose_folder` | `EmptyRequest` | `ChosenFolder` |

| Event | Payload |
| --- | --- |
| `projects_changed` | `Array[Project]` |
| `workspaces_changed` | `WorkspacesChanged` |
| `project_shown` | `ShownProject` |
| `app_stopping` | `Stopping` |

The server has each command in `server_commands`. Only the window of the desktop
app has `choose_folder`. `wire_name(name)` gives the name between the server and
a view, such as `app:add_project`.

These types have rules. Their constructors raise a typed error, and reading them
from JSON uses the same rules:

| Type | Rule | JSON |
| --- | --- | --- |
| `InstanceName` | 1 to 32 lower-case letters, digits and hyphens, with a letter at the start | `"review-42"` |
| `ProjectId` | RFC 8141 URN `urn:mc:proj:<nss>` (1 to 128 lower-case letters, digits and hyphens) | `"urn:mc:proj:payments-a1b2c3d4"` |
| `WorkspaceId` | RFC 8141 URN `urn:mc:ws:<nss>` (1 to 128 lower-case letters, digits and hyphens) | `"urn:mc:ws:payments-billing-e5f60718"` |
| `CommentId` | RFC 8141 URN `urn:mc:comment:<nss>` (1 to 128 lower-case letters, digits and hyphens) | `"urn:mc:comment:01jf2m00000000000000000003"` |
| `ResourceId` | RFC 8141 URN `urn:mc:res:<nss>` (1 to 128 lower-case letters, digits and hyphens) | `"urn:mc:res:01jf2k00000000000000000001"` |
| `BackendId` | 1 to 64 lower-case letters, digits and hyphens, starting with a letter or digit | `"git"` |
| `ProjectTitle` | 1 to 120 characters, trimmed, single line, no control characters | `"Payments Platform"` |
| `ProjectCaption` | 1 to 240 characters, trimmed, single line, no control characters | `"Billing services"` |
| `WorkspaceName` | 1 to 120 characters, trimmed, single line, no control characters | `"payments-billing"` |
| `LineName` | 1 to 255 characters, no whitespace or control characters | `"main"` |
| `RevisionId` | 40 or 64 lower-case hexadecimal digits | `"0123456789abcdef..."` |
| `UnixMillis` | Milliseconds since 1970, from 0 | `"1764720000000"` |

The JSON form of a unit enum is its name in lower case, such as `"desktop"` or
`"already_listed"`. A payload enum is encoded as a tagged JSON object with a
`"kind"` discriminator field, such as `{"kind": "on_line", "line": "main",
"revision": "..."}` or `{"kind": "populated", "set": ...}`. A field without a
value is absent. When a value is read, the field can also be `null`.

These two enum forms are the old encoding, and the types here still use it. Do
not use it for a new type. `CODING_STANDARDS.md` at the root of the repository
gives the encoding for new code: an object with the constructor name as its one
key, such as `{"OnLine": {"line": "main", "revision": "..."}}`, and the
constructor name in a string for a case without a payload, such as
`"Archived"`.
