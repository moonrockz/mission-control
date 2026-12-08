# Tasks

The adversarial review precedes these tasks. Record it in the verification evidence section of `tasks.md`. Tick tasks only after the Strict gate and the code review pass.

## 1. Finding closure and local verification

Beads issue: `moonbase-psw`.

- [x] 1.1 Update the adversarial review skill with concrete closure conditions, scoped evidence, and persistent review records. Link the code review skill to that method and give each review kind its own one-review limit. Verify the parser, resumed-context, added-scope, and unresolved-blocker scenarios against the resulting guidance, and record the locations in the verification evidence section of `tasks.md`.
- [x] 1.2 Remove the duplicate preliminary lint and validate commands from the Strict gate and route both graduation checklists to it. Compare all three entry points with `scripts/check.mbtx` and verify that conditional checks, mode-specific requirements, hooks, and `ci-ok` remain in effect; record the result in the verification evidence section of `tasks.md`.
- [x] 1.3 Run the full Strict gate, including OpenSpec validation, and one code review of the diff. Record commands, results, scope, review findings, and their closure evidence in the verification evidence section of `tasks.md`; leave any unmet condition unresolved.

## 2. Compiler contracts and proof selection

Beads issue: `moonbase-psw`. The owner added this scope after the initial reviews.
Its first adversarial review precedes task 2.1; the original scope is not reviewed again.

- [x] 2.1 Add a concise selection rule to the coding standards and an on-demand testing reference for `declare` and `moon prove`. Route it from testing and review guidance. Verify missing and mismatched declarations, a passing proof, and an unproved false postcondition against the pinned compiler; document the model limits and proof toolchain requirements.
- [x] 2.2 Run the first code review of the added scope and validate the updated OpenSpec tree. Record proof probe commands and outcomes, review closure evidence, and the unchanged Strict blocker here.

## 3. Executable factory checks and promotion

Beads issue: `moonbase-psw`. The owner requested an executable check home with
distinct drafts and baseline. This scope gets its first adversarial review
before implementation; completed reviews are not restarted.

- [x] 3.1 Establish the `checks/drafts` and `checks/baseline` lifecycle and the typed `scripts/checks.mbtx` entrypoint, with runner fixtures proving draft isolation, same-ID replacement, prerequisite handling, and failure aggregation. Document promotion in `SOFTWARE_FACTORY.md` and the commands in `checks/README.md`.
- [x] 3.2 Implement the agent-routing candidate with valid and defective fixtures, including missing and crossed routes, metadata-only references, malformed maps, case-sensitive resolution, and Markdown/TOML instruction bodies. Run its explicit draft trial against the repository and record the actual results.
- [x] 3.3 Run the first code review of the added scope, close findings with executable checks, and propose the tested candidate as the baseline check. Wire baseline execution into validation, run script tests, lint and validation, and record the full-gate blocker without ticking tasks prematurely.

## 4. Delivery prerequisite

The owner requested delivery as a merged PR. The bounded correction below
resolves `moonbase-mkj` without changing the existing RDF nesting contract.

- [x] 4.1 Extract context preparation from the recursive JSON-LD frame, verify the existing failing wasm regression and the supported depth boundary, run RDF and relevant conformance checks, and record first reviews of this correction.
- [x] 4.2 Correct the server replacement fixtures, complete their first code review and the remaining Strict checks, and record closure evidence for delivery. The owner authorized merge on 2026-12-08; deployment is not requested.

## Workflow follow-up

- Open one pull request through the standard flow after the gate passes, then merge after the required checks pass. Record the merged SHA in the implementation tracker and close it. The owner authorized merging it on 2026-12-08. Deployment is outside this request.
- Archive through the normal OpenSpec workflow after review and verification.

## Verification evidence

These records retain the outcomes of each checkpoint. Later delivery evidence
supersedes earlier unresolved status only for the checks and findings it closes.

### Subsequent pre-push isolation correction

The first publication attempt failed before a remote branch was created. The
hook's inherited Git environment redirected temporary fixture commands into
this worktree's Git metadata. The original branch and index were restored at
`d3ea6c7`, injected test configuration was removed, and the temporary fixture
worktree registration was removed. The working files were preserved. The local
recovery record is `hook-metadata-recovery.log`.

