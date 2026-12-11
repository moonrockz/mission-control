---
name: code-review
description: Review a Mission Control diff, branch or pull request against CODING_STANDARDS.md and AGENTS.md. Enforces domain types (no primitive obsession; parse, do not validate; smart constructors; discriminated unions and typestate; separation of serializable DTOs and core business types; open-closed traits), pure domain code, I/O boundaries, property-based laws, OpenSpec agreement, targets and warnings. Use after a change and before a pull request. Reports findings and does not edit files.
---

# Code review

Use this skill to review a change to Mission Control, a MoonBit monorepo of
libraries (`moonrockz/mdc`, `moonrockz/ears`, `moonrockz/okf`, `moonrockz/rego`),
shared contracts, a server, a CLI, a web UI and a desktop shell. The review does
not edit files. It reports actionable findings that enforce `CODING_STANDARDS.md`
and `AGENTS.md`.

This file is the one checklist for every agent tool. The reviewer agents in
`.claude/agents/`, `.cursor/agents/`, `.codex/agents/`, `.github/agents/`, and
`.opencode/agents/`, and the per-tool `code-review` skill wrappers in
`.claude/skills/`, `.cursor/skills/`, `.github/skills/`, `.grok/skills/`,
`.gemini/skills/`, and `.opencode/skills/`, only point here. Change the checklist
here, not in a wrapper.

## Start

1. Read `CODING_STANDARDS.md` and `AGENTS.md`. Those files are the authoritative
   standard for the review. When this file and `CODING_STANDARDS.md` or
   `AGENTS.md` disagree, `CODING_STANDARDS.md` and `AGENTS.md` win.
2. Find the change. Use the target that the caller gives. Else review
   `git diff origin/main...HEAD` and the uncommitted changes.
3. When the change belongs to an OpenSpec change, read its `proposal.md`,
   `design.md`, `tasks.md` and the spec deltas in `openspec/changes/<name>/`, and
   the main specs in `openspec/specs/` that the deltas change.
4. Read the full changed files, not only the diff lines, before you report a
   finding.
5. When the change is one of the kinds of work in
   `.agents/skills/adversarial-review/SKILL.md`, say in the report that it needs
   an adversarial review. That review is a different one, by a different agent.
   Do not do it here.

Use the compiler for mechanical questions. You can run `mise exec -- moon check
--deny-warn --target <target>`, `mise exec -- moon test <path> --target <target>`,
`mise run validate` and `mise exec -- openspec validate --all --strict`. Do not run
commands that write to the repository, push, or change the tracker.

## Checklist

### 1. Domain types and functional modeling (highest priority)

Enforce *Domain Modeling Made Functional*: no primitive obsession; parse, do not
validate; make invalid states unrepresentable.

- A public function, field or step that takes or holds a raw `String`, `Int`,
  `Array` or `Map` for a value with rules. Look for names such as `name`, `title`,
  `caption`, `label`, `key`, `path`, `dir`, `id`, `urn`, `url`, `level`, `limit`,
  `width`, `code`, `version`, `type`, `revision` and `rule`. If the value has
  rules (non-empty, character set, range, format, fixed set), it needs a type.
- A `pub(all)` struct, a public tuple struct or public fields that let a caller
  make a value that breaks its rules, for example a negative limit or an empty name.
- A smart constructor that is missing, uses `::new` on an API we own instead of
  MoonBit's `fn T::T(...) -> T raise SomeError`, or can be bypassed.
- Validation in place of a parse: a `Bool` check such as `is_valid_*` or
  `validate_*`, `is_empty()` or `trim()` checks far from the boundary, or the same
  rule checked in more than one place.
- A raw value that crosses past the boundary after a parse already made the type.
- Flat structs with nullable fields or boolean flag combinations where a
  discriminated union (`enum` with payloads) or typestate makes invalid states
  unrepresentable.
- A string or an integer code where a closed `enum` fits, or a closed `enum`
  switch on an open-ended axis where a validated open ID and `pub(open) trait` fit.
