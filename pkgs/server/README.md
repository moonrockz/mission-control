# moonrockz/mission-control-server

The Mission Control server. Each running copy of Mission Control is an
instance. This module holds the rules that every part of Mission Control
shares: where an instance keeps its files, which port it uses, which projects it
lists, who can use its server, and how another program finds the server. The commands
for users are in [Web UI and projects](../../docs/guides/web-ui.md).

```shell
moon add moonrockz/mission-control-server
```

## `moonrockz/mission-control-server`

The root package is the server process. It gives the UI to a browser or a desktop
window, and does the commands of `moonrockz/mission-control-contracts/app`. It
listens on `127.0.0.1` only. The package builds on `native` and `wasm` only, because
it uses `moonbitlang/async/fs`.

### Run a server

```moonbit
async fn main {
  @async.with_task_group(reads => {
    @server.serve(options, reads~, running => {
      @stdio.stdout.write("\{running.address()}\n") catch { _ => () }
    })
    @env.exit(0)
  })
}
```

- `serve` returns after a stop. A view, a control request or a cancellation, such
  as Ctrl+C, stops the server. The open calls have 5 seconds to finish.
- End the process with `@env.exit` when `serve` returns or raises. A read of a
  network share that is off can continue for 40 seconds, and nothing can cancel it.
  `reads` is the task group of these reads. It waits for them, and so does the end
  of `main`.
- `ServeOptions` has the folder of the instance, the port and the version.
- A port is in use when a program accepts connections to it on `127.0.0.1`, also when
  that program listens on all addresses. Then `Fixed` raises
  `NotStarted(PortInUse(port))`, and `Preferred` takes a free port.
- `AlreadyRunning` says that another server has the lock of the instance.
  `NotStarted` has the reason of a failed start, which is also in `server.json`.
  `Ended` says that the system gave no new connection for a minute.
- The server writes its log to the standard error. The log never has a request,
  because an address can have a secret.
- With `MISSION_CONTROL_BACKGROUND=1` in the environment, only `SIGTERM` cancels
  the program.
- An authenticated view can call `list_process_activity` to read the local
  analysis pool and up to 64 hosted CLI processes. This internal command
  reads the supervisor without joining the analysis queue or probing peers.
  The optional `on_spawn` callback of each CLI provider receives the PID and
  returns a cleanup function. The runner calls it once on exit or unwind.
  A missing pool means in-process analysis. The pool reports membership,
  queue depth and blocked callers at sample time. Session events supply
  active work and estimated recovery timing. The server omits unavailable
  resource measurements.
- Pass `worker_starter` to `serve` to run workspace analysis in supervised child
  processes. The server starts the first process on demand. A second process
  can start when two workspaces wait for the same slot for 100 ms and
  rendezvous hashing can separate them. A single busy workspace stays on
  one worker. An idle spare can retire after 60 seconds.
- Set `worker_policy` to an `AnalysisPoolPolicy` with a smaller host budget
  on a memory-constrained machine. Set `worker_pool_size` to select a fixed
  size and modulo placement. An explicit size takes precedence over elastic
  sizing. Both paths preserve queue limits and request deadlines.
- By default, up to 64 callers can wait for dispatch. When the queue fills,
  batch calls receive a refusal. Up to eight interactive producers can wait
  up to 250 ms for space. The 60-second request budget includes workspace
  resolution, startup, queueing and execution. A refusal never triggers an
  automatic retry or a switch to in-process execution.
- The eleven analysis operations cover intent, dictionary, SDLC, scorecards,
  resource views, rule plans, knowledge, products, draft previews, problems and
  the kinds of effort that a project declares.
  The hidden `__analysis-worker` command calls `run_analysis_worker` and uses
  length-prefixed JSON over pipes. Without a starter, the server uses
  `InProcessAnalysisExecutor` and yields between documents.
  `checks/baseline/analysis-boundary/` checks that hub handlers go through
  `AnalysisExecutor`.

`Refusal` is the error of a command that the server does not do. Its text is for
people, such as `/code/notes.txt is not a folder`. Show it as it is.

### Find, start, call and stop a server

