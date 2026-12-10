# Spec Delta

## Purpose

Give a new user and a new integrator step-by-step pages that start in an empty folder and end with a working result, and keep these pages correct: a tutorial suite runs the commands of each tutorial with the real `mission-control` command, so CI fails when a tutorial is wrong.

A tutorial is a Markdown page below `docs/tutorials/`. Its fenced blocks have a small markup in the info string, after the language. The language stays the first word, so the site and GitHub show the block as before. Example:

````markdown
Make the file `docs/index.md`:

```markdown file=docs/index.md
---
okf_version: "0.3"
title: Notes
---
```

Check the bundle:

```shell exit=1
mission-control kb validate docs
```

The command prints:

```text stdout
docs/releases/1.5.md:7: error note-needs-fix: ...
...
```
````

## ADDED Requirements

### Requirement: Tutorial group of the docs site
The docs site SHALL show the pages below `docs/tutorials/` in the first group of the sidebar, with the label `Tutorials`, before the group `Guides`.

#### Scenario: Sidebar of the next tree
- **WHEN** a contributor runs `mise run build:site -- --main` and `mise run check:site`
- **THEN** both pass, the first group of the sidebar has the label `Tutorials`, and its first page is "Where to start"

### Requirement: Entry page for users and integrators
The tutorial group SHALL have the page "Where to start" (`docs/tutorials/start-here.md`) as its first page. For each kind of reader, the page SHALL give the pages to read, in order: a user of the command, a user of the web UI, an author of an extension, a consumer of the JSONL output, and a user of the MoonBit libraries.

#### Scenario: Consumer of the JSONL output
- **WHEN** a reader who sends the findings to another tool reads "Where to start"
- **THEN** the page links to the tutorial "Validate your first knowledge bundle", to the section "Use the output in a pipeline" of `docs/guides/validate-knowledge.md`, and to the record schemas

#### Scenario: User of the web UI
- **WHEN** a reader who uses only the browser reads "Where to start"
- **THEN** the page links to `docs/guides/getting-started.md` and to `docs/guides/web-ui.md`, and to no tutorial of an extension

### Requirement: Form of a tutorial
Each tutorial SHALL first state its result, the systems on which it runs, and the tools that the reader needs. It SHALL start in an empty folder, or name the tutorial that it continues, and SHALL end with the working result.

#### Scenario: Tutorial for Linux and macOS
- **WHEN** a reader on Windows opens a tutorial that runs a `kb` command
- **THEN** the first section of the tutorial states that it runs on Linux and macOS

### Requirement: Tutorial to validate a first knowledge bundle
The tutorial group SHALL have the tutorial "Validate your first knowledge bundle". The tutorial SHALL take a reader through these steps: make a bundle of two documents, run `mission-control kb validate`, read the parts of a finding, correct the document, run the check again, and read the JSONL form of the result.

#### Scenario: Bundle with a broken link
- **WHEN** a reader follows the tutorial on Linux or macOS with a release binary
- **THEN** the first check prints one finding with its file, line, severity, rule and message, and the check after the correction passes with exit code 0

### Requirement: Tutorial of a classifier extension in TypeScript
The tutorial group SHALL have the tutorial "Write a classifier extension in TypeScript". The tutorial SHALL take a reader through these steps: copy `kits/typescript` at a release tag, write the handler of `classify_v1`, build the module, declare the extension, give the permit `extensions.project` for one command, and run `kb validate` with a rule that uses the facts of the extension.

#### Scenario: Run without the permit
- **WHEN** the reader runs `kb validate` before the step that gives the permit
- **THEN** the command prints the finding `extension-unavailable` with the reason of the permit, and the tutorial explains it

#### Scenario: Run with the permit
- **WHEN** the reader runs `kb validate` with `MISSION_CONTROL__EXTENSIONS__PROJECT=allow`
- **THEN** the finding of the rule is only on the document whose fix names no ticket

