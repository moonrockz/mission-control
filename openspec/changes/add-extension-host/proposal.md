# Proposal

## Why

The change `add-extension-contract` defines the call to an extension, and no program can run one. Mission Control needs a host: the code that reads the WebAssembly module of an extension, runs it, and stops it at a limit.

The host is a security boundary. An extension is code of a team, in a file of a repository. A user who clones a repository and runs `mission-control kb validate` in it, or opens it in the app, did not decide to run that code. The existing rule of the product for this case is in `cli/configuration`: a file of a cloned repository cannot set where the command downloads the desktop app from.

Example: the repository `notes` has the file `extensions/team-notes.wasm` and declares it in `mission-control.toml`. On the machine of a team member who gave the permit, the command loads the module with 64 MiB of memory and no file, no network and no clock of the machine. On the machine of a person who only cloned the repository, the command does not read the module, and it reports that the extension has no permit.

## What Changes

- The configuration gets the tables `kb.extensions.<name>`. A table declares one extension: its `file`, and optionally `sha256`, `memory_mib`, `instructions`, `deadline_ms` and `total_ms`.
- The configuration gets the key `extensions.project`, with the values `allow` and `deny` and the default `deny`. The command reads it only from the system file, from the user file and from the environment, and gives it to a server that it starts. A server does not read the permit from a file of a workspace. While it is `deny`, an extension that a file of a project declares is unavailable, and its file is not read.
- A file of a project can declare only a file inside the project. A bundle and the command line cannot declare an extension.
- The package `moonrockz/resource/extension` gets the contract of a host, the limits of a host and the digest of a module.
- A new module, `moonrockz/resource-extism`, is the host. It builds for the native target only. It runs a module with `moonrockz/extism`, with no file, no environment, no network, a fixed clock and fixed random bytes, and with a limit for memory, for instructions, for the time of a call and for the total time of a call port.
- A rule plan has one call port for each pair of an extension and a rule layer, so a guest of the policy root has no memory of a call for a bundle, and a call port is not used for two rule plans.
- The host stops a call port after four calls that end with a limit, with a refused capability or with a failure of the engine, and after its total time. A stopped port calls nothing, and its rule plan reports one `extension-stopped` error finding.
- A rule plan can have a scope, which is a list of bundles, and it calls an extension only for a document of its scope. The command gives each of its rule plans the bundle whose findings it keeps, so a document costs one call for a rule in a run.
- An extension is loaded only when some code needs it: a rule plan that uses it, or, in a later change, a request for an outline. An extension that a rule plan uses and that is unavailable gives one `extension-unavailable` error finding and one rule problem in each scorecard. It does not stop the command.
- The native release form of the `mission-control` command gets the host. The wasm form of the command and the desktop shell have no host, and they report each used extension as unavailable.
- The `mission-control` program gets a second entry package. `apps/cli` stays the entry for the wasm form, and `apps/cli/native` is the entry for the native form. The two share the package `apps/cli/shell`.
- The tests of the host use guests that are written in MoonBit and built for the wasm target from source.

Out of scope:

- A use of an extension. This change has no structure provider, classifier or check that calls one. The three next changes of the campaign add them.
- A host in the desktop shell and a host for the js target.
- A permit for one project or for one digest. The permit of this change is for each project of the machine.
- A download of an extension from a network address, and a registry of extensions.
- A host function that an extension can call, a network call and a model call from an extension.
- A different engine. Issue #106 holds the benchmark and the decision.
- Two corrections of `moonrockz/extism` that the review of this change found: a count of the instructions that fill or copy memory by their length, and a plugin from a module that is compiled already. Issue #106 records them as follow-up work. Until the first is done, the time limit and not the instruction limit ends a loop of such instructions.
- A display of the declared extensions in the web UI. A problem with an extension shows as a finding and as a rule problem, which the UI already shows.

## Capabilities

### New Capabilities

- `resource/extension-host`: how a program loads the module of an extension and runs its calls: the contract of a host, the programs that have a host, the digest, the capabilities that an extension does not get, the limits, the instances, and the failures.

### Modified Capabilities

- `cli/configuration`: the `kb` section accepts the key `extensions`; new requirements for the declaration of an extension, for the file of an extension, for the permit `extensions.project`, for the permit and the host of a server that the command starts, for the scope of the rule plans of the command, and for a bundle that tries to declare an extension.
- `okf/rule-packs`: a rule plan records the extensions that it uses, has one call port for each rule layer and an optional scope for its extension calls, and reports `extension-unavailable` for an extension that is unavailable and `extension-stopped` for a call port that the host stopped.
- `okf/scoring`: a scorecard has a rule problem for an extension of its plan that is unavailable or that the host stopped.
- `app/rule-views`: the server reads the declarations and the files of the extensions of a workspace, takes the permit from the program that starts it, and loads the extensions again for each rule plan.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave A, after `add-extension-contract`.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module `moonrockz/resource`: the package `moonrockz/resource/extension` gets the host contract, the host limits and the digest type.
- New published module `moonrockz/resource-extism`, in `pkgs/resource-extism`, for the native target. It is a new member of `moon.work` and a new entry of the publish lists in `scripts/publish.mbtx` and `scripts/release.mbtx`.
- New dependencies: `moonrockz/extism@0.3.1`, which has the C code of the WebAssembly Micro Runtime as a native stub, and `moonbitlang/x` for SHA-256, both only in `moonrockz/resource-extism`.
- Published module `moonrockz/okf`: `pkgs/okf/packs` reads the declarations and records the extensions of a rule plan, and `pkgs/okf/scoring` makes the rule problem.
- Published module `moonrockz/mission-control-cli`: the settings, the `kb validate` command, the new packages `apps/cli/shell` and `apps/cli/native`. The scripts `browser.mbtx`, `build-glibc.mbtx`, `dist.mbtx` and `test-launch.mbtx` build the native form from `apps/cli/native`.
- Published module `moonrockz/mission-control-server`: the server gets a host as an option of its start, and reads extension files with its bounded reads.
- `apps/desktop-host` gives the server no host. It needs no other change.
- The six release binaries get the C code of the engine. The CI job `binaries` builds them.
- CI and `mise run test:launch` set `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` for the scenarios that load an extension of a project.
- Tests: `tests/extension-guests/` (guests in MoonBit), `tests/resource-extism-acceptance/` (native), and additions to `tests/okf-acceptance/`, `tests/okf-laws/`, `tests/cli-acceptance/` and the launch scenarios.
- Documents: a new guide `docs/guides/extensions.md`, the README of the new module, `docs/guides/product-layout.md` and `README.md`.
