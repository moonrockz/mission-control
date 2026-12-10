# Example extension `release-notes` in Scala

The example extension with the kit [`kits/scala`](../../../scala). It implements **version 1** of the extension contract and has the exports `outline_v1`, `classify_v1` and `check_v1`. [The README of the example](../README.md) says what each export does.

| File | Content |
| --- | --- |
| `ReleaseNotes.scala` | The settings of `scala-cli`, the three handlers and the three exports |
| `index.d.ts` | The declaration of the exports for the Extism JavaScript kit |

## Build

```shell
mise run extension:kits
```

The task writes `_build/extension-kits/release-notes-scala.wasm`. It runs these three commands in the root folder of the repository, with the pinned tools:

```shell
scala-cli --power package kits/examples/release-notes/scala/ReleaseNotes.scala --js --js-mode release -o _build/extension-kits/scala/index.js -f --server=false --js-cli-on-jvm
bun build _build/extension-kits/scala/index.js --format=cjs --outfile=_build/extension-kits/scala/bundle.js
extism-js _build/extension-kits/scala/bundle.js -i kits/examples/release-notes/scala/index.d.ts -o _build/extension-kits/release-notes-scala.wasm
```

`--server=false` starts no build server, so the command leaves no process. `--js-cli-on-jvm` runs the linker of Scala.js on the JDK, which is the same on each system.

## Test

```shell
mise run test:extension-kits
```

The task runs each case of [`cases/`](../cases) through the module.
