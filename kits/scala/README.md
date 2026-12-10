# Mission Control guest kit for Scala

This kit is for a team that writes an extension of Mission Control in Scala. An extension is a WebAssembly module that Mission Control calls. The team writes a handler from a typed request to a typed reply. The kit gives the body of the export, the encoding of the reply and the report of an error.

The kit implements **version 1** of the extension contract. Its exports are `outline_v1`, `classify_v1` and `check_v1`. [The extensions guide](../../docs/guides/extensions.md) says what Mission Control does with each of them.

The kit is Scala 3 for [Scala.js](https://www.scala-js.org/). Scala.js gives a JavaScript file, and the [Extism JavaScript kit](https://github.com/extism/js-pdk), which is the tool `extism-js`, makes the module from that file.

## What the kit has

| File | Content |
| --- | --- |
| `kit/Contract.scala` | The types of the three requests and replies: `OutlineRequest`, `Outline`, `Part`, `PartKind`, `Selector`, `ClassifyRequest`, `ClassifyReply`, `Fact`, `Span`, `CheckRequest`, `CheckReply`, `Finding`, and the view of a document (`View`, `ViewPart`, `ViewLine`, `ViewRange`) |
| `kit/Exports.scala` | `outline`, `classify` and `check`, the bodies of the three exports. It is the one file that uses the Extism JavaScript kit |
| `kit/Requests.scala` | The reader of a request, and `RequestError` |
| `kit/Replies.scala` | The writer of a reply, and `ReplyError` |
| `kit/Text.scala` | `codePointIndex` and `sliceCodePoints`, for positions in code points |
| `test/` | The unit tests, for `scala-cli test` with MUnit on Node.js |
| `project.scala` | The settings of `scala-cli` for the tests |

The package is `missioncontrol.kit`. The kit has no library except the Scala.js library. MUnit is a dependency of the tests only.

## Copy the kit

Copy the folder `kit` into your repository at a release tag of Mission Control, and write the tag in your copy. The header of each file names the contract version. No tool tells you that your copy is old, so compare the tag with the releases when you change the extension.

Copy `test` and `project.scala` only together with the folder `kits/contract`, because one test reads the conformance fixtures at `kits/contract/v1`.

## Write an extension

An export is a function with the mark `@JSExportTopLevel` and the name of the export. The kit function is its body:

```scala
//> using scala 3.10.0
//> using platform scala-js
//> using jsModuleKind es
//> using file kit

import missioncontrol.kit.*
import scala.scalajs.js.annotation.JSExportTopLevel

object Notes:
  @JSExportTopLevel("outline_v1")
  def outlineV1(): Int = outline(request => Outline(partsOf(request.text)))
```

`partsOf` is your function from a text to a list of `Part`. A part is a value such as `Part(PartKind.Section(1), Selector.TextSpan(0, 24), Some("Fixes"))`.

A module has only the exports that you write. A module with `outline_v1` alone has no `classify_v1` and no `check_v1`.

The Extism JavaScript kit also needs a declaration of the exports, in a file `index.d.ts`:

```typescript
declare module "main" {
  export function outline_v1(): I32;
}
```

## Rules for a handler

- **An export is a function of its request.** Mission Control keeps one instance of the module for the calls of one rule layer of a rule plan. A value that a handler keeps between two calls, such as a `var` of an object, can change a result, so keep none.
- **A position counts code points.** A text of Scala.js counts UTF-16 code units. `codePointIndex(text, utf16Index)` gives the code point index of a UTF-16 index, and `sliceCodePoints(text, start, end)` gives the text between two code point indexes. Each raises an `IndexOutOfBoundsException` that names the index, for an index in the middle of a surrogate pair or outside the text.
- **An error of a handler is an error of the guest.** Throw an exception. The call has no reply, and Mission Control gets a text that has your message, with the place of the error in the JavaScript engine around it. The next call works as before.
- **The kit writes only the keys of the contract.** A field with the value `None` gives no key, and the kit writes no null: for a text that is null, the writer raises a `ReplyError` that names the key, which is an error of the guest.
- **The kit does not check the rules of a reply.** Mission Control checks the outline, the facts and the findings, and the limits of a reply. The guide gives the rules.

A request that is not a request of version 1 gives an error of the guest that names the export and the key, and the handler does not run.

## Build a module

```shell
mkdir build
scala-cli --power package Notes.scala --js --js-mode release -o build/index.js -f --server=false
bun build build/index.js --format=cjs --outfile=build/bundle.js
extism-js build/bundle.js -i index.d.ts -o build/extension.wasm
```

`scala-cli` does not make the folder of its output, so make it first. `extism-js` reads one CommonJS file. A CommonJS file that Scala.js links does not load in `extism-js` 1.7.0, which answers "exports is not defined". So Scala.js links an ES module (`jsModuleKind es`), and `bun build` makes the CommonJS file from it.

`extism-js` needs `wasm-merge` and `wasm-opt` of [Binaryen](https://github.com/WebAssembly/binaryen) on `PATH`. This repository builds its example with `scala-cli` 1.19.0, Scala 3.10.0, a JDK 25, Bun 1.4.5, `extism-js` 1.7.0 and Binaryen 126. A module of the example has about 5 MB.

The release of `extism-js` for Windows is one file without a file extension, which Windows does not start. Give it the ending `.exe`.

[`kits/examples/release-notes/scala`](../examples/release-notes/scala) is a complete extension with the three exports.

## Test the kit

```shell
scala-cli test kits/scala --server=false
```

The command needs a JDK and Node.js. Run it in the root folder of this repository, because one test reads `kits/contract/v1`. In this repository, `mise run test:extension-kits` runs it with the pinned tools, builds the example and runs its module through the host of Mission Control.

A test of your own handler needs no engine. `test/TestHost.scala` has a stand-in for the object `Host` of the Extism JavaScript kit.
