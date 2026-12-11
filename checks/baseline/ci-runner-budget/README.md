# CI runner budget

Checks `.github/workflows/*.yml` against the Mission Control scarce-runner
budget:

- No `on.pull_request` trigger in `release.yml` or `release-tools.yml`.
- Every macOS or Windows job (including reusable workflow calls such as
  `binaries.yml` and `smoke-tests.yml`) in `ci.yml` has a non-Linux slice gate
  (`windows-scope`, `macos-scope`, or `binaries-scope`).
- At most one `macos-latest` runner instance can run concurrently in any
  workflow, checked via transitive `needs` DAG reachability (neither job is an
  ancestor of the other) across direct jobs, static matrices, and local
  reusable workflow calls.
- `.github/workflows/smoke-tests.yml` defines at most one job per OS.
- Fails closed on any unresolved `runs-on` or matrix runner expression.

Run from the repository root with `mise run checks` or
`mise run validate:factory`. Trial a draft with
`mise run checks -- draft ci-runner-budget`.

This check verifies static workflow structure and runner concurrency bounds. It
cannot judge whether an individual test inside `.github/actions/smoke-tests`
truly depends on OS behavior; `test-director` and `code-review` cover that.

`fixtures/` holds valid and defective workflow fixtures tested by `check.mbtx`.