The first adversarial review, fresh-context `hook_env_adversarial` using
`gpt-6.2-astra`, required Windows case-insensitive environment filtering and
separate worktree and index assertions. Both regressions failed without the
filter and pass with it. The first code review, `hook_env_code_review`, found
that the regression read host Git configuration. A malformed global config
reproduced that failure. A fixture-owned empty config and disabled system config
closed it. No second review was run.

All seven `scripts/test.mbtx` tests pass, including the hostile-config run.
`mise run format` and all 28 script suites pass after the correction. Logs:
`hook-env-red.log`, `hook-env-green.log`, `hook-env-review-red.log`,
`hook-env-review-green.log`, and `scripts-hook-env.log` in the local evidence
directory. Production modules and the ordinary test inputs did not change.
The actual pre-push hook must also pass before publication; its result belongs
in the PR receipt. This correction does not waive any hook or CI check.

### Gate before the publication attempt

Date: 2026-12-08. Code revision: `0252fdd9799d249ecc13e3f8d55a08f0cb03288f`.
Base: `d5c03aab819baafc7286a28cbcf9023a7620d3da`. Platform: macOS ARM64.
Toolchain: mise-pinned MoonBit `1.0.0-rc1+3c0520448`.

The initial `mise run check` failed in the server fixture. It is not recorded as
a pass. After the correction, its affected test step and all downstream steps
passed. Lint and validation were refreshed for the corrected source and
planning artifacts. Together these complete the Strict gate for this revision.

| Check | Result |
| --- | --- |
| `mise run format`, `mise run lint` | Passed. Pre-commit format and compiler checks also passed. |
| `mise run validate` | Passed, including 72 OpenSpec items, 4 OpenSpec acceptance tests, and the baseline routing check. |
| `mise run test` | Passed: wasm 1,623; wasm-gc 1,102; JavaScript 1,719; native 1,683. |
| `mise run test:launch` | Passed all 3 test blocks on each of native and wasm. |
| `mise run test:rego-wasm` | Passed all selected SDK and OPA oracle suites. |
| `mise run build` | Passed all four targets. |
| `mise run test:browser` | Passed 3 store, 84 launch/UI, and 39 Rego browser cases across the three engines. |
| `mise run test:scripts` | All 28 script suites passed after the factory corrections. Later RDF and server fixture edits do not affect their inputs. |

Logs are in the local `.dev/out/factory-verification/` directory:
`lint-lock-correction.log`, `validate-delivery.log`,
`test-lock-correction.log`, `launch-delivery.log`, `rego-delivery.log`,
`build-delivery.log`, `browser-delivery.log`, and `scripts-checks.log`.
The browser run preceded the server test-only correction; browser source,
dependencies, configuration, toolchain and targets did not change afterward.
All first reviews and closure evidence are recorded below. No review was
restarted for a correction.

Measured scope: the Strict instructions remove two redundant manual command
invocations, one lint and one validate. The routing pilot checks 36 registered
routes and 48 files, with 25 routing scenarios and eight runner lifecycle
fixtures plus real CLI failure tests. Compiler/prover probes distinguish
declarations from implementations and proved obligations. This change does not
measure end-to-end time or token savings, or prove future agent compliance.

All implementation tasks are complete. The RDF blocker is closed by the
regression, boundary, conformance and full-target evidence. Archive and spec
sync are prepared for the same PR. Merge remains subject to CI on its actual
head; the merged SHA will be recorded in the implementation tracker.

### Server replacement fixture correction

The full wasm suite failed twice at the test helper's immediate lock acquisition,
`fake_wbtest.mbt:82`, on unchanged source. The isolated find scenario passed on
that same source. Logs: `check-delivery.log`, `test-delivery.log`, and
`find-retry.log` under `.dev/out/factory-verification/`. The underlying host
lock-acquisition failure was not established; it is not evidence of a production
locking defect.

Both replacement scenarios now hold the instance lock throughout the record
change, as their no-free-lock premise requires. The existing assertions still
require the new secret, timely completion, and the expected request count. The
first code review, fresh-context `server_fixture_code_review`, found no issues.
It confirmed separate coverage of actual lock release and acquisition in
`serve_wbtest.mbt:70` and real restart in `start_wbtest.mbt:478`. This bounded
fixture correction needs no separate adversarial review. Earlier reviews were
not repeated.

