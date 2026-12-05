# Design

## Context

See [proposal.md](proposal.md) for the motivation. These facts shape the approach:

- `lint` is the first job of `ci.yml`, and each other job needs it. `ci-ok` collects the results. `main` has no rule, so `ci-ok` informs and does not stop a merge.
- `tests/okf-openspec-acceptance` is the only test that reads the real `openspec/` tree. It also checks the EARS form. It builds on js and native. The other tests with `openspec/` paths use texts in the test or their own fixtures, and `site/site.json` does not include the folder.
- A path filter on the `pull_request` trigger is not a solution for `ci.yml`. A filtered workflow does not report, so `ci-ok` would stay pending as a required check. The workflow must start and then skip jobs.
- GitHub compares a path filter with the complete pull request, not with the last push. So `release.yml` runs the dry run again for each task tick.
- A new push to a pull request cancels the older run.
- GitHub cancels a job after 15 minutes when no machine takes it. A matrix job has one result for all its systems, so `ci-ok` cannot need `test-launch` on Windows and ignore it on macOS.
- The Release workflow runs the launch scenarios only on Linux, in `mise run check`.

## Goals / Non-Goals

**Goals:**

- One rule decides, with tests, in one script. The workflows only read its answer.
- Each unknown case runs everything.
- A red `ci-ok` is a fault in the change, and not a missing macOS machine.

**Non-Goals:**

- A cache of build results. This design only finds equal input.
- Evidence that goes from a pull request to `main`. A push of code to `main` always runs in full.

## Decisions

The example is a pull request that adds a feature to the CLI. It has the code, the requirements and a `tasks.md` with one open task.

```mermaid
flowchart TD
    A[lint job starts] --> B{Only requirement files<br/>since the base?}
    B -- yes --> L[scope = specs]
    B -- no, or not known --> C{Pull request, and the same code<br/>passed in this pull request?}
    C -- yes --> L
    C -- no, or not known --> F[scope = full]
    L --> M[lint, validate, requirement checks]
    F --> N[the same checks, then every job]
    N --> O[ci-ok passes]
    N --> R[macOS group passes]
    O --> P[record: this code passed]
    R --> S[record: this code passed on macOS]
    M --> Q[ci-ok passes, other jobs skipped]
```

### SCO-1. The script knows two kinds of files

`scripts/ci-scope.mbtx` parses each path once into `Requirement` or `Code`. `openspec/changes/**`, `openspec/specs/**` and `openspec/ears.yaml` are requirements. Each other path is code, also `openspec/config.yaml` and `openspec/schemas/**`, because the agents and the tools use them.

A list of the requirement files is safer than a list of the code files: a new folder is code until somebody adds it.

The script reads the changed files with `git diff --name-only --no-renames -z <base> HEAD`. Without rename detection, a file that moves from `docs/` to `openspec/specs/` counts as a deleted code file. The base is:

| Event | Base |
| --- | --- |
| `pull_request` | `HEAD^1`, because `HEAD` is the merge commit and its first parent is `main` |
| `push` | `github.event.before` |
| `merge_group` and `workflow_dispatch` | none, so the scope is full |

A `synchronize` event of a pull request also has `github.event.before`. It is the old head of the branch, and the script must not use it as the base: then a push after a failed run would look like a change of only requirements.

### SCO-2. The same code gives the same result

The first push of the example has code, so it runs in full and passes. The next push ticks the last task. The complete pull request still has code, so the base comparison says "full".

The script makes a SHA-256 of `git ls-tree -r -z HEAD` without the requirement files. This value names the content, the mode and the path of each code file in the merge commit. It includes the workflows, the tool versions and the code of `main`. When it is equal to the value of a run that passed in full, a second run tests the same bytes.

If `main` gets other code between the two pushes, the merge commit and the value are different, and the run is full.

Alternatives:

- **The difference between the last two pushes.** It does not see that the last run failed or was cancelled, and it does not see that `main` moved.
- **The result of the old commit from the GitHub API.** It needs more permissions and the same comparison of the merged code.

