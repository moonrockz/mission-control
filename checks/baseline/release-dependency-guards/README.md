# Release dependency guards

Checks the `if:` condition of each job that runs after `build` in
`.github/workflows/release.yml`:

1. The condition has `!cancelled()`. A condition without a status function gets
   an implicit `success()`, which also covers the jobs that `build` needs. A run
   with `reuse_run_id` skips those jobs, so GitHub would skip the verification
   of the reused files too. The gate `release-ok` can have `always()` instead.
2. A job that needs `build` directly also has `needs.build.result == 'success'`
   or `needs.release-ok.result == 'success'`. `!cancelled()` alone starts the job
   when `build` failed or made no files. `release-ok` does not need this guard,
   because it reads the result of each job itself.

Each guard must be a top-level part of an `&&` chain. A guard inside
parentheses, or in a condition with a top-level `||`, does not count, because
the job can run without it.

Run from the repository root with `mise run checks` or
`mise run validate:factory`.

This check reads the conditions. It does not run GitHub's scheduler, and it does
not judge the other parts of a condition, such as the skip flags. A dry run with
`reuse_run_id` tests the whole path.

`fixtures/` holds valid and defective workflows that `check.mbtx` tests.
