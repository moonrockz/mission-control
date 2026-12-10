# Design

## Context

See [proposal.md](proposal.md) for the motivation. This section gives the current state that the design builds on. The author read each fact on 2026-12-10, at commit `da60cadf` of the branch `campaign/extensions-wave-c`.

The docs site:

- `site/site.json` has four groups in `nav`: `Guides`, `Design`, `Packages` and `Contribute`. The build fails when a top-level page or folder below `docs/` is not in `nav` (`docs/WRITING_FOR_THE_SITE.md`, section "The sidebar"). A page has the front matter keys `title`, `summary`, `order` and `status`, and the build fails on an unknown key.
- The site renders a fence with `<pre><code class="language-<first word>">`. Telescope reads the other words of the info string only for the word `notest` of a `moonbit` fence (`content/blocks.mbt:166-216` of `moonrockz/telescope@0.7.0`, the version in the local registry cache; the site pins 0.6.0). CommonMark and GitHub also take only the first word as the language. So more words after the language do not change a page.
- A raw HTML comment in a page stays in the HTML and does not show (the test "raw html is kept and code keeps its language" of `markdown/document_test.mbt` in Telescope 0.7.0). The author did not read 0.6.0 for this. Task 5.6 verifies it.

The command:

- The `kb` commands refuse Windows: `mission-control: 'kb validate' does not support Windows yet`, with exit code 1 (`apps/cli/command/execute.mbt:19-31`). The launch scenarios with a `kb` command have the tag `@unix` for this reason (`tests/launch-acceptance/features/extensions.feature:31`).
- `kb validate` writes a finding as `<file>:<line>: <severity> <rule>: <message>`, with the path relative to the working folder, and the summary `<n> errors, <n> warnings, <n> info in <n> documents: the check passes` (`apps/cli/command/validate.mbt:758-788`, `:1343-1346`). It exits with 1 for an error, or for a warning with `--strict`.
- `kb rules test` prints `pass <pack> <fixture>` or `fail <pack> <fixture>` and the lines `  missing:` and `  unexpected:` (`tests/cli-acceptance/features/rules.feature:173-175`, `:293-296`). The change `run-extensions-in-rule-tests` adds the line `  error:` for a fault of an extension (its RUN-6).
- The permit `extensions.project` is for the machine, not for one project. The command reads it from the user file, the system file and the environment (`docs/guides/extensions.md`, section "The permit for the extensions of a project").
- The user folder is `~/.config/mission-control` on Linux, `~/Library/Application Support/mission-control` on macOS and `%APPDATA%\mission-control` on Windows. `XDG_CONFIG_HOME` and `MISSION_CONTROL_HOME` give another place. The command looks for a project file from the working folder upward (`apps/cli/settings/README.mbt.md:8-26`).

The tests and CI that the design reuses:

