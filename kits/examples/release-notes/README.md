# Example extension `release-notes`

This folder has one extension of Mission Control in each language of a guest kit, and the cases that each of them must answer equally. The extension implements **version 1** of the extension contract, with the three exports:

| Export | What the example does |
| --- | --- |
| `outline_v1` | It is the structure provider of the format of team notes (`text/x-team-notes`). An empty line ends a block. The first line of a block is the title of a section of level 1, and the lines after it are one paragraph. A block whose first line starts with a space or a tab is an error. |
| `classify_v1` | It is the classifier of the rule `release-note-fixes`. A paragraph that starts with a ticket, such as `PAY-1042`, gets the fact `type: Fix`, and the fact `ticket` with the range of the ticket. |
| `check_v1` | It is the check of the rule `release-note-fix-has-ticket`. A target without a ticket gets a finding, and a target with an open ticket gets a finding with a hint and 2 points. The example has a fixed list of open tickets, so its reply does not change with the time or the network. |

| Folder | Content |
| --- | --- |
| [`typescript/`](typescript) | The extension with the kit `kits/typescript` |
| [`scala/`](scala) | The extension with the kit `kits/scala` |
| [`cases/`](cases) | The shared cases: an export, a request, and the expected reply or error |

## Build and test

```shell
mise run extension:kits
mise run test:extension-kits
```

`extension:kits` writes one module for each language into `_build/extension-kits/`: `release-notes-typescript.wasm` and `release-notes-scala.wasm`. The modules are not in the repository, because their bytes change with each version of a tool.

`test:extension-kits` runs the unit tests of each kit, builds the modules and runs the suite `tests/extension-kits-acceptance`. The suite loads each module through the host of Mission Control with the default limits. For each case it compares the reply with the expected reply as a JSON value, and reads the reply with the reader of Mission Control for that export. It also calls the cases through two instances in two orders, and the replies must be equal: an export is a function of its request.

The suite has one more module, from `tests/extension-kits-acceptance/guests/outline-only`: an extension that uses only the outline function of the TypeScript kit, with the outline handler of this example. Its module has the export `outline_v1` and no other export.

## Add a language or a case

A module of a new language gets the name `release-notes-<language>.wasm` in the same folder, and the suite runs each case for it with no change of a test. A new case is one new file in `cases/`.
