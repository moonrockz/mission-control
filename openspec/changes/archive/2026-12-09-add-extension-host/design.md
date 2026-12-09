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
- An extension cannot read or change the machine, and cannot make a run take more than a known time and a known amount of memory. The known time is the total time of a call port (LIM-1) for each call port of the run.
- Equal inputs of a run give equal results on each machine, when the extension is a function of its request and each call ends inside its limits. A call that reaches the time limit on a slow machine can end inside it on a fast machine (LIM-1).
- A problem with an extension is a finding. It does not end the command or the server. The server does its work in one thread, so it answers no other request while a validation runs, with an extension as with a Rego rule today. The total time of a call port bounds that wait.
- The command and the server give equal findings for equal files, also for a guest that keeps state (INST-1).
- The pure packages stay pure, and the wasm form of the command still builds.

**Non-Goals:**

- A host in the desktop shell. The shell can start a server in its own process, and that server has no host in this change.
- A host for the js target. No shipped program validates on js.
- A new instance for each call. See INST-1.
- A change of `moonrockz/extism`. Two corrections of this design need one: instructions that fill or copy memory must count by their length (LIM-1), and a plugin must load from a compiled module (INST-1). Issue #106 records them as follow-up work for that repository.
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

The table `kb.extensions.<name>` has the keys `file`, `sha256`, `memory_mib`, `instructions`, `deadline_ms` and `total_ms`. `pkgs/okf/packs/settings.mbt` reads it into `KbSettings` for the configuration scope, with the typed values of `moonrockz/resource/extension`, and it reports a `SettingProblem` for each wrong key or value. A declaration with a problem is not used: half of a declaration, such as one without its memory limit, must not load with the defaults.

The bundle scope does not get the key, so the existing code reports `x-mission-control.extensions` as a key that a bundle cannot set. This is the trust rule that the owner approved: only the policy root gives a name to code.

The environment cannot declare an extension, as it cannot declare a workspace mount. A variable is easy to set for a child process by a script that the user did not read.

Alternative: a key `extension` in a rule pack with the path of the module. Then a pack of a bundle gives a path, and each pack that uses one module repeats the path and the limits.

### TRUST-1. A declaration is of a project when one of its keys is

The command asks the configuration for the origin of each key of the table. When one or more keys come from a committed project file or from a local override file, the declaration is a declaration of a project. Else it is a trusted declaration.

A rule for the full table, and not for the key `file` alone, stops this case: the user file declares `team-notes`, and a cloned repository sets only `kb.extensions.team-notes.file`. The merged table has a file of the repository under a name that the user trusts.

The local override file is in the folder of the project, and a repository can commit a file with that name. Thus it has the trust of a project file.

The server reads only the committed project files, so each declaration of a workspace is a declaration of a project.

### TRUST-2. A machine gives the permit for the extensions of a project

The key `extensions.project` has the values `allow` and `deny`. The default is `deny`. The command reads it only from the system file, from the user file and from the environment, with the same code path as the sections `download`, `desktop` and `logging`. The server does not read the permit. The command that starts the server gives it the permit and the host in the record `ServerExtensions`, which is an optional argument of `serve` with the defaults of `deny` and of no host. The first form of this design said that the server reads the permit with the trusted tiers that it has for `[agents]`. The review of this change found that `load_agents_config` has a pass for the system file, the user file and the workspace, and no pass for the environment (`pkgs/server/core/agents_config.mbt:1069`), so a CI job that sets the variable would get no permit in the server. One reader in the command gives the two programs the same answer.

The reason is the engine. An extension gets no capability of the machine (BOX-1), but the engine is an interpreter in C in the process of the command and of the server. An error in the interpreter can let a module read or write the memory of the process. The engine checks a module before it runs it, and the project cannot show that these checks have no error. For a repository that the user wrote, this risk is small. For a repository that the user cloned one minute ago, the user did not accept it.

Cost: an extension of a repository does not work until each user and each CI job sets one key or one variable. The finding `extension-unavailable` names the key, and the guide has the line to copy.

The plan that the owner approved did not have this permit. The author added it after the scenario "Cloned repository" and the trust tiers of `[agents]`, which are the decisions of the owner for the same question. The owner can remove the permit: a change of the default to `allow` breaks no configuration.

Alternative: no permit, as the tools dprint and proto do for their WebAssembly plugins. They run a plugin that a file of a repository names, and they rely on the sandbox. Their engines are written in Rust. (This sentence is from memory. No one checked it for this design.) Alternative: a permit for one project root or for one digest, as `mise trust` does. It is the better final form, and it needs a record on the machine and a command to write it. A later change can make the key accept a list with no break of the two values of this change. Alternative: the permit only on the server. The command has the same risk.

