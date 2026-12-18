---
title: Record and audit domain terms
summary: Keep the terms of a project in its data dictionary with mission-control dictionary, and find the Markdown lines that use a label that is not preferred.
order: 11
---
# Record and audit domain terms

A project works better when one thing has one name. The data dictionary of a
workspace holds those names: each term has a preferred label, a definition and
the labels that people should stop using. `mission-control dictionary` reads
and changes the dictionary, and checks your Markdown files against it.

The commands start no server. They run on Linux, macOS and Windows.

## Before you start

- You have the `mission-control` command. See [Getting started](getting-started.md).
- You are in the **workspace root**, the folder that holds
  `.mission-control/dictionary/` (the first `add --root` creates it).
  From a different folder, add `--root FOLDER` to each command.

The dictionary is a set of Turtle files in `.mission-control/dictionary/`.
Commit them with the project, so each person and each agent reads the same
terms.

> [!IMPORTANT]
> The commands do not search the folders above the working directory. In a
> subfolder such as `docs/`, a command stops with exit code 2 and a message
> that names `--root`.

## Use a shared vocabulary

Your team can share terms across projects. For example, a MoonBit service
and a Scala library can use the same definition of **Reviewer**.

1. Get the `standards` folder from a trusted Mission Control revision that
   includes `moonrockz/governance@0.2.0`. Put it
   beside your project. Use a version of `mission-control-tools` that lists
   `standards` in its help. In the project root, run these commands.

   ```shell
   mission-control-tools standards inspect ../standards/governance
   mission-control-tools standards install --selection ../standards
   mission-control-tools standards check
   ```

   Compare the digest from `inspect` with the one your team approved before
   you install. If your team already committed the lock and snapshots, run
   `mission-control-tools standards install` without a selection instead.
   This works offline.

2. Read the shared definition by its full identifier.

   ```shell
   mission-control dictionary show "https://moonrockz.github.io/standards/governance#reviewer"
   ```

   Look for `moonrockz/governance@0.2.0 from governance (standards bundle)`
   on the source line. This reviewer examines a specific document at a
   workflow stage or step. A request for review alone gives no approval rights.

3. Keep your own definitions in the local dictionary. The shared files are
   read-only. If a local term and an installed standards term share the same
   label with distinct IRIs, `mission-control dictionary show` reports a
   non-fatal `Ambiguity:` notice on standard error while still exiting 0 (and
   `dictionary add` / `dictionary format` continue to work).
