---
name: domain-language
description: Keep the domain terms of a Mission Control conversation, proposal or diff in agreement with the project data dictionary in `.mission-control/dictionary/`. Compares each term with the dictionary, names each conflict, makes a vague word precise, and records a settled term at once with `mission-control dictionary`. Use when a conversation, a proposal, a design or a diff defines, changes or uses a domain term.
---

# Domain language

Use this skill to keep one vocabulary for the people and the agents of this
repository. The project data dictionary is the RDF files under
`.mission-control/dictionary/`. It is the single source of the domain terms:
the delivery model, the artifact kinds, the terms of the software factory and
the terms of the frameworks that Mission Control maps.

This file is the one method for every agent tool. The `domain-language` skill
wrappers in `.claude/skills/`, `.cursor/skills/`, `.gemini/skills/`,
`.github/skills/`, `.grok/skills/` and `.opencode/skills/` only point here.
Change the method here, not in a wrapper. The skill has no agent file, because
an agent uses it inside a conversation and does not start it with a new
context.

This repository has no `CONTEXT.md` and no ADR folder. When a different skill
or a habit from a different repository tells you to write a term or a decision
to such a file, the rules of this file and of `AGENTS.md` win.

## When to use it

- A user or a document uses a word for a thing of the domain, and you are not
  sure that the dictionary has that word with that meaning.
- A proposal, a design, a requirement or a guide defines or changes a term.
- A diff adds a type, a field, a command or a text with a new domain term.
- Two people, or two documents, use two words for one thing, or one word for
  two things.

## Words of the dictionary

| Word | Meaning |
| --- | --- |
| Preferred label | The label to use: the `skos:prefLabel` of a concept, or the `rdfs:label` of a class or a property |
| Non-preferred label | A `skos:altLabel` of a term. The audit reports it and names the preferred label |
| Deprecated term | A term with `owl:deprecated true`. The audit reports each of its labels, with its replacement |
| Artifact term of a framework | The name that a framework gives to a kind of artifact, such as `Delta spec` of OpenSpec. It is a preferred label in the scheme of that framework, with a mapping to an artifact kind |

## Method

Do these steps during the conversation or the work, not at its end.

### 1. Compare each term with the dictionary

Read the terms before you write a domain word in a document:

```console
moon run -q apps/cli -- dictionary show
moon run -q apps/cli -- dictionary show Stage
```

The first command lists each term with its kind and its IRI. The second shows
one term with its definition, its non-preferred labels and its file. `show`
finds a term by its preferred label, by a non-preferred label or by its IRI.

Name each conflict, and do not resolve it in silence. A conflict is one of
these:

- The word is a non-preferred label or a label of a deprecated term.
- The word is a preferred label, and the speaker gives it a different meaning.
- The word is not in the dictionary, and a term of the dictionary has that
  meaning.
- The word is not in the dictionary, and no term has that meaning.

Example: a user says `state` for the place where a work item is. The dictionary
has the term `Stage` for that place, and a `state` is also a state of an OKF
register. Say that the two meanings exist, and ask which one the user intends,
before you write the word in a document.

### 2. Make a vague word precise

A word such as "item", "step", "flow" or "thing" hides a decision. Ask what the
word names, and propose the term of the dictionary that fits. When two terms
can fit, give the difference between them in one sentence and ask the user to
select one.

### 3. Test the term with scenarios

Give the user concrete scenarios at the limits of the meaning, and ask if the
term applies. Examples for `Work item`:

- A change with a change folder moves through a workflow. Is it a work item?
- A wave of a campaign has no change folder. Is it a work item?
- A run is the record of the work on a change. Is the run a work item?

