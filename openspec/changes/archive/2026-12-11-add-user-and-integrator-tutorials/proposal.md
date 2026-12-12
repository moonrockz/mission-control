# Proposal

## Why

The docs site has reference guides (`docs/guides/`), but no page that takes a new reader from an empty folder to a working result. A new user must find the parts of `kb validate` in a guide of 400 lines. A new integrator must put an extension together from five sections of `docs/guides/extensions.md`: the kit, the build, the declaration, the permit and the rule. No page tells a reader which pages are for a user and which are for an integrator.

The examples in the guides also go stale without a signal. No check runs the commands of a page. When a command or its output changes, the page stays wrong until a reader finds the fault.

The owner decided on 2026-12-10, in issue #106 (wave C of the extensions campaign), to add a group of tutorials, to run the commands of each tutorial in CI, and to add a factory rule: a change that alters what a user or an integrator sees updates a guide or a tutorial in the same pull request. A later decision of the same day made the user-documentation item of the code review checklist from #139 the one rule, extended for the changes that an integrator sees and for the timing of the campaign flow (design, FAC-1).

Example: the tutorial "Validate your first knowledge bundle" has the command `mission-control kb validate docs` and the output that it prints. When a change alters that output, `mise run test:tutorials` fails and names the line of the tutorial.

## What Changes

- A new sidebar group `Tutorials` (`docs/tutorials/`), separate from the reference group `Guides`. A tutorial starts in an empty folder and ends with a working result.
- An entry page, "Where to start", that tells a user of the command and of the web UI, and an integrator (an author of an extension, a consumer of the JSONL output, a user of the MoonBit libraries), which pages to read, in order.
- Four tutorials for this release:
  - "Validate your first knowledge bundle" (user): `kb validate` on a small bundle, the text of a finding, a fix, and the JSONL form.
  - "Write a classifier extension in TypeScript" (integrator): the kit `kits/typescript`, the build, the declaration, the permit `extensions.project`, a rule that uses the facts, and `kb validate`.
  - "Write a check extension in Scala" (integrator): the kit `kits/scala`, the build, a rule with the key `extension`, and `kb validate`.
  - "Test a rule pack with an extension" (integrator): `kb rules test` with test cases that run the classifier of the TypeScript tutorial. This tutorial continues the TypeScript tutorial in the same folder.