### Requirement: Tutorial of a check extension in Scala
The tutorial group SHALL have the tutorial "Write a check extension in Scala". The tutorial SHALL take a reader through these steps: copy `kits/scala` at a release tag, write the handler of `check_v1`, build the module with `scala-cli`, `bun` and `extism-js`, declare the extension, write a rule with the key `extension`, and run `kb validate`.

#### Scenario: Finding of the check
- **WHEN** a reader follows the tutorial on Linux or macOS with a release binary
- **THEN** `kb validate` prints the finding that the module gives, with the name and the severity of the rule

### Requirement: Tutorial to test a rule pack with an extension
The tutorial group SHALL have the tutorial "Test a rule pack with an extension". It SHALL continue the TypeScript tutorial in its folder. The tutorial SHALL take a reader through these steps: add test cases with fixtures to the rule pack, and run `mission-control kb rules test`, which runs the extension for each test case.

#### Scenario: Passing test cases
- **WHEN** the reader runs `kb rules test` with the permit
- **THEN** each test case prints a line `pass`, and the command exits with 0

#### Scenario: Test case without the permit
- **WHEN** the reader runs `kb rules test` without the permit
- **THEN** each test case of the pack prints a line `fail` and a line `error:` that names the permit, and the command exits with 1

### Requirement: Run block of a tutorial
WHEN a fenced block of a tutorial has the language `shell` and does not have the word `norun`, the tutorial suite SHALL run each line of the block as one command, in order, in the current folder of the tutorial. The suite SHALL use the command under test for the program `mission-control`.

#### Scenario: Two commands in one block
- **WHEN** a run block has the lines `bun build extension/src/index.ts --format=cjs --outfile=build/index.js` and `extism-js build/index.js -i extension/index.d.ts -o extensions/team-facts.wasm`
- **THEN** the suite runs `bun` and then `extism-js`, from the `PATH` of the suite, in the current folder

### Requirement: Command line of a run block
The tutorial suite SHALL read a line of a run block as words separated by spaces, where a word in double quotes can have spaces. Each word of the form `NAME=value` before the program SHALL set a variable of the environment of that one command. An empty line and a line that starts with `#` SHALL not be a command.

#### Scenario: Permit for one command
- **WHEN** a line is `MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate docs`
- **THEN** the suite runs the command under test with the arguments `kb validate docs` and with the variable `MISSION_CONTROL__EXTENSIONS__PROJECT` set to `allow` for that command only

### Requirement: Folder commands of a run block
The tutorial suite SHALL run the commands `cd <folder>` and `mkdir <folder>` itself, on each system. The current folder SHALL stay the same for the next blocks of the tutorial. A folder outside the folder of the tutorial SHALL be an error.

#### Scenario: Folder of the next block
- **WHEN** a run block has the lines `mkdir notes` and `cd notes`, and the next block has `file=docs/index.md`
- **THEN** the suite writes the file `notes/docs/index.md` in the folder of the tutorial

### Requirement: Exit code of a run block
WHEN a run block has the word `exit=<n>`, the tutorial suite SHALL fail the tutorial unless the last command of the block exits with `<n>`. Each other command SHALL exit with 0, and the last command of a block without the word SHALL exit with 0.

#### Scenario: Check that fails on purpose
- **WHEN** a run block has the word `exit=1`, and its command `mission-control kb validate docs` exits with 0
- **THEN** the suite fails the tutorial and names the line of the block, the expected exit code 1 and the exit code 0

### Requirement: Expected output of a run block
WHEN a fenced block with the word `stdout` or `stderr` comes after a run block, with no other run block or file block between them, the tutorial suite SHALL compare its lines with the standard output or the standard error of the command of that run block, and SHALL fail the tutorial when they differ. The suite SHALL not compare an output that has no such block.

#### Scenario: Changed text of a finding
- **WHEN** a change of the command alters the message of the finding that a `stdout` block of a tutorial shows
- **THEN** `mise run test:tutorials` fails and reports the file and the line of the `stdout` block, the expected lines and the actual lines

