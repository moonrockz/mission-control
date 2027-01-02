# Tests

This workspace module contains acceptance tests and domain laws. It is excluded
from publication. Test packages import the public APIs of the modules they test.

Use `tests/<area>-acceptance/` for Moonspec step definitions and Gherkin features.
Use `tests/<area>-laws/` for generated properties. Keep unit tests and implementation
regressions beside their production package.

`launch-program/` is not a test. It is the program that the process tests of
`pkgs/server` build and run as a server and as a program that starts a server. It ends
after one minute, so a broken test leaves no process. The launch scenarios use it as the
browser: it writes the address that it gets to a file.

## MDC acceptance tests

`mdc-acceptance/features/mdc.feature` covers metadata and Markdown parsing,
source positions, rejected input, export isolation, traversal order, pruning,
cursor navigation, bottom-up reduction and consumer-implemented traversal traits.
The scenario World owns its state. Expect's `expect_all` reports related assertion
failures together. Feature paths are relative to the `tests` module directory,
which is the working directory Moon uses for these tests.

Run the thirteen scenarios on JS or native:

```shell
mise exec -- moon test tests/mdc-acceptance --target js
mise exec -- moon test tests/mdc-acceptance --target native
```

## MDC laws

`mdc-laws/` runs thirteen properties with 2,400 generated cases per target:

- Parsing preserves the exact body, header presence and original source origin.
- Frontmatter reconstruction preserves metadata, even after exported YAML is mutated.
- Cmark and view exports preserve text observations and cannot mutate the document.
- Walk, visitor and fold agree with a recursive traversal model for continue, prune and stop.
- A fold that preserves its accumulator returns its initial value.
- Adding or removing frontmatter leaves Markdown traversal unchanged.
- Cursor moves round-trip, saved positions stay fixed and paths resolve from their root.
- Cursor visitor, folder and walk callbacks agree with a positioned recursive model.
- Reduce matches recursive structural reduction and calls children before parents.
- Reduced node count and height match traversal observations.
- Subtree cursor operations retain ancestors and paths; node operations establish a new root.
- Generic trait folds agree with closure adapters and the traversal model, including pruning and stopping.
- Generic trait reducers preserve child grouping, order and saved cursor context.

Generators produce nested Markdown, Unicode metadata, BOMs and LF/CRLF/CR line
endings. Shrinking reduces the choices used to generate a document and renders
them again, keeping every candidate valid. Each property declares its seed,
case count, maximum size and shrink limit. Expect's `for_all` reports the shrunk
counterexample and assertion failures. To reproduce one, rerun its named test
with the checked-in seed; keep a focused regression case for a discovered bug.

```shell
mise exec -- moon test tests/mdc-laws --target wasm
mise exec -- moon test tests/mdc-laws --target wasm-gc
mise exec -- moon test tests/mdc-laws --target js
mise exec -- moon test tests/mdc-laws --target native
```

`mise run test` includes these suites automatically. Acceptance tests declare
`supported_targets = "js+native"`; laws run on all four targets. The runner reads
package restrictions instead of skipping the entire tests module on wasm.

CI runs the native tests in two parts, each on its own machine. Use `--part` to
run the same packages:

```shell
mise run test -- native --part suites    # the test packages under tests/
mise run test -- native --part modules   # all other test packages
```

Without `--part`, the command runs both parts.

## EARS tests

`ears-acceptance/features/ears.feature` covers all six EARS patterns, malformed
sentences, formatted Markdown lists, existing MDC documents, retained frontmatter
and original source positions. Each scenario owns its state.

`ears-laws/` runs three properties with 600 generated cases per target. They
check clause preservation, canonical rendering and whitespace invariance, and
agreement between text and Markdown extraction with exact source spans.
Generators include complex clauses, Unicode, BOMs and LF/CRLF/CR line endings.
Shrinking preserves valid syntax. Seeds, case counts and size limits are explicit.

