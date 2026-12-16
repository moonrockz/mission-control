# No wall-clock timing gates (`no-timing-gates`)

Flags wall-clock pass/fail latency assertions in MoonBit test files under
`tests/` and `*_wbtest.mbt` / `*_test.mbt` under `pkgs/` and `apps/`.

Shared CI runners exhibit unpredictable CPU and I/O jitter. Functional,
acceptance, and smoke tests must assert deterministic structural invariants
(non-blocking interleaving, bounded worker pools, zero disconnects, explicit
typed timeout errors), print wall-clock durations as informational telemetry
only, and keep any deadlock guard generous (`>= 30_000` ms). Dedicated
benchmark harnesses (`bench_wbtest.mbt`, `bench_test.mbt`,
`*_bench_wbtest.mbt`, `*_bench_test.mbt`) are excluded.

Run from the repository root:

```shell
mise run checks -- draft no-timing-gates
moonx checks/drafts/no-timing-gates/check.mbtx
moonx checks/drafts/no-timing-gates/check.mbtx --root <folder>
```

| Result | Exit code |
| --- | --- |
| No findings | 0 |
| One or more timing-gate findings | 1 |
| Invalid arguments | 2 |

This check is a draft. `mise run validate` does not run it. It exits with `1`
while legacy tests in the repository still contain tight wall-clock upper
bounds (`< 30_000` ms), which is expected during trial before cleanup and
promotion under the [factory check lifecycle](../../../SOFTWARE_FACTORY.md#factory-check-lifecycle).

## Patterns flagged

- `elapsed < ...`, `elapsed <= ...`, `elapsed_ms < ...`, `elapsed_ms <= ...`
  unless compared against an explicit literal `>= 30_000`.
- `max_*_ms < ...` or `max_*_ms <= ...` unless compared against an explicit
  literal `>= 30_000`.
- `@async.now() - <start> < ...` or `<= ...` unless compared against an
  explicit literal `>= 30_000`.

## Limits

- Lexical line scanner: strips `//` line comments and ignores `println(...)`
  lines, polling deadlines (`guard @async.now() < end`), and lower-bound checks
  (`>= 3000L`).
- Does not perform full type or data-flow analysis, so custom helper variables
  with unrelated names (e.g., `let dt = ...; assert_true(dt < 500L)`) are not
  flagged automatically; `code-review` and `performance-reviewer` cover those.

## Fixtures

`fixtures/` holds valid and defective MoonBit test snippets verified by the
unit tests in `check.mbtx`:

- `valid-informational-telemetry.mbt`
- `defect-elapsed-upper-bound.mbt`
- `defect-max-ms-threshold.mbt`
- `defect-tight-now-diff.mbt`
