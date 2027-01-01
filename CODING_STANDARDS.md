# Coding Standards

These standards apply to all MoonBit libraries, apps, tests, and task scripts in Mission Control. Keep this file as the single reference for how code is modeled, written, tested, and reviewed.

The automated and human review checklist that enforces these rules lives in [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md), paired with MoonBit language rules in [.agents/factory/profile.md](.agents/factory/profile.md) and repository-specific rules in [.agents/factory/local.md](.agents/factory/local.md).

## 1. Functional Core, Imperative Shell

- Prioritize functional programming. Put domain rules, state transitions, parsing, and decisions in a pure functional core, and keep I/O, external processes, network calls, file systems, clocks, and orchestration in a thin imperative shell.
- Pass all dependencies and inputs explicitly (including clocks, environment values, and platform rules). Do not read hidden global or process state from domain code.
- Return values, decisions, or explicit domain events from the core for the shell to execute.
- Keep I/O strictly inside the boundary packages:
  - `scripts/` (`.mbtx` task scripts)
  - `checks/` (standalone factory-check entrypoints; keep their parsing and decisions pure)
  - `apps/` (`apps/cli`, `apps/web`, `apps/desktop-host`, `apps/tools` entrypoints; keep pure sub-packages such as `apps/cli/command`, `apps/cli/request`, `apps/cli/output`, and `apps/desktop` free of I/O)
  - OKF store packages (`pkgs/knowledge/fs`, `fs/node`, `fs/browser`, `idb`, and later stores)
  - `pkgs/server` (excluding its pure `pkgs/server/access`, `pkgs/server/core`, `pkgs/server/runs` and `pkgs/server/backends/*` packages)
  - `tests/`
- Imperative algorithms and local mutation are allowed inside function implementations for performance. Keep mutation encapsulated, prevent mutable aliases from escaping, and preserve the observable behavior and invariants of the functional API.

## 2. Domain Modeling and Algebraic Types

Apply *Domain Modeling Made Functional* (DMMF). No primitive obsession. Parse, do not validate. Make invalid states unrepresentable. These rules come before convenience, and the `code-reviewer` agents check them first.

### Domain types and smart constructors

- When a value has rules, make a dedicated type for it. Do not pass a raw `String`, `Int`, `Array`, or `Map` for it. Examples: names, titles, captions, labels, keys, paths, identifiers, URNs, limits, levels, durations, revisions, and exit codes.
- Keep fields private and expose one smart constructor in this repository's constructor style, for example:
  ```moonbit
  pub fn AppName::AppName(text : String) -> AppName raise NameError
  ```
  Do not use a `pub(all)` struct or a public tuple struct for a value that has rules.
- Parse one time, at the boundary where raw input enters. After parsing, pass the domain type everywhere and do not repeat the same rule checks deeper in the core.
- Avoid `is_valid_*` or `validate_*` boolean helpers in place of parsing into a type.
- Report every parse failure with a typed `suberror` that names the input and the rule it broke.
- When a value is valid by construction, provide a non-failing constructor, such as a constant (`ExitCode::success()`) or a total derivation from another valid domain type.
- Free text that truly has no rules (such as an arbitrary message body or EARS clause text) may stay a `String`. Document that choice in the doc comment when it is not obvious.

### Discriminated unions and typestate

- Represent domain alternatives with discriminated unions (`enum` with variant payloads) instead of flat structs with nullable fields or boolean flag combinations. Handle alternatives with exhaustive pattern matching.
- Use an `enum` for a fixed closed set of cases rather than a string or integer code. Use validated open identifier types (such as URNs or typed IDs) for open-ended axes.
- Use typestate when operations depend on lifecycle or validation order (for example, `Unvalidated -> Validated -> Located -> Admission`). Give each state a distinct type and expose only valid transitions so the compiler enforces operation order without repeated runtime guards.

### Boundary DTOs vs. core business models