### TRUST-3. A file of a project stays in the project, and a digest can pin it

A relative `file` resolves from the folder from which a rule pack of `kb.use` of the same configuration file resolves. For a declaration of a project, the command uses `check_policy_file` with the root of the project, as it does for a rule pack, with a size limit of 67108864 bytes. The server uses a bounded read with the same limit. Its bounded read of today gives a text (`decode_lossy`, `pkgs/server/scorecards.mbt:278`), which changes the bytes of a module. So the server gets a bounded read of bytes for this file, and a test compares the SHA-256 digest of what the host gets with the digest of the file. A trusted declaration can have an absolute path.

This rule is stricter than the rule for `kb.use` in one place. The command gives no required root to a rule pack that the local override file names (`apps/cli/command/validate.mbt:418`). A declaration that the local override file makes is a declaration of a project (TRUST-1), so its file stays in the project.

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

The scripts that build the native form change their path to `apps/cli/native`: `browser.mbtx`, `build-glibc.mbtx`, `dist.mbtx` and `test-launch.mbtx`. The scripts that run the wasm form keep `apps/cli`. The tests of the root package move with the code to `apps/cli/shell`, and they still run on the two targets. `scripts/versions.mbtx` names `apps/cli/cli_wbtest.mbt` in its list of files with a version text (line 69) and reads it, so its list gets the new path. The review of this change found this script; `mise run validate:versions` and the version step of a release fail without the change.

The server gets the host and the permit as the record `ServerExtensions`, an optional argument of `serve` next to the task group of the folder reads. At first this design put the two into `ServeOptions`. `ServeOptions` is a value with `Eq` and `Debug`, and a host is a capability that has neither, so the record is separate: the options stay a value, and the about 25 places that write the options do not change. `apps/cli/shell` gives the host that `run` got and the permit that the command read, through `Launcher::serve`. `apps/desktop-host` gives no record, so its server has no host and the permit `deny`.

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

### LIM-1. A call has three limits, and a call port has a total time

| Limit | Key | Default | Accepted range |
| --- | --- | --- | --- |
| Memory of the guest | `memory_mib` | 64 MiB | 1 MiB to 1024 MiB |
| Instructions of one call | `instructions` | 4000000000 | 1000000 to 20000000000 |
| Time of one call | `deadline_ms` | 60000 ms | 100 ms to 300000 ms |
| Total time of one call port | `total_ms` | 120000 ms | 1000 ms to 3600000 ms |

The instruction limit gives the same result on each machine for a guest that runs ordinary instructions: the measured loop ends after 50000000 instructions in about 400 ms. It does not bound each guest. The engine counts an instruction that fills or copies a range of memory as one instruction. The review of this change wrote a module of 57 bytes that fills 64 MiB in a loop: with the limits of 500000000 instructions and 30000 ms, which were the defaults then, its call ended with the time limit after 30021 ms, and not with the instruction limit. At first this design said that the instruction limit is the one that counts and that a call ends after about four seconds. That was wrong, and the two claims are gone.

So the time limit is the bound for such a guest, and it depends on the machine. A call that does a large and bounded amount of such work can end on a fast machine and reach the time limit on a slow one. The guide says this. The correction is in `moonrockz/extism`: count such an instruction by its length. It is follow-up work for that repository.

The total time is new after the review. The three limits bound one call, and INST-2 bounds only the failed calls. A guest that uses most of its time in each call and gives a valid reply would run for each document, and the server answers no other request in that time. The host adds the time of each call of a call port. When the sum reaches the total time, the host stops the port (INST-2).

The memory for the request and the reply, which the Extism kernel holds, has a fixed limit of 32 MiB. It is more than the reply limit of the contract and a request of the largest text that the product reads. A call that reaches it has the memory cause of the transfer, and not of the guest, because the key `memory_mib` does not change it.

The defaults come from a measurement. Task 1.3 measured a guest of the Extism JavaScript kit, a module of 2.4 MB, with a team note of 1 MiB. A load takes about 140 ms. The call needs about 1840000000 instructions, 6 MiB of memory and 20 s, and the twenty-one loads of a workspace of twenty bundles take 2.7 s. The first defaults were 500000000 instructions and 30000 ms. They are less than two times this need, and the call ended with the instruction limit. So the defaults are 4000000000 instructions and 60000 ms. The defaults of the memory and of the total time are more than two times the need, and they stay. Issue #106 has the numbers and the machine. The change `add-extension-guest-kits` measures the example of each kit in the same way.

