# Design

## Context

See [the proposal](proposal.md) for the guidance faults and executable pilot. `scripts/check.mbtx` already runs the full local gate. Provider wrappers already route to the shared skills. The `tooling/software-factory` requirements belong to the separate, unimplemented metrics change; its existing delivery flows stay unchanged. This change adds the check lifecycle to the factory map and its requirements to `tooling/change-verification`.

## Goals / Non-Goals

Keep the correction in the authoritative review skills and testing references. Use an ordinary review record in the change, issue, or pull request; no database, evidence cache, or new file format is needed. Do not claim that static checks prove how a future agent will follow guidance.

## Decisions

### VER-1. Match evidence to the finding

Suppose a review shows that a parser accepts invalid input. Validating the revised proposal establishes its structure, but the parser finding stays unresolved. Its closure condition names the input and the required result. A regression test uses the requirement or counterexample for its expectation and, where practical, fails before the fix and passes after it. If a test is not practical, the author records the limit and direct evidence that meets the same condition, or leaves the finding open.

The adversarial review skill owns this closure method. The code review skill links to it for finding closure, while keeping its own standards checklist. This avoids two copies of the method. The alternative, a new general verification skill, adds routing and context cost for a small rule.

### VER-2. Keep review history without repeating review

The author records each review's kind, reviewer, revision or diff, findings, closure condition, and evidence in the change, issue, or pull request. A fresh context reads that record. One adversarial review tests the design; one code review tests the diff against standards. The owner must request any further round of the same work. Added work outside the recorded scope needs its first applicable review, limited to that addition and its effects on reviewed work. A correction that meets a recorded closure condition does not by itself start a new review.

The parser finding remains a blocker even when the review is complete. A proposal can carry a blocking implementation task when executable evidence needs implementation. That task does not close the finding, and work that depends on an unproved design assumption cannot proceed as though it holds. A generic validator or another review is not a replacement for evidence.

### VER-3. Use the existing full gate once

Delete the separate lint and validate step from `strict-mode.md` and renumber the remaining steps. The next step, `mise run check`, already includes both. Replace the copied gate commands in the Focused and Rapid Prototyping graduation checklists with a link to this shared gate. Keep their mode-specific requirements and reporting, formatting, bundle refresh, conditional checks, hooks, and CI rules. Do not add skip flags or cached receipts. Changes to relevant inputs invalidate the affected evidence; this change does not relax the requirement to pass the full gate.

### VER-4. Select compiler contracts and proofs by the fault they can find

The owner added this scope after the initial code review. Use `declare` when an agreed API should exist before its implementation or when a separate contract file improves independent implementation and testing. The compiler checks that the implementation matches the declared signature. Tests or proof contracts state behavior; a declaration alone does not prove it.

For pure algorithmic invariants, bounds relationships, and state transitions with a precise specification, consider a proof when checking all modeled inputs adds value beyond sampled tests. A short decision should name the obligation and its expected benefit, or explain why an existing check is enough. Do not require declarations for every existing API or proofs for documentation and I/O behavior.

Put the selection rule in `CODING_STANDARDS.md` and the procedure in a new on-demand testing reference, `contracts-and-proofs.md`. Route it from the testing skill and review checklist. The procedure uses `moon check --deny-warn --warn-list '+68'` for declarations and `moon prove <package>` for obligations in a proof-enabled package. Warning 68 must be enabled so a manifest suppression cannot hide a missing implementation. Record the source revision, proof scope, toolchain, Why3 and solver versions and configuration, assumptions, and goal results. A timeout, unknown result, skipped obligation, or assumed contract cannot count as a proved obligation. Check that preconditions admit the required valid inputs so an impossible precondition cannot establish behavioral closure.

The current proof model uses unbounded integers. Keep runtime boundary, overflow, integration, and target-specific tests. A package-only proof assumes dependencies; prove affected repository dependency contracts and record the external contracts that remain trusted. Changes that introduce production proofs must pin and run their proof toolchain in repository tasks and CI before relying on the result. This guidance change does not install a solver or add a global proof gate to a repository with no proof-enabled packages.

The alternative, making `moon prove` mandatory for the whole workspace now, adds a gate without any production obligations. Blanket `declare` stubs likewise duplicate APIs without finding a new fault. The chosen rule targets checks with a concrete purpose.

### VER-5. Keep draft checks separate from the baseline

