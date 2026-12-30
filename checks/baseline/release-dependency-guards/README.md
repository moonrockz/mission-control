# Release dependency guards

Compares the `if:` condition of each job of `.github/workflows/release.yml` with
the form for its place in the workflow. The table `places` in `check.mbtx` has
the jobs that each job waits for. `RUN` is short for
`fromJSON(needs.plan.outputs.run)`, the entries of the release plan.

1. A job that needs only `plan` has `RUN.<job> == 'run'`.
2. A job after a different job starts with `!cancelled()`. A condition without a
   status function gets an implicit `success()`, which covers the whole chain
   before the job. A run with `reuse_run_id` skips the builders, so GitHub would
   skip the verification of the reused files too.
3. Then it has `needs.<job>.result == 'success'` for each job that must pass, and
   `RUN.<job> == 'run'` for itself.
4. A job before it that the plan can leave out must have the result `success`, or
   the result `skipped` and the entry `skip`. So a job that was skipped without
   the plan stops the run.
5. `release-ok` has `always()`, because it must report each failure.

The check also fails for:

- a job without a line in the table, or with different `needs`;
- an output of `plan` that a job reads and `plan` does not declare;
- an entry that a job reads and the plan does not have;
- an output of `plan` that a job reads with `[...]`;
- a `release-ok` that can pass without `mise run release:gate`: the step is
  missing, has `if`, `continue-on-error` or `shell`, or the job has
  `continue-on-error`.

GitHub gives an empty value for an unknown output or entry, and not an error.

The comparison is exact. A guard inside other parentheses, a top-level `||`, or
`${{ }}` around only a part of the condition is a different form. To change a
form, change the table or `JobPlace::condition` and its fixture.

Run from the repository root with `mise run checks` or
`mise run validate:factory`.

This check reads the conditions. `scripts/release.mbtx` has a model of GitHub's
scheduler that tests what they do, and a dry run tests them on GitHub.

`fixtures/` holds a valid workflow and defective ones that `check.mbtx` tests.