```shell
mise exec -- moon test tests/ears-acceptance tests/ears-laws --target js
mise exec -- moon test tests/ears-acceptance tests/ears-laws --target native
mise exec -- moon test tests/ears-laws --target wasm
mise exec -- moon test tests/ears-laws --target wasm-gc
```

## OKF tests

`okf-acceptance/features/` holds the Gherkin scenarios for OKF documents,
relationships, indexes and queries, validation, editing, rule packs, rule
layers, and Rego validation rules (embedded YAML `rego:` checks, standalone
`.rego` `# METADATA` policies, stricter-only layer merge, `replaces`, and
`StepBudget` containment). The suite also holds two golden checks and the
morphir reference profile:

- `golden_wbtest.mbt` compares discovery, broken links and description drift
  with the morphir CLI output recorded in `okf-fixtures/morphir/golden/`.
- `morphir_profile_wbtest.mbt` defines a morphir profile with the public
  profile API only. It reproduces `morphir kb check` and
  `morphir kb decision list` exactly, and checks the Intent register
  transitions.

`okf-laws/` runs twenty-one properties on all four targets: frontmatter keys and
scalar text survive loading, Concept IDs convert both ways, each resolved link
has one matching backlink, a key edit changes only its line and repeats as a
no-op, a generated index lists every concept, supersession checks match a
model, an OpenSpec import and export keeps every file, and a related-documents
walk contains its start, grows with depth, keeps each direction inside both
directions, and gives sorted, unique, loaded documents. A rule layer merge (for
both YAML rule packs and standalone `.rego` policies) without overridable rules
never lowers a policy root severity or turns off a policy root rule, gives the
same plan for the same layers, and does not change for an empty layer.

`okf-openspec-acceptance/` loads this repository's own `openspec/` tree with
the OpenSpec profile, checks it, and round-trips it through a native bundle.

`okf-browser/` is a page that runs the store conformance checks against the
origin private file system. `mise run test:browser` builds it and runs it in
headless Chromium, WebKit and Firefox with Playwright.

`okf-fixtures/README.md` names the source and the commit of each fixture.

```shell
mise exec -- moon test tests/okf-acceptance tests/okf-openspec-acceptance --target js
mise exec -- moon test tests/okf-laws --target wasm-gc
mise run test:browser
```

## Resource comments acceptance tests

`resource-acceptance/features/` exercises the server's workspace comments commands
on real files. It checks archived range comments, documents that reuse a path,
copies, the Git author fallback, and Git's union merge with `core.autocrlf=true`.
`mise run test` discovers this package on native and wasm. The smoke workflow
also runs the Git merge scenario and server file-store tests on Linux, Windows,
and macOS.

```shell
mise exec -- moon test tests/resource-acceptance --deny-warn --target native
```

## Runs acceptance tests

`runs-acceptance/features/runs.feature` runs the derivation of `list_runs`
(`derive_runs` on a `RealMachine`) on real Git repositories in temporary
folders, with the settings of the system and of the user turned off. It checks
the size after the last delivery commit, orphan branches, a local branch and its
remote copy, changes on the base with no branch, a change with no `tasks.md`,
the archive of a change, the reflog time of the base, settings of the
repository, a folder that is not a repository, and that the call changes no
reference or setting. These scenarios use no GitHub source. The last scenario
measures the reply time on a repository with 60 branches: it must be below 2
seconds on Linux, and the test prints the time on each system.

```shell
mise exec -- moon test tests/runs-acceptance --target native
```

## OpenSpec extension fixture

`openspec-ext-fixtures/` is a small consumer repository with an installed copy of
the `html-design` bundle. `mise run openspec:check` compares it with the bundle in
this checkout, and `mise run openspec:install` updates it. The same tasks check and update
`bundle-fixtures/moonrockz-design/`, a consumer repository with the `moonrockz-design` bundle
(see `bundle-fixtures/README.md`). `bundle-fixtures/factory/` has the factory bundle with each
agent tool; `mise run factory:bundle:check` checks it, and `mise run validate` runs that check.