#### Scenario: Warning on standard error
- **WHEN** the command of a run block with a `stdout` block and no `stderr` block also writes a warning on standard error
- **THEN** the suite does not compare the standard error, and the tutorial passes when the standard output is equal

### Requirement: Comparison of expected output
The tutorial suite SHALL change each CRLF line end to LF, and remove the spaces at the end of each line, before it compares an expected output. A line of an expected output block that is only `...` SHALL match zero or more lines, and the text `...` in a longer line SHALL match zero or more characters of one line.

#### Scenario: Version of the command
- **WHEN** a `stdout` block has the line `mission-control ...`, and `mission-control version` prints `mission-control 0.14.0`
- **THEN** the lines are equal

#### Scenario: Lines that the tutorial does not show
- **WHEN** a `stdout` block has a first line, a line `...` and a last line, and the output has the same first and last lines and four lines between them
- **THEN** the lines are equal

### Requirement: File block of a tutorial
WHEN a fenced block of a tutorial has the word `file=<path>`, the tutorial suite SHALL write the text of the block, with LF line ends, to that path relative to the current folder, and SHALL make the folders of the path. The suite SHALL replace a file that exists, and SHALL refuse an absolute path and a path that leaves the folder of the tutorial.

#### Scenario: Corrected document
- **WHEN** a tutorial has two blocks with `file=docs/decisions/0001.md`, the second with a corrected link
- **THEN** the run block after the second file block reads the corrected text

### Requirement: Block that the suite does not run
WHEN a run block has the word `norun`, the tutorial suite SHALL not run it. WHEN the block also has the word `stand-in=<name>:<folder>`, the suite SHALL do the stand-in action of that name into that folder. The stand-ins SHALL be `kit-typescript` and `kit-scala`, which copy the folder `kits/typescript/kit` or `kits/scala/kit` of the commit under test.

#### Scenario: Download of the TypeScript kit
- **WHEN** a block has the words `norun stand-in=kit-typescript:extension/kit` and the lines `git clone ...` and `cp -R ...`
- **THEN** the suite runs no `git` and no `cp`, and copies `kits/typescript/kit` of the commit under test to `extension/kit` in the current folder

### Requirement: Tutorial that continues another tutorial
WHEN a tutorial has the comment `<!-- tutorial-run: continues <file> -->`, the tutorial suite SHALL run the named tutorial first and then this tutorial, in one folder, as one chain. The suite SHALL run each chain one time and SHALL refuse a loop of tutorials.

#### Scenario: Test of a rule pack after the TypeScript tutorial
- **WHEN** the suite runs "Test a rule pack with an extension", which continues "Write a classifier extension in TypeScript"
- **THEN** the suite runs the blocks of the TypeScript tutorial and then the blocks of the test tutorial in the same folder, and it does not run the TypeScript tutorial a second time

### Requirement: Markup errors of a tutorial
WHEN a tutorial has a markup error, the tutorial suite SHALL fail the tutorial before it runs a command of it, and SHALL name the file, the line of the block and the error. A markup error SHALL be an unknown word after the language, a command with a pipe, a redirect, a `$`, a `*`, a `;` or a `&`, an expected output after a run block of more than one command, and a `bash`, `sh`, `console` or `powershell` block without `norun`.

#### Scenario: Pipe in a run block
- **WHEN** a run block has the line `mission-control kb validate docs --format jsonl | jq .`
- **THEN** the suite reports a markup error with the file and the line of the block, and runs no command of that tutorial

#### Scenario: Unknown word
- **WHEN** a block has the info string `shell exit=1 sdtout`
- **THEN** the suite reports the unknown word `sdtout` with the file and the line of the block

### Requirement: Folder and settings of a tutorial run
The tutorial suite SHALL run each chain of tutorials in a new empty folder, with new empty folders for the home folder, the user folder and the base folder of the command. It SHALL fail before the first tutorial when a variable that starts with `MISSION_CONTROL__` is set, or when `mission-control config show` in an empty folder prints a setting.