On the machine of the measurement the engine runs about 90 million instructions in a second. A call that uses each instruction of the default ends there after about 44 s, before the time limit. On a machine that is much slower, the time limit ends such a call first. The total time of a call port does not change, so the longest wait of the server for one call port is the same as before.

### LIM-2. An engine that does not enforce a limit loads nothing

The host reads `bounds()` of the engine one time, at its first load, so a run that loads no extension starts no engine. When one of the three is `NotEnforced`, each load gives the reason that the load failed. A later engine or a later target that cannot stop a loop must not run a module of a repository.

The answer of the engine is for the system, and not for one call. When the thread that watches the deadline of a call does not start, `moonrockz/extism@0.3.1` runs that call with no time limit and reports nothing, and the host cannot see it. The code review of this change found this. It is follow-up work for that repository, and issue #106 has it.

A load runs the start section of a module. The host library runs the start of the guest runtime (`_initialize` and `__wasm_call_ctors`) in the first call of an instance. A failure there is thus a failed call and not a failed load, and a limit there has the cause of that limit.

### INST-1. One call port for each rule layer of each rule plan

A load makes one instance and one call port. A rule plan asks for one call port for each pair of an extension and a rule layer that uses it, and it uses that port only for the calls of that layer. The command and the server do the same: each makes a rule plan for each bundle, and each rule plan has its own call ports. The server makes more rule plans than the command, such as the plan of the root and a plan for each request. Each of them has its own call ports also, so the number of loads grows with the number of plans.

#### Call ports of two rule plans

```mermaid
flowchart LR
    Bytes["Bytes of team-facts.wasm<br/>read one time"] --> A1["Port: plan of ops, policy root"]
    Bytes --> A2["Port: plan of ops, bundle ops"]
    Bytes --> B1["Port: plan of design, policy root"]
    A1 --> DA["Documents of ops"]
    A2 --> DA
    B1 --> DB["Documents of design"]
```