- Core business model types carrying wire JSON or file persistence serialization
  concerns (`ToJson`, `FromJson`, TOML/YAML layout assumptions) instead of keeping
  boundary DTOs distinct with explicit `to_domain` / `from_domain` / `to_wire`
  mappers, or persisting redundant derived fields that can contradict truth on disk.
- A new JSON codec that encodes a discriminated union with a discriminator field
  (`"kind"`, `"type"`) or a lower-case case name, instead of an object with the
  constructor name as its one key (`{"OnLine": {...}}`, or `"Archived"` for a case
  without a payload). An external format that requires a different encoding is an
  exception when the doc comment names it. Do not report an older codec that the
  change does not touch.
- A parse error that is not a typed `suberror` naming the input and broken rule.
- Free text without rules kept as `String` without a doc comment when the choice
  is not obvious.

### 2. Purity, boundaries and immutability

- I/O outside boundary code (`scripts/`, standalone `checks/` entrypoints, `apps/` entrypoints, OKF store packages,
  `pkgs/server` excluding `core` and `backends/*`, and `tests/`). Library cores
  and pure sub-packages must stay pure.
- Domain functions that read hidden state (process environment, clock, working
  directory) instead of explicit inputs, providers, or pure decision trees.
- Public values that can mutate after construction, or a mutable `Array` or `Map`
  escaping a domain value (missing `ReadOnlyArray` or defensive copy). Transitions
  must return a new value and leave the earlier value unchanged.

### 3. Testing and property-based laws

- Missing boundary tests on both sides of each limit for a smart constructor.
- Independent assertions not grouped with `expect_all` / `s.expect` where
  appropriate, or prerequisite checks placed inside `expect_all`.
- New domain models, state transitions, codecs or parsers lacking property-based
  laws under `tests/<area>-laws/` (QuickCheck + `for_all`, valid-by-construction
  generators, validity-preserving shrinkers, explicit seeds, case counts and size
  limits).
- Acceptance tests mutating shared state outside a scenario `World` or reaching
  into private internals instead of public APIs.
- An API contract or pure invariant without the verification assessment that
  the standards require, or proof evidence that exceeds its checked obligations
  and assumptions. Use the testing skill's
  [contracts and proofs reference](../test-director/references/contracts-and-proofs.md).

### 4. Public API, targets, warnings and errors

- A public item without a doc comment, or a doc comment that disagrees with the
  behavior.
- An error matched by its message text instead of a typed `suberror`, or an
  `abort` / `panic` reachable from external or caller input.
- Library code that does not build and test on `wasm`, `wasm-gc`, `js` and
  `native` without a comment in `moon.pkg` giving the reason for the target limit.
- Per-target code that does not use `options(targets: ...)` or `#cfg`.
- A `warnings` override in `moon.pkg` without a comment stating the reason and
  removal condition, or wider than necessary.

### 5. Task scripts (`.mbtx`)

- New automation written in bash or PowerShell instead of a `.mbtx` script under
  `scripts/`, or under `checks/` for a factory check as the standards permit.
- Unfenced `import { ... }` blocks outside frontmatter `----`, unpinned import
  versions, shebang lines, raw CLI argument handling without parsing into types,
  or exit codes that bypass `ExitCode` (1 for failure, 2 for usage error).

### 6. Cross-platform rules

Most CI jobs run only on Linux. Look for code that can fail on macOS or Windows,
or on ARM64.

- A decision of the core that reads the platform of the machine
  (`@async.platform`, an environment variable) instead of a platform that the
  caller gives as a value, or a rule of one platform without a test that runs
  on each machine.
- A new copy of the function that changes the platform of the machine into a
  `@core.Platform`.
