---
title: Write a check extension in Scala
summary: Copy the Scala guest kit, write a check of release notes, build it into a WebAssembly module with scala-cli, bun and extism-js, and use it in a rule of kb validate.
order: 4
---
# Write a check extension in Scala

## Before you start

At the end of this tutorial, you have an extension in Scala that checks the
fixes of a release note. A rule of your rule pack asks the extension for its
findings, and `mission-control kb validate` reports each fix that names no
ticket.

You need:

- Linux, macOS or Windows.
- The `mission-control` command. [Getting started](../guides/getting-started.md#install-the-command)
  tells you how to install it.
- `git`, to download the kit.
- [Scala CLI](https://scala-cli.virtuslab.org), the command `scala-cli`, with a
  JDK. The tutorial was tested with `scala-cli` 1.19.0 and a JDK 25. The first
  build downloads the Scala compiler and Scala.js, which takes a few minutes.
- [Bun](https://bun.sh), the command `bun`. The tutorial was tested with Bun 1.4.5.
- `extism-js` of the [Extism JavaScript kit](https://github.com/extism/js-pdk),
  version 1.7.0, and `wasm-merge` and `wasm-opt` of
  [Binaryen](https://github.com/WebAssembly/binaryen) 126 on your `PATH`. On
  Windows, the release of `extism-js` is one file without a file extension, which
  Windows does not start: give it the ending `.exe`.
- A text editor.

The tutorial starts in an empty folder. On Windows, type the commands in
PowerShell.

## Step 1: Make the project folder

Make a folder for the project and go into it. Then make the folder of the
extension:

```shell
mkdir notes
cd notes
mkdir extension
```

## Step 2: Copy the kit

The guest kit for Scala is a folder of Scala 3 source files for
[Scala.js](https://www.scala-js.org/). It reads the request of Mission Control,
gives it to your handler, and writes the reply. It is not a package of a
registry: you copy it into your project, at the release tag of your
`mission-control` command.

Download the repository at the tag, and copy the kit to `extension/kit`. In a POSIX shell (Linux, macOS):

```shell norun stand-in=kit-scala:extension/kit
git clone --depth 1 --branch "v0.16.0" https://github.com/moonrockz/mission-control.git mission-control-src
cp -R mission-control-src/kits/scala/kit extension/kit
```

In PowerShell (Windows):

```powershell norun
git clone --depth 1 --branch "v0.16.0" https://github.com/moonrockz/mission-control.git mission-control-src
Copy-Item -Recurse mission-control-src/kits/scala/kit extension/kit
```

The header of each file of the kit names the version of the contract. After the
copy, you can remove the folder `mission-control-src`.

## Step 3: Write the check

A check is a rule whose findings come from an extension. Mission Control calls
the export `check_v1` of the module one time for each document of the rule,
with a view of the document and the keys of the parts that the rule selects,
the targets.

Write the handler in `extension/Notes.scala`. For each target, it reads the
first line of the part, and gives a finding when the line does not start with a
ticket, such as `PAY-1042`:

```scala file=extension/Notes.scala
//> using scala 3.10.0
//> using platform scala-js
//> using jsModuleKind es
//> using file kit

import missioncontrol.kit.*
import scala.scalajs.js.annotation.JSExportTopLevel

object Notes:
  /** A ticket at the start of a line, such as `PAY-1042`. */
  private val ticket = "^[A-Z]{2,10}-[0-9]{1,9}(?= |$)".r

  /** A finding for each part of the rule whose first line names no ticket. */
  private def findingsOf(view: View, targets: Seq[String]): Seq[Finding] =
    val texts = view.lines.map(line => line.start -> line.text).toMap
    for
      part <- view.parts
      if targets.contains(part.key)
      start <- part.start.toSeq
      text <- texts.get(start).toSeq
      if ticket.findFirstIn(text).isEmpty
    yield Finding(
      "the fix names no ticket",
      part = Some(part.key),
      hint = Some("Start the fix with its ticket, such as PAY-1042.")
    )

  @JSExportTopLevel("check_v1")
  def checkV1(): Int = check { request =>
    CheckReply(findingsOf(request.view, request.targets.getOrElse(Seq.empty)))
  }
```

The lines `//> using` tell `scala-cli` the version of Scala, the platform
Scala.js, the form of the JavaScript module, and the folder of the kit. The
function `check` of the kit is the body of the export. The handler reads only
its request, so an equal request gives an equal reply.

The Extism JavaScript kit needs a declaration of the exports of the module.
Write it in `extension/index.d.ts`:

```typescript file=extension/index.d.ts
declare module "main" {
  export function check_v1(): I32;
}
```

## Step 4: Build the module

`scala-cli` links an ES module, `bun build` makes one CommonJS file from it,
and `extism-js` makes the WebAssembly module from that file. `scala-cli` and
`extism-js` do not make the folders of their output, so make them first:

```shell
mkdir build
mkdir extensions
scala-cli --power package extension/Notes.scala --js --js-mode release -o build/index.js -f --server=false
bun build build/index.js --format=cjs --outfile=build/bundle.js
extism-js build/bundle.js -i extension/index.d.ts -o extensions/team-checks.wasm
```

The module `extensions/team-checks.wasm` has about 5 MB, because it has a
JavaScript engine. A CommonJS file that Scala.js links does not load in
`extism-js` 1.7.0, so the file links an ES module, and `bun build` changes it.

## Step 5: Declare the extension

Declare the module as the extension `team-checks` in the configuration of the
project, `mission-control.toml`. The key `use` names the rule pack of the
project:

```toml file=mission-control.toml
[kb]
use = ["./rules/notes.yaml"]

[kb.extensions.team-checks]
file = "extensions/team-checks.wasm"
```

Write the rule pack in `rules/notes.yaml`. The classifier rule
`release-note-fixes` gives each paragraph of a release note the type `Fix`. The
rule `release-note-fix-has-ticket` selects these parts, and its key `extension`
asks the extension `team-checks` for the findings:

```shell
mkdir rules
```

```yaml file=rules/notes.yaml
pack: team-notes
classify:
  - name: release-note-fixes
    in: { type: Release Note }
    match: { kind: paragraph }
    assert: { type: Fix }
rules:
  - name: release-note-fix-has-ticket
    severity: error
    select: { type: Release Note, part: { type: Fix } }
    extension: team-checks
```

The rule gives the name and the severity of each finding. The extension gives
its part, its message and its hint.

## Step 6: Write the release notes

Make a knowledge bundle with two release notes:

```shell
mkdir docs
mkdir docs/releases
```

```markdown file=docs/index.md
---
okf_version: "0.3"
title: Notes
description: Release notes
---
* [Release 1.4](/releases/1.4.md) - Release 1.4
* [Release 1.5](/releases/1.5.md) - Release 1.5
```

The fix of release 1.4 names a ticket:

```markdown file=docs/releases/1.4.md
---
type: Release Note
title: Release 1.4
description: Release 1.4
---
## Fixes

PAY-1042 No crash on start.
```

The fix of release 1.5 names none:

```markdown file=docs/releases/1.5.md
---
type: Release Note
title: Release 1.5
description: Release 1.5
---
## Fixes

Sometimes no crash on start.
```

## Step 7: Run without the permit

Check the bundle:

```shell exit=1
mission-control kb validate docs
```

```text stdout
configuration: error extension-unavailable: the extension `team-checks` is unavailable: the file `mission-control.toml` of a project declares it, and the user configuration does not have the permit `extensions.project = "allow"`
1 errors, 0 warnings, 0 info in 3 documents: the check fails
```

The extension is unavailable. A file of the project declares it, and Mission
Control loads the module of a project only with the permit
`extensions.project = "allow"`. A repository that you clone thus does not run
its own modules on your machine.

## Step 8: Give the permit for one command

The permit is for the machine: with `extensions.project = "allow"` in your user
file, each project that you open later loads its modules. Give the permit only
to one command, with the variable `MISSION_CONTROL__EXTENSIONS__PROJECT`. In a POSIX shell (Linux, macOS):

```shell exit=1
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate docs
```

The command prints one finding and a summary. On Windows, the path has `\` in
place of `/`:

```text stdout
docs/releases/1.5.md:8: error release-note-fix-has-ticket: the fix names no ticket (Start the fix with its ticket, such as PAY-1042.)
1 errors, 0 warnings, 0 info in 3 documents: the check fails
```

In PowerShell (Windows), set the variable, run the command, and remove the variable:

```powershell norun
$env:MISSION_CONTROL__EXTENSIONS__PROJECT = "allow"
mission-control kb validate docs
Remove-Item Env:MISSION_CONTROL__EXTENSIONS__PROJECT
```

The finding has the line of the fix, the severity and the name of the rule,
and the message and the hint of the extension. The rule reports only release
1.5, whose fix names no ticket.

## Step 9: Name the ticket of the fix

Add the ticket to the fix of release 1.5:

```markdown file=docs/releases/1.5.md
---
type: Release Note
title: Release 1.5
description: Release 1.5
---
## Fixes

PAY-1077 Sometimes no crash on start.
```

Check the bundle again, with the permit. In a POSIX shell (Linux, macOS):

```shell
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate docs
```

```text stdout
0 errors, 0 warnings, 0 info in 3 documents: the check passes
```

In PowerShell (Windows):

```powershell norun
$env:MISSION_CONTROL__EXTENSIONS__PROJECT = "allow"
mission-control kb validate docs
Remove-Item Env:MISSION_CONTROL__EXTENSIONS__PROJECT
```

Each fix now names a ticket, and the check passes.

## What you learned

- The guest kit for Scala makes the export `check_v1` from a handler that gives
  findings for the parts of a rule.
- `scala-cli`, `bun build` and `extism-js` make one WebAssembly module from the
  Scala source and the kit.
- The rule gives the name and the severity of a finding, and the extension gives
  its part, its message and its hint.

## Next steps

- [Extensions](../guides/extensions.md#a-check) gives the request and the
  reply of a check, the points of a finding, and the reasons of an unavailable
  extension.
- [Write a classifier extension in TypeScript](classifier-in-typescript.md)
  writes a classifier, with the guest kit for TypeScript.
- [Where to start](start-here.md) gives the next pages for your work.
