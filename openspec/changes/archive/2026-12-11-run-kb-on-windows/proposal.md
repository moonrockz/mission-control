# Proposal

## Why

The `kb` commands stop on Windows with `mission-control: 'kb validate' does not support Windows yet` (`apps/cli/command/execute.mbt:19-31`). A Windows user cannot validate a bundle, list or test rules, or run an extension check. The owner decided on 2026-12-10, in issue #106: make the `kb` commands work on Windows in wave C of the extensions campaign.

A scratch build without the guard showed why the guard is there. Each of these faults is real, and some of them are also faults on Linux and macOS:

- The command uses one file store with the root `/` for the whole machine (`apps/cli/shell/run.mbt:64`). On Windows the store path of a bundle becomes `/C:/Users/...`, and each read fails with "The filename, directory name, or volume label syntax is incorrect". The message removes the root `/`, so it shows `C:/Users/...` and hides the bad path.
- The command reads a path as text with `/` between names (`apps/cli/command/paths.mbt`). `C:\Users\x` is one name there. Other code (`validate.mbt`, `extensions.mbt`) has a second model of a Windows path, which never ran.
- On each system, a bundle below a folder whose name starts with `.`, such as `~/.t3/worktrees/repo/docs`, is invisible: "no OKF bundle is at or above". The search applies the rule for dot names to the full path, and not only to the part below the folder of the search.
- A listing of a folder fails as a whole when the store cannot read the kind of one entry, such as `C:\DumpStack.log` ("Access is denied").
- A bundle outside the working folder gets the label `C:/Users/...`, which a label cannot have (`:` is not allowed), so the command stops with "cannot name the bundle". This is a finding from the code; the scratch build did not try it.

## What Changes

