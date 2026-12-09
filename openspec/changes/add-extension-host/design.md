# Design

## Context

See [proposal.md](proposal.md) for the motivation. The change `add-extension-contract` gives the call port, the call errors and the set of extensions. This design covers the code that fills the set.

Observed facts that shape the design. Each measurement is from one machine: Windows on ARM64, with the x64 toolchain under emulation, and `moonrockz/extism@0.3.1` on its native target.

- `moonrockz/extism` supports the targets native and js. On native it runs a module with the fast interpreter of the WebAssembly Micro Runtime, which is C code that the package compiles as a native stub. It has `Plugin::load`, `Plugin::call` and `Plugin::bounds`.
- `Plugin::bounds()` reports `{ memory: Enforced, budget: Enforced, interruption: Enforced }` on native.
- A guest error gives `CallError::Plugin(1, message)`, and the instance still answers the next call. A trap gives `Engine(Trap(Unreachable))`, an instruction limit gives `Engine(BudgetExhausted)`, a memory limit gives `MemoryLimit(PluginMemory)`, and a time limit of 200 ms stops a loop after 207 ms with `Engine(Interrupted)`. After each of these four, the next call of the same instance gives `Engine(Unusable)`.
- A guest of 80 KB, written in MoonBit, loads in 7 ms and answers a small call in 1 ms. A guest of 3.8 MB, built from Scala.js with the Extism JavaScript kit, loads in 233 ms and answers a small call in 17 ms.
- The limit of 50000000 instructions stops a loop after 414 ms, which is about 120 million instructions in a second on that machine.
- A MoonBit package cannot import a different package for each target. In a test, a package for native and wasm that imports a native-only package fails `moon check --target wasm` with "Selected backend 'wasm' is incompatible with the dependency graph".
- The package `apps/cli` supports native and wasm. Its shipped forms are the native release binaries and the wasm form that `moonx` runs. `apps/cli/moon.mod` has `preferred_target = "wasm"`.
- The command reads a rule pack of `kb.use` inside the project only when a committed project file sets `kb.use` (`config_use_required_root`, `apps/cli/command/validate.mbt:422`). The server reads the `kb` settings of a workspace only from the committed project configuration files (`pkgs/server/scorecards.mbt:482`).
- The command reads the sections `download`, `desktop` and `logging` only from the system file, from the user file and from the environment. The specification of that rule has the scenario "Cloned repository" (`cli/configuration`, "Files that can set the app settings"). The server reads the `[agents]` settings with trust tiers, and a file of a workspace cannot set a command to run (`app/agents`).
- The settings of a bundle accept the keys `use`, `severity`, `weight` and `disable`, and report each other key (`pkgs/okf/packs/settings.mbt:236`).
- `extism/moonbit-pdk@0.47.12` does not install with the pinned toolchain: "`moon.mod.json` ... is no longer supported". A MoonBit package of the kind `foreign_library`, for the wasm target, that imports the functions of the module `extism:host/env` directly, builds and runs on the host.
- `moonbitlang/x/crypto` has `sha256`.

## Goals / Non-Goals

**Goals:**

- A person who clones a repository and runs the command, or opens the repository in the app, runs no code of that repository without a decision on their own machine.
- An extension cannot read or change the machine, and cannot make a run take more than a known time and a known amount of memory.
- Equal inputs of a run give equal results on each machine, when the extension is a function of its request.
- A problem with an extension is a finding. It does not stop the command or the server.
- The pure packages stay pure, and the wasm form of the command still builds.

**Non-Goals:**

- A host in the desktop shell. The shell can start a server in its own process, and that server has no host in this change.
- A host for the js target. No shipped program validates on js.
- A new instance for each call. See INST-1.
- A permit that is narrower than the machine. See TRUST-2.

## Decisions

The worked example is the repository `notes`. Its `mission-control.toml` has:

```toml
[kb.extensions.team-notes]
file = "extensions/team-notes.wasm"
sha256 = "9f2c…"
memory_mib = 128
```

A user runs `mission-control kb validate` in it. The sections follow the extension from the declaration to a call.

#### From a declaration to a state

```mermaid
flowchart TD
    D[Declaration kb.extensions.team-notes] --> U{Does the rule plan use it?}
    U -- no --> N[Not read, no finding]
    U -- yes --> H{Does the program have a host?}
    H -- no --> X1[Unavailable: no host]
    H -- yes --> T{Trusted declaration?}
    T -- yes --> F
    T -- no --> P{extensions.project = allow?}
    P -- no --> X2[Unavailable: no permit]
    P -- yes --> F{File inside the project, regular, at most 64 MiB?}
    F -- no --> X3[Unavailable: refused file]
    F -- yes --> G{Digest equal, when given?}
    G -- no --> X4[Unavailable: different digest]
    G -- yes --> L{Module loads, limits enforced?}
    L -- no --> X5[Unavailable: load failed]
    L -- yes --> OK[Loaded: call port]
```