```moonbit
let server = @server.find_or_start(folder, {
  program: "/usr/local/bin/mission-control",
  args: ["serve", "--instance", "stable"],
})
let added = server.call(@app.add_project, {
  path: "/code/docs",
  title: None,
  caption: None,
})
println(server.link(Browser, Some(added.project.id)))
```

- `find` gives the server of an instance, and `find_all` gives all servers in the
  order of their names. A server runs when a process has the lock of the instance.
  `None` says that no server runs. `FoundServer` says what the server does:

  | Case | The server |
  | --- | --- |
  | `Answers(server)` | The program on the port of `server.json` says that it is this instance. |
  | `Silent(name)` | It does not answer for 1 to 2 seconds, or it does not end in 10 seconds after a stop. |
  | `NewerFormat(name, format)` | It is from a newer version, and this version cannot read its `server.json`. |

- `FoundServer::server` gives the server, or `NotReachable` with a text for the other
  two cases.
- `find_all` raises `FindError` when it cannot read the folder of the instances. A
  folder that does not exist has no servers.
- `find_or_start` starts the server in the background if none runs. `Starter` has the
  full path of the program that calls `serve`. The server has no window and no file of
  the starter, and it continues when the starter and its terminal end. Its outputs go to
  `server.log`.
- When two programs start a server at the same time, one of them starts it and the
  other one waits. A lock on `server.log` says who starts.
- `wait_for` waits for a server that another program starts.
- `Starter::background_command` gives the command for another program that continues when
  the terminal ends, such as the desktop app. On Linux and macOS that program ignores the
  signals of the terminal.
- `existing_folder` gives the real path of a folder, or the `Refusal` that `add_project`
  has for it. Call it before you start another program with the folder.
- `StartError` is `PortInUse`, or `Failed` with the reason, the last 20 lines of the log
  and the path of the log. The error comes at once when the server writes its reason or
  ends, and when a server of a newer version runs. In each other case it comes after
  10 seconds.
- `call` does a command of the contract, and `call_json` does a command by its name.
  `ServerCallError` has texts for people: `Refused`, `NotReachable` and `BadReply`.
- `stop` returns when the server has ended. Another program can start a new server of
  the instance at once, and `stop` does not wait for that one.

### Addresses

The server refuses each request with another `Host`, or with the `Origin` of another
site.

| Request | Login | Reply |
| --- | --- | --- |
| `GET /?access_token=<token>` | the token of a link | A page that keeps the cookie and the view key, and then shows the UI. |
| `GET /`, `GET /app.js` | cookie | The page of the UI and its script. |
| `GET /session` | cookie, and view key in `Authorization: Bearer` | 204, or 403 when the session does not exist. |
| `/hub`, `/hub/negotiate` | cookie, and view key in `Authorization: Bearer` or `access_token` | The SignalR hub, with the commands and the events. A message has 32768 bytes and 64 levels of JSON at most. |
| `GET /control/status` | secret | `{"app":"mission-control","instance":…,"version":…,"views":…,"browser_views":…,"desktop_views":…}` |
| `POST /control/link?surface=&project=` | secret | `{"url":…}`. `surface` is `browser` or `desktop`. `project` can be absent. |
| `POST /control/call?command=&request=` | secret | 200 with the reply of the command, or 422 with the text of a refusal. |
| `POST /control/stop` | secret | 202, and then the server stops. |

These are the default limits of SignalR. A view with a larger or deeper message loses
its connection, and the other views keep theirs. The request of a command can have 16
levels. With more, the view gets an error and keeps its connection.

The secret is in `server.json`, and goes in the header `X-Mission-Control-Secret`. A
control request has no body. Each failure has the body `{"error":…}`. After the
stop starts, a page and a control request get 503, except `POST /control/stop`, and a
view gets a refusal for each new call except `stop_app`.

## `moonrockz/mission-control-server/accounts`

This package is pure and builds on `wasm`, `wasm-gc`, `js` and `native`. It
holds the private records of one instance: its Accounts, their sign-in methods,
its invitations and the binding of a user session (design ACC-1, JOIN-1, AUTH-1
and SES-1 of the OpenSpec change `add-account-sign-in`). The server
stores it in version 4 of `setup.json`. The caller gives the time, the identifiers and the result of each
verification, and holds one writer lock from the read through the replacement.