### SCO-3. A cache entry is the record

When every job that `ci-ok` needs passed in a full run of a pull request, `ci-ok` saves a cache entry with the name `ci-passed-<SHA-256>` and a file of a few bytes. The lint job of the next run looks for exactly this name with `lookup-only`.

The macOS group has its own record, `ci-macos-passed-<SHA-256>`. A small job after the group saves it. With one record, a task tick could cancel the macOS tests and then skip them, and no run would show a fault on macOS. With two records, the next run skips the jobs that passed and runs only the macOS group again.

GitHub keeps the caches of a pull request apart: another pull request cannot read the entry, and `main` cannot read it. So a pull request can only use a record of its own runs.

A run uses the workflows of the pull request, so a pull request can also write a false record: one push changes the workflow, and the next push removes this change. The final difference does not show it. So a pull request from a fork never uses a record. A person with write access to the repository can do this, and is trusted.

The repository now has 11.2 GB of caches, and GitHub removes the oldest entries above 10 GB. A lost entry only gives a full run.

### SCO-4. The jobs stay and read the scope

A composite action, `.github/actions/scope`, runs the script and the lookup. Its input is the name of the record, and its outputs are `scope` (`full` or `specs`) and `key`. The lint job uses it for `ci` and for `ci-macos`, and gives the outputs to the other jobs. Each job that `ci-ok` needs has this condition, and the macOS group has the same one with `macos-scope`:

```yaml
if: needs.lint.outputs.scope != 'specs'
```

An empty output is not `specs`, so a fault in the output runs the job. A failed lint job still skips the jobs, as it does now.

`ci-ok` keeps its rule: a failed or cancelled job makes it red, and a skipped job does not. It saves the record only when the scope is `full` and each result is `success`. The macOS group is not in its `needs` (SCO-8).

A stricter `ci-ok`, which also fails for a skipped job in a full run, was not chosen. It can only find a wrong condition in `ci.yml`, and a script test finds that before the merge.

An extra first job for the decision was not chosen. It adds its setup time to each run, and the lint job already has the toolchain.

### SCO-5. The requirement checks are in the lint job

Two steps run in each run:

- `openspec validate --all --strict`, which takes less than 1 second.
- `moon test tests/okf-openspec-acceptance --deny-warn --target js`, which takes a few seconds with a cold build. The full run also runs this suite on js and native in the test jobs. The second run is cheap, and one fixed list of steps is simpler than a condition.

A new mise task, `validate:openspec`, has both commands, and `mise run validate` includes it. So a person gets the same result before a push.

### SCO-6. The Release dry run uses the same action

The plan job of `release.yml` uses the action with the name `release-dry-run`. It does this only for a `pull_request` event. With the scope `specs`, `dry_run` is `false` and each later job is skipped.

A new last job, `dry-run-ok`, needs `validate`, `smoke`, `smoke-desktop`, `smoke-engine` and `site`. It saves the record in a pull request run. A push to `main`, a tag and a run by hand do not use the action, so a real release never skips a check.

`dry-run-ok` is not a required check. The dry run needs the desktop app for macOS to make its files, so it cannot leave macOS out.

### SCO-7. The Site workflow gets a path filter

`site.yml` gets `paths-ignore` with the three requirement paths for a push to `main`. Nothing waits for this workflow, so a filter is safe here. A release still starts it with `workflow_dispatch`.

### SCO-8. Two smoke test groups, and `ci-ok` needs one

`test-launch` and `check-desktop` move to the reusable workflow `smoke-tests.yml`. Its input is the list of the machines. `ci.yml` calls it two times:

| Job | Machines | `ci-ok` needs it |
| --- | --- | --- |
| `smoke-tests` | `ubuntu-latest`, `windows-latest` | yes |
| `smoke-tests-macos` | `macos-latest` | no |

