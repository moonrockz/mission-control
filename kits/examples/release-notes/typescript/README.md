# Example extension `release-notes` in TypeScript

The example extension with the kit [`kits/typescript`](../../../typescript). It implements **version 1** of the extension contract and has the exports `outline_v1`, `classify_v1` and `check_v1`. [The README of the example](../README.md) says what each export does.

| File | Content |
| --- | --- |
| `src/index.ts` | The three exports |
| `src/notes.ts` | The three handlers |
| `index.d.ts` | The declaration of the exports for the Extism JavaScript kit |
| `tsconfig.json` | The settings of the type check |

## Build

```shell
mise run extension:kits
```

The task writes `_build/extension-kits/release-notes-typescript.wasm`. It runs these two commands in the root folder of the repository, with the pinned tools:

```shell
bun build kits/examples/release-notes/typescript/src/index.ts --format=cjs --outfile=_build/extension-kits/typescript/index.js
extism-js _build/extension-kits/typescript/index.js -i kits/examples/release-notes/typescript/index.d.ts -o _build/extension-kits/release-notes-typescript.wasm
```

## Test

```shell
mise run test:extension-kits
```

The task checks the types of this folder with `tsc --noEmit`, and runs each case of [`cases/`](../cases) through the module.
