# Delivery convergence

Measures whether the work of a branch moves toward delivery or stays in
requirements and rework. The `delivery-manager` agent reads its report at each
delivery checkpoint. See `.agents/skills/delivery-manager/SKILL.md`.

The check is a thin caller of `mission-control-tools factory converge`. It
runs the command from source with its own arguments and exits with the exit
code of the command. The implementation is in `apps/tools/converge` (the pure
core) and `apps/tools/converge/git` (the Git reader). The tools README
(`apps/tools/README.md`) documents the command: its options, the text form,
the JSON form and the exit codes.

## Inputs

The command reads Git and nothing else. It reads each commit that is not a
merge commit, from the merge base of `HEAD` and the base reference to `HEAD`,
and the `tasks.md` file at `HEAD` of each OpenSpec change that those commits
change.

- A requirement file is a file under `openspec/changes/`. Each other file is a
  delivery file: code, tests, guidance, scripts, configuration and the main
  specs in `openspec/specs/`.
- A delivery commit adds or removes a line of a delivery file, or changes a
  binary delivery file. A moved file is a removal and an addition, so a move is
  delivery.
- Line counts are the lines that the commits add. Removed lines are not counted.

## Report and budgets

The report gives the commits, the requirement lines, the delivery lines, the
commits after the last delivery commit, the requirement lines after the last
delivery commit, and the ticked and open tasks of each changed change.

The command exits with code 1 and names each budget that the work after the
last delivery commit exceeds. The budgets are **estimates**, not measurements:
2,000 requirement lines and 5 commits. They come from one run, the extensions
campaign of 2026-12-09. Its branch added 3,976 requirement lines in 6 commits
and had no delivery commit, and its first commit alone added 2,894 lines. A
trial records each failure and the verdict of the delivery manager in the
issue of its campaign, and a later change sets the budgets from those records.

## Run

From the repository root, after `git fetch`:

```shell
mise run checks -- draft delivery-convergence
mise exec -- moonx checks/drafts/delivery-convergence/check.mbtx [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]
mise run factory -- converge [--base <ref>] [--max-lines <n>] [--max-commits <n>] [--json]
```

The second and the third line run the same command. `--base` is `origin/main`
by default. An old base reference counts the commits of `main` that the branch
merged after it, so fetch first.

The runner runs the check without arguments, so it measures the current branch
against `origin/main` with the default budgets. On `main` itself the report is
empty and the check passes.

## Fixtures and tests

The check has two tests: the arguments go to the command unchanged, and the
check exits with the exit code of the command. `fixtures/` is empty; the runner
needs the folder.

The scenarios of the requirements in
`openspec/specs/tooling/delivery-convergence/spec.md` are in
`tests/factory-converge-acceptance/features/convergence.feature`. The Git tests
of the reader are in `tests/factory-converge-acceptance/git_wbtest.mbt`.

## Limits

- It sees only committed work. A plan in `.dev/` is not counted.
- It does not read the situation ledger or GitHub, so it cannot see a pull
  request that waits for a merge.
- It counts lines, not value. A large requirement change can be correct; the
  delivery manager decides, and the check only supplies the facts.
