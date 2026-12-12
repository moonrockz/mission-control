---
title: Validate your first knowledge bundle
summary: Make a bundle of two documents, check it with mission-control kb validate, correct a finding, and read the JSONL form of the result.
order: 2
---
# Validate your first knowledge bundle

## Before you start

At the end of this tutorial, you have a knowledge bundle of two documents that
`mission-control kb validate` checks with no finding. You also know how to read
a finding and the JSONL form of a result.

You need:

- Linux, macOS or Windows.
- The `mission-control` command. [Getting started](../guides/getting-started.md#install-the-command)
  tells you how to install it.
- A text editor.

The tutorial starts in an empty folder. On Windows, type the commands in
PowerShell.

## Step 1: Make a bundle

A knowledge bundle is a folder of Markdown documents with a root document,
`index.md`. Make a folder for the tutorial and go into it. Then make the folder
of the bundle, `docs`, and a folder for the decisions:

```shell
mkdir notes
cd notes
mkdir docs
mkdir docs/decisions
```

Make the root document of the bundle, `docs/index.md`. Its front matter gives
the version of the format, and it has one entry for each document:

```markdown file=docs/index.md
---
okf_version: "0.3"
title: Design
description: Decisions of the team
---
* [Use YAML](/decisions/0001.md) - Use YAML for the configuration
```

Make one decision, `docs/decisions/0001.md`. Its link goes to a document that
does not exist:

```markdown file=docs/decisions/0001.md
---
type: Decision
title: Use YAML
description: Use YAML for the configuration
---
See [the intent](/intents/0009.md).
```

## Step 2: Check the bundle

```shell
mission-control kb validate docs
```

The command prints one finding and a summary. On Windows, the path has `\` in
place of `/`:

```text stdout
docs/decisions/0001.md:6: warn link-broken: the link to `/intents/0009.md` does not resolve
0 errors, 1 warnings, 0 info in 2 documents: the check passes
```

## Step 3: Read a finding

A finding has five parts:

| Part | In the finding | Meaning |
| --- | --- | --- |
| File | `docs/decisions/0001.md` | The document, from the folder in which you ran the command |
| Line | `6` | The line of the document |
| Severity | `warn` | `error`, `warn` or `info` |
| Rule | `link-broken` | The rule that found the problem |
| Message | the link to `/intents/0009.md` does not resolve | What is wrong |

A warning does not fail the check, so the command exits with 0. With
`--strict`, a warning fails the check, and the command exits with 1. Use
`--strict` in CI when a warning must stop a merge:

```shell exit=1
mission-control kb validate docs --strict
```

```text stdout
docs/decisions/0001.md:6: warn link-broken: the link to `/intents/0009.md` does not resolve
0 errors, 1 warnings, 0 info in 2 documents: the check fails
```

## Step 4: Correct the document

Change the link, so that it goes to the root document of the bundle:

```markdown file=docs/decisions/0001.md
---
type: Decision
title: Use YAML
description: Use YAML for the configuration
---
See [the root of the bundle](/index.md).
```

Check the bundle again, with `--strict`:

```shell
mission-control kb validate docs --strict
```

The check passes with no finding:

```text stdout
0 errors, 0 warnings, 0 info in 2 documents: the check passes
```

## Step 5: Read the JSONL form

Another tool reads the result more easily in the JSONL form: one JSON record on
each line. Make the link broken again, and ask for the JSONL form:

```markdown file=docs/decisions/0001.md
---
type: Decision
title: Use YAML
description: Use YAML for the configuration
---
See [the intent](/intents/0009.md).
```

```shell
mission-control kb validate docs --format jsonl
```

```text stdout
{"v":"0.1.0","finding":{"severity":"warn","rule":"link-broken","subject":"document","bundle":"docs","path":"/decisions/0001.md","line":6,"message":"the link to `/intents/0009.md` does not resolve"}}
{"v":"0.1.0","summary":{"errors":0,"warnings":1,"info":0,"fails":false,"checked":2}}
```

Each finding is a record with the key `finding`, and the last record has the
key `summary`. The path of a finding is the path in the bundle, with `/` on each
system. The key `v` is the version of the record schema.

## What you learned

- A knowledge bundle is a folder of Markdown documents with a root document,
  `index.md`.
- A finding has a file, a line, a severity, a rule and a message. A warning
  fails the check only with `--strict`.
- `--format jsonl` gives one JSON record for each finding and a summary for
  another tool.

## Next steps

- [Use the output in a pipeline](../guides/validate-knowledge.md#use-the-output-in-a-pipeline)
  gives the records and the exit codes for a pipeline.
- [Validate knowledge bundles](../guides/validate-knowledge.md) tells you how to
  add your own rules.
- [Where to start](start-here.md) gives the next pages for your work.