- Keep serializable wire DTOs (such as JSON RPC payloads in `pkgs/contracts/app`) and persistence DTOs (such as TOML file codecs) distinct from core business model types where their representations or invariants differ.
- Core business types should not carry wire or storage serialization concerns (`ToJson`, `FromJson`, TOML/YAML layout assumptions). Connect boundary DTOs and core models through explicit `to_domain` / `from_domain` / `to_wire` mappers.
- Never persist redundant derived fields that can contradict the source of truth on disk (for example, derived IDs or default selections that belong to a sum type).
- Encode a discriminated union in JSON as an object with the constructor name as its one key and the payload as the value of that key, such as `{"OnLine": {"line": "main", "revision": "..."}}`. Encode a case without a payload as the constructor name in a string, such as `"Archived"`. Write the constructor name as it is in the code. Do not add a discriminator field such as `"kind"` or `"type"` to the payload.
- Use a different union encoding only when an external format requires it (for example a JSON-LD vocabulary that uses `type`), and name that format in the doc comment. Some older codecs use a `"kind"` field or a lower-case name. Do not copy them.

### Open-closed extensibility

- When a subsystem supports pluggable providers, backends, or strategies (such as VCS backends, storage providers, or metadata derivers), model the extension point with an open MoonBit trait (`pub(open) trait`) and pure decision trees or explicit value pipelines (such as `Inquiry[T]`) rather than closed `match` statements over a hardcoded list.
- Treat the kinds of a domain concept, such as a document type or a kind of effort, as an open axis. A workspace can define its own kind in RDF. Keep the IRI of the exact kind, and find the nearest built-in ancestor to select the typed behavior. An `enum` of the built-in kinds is correct for that ancestor, not for the identity of the kind.
- Keep a kind that the code does not know when you read, write and show it. Do not raise an error for it and do not change it to a built-in kind.
- Test an extension point with a kind that only the RDF of the test defines. Prove the behavior, not only that the dictionary lists the kind.
- Provide small functional adapters (wrapping a lambda in a struct that implements the trait) where helpful for composition and testing.

### Immutability

- Protect immutability through the entire value graph. Do not expose mutable `Array`, `Map`, or other aliases that allow callers to invalidate a domain value after construction.
- Use `ReadOnlyArray`, immutable views, or defensive copies at API boundaries.
- Express state changes as explicit transitions that return new values and leave earlier values unchanged.

## 3. MoonBit Language and Module Conventions

- **Constructors:** Use MoonBit's custom constructor functions for APIs we own (`fn Foo::Foo(...) -> Foo` or `fn Foo::Foo(...) -> Foo raise FooError`) instead of `::new`. Call them as `Foo(...)` or `Foo::Foo(...)` when qualification is needed. Use dependency APIs as provided.
- **Errors:** Use typed `suberror` values. Never match on error message text, and never call `abort` or `panic` for a fault that caller or external input can trigger.
- **Public APIs and docs:** Give every public item a doc comment that agrees with its behavior. Write comments, specs, and commit messages in ASD-STE100 Simplified Technical English. For user-facing documentation, treat ASD-STE100 as an anti-slop guardrail rather than a rigid constraint — relax it whenever strict compliance would sound robotic, overly cerebral, or restrict creating great, approachable docs (see [.agents/skills/user-docs/SKILL.md](.agents/skills/user-docs/SKILL.md)).
- **Multi-target libraries:** Library packages must build and test on `wasm`, `wasm-gc`, `js`, and `native`. When a package intentionally restricts targets, state the reason in a comment in `moon.pkg`. Use `options(targets: ...)` or `#cfg` for per-target code.
- **Warnings:** Do not add a `warnings` override in `moon.pkg` without a comment stating the reason and the condition to remove it. Keep overrides as narrow as possible.
- **Formatting and checks:** Run `mise run format` before committing MoonBit code. `moon check --deny-warn`, `mise run lint`, and `mise run validate` must pass.

## 4. Task Scripts

Write task and automation scripts in MoonBit as standalone `.mbtx` files under `scripts/`, not as bash or PowerShell. One script works on every platform and uses the mise-pinned toolchain.