Focused wasm runs passed both replacement scenarios. `mise run format` and
`mise run lint` passed. The full corrected wasm suite passed all 1,623 tests and
wasm-gc passed all 1,102 tests. JavaScript, native and the downstream gate stages
remain in progress at this checkpoint. Logs: `find-lock-green.log`,
`stop-lock-green.log`, `lint-lock-correction.log`, and `test-lock-correction.log`.

### Scope

Date: 2026-12-08. Base: `d5c03aab819baafc7286a28cbcf9023a7620d3da`.
The original scope changes the two review skills, the Strict reference, the two
graduation checklists, and this OpenSpec change. The added proof scope also
changes the coding standards, testing skill routing, and its new contracts and
proofs reference. No published module or executable changes.
Beads issue: `moonbase-psw`.

The later executable-check scope adds the draft/baseline lifecycle, a standalone
runner, its fixtures, and an agent-routing pilot. It updates the task wiring,
factory map, standards location exception, and testing references. It does not
change product modules, hooks, CI jobs, or the separate metrics campaign.

### Check lifecycle adversarial review

Completed once before implementation by fresh-context `checks_lifecycle_adversarial`
using `gpt-6.2-astra`. Scope: VER-5/VER-6, task group 3, and their proposal and
requirement deltas above `f3645b2`. Reviewed planning blobs in proposal, design,
tasks and spec order: `0422a159`, `a659c7bb`, `189cdfd4`, `340588ad`.
Verdict: holds with conditions. No implementation or cross-platform runtime
claim was verified by this review.

- P2: Git drops empty stage directories. Closure requires a tracked marker,
  marker-only zero-check evidence, and failure for a missing stage. Both stages
  now contain `.gitkeep`; the runner fixture covers marker-only and missing
  stages. The fixture tests passed on the pinned wasm runner on macOS ARM64.
- P2: A crossed skill-only invocation could pass the proposed path checks.
  Closure requires binding the invocation ID to the table skill and rejecting
  a single-cell mutation. `fixtures/routes.feature` changes `review` to
  `ui-design` with all paths unchanged; it requires the line and expected ID
  in the failure. The test passed on the pinned wasm runner on macOS ARM64.

Initial draft trial: `mise run checks -- draft agent-routing` passed formatting,
all three test blocks (including 16 routing scenarios and filesystem spelling
checks), then reported 36 registered routes, 48 files, and zero failures.
Runner tests: three test blocks passed, including seven JSON lifecycle fixtures.
These establish the pilot's stated behavior, not agent compliance or token savings.

### Check lifecycle code review and corrections

Completed once by fresh-context `checks_lifecycle_code_review` on the working
diff above `f3645b2`, including the new `checks/` files, runner, fixtures and
intended baseline move. Three confirmed P2 findings blocked promotion:

| Finding | Closure condition | Executable evidence |
| --- | --- | --- |
| CRLF normalization and its fixture changed only the first newline | Fully CRLF frontmatter passes; a CRLF metadata-only reference fails | Changed fixture conversion to `replace_all` first. The valid CRLF scenario failed. Corrected both production normalizations; the valid and metadata-only CRLF scenarios now pass. |
| A row without its leading pipe silently ended the table | Defects in that middle row and a later row still give located failures | New optional-pipe scenarios failed before the correction. Parsing now supports optional outer pipes; fixtures verify missing files in a middle row and a crossed skill in the following row. |
| An invalid baseline ID stopped independent valid checks | Report the invalid entry, execute valid entries, and fail overall | Runner regression failed before the correction. Candidate parsing now preserves invalid entries as failures. The mixed-entry fixture checks valid execution; the real CLI test checks the invalid-ID diagnostic and both independent test failures. |

Local logs under `.dev/out/factory-verification/`: `runner-review-red.log`,
`routing-review-red.log`, `runner-review-green.log`, and
`routing-review-green.log`. The corrected runner has four passing test blocks
(eight lifecycle fixtures plus real CLI checks). The routing check has three
passing test blocks, including 25 Gherkin scenarios and filesystem spelling
tests. The explicit draft trial passed again with 36 routes and 48 files.
No second review was run.

The tested candidate has moved to `checks/baseline/agent-routing/` as the
proposed baseline for this branch. It is not accepted on main. The previously
recorded RDF wasm failure still blocks the Strict landing gate and task ticks.

### Integrated check verification

