# Design

## Context

See [proposal.md](proposal.md) for the motivation. This section gives the current code that the design builds on. The author read each fact in the code on 2026-12-10, at commit `547882a4` of the local branch `campaign/extensions-wave-c`, after the merge of `run-extensions-in-rule-tests` and of `main` up to `5082a5fb`. The facts marked "seen" come from a scratch build without the guard on Windows 11 ARM64 (the x64 build of the command).

The store and the paths of the command:

- The shell makes one `FsStore(StoreRoot("/"))` for the machine (`apps/cli/shell/run.mbt:64-65`). The `Host` says: "The file system, rooted at its root: the store path `w/a.md` is `/w/a.md`" (`apps/cli/command/host.mbt:6`). `host.working_dir` is a `String` (`:11`).
- `store_text` joins the working folder and the text with `/`, splits on `/` only, and reads a path as absolute only when it starts with `/` (`apps/cli/command/paths.mbt:5-20`). `parent_text`, `within` and `display_path` also work on `/` text (`:33-58`). Each `kb` command gets its paths from these functions.
- `validate.mbt` and `extensions.mbt` have a second model: `is_windows_drive_path`, `to_os_path_str` and `to_file_tree_path` (`apps/cli/command/validate.mbt:258-295`). `to_os_path_str` changes each `\` to `/` on each platform (`:271`), which is wrong on Linux and macOS, where `\` is a character of a name. This code never ran on Windows, because the guard (`apps/cli/command/execute.mbt:19-31`) stops each `kb` command first.
- `@core.FolderPath` (`pkgs/server/core/folder_path.mbt`) is the typed path of the machine that `CODING_STANDARDS.md` section 6 names. It carries its platform. `FolderPath::resolve(text, base)` reads drive paths, `\\?\` paths, shares, a root without a drive (`\a`, on the drive of the base), one pair of double quotes, and `.` and `..`. It refuses `C:a` and device paths with `RelativePath` (`:226`, `:248`, `:255-260`). `contains` and `same_folder` ignore the case of letters on Windows (`:365-383`). It has no public function that gives its root or its names.
- A store path splits on `/` and `\` on each system (`pkgs/okf/path.mbt:16`), and an entry name cannot contain either (`pkgs/okf/types.mbt:237`). So the store cannot name a file of Linux or macOS whose name has `\`. `FsStore::list` leaves such an entry out (`pkgs/okf/fs/fs.mbt:129-130`).
- The path of the file of an extension declaration goes through the same text code: `read_extension` joins it to the folder of its configuration file with `store_text`, and treats a text with a drive with `is_windows_drive_path` (`apps/cli/command/extensions.mbt:222-278`, `:69-80`). `check_extension_file` changes it to a path of the system with `to_os_path_str` (`:101-218`). `kb validate` reads these files through `run_extensions` (`:303-344`). Since the merge of `run-extensions-in-rule-tests`, `kb rules test` reads them too: `test_extensions` collects the extension names of the packs with test cases and calls `load_extensions` (`apps/cli/command/rules.mbt:399-421`, `apps/cli/command/extensions.mbt:350-357`). The fixture folder of a test case is `store_text("/" + parent_text(path), fixture)` (`rules.mbt:576`).

Code that the merge of `main` added, and that this change does not touch:

- The fix "preserve Windows UNC roots" of #139 is in `TargetPath` of the draft factory check `checks/drafts/user-docs-quality/check.mbtx:66-100`. It is a standalone script that reads the files of a documentation folder by itself and does not run the `kb` commands, so the refusal of a network path (PATH-2) does not apply to it. It also changes each `\` to `/` on each system (`:73`), as `to_os_path_str` does. That is a fault of the script on Linux and macOS, out of scope here.
- The `product` noun of #138 (`mission-control product list`) is a command of a project: it asks the server through the launcher and reads no store path (`apps/cli/command/product.mbt:153-235`). It is `Command::Product`, not `Kb` (`pkgs/contracts/contract.mbt:9`, `:14`), so the guard never stopped it. #138 also adds the built-in profile `product` to `kb validate` and `kb profiles` (`apps/cli/command/validate.mbt:456`, `rules.mbt:641`, `:650`). The profile reads the documents that the store already loaded and has no path code.

The file system store:

- `FsStore` refuses each path whose real path is outside its root, and lists a link only when its target is inside the root (`pkgs/okf/fs/fs.mbt:94-112`, `:136-147`).
- A probe showed that `FsStore(StoreRoot("C:/"))` reads files on Windows (seen). `StoreRoot` keeps `C:/` as the root of the drive (`pkgs/okf/provider/provider.mbt:73-83`).
- An error of `FsStore` goes through `StoreRoot::relative_message`, which removes the root from each path of the message (`pkgs/okf/fs/fs.mbt:39-45`). With the root `/`, the message for `/C:/Users/...` showed `C:/Users/...` (seen).
- `FsStore::list` calls `@fs.readdir(include_hidden=false)` (`pkgs/okf/fs/fs.mbt:124`). In `moonbitlang/async`, "hidden" is a name that starts with `.` on Linux and macOS, and the attribute `FILE_ATTRIBUTE_HIDDEN` on Windows (`moonbitlang/async/src/fs/dir.c:177-190`). So on Windows the store lists `.claude`, `.dev` and each other dot folder without the attribute, and `load_set` reads their files.
- `FsStore::list` raises for the whole folder when `@fs.kind` of one entry fails (`pkgs/okf/fs/fs.mbt:133-135`). The listing of `C:\` failed on `DumpStack.log` with "Access is denied" (seen).

The search for bundles:

- `@okf.discover(set, under~)` leaves out an entry when its path relative to `under` has a name that starts with `.` (`pkgs/okf/knowledge.mbt:62-67`, `:115-119`). `load_bundle` applies the same rule relative to the root of the bundle (`pkgs/okf/bundle.mbt:36-46`).
- Four calls in the CLI load a set below a folder and then call `discover(set)` without `under`, so the rule sees the full path: `is_bundle_root` (`apps/cli/command/paths.mbt:102`), `pack_paths` (`apps/cli/command/rules.mbt:135`), the rule plan of `kb rules list` (`rules.mbt:263`) and `roots_of` (`apps/cli/command/validate.mbt:120`). `fixture_knowledge`, which `kb rules test` calls for each fixture, passes `under` (`rules.mbt:423-433`). An in-memory test showed that a bundle under `/.t3/w/docs` is invisible and one under `/w/docs` is found (seen).
- The server has no such call. Its fixture reader gives paths relative to the fixture (`pkgs/server/rule_plan.mbt:101-200`, read by `pkgs/server/core/rule_plan_reply.mbt:765`), and the other server code calls `load_bundle` with the root of the bundle (`pkgs/server/scorecards.mbt:1015`, `pkgs/server/analysis_cache.mbt:517`, `pkgs/server/core/knowledge.mbt:500`).

The output:

- The label of a bundle is its root relative to the working folder when each bundle is below it, and else the full store text, such as `srv/kb` (`apps/cli/command/validate.mbt:842-863`). A label cannot contain `:` (`pkgs/okf/types.mbt:49-60`). So on Windows the label `C:/Users/ana/kb` of a bundle outside the working folder fails with "cannot name the bundle". The scratch build did not try this case.
- `--stdin` reads a label back: first relative to the working folder, and then as a full store text (`validate.mbt:143-160`).
- The text form of a finding names the file with `display_path` (`validate.mbt:760-792`). The `source` of a `rule` record and the `pack` and `fixture` of a `test` record are display text from `display_path` (`apps/cli/output/record.mbt:86`, `:121-123`).
- The `project` records already have the path of the platform, such as `C:\code\docs` (`apps/cli/command/launch_test.mbt:1182`).

The tests:

- The in-memory host of the unit tests and of `tests/cli-acceptance` has the platform `Linux` and the working folder `/w` (`apps/cli/command/command_test.mbt:3-30`, `tests/cli-acceptance/world_wbtest.mbt:450-460`).
- The launch scenarios skip the tag `@unix` on Windows (`tests/launch-acceptance/acceptance_wbtest.mbt:19-30`). Each scenario with a `kb` command has `@unix` (`tests/launch-acceptance/features/extensions.feature:31-32`, `:131`, `:197`, `:252`, `:310`), and the change `run-extensions-in-rule-tests` added three more for `kb rules test` (`:483`, `:537`, `:601`). Each of these has a comment that says that the `kb` commands do not run on Windows yet (`:31`, `:128`, `:251`, `:482`).
- The Release workflow runs the real extension module only with the programs for Linux and macOS (`.github/workflows/release.yml:283-320`, `:365-385`).

## Goals / Non-Goals

**Goals:**

- Each `kb` command works on Windows with the paths that a Windows user types, in the native and the wasm forms.
- One model of a path of the machine in the CLI: `@core.FolderPath`. No text path code with `/` or `\` in the commands.
- The same rules on each system for the search of bundles, the hidden entries of a listing and the JSONL records.
- A message names the path that the command read.
- Each rule that differs on Windows has a test that runs on each machine, with the platform as a value.

**Non-Goals:**

- Network paths and paths relative to the current folder of a drive (see PATH-2).
- A change of `Host.working_dir` to a typed path. The command parses it once for each `kb` command (PATH-1). The other commands keep their code.
- A change of the server, except the new public functions of `FolderPath`.

## Decisions

The worked example is Ana's project on Windows. Her working folder is `C:\Users\ana\.t3\worktrees\shop`, a worktree below a dot folder. It has the bundle `docs`, the pack `rules\notes.yaml` with the test fixture `rules\fixtures\open-ticket`, and `mission-control.toml` with `kb.use = ["rules/notes.yaml"]`. Her team keeps a second bundle at `D:\kb`.

```text
PS C:\Users\ana\.t3\worktrees\shop> mission-control kb validate docs\releases\1.4.md D:\kb
```

### PATH-1. A user path is a `FolderPath`

Each `kb` command reads each path text with one function, and gets a `@core.FolderPath`:

```moonbit
/// The paths of one run of a `kb` command.
priv struct RunPaths {
  /// The working folder, with the platform of the host.
  working : @core.FolderPath
}