## Tools bundle tests

`tools-bundle-laws/` has the laws of the install engine of managed bundles, in
`moonrockz/openspec-ext/bundle`, and a differential test that compares html-design with a copy of
the rules of tools 0.2.0. `tools-bundle-acceptance/features/` has the Gherkin scenarios of the
install, the check and the setup of the schema bundles. Moonspec steps cannot wait for a file, so
the suite records the inputs of each scenario, runs them in temporary folders, and then checks the
outcomes in a second pass.

## CLI acceptance tests

`cli-acceptance/features/` holds the Gherkin scenarios of `mission-control kb
validate`, `mission-control kb rules` (including standalone `.rego` policies,
`check`, and `test`), the configuration and the JSONL output. They run the command core of
`mission-control-cli/command` against an in-memory file system, with `/w` as the
working directory. Moonspec runs steps synchronously and the command core is
async, so the test runs the scenarios two times: the first pass records each
`When I run` command with its files and standard input, the test then runs the
recorded commands, and the second pass checks their outcomes. State stays in
each scenario's World; only the outcomes are shared between the passes.

```shell
mise exec -- moon test tests/cli-acceptance --target js
mise exec -- moon test tests/cli-acceptance --target native
```

## CLI laws

`cli-laws/` checks the JSONL record contract of `mission-control-cli/output`:

- A record version reads itself.
- Compatibility is symmetric, and two versions are compatible only on the same
  compatibility line (the same major part, and before 1.0.0 the same minor part).
- Before 1.0.0, a patch change is compatible and a minor change is not.
- Every written line is one line of text and reads back as the same line, for
  each record type, with texts that JSON must escape.
- Every written record matches the checked-in schema of its type
  (`apps/cli/schemas/`), and each schema field has `x-since`.

```shell
mise exec -- moon test tests/cli-laws tests/cli-laws/paths --target js
mise exec -- moon test tests/cli-laws tests/cli-laws/paths --target native
```

## Launch acceptance tests

`launch-acceptance/features/` holds the Gherkin scenarios of `mission-control web`,
`status`, `stop`, `serve` and `project`. They start the real command and real servers, so
`mise run test` does not run them. `mise run test:launch` builds the command and runs the
scenarios with the native and then the wasm build:

```shell
mise run test:launch
mise run test:launch -- native
```

Each scenario has its own temporary folder, which is `/` in the texts of the scenario, and
its own base folder in it (`MISSION_CONTROL_HOME`). It uses the instance `review-42`, which
has a free port, so a Mission Control of the user on the same machine does not change. A
scenario that names an instance with a fixed port must also give `--port`.

Moonspec runs steps synchronously and the scenarios are asynchronous, so the test runs them
two times, as the CLI acceptance tests do. The first pass records the steps, the test then
runs four scenarios at a time, and the second pass gives each step its result. Each scenario
stops the servers that it started and removes its folder. A scenario that fails prints its
commands, their output and the log of the server. It shows each token, secret, cookie and
view key as `SECRET`. The tags `@windows` and `@unix` are for a scenario that only those
systems can show.

## Launch browser tests

`launch-browser/launch.spec.cjs` uses the web UI of a real server in headless Chromium,
WebKit and Firefox: a link, the project list, two views, the command palette, a stop and a
new server. `mise run test:browser` builds the native command and runs it, after the OKF
store checks. The tests make no trace and no picture, because these can have a link that
gives access to a server.

### Choosing browser checks

