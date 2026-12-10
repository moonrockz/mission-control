# Mission Control guest kit for TypeScript

This kit is for a team that writes an extension of Mission Control in TypeScript. An extension is a WebAssembly module that Mission Control calls. The team writes a handler from a typed request to a typed reply. The kit gives the export, the encoding of the reply and the report of an error.

The kit implements **version 1** of the extension contract. Its exports are `outline_v1`, `classify_v1` and `check_v1`. [The extensions guide](../../docs/guides/extensions.md) says what Mission Control does with each of them.

## What the kit has

| File | Content |
| --- | --- |
| `kit/outline.ts` | `outline`, for the export `outline_v1` of a structure provider, with the types `OutlineRequest`, `Outline`, `Part`, `PartKind` and `Selector` |
| `kit/classify.ts` | `classify`, for the export `classify_v1` of a classifier, with the types `ClassifyRequest`, `ClassifyReply` and `Fact` |
| `kit/check.ts` | `check`, for the export `check_v1` of a check, with the types `CheckRequest`, `CheckReply` and `Finding` |
| `kit/view.ts` | The view of a document in a request: `View`, `ViewPart`, `ViewLine` and `ViewRange` |
| `kit/text.ts` | `codePointIndex` and `sliceCodePoints`, for positions in code points |
| `kit/request.ts` | `RequestError`, the error of a request that the kit cannot read |
| `kit/reply.ts` | `ReplyError`, the error of a value that a reply cannot have |
| `kit/host.ts` | The one file that uses the Extism JavaScript kit |
| `kit/index.ts` | Each name of the kit, for one import |
| `test/` | The unit tests, for `bun test` |

The kit has no dependency. It needs only the [Extism JavaScript kit](https://github.com/extism/js-pdk), which is the tool `extism-js`.

## Copy the kit

Copy the folder `kit` into your repository at a release tag of Mission Control, and write the tag in your copy. The header of each file names the contract version. No tool tells you that your copy is old, so compare the tag with the releases when you change the extension.

Copy `test` only together with the folder `kits/contract`, because one test reads the conformance fixtures at `../contract/v1`.

## Write an extension

An export is one line. The kit function takes your handler and gives the function that the Extism JavaScript kit calls:

```typescript
import { outline, type Part } from "./kit";

export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));
```

`partsOf` is your function from a text to a list of `Part`. A part is a value such as `{ kind: { type: "Section", level: 1 }, title: "Fixes", selector: { type: "TextSpan", start: 0, end: 24 } }`.

A module has only the exports that you write. A module with `outline_v1` alone has no `classify_v1` and no `check_v1`.

The Extism JavaScript kit also needs a declaration of the exports, in a file `index.d.ts`:

```typescript
declare module "main" {
  export function outline_v1(): I32;
}
```

## Rules for a handler

- **An export is a function of its request.** Mission Control keeps one instance of the module for the calls of one rule layer of a rule plan. A value that a handler keeps between two calls can change a result, so keep none.
- **A position counts code points.** A text of JavaScript counts UTF-16 code units. `codePointIndex(text, utf16Index)` gives the code point index of a UTF-16 index, and `sliceCodePoints(text, start, end)` gives the text between two code point indexes. Each raises a `RangeError` that names the index, for an index in the middle of a surrogate pair or outside the text.
- **An error of a handler is an error of the guest.** Throw an `Error`. The call has no reply, and Mission Control gets a text that has your message, with the place of the error in the JavaScript engine around it. The next call works as before.
- **The kit writes only the keys of the contract.** A property that the types do not have is not in the reply. An absent field gives no key, and the kit writes no null: for a number that is not a whole number, such as `NaN`, and for a text that is null, the writer raises a `ReplyError` that names the key, which is an error of the guest.
- **The kit does not check the rules of a reply.** Mission Control checks the outline, the facts and the findings, and the limits of a reply. The guide gives the rules.

A request that is not a request of version 1 gives an error of the guest that names the export and the key, and the handler does not run.

## Build a module

```shell
bun build src/index.ts --format=cjs --outfile=build/index.js
extism-js build/index.js -i index.d.ts -o build/extension.wasm
```

`extism-js` reads one CommonJS file, which `bun build` makes. It needs `wasm-merge` and `wasm-opt` of [Binaryen](https://github.com/WebAssembly/binaryen) on `PATH`. This repository builds its example with `extism-js` 1.7.0, Binaryen 126 and Bun 1.4.5. A module of the example has about 2.5 MB.

The release of `extism-js` for Windows is one file without a file extension, which Windows does not start. Give it the ending `.exe`.

[`kits/examples/release-notes/typescript`](../examples/release-notes/typescript) is a complete extension with the three exports.

## Test the kit

```shell
tsc --noEmit -p kits/typescript
bun test --cwd kits/typescript
```

`bun test` removes the types and checks none, so run `tsc` first. In this repository, `mise run test:extension-kits` runs the two commands with the pinned tools, builds the example and runs its module through the host of Mission Control.

A test of your own handler needs no engine. `test/host.ts` has a stand-in for the object `Host` of the Extism JavaScript kit.