priv suberror PathRefused {
  DriveRelative(String)   // `C:x`
  NetworkPath(String)     // `\\server\share\x`, `\\?\UNC\...`, also as the working folder
  NotAPath(String)        // a device path such as `\\.\x`, or an empty text
  BackslashInName(String) // Linux and macOS: `notes\old`
}

fn RunPaths::of_host(host : Host) -> RunPaths raise PathRefused
fn RunPaths::resolve(self : RunPaths, text : String) -> @core.FolderPath raise PathRefused
fn RunPaths::store_dir(self : RunPaths, path : @core.FolderPath) -> @okf.StoreDir raise PathRefused
fn RunPaths::folder_of(self : RunPaths, dir : @okf.StoreDir) -> @core.FolderPath
fn RunPaths::shown(self : RunPaths, path : @core.FolderPath) -> String  // text form (OUT-1)
fn RunPaths::written(self : RunPaths, path : @core.FolderPath) -> String  // JSONL form (OUT-1)
```

`RunPaths::of_host` parses `host.working_dir` with the platform of the host (`host_core_platform`, `apps/cli/command/validate.mbt:249`). `resolve` calls `FolderPath::resolve(text, working)`. The paths of a configuration file (`@config` locations), of `kb.use`, of a fixture and of an extension declaration go through the same function, with the folder of their file as the base.

In the example, `docs\releases\1.4.md` gives `C:\Users\ana\.t3\worktrees\shop\docs\releases\1.4.md`, and `D:\kb` gives `D:\kb`.

`store_text`, `display_path`, `parent_text`, `within`, `is_windows_drive_path`, `to_os_path_str` and `to_file_tree_path` go away. A parent is `FolderPath::parent`, and "below" is `FolderPath::contains`. `to_file_tree_path` becomes `@config.FileTreePath::from_native(path.to_string(), platform)`.

`pkgs/server/core` gets two public functions, because the CLI must map a `FolderPath` to a store path:

```moonbit
pub(all) enum FolderVolume {
  Slash                                  // `/` of Linux and macOS
  Drive(Char)                            // `C:\`, the letter in upper case
  Share(server~ : String, share~ : String)
}
pub fn FolderPath::volume(self : FolderPath) -> FolderVolume
pub fn FolderPath::names(self : FolderPath) -> ReadOnlyArray[String]
```

`FolderPathError` gets the case `DriveRelative(String)`, which `resolve` raises for `C:a` in place of `RelativePath`. The CLI then gives a message for this case without a second copy of the rule.

Alternatives:

- Keep the text paths and add `\` and drives to `store_text` (the scratch build). Rejected: it changes `\` to `/` on each system, so a name with `\` on Linux becomes two names. It is a third model of a path, and the standards say "a path has a type".
- A new path type in the CLI. Rejected: `FolderPath` already has the rules of the three systems and their tests, and the standards name it.
- Change `Host.working_dir` to a `FolderPath`. Rejected for this change: each test host of the CLI and of the acceptance suites changes, and the other commands parse the folder already. A later change can do it.

### PATH-2. The path forms that the command reads and refuses

| Text on Windows | Result |
| --- | --- |
| `C:\x`, `C:/x`, `c:\x` | the drive `C:` and the names |
| `"C:\x"` | the same: `FolderPath` removes one pair of double quotes |
| `\\?\C:\x` | `C:\x` |
| `\x` | `x` on the drive of the working folder |
| `x\y`, `x/y`, `..\y` | relative to the working folder |
| `C:x` | refused, `DriveRelative`, exit 2 |
| `\\server\share\x`, `\\?\UNC\server\share\x` | refused, `NetworkPath`, exit 2 |
| `\\.\x`, `\\\x` | refused, `NotAPath`, exit 2 |

On Linux and macOS, a name with `\` is refused with `BackslashInName`, exit 2. A store path cannot name it (see Context), and before this change the command read it as two names.

The messages:

```text
mission-control: the path 'C:acme_retail' has a drive and no '\' after it. Windows reads it from the current folder of drive C:, which the command cannot know. Give 'C:\<folder>\acme_retail', or a path without a drive.
mission-control: the kb commands do not read a network path yet: '\\fileserver\team\kb'. Map the share to a drive letter, or copy the files to a local folder.
mission-control: '\\.\x' is not a path of a file or a folder.
mission-control: the path 'notes\old' has a name with '\', which the kb commands cannot read.
```

A refused target ends the command with the usage exit code 2, as a missing target does. A working folder on a share ends each `kb` command with 1, because the user gave no wrong argument.

Network paths are refused and not supported, for three reasons. A repository on a share is rare, and Git warns against it. The only share that a CI machine has is an administrator share such as `\\localhost\C$` (a guess: GitHub runners have administrator rights, a developer machine often does not), so no test in CI could show that the support works. And the type keeps the case `Share`, so a later change can add the share as a volume of the machine store (STORE-1) without a change of this design.

Alternative: support `C:x` with the current folder of each drive. Rejected: Windows keeps it in the environment of `cmd.exe` as `=C:` variables, which PowerShell and other shells do not set, so the result would depend on the shell.

### PATH-3. The store path of a machine path

The machine store (STORE-1) and the CLI must agree on one rule for the first name of a store path. The rule is in `okf/provider`, which builds on each target, so that the CLI and the store use one copy:

```moonbit
pub(all) enum MachineLayout {
  RootSlash      // Linux and macOS: the store path is the names below `/`
  WindowsDrives  // the first name is a drive, such as `C:`
}
pub(all) enum MachineVolume {
  Root
  Drive(Char)
}
pub fn MachineLayout::split(self : MachineLayout, segments : ArrayView[String]) -> (MachineVolume, ArrayView[String])?
pub fn MachineVolume::segment(self : MachineVolume) -> String?   // `C:` for `Drive('C')`, `None` for `Root`
```

`RunPaths::store_dir` maps `FolderVolume::Slash` to the names, `Drive(c)` to `[c + ":"] + names`, and refuses `Share` with `NetworkPath`. On Linux and macOS it refuses a name that has `\` with `BackslashInName`. `RunPaths::folder_of` is the inverse. Laws state the round trip (TEST-1).

In the example, `C:\Users\ana\.t3\worktrees\shop\docs` is the store path `C:/Users/ana/.t3/worktrees/shop/docs`, and `D:\kb` is `D:/kb`.

### STORE-1. One machine store with a volume for each drive

`okf/fs` gets a store of the whole machine:

```moonbit
pub fn MachineStore::MachineStore(layout : @provider.MachineLayout) -> MachineStore
pub impl @provider.DocumentStore for MachineStore
```

In the layout `RootSlash`, it is the store of the root `/`, as today. In the layout `WindowsDrives`, `MachineLayout::split` takes the drive from the first name, and the store reads the other names below `C:/`. A store path whose first name is not a drive is not found. The listing of the root of the store is empty on Windows: the drives are not files, and `moonbitlang/async` has no call that lists them. No `kb` command lists the root on Windows, because `\` resolves to the drive of the working folder (PATH-2).

The shell gives the layout from its platform in `apps/cli/shell/run.mbt`, where it already maps `@async.platform` to the two platform types. It adds no new function for the platform of the machine.

`MachineStore` and `FsStore` share their code in `okf/fs`, with a private value for the confinement: inside a root for `FsStore`, and the whole machine for `MachineStore` (STORE-2).

```mermaid
flowchart LR
    T["docs\releases\1.4.md"] -->|RunPaths::resolve| F["FolderPath C:\Users\ana\.t3\worktrees\shop\docs\releases\1.4.md"]
    F -->|RunPaths::store_dir| S["store path C:/Users/ana/.t3/worktrees/shop/docs/releases/1.4.md"]
    S -->|MachineLayout::split| V["volume C: + Users/ana/..."]
    V --> R["read C:/Users/ana/.t3/worktrees/shop/docs/releases/1.4.md"]
    F -->|RunPaths::shown| M["text: docs\releases\1.4.md"]
    F -->|RunPaths::written| J["JSONL: docs/releases/1.4.md"]
