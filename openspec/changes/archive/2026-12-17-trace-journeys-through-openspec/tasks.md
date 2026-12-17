# Tasks

## 1. Follow a lost reply through both shared schemas

Bead: moonbase-9xk.1

- [x] 1.1 Add a failing case in `tests/openspec-ext-acceptance/` that inspects the installed proposal, design, spec and task guidance in both schemas for the path in PATH-1.
- [x] 1.2 Update both schema sources and their four templates. Keep the example optional and distinguish a journey step from a workflow Step in the dictionary.
- [x] 1.3 Run `mise run tools:bundles`, then `mise run openspec:install`. Inspect the generated changes and prove that both installed bundles pass the same case with the existing seven files.
- [x] 1.4 Demonstrate the retry path in a sample change and check that a small prose-only change validates too. Validate a pure refactor with `skip_specs: true` and no journey in both schemas.

## 2. Show what the example verifies

Bead: moonbase-9xk.2

- [x] 2.1 Cover the unbound, direct-test and earlier-revision cases from TEST-1 in the acceptance suite. Validate R1 inside a strict specification. Check that both example paths reject a duplicate even when the reply names the original.
- [x] 2.2 Document the example and both verification paths in the extension guide. Keep the offline HTML design readable without diagrams.
- [x] 2.3 Run `mise run openspec:check`, `mise run validate:tools-bundles`, `mise run validate:openspec` and the repository verification suite. Record the results and tested revision.

## Workflow follow-up

Follow AGENTS.md for review, archive, tracker closure and release approval.

## Verification

Tested the working changes on `74233d20ebd261edefc3c5d84e2c791dbe91d224`.
The installed guidance test failed before the template changes. The final
MoonSpec outline exercised the HTML and Markdown installations. The extension
and bundle acceptance suites passed 42 tests on each of wasm and native. Both bundles
retain seven managed files. Their ownership locks and generated content passed
`openspec:check` and `validate:tools-bundles`.

In disposable repositories, strict validation passed for the retry with R1,
a small prose change and a pure refactor with `skip_specs: true` in each schema.
The offline design retains its explanation when the diagram is absent.

For the guide example, a temporary Cucumber fixture ran all five steps. A
second run returned the original identity but added a duplicate. Only the
final count step failed. A separate direct property check accepted 100
unchanged results and rejected 100 wrong identities and 100 duplicates.
These checks exercise the example. Tracking GitHub issues remains proposed.

A negative control reversed the sentence about earlier results in a disposable
copy of the test input. Both schema cases failed on that step on wasm and native.
After integrating the upstream ledger terms, dictionary formatting passed.
On Linux, lint, bundle validation, 136 strict OpenSpec items and 22 OpenSpec
acceptance tests passed. The workspace passed 4,066 tests on wasm, 2,848 on
wasm-gc and 4,210 on JS. The initial native run passed 4,232 of 4,233. The
existing shared-read cancellation test at `pkgs/server/analysis_cache_wbtest.mbt`
observed two computations instead of one. With `MOON_TEST_JOBS=3` and an
isolated build directory, the entire native suite passed all 4,233 on the
same working changes. No cache code or test was changed.

The remaining `mise run check` steps passed, including both CLI launch suites,
Rego Wasm, the extension kits, tutorials and all four builds. The first
aggregate report retains the native failure. Rerunning its entire failed
step with `MOON_TEST_JOBS=3 mise run test` passed all four targets together
with the counts above, including all 4,233 native tests.