- A small markup in the fenced blocks of a tutorial: a `shell` block is a command that the tutorial suite runs, unless it has the word `norun`. A block can give the file that it writes (`file=<path>`), the expected standard output or standard error (`stdout`, `stderr`), and the exit code (`exit=<n>`). `WRITING_FOR_THE_SITE.md` describes it.
- Each tutorial runs on Linux, macOS and Windows. A command of a `shell` block has the same words in a POSIX shell and in PowerShell, with `/` in its paths. A command with a variable for one command, such as the permit `MISSION_CONTROL__EXTENSIONS__PROJECT=allow`, has a PowerShell form in a `powershell norun` block after it, and the suite checks that the two forms agree.
- A tutorial suite, `tests/tutorials-acceptance`, and a task, `mise run test:tutorials`. The suite builds the native `mission-control` command and runs each tutorial in a new empty folder, with no setting of the machine. A difference from the expected output fails the suite with the file and the line of the block.
- CI runs `mise run test:tutorials` in the smoke tests job `test-extension-kits` on Linux, macOS and Windows. That job already has the tools of the TypeScript and Scala kits.
- An extension of the user-documentation item of the checklist of `.agents/skills/code-review/SKILL.md`, which `add-user-docs-authoring` (#139) added, and requirements of `tooling/software-factory` that name that item as the one rule: a change to the public API of a package, the extension contract or a guest kit needs an update as a change of UI or of a command does; a guide, a tutorial or a package guide (the `README.md` or `README.mbt.md` of a module or a package) is a user-documentation update; in the campaign flow the update can land in the integration pull request of the wave; and the explicit note of the item can name the page and the section that already describe the new behavior, and a note without them does not close the finding.

Out of scope:

- A tutorial for the web UI. The suite runs only shell commands. The entry page sends a web UI user to `docs/guides/web-ui.md`.
- A tutorial for a pipeline with `jq`. The suite runs no pipe. The entry page sends a reader to the section "Use the output in a pipeline" of `docs/guides/validate-knowledge.md`.
- A tutorial for the MoonBit libraries. The entry page sends a reader to the package guides.
- A run of the commands in the guides of `docs/guides/`. Only the tutorials run.
- A change of a command, of an output or of the extension contract.
- The tutorial manifest of Telescope 0.7.0, which makes lessons that run in the browser. The site pins Telescope 0.6.0, and a tutorial of Mission Control runs a native command.

## Capabilities

### New Capabilities

- `docs-tutorials`: the tutorial group of the docs site, its entry page, the tutorials of the release, the markup of a tutorial block, and the tutorial suite that runs each tutorial in CI.

### Modified Capabilities

- `tooling/software-factory`: four new requirements, "One rule for the documentation of a change", "Change that an integrator sees", "Documentation of a change in the campaign flow" and "Page that already describes a change", which name the user-documentation item of the code review checklist and the `user-docs` skill as the one rule for the documentation of a change.

## Tracking

GitHub issue #106, landing wave C of the extensions campaign, on the integration branch `campaign/extensions-wave-c`. The campaign has no Beads issue.

This change needs two other changes of wave C:

- `run-kb-on-windows` (branch `wave-c/kb-windows`) removes the refusal of the `kb` commands on Windows (`apps/cli/command/execute.mbt:19-31`) and makes a bundle below a folder whose name starts with `.` visible to `kb`. The tasks that run a tutorial with a `kb` command on Windows, and the CI step on Windows, start after that change merges into the integration branch.
- `run-extensions-in-rule-tests` (branch `wave-c/rule-tests-extensions`) runs the extensions of a test case of a rule pack. The task of the tutorial "Test a rule pack with an extension" starts after that change merges into the integration branch.

## Impact

No published module changes. The change adds pages, tests, a script and CI steps.

- Pages: `docs/tutorials/` (five pages), `site/site.json` (`nav`), `docs/WRITING_FOR_THE_SITE.md` (the section "Tutorials"), `docs/guides/getting-started.md` (a link to the entry page).
- Tests: a new support package `tests/tutorials-support` (the parser of the markup and the comparison of the output, on the four targets), laws in `tests/tutorials-laws`, and the native suite `tests/tutorials-acceptance` with its fixture tutorials. The new packages are in the unpublished `tests` module, so `moon.work` does not change.
- Scripts and tasks: `scripts/test-tutorials.mbtx`, the task `test:tutorials` and the description of the task `check` in `.config/mise/config.toml`, `scripts/check.mbtx` (runs the new task, and its doc comment), `scripts/test.mbtx` (`other_tasks` gets `tests/tutorials-acceptance`, so `mise run test` does not run it), and `scripts/versions.mbtx` (the release tag in the two kit tutorials).
- CI: one step and a longer timeout in the job `test-extension-kits` of `.github/workflows/smoke-tests.yml`. `ci.yml` and the `needs` of `ci-ok` do not change, because `ci-ok` already needs `smoke-tests`.
- Factory: `SOFTWARE_FACTORY.md`, `.agents/skills/code-review/SKILL.md`, `AGENTS.md` (the pre-push checks and the table "Read on demand").
- The lists of what `mise run check` runs: `README.md`, `docs/guides/getting-started.md`, `.agents/skills/test-director/SKILL.md`, `.agents/skills/test-director/references/strict-mode.md` and `.agents/skills/test-director/references/test-catalog-and-commands.md` (which also list the suites that `mise run test` does not run).