- `Instance::personal` and `Instance::shared` make the records of a new instance.
- `review_method` and `review_access` keep the facts that a user reviewed.
  `commit_method` and `commit_access` refuse a review that is no longer current
  and a change that leaves an Account with no permitted way in.
- `issue_invitation`, `withdraw_invitation` and `accept_invitation` follow an
  offer to its end. One accepted offer gives one Account.
- `begin_sign_in`, `sign_in` and `open_launch` give a `UserSession`. `caller`
  gives the Account of a session, or `SessionEnded`.
- `records` gives every fact for the store. `Instance::restore` is the only way
  back, and it refuses facts that no sequence of changes can give.

## `moonrockz/mission-control-server/passwords`

This package is pure and builds on `wasm`, `wasm-gc`, `js` and `native`. It
holds the password of a local login (design AUTH-1 of the OpenSpec change
`add-account-sign-in`). No server operation uses it yet. The caller gives the
time and 16 fresh random bytes for each salt.

- `NewPassword` checks the rules of a new password. `TypedPassword::read` reads
  the password of a sign-in and checks only its size.
- `PasswordHasher` is the port of the hash function, and `Argon2id` is its
  implementation. `ReadyHasher::probe` checks the function against a known
  result. Only a probed function can `enroll` a password or say that one
  `agrees`.
- Give `agrees` no verifier for an unknown login. It then does the same work
  and answers false.
- `PasswordVerifier::to_stored` and `of_stored` are the form for the private
  instance file.
- `AttemptLimits::begin` records an attempt before its check, or says how long
  to wait. `succeed` ends the delay of a login and its client.

## `moonrockz/mission-control-server/runs`

This package is pure and builds on `wasm`, `wasm-gc`, `js` and `native`. It
holds the rules of a run (design RUN-1 of the OpenSpec change
`add-shell-strip-and-home`): the parse of `git log --numstat` output with
`log_arguments`, the kind of a file (a file in `openspec/changes/archive/` is a
delivery file), the size and the size after the last delivery commit, the count
of tasks, the kind and the name of a run, and its health. The thresholds of the
health are the named constants in `health.mbt`. The caller gives the time of
the request.

## `moonrockz/mission-control-server/core`

This package is pure. It does no I/O, and it builds on `wasm`, `wasm-gc`, `js`
and `native`. The caller reads the environment, the clock, the files and the
random bytes, and gives them to the package.

### Folders and ports

- `BaseFolder::of_env(platform, env)` finds the base folder. `MISSION_CONTROL_HOME`
  wins over all other variables. Then Windows uses `LOCALAPPDATA`, macOS uses
  `HOME`, and Linux uses `XDG_DATA_HOME` or `HOME`. A variable with an empty
  value counts as not set. A relative `XDG_DATA_HOME` is ignored. Another
  variable that holds a path that is not absolute
  raises `NotAbsolute`. A missing variable raises `MissingVariable`.
- `BaseFolder::instance(name)` gives the `InstanceFolder`. Its files are
  `server.lock`, `server.json`, `server.log` and `projects.toml`.
- `BaseFolder::desktop(name)` gives the folder of the desktop app that is installed for an
  instance, and `desktop_program(folder)` gives the path of its program.
  `desktop_candidates(base, name, channel, env)` gives the programs that can be the app of
  an instance, in the order of the search: the variable `MISSION_CONTROL_DESKTOP`, the
  instance and the channel. It ignores a variable with a path that is not absolute.
- `Port::Port(value)` accepts 1 to 65535. `PortChoice::for_command(name)` gives
  the fixed port of `stable` (3090), `insiders` (3091), `nightly` (3092) and
  `dev` (3093), and `Free` for each other name. `PortChoice::for_desktop(name)`
  gives `Preferred` in place of `Fixed`.