Pinned MoonBit `1.0.0-rc1+3c0520448`, macOS ARM64, wasm for standalone checks.
The checked source blobs are `badc6d4e` (runner), `f184993f` (routing check),
`026cc97f` (runner fixtures), and `b9e11685` (routing scenarios).

- `mise run format` passed. Explicit `moon fmt --check` passed for both
  standalone files; baseline validation also checks its implementation.
- `mise run lint` passed. `mise run test:scripts` passed all 28 scripts after
  the corrections, including the runner's real CLI integration tests.
- `mise run validate` passed every task except the OpenSpec acceptance check,
  which caught an unbound `it` in the new route requirement. The requirement
  now names its system explicitly. Rerunning the affected `validate:openspec`
  task passed 72 OpenSpec items and all four acceptance tests. Other validation
  inputs did not change. Logs: `validate-checks.log` and
  `openspec-checks-final.log` in the local evidence directory.
- The integrated baseline task passed its tests and checked 36 routes and 48
  files. Hooks, CI jobs and `ci-ok` are unchanged. Both stage markers are part
  of the proposed Git change, so a clean checkout preserves the empty draft
  stage.

The full Strict gate is **unresolved** because of `moonbase-mkj`, the previously
reproduced RDF wasm stack overflow. Its source and toolchain inputs have not
changed. This work does not claim a full-gate pass, Windows/Linux runtime
verification, or acceptance on main. No PR push, merge, deployment, archive,
or task tick is included. Browser and Rego SDK reruns remain landing work under
the cross-platform script rule; this local checkpoint does not waive them.

### Delivery prerequisite review and focused evidence

The owner authorized merge on 2026-12-08. The guidance-splitting idea was
measured but not implemented; it is deferred to keep this delivery bounded.

The first adversarial review of the prerequisite was completed by fresh-context
`rdf_gate_adversarial` (`gpt-6.2-astra`), against `d723db9` and the prerequisite
plan diff. It found no design defect and required default-wasm evidence for
exactly 128 open context calls and rejection of the 129th. The first code
review, `rdf_gate_code_review`, found no issues in the resulting correction.
The earlier factory reviews were not repeated.

The original failing regression and the new 128/129 boundary test both trapped
before extraction. After extraction, all five nesting tests, all 140 RDF tests,
and 21 RDF conformance test blocks passed on default wasm on macOS ARM64.
The boundary fixture counts both remote and property-scoped entries. The error
code and line remain `invalid scoped context`, line 1. The depth limit, work
budget, algorithm order and public API are unchanged.

Commands: `moon test pkgs/rdf/nesting_wbtest.mbt --target wasm --deny-warn`,
`moon test pkgs/rdf --target wasm --deny-warn`, and
`moon test tests/rdf-conformance --target wasm --deny-warn`, each through
`mise exec --`. Local logs: `rdf-current-red.log`, `rdf-boundary-red.log`,
`rdf-nesting-green.log`, `rdf-suite-green.log`, and
`rdf-conformance-green.log` in `.dev/out/factory-verification/`.
`mise run web:bundle` confirmed that the bundle is unchanged, and
`mise run format` passed. Full Strict and browser checks are in progress;
tasks remain unticked until that evidence is complete.

### Original guidance adversarial review

Completed once, before implementation, by the fresh-context agent
`factory_adversarial`, using `gpt-6.2-astra`. The author used `gpt-6-astra`.
The review covered the original four planning artifacts above the base commit.
Their Git blob hashes, in proposal, design, tasks, and spec order, were:

```text
90de79efe0425477227a84a1a3c18878457c5fd4
7518478266dc447058631d5acfe6a534ac23eeb8
92fdc084a26cbc541f68d7368afecd0e0207b241
937bb94435dd8f506ca9b8cc732d1ad7d09bb033
```

Verdict: holds with conditions. The reviewer confirmed the structural validation,
the tasks already included in `check`, and the proposed behavioral closure rule.
It did not test future agent compliance or measure time or token savings.