4. Resolve each ambiguity in your local Turtle file without deleting local
   concepts or renaming their IRIs:
   - Use `skos:exactMatch` when your local term has the same meaning as the
     standards concept.
   - Use `owl:differentFrom` when your local term is intentionally distinct
     (for example, a local workflow role beside a governance review role).
   - Re-run `mission-control dictionary format` and
     `mission-control dictionary show` to confirm no `Ambiguity:` notice
     remains. See [Migrate trial dictionary terms](product-layout.md#migrate-trial-dictionary-terms)
     for step-by-step migration and rollback instructions.

### Upgrade Moonrockz identifiers

Use `https://moonrockz.github.io/` for Moonrockz schemas, knowledge and
IRIs. Governance, the DRY trial and the suite artifact catalog each use
`0.2.0`. Keep these catalogs on `0.x.0` while their contracts evolve.
Earlier snapshots of governance and the artifact catalog had higher version
numbers, so select the version explicitly.

Review the new selection and digest, then run
`mission-control-tools standards update --selection FOLDER` with the folder
containing the selection for your catalog. Commit the updated lock and
snapshot. If your terms already use the GitHub Pages prefix, their IRIs
stay the same.

If you use the original domain, keep the path and fragment of each term
when changing the prefix. Update local references in the same change, including
`skos:exactMatch` and `owl:differentFrom` mappings. Run
`mission-control-tools standards check` and look up each mapped term by its
new IRI. Keep the original identifiers in historical evidence.

### Review and assurance terms in this repository

In this repository, `.mission-control/dictionary/local.ttl` defines five
workspace-level terms alongside the installed standards vocabulary:
**Assurance tier**, **Product capability**, **Review request**,
**Participation rule**, and **Finding exception**. See
[Configure work sources, capabilities, and risk policies](capabilities-and-policy.md#configure-review-routing-and-approvals)
for how they appear in configuration and the web UI.

## Record a term

1. Add the term with its definition. `--alt` gives a label that people use now
   and should not use. You can give `--alt` more than one time.

   ```shell
   mission-control dictionary add "Release train" --definition "A group of changes that go out together." --alt "ship train" --root .
   ```

   ```text
   added  Release train  <https://mission-control.local/dict/release-train>  .mission-control/dictionary/local.ttl
   ```

2. Read the term back. A preferred label, a non-preferred label or the IRI
   finds it, in each letter case.

   ```shell
   mission-control dictionary show "ship train"
   ```

   ```text
   Release train  <https://mission-control.local/dict/release-train>
     kind: concept
     state: current
     non-preferred labels: ship train
     definition: A group of changes that go out together.
     source: .mission-control/dictionary/local.ttl (local dictionary folder)
   ```

   The command also prints the Turtle text of the term.

The first `add` of a workspace needs `--root`, because the command then makes
the folder `.mission-control/dictionary/`. Later commands in the workspace
root do not need it.

`mission-control dictionary show` with no term lists each term with its kind,
its state and its IRI.

### Change a term later

| You want to | Command |
| --- | --- |
| Add one more label that is not preferred | `mission-control dictionary alias "Release train" "deploy train"` |
| Retire a term and name its replacement | `mission-control dictionary deprecate "Sprint" --replaced-by "Iteration"` |
| Retire a term that has no replacement | `mission-control dictionary deprecate "Sprint"` |
| Put a term in a file of its own | `mission-control dictionary add "Runbook" --definition "The steps of an operation." --file kinds/operations.ttl` |

Run `show LABEL` before `add LABEL`. A command refuses a label that is a
non-preferred label of a different term, and it names that term:

```text
mission-control: 'ship train' is a label of the term 'Release train' <https://mission-control.local/dict/release-train>
```

## Audit a file or a folder

Give the audit one or more Markdown files or folders. It reads each `.md` file
below a folder.

```shell
mission-control dictionary audit docs/guide.md
```

```text
docs/guide.md:3: 'ship train' is a non-preferred label. Use 'Release train'.
1 finding in 1 file
```

Each finding starts with the file and the line number, so an editor or a CI
log can open the line.

> [!NOTE]
> A relative path is from the workspace root, not from the working directory.
> `mission-control dictionary audit docs --root /code/app` reads
> `/code/app/docs` in each folder where you run it.

### What the audit reports

| The line has | Result |
| --- | --- |
| A non-preferred label of a term | A finding that names the preferred label |
| The label of a deprecated term | A finding that names the replacement, when the term has one |
| A non-preferred label and the preferred label of the same term | No finding, because the line explains the term |

The audit does not use letter case. It looks for the text of a label, so it
also finds a label inside a code block, a link or a longer word. Read a
finding before you change the line.

Below a folder, the audit skips hidden entries and the folders
`node_modules`, `_build` and `target`.

## Edit a file by hand

You can edit a dictionary file in an editor, for example to add a class or a
mapping to a different vocabulary. The commands write each file in one fixed
text form, the canonical form, so that a change of one term changes only the
lines of that term. After an edit by hand, put the file back in that form:

```shell
mission-control dictionary format
```

Pass one or more file paths (`mission-control dictionary format [FILE...]`) to
format or check specific dictionary files instead of the whole folder.

```text
formatted  .mission-control/dictionary/local.ttl
```

> [!WARNING]
> `format` removes each comment of a Turtle file, because a comment is not a
> statement. Put a note about a term in the dictionary as a `skos:note`
> statement.

`add`, `alias` and `deprecate` stop when a file is not in the canonical form,
and the message names `mission-control dictionary format`. In CI,
`mission-control dictionary format --check` changes no file and exits with 1
when a file is not in the canonical form.

The canonical form has LF line ends, so `format --check` also names a file
with CRLF line ends. Git on Windows can write CRLF line ends at a checkout.
Add this line to `.gitattributes` to keep LF line ends on each system:

```text
.mission-control/dictionary/** text eol=lf
```

## Options and exit codes

| Option | Commands | Use |
| --- | --- | --- |
| `--root FOLDER` | all | The workspace root. The default is the working directory. |
| `--format text\|jsonl` | all | `jsonl` writes one JSON record on each line of standard output. |
| `--definition TEXT` | `add` | The definition of the new term. Necessary. |
| `--alt LABEL` | `add` | A non-preferred label. You can repeat it. |
| `--file PATH` | `add` | A Turtle file in the dictionary folder. The default is `local.ttl`. |
| `--iri IRI` | `add` | The IRI of the new term, in place of the IRI that the command makes. |
| `--replaced-by TERM` | `deprecate` | The term that replaces the deprecated term. |
| `--intrinsic` | `show` | Also list the terms that Mission Control has built in. |
| `--check` | `format` | Change no file. Name each file that is not in the canonical form. |

| Exit code | Meaning |
| --- | --- |
| 0 | The command did its work. An audit read one or more files and has no finding. |
| 1 | An audit has a finding or read no Markdown file, `format --check` named a file, a dictionary file has a problem, or a change was refused. |
| 2 | A usage error: an unknown option, a path that does not exist or is outside the workspace root, or a folder with no dictionary. |

## Read the results in a script

With `--format jsonl`, each line of standard output is one record. Messages
for people go to standard error.

```shell
mission-control dictionary audit docs --format jsonl
```

```json
{"v":"0.1.0","dictionary.finding":{"file":"docs/guide.md","line":3,"label":"ship train","kind":"NonPreferred","iri":"https://mission-control.local/dict/release-train","excerpt":"A ship train is late.","preferred":"Release train","preferred_iri":"https://mission-control.local/dict/release-train"}}
{"v":"0.1.0","dictionary.audit":{"files":1,"findings":1}}
```

For example, `jq` keeps the findings and prints one line for each:

```shell
mission-control dictionary audit docs --format jsonl | jq -r 'select(."dictionary.finding") | ."dictionary.finding" | "\(.file):\(.line) \(.label)"'
```

| Record | Command | Content |
| --- | --- | --- |
| `dictionary.term` | `show` | One term: its IRI, labels, kind, definition and file |
| `dictionary.write` | `add`, `alias`, `deprecate`, `format` | One change of a file, or the fact that nothing changed |
| `dictionary.finding` | `audit` | One line with a label that is not preferred: the file, the line, the label, the text of the line and the preferred term |
| `dictionary.audit` | `audit` | The number of files and of findings; the last line of an audit |
| `dictionary.problem` | all | A dictionary file or an entry that the command did not read |
| `error` | all | The reason of a failure with exit code 1; the last line |

The [record schemas](../../apps/cli/schemas/README.md) describe each field.

## Next steps

- [Validate knowledge bundles](validate-knowledge.md) checks the structure of
  your documents with rules.
- [Intrinsic concepts in Data Dictionary](workspace-checks.md#intrinsic-concepts-in-data-dictionary) shows the same dictionary in the browser.
