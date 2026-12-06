# Coding Standards

These standards apply to all MoonBit libraries, apps, tests, and task scripts in Mission Control. Keep this file as the single reference for how code is modeled, written, tested, and reviewed.

The automated and human review checklist that enforces these rules lives in [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md).

## 1. Functional Core, Imperative Shell

- Prioritize functional programming. Put domain rules, state transitions, parsing, and decisions in a pure functional core, and keep I/O, external processes, network calls, file systems, clocks, and orchestration in a thin imperative shell.
- Pass all dependencies and inputs explicitly (including clocks, environment values, and platform rules). Do not read hidden global or process state from domain code.
- Return values, decisions, or explicit domain events from the core for the shell to execute.
- Keep I/O strictly inside the boundary packages:
  - `scripts/` (`.mbtx` task scripts)
  - `apps/` (`apps/cli`, `apps/web`, `apps/desktop-host`, `apps/tools` entrypoints; keep pure sub-packages such as `apps/cli/command`, `apps/cli/request`, `apps/cli/output`, and `apps/desktop` free of I/O)
  - OKF store packages (`pkgs/okf/fs`, `fs/node`, `fs/browser`, `idb`, and later stores)
  - `pkgs/server` (excluding its pure `pkgs/server/core` and `pkgs/server/backends/*` packages)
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

### Open-closed extensibility

- When a subsystem supports pluggable providers, backends, or strategies (such as VCS backends, storage providers, or metadata derivers), model the extension point with an open MoonBit trait (`pub(open) trait`) and pure decision trees or explicit value pipelines (such as `Inquiry[T]`) rather than closed `match` statements over a hardcoded list.
- Provide small functional adapters (wrapping a lambda in a struct that implements the trait) where helpful for composition and testing.

### Immutability

- Protect immutability through the entire value graph. Do not expose mutable `Array`, `Map`, or other aliases that allow callers to invalidate a domain value after construction.
- Use `ReadOnlyArray`, immutable views, or defensive copies at API boundaries.
- Express state changes as explicit transitions that return new values and leave earlier values unchanged.

## 3. MoonBit Language and Module Conventions

- **Constructors:** Use MoonBit's custom constructor functions for APIs we own (`fn Foo::Foo(...) -> Foo` or `fn Foo::Foo(...) -> Foo raise FooError`) instead of `::new`. Call them as `Foo(...)` or `Foo::Foo(...)` when qualification is needed. Use dependency APIs as provided.
- **Errors:** Use typed `suberror` values. Never match on error message text, and never call `abort` or `panic` for a fault that caller or external input can trigger.
- **Public APIs and docs:** Give every public item a doc comment that agrees with its behavior. Write documentation, comments, specs, and commit messages in ASD-STE100 Simplified Technical English.
- **Multi-target libraries:** Library packages must build and test on `wasm`, `wasm-gc`, `js`, and `native`. When a package intentionally restricts targets, state the reason in a comment in `moon.pkg`. Use `options(targets: ...)` or `#cfg` for per-target code.
- **Warnings:** Do not add a `warnings` override in `moon.pkg` without a comment stating the reason and the condition to remove it. Keep overrides as narrow as possible.
- **Formatting and checks:** Run `mise run format` before committing MoonBit code. `moon check --deny-warn`, `mise run lint`, and `mise run validate` must pass.

## 4. Task Scripts

Write task and automation scripts in MoonBit as standalone `.mbtx` files under `scripts/`, not as bash or PowerShell. One script works on every platform and uses the mise-pinned toolchain.

- Run scripts with `moonx scripts/<name>.mbtx` and declare their tasks in `.config/mise/config.toml` (`run = "moonx scripts/<name>.mbtx"`).
- Put the `import { ... }` block in frontmatter between two `----` lines at the start of the file, and place the doc comment after it (required to avoid `unfenced_import` warnings under `--deny-warn`).
- Do not put a shebang line in a `.mbtx` file (keep the toml task declaration instead of a mise file task).
- Pin the version of each import (for example, `"moonbitlang/async@0.22.10/process"`). Use `moonbitlang/async` for processes (`@process.run`, `@process.collect_output`), files (`@fs`), and `@stdio`; use `moonbitlang/core/env` for `@env.args()`, environment variables, and `@env.exit`.
- `@env.args()` puts the script binary at index 0; task arguments start at index 1 (`mise run task -- arg`).
- Parse arguments and inputs once into domain types and exit with a usage error for unknown arguments.
- Exit with `1` for failure and `2` for usage error through the script's copy of `ExitCode` (never print and continue). `scripts/test-scripts.mbtx` verifies that every script's `ExitCode` matches.

## 5. Testing Style and Property-Based Laws

- **Unit and smart-constructor tests:** Keep focused unit and regression tests beside each package. Test every rule of a smart constructor with boundary values on each side of the limit.
- **Assertions:** Use `moonrockz/expect`. Group related independent assertions with `expect_all` and `s.expect` so one failure does not hide others. Keep prerequisite checks outside the soft assertion group when later checks depend on their values.
- **Property-based laws:** Establish algebraic, domain, codec, and parser laws under `tests/<area>-laws/` using `moonrockz/expect`'s `for_all` and MoonBit QuickCheck. Generate valid domain inputs by construction, supply shrinkers that preserve validity, and set explicit seeds, case counts, and size limits so failures are reproducible across all four targets.
- **Acceptance tests:** Write Gherkin acceptance tests with `moonrockz/moonspec` under `tests/<area>-acceptance/`. Exercise public APIs, describe observable behavior, and keep scenario state local to each `World`.
- **Workspace layout:** Acceptance and law suites belong to the unpublished `tests` module. Declare target restrictions per package in `moon.pkg`; `scripts/test.mbtx` discovers packages recursively and respects `supported_targets`.
- **Verification modes and test execution:** Follow [.agents/skills/test-director/SKILL.md](.agents/skills/test-director/SKILL.md) for mode-based testing workflows (`Strict` default vs. opt-in `Focused` and `Rapid Prototyping`) and on-demand testing references.

## 6. Standards Enforcement

Every change is reviewed against this document and [AGENTS.md](AGENTS.md) before opening or merging a pull request using the single shared checklist in [.agents/skills/code-review/SKILL.md](.agents/skills/code-review/SKILL.md).
