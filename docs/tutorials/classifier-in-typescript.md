---
title: Write a classifier extension in TypeScript
summary: Copy the TypeScript guest kit, write a classifier of release notes, build it into a WebAssembly module, declare it, and run kb validate with the permit for one command.
order: 3
---
# Write a classifier extension in TypeScript

## Before you start

At the end of this tutorial, you have an extension in TypeScript that gives the
fact `type: Fix` to each fix of a release note that names a ticket. A rule of
your rule pack uses the fact, and `mission-control kb validate` reports the
release note that has no such fix.

You need:

- Linux, macOS or Windows.
- The `mission-control` command. [Getting started](../guides/getting-started.md#install-the-command)
  tells you how to install it.
- `git`, to download the kit.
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

The guest kit for TypeScript is a folder of source files. It reads the request
of Mission Control, gives it to your handler, and writes the reply. It is not a
package of a registry: you copy it into your project, at the release tag of
your `mission-control` command.

Download the repository at the tag, and copy the kit to `extension/kit`. In a POSIX shell (Linux, macOS):

```shell norun stand-in=kit-typescript:extension/kit
git clone --depth 1 --branch "v0.16.0" https://github.com/moonrockz/mission-control.git mission-control-src
cp -R mission-control-src/kits/typescript/kit extension/kit
```

In PowerShell (Windows):

```powershell norun
git clone --depth 1 --branch "v0.16.0" https://github.com/moonrockz/mission-control.git mission-control-src
Copy-Item -Recurse mission-control-src/kits/typescript/kit extension/kit
```

The header of each file of the kit names the version of the contract. After the
copy, you can remove the folder `mission-control-src`.

## Step 3: Write the classifier

A classifier gives facts to the parts of a document. Mission Control calls the
export `classify_v1` of the module one time for each document, with a view of
the document: its parts, its lines and its facts.

Make the folder of the source:

```shell
mkdir extension/src
```

Write the handler in `extension/src/index.ts`. It finds each paragraph of a
section `Fixes` whose first line starts with a ticket, such as `PAY-1042`. It
gives the paragraph the fact `type: Fix`, and gives the range of the ticket the
fact `ticket`:

```typescript file=extension/src/index.ts
import { classify, type Fact, type View } from "../kit";

/** A ticket at the start of a line, such as `PAY-1042`. */
const ticket = /^[A-Z]{2,10}-[0-9]{1,9}(?= |$)/;

/** The fact `type: Fix` for each paragraph of a section `Fixes` that starts with a ticket. */
function factsOf(view: View): Fact[] {
  const fixes = view.parts.filter((part) => part.kind === "section" && part.title === "Fixes");
  const facts: Fact[] = [];
  for (const part of view.parts) {
    const inFixes = fixes.some((section) => section.key === part.parent);
    const start = part.start;
    if (part.kind !== "paragraph" || !inFixes || start === undefined) {
      continue;
    }
    const line = view.lines.find((each) => each.start === start);
    const found = line === undefined ? null : ticket.exec(line.text);
    if (found === null) {
      continue;
    }
    facts.push({ part: part.key, key: "type", value: "Fix" });
    facts.push({ part: part.key, start, end: start + found[0].length, key: "ticket", value: found[0] });
  }
  return facts;
}

export const classify_v1 = classify((request) => ({ facts: factsOf(request.view) }));
```

The function `classify` of the kit makes the export from your handler. The
handler reads only its request, so an equal request gives an equal reply. A
position of a fact counts code points; a ticket has only ASCII letters, so its
length in JavaScript is its length in code points.

The Extism JavaScript kit needs a declaration of the exports of the module.
Write it in `extension/index.d.ts`:

```typescript file=extension/index.d.ts
declare module "main" {
  export function classify_v1(): I32;
}
```

## Step 4: Build the module

`bun build` makes one CommonJS file from the source and the kit, and
`extism-js` makes the WebAssembly module from that file. Make the folder of the
module first, because `extism-js` does not make it:

```shell
mkdir extensions
bun build extension/src/index.ts --format=cjs --outfile=build/index.js
extism-js build/index.js -i extension/index.d.ts -o extensions/team-facts.wasm
```

The module `extensions/team-facts.wasm` has about 2.5 MB, because it has a
JavaScript engine. `bun build` removes the types and checks none. To check them,
run `tsc --noEmit` with a `tsconfig.json`, as the guide
[Extensions](../guides/extensions.md#write-an-extension-in-typescript) tells.

## Step 5: Declare the extension

Declare the module as the extension `team-facts` in the configuration of the
project, `mission-control.toml`. The key `use` names the rule pack of the
project:

```toml file=mission-control.toml
[kb]
use = ["./rules/notes.yaml"]

[kb.extensions.team-facts]
file = "extensions/team-facts.wasm"
```

Write the rule pack in `rules/notes.yaml`. The classifier rule
`release-note-fixes` names the extension with the key `extension`, and the rule
`note-needs-fix` needs at least one part with the type `Fix` in each release
note:

```shell
mkdir rules
```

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
```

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

The command prints a problem of the configuration, one finding for each release
note, and a summary. On Windows, the paths have `\` in place of `/`:

```text stdout
configuration: error extension-unavailable: the extension `team-facts` is unavailable: the file `mission-control.toml` of a project declares it, and the user configuration does not have the permit `extensions.project = "allow"`
docs/releases/1.4.md: error note-needs-fix: the concept has 0 matching parts, and the rule needs at least 1
docs/releases/1.5.md: error note-needs-fix: the concept has 0 matching parts, and the rule needs at least 1
3 errors, 0 warnings, 0 info in 3 documents: the check fails
```

The extension is unavailable. A file of the project declares it, and Mission
Control loads the module of a project only with the permit
`extensions.project = "allow"`. A repository that you clone thus does not run
its own modules on your machine. Without the facts of the classifier, no
release note has a fix, so the rule reports both.

## Step 8: Give the permit for one command

The permit is for the machine: with `extensions.project = "allow"` in your user
file, each project that you open later loads its modules. Give the permit only
to one command, with the variable `MISSION_CONTROL__EXTENSIONS__PROJECT`. In a POSIX shell (Linux, macOS):

```shell exit=1
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate docs
```

```text stdout
docs/releases/1.5.md: error note-needs-fix: the concept has 0 matching parts, and the rule needs at least 1
1 errors, 0 warnings, 0 info in 3 documents: the check fails
```

In PowerShell (Windows), set the variable, run the command, and remove the variable:

```powershell norun
$env:MISSION_CONTROL__EXTENSIONS__PROJECT = "allow"
mission-control kb validate docs
Remove-Item Env:MISSION_CONTROL__EXTENSIONS__PROJECT
```

The extension gives the fix of release 1.4 the fact `type: Fix`, so the rule
reports only release 1.5, whose fix names no ticket.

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

Each release note now has a fix, and the check passes.

## What you learned

- The guest kit makes the export `classify_v1` from a handler that reads the view
  of a document and gives facts.
- `bun build` and `extism-js` make one WebAssembly module from the source and the
  kit.
- A module that a project declares loads only with the permit
  `extensions.project = "allow"`. The variable gives the permit to one command.

## Next steps

- [Extensions](../guides/extensions.md#a-classifier) gives the request and the
  reply of a classifier, its limits, and the reasons of an unavailable
  extension.
- [Test a rule pack with an extension](test-a-rule-pack-with-an-extension.md)
  adds test cases to your rule pack, in the same folder.
- [Write a check extension in Scala](check-in-scala.md) writes the check of a
  rule, with the guest kit for Scala.
- [Where to start](start-here.md) gives the next pages for your work.