```

Alternatives:

- One `FsStore` rooted at the drive of the working folder. Rejected: `D:\kb` in the example fails, and a link from `C:` to `D:` is outside the root and is refused.
- One store rooted at the root of each bundle or target. Rejected: the command looks for the configuration and for the bundle roots from the working folder upward (`enclosing_root`, `pack_paths`), and a project file names packs above the bundle.
- Read the files with `FolderPath` and `@fs`, without the `DocumentStore` trait. Rejected: the unit tests and `tests/cli-acceptance` give the command an in-memory store. A typed store path keeps them.
- A store that changes `/C:/x` to `C:/x` inside `FsStore`. Rejected: it hides the drive in the type of the store path, and each error would name a wrong path.

### STORE-2. Links and confinement of the machine store

`MachineStore` follows each link, also a link to another drive, and lists a link when its target exists. This is the behavior of the root `/` on Linux and macOS today, where each real path is inside the root. On Windows, a link from `C:\code\kb` to `D:\kb` is common (a junction to a second disk).

`FsStore` with a folder as its root keeps each rule of confinement. The server and other callers that give a store to a user folder do not change. Only the CLI uses `MachineStore`, and the CLI already had a store of the whole machine.

The CLI keeps its own checks of a project file (`check_extension_file`, `check_cli_policy_file_size`), which compare real paths with the project folder through `host.real_folder_strict`. They now get `FolderPath` values, and not text from `to_os_path_str`.

### STORE-3. Errors that name the real path

An error of `MachineStore` names its location as the full store path, with the drive (`FileAt(C:/Users/ana/kb/a.md)`). Its message keeps the text of the system, with each path that the system gave. `MachineStore` does not call `StoreRoot::relative_message`: its store paths are the paths of the machine, so a message has nothing to hide. `FsStore` keeps `relative_message`.

The CLI shows a store error with one function. It maps the location to a `FolderPath` with `RunPaths::folder_of`, and shows it with `RunPaths::shown`:

```text
mission-control: cannot read 'C:\Users\ana\kb\a.md': Access is denied.
```

Today the CLI writes `@debug.to_string(e)` of a store error, such as `Failed(DirectoryAt(...), "...")`. Each such message changes to the form above.

### LIST-1. Hidden entries are the same on each system

`FsStore` and `MachineStore` leave out each name that starts with `.`, on each system, and keep `include_hidden=false`, which leaves out the entries with the attribute "hidden" on Windows. A Git checkout then gives the same listing on Linux, macOS and Windows, because Git keeps no attribute, and Git for Windows sets "hidden" only on `.git` (`core.hideDotFiles = dotGitOnly`, a guess for the default of each installation).

In the example, the command no longer reads the files below `.t3`, `.claude` or `.dev` of the worktree. Before, on Windows it read them with `load_set` and then `discover` left them out.

Alternatives:

- Only the name rule. Rejected: a Windows folder of a user can have `desktop.ini` or `Thumbs.db` with the attributes "hidden" and "system". The command would read them as assets, and a lock on `Thumbs.db` would fail the load.
- Only the attribute (today). Rejected: the command reads the dot folders on Windows only, and the result of a load is different on each system.

### LIST-2. An entry that the store cannot read

`@provider.EntryKind` gets a third case:

```moonbit
pub(all) enum EntryKind {
  File
  Directory
  /// The store cannot read the kind of the entry. It never reads or follows the entry.
  Unreadable(String)
}
```

`FsStore::list` and `MachineStore::list` give an entry whose `@fs.kind` fails, or a link whose real path fails, as `Unreadable` with the message of the system, and list the other entries. A broken link stays out of the listing, as today.

`load_set` raises `Failed(FileAt(path), reason)` for each `Unreadable` entry below the loaded folder. It cannot know if the entry is a Markdown file or a folder with Markdown files, so it never skips one. This keeps the requirement "Read failure": a load reports a store error that names the file.

So a walk that needs only one entry, such as `entry_at`, `is_listed` and the search for a bundle above the working folder, works in a folder with such an entry. A load of the folder fails with a message that names the entry. On Windows, `C:\DumpStack.log` no longer stops the listing of `C:\`, and `kb validate C:\` fails with `cannot read 'C:\DumpStack.log': Access is denied.`.

Alternatives:

- Skip the entry with no word. Rejected: a validation of a bundle with a file that the command did not read passes, and nobody sees the gap.
- Skip the entry and print a warning. Rejected: the result is still a pass that is not complete, a warning in a CI log is easy to miss, and the `DocumentStore` trait has no channel for a warning, so each store would need a new method.
- Fail the listing (today). Rejected: a walk that needs another entry of the same folder fails, and the error names the folder and not the entry.

This is a breaking change of `moonrockz/okf`: code that matches each case of `EntryKind` must add `Unreadable`. In this repository, `load_set`, the conformance tests and the stores make entries, and only `load_set` matches the kind.

### DOT-1. The dot rule is relative to the search

The four calls of the Context pass `under`: the folder whose set they loaded. `is_bundle_root` passes the folder of the `index.md`. `discover` does not change, but its text says that the rule applies to the names below `under`.

In the example, the walk from `C:\Users\ana\.t3\worktrees\shop\docs\releases` upward reads `docs\index.md`, and `discover` sees only `index.md` below `docs`. The bundle is found.

A law in `tests/okf-laws` states the rule: for each generated set and each prefix, also a prefix with names that start with `.`, `discover(prefixed set, under=prefix)` gives the bundles and strays of `discover(set)`, moved below the prefix.

Alternative: change `discover` to ignore dot names in `under` and above it, so that each call works without `under`. Rejected: the default `under` is the root of the store, and a caller that gives no `under` asks for the rule from the root. The fault is in the four calls, and the law keeps the rule clear.

### OUT-1. The form of a path in the output

| Where | Form | Example on Windows | Example on Linux |
| --- | --- | --- | --- |
| A message to a person | the form of the platform, `FolderPath::to_string` or the names below the working folder with `FolderPath::separator` | `docs\releases\1.4.md`, `D:\kb\a.md` | `docs/releases/1.4.md`, `/srv/kb/a.md` |
| The text form of a finding, a rule source, a test result | the same | `docs\releases\1.4.md:3: error ...` | `docs/releases/1.4.md:3: error ...` |
| A JSONL record of a `kb` command | `/` between names; below the working folder relative; else the absolute path with `/`, such as `D:/kb/a.md` | `docs/releases/1.4.md` | `docs/releases/1.4.md` |
| A bundle label and a bundle path | not a path of the machine; `/` on each system (OUT-2) | `docs`, `/releases/1.4.md` | the same |

The JSONL form makes a run in the same folder layout write the same records on each system, and a record that `--stdin` reads works on each system. The text form is what a Windows user can paste into Explorer or PowerShell. The tutorial suite of `add-user-and-integrator-tutorials` changes `\` to `/` in the actual output on Windows (its MARK-3), so its expected output works with this text form.

The CLI keeps the typed path until it writes the line. `RuleRecord.source`, `TestRecord.pack` and `TestRecord.fixture` get the JSONL form in a record and the text form in the text line. A `project` record keeps its path of the platform (out of scope).

Alternative: `/` in the text form also. Rejected: a Windows user sees paths that no tool of the system gives, and a message such as `cannot read 'C:/Users/...'` does not look like the path that the user typed.

### OUT-2. The label of a bundle outside the working folder

A label cannot contain `:`. On Windows, the label of a bundle outside the working folder is the drive letter followed by the names, such as `D/kb` for `D:\kb`. On Linux and macOS it stays the names below `/`, such as `srv/kb`.

`--stdin` reads a label first relative to the working folder, as today. When no bundle is there, on Windows it reads a first name of one letter as a drive (`D/kb` is `D:\kb`). On Linux and macOS it reads the label below `/`, as today. Because the relative folder comes first, a folder `D` in the working folder wins, as a folder `srv` does on Linux today.

Alternatives:

- `D-/kb`, from the rule of `BundleLabel::of_parts` that changes `:` to `-`. Rejected: the form is new to each user, and `D` is the form of Git Bash and WSL (`/d/kb`, `/mnt/d/kb`).
- A label with `..` relative to the working folder. Rejected: it cannot name another drive, and it changes the labels on Linux and macOS.

### OUT-3. One folder with two spellings

On Windows, `C:\Code\Docs` and `c:\code\docs` are one folder. The CLI keeps the roots of the bundles in a map by `FolderPath::canonical_key`, and checks "below" with `FolderPath::contains`, which ignores the case of letters on Windows. The label and the messages use the first spelling that the command met. On Linux and macOS the comparison stays exact, as today.

### TEST-1. Tests

Each rule that differs on Windows is a pure function with the platform as a value, so its unit test and its law run on each machine:

1. Unit tests in `apps/cli/command` with an in-memory host whose platform is Windows and whose working folder is `C:\w`. The store paths start with `C:/w/`. They cover each row of the table of PATH-2, the dot folder, the label `D/kb` and its read back, two spellings, an unreadable entry in a `MemoryStore` double, and each form of OUT-1. The tests that state the refusal (`apps/cli/command/command_test.mbt:166-173`, `apps/cli/command/launch_test.mbt:1185-1190`) change to tests that the commands run.
2. Unit tests in `pkgs/server/core` for `FolderPath::volume`, `FolderPath::names` and `DriveRelative`, and in `pkgs/okf/provider` for `MachineLayout::split` with both layouts.
3. Laws in `tests/cli-laws`, with generated paths for each platform: `folder_of(store_dir(p)) == p` for each path with a drive or `/`; `store_dir(folder_of(d)) == d` for each store path with a drive on Windows; `resolve(shown(p), working)` is the same folder as `p`; `resolve(written(p), working)` is the same folder as `p`; on Linux and macOS a name with `\` is refused and never split; each label of OUT-2 reads back to its folder.
4. The law of DOT-1 in `tests/okf-laws`.
5. A new feature `tests/cli-acceptance/features/windows.feature` with a step `Given the command runs on Windows in "C:\w"`, which gives the in-memory world the platform Windows and puts its files below `C:/w`. It has a scenario for each scenario of the ADDED requirements of `cli/kb-validate` and `cli/kb-rules`. It runs on each CI machine, because the host is in memory.
6. `pkgs/okf/fs` tests of `MachineStore` on the real layout of the machine: the conformance tests with a temporary folder as the prefix, a dot folder without the attribute "hidden" on Windows, an unreadable entry (`chmod 0444` on a folder on Linux and macOS, `icacls /deny` on Windows), and on Windows a link to another drive when the machine has one. A new step of `.github/workflows/smoke-tests.yml` runs them with `--target native` on Windows.
7. The launch scenarios: `@unix` and the comment "do not run on Windows yet" go away from each scenario with a `kb` command in `tests/launch-acceptance/features/extensions.feature`, also from the three scenarios of `kb rules test` that `run-extensions-in-rule-tests` added. The scenarios with `@native_form` or `@wasm_form` keep that tag. New scenarios with the real command: a worktree below a dot folder (each system), a drive path with `\` and the text form `docs\...` (`@windows`), a network path that the command refuses (`@windows`). The smoke tests run them on Windows in the native and the wasm forms.
8. The Release workflow sets `extension: true` for `windows-x64` and `windows-arm64`, and runs `mission-control.exe` in the step of the real module.
9. A run of each `kb` command on this Windows ARM64 machine, by hand, in the native and the wasm forms, recorded in issue #106 (task - `run-extensions-in-rule-tests` is in the integration branch (`547882a4`), and this branch has it. This change rewrites the code of `kb rules test` that it added: the fixture folder of a test case (`rules.mbt:576`) and the read of the extension files through `load_extensions` (PATH-1). This change removes `@unix` from its three launch scenarios, so its `kb rules test` runs on Windows.
- `add-user-and-integrator-tutorials` (branch `wave-c/tutorials`) lands after this change and depends on it. Its design and requirements already say that each tutorial runs on Linux, macOS and Windows with no skip. Its suite refuses a temporary folder below a dot folder until this change merges (its SUITE-2), and its task 5.7 and its run of each chain on Windows wait for this change. It depends on four parts of this change: the refusal goes away (PATH-1), a path with `/` works on Windows (PATH-2), a bundle below a dot folder is found (DOT-1), and the text form on Windows differs from the text form on Linux only in `\` (OUT-1), which its comparison changes to `/` (its MARK-3). This change does not run the tutorials, because they are not in the integration branch yet. A bullet of the workflow follow-up of [tasks.md](tasks.md) tells its author when this change is in the integration branch.
ement "Tutorials on Windows" and the first section of each tutorial, and adds the PowerShell forms that its MARK-2 needs. When it lands first, this change must make each tutorial pass on Windows.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The wasm form of the command on Windows reads paths through `moonrun`, which no test ran with a drive path (a guess that it works as the native form). | The launch scenarios run the wasm form on Windows (TEST-1 item 7), and task 7.2 runs each command in the wasm form. |
| A link to another drive was never tested in CI. A GitHub Windows runner has `C:` and `D:` (a guess for each runner image). | The `pkgs/okf/fs` test makes the link when a second drive exists, and reports a skip with the reason on a machine with one drive. Task 7.2 uses `subst` to make a second drive on this machine. |
| `EntryKind::Unreadable` breaks code outside this repository that matches each kind. | The proposal marks it as breaking. The modules are before 1.0 and share one version. |
| A new case `DriveRelative` of `FolderPathError` changes the case that `resolve` raises for `C:a`. | Task 2.2 finds each match on `RelativePath` in the server and the CLI and keeps its behavior. |
| The text form on Windows has `\`, so a test that compares the text output must know the platform. | The text form comes from `FolderPath::separator`, and the tests give the platform as a value. The JSONL form is the same on each system. |
| A project file with `\` in `kb.use` works on Windows and fails on Linux. | Out of scope. The guide says to use `/` in a project file. |
| A text output on Windows that differs from Linux in more than `\`, such as an absolute path `C:\...`, fails a tutorial of `add-user-and-integrator-tutorials` on Windows. | The tutorials run in a temporary folder and show paths below it, which OUT-1 gives as relative paths. Task 4.3 checks that the text form of each `kb` output below the working folder differs from Linux only in `\`. |
| The CLI reads no files of dot folders on Windows after LIST-1. A user who keeps a bundle in a dot folder below the search loses it on Windows. | This was already the rule of `discover` on each system, so no bundle in such a folder was ever validated. |

## Migration Plan

No migration of data. A user on Windows can run the `kb` commands after the release. A user on Linux or macOS sees three changes: a bundle below a dot folder is found, a target with `\` in a name is refused with a message, and a message of a store error has the path in place of a debug text. Code that uses `moonrockz/okf` and matches `EntryKind` adds the case `Unreadable`.

## Open Questions

- The default of `core.hideDotFiles` of Git for Windows (LIST-1) is a guess. Task 7.2 checks it on this machine. A different default does not change the design: the name rule hides each dot folder on each system.