- `tests/launch-acceptance` runs the real command, native or wasm, from `MISSION_CONTROL_TEST_CLI`. Each scenario has a new temporary folder, a `MISSION_CONTROL_HOME` in it, and its own environment. A command line is words, with double quotes for a word with spaces. Each process starts with `no_console_window=true` (`tests/launch-acceptance/place_wbtest.mbt:110-173`, `:269-285`, `:454-484`). `scripts/test-launch.mbtx` builds the command for release and copies it to `_build/launch-acceptance`.
- The tasks `extension:kits` and `test:extension-kits` have their own tools: `extism-js` 1.7.0, `scala-cli` 1.19.0, `typescript` 5.9.3, Binaryen 126 and a JDK 25 (`.config/mise/config.toml:406-418`). `bun` 1.4.5 is a tool of the project. `scripts/extension-kits.mbtx` gives `extism-js` the ending `.exe` on Windows.
- The smoke tests job `test-extension-kits` runs `mise run test:extension-kits` on each system of the smoke tests, with a cache of Coursier, and a timeout of 20 minutes (`.github/workflows/smoke-tests.yml:124-190`). CI calls the smoke tests for Linux and Windows in `smoke-tests`, and for macOS in `smoke-tests-macos`. `ci-ok` needs `smoke-tests` (`.github/workflows/ci.yml:336-354`). The Release workflow runs the smoke tests for macOS and Windows before it publishes.
- `scripts/versions.mbtx` sets and checks the version in each file of `version_files`: the text after a fixed head, up to the next `"` (`scripts/versions.mbtx:67-72`, `:194-213`).
- No release has the kits: `git tag --contains 27ad9bf8` (the commit of #135, which added `kits/`) gives no tag. The last release is v0.13.0.

## Goals / Non-Goals

**Goals:**

- A new reader gets from an empty folder to a working result in each tutorial.
- A change that makes a tutorial wrong fails CI, with the file and the line of the block.
- A tutorial stays a plain Markdown page. The markup does not change how the site or GitHub shows it.
- The suite runs the same commands on each system, without a shell.

**Non-Goals:**

- No run of the commands of `docs/guides/`. A later change can apply the same markup to a guide.
- No tutorial that needs a browser, a pipe or a network download in the suite.
- No change of the command for the tutorials. A tutorial shows what the product does today.
- No factory check that finds a visible change without a page. The code review finds it (FAC-1).

## Decisions

The worked example is the start of the tutorial "Validate your first knowledge bundle" (`docs/tutorials/validate-your-first-bundle.md`). The lines of output are the form of the output. The tutorial copies the real output when it is written (task 5.2).

````markdown
## Make a bundle

Make a folder for the tutorial, and go into it:

```shell
mkdir notes
cd notes
```

Make the root document of the bundle:

```markdown file=docs/index.md
---
okf_version: "0.3"
title: Design
description: Decisions of the team
---
* [Use YAML](/decisions/0001.md) - Use YAML
```

Make one decision, with a link to a document that does not exist:

```markdown file=docs/decisions/0001.md
---
type: Decision
title: Use YAML
description: Use YAML for the configuration
---
See [the intent](/intents/0009.md).
```

## Check the bundle

```shell
mission-control kb validate docs
```

The command prints one finding and the summary:

```text stdout
docs/decisions/0001.md:6: warning link-broken: the link to `/intents/0009.md` does not resolve
0 errors, 1 warnings, 0 info in 2 documents: the check passes
```

A warning does not fail the check. With `--strict`, it does:

```shell exit=1
mission-control kb validate docs --strict
```
````

### TUT-1. A tutorial group first in the sidebar, with an entry page

`site/site.json` gets the group `{ "group": "Tutorials", "items": ["tutorials/"] }` as the first group of `nav`. Each tutorial has an `order`, and the entry page "Where to start" (`docs/tutorials/start-here.md`) has `order: 1`, so it is the first page of the group.

The entry page has one table for each kind of reader:

| Reader | Pages, in order |
| --- | --- |
| User of the command | Getting started, Validate your first knowledge bundle, Validate knowledge bundles |
| User of the web UI | Getting started, Web UI and projects, Desktop window |
| Author of an extension | Validate your first knowledge bundle, Write a classifier extension in TypeScript or Write a check extension in Scala, Test a rule pack with an extension, Extensions |
| Consumer of the JSONL output | Validate your first knowledge bundle, the section "Use the output in a pipeline", the record schemas |
| User of the MoonBit libraries | Getting started (section "Add libraries to a MoonBit project"), the package guides |

`docs/guides/getting-started.md` gets a link to the entry page at its start.

The tutorials come first because a new reader starts there. A reader who knows the product goes to the guides, which stay in their group.

Alternatives:

- Put the tutorials in the group `Guides`. Rejected: the owner asked for a separate group, and a tutorial has a different form from a reference guide.
- Put the entry page at the top level of `docs/`, as `WRITING_FOR_THE_SITE.md` is. Rejected: a top-level page needs its own group in `nav`, and the entry page is the start of the tutorials.

### TUT-2. The tutorials of the release

The author verified each planned tutorial against the commands, the kits and the guides:

| Tutorial | File | Reader | Verified against | Adjustment |
| --- | --- | --- | --- | --- |
| Validate your first knowledge bundle | `validate-your-first-bundle.md` | user | `kb validate`, its text and JSONL forms, `--strict` | Linux and macOS only |
| Write a classifier extension in TypeScript | `classifier-in-typescript.md` | integrator | `kits/typescript`, the build of `docs/guides/extensions.md`, the launch scenario "Release notes with the classifier of the example in the native form" | Linux and macOS only; the kit comes from a release tag (MARK-4) |
| Write a check extension in Scala | `check-in-scala.md` | integrator | `kits/scala`, the build with `scala-cli`, the launch scenario "Release note with the check of the example in the native form" | Linux and macOS only; the kit comes from a release tag (MARK-4) |
| Test a rule pack with an extension | `test-a-rule-pack-with-an-extension.md` | integrator | the change `run-extensions-in-rule-tests` (RUN-2, RUN-5, RUN-6) | continues the TypeScript tutorial (MARK-5); written after that change merges |

Each tutorial uses the release notes of the guide as its example: a document of the type `Release Note` with a section `Fixes`, a fix that names a ticket such as `PAY-1042`, and a fix that names none. The reader thus sees the same example in the tutorials and in `docs/guides/extensions.md`.

The TypeScript tutorial writes a classifier that gives the fact `type: Fix` to each paragraph of a section `Fixes` that starts with a ticket. The rule `note-needs-fix` of its pack (`parts: { of: { type: Fix }, min: 1 }`) then reports a release note with no such fix. The Scala tutorial writes a check that reports a fix with no ticket, as the module `team_checks` of the guide does.

The kit tutorials give the permit in the environment of one command:

```shell
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate docs
```

The permit is for the machine. A tutorial that tells a reader to write `project = "allow"` into the user file gives each project that the reader opens later the right to load its modules. The variable gives the permit for one command only. Each kit tutorial first runs `kb validate` without the permit, shows the finding `extension-unavailable` and its reason, and then gives the permit. The reader thus learns why the permit exists.

The test tutorial runs `kb rules test` without the permit first, and shows the line `error:` of RUN-6 of `run-extensions-in-rule-tests`.

Changes to the list of the owner:

- No tutorial runs on Windows, because the `kb` commands refuse Windows. Each tutorial states this in its first section (requirement "Form of a tutorial"). SUITE-3 keeps this fact checked.
- "Test a rule pack with an extension" continues the TypeScript tutorial and does not start in an empty folder: a test case of an extension needs a module, and a second build of the same module adds no knowledge. It continues the TypeScript tutorial and not the Scala tutorial, because the TypeScript build is faster (a guess: about 30 seconds against about 2 minutes).
- The entry page links to pages for the web UI, for a pipeline and for the libraries, but no tutorial exists for them (see the proposal, out of scope).

### MARK-1. Markup in the info string of a fence

A tutorial marks each block with words after the language:

| Words | Kind of block | What the suite does |
| --- | --- | --- |
| `shell` | run block | runs each line as one command (MARK-2) |
| `shell norun` | shown only | nothing |
| `shell norun stand-in=<name>:<folder>` | shown only | the stand-in action (MARK-4) |
| `shell exit=<n>` | run block | the last command must exit with `<n>` (MARK-3) |
| `<language> file=<path>` | file block | writes the text to the path |
| `<language> stdout` | expected output | compares the standard output (MARK-3) |
| `<language> stderr` | expected output | compares the standard error (MARK-3) |
| `<language>` with no word | shown only | nothing |

A block with `file=` is a file block also when its language is `shell`. The languages `bash`, `sh`, `console` and `powershell` need `norun`, so that a writer cannot put a command in a block that the suite skips without a sign. Any other word after the language is a markup error.

The parser makes typed values, not strings with flags:

```moonbit notest
pub enum Block {
  Run(RunBlock)            // commands, the expected exit code, the line of the fence
  Expected(Stream, Array[ExpectedLine])
  File(TutorialPath, String)
  Shown(StandIn?)          // norun, with an optional stand-in
}

pub enum ExpectedLine {
  Text(Array[Piece])       // literal text, with `...` as Any between the pieces
  AnyLines                 // a line that is only `...`
}
```

Alternatives:

- HTML comments around a block, as the tutorials of Telescope 0.7.0 do (`<!-- tutorial:start cli -->`). Rejected: two more lines for each block, and a writer can forget to close one. The info string is on the line of the fence.
- A prompt in a `console` block (`$ mission-control ...` and the output below it), as doctest does. Rejected: the reader copies the `$` with the command, and a block of commands and output together is harder to copy.
- A separate Gherkin feature for each tutorial. Rejected: the commands are then in two places, and the page can go stale while the feature passes.

### MARK-2. A command line without a shell

The suite does not start a shell. It reads each line of a run block as words, as `words` in `tests/launch-acceptance/place_wbtest.mbt:269-285` does: a space separates two words, and a word in double quotes can have spaces. Words of the form `NAME=value` before the program set variables for that command only. The suite runs `cd <folder>` and `mkdir <folder>` itself. A line with `|`, `>`, `<`, `;`, `&`, `$`, `*` or a backtick outside double quotes is a markup error.

This keeps the commands the same on each system. `cd` and `mkdir` are not programs on Windows, and the suite does not depend on the shell of the machine. The current folder of a tutorial stays the same from one block to the next, and it can never leave the folder of the tutorial.

The program `mission-control` is the command under test. Each other program comes from the `PATH` of the suite, which has the tools of the task (CI-1). On Windows, the suite looks for `<program>.exe` and `<program>` in each folder of `PATH`, as `scripts/extension-kits.mbtx` does for `extism-js`. Each process starts with no window and with no standard input.

A command has a limit of 10 minutes. This is a guess: the first `scala-cli` run on a machine without a cache of Coursier downloads the compiler.

Alternative: run each block with `sh -c` and with PowerShell on Windows. Rejected: a tutorial then needs two forms of each command, and the suite could not refuse a pipe or a variable that works on one system only.

### MARK-3. Expected output and exit code

An expected output block belongs to the nearest run block before it. No other run block or file block can be between them, and the run block must have one command. The suite compares:

1. It changes each CRLF to LF, and removes the spaces at the end of each line, in the expected lines and in the actual lines. It removes the last empty line.
2. A line that is only `...` matches zero or more lines. The text `...` in a longer line matches zero or more characters of that line. The match takes the first way that matches (a guess that no tutorial needs a second way; the laws of task 2.3 test the cases).
3. Each other line must be equal.

`stdout` compares the standard output, and `stderr` the standard error. A run block with no such block does not compare that output. A tutorial shows what the reader needs to see. A warning on standard error that the tutorial does not show is not a fault of the tutorial.

The exit code of the last command of a block is `exit=<n>`, or 0. Each other command must exit with 0.

In the worked example, the first `kb validate` must print the two lines and exit with 0, and the second must exit with 1. When a change alters the summary to `1 warning`, the suite reports:

```text
docs/tutorials/validate-your-first-bundle.md:52: the standard output of `mission-control kb validate docs` differs
  expected: 0 errors, 1 warnings, 0 info in 2 documents: the check passes
  actual:   0 errors, 1 warning, 0 info in 2 documents: the check passes
```

Alternative: compare only that the output contains each expected line. Rejected: a line that the change adds, such as a second finding, would not fail, and the tutorial would show a different result from the one that the reader sees.

### MARK-4. Stand-ins for the download of a kit

The reader gets a kit from the release tag of the command:

```shell norun stand-in=kit-typescript:extension/kit
git clone --depth 1 --branch "v0.14.0" https://github.com/moonrockz/mission-control.git mission-control-src
cp -R mission-control-src/kits/typescript/kit extension/kit
```

The suite does not run this block. It must test the kit of the commit under test, and a run of `git clone` needs the network and gives the kit of an older release. The stand-in `kit-typescript:extension/kit` copies `kits/typescript/kit` of the checkout to `extension/kit` in the current folder. `kit-scala` does the same for `kits/scala/kit`. The suite knows only these two names. A new stand-in is a change of the suite.

The tag goes stale at each release. `scripts/versions.mbtx` gets the two tutorials in `version_files`, with the head `--branch "v`, so `versions.mbtx set X.Y.Z` in the release pull request sets the tag, and `mise run validate:versions` fails on a tag with another version. The quotes around the tag are for this check, and the shell of the reader removes them.

Until the release of wave C, the tag is `v0.13.0`, which has no kits. Only the tree `next` of the site shows the tutorials before that release (see Risks).

Alternatives:

- A link to the kit folder on GitHub, with no command. Rejected: the reader must then copy many files by hand.
- A release asset with the kits. Rejected for this change: the release workflow has no such asset, and a new asset is a change of the release process.

### MARK-5. A tutorial that continues another tutorial

The test tutorial has the comment `<!-- tutorial-run: continues classifier-in-typescript.md -->` after its front matter. Its first section tells the reader to complete the TypeScript tutorial first and to stay in its folder. The suite makes a chain of the two tutorials and runs it in one folder. It runs the TypeScript tutorial only in that chain, not a second time alone. A loop of tutorials is a markup error.

The prefix `tutorial-run:` is different from the `tutorial:` comments of Telescope 0.7.0, so a later upgrade of Telescope does not read it.

Alternative: write a front matter key. Rejected: the site build fails on an unknown key.

### SUITE-1. Three packages: a pure core, its laws, and the native suite

| Package | Targets | Contents |
| --- | --- | --- |
| `tests/tutorials-support` | wasm, wasm-gc, js, native | the parser of a tutorial into `Block` values, the chains of MARK-5, and the comparison of MARK-3. No I/O. Unit tests for each markup error and each kind of block |
| `tests/tutorials-laws` | wasm, wasm-gc, js, native | laws of the comparison: an expected text equal to the output matches; the same text with a run of lines changed to `...` matches; the same text with one literal line changed does not match; the normalization of step 1 gives the same text when it runs two times |
| `tests/tutorials-acceptance` | native | the suite. `features/tutorials.feature` has one scenario for each tutorial chain of `docs/tutorials/`, and scenarios with fixture tutorials in `fixtures/` for the behavior of the suite: a wrong output, a wrong exit code, a markup error, a stand-in, a chain, and a program that is not on the `PATH` |

The fixture scenarios show that the suite catches a broken tutorial before the real tutorials depend on it. A feature file lists the chains, and a step test checks that each chain of `docs/tutorials/` is in it, so a new tutorial without a scenario fails.

#### Run of a tutorial chain

```mermaid
flowchart TD
  A[Read docs/tutorials/*.md] --> B[Parse each page into blocks]
  B -->|markup error| F[Fail the chain with file and line]
  B --> C[Make the chains of MARK-5]
  C --> D[New empty folder and new HOME, user folder and base folder]
  D --> E{Next block}
  E -->|file| W[Write the file]
  E -->|run| R[Run each command, check the exit code]
  E -->|stdout or stderr| X[Compare with the output of the command before]
  E -->|norun with stand-in| S[Copy the kit of the checkout]
  W --> E
  R --> E
  X --> E
  S --> E
  E -->|no more blocks| P[Chain passed]
  R -->|wrong exit code| F
  X -->|lines differ| F
```

The suite reads, parses and runs each chain as [Run of a tutorial chain](#run-of-a-tutorial-chain) shows. A chain stops at its first failure, and the suite continues with the next chain (SUITE-4).

Alternative: one package for all. Rejected: the parser and the comparison are pure, and the standards want their laws on the four targets. The suite starts processes and runs only on native, as `tests/launch-acceptance` does.

### SUITE-2. No setting of the machine

Each chain gets a new folder from `@fs.tmpdir` and its real path, as in `with_place` of `tests/launch-acceptance`. The suite sets these variables for each command: `HOME` and `USERPROFILE` to a new folder `home`, `XDG_CONFIG_HOME` to `home/.config`, `APPDATA` to `home/AppData/Roaming`, `MISSION_CONTROL_HOME` to a new folder `base`, and `NO_COLOR` to `1`. A tutorial thus reads no user file of the machine.

Two settings stay outside the reach of a variable: the system file (`/etc/mission-control` or `%PROGRAMDATA%\mission-control`) and a project file in a folder above the temporary folder. A variable `MISSION_CONTROL__*` of the environment of the suite is a third risk. So, before the first chain, the suite:

1. fails when a variable of its environment starts with `MISSION_CONTROL__`, and names it;
2. runs `mission-control config show` in a new empty folder with the variables above, and fails when the output names a setting.

Task 3.3 verifies that `config show` prints no setting when no file and no variable sets one. This is a guess until then.

Alternative: remove the variables from the environment of each command. Rejected: `@process` adds variables (`extra_env`) and cannot remove one, and a silent removal would hide a setting of the developer.

### SUITE-3. Windows: a skip that the command reports

`CODING_STANDARDS.md` section 6 says that a skip has a name, a reason and an owner, and that a test gives a skip only after the code under test reported the fault of the system. So the suite does not skip Windows by name. On Windows, it first runs `mission-control kb validate` in an empty folder. When the command exits with 1 and its standard error has `does not support Windows yet`, the suite reports each chain that has a `kb` command as skipped, with the text of the command as the reason. It then builds and runs nothing more for these chains. On Linux and macOS, the same text is a failure.

When a later change lets the `kb` commands run on Windows, the probe passes, and the tutorials run on Windows. A tutorial that does not work there then fails, and that change must correct it. The commands of MARK-2 have no shell syntax, so only the text for the reader (such as the form of a variable in PowerShell) needs a change.

The probe needs the native command, so the task builds it on Windows too (CI-2).

### SUITE-4. Report of a run

The suite gives one line for each chain: `pass`, `fail` or `skip`, with the files of the chain. For a failure, it adds the file and the line of the block, the command, its exit code, the expected and the actual lines, and the last 40 lines of the standard output and the standard error of the command. A chain stops at its first failure, because the next blocks need the result of the failed block. The suite continues with the next chain, so one broken tutorial does not hide another. The test fails when a chain fails, with `@expect.expect_all` for the independent results of the chains.

### CI-1. The task `test:tutorials`

`scripts/test-tutorials.mbtx` builds `apps/cli` for the native target with `--release`, copies the program to `_build/tutorials/`, and runs `moon test tests/tutorials-acceptance --target native` with `MISSION_CONTROL_TEST_CLI` set to the program and `MISSION_CONTROL_TEST_REPO` set to the root of the repository. The task `test:tutorials` in `.config/mise/config.toml` has the tools of `test:extension-kits`. The comment "Change a pin in both tasks" becomes "in each of the three tasks".

`mise run check` runs the task, after `test:extension-kits`. `mise run test` does not run it, because the suite needs a release build and the tools of two languages. `AGENTS.md` names the task in "Pre-push checks", as it names `test:launch` and `test:extension-kits`.

Alternative: build the command once for `test:launch` and `test:tutorials`. Rejected: the two tasks run in different CI jobs, and a shared folder couples them.

### CI-2. A step in the smoke tests job `test-extension-kits`

The job `test-extension-kits` of `.github/workflows/smoke-tests.yml` gets a second step, after the kits:

```yaml
- name: Run the tutorials with the real command
  if: ${{ !cancelled() }}
  env:
    MISE_GITHUB_TOKEN: ${{ github.token }}
    MISE_LOCKFILE: '0'
    MISE_DISABLE_TOOLS: ${{ runner.os == 'Windows' && 'http:moonbit' || '' }}
  run: mise run test:tutorials
```

The timeout of the job goes from 20 to 40 minutes.

This job already has mise, MoonBit, the tools of the kits and the cache of Coursier on Linux, Windows and macOS. A new job would install all of them again on three machines, and it would wait for one more macOS machine, which GitHub often does not have. The step needs no change of `ci.yml`: `ci-ok` needs `smoke-tests`, which has this job for Linux and Windows. `smoke-tests-macos` and the smoke tests of the Release workflow run it for macOS. So a broken tutorial fails `ci-ok` on Linux, shows in `smoke-tests-macos`, and stops a release on macOS.

CI runs the job for each pull request with code. A change of only `docs/tutorials/` is code for CI, because the light run is only for `openspec/changes/`, `openspec/specs/` and `openspec/ears.yaml` (`AGENTS.md`, "CI checks"). So a change of a tutorial alone runs the suite.

The cost, all guesses that task 7.3 measures and records in issue #106:

| Part | Linux and macOS | Windows |
| --- | --- | --- |
| Release build of the command | 3 to 6 minutes | 3 to 6 minutes |
| Tutorial "Validate your first knowledge bundle" | under 10 seconds | skip |
| Chain of the TypeScript and test tutorials | about 1 minute | skip |
| Scala tutorial, with the cache of Coursier | about 2 minutes | skip |
| Total added to the job | 6 to 10 minutes | 3 to 6 minutes |

Alternatives:

- A new job `test-tutorials` in `smoke-tests.yml`. Rejected for the cost above. It is the better choice when the job `test-extension-kits` comes near its timeout, and a new job in `smoke-tests.yml` still needs no change of `ci-ok`.
- A new job in `ci.yml` for Linux only. Rejected: it must be in the `needs` of `ci-ok`, it installs the tools again, and it does not run on macOS.
- Run the tutorials only in the Release workflow. Rejected: a broken tutorial would then show only at the release.

### FAC-1. The factory rule for guides and tutorials

`SOFTWARE_FACTORY.md` gets a section "Guides and tutorials of a change" below "Work during a wait", because the rule applies to each delivery flow:

- A change that alters what a user or an integrator sees updates a guide (`docs/guides/`), a package guide (the README of a package in `packages` of `site/site.json`) or a tutorial (`docs/tutorials/`) in the same pull request.
- What a user or an integrator sees: a CLI command or its output, a configuration key, the web UI, the extension contract, and the public API of a published module.
- In the campaign flow, the same pull request is the integration pull request of the wave of the change, with its code. The release pull request keeps the documents of the campaign as a whole, such as the highlights.
- When a page already describes the new behavior, for example after a fix that makes the command do what the guide says, no page changes.
- `mise run test:tutorials` finds a tutorial that the change makes wrong. The code review finds a missing page.

The checklist of `.agents/skills/code-review/SKILL.md`, section 7, gets one item with the same rule and a reference to the section. The requirement "Guides and tutorials of a change" of `tooling/software-factory` states it, so the guide and the requirement change together, as the requirement "Rules in a guide and in a requirement" asks. The table of parts gets the row "Tutorials", with `docs/tutorials/`, `tests/tutorials-acceptance` and `mise run test:tutorials`.

The exception for a page that already describes the behavior is an addition to the rule of the owner. Without it, a fix that makes the product agree with its guide would need a change of a page that is already correct.

Alternative: a factory check that compares the changed files with the changed pages. Rejected for this change: a change of a public API or of an output is not visible from the names of the files. The draft check can come later through the lifecycle of `checks/README.md`.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Until the release of wave C, the tag in the kit tutorials is `v0.13.0`, which has no kits. A reader of the tree `next` who runs the download gets no kit. | The release pull request of the campaign sets the tag (MARK-4). The tree of each release has a correct tag, and `validate:versions` keeps it correct. |
| The job `test-extension-kits` becomes longer, and a slow Scala build can reach the timeout. | The timeout goes to 40 minutes. Task 7.3 measures the time. When it is near the timeout, the step moves to its own job in `smoke-tests.yml` (CI-2, first alternative). |
| A Windows reader cannot do a tutorial. | Each tutorial says so in its first section. SUITE-3 runs the tutorials on Windows when the command supports it. |
| A tutorial with `...` in many lines checks little. | The writer section of `WRITING_FOR_THE_SITE.md` tells a writer to use `...` only for a version, a digest, a time or a path of the machine. The code review checks it. |
| The tutorial suite and the guides use the same example, so a change of the example needs a change in two places. | The suite fails for the tutorial. The guide has no run, as today. |
| An output of `bun` or `scala-cli` changes with a new version of the tool. | The tutorials compare only the output of `mission-control`. Their build blocks have no `stdout` block. |
| The HTML comment of MARK-5 shows on the page with Telescope 0.6.0. | Task 5.6 verifies it with `mise run build:site`. If it shows, the chain moves to a word of the first run block of the tutorial (`continues=<file>`). |
| A real output contains the text `...`. | A line of the expected output then matches more than one text. No output of the command has `...` today (a guess). The comparison gives the literal text no other meaning. |

## Migration Plan

No migration. The change adds pages, tests and a CI step. To roll back, remove the step from `smoke-tests.yml` and the group from `nav`.

## Open Questions

- The step of CI-2 or a separate job: the measurement of task 7.3 can move the step to its own job in `smoke-tests.yml`, without a change of the specs or of the suite.
