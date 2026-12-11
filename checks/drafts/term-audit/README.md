# Term audit

Measures how much of the guidance of a workspace uses the preferred terms of
its data dictionary. The check runs `mission-control dictionary audit` from the
source of this repository, in the `jsonl` format, and prints each finding and
the number of findings for each term.

It audits the paths `SOFTWARE_FACTORY.md`, `AGENTS.md`, `.agents/skills`,
`docs/guides` and `openspec/specs` of the workspace root, and gives the command
only the paths that exist. The workspace root is the working directory, or the
folder of `--root`.

Run from the repository root:

```shell
mise run checks -- draft term-audit                                  # tests, then this repository
moonx checks/drafts/term-audit/check.mbtx                             # this repository
moonx checks/drafts/term-audit/check.mbtx --root <folder>             # a different workspace root
```

| Result | Exit code |
| --- | --- |
| No finding | 0 |
| A finding, a failure of the command, or a folder with none of the paths | 1 |
| An argument that the check does not know, or `--root` with no folder | 2 |

The check is a draft. `mise run validate` does not run it. It exits with 1 while
the repository has findings, which is correct for a trial.

## Limits

The audit is the Prose Term Audit of the server, so the check has its limits:

- It looks for a label as a part of a line, without regard to the case of
  ASCII letters. It also finds a label inside a longer word, a code block, a
  link or a file name.
- It reports a non-preferred label only when the line does not also have the
  preferred label of the term. A line with both gives no finding.
- It reads Markdown files only, and it skips hidden folders, `node_modules`,
  `_build` and `target` below a path.
- It cannot find a word that the dictionary does not have. A new word for a
  term of the dictionary gives no finding until the dictionary has it as a
  non-preferred label.

The first run builds the command from source, which takes more time than a
later run.

## Fixtures

`fixtures/term_audit.feature` tests the arguments, the choice of the paths and
the reading of the records, with texts. Two tests run the check through the
real command on the workspace roots `fixtures/with-finding/` and
`fixtures/clean/`. Each root has its own dictionary, a `SOFTWARE_FACTORY.md`
and a `docs/guides/flow.md`. A fixture has no `AGENTS.md`, because some agents
read each `AGENTS.md` of a folder tree as instructions.

## Trial

One run on this repository, with `mise run checks -- draft term-audit`.

| Fact | Value |
| --- | --- |
| Commit | `711f56f8` of the branch `campaign/delivery-visibility/add-project-domain-language` |
| Time | 2026-12-10 15:33 UTC, on Windows 11 |
| Duration | 27 seconds for the format check, the tests and the audit, with the command already built |
| Files | 143 Markdown files |
| Findings | 9 |
| Exit code | 1 |

Findings for each term:

| Preferred term | Label in the text | Findings |
| --- | --- | --- |
| Work item | `workflow item` | 9 |

No finding names `Stage`: the audited files have no line with
`workflow state` or `workflow node`.

The run has fewer than 20 findings, so the table has each of them. A finding
is true when the line names the thing that the dictionary names with the
preferred term.

| File | Line | Text | True |
| --- | --- | --- | --- |
| `openspec/specs/app/workspace-shell/spec.md` | 13 | "selects a workflow item" | yes |
| `openspec/specs/app/workspace-shell/spec.md` | 52 | "group workflow items by stage" | yes |
| `openspec/specs/app/workspace-shell/spec.md` | 67 | "to the active workflow item" | yes |
| `openspec/specs/app/workspace-shell/spec.md` | 81 | "Review follows the selected workflow item" | yes |
| `openspec/specs/app/workspace-shell/spec.md` | 82 | "selects a different workflow item" | yes |
| `openspec/specs/app/workspace-shell/spec.md` | 83 | "belong to that selected workflow item" | yes |
| `openspec/specs/app/workspace-shell/spec.md` | 151 | "active workflow item context" | yes |
| `openspec/specs/app/workspace-shell/spec.md` | 159 | "the active workflow item context" | yes |
| `openspec/specs/intent/canonical-model/spec.md` | 5 | "unifying workflow items" | yes |

Result: 9 of 9 findings are true, and 0 are false. No finding is in a code
block, a link, a file name or a longer word. The trial does not correct the
two files, because they are requirements of other capabilities.

One run with 9 findings of one label does not show the rate of false findings
of the audit. The limits above stay possible, and the check stays a draft.