Factory-check implementations are the location exception: put them and their
fixtures under `checks/drafts/<id>/` or `checks/baseline/<id>/`. Keep their mise
entrypoint in `scripts/checks.mbtx`. Follow the [factory lifecycle](SOFTWARE_FACTORY.md#factory-check-lifecycle).
The same script conventions apply. The runner verifies each selected check's
`ExitCode` copy without reading unselected drafts.

- Run scripts with `moonx scripts/<name>.mbtx` and declare their tasks in `.config/mise/config.toml` (`run = "moonx scripts/<name>.mbtx"`).
- Put the `import { ... }` block in frontmatter between two `----` lines at the start of the file, and place the doc comment after it (required to avoid `unfenced_import` warnings under `--deny-warn`).
- Do not put a shebang line in a `.mbtx` file (keep the toml task declaration instead of a mise file task).
- Pin the version of each import (for example, `"moonbitlang/async@0.22.10/process"`). Use `moonbitlang/async` for processes (`@process.run`, `@process.collect_output`), files (`@fs`), and `@stdio`; use `moonbitlang/core/env` for `@env.args()`, environment variables, and `@env.exit`.
- `@env.args()` puts the script binary at index 0; task arguments start at index 1 (`mise run task -- arg`).
- Parse arguments and inputs once into domain types and exit with a usage error for unknown arguments.
- Exit with `1` for failure and `2` for usage error through the script's copy of `ExitCode` (never print and continue). `scripts/test-scripts.mbtx` verifies that every script's `ExitCode` matches.
- A script `<name>.mbtx` with a feature file `scripts/features/<stem>.feature` (`-` becomes `_` in the stem) has a test that runs the feature and writes its JUnit report to `_build/<stem>.feature.xml` with `add_formatter`. `mise run test:scripts` fails when no scenario of the feature ran.

### GitHub Actions

Keep workflow and composite action YAML in `.github/workflows/` and
`.github/actions/` focused on orchestration. Define triggers, permissions,
runners, dependencies, matrices, step conditions and input/output wiring there.
Use `uses:` for actions and `run:` for direct command invocations. A command
with arguments can span several lines.

Put build, test and release logic in a checked-in script. Reuse an existing
task or add a MoonBit `.mbtx` task as described above. Extract the logic you
change in an existing inline script. Leave unrelated steps alone.

| Keep in YAML | Move to a script |
| --- | --- |
| `run: mise run build -- native --release` | Choose targets by parsing a manifest or querying an API |
| Pass a step output through `env:` to a command | Validate an attestation, decide eligibility or update release notes |
| Select a step with `if:` or configure a reusable action | Loop over files, transform JSON, retry requests or handle errors |

This rule applies to shell blocks, heredocs, interpreter one-liners and
`actions/github-script` bodies. Moving the same code into a composite action
or a mise command string still leaves it embedded. If a runner must bootstrap
the script interpreter first, keep only the necessary setup inline and explain
that dependency beside the step.

Pass inputs as data through arguments, environment variables or files. Keep
credentials scoped to the steps that need them. A privileged job must load
its scripts from a trusted revision. Test the script directly with success and
failure fixtures and run `mise run test:scripts`. Check the workflow's wiring
separately. Tests should never need to extract and execute code from YAML.

## 5. Testing Style and Property-Based Laws

- **Unit and smart-constructor tests:** Keep focused unit and regression tests beside each package. Test every rule of a smart constructor with boundary values on each side of the limit.
- **Assertions:** Use `moonrockz/expect`. Group related independent assertions with `expect_all` and `s.expect` so one failure does not hide others. Keep prerequisite checks outside the soft assertion group when later checks depend on their values.
- **Property-based laws:** Establish algebraic, domain, codec, and parser laws under `tests/<area>-laws/` using `moonrockz/expect`'s `for_all` and MoonBit QuickCheck. Generate valid domain inputs by construction, supply shrinkers that preserve validity, and set explicit seeds, case counts, and size limits so failures are reproducible across all four targets.
- **Acceptance tests:** Write Gherkin acceptance tests with `moonrockz/moonspec` under `tests/<area>-acceptance/`. Exercise public APIs, describe observable behavior, and keep scenario state local to each `World`.
- **Workspace layout:** Acceptance and law suites belong to the unpublished `tests` module. Declare target restrictions per package in `moon.pkg`; `scripts/test.mbtx` discovers packages recursively and respects `supported_targets`.
- **Standalone factory checks:** Keep their scenario and regression fixtures beside the check under `fixtures/`, and runner fixtures under `checks/fixtures/`. Their tests are in the standalone `.mbtx` file because package-wide tests exclude these scripts. Use the runner's wasm test gate; no new workspace module is needed for a check.
- **Verification modes and test execution:** Follow [.agents/skills/test-director/SKILL.md](.agents/skills/test-director/SKILL.md) for mode-based testing workflows (`Strict` default vs. opt-in `Focused` and `Rapid Prototyping`), [.agents/factory/profile.md](.agents/factory/profile.md) for MoonBit command roles and targets, and [.agents/factory/local.md](.agents/factory/local.md) for Mission Control's workspace test catalog and multi-suite gates.
- **No wall-clock pass/fail timing assertions in functional, acceptance, or smoke CI tests:** Shared CI runners exhibit unpredictable CPU and I/O jitter. Never gate functional, acceptance, or smoke tests on tight wall-clock latency upper bounds (for example `elapsed < 2000L`, `max_hub_ping_ms <= 500L`, or `@async.now() - start < 3000L`). Assert deterministic structural invariants instead (such as non-blocking RPC interleaving, bounded worker pools, zero disconnects, or explicit typed timeout errors), print wall-clock timings as informational telemetry only, and keep any deadlock guard generous (`>= 30s`). Measure real latency budgets in dedicated benchmark harnesses (`mise run bench:server`), not CI pass/fail gates.
- **Compiler contracts and formal proofs:** When defining an API contract or a pure invariant, assess whether `declare` or `moon prove` adds a useful check and record the choice briefly. Use them when they add material verification value. Follow the testing skill's [contracts and proofs reference](.agents/skills/test-director/references/contracts-and-proofs.md) and [.agents/factory/profile.md](.agents/factory/profile.md) for selection, proof evidence, toolchain integration, and the runtime tests that remain necessary.

## 6. Cross-Platform Rules

Mission Control runs on Linux, macOS and Windows, on x64 and on ARM64. Most CI jobs run only on Linux, so a fault of one system does not show there. Each rule below names the type or the function that holds it. Use that one. Do not write the rule a second time.

- **A platform is a value.** Write a rule that is different on each system as a pure function that takes the platform as an input: `@core.Platform`, or a `FolderPath`, which carries its platform. Give each case of the platform a test, so each rule has its test on each machine. Do not decide by `@async.platform` or by an environment variable in the core. In the shell, change the platform of the machine into a `@core.Platform` in one function for each program: `machine_platform()` in `pkgs/server` is that function for each package that imports the server. `apps/cli`, `apps/desktop-host` and some test suites have older copies of this function. Do not add one more. Example: `@core.unlock_call` gives the `attrib` call for Windows and the `chmod` call for Linux and macOS, and its tests run both on each machine.
- **A path has a type.** Use `FolderPath` for a path of the machine, `StorePath` and `StoreDir` for a path in a store, and `RepoPath` in a script for a path in the repository. Take the separator of a path of the machine from its type (`FolderPath::separator`), and do not write `\` or `/` for it in the code. A script can join names with `/`, because each system reads such a path. It must not write that text into a generated file, and must not compare it with a path that the system gave.
- **A generated file is the same on each system.** It has `/` in each path, LF line ends, and no path of the machine. A tool can write the path of the system into its output. Write that part again from a typed path, as `with_source_header` does for `moonbit-community/embed`. Run the check of the file (`--check`) on Windows before you commit a new generator.
- **Verify a capability. Do not assume it from its presence.** A method of a browser or a tool can be there and do nothing. Look at the result of the operation, and report a result that is not correct as a typed error. Example: `BrowserStore` compares the size of a file with the size of the content after each `createWritable()` write, and raises `Failed` for a lost write. In a test, find the capability with a probe that does not use the code under test, and model the answer as an `enum` (`MethodProbe` and `Expectation` in `tests/okf-browser`).
- **An external tool reads no settings of the machine.** A test that starts Git gives it the settings of the test: `init_repository` with `@core.isolated_git_settings()` in MoonBit tests, and `machine.git` in the browser scenarios, where `GIT_CONFIG_NOSYSTEM`, `GIT_ATTR_NOSYSTEM` and `GIT_CONFIG_GLOBAL` apply to the Git of the test, of the command and of the server. A setting such as `core.autocrlf` of Git for Windows then cannot change a result. Some older suites give Git a list of settings of their own. Use `@core.isolated_git_settings()` in a new one.
- **Remove a folder tree that Git wrote with `remove_tree`.** Windows does not delete a read-only file, and Git writes its object files read-only, so `@fs.rmdir(recursive=true)` fails there. Use `remove_tree` also for a tree that another tool can write read-only. A program of the system that changes a tree can go into a link and change files out of the tree: `attrib` on Windows does this. So `remove_tree` in `pkgs/server` removes each link first, and `@core.UnlockCall::is_safe_for` decides if the program runs. A script has the copy between `/// The system whose rules remove a file.` and `// End of the removal of a folder tree.`, which does not run the program for a tree that has a link. The tools installer and its tests share `apps/openspec-ext/host/tree_removal.mbt` because the published tools cannot import `pkgs/server`. The helper deletes each link first. Its `attrib` and `chmod` arguments follow `@core.unlock_call` in `pkgs/server/core/tree_removal.mbt`.
- **A rule that two scripts need is one shared block.** A script cannot import a package of this repository. Give the block a start line and an end line, and add a test to `scripts/test-scripts.mbtx` that the copies are equal. When a text in a script shows that the script needs the rule, as `moonbit-community/embed@` does for the header of a generated file, the test also finds each script that needs the block.
- **A tool pin has a build that runs on each system of a developer.** These are the systems of the MoonBit pin in `.config/mise/config.toml`: Linux x64, macOS ARM64, Windows x64 and Windows ARM64. A build for another processor is sufficient when the system runs it, as Windows ARM64 runs the x64 build of MoonBit. Before you change a version in that file, make sure that the tool has that version for each of these systems.
- **A skip has a name, a reason and an owner.** A test that cannot run on one system reports a skip that names the reason, and the test says which system or engine can give it. On each other system the skip is a failure. Give a skip only after the code under test reported the fault of the system, so a skip cannot hide a fault of the code. A test that returns early on one system has a comment that says why the rule does not exist there.
- **One failed check does not hide the other ones.** Give each independent result its own soft expectation (`@expect.expect_all` in a package that has `moonrockz/expect`, `expect.soft` in Playwright). A first expectation that stops the test hid a second fault of the same system.
- **Run the checks on your system.** CI runs `mise run test`, `validate`, `test:scripts`, `test:browser` and `test:rego-wasm` only on Linux. For a shell, script, generator or harness change, run the affected checks on your system before pushing. Record the systems, inputs, results and remaining selected CI jobs under the [Strict landing gate](SOFTWARE_FACTORY.md#verification-for-the-intended-outcome).

## 7. Standards Enforcement

Every change is reviewed against this document, [AGENTS.md](AGENTS.md), [.agents/factory/profile.md](.agents/factory/profile.md), and [.agents/factory/local.md](.agents/factory/local.md) before opening or merging a pull request using the single shared checklist in [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md).

Some kinds of work also need an adversarial review, which tries to prove the work wrong: a proposal, design or plan of spec-driven work (OpenSpec, superpowers or a different method), a format on disk or on the wire, a security boundary, a claim about an outside tool or format, and platform behavior that CI does not run. [.agents/skills/adversarial-review/SKILL.md](.agents/skills/adversarial-review/SKILL.md) gives the kinds and the method.