- `FolderPath::FolderPath(text, platform)` parses an absolute path and removes
  `.`, `..` and repeated or trailing separators. On Windows it reads drive paths
  (`C:\a`, `C:/a`), `\\?\` paths and UNC paths, and writes the drive letter in
  upper case. One pair of double quotes around a Windows path is permitted,
  because "Copy as path" gives it. `FolderPath::resolve(text, base)` reads a relative path from a
  base folder. `same_folder` and `contains` compare paths. Windows ignores the
  case of letters. Linux and macOS compare the exact text.

### Project list and peer workspaces

- `ProjectList` holds the projects (`Anchor::Folder` or `Anchor::Repository`) that the user added, in that order. Each plain folder and each repository store appears at most once. Project IDs (`urn:mc:proj:<slug>-<fnv1a32hex>`) and workspace IDs (`urn:mc:ws:<slug>-<fnv1a32hex>`) are deterministic RFC 8141 URNs derived from the canonical anchor or checkout root.
- `admit`, `reconcile`, `open`, `open_workspace` and `remove` return new values and explicit `DomainEvent`s without mutating earlier values.
- `describe` projects entries into wire `@app.Project` DTOs with display `title`, optional `caption`, `backend`, and disambiguating `parent` when two projects share the same display title.
- `ProjectRef::ProjectRef(text, current)` reads a project URN (`urn:mc:proj:...`), path (`./docs`), unique short ID, display title or folder name. `find` gives the matching project, or raises `NoMatch` or `Ambiguous`.
- `to_file_text` and `of_file_text` write and read `projects.toml` (`format = 2`, native TOML RFC 3339 UTC offset datetime timestamps, private persistence DTOs). Format 1 checkout roots stay outside the active registrations until confirmed. The first save preserves the original as `projects.toml.v1`. A file that this version cannot read raises `Damaged` or `NewerFormat`.
- A new registration pins the Git common directory. Native servers compare the volume and directory identifier on Windows, or the device and inode on Unix. The Wasm filesystem exposes neither identifier. A Wasm server checks independent change timestamps for `objects/info`, `refs/tags` and `config`. If all recorded stamps change or the server target changes, the project can become unavailable. Remove the project from the instance and explicitly add its checkouts again after verifying the repository.
- `Inquiry[T]`, `VcsBackend`, `Backends`, `MetadataDeriver`, and `MetadataDerivers` provide pure 4-target extension points answered by the single async `Machine` boundary (`RealMachine` / `FakeMachine`) in the root package. `pkgs/server/backends/git` implements `GitBackend` and `GitMetadataDeriver`.
- `SourceAdapter`, `SourceAdapters`, `MountProvider`, `MountProviders`, `compose_workspace_sources`, and `load_workspace_mounts` provide pure 4-target workspace source discovery and trust-isolated `workspace.mounts` resolution answered by `Machine::look`, `Machine::names`, `Machine::read_file` (1 MiB cap), and `Machine::real_path`. `serve` captures an explicit `HostEnv` snapshot once at startup for `list_workspace_sources`.

### Runs and GitHub

- `base_ref_plan`, `base_time_plan`, `candidate_plan`, `branch_batch_plan`, `final_facts_plan`, and `assemble_run_facts` describe the batched Git reads of `list_runs` as `Inquiry` values (design RUN-2, RUN-4), and `fold_runs` makes the reply. Each call gets `--no-optional-locks`, `-c core.quotePath=true`, `-c log.showSignature=false` and `-c color.ui=false`, and names commits by object ID. The server never runs `git fetch`.
- `GitHubSource` is the port for GitHub (design GH-1). `GhCliSource` runs `gh pr list` and `gh auth status`, and reads only the fields that the rules need. `pull_request_report` makes a `GitHubReport`: `Known` with the open pull requests and the merges, or `Unknown` with the reason.
- `ProfileSource` gives one profile of the person who uses the computer (design ACC-1): `GitHubProfileSource` on the port `GitHubSource`, `GitProfileSource` from the global `user.name` and `user.email`, and `LocalProfileSource` from `local_user` (`USER`, or `USERNAME` on Windows). `fold_profiles` marks the default: `GitHub`, then `Git`, then `Local`. A source that fails gives no profile. The app keeps the reply of `list_profiles` for 5 minutes.
- In the root package, `derive_runs` runs the plans with at most `max_tools_at_a_time` (8) tools at a time. The app keeps the `GitHubReport` of each project for 60 seconds, also a failure. `RealMachine::run` accepts `gh` only as `gh pr list` or `gh auth status` without the option that prints the token, delivers optional standard input (or closes standard input immediately when empty), sets `GH_PROMPT_DISABLED=1` and `GIT_TERMINAL_PROMPT=0`, and opens no console window.

### Bundle discovery

`list_workspace_sources` also gives the knowledge bundles of a workspace. A bundle is a folder of documents. The server searches the workspace root and the root of each available mount that has the `knowledge-base` role. Each of these is a scope.

- The server runs three strategies in each scope, in this order: `declared`, `okf-scan` and `legacy`. `BundleDiscoveryStrategies` holds the list and refuses two strategies with the same ID.
- `declared` reports the folders that a Project or Local `mission-control.toml` names in `[workspace.bundles.<name>]`, and the root of each mount. It always runs.
- `okf-scan` reports each folder whose `index.md` frontmatter has `okf_version`. It does not report a folder inside a folder that it reports. It goes down 32 levels and visits 8,192 folders in each scope. It visits each real folder one time, and it visits a link to a folder after the other folders, so a bundle gets its real location. It skips hidden folders, `node_modules`, `_build` and `target`.
- `legacy` reports the scope root and each top-level folder that has an `index.md`. It checks the first 64 top-level names in character order that are not hidden. Files are included in this count. In the workspace scope it also skips `openspec`.
- `declared` skips no folder.
- The kind of a bundle comes from its `index.md`, not from the strategy. With `okf_version` the kind is OKF with that version. Without it the kind is folder.
- When more than one strategy reports a folder, the reply has one bundle with all the strategies, in list order. The composer records the ID of the strategy that ran. When a workspace folder and a mount folder have the same real path, the reply has one bundle in the mount. When two other locations have the same real path, the reply keeps the location that is the real path, not a link to it.
- A folder whose real path is outside its scope has the status `EscapesContainer`. The server reads no file in it. A limit or an unreadable scope adds a problem and keeps the bundles that the strategy found before. The problem names the strategy, the container, and the limit and its kind (`folders`, `depth` or `names`) or the reason.

Configuration:

```toml
# mission-control.toml in the project or in the local file
[workspace.bundles.glossary]
path = "glossary"          # a relative path in the workspace