The [Call ports of two rule plans](#call-ports-of-two-rule-plans) diagram shows what a guest with state can reach: the documents of one bundle, through the rules of one layer.

At first this design had one load for a run in the command and one load for each rule plan in the server. The reviews of the campaign found three faults in that:

- The command and the server gave different findings for a guest with state, because the instance lived for a different time in each.
- A pack of a bundle and a pack of the policy root used one instance. A fact of an extension classifier has the origin of the layer of its pack. A guest that keeps a text of a request of the bundle layer can give it back in a reply for the policy root, where it gets the origin of the policy root. The code of the module is trusted, because only the configuration declares it. Its input is not: a document of a bundle can be made to change the state of an interpreter in the guest.
- The command validates the whole knowledge one time for each bundle and then keeps the findings of that bundle (`apps/cli/command/validate.mbt:1195`). A rule of the policy root thus called the extension for each document one time for each bundle, and four failed calls for one document stopped the port for the run.

The correction has two parts. The first is the call port for each layer and plan. The second is the scope of a rule plan (PLAN-1): the command gives each plan its bundle, and an extension is called only for a document of that bundle. A document thus costs one call for each rule in the command, as in the server.

Cost: more loads. A plan of one bundle with a pack in the policy root and a pack in the bundle loads the module two times. With the measured 233 ms for a JavaScript guest, twenty bundles cost about nine seconds of loads on the slow machine. A MoonBit guest costs 7 ms for a load.

A new instance for each call would give each call a clean memory and would make each of these rules a property of the host. It costs a load for each call: 233 ms for the measured JavaScript guest, which is more than three minutes for 500 documents with two calls each. The engine below the host library can compile a module one time and make many instances (`Engine::compile`, `Module::instantiate`), but `Plugin::load` compiles the guest and the kernel for each load, and the library has no constructor of a plugin from a compiled module. That constructor is follow-up work for `moonrockz/extism`. With it, a later change can give each call a new instance with no change for a guest that follows the rule of the kits: an export is a function of its request.

What the host cannot give today is the rule of a Rego classifier that the view of one document does not depend on a different document of the same bundle. The callers call in a fixed order, so two equal runs give equal results also for a guest with state. The conformance tests of the kits call each example in two orders and compare.

### INST-2. After a failed call, a new instance, and a stop after four

An instance is unusable after a trap or a limit. The host makes a new instance for the next call. A guest that fails in each call would cost a load for each call, so after the fourth such failure the host stops the call port. The host also stops a call port when its total time is at its limit (LIM-1).

A stopped port calls nothing. Each call through it ends with the cause `Stopped` and the reason, and `stop_reason` gives the reason. At first this design gave each later call the error of the fourth failed call. The reviews found the effect: each later document of the run got an error finding with a cause that was not true for it, such as "instruction limit" for a document that the guest never got. Now a caller reports nothing for a stopped call, and the rule plan reports the stop one time (PLAN-1).

Four is an estimate. One document that is too large for the limit must not stop an extension for each later document, and a broken guest must not cost a load for each of 500 documents.

A refused capability also ends the instance, because the host library stops the call in the middle of the guest.

### PLAN-1. A rule plan records the extensions that it uses

`RulePlan::merge` gets a source of extensions as a parameter, with the default of a source without extensions, and an optional scope. The rule sources of the later changes name their extensions. For each pair of a name and a rule layer that uses it, the merge asks the source one time, through one set of extensions for each layer, and records the answer. For each name that is unavailable or not declared, the merge makes one `extension-unavailable` finding on the configuration (`ConfigSubject`), and the scoring makes one rule problem, as it does for a source of the policy root that did not load.

The scope is a list of bundles. A plan with a scope calls an extension only for a document of these bundles. The command gives each plan the bundle whose findings it keeps. The server validates the knowledge of one bundle for each plan, and gives the same bundle. A plan without a scope, as in a test, calls for each document.

A stop of a call port happens in the middle of a validation, after the merge. The rule plan has the rule `extension-stopped` as the last rule of its last rule set. It asks each call port of the plan for its stop and reports one finding for each stopped port. The scoring makes one rule problem for it.

A structure provider of an extension is not a use of a rule plan: it asks for its call port at a request for an outline, and the change `add-structure-provider-extensions` states that use and what a caller gets when the extension is unavailable. The requirements of this change for a read of a file thus name "a use of the extension", and not only a rule plan. At first they named only the rule plan, and the reviews found that the later change would then contradict them.

A read of a file is asynchronous in the command and in the server, and the merge, a classifier and a structure provider are synchronous. The command and the server thus work in two steps. In the first step they parse the rule sources, collect the names, and read the bytes of the files of these extensions, one time for a run or for a request. In the second step the source gives the bytes to the host at each question. A declared extension that no source names is not read.

The finding is one for each extension and not one for each document. An extension that is unavailable or stopped is a state of the program, and 200 equal findings hide the other findings.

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
| A guest with state gives a view of one document that depends on a different document. | INST-1: a call port for each rule layer of each rule plan, so the other document is of the same bundle and the same layer; a fixed call order; the rule in each kit; and a conformance test in two orders. A new instance for each call needs the follow-up work in `moonrockz/extism`. |
| A guest runs instructions that fill memory and ends only at the time limit, and the result of a call depends on the machine. | LIM-1: stated, with a scenario and a guest of the tests. The total time of a call port bounds the sum. The correction is follow-up work in `moonrockz/extism`. |
| A slow extension keeps the server busy. | LIM-1: the total time of a call port, 120000 ms by default. The server has the same wait for a slow Rego rule today. |
| The loads of a workspace with many bundles are slow. | INST-1 states the cost. Task 1.3 measures the loads of a workspace of twenty bundles with a JavaScript guest and records the time in issue #106. |
| The C code of the engine does not build for one of the six release binaries. | The CI job `binaries` builds each of them in the integration pull request of wave A. Task 7.5 is not complete before that job passes. |
| The split of the entry package breaks a script or the published `moonx` form. | BIN-1 lists the scripts. `mise run test:launch` runs the native form and the wasm form. Task 7.4 runs the release dry run. |
| The default limits stop a correct extension, or let a slow one run too long. | LIM-1: measured in task 1.3 before the code merges, and again for each kit in wave B. A declaration can set each limit. |
| The bytes of a guest of the tests are different on a different system, and the freshness check fails. | Task 1.2. If the bytes are different, the suite builds the guests before it runs and reads them from the build folder, and the generated file goes away. |

## Migration Plan

1. The change adds keys and a module. A configuration without `kb.extensions` gives the same rule plan and the same output as before.
2. The native form is built from `apps/cli/native`. A person who builds the command by hand with `moon build apps/cli --target native` gets an error, because the root package no longer supports native. The README of `apps/cli` names the new path.
3. Rollback: revert the integration commit of wave A. No file on disk and no wire format has a new form.

## Open Questions

- Which form does the permit for one project take: a list of project roots, a list of digests, or a command that records a decision? This change keeps the two values `allow` and `deny` free for that form.