#### Scenario: Permit in the environment of the developer
- **WHEN** a developer runs `mise run test:tutorials` with `MISSION_CONTROL__EXTENSIONS__PROJECT=allow` in the environment
- **THEN** the suite fails before the first tutorial and names the variable

#### Scenario: Configuration file above the folder of the run
- **WHEN** a folder above the temporary folder of the suite has a file `mission-control.toml`
- **THEN** `mission-control config show` prints its settings, and the suite fails before the first tutorial and names the file

### Requirement: Program that is not on the path
WHEN the program of a command of a run block is not on the `PATH` of the suite, the tutorial suite SHALL fail the tutorial with a message that names the program and the task `mise run test:tutorials`, which installs the tools of the tutorials.

#### Scenario: Run without the Scala tools
- **WHEN** a developer runs the suite without `scala-cli` on the `PATH`
- **THEN** the Scala tutorial fails with a message that names `scala-cli` and `mise run test:tutorials`

### Requirement: Report of a tutorial run
The tutorial suite SHALL give a result for each chain of tutorials: passed, failed or skipped. WHEN a chain fails, the suite SHALL report the file and the line of the block, the command, its exit code, and the expected and actual lines, and SHALL continue with the next chain. The suite SHALL fail when a chain fails.

#### Scenario: Two broken tutorials
- **WHEN** two tutorials each have a wrong expected output
- **THEN** the suite reports both, each with its file and line, and fails

### Requirement: Tutorials on Windows
WHEN the tutorial suite runs on Windows, and `mission-control kb validate` in an empty folder exits with 1 and writes the text `does not support Windows yet`, the suite SHALL report each chain with a `kb` command as skipped, with that text as the reason. The suite SHALL report such a refusal on Linux and macOS as a failure.

#### Scenario: Smoke tests on Windows
- **WHEN** the smoke tests run the tutorial suite on Windows, and the command refuses the `kb` commands
- **THEN** the suite reports a skip for each tutorial chain with the reason of the command, and passes

#### Scenario: Windows support of the kb commands
- **WHEN** a later change lets the `kb` commands run on Windows
- **THEN** the suite runs the tutorials on Windows, and a tutorial that does not work there fails

### Requirement: Task of the tutorial suite
The task `mise run test:tutorials` SHALL build the native `mission-control` command and run the tutorial suite with it, with the tools of the TypeScript and Scala kits. The task `mise run check` SHALL run it, and the task `mise run test` SHALL not run it.

#### Scenario: Run on a developer machine
- **WHEN** a developer runs `mise run test:tutorials` on Linux or macOS
- **THEN** mise installs the tools of the task, the task builds the command, and the suite runs each tutorial chain

### Requirement: Tutorials in CI
WHEN CI runs the smoke tests, the job `test-extension-kits` SHALL run `mise run test:tutorials` on each system of the job. A tutorial that the code makes wrong SHALL thus fail `ci-ok` on Linux, `smoke-tests-macos` on macOS, and the smoke tests of a release.

#### Scenario: Pull request that changes an output
- **WHEN** a pull request changes the text of the summary line of `kb validate`, and a tutorial shows the old text
- **THEN** the smoke tests job `test-extension-kits` for Linux fails, and `ci-ok` fails

### Requirement: Release tag of a kit in a tutorial
WHEN the release scripts set the version X.Y.Z, the script `scripts/versions.mbtx` SHALL set the release tag in the command that downloads a kit in a tutorial to `vX.Y.Z`. The task `mise run validate:versions` SHALL fail when that tag has a different version from the root `moon.mod`.

#### Scenario: Release pull request
- **WHEN** `mise run release:prepare` sets the version 0.14.0
- **THEN** the TypeScript and Scala tutorials have `--branch "v0.14.0"` in their download command