[workspace.discovery]
okf-scan = true            # default: true
legacy = false             # default: true
```

- `[workspace.bundles.<name>]` is valid only in a Project or Local file. A Local entry replaces a Project entry with the same name. The server refuses an entry in a System or User file, and an entry with an absolute path, with `.`, or with `..`, and it reports a problem that names the entry, the file and the reason.
- `[workspace.discovery]` turns `okf-scan` and `legacy` on or off. The order of precedence is Local, Project, User, System. `declared` cannot be turned off.
- The server reports a key that it does not know in `[workspace.discovery]` or in a bundle entry, and a `workspace.discovery` or `workspace.bundles` value that is not a table. An unknown discovery key does not change the defaults. A bundle entry with an unknown key stays when its path is valid.

### Bundle dictionaries

`list_workspace_dictionary` loads the RDF files of each available bundle, of each kind, and of each dictionary source. The Data Dictionary shows the terms of these files.

- A source is the folder of a dictionary (`.mission-control/dictionary/` or a mount with the `dictionary` role) or the folder of an available bundle (in the workspace or in a mount). Each source gives one named graph. For a bundle, the graph ID is the source ID of the bundle.
- The graph name of a bundle is its location, for example `kb/finance`. A bundle at the root of the workspace has the name `.`. A bundle in a mount has the name `<mount-name>:<location>`, for example `org-kb:.`.
- A bundle in the workspace is `read-only`. A bundle in a mount has the access mode of the mount.
- The server reads these extensions, in any letter case: `.ttl`, `.trig`, `.nt`, `.nq`, `.jsonld`, `.rdf` and `.owl`. It selects the format from the extension. It ignores other files. A bundle that has no RDF file gives no graph.
- The walk skips hidden entries, `node_modules`, `_build` and `target`. It also skips each folder that is the root of another bundle, dictionary or OpenSpec source. A file loads into the graph of the innermost source that contains it, and into one graph only.
- Limits: 32 folder levels, 4,096 RDF files for each source, and 16 MiB for each file. A file that is larger than the limit, a file that cannot be read, and a file with a syntax error give a problem that names the source and the path. The server continues with the other files.
- Containment: the real path of each folder and file must be inside the real path of the root of its source. This root is the workspace root for a source in the workspace, and the mount root for a mounted source. The server skips a symbolic link that leaves the root, and it adds a problem that names the path.
- Base IRI: the server gives the parser `https://mission-control.local/files/workspace/<path>` for a file in the workspace, and `https://mission-control.local/files/mount/<mount-name>/<path>` for a file in a mount. `<path>` is relative to the workspace root or the mount root. Each segment is percent-encoded. The IRI has no host path, so it is the same on each machine.
- JSON-LD files do not load remote contexts. A file that refers to a remote context gives a problem that names the file and the URL.
- Each entry has a `kind` (`concept`, `class` or `property`). An entry from a named graph of a TriG, N-Quads or JSON-LD file also has `source_graph`: the IRI of that graph, or `_:<label>` for a blank graph name.

