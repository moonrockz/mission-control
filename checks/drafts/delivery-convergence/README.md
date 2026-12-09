# Delivery convergence

Measures whether the work of a branch moves toward delivery or stays in
requirements and rework. The `delivery-manager` agent reads its report at each
delivery checkpoint. See `.agents/skills/delivery-manager/SKILL.md`.

## Inputs

The check reads Git and nothing else. It reads each commit that is not a merge
commit, from the merge base of `HEAD` and the base reference to `HEAD`, and the
`tasks.md` file at `HEAD` of each OpenSpec change that those commits change.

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

The check exits with code 1 and names each budget that the work after the last
delivery commit exceeds. The budgets are **estimates**, not measurements: 2,000
requirement lines and 5 commits. They come from one run, the extensions campaign
of 2026-12-09. Its branch added 3,976 requirement lines in 6 commits and had no
delivery commit, and its first commit alone added 2,894 lines. A trial records each failure and the verdict of the
delivery manager in the issue of its campaign, and a later change sets the
budgets from those records.

## Run

From the repository root, after `git fetch`:

```shell
mise run checks -- draft delivery-convergence
mise exec -- moonx checks/drafts/delivery-convergence/check.mbtx [--base <ref>] [--max-lines <n>] [--max-commits <n>]
```

`--base` is `origin/main` by default. An old base reference counts the commits
of `main` that the branch merged after it, so fetch first. A budget is a whole
number above zero. An unknown argument or an incorrect budget gives the usage
and exit code 2. A base that Git cannot read, or a branch without a merge base,
gives the error of Git and exit code 1.

The runner runs the check without arguments, so it measures the current branch
against `origin/main` with the default budgets. On `main` itself the report is
empty and the check passes.

## Fixtures and tests

`fixtures/convergence.feature` has the scenarios of the requirements in
`openspec/changes/add-delivery-manager/specs/tooling/delivery-convergence/spec.md`
on fixed `git log` output. The Git tests make a repository in a temporary
folder with the settings of the machine turned off, and test a merge from the
base, a moved file, a binary file, a branch at its base and the errors of Git.

The check has a copy of the folder-tree removal of `scripts/ci-scope.mbtx`.
`scripts/test-scripts.mbtx` compares it with the other copies, and lists it by
its path, so a promotion to the baseline changes that path in the test.

## Limits

- It sees only committed work. A plan in `.dev/` is not counted.
- It does not read the situation ledger or GitHub, so it cannot see a pull
  request that waits for a merge.
- It counts lines, not value. A large requirement change can be correct; the
  delivery manager decides, and the check only supplies the facts.
