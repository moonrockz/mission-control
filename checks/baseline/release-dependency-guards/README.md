# Release dependency guards

Checks the `if:` condition of each job that runs after `build` in
`.github/workflows/release.yml`:

1. The condition has `!cancelled()`. A condition without a status function gets
   an implicit `success()`, which also covers the jobs that `build` needs. A run
   with `reuse_run_id` skips those jobs, so GitHub would skip the verification
   of the reused files too. The gate `release-ok` can have `always()` instead.
2. The condition does not have `success()`, for the same reason.
3. A job that needs `build` directly also has `needs.build.result == 'success'`.
   `!cancelled()` alone starts the job when `build` failed or made no files. The
   result of `release-ok` is not enough, because the gate also passes when a run
   builds nothing. `release-ok` does not need this guard, because it reads the
   result of each job itself.
4. A job that needs `release-ok` directly also has
   `needs.release-ok.result == 'success'`. So each publication, also the
   publication of a promotion, stops when the gate fails.

Each guard must be a top-level part of an `&&` chain. A guard inside
parentheses, or in a condition with a top-level `||`, does not count, because
the job can run without it. A `${{ }}` around only a part of a condition makes
the whole condition a string that is always true, so no guard in it counts.

The check refuses `failure()` and `always()` in place of `!cancelled()`. No job
after `build` needs them today, except the gate.

Run from the repository root with `mise run checks` or
`mise run validate:factory`.

This check reads the conditions. It does not run GitHub's scheduler, and it does
not judge the other parts of a condition, such as the skip flags. A dry run with
`reuse_run_id` tests the whole path.

`fixtures/` holds valid and defective workflows that `check.mbtx` tests.