| Finding | Closure condition | Evidence and status |
| --- | --- | --- |
| P1: Added work could escape review after the one-review limit | Distinguish a correction within reviewed scope from added work needing its first review | Closed by document inspection. `adversarial-review/SKILL.md:150` requires the first applicable review of added work and its effects, while lines 152–153 keep a correction within the completed review. The code review skill links to this rule. The delta includes both resumed-context and added-scope scenarios. |
| P2: Both graduation checklists still duplicate lint and validate | All three entry points use the shared gate and preserve mode-specific requirements | Closed by document inspection. Both graduation checklists now link to `strict-mode.md#pre-push-and-pre-pr-gate`. The Rapid checklist retains its boundary, law, and acceptance test requirements. Both retain the graduation report. The Strict gate invokes `check` without separate preliminary lint and validate commands. |

These findings concern guidance. Inspection of the corrected text closes them;
it does not demonstrate future agent compliance. No second adversarial review
was run.

### Guidance checks

Paths in this section are relative to `.agents/skills/`.

| Scenario | Evidence |
| --- | --- |
| A parser finding stays unresolved after proposal validation | `adversarial-review/SKILL.md:162` separates structural validation from behavior; lines 166–170 require evidence for the defect. |
| A fresh context does not restart the same review | `adversarial-review/SKILL.md:145` requires a persistent review record and a read before review. `code-review/SKILL.md`, Report, uses the same record. |
| A task or review limit does not close a blocker | `adversarial-review/SKILL.md:175` keeps an implementation-dependent finding unresolved and prohibits completion or landing with the blocker. |
| Changed inputs invalidate affected evidence | `adversarial-review/SKILL.md:171` names the revision, check, result, environment, and the relevant inputs. |
| The local gate keeps all constituent tasks | `test-director/references/strict-mode.md:71` invokes `mise run check`; `scripts/check.mbtx:50`, from the repository root, includes lint, validate, test, test:launch, test:rego-wasm, and build. |

`git diff --check` passed. Inspection of the diff confirms no changes to
`scripts/check.mbtx`, `lefthook.yml`, `.config/mise/config.toml`, or the CI
workflows. The pre-push hook still runs lint, validate, and test. `ci-ok` keeps
its existing dependencies. No inner-loop rule or campaign exception changes.

### Executable checks

Environment: macOS ARM64, mise-pinned MoonBit `1.0.0-rc1+3c0520448`,
OpenSpec `2.3.0`. The five guidance files at the start of the full check have
these Git blob hashes, in adversarial review, code review, Strict, Focused,
and Rapid Prototyping order:

```text
b8d2dddf7e0a270500385287538b3c02a9085e1d
00816516d4d1f3a462bb5398376ef6f12554dc3d
653ecddd69a3cdf7a4ab4e93d68c3c0d74d32a99
c5e85458f8eb28ac6139fa8299bcfb9577a36274
8911f95b0bc89f573cb5883372206f2c2dd9c6fb
```

| Command | Result |
| --- | --- |
| `mise exec -- openspec validate tighten-factory-verification --strict` | Passed for the original proposal. This is structural validation only. |
| `mise run format` | Passed; no MoonBit source changed. |
| `mise run check` | Failed with exit 1 in the wasm tests. Lint and validate passed, including 72 OpenSpec items and 4 OpenSpec acceptance tests. Full output is local at `.dev/out/factory-verification/check.log`. |
| `mise run validate:openspec` | The OpenSpec CLI passed 72 items, but 2 of 4 acceptance tests failed because the added `evidence.md` was imported as a concept without frontmatter. Moving this record into the supported `tasks.md` artifact closed the finding: the same command passed 72 items and all 4 tests. Local output: `.dev/out/factory-verification/openspec-record-fix.log`. |

The active failing test was
`pkgs/rdf/nesting_wbtest.mbt:267`, "JSON-LD context processing deeper than the
limit is refused". It reported `RangeError: Maximum call stack size exceeded`
in `JsonLdProcessor::process_context.inner` and `define_term`.

The isolated command reproduced the same failure in a fresh target directory:

```shell
mise exec -- moon test pkgs/rdf/nesting_wbtest.mbt --target wasm --deny-warn -f 'JSON-LD context processing deeper than the limit is refused' --target-dir .dev/out/factory-verification/rdf-repro
```

It exited with 255. Output is local at
`.dev/out/factory-verification/rdf-repro.log`. `git diff HEAD -- pkgs apps tests
moon.mod moon.work .config/mise/config.toml scripts .github lefthook.yml`
was empty. The failure is in unchanged executable inputs; no test, assertion,
runtime setting, or supported depth was modified to make it pass.