### Login rules

- `Secret::of_bytes(bytes)` makes a secret from 32 random bytes or more. Its debug
  text is always `<secret>`. Only `to_text` gives the text.
- `Links` holds the links that the server gave. A link works for 10 minutes, and
  it can work more than one time. `redeem` gives the kind of view and the project
  of the link.
- `Sessions` holds two secrets for each session: a cookie value and a view key. A
  browser sends the cookie to each port of the machine, so another local server
  can read it. The browser keeps the view key for the origin of the server only.
- `Sessions::find` needs only the cookie. Use it for the static page and its
  script, and for nothing else. `Sessions::find_view` needs the cookie and the
  view key of one session. Use it for the hub and for the session check.
- `CookieName` contains the instance name and the port, such as `mc_stable_3090`.
  `set_cookie` gives the header value for the cookie. Do not put the view key in
  a cookie.
- `site_decision(port, host~, origin~)` checks the `Host` and the `Origin` of a
  request. The host must be `127.0.0.1:<port>`. The origin must be absent or
  `http://127.0.0.1:<port>`.

### Server record

- `ServerRecord` is the content of `server.json`. `Running` has the port, the
  version and the secret of the server. `Failed` has the time and the reason why
  the server did not start.
- `to_text` and `of_text` write and read the file. The text of `Running` contains
  the secret, so write it only to the private file of the instance.
- `of_text` raises `Damaged` or `NewerFormat`. These errors never contain a text
  from the file, because that text can be the secret.
- `to_text` writes format 2, where the record is a wrapper object:
  `{"format":2,"record":{"Running":{"port":...,"version":...,"secret":...}}}` or
  `{"format":2,"record":{"Failed":{"at":...,"failure":{"PortInUse":...}}}}`.
- `of_text` also reads format 1, which older versions wrote, with a `"state"`
  field and flat fields. After an upgrade, this version can still find
  and stop a server that an older version started. Each format reads only its
  own layout.
- `server.json` and `projects.toml` have the same rule for the format number: a whole number of 1 or more. A number above the newest known format (2 for both files) raises `NewerFormat`. A number above 2147483647 has the value 2147483647 in the error.

## Read a local design example

Use `read_review_files` for an OpenSpec proposal or design. Pass the workspace
reference, the packet document path and the text fingerprint of the revision.
Use the snapshot from the live reading packet to get base64 content. A call
without a snapshot lists the current links, file paths, media types and
fingerprints without file content. Never substitute that result for an
earlier packet's snapshot. A change to the document or a linked
file requires a refresh. Keep any comment draft with the earlier revision.

The server resolves each link from the file that contains it. It accepts
local HTML, style sheets, scripts, PNG, JPEG, GIF, WebP and SVG. A link cannot
leave the selected change. A missing, unsupported or refused file has a
reason on the link. A page can have up to 64 files, 256 links, eight levels
of references and 4 MiB in all, including the document.