- A path of the machine that is a raw `String` in the core, a separator of such
  a path written as `/` or `\` in the code, or a path of the machine in a
  generated or committed file.
- A generator whose output can be different on Windows: `\` in a path, CRLF line
  ends, or the output of a tool copied without a correction.
- A capability that the code assumes from the presence of a method or a tool,
  without a look at the result of the operation.
- A test or a harness that starts Git or another tool with the settings of the
  user or of the system, for example a raw `execFileSync("git", ...)`.
- `@fs.rmdir(recursive=true)` on a folder that has a Git repository, or files
  that another tool can write read-only, in place of `remove_tree`.
- A program of the system that changes a folder tree (`attrib`, `chmod`,
  `icacls`) while the tree can have a link, or with a path that can be a link.
- A rule that two scripts have in two versions, or a shared block without its
  test in `scripts/test-scripts.mbtx`.
- A new or changed tool pin without a build that runs on each system of the
  MoonBit pin: Linux x64, macOS ARM64, Windows x64 and Windows ARM64.
- A skip without a reason, a skip that each system or engine can give, or a skip
  that the test gives before the code under test reported the fault.
- Independent results of a harness behind one hard expectation, so the first
  failure hides the other ones.
- A workflow change that violates the scarce-runner budget (adds `pull_request`
  to release workflows, adds an ungated macOS/Windows job to `ci.yml`, splits
  `smoke-tests.yml` into multiple jobs per OS, or schedules more than one
  `macos-latest` runner concurrently without `needs` ordering) — enforced by
  `checks/baseline/ci-runner-budget/` in `mise run validate:factory`.
- An OS-agnostic test added to `.github/actions/smoke-tests/action.yml` that
  belongs in Linux `mise run test`, inflating scarce macOS/Windows runner time,
  or a PR touching OS-specific code without noting local cross-platform evidence
  or the minimal `ci:*` PR label (`ci:windows`, `ci:macos`, `ci:binaries`, `ci:full`).

### 7. Specs, tasks, docs and commits

- Behavior, a public API or a requirement changing without an OpenSpec change,
  or code disagreeing with its spec, design or ticked tasks.
- A ticked task in `tasks.md` whose behavior or test is missing.
- Files under `.dev/` staged or committed.
- Comments, specs or commit messages not written in ASD-STE100 Simplified
  Technical English, user-facing docs that drift into bloated AI slop instead of
  clear, approachable prose (do not force strict ASD-STE100 on user docs when it
  would sound robotic or restrict great documentation), or README examples
  disagreeing with the API.
- A change to visible user-facing UI (`apps/web/`, `apps/desktop*`), CLI
  commands (`apps/cli/`), or user workflows that omits paired user-documentation
  updates and refreshed orientation screenshots (or an explicit note explaining
  why no visible user surface changed). When user docs or visible UI changed,
  note in the report whether a `user-docs` doc review
  (`.agents/skills/user-docs/SKILL.md`) is needed.
- A commit message that is not a Conventional Commit, or contains AI attribution
  or `Co-Authored-By` lines.
- A new domain term without its entry. A diff that introduces a domain term
  adds the term to the project data dictionary (`.mission-control/dictionary/`).
  A type, a field, a command or a text with a new meaning introduces a term.
  The finding names the term and the missing entry. The method for a term is
  `.agents/skills/domain-language/SKILL.md`; the review does not run the audit.

## Report

Run one code review of the recorded scope. Further rounds of the same review
need the owner's request. Keep the adversarial review separate. Use
[Number of reviews](../adversarial-review/SKILL.md#number-of-reviews) for the
review record and new work outside that scope, and
[Finding closure](../adversarial-review/SKILL.md#finding-closure) to verify
corrections. Read the existing record before starting; a new context does not
restart a completed review.

Give findings in order of severity (`P0` / `P1` / `P2` / `P3`). For each finding
give:

- `path:line`
- The rule from `CODING_STANDARDS.md`, `AGENTS.md`, or this checklist
- The problem in one sentence, and a concrete case where it fails or misleads
- The fix, for example the domain type, discriminated union, or smart constructor
  to add
- The closure condition and the check that can test it

Mark each finding as **confirmed** (you read the code or ran the check) or as a
**question** (you need the author's intent). Do not praise and do not list style
points that the formatter or the linter already checks. If you find nothing, say
so in one line.