The full gate stopped at the first target of `test`. The remaining test targets,
launch tests, Rego SDK tests, and build did not run. This is an unresolved
Strict blocker, not a pass or a narrowed verification mode. Beads issue
`moonbase-mkj` records its reproduction and closure condition and blocks
`moonbase-psw`. Repair of the RDF behavior is outside this guidance change.

The diff does not trigger `test:browser`, `test:scripts`, or `test:site`.
Live agent evaluations, elapsed-time measurements, token measurements, and
evidence reuse infrastructure are deferred in the proposal.

### Code review

Completed once by the fresh-context agent `factory_code_review`, using
`gpt-6-astra`. Scope: the five guidance blobs recorded above and the full new
OpenSpec change against base `d5c03aa`, including this evidence record before
the final check results were appended. Result: no findings. The reviewer
confirmed the separate adversarial review was complete and that the RDF
failure still blocks the Strict gate.

Tasks remain unticked. No pull request is pushed while the gate is unresolved.

### Added proof scope: adversarial review

The owner requested proof and declaration guidance after the original reviews.
The fresh-context agent `proof_scope_adversarial`, using `gpt-6.2-astra`, reviewed
VER-4, task group 2, the two new requirements, and their interaction with finding
closure. This was the first review of that added scope. It did not repeat the
original review.

Verdict: holds with conditions. One P2 finding required explicit activation of
warning 68. In the reviewer's isolated fixture, `warnings = "-68"` let an
unimplemented declaration pass `moon check --deny-warn`. Adding
`--warn-list '+68'` rejected it. The author repeated that negative probe in
`.dev/out/factory-verification/declaration-probe` and observed the same results.
The new reference now uses the explicit flag; VER-4 and the declaration
scenario state that condition. This closes the finding without another review.

The reviewer also verified that an axiomatized false contract can report
success with zero proved goals, and an impossible precondition can make a false
postcondition prove. The reference requires checking required goals and the
intended input domain, and the delta includes a vacuous-precondition scenario.

### Compiler and proof probe results

The author ran a local fixture in
`.dev/out/factory-verification/contracts-probe`, using the executable returned
by `mise which moon`, version `1.0.0-rc1+3c0520448`. It declared
`next(value : Int32) -> Int32`. The behavioral contract required inputs from
0 through 10 and a result equal to the input plus one.

| Probe | Result |
| --- | --- |
| Declaration without implementation, `moon check --deny-warn` | Exit 1, E0068, `declaration_unimplemented`. |
| Implementation returns String instead of Int32, same check | Exit 1, E4161, signature mismatch. |
| Matching signature and body adds one, same check | Exit 0. |
| Matching body, `proof_enabled = true`, `moon prove` | Exit 0, 1 goal proved. |
| Body adds two while the postcondition still requires plus one | Compiler check passed. `moon prove` exited 1, 0 goals proved and 1 timeout. The obligation is unproved; this was not a solver counterexample. |
| Restore body to plus one, `moon prove -v` | Exit 0, 1 goal proved. |
| Suppress warning 68 and remove implementation in a second fixture | `moon check --deny-warn` passed; adding `--warn-list '+68'` failed with E0068. |
| Supply a matching implementation in that second fixture | `moon check --deny-warn --warn-list '+68'` passed. |

The generated configuration used Why3 support bundled with the pinned MoonBit
installation and Homebrew Z3 `5.5.0`. The repository does not pin that solver.
These probes establish local capability, not a portable production proof gate.
The source and additional notes remain local under `.dev/out/factory-verification/`.

Official references checked on 2026-12-08:

- [MoonBit declarations](https://docs.moonbitlang.com/en/stable/language/fundamentals.html#functions).
- [Formal verification](https://docs.moonbitlang.com/en/stable/language/verification.html).

### Added proof scope: code review

Completed once by the fresh-context agent `proof_scope_code_review`, using
`gpt-6-astra`. Scope: VER-4, task group 2, the last two requirements, the new
contracts and proofs reference, its standards and skill routing, and the move
of the evidence record into `tasks.md`. Result: no findings. The review did
not repeat the earlier reviews or validation.

`mise run validate:openspec` passed after these guidance changes: 72 items and
all 4 acceptance tests. Local output is
`.dev/out/factory-verification/openspec-proof-guidance.log`. The full Strict
gate still has the recorded RDF blocker; all task boxes remain unticked.