- The `kb` commands (`kb validate`, `kb rules list|show|check|test`, `kb profiles list|show`) run on Windows, in the native and the wasm forms of the command.
- The command reads each path that a user gives as a typed path of the machine, with the rules of the platform: drive paths (`C:\x`, `C:/x`), a path in double quotes, `\\?\C:\x`, a path with a root and no drive (`\x`), and relative paths with `\` or `/`.
- The command refuses a path relative to the current folder of a drive (`C:x`), a network path (`\\server\share\x`) and a device path (`\\.\x`) with a message that names the path and the reason, and exits with 2. On Linux and macOS, it refuses a path of the command line with a name that contains `\`, which the store cannot name. Before, the command read such a name as two names. In a committed file (`kb.use`, a fixture, an extension declaration), `\` stays a separator on each system, as it is today on Linux and macOS.
- The command reads the files of the machine through one store that has each drive of Windows as a volume. A link can go to another drive, as a link can go to each folder on Linux and macOS.
- A search for bundles ignores a name that starts with `.` only below the folder of the search. A bundle in `~/.t3/worktrees/repo/docs` is found on each system.
- A listing of a file system store hides the same entries on each system: each name that starts with `.`, and on Windows also each entry that has the attribute "hidden". Before, Windows hid only the entries with the attribute, so the command read `.claude`, `.dev` and the other dot folders there.
- **BREAKING** (`moonrockz/okf`): a listing gives an entry whose kind the store cannot read as an unreadable entry with its reason, and the listing of the folder does not fail. A load that comes to such an entry fails with an error that names it. Code that matches each kind of an entry must add the new kind.
- Each message of the `kb` commands names the path of the machine in the form of the platform, such as `C:\Users\ana\kb\a.md`. The text output gives a path below the working folder with the separator of the platform. The JSONL records give each path with `/`, also in a message or a reason, and name no absolute folder of the host, except a path outside the working folder and outside each target, such as a rule pack that `kb.use` of a project file in a parent folder names, which they give absolute with `/`. So a run in the same folder layout writes the same records on each system. This closes the CLI part of issue #152.
- On Windows, a bundle outside the working folder has a label whose first name is the drive letter, such as `C/Users/ana/kb`. `kb validate --stdin` reads such a label back.
- On Windows, two spellings of one folder or file that differ only in the case of letters, or in dots and spaces at the end of a name, are one folder or file. Before, two spellings of a file target made the command skip the file with no report.
- On Windows, a path longer than 260 characters gives a message that names the limit, and not "does not exist".
- The launch scenarios of the `kb` commands run on Windows in the smoke tests. The Release workflow runs the real extension module with the programs for Windows x64 and Windows ARM64 also.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `cli/configuration`: the requirement "Configuration on Windows" no longer says that the knowledge commands do not support Windows.
- `cli/kb-validate`: the paths of targets on Windows, the path forms that the command refuses, the bundles below a dot folder, the label of a bundle outside the working folder, two spellings of one folder, an entry that cannot be read, and the form of a path in the messages, the text output and the JSONL records.
- `cli/kb-rules`: the paths of packs and fixtures on Windows, and the form of a path in the output of the rule commands.
- `okf/providers`: the machine store with a volume for each drive, the hidden entries of a file system store, and the entry that a store cannot read.
- `okf/documents`: the exclusion of dot names applies only below the root of a bundle or of a search.
- `tooling/ci`: the real extension module runs with the programs for Windows before a release, and the smoke tests run the launch scenarios of the `kb` commands on Windows.

## Tracking

GitHub issue #106, landing wave C of the extensions campaign. The campaign has no Beads issue.

This change interacts with two other changes of wave C:

- `run-extensions-in-rule-tests` is in the integration branch, and this branch has it. It made `kb rules test` read the files of extensions, and it added three launch scenarios of `kb rules test` with the tag `@unix`. This change reads those paths as typed paths and removes `@unix` from those scenarios.
- `add-user-and-integrator-tutorials` (branch `wave-c/tutorials`) lands after this change. It expects each tutorial to run on Windows with no skip, and its runs on Windows wait for this change: the `kb` commands, paths with `/`, a temporary folder below a dot folder, and a text output that differs from Linux only in `\`.

## Impact

Published modules that change:

- `moonrockz/okf`: `okf/provider` gets the layout of a machine store (a root `/`, or a volume for each drive) and the unreadable kind of an entry (**BREAKING** for code that matches each kind). `okf/fs` gets the machine store, one rule for hidden entries on each system, and unreadable entries in a listing. The text of `discover` states that the dot rule is relative to `under`.
- `moonrockz/mission-control-server`: `pkgs/server/core` `FolderPath` gives its root and its names, and refuses a path relative to the current folder of a drive with its own error case. The server does not change its behavior.
- `moonrockz/mission-control-cli`: the guard goes away. the new pure package `apps/cli/paths` reads each user path, configuration path and declaration path as a `FolderPath`, maps it to a store path, and gives paths in the form of the output, and `apps/cli/command` uses it. `apps/cli/shell` gives the machine store.

Other files: `apps/cli/README.md`, `docs/guides/` (the guides that name the paths of the `kb` commands), `.github/workflows/smoke-tests.yml`, `.github/workflows/release.yml`, the launch scenarios, new CLI acceptance scenarios for Windows, and laws in a new package `tests/cli-laws/paths` and in `tests/okf-laws`.

Out of scope:

- Network paths (`\\server\share`). The command refuses them with a message that tells the user to map the share to a drive letter. A later change can add the share as a volume of the machine store.
- A path relative to the current folder of a drive (`C:x`). Windows keeps this folder in the shell, and the command cannot read it.
- The paths in the `project` records of the `project` commands, which keep the form of the platform as today.
- A warning for `\` in a path of a committed project file, such as `kb.use`. The command reads `\` and `/` as separators in such a path on each system.
- Paths longer than 260 characters on Windows (`longPathAware`), and aliases of one folder other than case and end dots: short 8.3 names, junctions and `subst` drives.
- Absolute host paths in the reasons of the server (the server part of issue #152).
- The case of letters on macOS. The command compares the names on macOS as it does today.
- The server, the web UI and the desktop app. They already read Windows paths.