Run `mise run verify:browser` to check the current diff against `origin/main`.
For another base, use `mise run verify:browser -- <target-ref>`. The command
includes staged, unstaged and untracked files and only reports the decision.
See [Browser checks](../SOFTWARE_FACTORY.md#browser-checks) for the merge rules.

### One browser

CI runs each browser on its own machine. Use `--engine` to run the same checks:

```shell
mise run test:browser -- --engine webkit   # or chromium, firefox
```

Add `--install` to install the browsers first. It installs all three. Without
`--engine`, the command runs all three browsers. You cannot use `--engine` with
`--defer-webkit`.

### WebKit cannot load a shared library on Linux

If local WebKit cannot start and CI will run `test-browser`, use
`mise run test:browser -- --defer-webkit`. This explicitly selects host
Chromium and Firefox for storage, UI, policy and budget checks, even when
the Docker image is configured. It uses a debug CLI. Record WebKit and the
release CLI as pending. This option is unavailable in CI.

For all three engines, use the container option below.

On Arch, Playwright can download an Ubuntu build of WebKit that needs
`libicudata.so.74`, Flite and `libxml2.so.2`. With a local Docker engine, follow
[the local mise example](../.config/mise/config.local.toml.example) once per
checkout. Then run `mise run test:browser` as usual.

All three engines run in the repository's Ubuntu image. Docker mounts the
current checkout read-only, so the tests include uncommitted edits. Each run
downloads dependencies and builds in temporary folders. Build output and test
reports disappear when the container exits. The image already has the system
libraries, so `--install` installs only the browsers inside the container.

## Launch laws

`launch-laws/` checks the project list of `mission-control-server/core` on all
four targets. Each property runs 200 sequences of at most 20 add, open and remove
operations, with the folder paths of Windows, macOS and Linux:

- Each added folder has exactly one entry. The test data gives each path the number
  of its folder, so the law does not use the comparison that it tests.
- An ID is for one project only, also after the project is removed.
- The order of the list is the order of adding.
- The text of the project file gives the same list again.

```shell
mise exec -- moon test tests/launch-laws --target wasm
mise exec -- moon test tests/launch-laws --target wasm-gc
mise exec -- moon test tests/launch-laws --target js
mise exec -- moon test tests/launch-laws --target native
```

## Runs laws

`runs-laws/` checks the rules of a run in `mission-control-server/runs` and the
reply of `list_runs` in `mission-control-contracts/app` on all four targets:

- Each run has exactly one health and one kind: the first that applies, in the
  order of the spec.
- The size after the last delivery commit is never more than the whole size.
- A move of a file of code counts as delivery.
- A folder in `openspec/changes/archive/` is never a change folder.
- A `list_runs` reply, available or unavailable, gives the same value after a
  JSON round trip.
- A `list_profiles` reply gives the same value after a JSON round trip.
- `Run::compare` is a total order and puts `Off plan` first.

```shell
mise exec -- moon test tests/runs-laws --target all
```

## Numerics laws

`numerics-laws/` runs eight QuickCheck properties on all four targets (`wasm`, `wasm-gc`, `js` and `native`) using `Decimal`'s `Arbitrary` and `Shrink` implementations through `@expect.for_all`:

- Addition and multiplication are commutative and associative, multiplication distributes over addition, `a + (-a)` is zero, and `(a + b) - b` equals `a`.
- Ordering is total and agrees with equality.
- Canonical text, plain notation and JSON round-trip to an equal decimal; plain notation has no exponent and matches canonical text when canonical text has no exponent.
- `round(places=p)` returns a multiple of `10^(-p)` within half a unit with ties away from zero, is idempotent and monotonic, and matches `round()` at `places=0`.
- `trunc(places=p)` returns a multiple of `10^(-p)` no larger in magnitude and within one unit, is idempotent, and matches `trunc()` at `places=0`.
- `div_round(b, places=p)` for non-zero `b` and `places` from `-30` through `30` satisfies `2 * |r * b - a| <= |b| * 10^(-p)`, `(a * b).div_round(b, places=p) == a.round(places=p)`, sign symmetry `(-a).div_round(b, places=p) == -a.div_round(b, places=p)`, and monotonicity in `a` for positive `b`.
- The rounded mean of a non-empty list lies between the rounded minimum and rounded maximum entries.
- Generated and shrunk decimals always stay canonical and round-trip through canonical text.

```shell
mise exec -- moon test tests/numerics-laws --target wasm
mise exec -- moon test tests/numerics-laws --target wasm-gc
mise exec -- moon test tests/numerics-laws --target js
mise exec -- moon test tests/numerics-laws --target native
```

## Rego syntax, engine and stdlib tests

`rego-acceptance/features/rego_syntax.feature` holds the Gherkin scenarios for
strict Rego v1 modules, `# METADATA` annotations, template strings, standalone
queries, strict v1 rejections, and lossless CST recovery.
`rego-acceptance/features/rego_engine.feature` covers exact decimal arithmetic,
template string `<undefined>` rendering, reordered unification, backtracking,
scoped `with` built-in mocking, rule conflict detection, and `StepBudget`
termination. `rego-acceptance/features/rego_stdlib.feature` covers Tier-2 pure
built-ins (`base64.*`, `hex.*`, `urlquery.*`, `uri.*`, `semver.*`, `units.*`,
`regex.*`, `glob.*`, `strings.render_template`, `rego.parse_module`),
deterministic `Clock` and `RandomSeed` injection (`time.*`, `rand.intn`,
`uuid.*`), and the pure `run_tests` runner. `corpus_wbtest.mbt` parses every
strict Rego v1 module and query in the vendored OPA `v1.23.0` compliance corpus
(`rego-fixtures/opa-v1/`, excluding the manifested Rego v2 preview files listed
in `rego-fixtures/README.md`), checks lossless CST round-trip
(`cst.to_source() == original`) and AST lowering, and verifies the
oracle-confirmed negative syntax fixtures under `rego-fixtures/negative/`.
`eval_corpus_wbtest.mbt` compiles and evaluates all 1,917 active Tier-1 and
Tier-2 cases across 90 suites in the vendored OPA `v1.23.0` compliance corpus
on the Plan VM, checking `want_result` and structured `want_error_code` with an
explicit manifest for out-of-core host-I/O/crypto/network suites.

`rego-laws/` runs thirteen QuickCheck properties on all four targets (`wasm`,
`wasm-gc`, `js` and `native`): lossless CST round-trip and deterministic AST
lowering for generated Rego v1 modules, contiguous and ancestor-contained UTF-16
token spans, `SyntaxCursor` navigation round-trips and saved-cursor
immutability, lossless CST round-trip for standalone and malformed queries,
exact `Decimal` arithmetic algebraic and normalization invariants, total `Value`
ordering (reflexivity, antisymmetry, transitivity), `RegoSet`/`RegoObject`
insertion-order determinism, lossless JSON round-trips, guaranteed `StepBudget`
termination, `base64`/`base64url`/`hex`/`urlquery` round-trips, `semver.compare`
total ordering and build-metadata invariance, deterministic `Clock`/`RandomSeed`
replay, and linear-time RE2 regex safety plus `glob.quote_meta` literal
round-trips.

```shell
mise exec -- moon test tests/rego-acceptance --target js
mise exec -- moon test tests/rego-acceptance --target native
mise exec -- moon test tests/rego-laws --target wasm
mise exec -- moon test tests/rego-laws --target wasm-gc
```

## Rego policy module tests

`rego-wasm-acceptance/features/prepared_policy.feature` covers entrypoints, host
builtins and step budgets of a prepared policy. `wasm_abi.feature` covers a
complete session of a host with the OPA Wasm ABI. `rego-wasm-host/` is the linear
memory and the host that these scenarios and the laws use. `rego-wasm-laws/` runs
seven properties on all four targets.

`rego-wasm-program/` and `rego-wasm-sdk/` are not MoonBit tests. `mise run
test:rego-wasm` makes real policy modules with the program and runs them in the OPA
SDKs for npm and Java. See `rego-wasm-sdk/README.md`.

```shell
mise exec -- moon test tests/rego-wasm-acceptance --target js
mise exec -- moon test tests/rego-wasm-acceptance --target native
mise exec -- moon test tests/rego-wasm-laws --target wasm
mise exec -- moon test tests/rego-wasm-laws --target wasm-gc
mise exec -- moon test tests/rego-wasm-laws --target js
mise exec -- moon test tests/rego-wasm-laws --target native
```

## Web UI domain laws

`web-laws/` runs nine QuickCheck properties on the `js` target (`supported_targets = "js"`, matching `apps/web/moon.mod`). They check `AccessibleLabel` trimming and rejection boundaries, `Icon` catalog path and ARIA specs, `Rgb` luminance/contrast symmetry and WCAG AA 4.5:1 compliance across all six scheme/appearance pairs, `Route` hash and percent-encoded colon round-trips, `NavHistory` bounds/deduplication/back-forward/pruning, `BrandConfig` browser storage round-trips, `ZoomPercent`/`DiagramZoom` bounds and monotonic stepping, `LocalLaunchUrl` loopback validation, and `ReconnectDraft` 8-digit OTP typing, paste, and backspace invariants.

```shell
mise exec -- moon test tests/web-laws --target js
```

## Intent synchronization acceptance and law tests

`intent-laws/` checks `pkgs/intent` domain and sync invariants across all four targets (`wasm`, `wasm-gc`, `js`, `native`): CRLF/LF `SemanticFingerprint` invariance vs raw `ExactByteDigest` sensitivity, `x-intent-sync` frontmatter stripping idempotence and round-trip preservation of YAML comments and unknown `x-*` keys, `DraftDigest` sensitivity to altered planned outputs, deterministic `DriftState` classification, `Draft` materialization refusal, `BothChanged` conflict emission, and Superpowers non-fenced checkbox counting.

`intent-sync-acceptance/features/intent_sync.feature` runs end-to-end OpenSpec and Superpowers adopt, materialize (`Ready` vs `Draft`), OKF `x-intent-sync` round-trip validation, `openspec validate --strict` verification, drift detection, digest-bound human-approved reconcile, and cross-workspace peer unavailability against a real server instance on `native`.

```shell
mise exec -- moon test tests/intent-laws --target all
mise exec -- moon test tests/intent-sync-acceptance --target native
```

## GitHub issue intake

The [reminder walkthrough](../docs/guides/track-github-issues.md) uses the same
commands as the native issue intake suites. They start an isolated server with
a recorded issue source. No GitHub login or network connection is required.

- `work-intake-acceptance/` binds the R1 scenario with MoonSpec across a
  restart, then exercises reviewed promotion and a revision-bound publication.
- `work-intake-laws/` generates retries and checks both the returned ID and
  the count. A negative control keeps the ID but adds an extra record.
- `pkgs/server/intake_wbtest.mbt` covers partial promotions and access checks.
  `pkgs/server/intake_evidence_wbtest.mbt` replays a recorded factory stream.

```shell
mise exec -- moon test tests/work-intake-acceptance tests/work-intake-laws --target native
```

## Planned cross-language comparisons

For the [Scala port](../README.md#planned-scala-port), keep product rules,
portable fixtures and required case IDs with the contract here. Follow the
[Moonbase conformance guidance](https://github.com/moonrockz/moonbase/blob/main/kb/standards/conformance-cases.md).
Compare public results from independent MoonSpec and Cucumber-Scala bindings.
Record the kit revision and digest, implementation commits, targets, executed
IDs and per-case outcomes. A future factory audit should flag stale reports,
missing or duplicated IDs and skipped, undefined or failed required cases.
Report optional exclusions separately.

Start with a consumer checkout. Compare `mission-control-tools port status`
on the same repository and then in a disposable copy missing a required
specification. Check counts on success and the path, diagnostic and exit
status on failure before changing the consumer's task.

For retries, deadlines and cancellation, share the trigger, elapsed time and
observable outcome. Prefer Kyo virtual time in the Scala binding. Control
clock reads and timers together and use signals to coordinate workers.
If MoonBit cannot reproduce a timing boundary reliably, keep the required
case and run the Scala test now. Record the MoonBit gap by ID and target.
Leave parity open until both implementations demonstrate the result.