GitHub gives a called workflow one result, so the job `smoke-tests` is the gate of its group. An extra job `smoke-tests-ok` would use one more machine and would repeat the rule of `ci-ok` for failed and cancelled jobs.

A macOS fault stays visible: the check is red in the pull request, and the run on `main` is red. It does not stop the merge. `ci-ok` also does not wait for a macOS machine, so a merge does not wait for one.

Alternatives:

- **`continue-on-error` for macOS in the matrix.** `ci-ok` still waits for the macOS job, up to 15 minutes for a machine, and a real fault looks green.
- **All systems in `ci-ok`, and an administrator merges without it.** Then a red `ci-ok` is normal, and people stop reading it.

### SCO-9. A release needs the tests on macOS and Windows

A pull request can be merged without a macOS result, so the release must get it. `release.yml` calls `smoke-tests.yml` with `macos-latest` and `windows-latest`, and `publish` needs it. Windows is in the list because an administrator can also merge without `ci-ok`. `validate` has the same scenarios on Linux.

The job runs for a release and for a dry run by hand. A dry run of a pull request skips it, because CI runs the same tests for the same commit.

### SCO-10. The rule for `main`

One ruleset with the name `Protect main` has one rule: the check `ci-ok` of GitHub Actions must pass.

```json
{
  "name": "Protect main",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "bypass_actors": [
    { "actor_type": "RepositoryRole", "actor_id": 5, "bypass_mode": "pull_request" }
  ],
  "rules": [
    {
      "type": "required_status_checks",
      "parameters": {
        "strict_required_status_checks_policy": false,
        "required_status_checks": [{ "context": "ci-ok", "integration_id": 15368 }]
      }
    }
  ]
}
```

- The role 5 is the administrator. With `pull_request`, an administrator can merge a pull request without `ci-ok`, for example when GitHub has no Windows machine. GitHub records it. GitHub refuses a direct push of a new commit to `main`, also from an administrator. The release already uses a pull request.
- 15368 is GitHub Actions, so another app cannot report `ci-ok`.
- The branch does not have to be up to date with `main`. That setting would need a new full run after each other merge.

The ruleset comes after the merge of this change. Before it, each missing macOS machine would stop a merge.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A test starts to read `openspec/` and a light run does not run it. | A scenario in `ci_scope.feature` cannot see this. `AGENTS.md` says to add such a test to `validate:openspec`. The full run on the next code change finds the rest. |
| The same code passed, but by luck, because a test is not stable. | This risk is there now too: a person can merge after one green run. |
| A task tick during a full run cancels it, and the new run is full. | `AGENTS.md` says to push such a change after the checks pass. |
| A change of only requirements is merged while `main` is red. | It cannot make the code better or worse, and the run of `main` still shows the fault. |
| A branch that was stacked on merged code has a light result, and then `main` reverts that code. The merge brings the code back without a new test. | The run of `main` after the merge has the code and tests it in full. `AGENTS.md` says to update such a branch after a revert. |
| A fault on macOS is merged. | The check in the pull request and the run on `main` are red, and a release stops before it publishes. |
| A release waits for a macOS machine. | It does this now too, for the desktop app. "Re-run failed jobs" continues the release. |
| A new job is not in `needs` of `ci-ok`, so a merge does not need it. | A script test fails when a job of `ci.yml` is not in `needs`. The only exceptions are the macOS group and its record. |
| The script has a fault and says `specs` too often. | Scenarios for each event and each kind of path. The pull request of this change tests the action itself, and a test pull request checks both cases. |

## Migration Plan

1. Merge this change. Its own pull request changes the workflows, so it runs in full.
2. Push a task tick to the same pull request after it passed, and check that the jobs are skipped.
3. Create the ruleset `Protect main`, and read it back.
4. Archive a change in the next pull request. Check that only the lint job and `ci-ok` run, and that GitHub allows the merge after `ci-ok`.

To go back, disable the ruleset first and then revert the commit. The records have no effect without the action.