A scenario that the definition does not decide shows that the definition is
not complete. Correct the definition, and record the decision (see
[Where a decision goes](#where-a-decision-goes)).

### 4. Compare the term with the code and the requirements

Find the places that use the term: the types and the functions of the code, and
the requirements under `openspec/specs/`. When the definition and the code
disagree, show the place with `path:line` and ask the user to change the
definition or the code. Do not select one in silence.

Example: a user defines a work item as a thing with a change folder. The code
has a work item with no change folder. Show that place in the code and ask
which of the two is wrong.

## Record a settled term at once

When the user and you agree on a term, record it in the same turn. Do not wait
for the end of the conversation, because a conversation can stop before its
end, and a term that is only in a conversation is lost.

| Case | Command |
| --- | --- |
| A new term | `dictionary add LABEL --definition TEXT`, with `--alt LABEL` for each non-preferred label |
| A new term in one of the scheme files | Add `--file artifact-kinds.ttl` or a different file of the folder |
| A second word for a term that exists | `dictionary alias TERM LABEL` |
| A term that is wrong or old | `dictionary deprecate TERM --replaced-by OTHER`. Without `--replaced-by` when no term replaces it |

Example: the user and you agree that `Landing wave` is the term and that
"integration wave" is not preferred. When the dictionary does not have the
term, the first command records the term with its definition and the label.
When the dictionary has the term, the second command adds the label:

```console
moon run -q apps/cli -- dictionary add "Landing wave" --definition "A group of changes that land in one integration pull request." --alt "integration wave" --file software-factory.ttl
moon run -q apps/cli -- dictionary alias "Landing wave" "integration wave"
```

Each command prints the term, its IRI and the file that it changed.

Run `dictionary show LABEL` before `dictionary add LABEL`. A command refuses a
label that is a non-preferred label of a different term, and names that term.
`add` refuses a preferred label only when the target file already has it,
because two schemes can have the same preferred label, such as `Proposal` of
the artifact kinds and `Proposal` of OpenSpec. An `add` with no `--file` thus
makes a second term in `local.ttl` for a label that a scheme file has. When a
command refuses a label, decide with the user if the two terms are one term.
When two terms have the same preferred label, a write command asks for the IRI
of the term.

Rules for a write:

- `add` makes a SKOS concept. A class or a property of `delivery-model.ttl`
  needs a domain and a range, so a person writes it in the file. A new kind of
  `artifact-kinds.ttl` also needs the type `delivery:ArtifactKind`, which you
  add in the file after the command.
- After an edit by hand, run `dictionary format`. It writes each file in the
  canonical form, and it removes the comments of the file. Put a note in
  `skos:note` or `skos:scopeNote`, not in a comment.
- A command refuses a file that is not in the canonical form, and names
  `dictionary format`.
- Write each label and each definition in English. The commands give them the
  language `en`.
- `mise run test` runs the test of the dictionary. It fails for a load problem,
  for a file that is not in the canonical form, and for a label that breaks a
  rule below.

## Rules for the labels

The audit looks for a label as a part of a line. A label that breaks one of
these rules gives findings that are not true, or gives no finding:

1. A non-preferred label, and each label of a deprecated term, has two or more
   words. A label of one common word, such as "state", is in many correct
   lines.
2. A non-preferred label is not, without regard to letter case, a label of a
   different term.
3. A non-preferred label does not contain the preferred label of its term. The
   audit skips a line that has the preferred label, so it can never report
   "workflow stage" for the term `Stage`.

An abbreviation of one word, such as "PR", is not a non-preferred label. Put it
in `skos:hiddenLabel` in the file. The audit does not read hidden labels.

A term of a framework is not a non-preferred label of a term of this project.
"Delta spec" is the preferred label of a term of OpenSpec, with a mapping to
the artifact kind `Requirements specification`. Text about the kind of artifact
uses "requirements specification", and text about the OpenSpec file can use
"delta spec".

## Audit a document

Before you finish a guide, a skill or a requirement, audit it:

```console
moon run -q apps/cli -- dictionary audit docs/guides AGENTS.md
```

A relative path is from the workspace root, which is the working directory or
the folder of `--root`. The command reads the Markdown files of each path and
prints one line for each finding, with the file, the line number, the label
and the term to use. It exits with 1 when it has a finding.

The audit is a substring search, so it also finds a label inside a longer word,
a code block or a file name. Read each finding before you change the text.

## Where a decision goes

| Thing | Place |
| --- | --- |
| A term, its definition and its labels | The project data dictionary, with the commands above |
| A decision between two meanings, and its reason | The `design.md` of the OpenSpec change that does the work |
| A rule about how the repository uses terms | `AGENTS.md` or this file |

Do not make an ADR file, and do not make a `CONTEXT.md` file. When no OpenSpec
change is open for the work, tell the user that the decision needs one, and
record the term in the dictionary now.

## Run the command

In this repository, run the command from source:

```console
moon run -q apps/cli -- dictionary <command>
```

An installed binary has the same commands as `mission-control dictionary
<command>`. Each command has `--help`, `--root FOLDER` and `--format
text|jsonl`. The commands run on Linux, macOS and Windows, and they start no
server.
