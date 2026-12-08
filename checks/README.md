# Factory checks

Executable checks and their fixtures live here. Mise entrypoints stay under
`scripts/`. The [factory lifecycle](../SOFTWARE_FACTORY.md#factory-check-lifecycle)
defines draft trials, baseline promotion, replacement, and rollback.

```text
checks/
  drafts/<id>/       candidate check and its fixtures
  baseline/<id>/     check selected by validation
  fixtures/          fixtures for the runner itself
scripts/checks.mbtx  mise entrypoint
```

Each check directory has `check.mbtx`, `README.md`, and `fixtures/`. Use a
lowercase, hyphen-separated ID that starts with a letter. Keep `.gitkeep` in
both stages so empty directories survive a checkout.

From the repository root:

```shell
mise run checks                         # baseline only
mise run checks -- draft my-check       # trial an existing draft directory
mise run validate:factory               # baseline gate, included in validate
```

For each selected check, the runner checks the required files and shared
`ExitCode` block, checks formatting, runs tests with warnings denied on wasm,
then runs the check. A failed prerequisite stops that check; other selected
checks still run. Any failure gives exit code 1. Invalid arguments give 2.

The default run does not load draft bodies. A same-ID draft can propose a
replacement while the baseline continues to run. A directory in `baseline/`
on a working branch is a proposed baseline change; acceptance requires landing
through the normal gates. This directory is not an evidence cache.

Format changed standalone files explicitly with `mise exec -- moon fmt <file>`.
Package-wide formatting does not include them. Run `mise run test:scripts` for
the runner's fixture tests. The runner tests each selected check itself.
