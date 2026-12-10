---
title: Test a rule pack with an extension
summary: Add test cases with fixtures to the rule pack of the TypeScript tutorial, and run kb rules test, which runs the classifier extension for each test case.
order: 5
---
<!-- tutorial-run: continues classifier-in-typescript.md -->
# Test a rule pack with an extension

## Before you start

At the end of this tutorial, your rule pack has test cases: small knowledge
bundles, called fixtures, and the findings that the rules of the pack give on
them. `mission-control kb rules test` runs your classifier extension for each
test case, so a change to the classifier or to the rules that breaks the pack
fails a test case.

You need:

- Linux, macOS or Windows.
- The project of the tutorial
  [Write a classifier extension in TypeScript](classifier-in-typescript.md),
  with its module `extensions/team-facts.wasm`. Complete that tutorial first.
- The `mission-control` command.
- A text editor.

The tutorial continues in the folder `notes` of that tutorial. On Windows, type
the commands in PowerShell.

## Step 1: Write a fixture with a ticket

A fixture is a folder with a knowledge bundle. Its path in a test case is
relative to the file of the pack. Make the folders of the first fixture next to
`rules/notes.yaml`:

```shell
mkdir rules/fixtures
mkdir rules/fixtures/fix-with-ticket
mkdir rules/fixtures/fix-with-ticket/releases
```

Write a bundle with one release note whose fix names a ticket:

```markdown file=rules/fixtures/fix-with-ticket/index.md
---
okf_version: "0.3"
title: Notes
description: Release notes
---
* [Release 1.4](/releases/1.4.md) - Release 1.4
```

```markdown file=rules/fixtures/fix-with-ticket/releases/1.4.md
---
type: Release Note
title: Release 1.4
description: Release 1.4
---
## Fixes

PAY-1042 No crash on start.
```

## Step 2: Write a fixture without a ticket

Make the folders of the second fixture:

```shell
mkdir rules/fixtures/fix-without-ticket
mkdir rules/fixtures/fix-without-ticket/releases
```

Write a bundle with one release note whose fix names no ticket:

```markdown file=rules/fixtures/fix-without-ticket/index.md
---
okf_version: "0.3"
title: Notes
description: Release notes
---
* [Release 1.5](/releases/1.5.md) - Release 1.5
```

```markdown file=rules/fixtures/fix-without-ticket/releases/1.5.md
---
type: Release Note
title: Release 1.5
description: Release 1.5
---
## Fixes

Sometimes no crash on start.
```

## Step 3: Add the test cases to the pack

Add the key `tests` to `rules/notes.yaml`. Each test case names its fixture and
the findings that it expects. The fixture with a ticket expects no finding, and
the fixture without a ticket expects the finding of `note-needs-fix` on its
release note. The path of a finding is the path in the bundle:

```yaml file=rules/notes.yaml
pack: team-notes
classify:
  - name: release-note-fixes
    in: { type: Release Note }
    extension: team-facts
rules:
  - name: note-needs-fix
    severity: error
    select: { type: Release Note }
    parts: { of: { type: Fix }, min: 1 }
tests:
  - fixture: fixtures/fix-with-ticket
    expect: []
  - fixture: fixtures/fix-without-ticket
    expect:
      - { rule: note-needs-fix, path: /releases/1.5.md }
```

## Step 4: Run the test cases without the permit

Run the test cases of the pack:

```shell exit=1
mission-control kb rules test rules/notes.yaml
```

The command prints a line for each test case, and below it a line for each
difference and each fault. On Windows, the pack and the fixture have `\` in
place of `/`, such as `rules\notes.yaml`. A path in a bundle, such as
`/releases/1.4.md`, keeps its `/`:

```text stdout
fail rules/notes.yaml fixtures/fix-with-ticket
  unexpected: note-needs-fix /releases/1.4.md
  error: the extension `team-facts` is unavailable: the file `mission-control.toml` of a project declares it, and the user configuration does not have the permit `extensions.project = "allow"`
fail rules/notes.yaml fixtures/fix-without-ticket
  error: the extension `team-facts` is unavailable: the file `mission-control.toml` of a project declares it, and the user configuration does not have the permit `extensions.project = "allow"`
```

`kb rules test` loads the extensions of a pack as `kb validate` does, with the
declarations and the permit of the folder. Without the permit, the classifier
does not run, and each test case fails with an `error:` line that names the
missing permit.

A test case with such an error fails also when its findings are the expected
ones: a classifier that did not run is not a test that passed. Without the
facts of the classifier, the release note of the first fixture has no fix, so
that test case also reports an `unexpected:` finding. The command writes the
count of the test cases to the standard error, such as `2 test cases, 2 failed`.

## Step 5: Run the test cases with the permit

Give the permit to one command, as in the TypeScript tutorial. In a POSIX shell
(Linux, macOS):

```shell
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb rules test rules/notes.yaml
```

```text stdout
pass rules/notes.yaml fixtures/fix-with-ticket
pass rules/notes.yaml fixtures/fix-without-ticket
```

In PowerShell (Windows):

```powershell norun
$env:MISSION_CONTROL__EXTENSIONS__PROJECT = "allow"
mission-control kb rules test rules/notes.yaml
Remove-Item Env:MISSION_CONTROL__EXTENSIONS__PROJECT
```

Each test case runs the pack alone, with a new instance of the module, and
prints `pass`: the classifier gives the fix with a ticket the fact `type: Fix`,
so the first fixture has no finding, and the rule reports the fix without a
ticket in the second fixture. The command exits with 0. When a later change of
the classifier or of the rule gives other findings, a line `missing:` or
`unexpected:` below a line `fail` names each difference, and the command exits
with 1.

The fixtures are knowledge bundles too. Check your release notes with
`mission-control kb validate docs`, which names the folder of the bundle, so the
check does not also report the release note without a ticket of the fixture.

## What you learned

- A test case of a rule pack names a fixture, a folder with a knowledge bundle,
  and the findings that the rules give on it.
- `kb rules test` runs the extensions of a pack for each test case, with the
  declarations and the permit of `kb validate`.
- A test case whose extension does not run fails, also when its findings are the
  expected ones.

## Next steps

- [Extensions](../guides/extensions.md#the-tests-of-a-rule-pack) gives the faults
  of a test case, their messages, and the limits of the Rules view of the server.
- [Validate knowledge bundles](../guides/validate-knowledge.md#add-your-own-rules)
  gives the format of a rule pack, with an example of a test case.
- [Where to start](start-here.md) gives the next pages for your work.