The owner selected `checks/` as the home of executable checks and fixtures,
with mise entrypoints under `scripts/`. Each check has a stable directory ID,
`check.mbtx`, `README.md` describing its purpose and limits, and `fixtures/`.
Use `checks/drafts/<id>/` for candidates and `checks/baseline/<id>/` for the
checks selected by validation. The directory determines the stage; do not
store a second status field. Drafts can contain the same ID as a baseline
check when proposing a replacement, and the baseline remains active.
Track `.gitkeep` in both stage directories so an empty stage survives a clean
checkout. Discovery ignores only that marker; other entries must be check
directories with valid IDs.

`scripts/checks.mbtx` accepts no arguments for the baseline, or `draft <id>`
for an explicit trial. Parse IDs before building paths. For each selected
check, run formatting validation, `moon test --deny-warn --target wasm`, and
then `moonx` on the check. Do not execute a check whose prerequisites failed.
Report failures for each independent selected check and exit nonzero if any
failed. Run in sorted ID order. Default discovery does not parse, format, test,
or execute draft scripts. An empty baseline reports zero checks, not a claim
that a named draft passed. Missing stage directories or malformed selected
packages fail, so a missing baseline cannot silently pass as empty.
An invalid baseline entry is a reported failure; it does not prevent valid
independent entries from running.

Promotion is a normal Git change that moves the candidate into the baseline
after its passing and failing fixtures, repository trial, and applicable
reviews are recorded. For replacement, review the delta against the existing
baseline, retain its ID, and replace it with the tested candidate. Do not keep
two copies in the baseline. Acceptance occurs when that change lands on main;
a proposed baseline change still needs the normal Strict gate and `ci-ok`.
Deletion and rollback use reviewed Git changes with a reason. No promotion
daemon, receipt cache, or automatic overwrite command is needed for this pilot.

Standalone `.mbtx` checks avoid another workspace module and allow an incomplete
draft to stay outside package-wide builds. The coding standards get a narrow
location exception for check implementations. The entrypoint remains under
`scripts/`. The runner checks each selected implementation's shared `ExitCode`
block against its own before execution; draft bodies are not read by default.
That keeps the shared script rule without enrolling drafts in mandatory checks.

### VER-6. Check the registered agent routes

The first candidate is `agent-routing`. Read the three-column routing tables
in `AGENTS.md` whose first header is `Agent` and whose last header ends in
`skill`, ignoring fenced examples. Within each table, require one canonical
skill identity across its rows. Each skill cell has one backticked repository
path of the form `<provider>/skills/<id>/SKILL.md`; derive the canonical path
`.agents/skills/<id>/SKILL.md` from it. An agent cell can name a backticked
wrapper file or a skill-only invocation. Reject malformed routing rows and a
document with no routing tables rather than reporting success with no routes.
For a skill-only invocation, require its backticked ID to match the table's
canonical skill ID. Reject symbolic links in selected check paths and registered
file paths; these paths refer to files in this checkout.
Support optional outer table pipes, and normalize all CRLF line endings before
parsing rows or Markdown frontmatter.

Resolve registered files with exact path-component spelling on each platform.
Reject absolute paths, traversal segments, and invalid check or skill IDs at
the boundary. For a provider skill or agent wrapper, check an exact backticked
canonical reference in its instructions. In Markdown, omit YAML frontmatter;
in Codex TOML, parse `developer_instructions` with the pinned TOML parser.
A correct path in metadata alone is not a route. Canonical skill files need
to exist, but do not need a reference to themselves. Report the originating
AGENTS line and the relevant path for each failure. This checks declared
references; it does not prove that an agent follows their meaning.

The pure core takes document contents and file-presence results as inputs.
The filesystem and process calls stay in the two standalone entrypoints.
Runner orchestration takes explicit boundary callbacks; its JSON fixtures under
`checks/fixtures/` assert selection, ordering and skipped calls. The routing
check's Gherkin fixtures stay beside its implementation.
Fixtures exercise missing wrappers and targets, crossed routes, metadata-only
references, malformed or empty maps, case differences, both instruction
formats, and CRLF. Runner tests cover draft isolation, same-ID replacement,
invalid IDs and prerequisites, and failure aggregation. A trial of the real
repository confirms the wiring. Ordinary types and regression fixtures fit
these finite parsing and selection rules; a formal proof adds no needed
coverage in this pilot. The standalone implementation has no separate API
handoff that needs a `declare` contract; the compiler and fixture expectations
check its interface and behavior directly.

## Risks / Trade-offs

### Delivery prerequisite: JSON-LD recursion frame