Each "unavailable" end of [From a declaration to a state](#from-a-declaration-to-a-state) is one answer of the set of extensions. No end raises an error. The order matters: the checks that read nothing come first, so a program without a host and a machine without the permit read no byte of the file.

### CFG-1. A table of the configuration declares an extension

The table `kb.extensions.<name>` has the keys `file`, `sha256`, `memory_mib`, `instructions` and `deadline_ms`. `pkgs/okf/packs/settings.mbt` reads it into `KbSettings` for the configuration scope, with the typed values of `moonrockz/resource/extension`, and it reports a `SettingProblem` for each wrong key or value. A declaration with a problem is not used: half of a declaration, such as one without its memory limit, must not load with the defaults.

The bundle scope does not get the key, so the existing code reports `x-mission-control.extensions` as a key that a bundle cannot set. This is the trust rule that the owner approved: only the policy root gives a name to code.

The environment cannot declare an extension, as it cannot declare a workspace mount. A variable is easy to set for a child process by a script that the user did not read.

Alternative: a key `extension` in a rule pack with the path of the module. Then a pack of a bundle gives a path, and each pack that uses one module repeats the path and the limits.

### TRUST-1. A declaration is of a project when one of its keys is

The command asks the configuration for the origin of each key of the table. When one or more keys come from a committed project file or from a local override file, the declaration is a declaration of a project. Else it is a trusted declaration.

A rule for the full table, and not for the key `file` alone, stops this case: the user file declares `team-notes`, and a cloned repository sets only `kb.extensions.team-notes.file`. The merged table has a file of the repository under a name that the user trusts.

The local override file is in the folder of the project, and a repository can commit a file with that name. Thus it has the trust of a project file.

The server reads only the committed project files, so each declaration of a workspace is a declaration of a project.

### TRUST-2. A machine gives the permit for the extensions of a project

The key `extensions.project` has the values `allow` and `deny`. The default is `deny`. The command reads it only from the system file, from the user file and from the environment, with the same code path as the sections `download`, `desktop` and `logging`. The server reads it with the trusted tiers that it has for `[agents]`.

The reason is the engine. An extension gets no capability of the machine (BOX-1), but the engine is an interpreter in C in the process of the command and of the server. An error in the interpreter can let a module read or write the memory of the process. The engine checks a module before it runs it, and the project cannot show that these checks have no error. For a repository that the user wrote, this risk is small. For a repository that the user cloned one minute ago, the user did not accept it.

Cost: an extension of a repository does not work until each user and each CI job sets one key or one variable. The finding `extension-unavailable` names the key, and the guide has the line to copy.

I did not have this permit in the plan that the owner approved. I added it after I found the scenario "Cloned repository" and the trust tiers of `[agents]`, which are the decisions of the owner for the same question. The owner can remove the permit: a change of the default to `allow` breaks no configuration.

Alternative: no permit, as the tools dprint and proto do for their WebAssembly plugins. They run a plugin that a file of a repository names, and they rely on the sandbox. Their engines are written in Rust. (I state this from memory. I did not check it for this design.) Alternative: a permit for one project root or for one digest, as `mise trust` does. It is the better final form, and it needs a record on the machine and a command to write it. A later change can make the key accept a list with no break of the two values of this change. Alternative: the permit only on the server. The command has the same risk.

### TRUST-3. A file of a project stays in the project, and a digest can pin it

A relative `file` resolves from the folder from which a rule pack of `kb.use` of the same configuration file resolves. For a declaration of a project, the command uses `check_policy_file` with the root of the project, as it does for a rule pack, with a size limit of 67108864 bytes. The server uses its bounded read with the same limit. A trusted declaration can have an absolute path.

The size limit is high because of a guess: a module that has the Python interpreter has tens of megabytes. The measured JavaScript module has 3.8 MB. The change `add-extension-guest-kits` measures the module of each kit, and it changes the limit with a delta if a module is larger.

The key `sha256` is optional. A team that builds its module in CI and commits it can pin it, and then a changed file does not load. The host computes the digest, because only a program with a host loads a file.

### HOST-1. The host is a new module for the native target

The module is `moonrockz/resource-extism`, in `pkgs/resource-extism`, with `supported_targets = "native"`. It imports `moonrockz/resource/extension`, `moonrockz/extism` and `moonbitlang/x/crypto`. It implements the contract of a host and the call port.

A separate module keeps the C code out of each pure module. A program that wants no engine does not import it.

The contract of a host is in `moonrockz/resource/extension`:

```mbt nocheck
pub(open) trait ExtensionHost {
  fn load(Self, ExtensionModule) -> ExtensionState
}

pub struct ExtensionModule {
  name : ExtensionName
  bytes : Bytes
  digest : Sha256Digest?
  limits : HostLimits
}
```

This is a proposed interface. The pure code of the command and of the server calls the contract, so the tests of the pure code use a test double on the four targets.

Alternative: the host in `moonrockz/okf` behind a target condition. A package cannot have an import for one target only, as the test of the Context shows.

### BIN-1. The command has an entry package for each form

```text
apps/cli/shell    library, native+wasm    all of the code that apps/cli has today, with run(host)
apps/cli          executable, wasm        run(no host)
apps/cli/native   executable, native      run(the host of moonrockz/resource-extism)
```

The root package must stay the wasm entry: the comment in `apps/cli/moon.pkg` states that the shipped wasm form is this package, which `moonx` runs, and `scripts/desktop-install.mbtx` runs it with `moon run apps/cli --target wasm`. The native entry is a new package, because only a native-only package can import the host.

The scripts that build the native form change their path to `apps/cli/native`: `browser.mbtx`, `build-glibc.mbtx`, `dist.mbtx` and `test-launch.mbtx`. The scripts that run the wasm form keep `apps/cli`. The tests of the root package move with the code to `apps/cli/shell`, and they still run on the two targets.

The server gets the host as one more option of `ServeOptions`. `apps/cli/shell` gives it the host that `run` got. `apps/desktop-host` gives no host.

Alternative: the host for the js target also, and the wasm form without one. It is the same split with more code. Alternative: one entry and a host that is found at run time in a shared library. `moon` writes no shared library, and a release would have two files in place of one.

### BOX-1. A module gets bytes and nothing else

| Capability | Setting of the host |
| --- | --- |
| Files, folders, arguments, environment | A WASI sandbox with no folder, no argument and no variable. |
| Standard output and standard error | A sink that discards, with a bound. |
| Network | `HttpPolicy::Deny`. A request ends the call with the cause of a refused capability. |
| Configuration values | `ConfigPolicy::Empty`. |
| Variables that stay in the host | `VariablePolicy::Empty`. |
| Log lines | `LogPolicy::Discard`. |
| Host functions | None is registered. A module that imports one does not load. |

A guest can still keep state in its own memory. INST-1 covers that.

A log line of a guest is not shown, because a guest could write a text that looks like a message of the command. An author of an extension tests the module with the kit, outside Mission Control.

### BOX-2. The clock and the random bytes are fixed

The sandbox gets a clock at the Unix epoch and a generator of random bytes with a fixed seed, which starts again for each load. A Rego classifier has the same two rules (`okf/rego-rules`, "Rego classifier isolation"). A score must not depend on the instant or on the machine.

### LIM-1. A call has three limits, and the instruction limit is the one that counts

| Limit | Default | Accepted range |
| --- | --- | --- |
| Memory of the guest | 64 MiB | 1 MiB to 1024 MiB |
| Instructions of one call | 500000000 | 1000000 to 20000000000 |
| Time of one call | 30000 ms | 100 ms to 300000 ms |

The instruction limit gives the same result on each machine. The time limit depends on the machine, so it is only a stop for a call that the instruction limit does not stop soon enough. With the measured speed of about 120 million instructions in a second on a slow machine, the default instruction limit ends a call after about four seconds, far before the default time limit.

The memory for the request and the reply, which the Extism kernel holds, has a fixed limit of 32 MiB. It is more than the reply limit of the contract and a request of the largest text that the product reads.

The defaults are estimates. Task 1.3 measures a guest of the Extism JavaScript kit with a document of 1 MiB and records the numbers in issue #106. If that guest needs more than a default, the default changes in the specification before the code of this change merges. The change `add-extension-guest-kits` measures the example of each kit in the same way.

### LIM-2. An engine that does not enforce a limit loads nothing

The host reads `bounds()` of the engine one time. When one of the three is `NotEnforced`, each load gives the reason that the load failed. A later engine or a later target that cannot stop a loop must not run a module of a repository.

### INST-1. One instance for each load, and a load for each rule plan

A load makes one instance. Each call through its call port uses that instance. The command loads an extension one time for a run, and the server one time for each rule plan that it makes.

A new instance for each call gives each call a clean memory. It costs a load for each call: 233 ms for the measured JavaScript guest, which is more than three minutes for 500 documents with two calls each. The host library has no step that compiles a module one time and then makes many instances.

The cost of the choice: a guest that keeps state between its calls can give a result that depends on the order of the calls. The host fixes what it can. Each run starts from a new instance, the clock and the random bytes are fixed, and the callers of the later changes call in the order of the documents and of the rules of the plan. Thus two equal runs give equal results also for a guest with state. What the host cannot give is the rule of a Rego classifier that the view of one document does not depend on a different document. The kits state the rule for an author: an export is a function of its request. The conformance tests of the kits call each example in two orders and compare.

When the host library can make an instance from a compiled module, a later change can give each call a new instance with no change for a guest that follows the rule.

### INST-2. After a failed call, a new instance, at most four times

An instance is unusable after a trap or a limit. The host makes a new instance for the next call. A guest that fails in each call would cost a load for each call, so after the fourth such failure the call port answers each call with the error of that failure and calls nothing.

Four is an estimate. One document that is too large for the limit must not stop an extension for each later document, and a broken guest must not cost a load for each of 500 documents.

A refused capability also ends the instance, because the host library stops the call in the middle of the guest.

### PLAN-1. A rule plan records the extensions that it uses

`RulePlan::merge` gets the set of extensions as a parameter with the default of an empty set. The rule sources of the later changes name their extensions, and the merge records each name with the answer of the set. A structure provider of an extension is not a use of a rule plan: it asks the set at the first request for an outline, and the change `add-structure-provider-extensions` states what a caller gets when the extension is unavailable. For each name that is unavailable or not declared, the merge makes one `extension-unavailable` finding on the configuration (`ConfigSubject`), and the scoring makes one rule problem, as it does for a source of the policy root that did not load.

A read of a file is asynchronous in the command and in the server, and the merge, a classifier and a structure provider are synchronous. The command and the server thus work in two steps. In the first step they parse the rule sources, collect the names, and read the bytes of the files of these extensions. In the second step the source of the set gives the bytes to the host at the first question about a name. A declared extension that no source names is not read.

The finding is one for each extension and not one for each document. An extension that is unavailable is a state of the program, and 200 equal findings hide the other findings.

### TEST-1. The guests of the tests are MoonBit packages

The folder `tests/extension-guests/` has packages of the kind `foreign_library` for the wasm target. Each imports the functions of `extism:host/env` that it needs, and exports the functions of a test: a valid outline, an error of the guest, a trap, a loop, a growing memory, a counter, a network request, and reads of the WASI clock, random bytes, environment and files.

A task script builds the guests and writes their bytes into a generated MoonBit file, and `mise run validate` fails when the file is old. The acceptance suite `tests/resource-extism-acceptance/` is native-only and reads the bytes from that file.

The guests need no tool that is not pinned already, and a reviewer reads their source. Assumption: the build of a guest gives equal bytes on Linux, macOS and Windows for one toolchain version. Task 1.2 tests it. Assumption: a MoonBit guest can call a WASI function that needs an address in its memory, with the link option `heap-start-address` and inline WebAssembly. Task 1.2 tests it also.

Alternative: the Extism kit for MoonBit. It does not install with the pinned toolchain. Alternative: guests from the JavaScript kit, committed as files of 3.8 MB each.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An error in the C interpreter lets a module read or write the memory of the process. | TRUST-2: no module of a project runs without the permit of the machine. TRUST-3: a digest can pin a module. The engine benchmark of issue #106 must also compare the security record of each engine. |
| The permit is for each project of a machine, so a user who gave it for one repository runs the extensions of each repository. | Stated in the guide. A permit for one project is the first follow-up (TRUST-2). |
| A guest with state gives a view of one document that depends on a different document. | INST-1: a new instance for each rule plan, a fixed call order, the rule in each kit, and a conformance test in two orders. |
| The C code of the engine does not build for one of the six release binaries. | The CI job `binaries` builds each of them in the integration pull request of wave A. Task 7.5 is not complete before that job passes. |
| The split of the entry package breaks a script or the published `moonx` form. | BIN-1 lists the scripts. `mise run test:launch` runs the native form and the wasm form. Task 7.4 runs the release dry run. |
| The default limits stop a correct extension, or let a slow one run too long. | LIM-1: measured in task 1.3 before the code merges, and again for each kit in wave B. A declaration can set each limit. |
| A time limit gives a different result on a slow machine. | LIM-1: the instruction limit ends a call first on a machine that runs more than 17 million instructions in a second. |
| The bytes of a guest of the tests are different on a different system, and the freshness check fails. | Task 1.2. If the bytes are different, the suite builds the guests before it runs and reads them from the build folder, and the generated file goes away. |

## Migration Plan

1. The change adds keys and a module. A configuration without `kb.extensions` gives the same rule plan and the same output as before.
2. The native form is built from `apps/cli/native`. A person who builds the command by hand with `moon build apps/cli --target native` gets an error, because the root package no longer supports native. The README of `apps/cli` names the new path.
3. Rollback: revert the integration commit of wave A. No file on disk and no wire format has a new form.

## Open Questions

- Which form does the permit for one project take: a list of project roots, a list of digests, or a command that records a decision? This change keeps the two values `allow` and `deny` free for that form.