The owner requested a merged PR on 2026-12-08. `moonbase-mkj` blocks that
delivery: the existing nesting regression exhausts the default wasm call stack
before the existing 128-call guard can return its typed error. A focused probe
reached depth 112 with monotonically increasing depth and work; the smaller
valid case returned to depth zero. It did not show leaked depth or a remote
context cycle. The source and toolchain match the previously reproduced failure.

Keep the 128-call limit, work budget, algorithm order, and error mapping.
Extract object-context preparation (imports, base, vocabulary, default values,
and term-scope construction) into a helper that returns before recursive term
definition starts. This removes those preparation locals from the recursive
frame without changing the algorithm. Verify that this actually fixes the
default-runtime regression; if it does not, do not claim closure from extraction
alone. Extend the fixture to exercise the supported context-processing boundary
and one call beyond it. Run RDF tests and relevant conformance tests, refresh
the web bundle if its dependency output changes, and complete Strict.

This corrective scope receives its first applicable adversarial and code
reviews. Existing factory reviews stay complete. No guidance splitting or
additional factory feature is part of this delivery checkpoint.

The subsequent full gate exposed a failure in the server test helper that closes
one lock and immediately acquires another. The full wasm suite failed twice at
that acquisition; the isolated scenario passed on the same source. The two
callers model replacement with no observable free lock. They now use the existing
`with_lock` helper throughout the record replacement. The find test still checks
the replacement secret and response time after the old record disappears. The
stop test still checks all five reply cases and the replacement secret transition.
This fixture correction changes no production locking behavior. It receives its
first code review and verification on both supported server targets.

The first push exposed a further execution-boundary defect. Git exports its
repository environment to the pre-push hook. Those variables override `git -C`
in test fixtures, so their Git commands changed the parent repository metadata.
The test runner now asks Git for its repository-local variable names and removes
them from the complete environment passed to `moon test`. Windows comparisons
ignore case; retained names and values stay unchanged. A failed or empty Git
response stops preparation before any workspace test runs. The hook commands,
test targets and required gates stay unchanged.

The regression uses two minimal fixture repositories and read-only Git commands.
It checks both worktree and index selection, preserves an unrelated author
environment value, and checks that sentinel HEAD, config and index files stay
unchanged. The fixture supplies its own global/system configuration boundary.
The test runner continues to preserve normal host settings outside Git's local
repository selection. Runtime tests are required for this process boundary;
a proof of the map filter alone would not establish Git's behavior.

| Risk | Mitigation |
| --- | --- |
| Clearer guidance does not guarantee agent compliance | Describe this as guidance, not runtime enforcement. Defer live agent trials and grade actual artifacts and tool events when a later change adds them. |
| A record is mistaken for fresh evidence | Name the checked revision or diff and relevant environment; rerun affected checks after source, dependency, configuration, toolchain, or target changes. |
| Hooks still repeat some local checks | Keep them. This change removes only the duplicate manual instructions and makes no elapsed-time claim. |
| A successful proof is mistaken for unrestricted runtime correctness | Record the model, assumptions, and discharged goals; retain tests for behavior outside that model. |
| A candidate check starts blocking unrelated work | Baseline selection never reads draft scripts; an explicit draft ID is required for a trial. |
| The route parser is mistaken for a general Markdown checker | Define its routing-table contract and reject malformed selected tables; do not inspect prompt wording or claim instruction compliance. |

## Verification

Run one independent adversarial review before implementation and one code review after the edit. Keep their findings and closure evidence in the verification evidence section of `tasks.md`. Compare the resulting command sequence with `scripts/check.mbtx` and the unchanged hooks and CI configuration. Run the full Strict gate and record its result, including the OpenSpec structural check and requirement acceptance tests that it invokes. No new test will assert the exact wording of a prompt. Static inspection verifies the guidance change; it cannot prove future agent compliance or token savings.

The added proof scope gets its first applicable reviews without repeating the completed reviews of the original scope. Use small local compiler and prover probes for the outside-tool claims. The observed probe results and their limitations belong in `tasks.md`; the local fixtures stay in `.dev/out/`.

The check lifecycle and routing pilot get their first applicable reviews. Run
the candidate's fixtures and explicit trial before proposing its baseline
move. Run `mise run test:scripts`, the new baseline validation task, lint and
validation after integration. Preserve the recorded unrelated RDF blocker
unless evidence shows its relevant inputs changed. Do not rerun it to obtain
the same failure or mark the full Strict gate as passed.

## Migration Plan

The guidance and baseline check take effect with the normal pull request. No
product runtime migration is needed. Revert the factory-check wiring and
baseline move together to roll back the pilot; drafts remain opt-in.
