# Proposal

## Why

The repository has no agreed vocabulary. `CONTEXT.md` has two headings and no term. The guidance, the requirements and the code use different words for one thing, and one word for two things. Example: `openspec/specs/app/workspace-shell/spec.md` says "workflow items" and "stage", the delivery model of the campaign `delivery-visibility` says "work item" and "stage", and the OKF library says "state" for the same place in a register.

Mission Control already has a place for a vocabulary: the Data Dictionary, which loads RDF files from `.mission-control/dictionary/` and audits prose for terms that are not preferred. This repository does not use it, and an agent has no command that records a term or audits a file without a server. The changes of the campaign `delivery-visibility` need the terms of the delivery model before they write code, so the vocabulary comes first.

## What Changes

- Make the project data dictionary the single source of the domain vocabulary of this repository:
  - Add dictionary files under `.mission-control/dictionary/`: the delivery model (`delivery-model.ttl`), the artifact kinds (`artifact-kinds.ttl`), the terms of the software factory (`software-factory.ttl`), and one mapping scheme for each of the frameworks OpenSpec, BMAD, LID and Spec Kit (`frameworks/<id>.ttl`).
  - Delete `CONTEXT.md`. The table of parts in `SOFTWARE_FACTORY.md` then points to `.mission-control/dictionary/`, and `AGENTS.md` states that this repository has no `CONTEXT.md` and that a term goes to the dictionary.
- Add the command group `mission-control dictionary` with the commands `show`, `add`, `alias`, `deprecate`, `audit` and `format`. The group runs without a server, on Linux, macOS and Windows.
  - `add` adds a SKOS concept, `alias` adds a non-preferred label, and `deprecate` marks a term as deprecated with its replacement. Each write gives a Turtle file that is valid and in one canonical form.
  - `audit` scans Markdown files for deprecated terms and non-preferred labels, and names the preferred term, the file and the line. A path of an audit is from the workspace root, and the audit reads no file outside it.
  - `format` writes a dictionary file in the canonical form. The owner asked for the first five commands. This command is an addition: the classes and the mappings are written by hand, and a write command refuses a file that is not in the canonical form, because a rewrite removes its comments.
- Give the Prose Term Audit of the server and the audit of the command one function. A deprecated term gets its replacement from `dcterms:isReplacedBy`.
- Add the repository skill `domain-language` at `.agents/skills/domain-language/SKILL.md`, with a wrapper for each tool and a row in the table `Read on demand` of `AGENTS.md`.
- Add one item to the checklist of `.agents/skills/code-review/SKILL.md`: a diff that introduces a domain term adds the term to the dictionary.
- Add the draft factory check `checks/drafts/term-audit/`, which runs the audit on the guidance.

Out of scope:

- The skill of a user outside the repository. The orchestrator of the campaign edits it after the merge.
- The delivery of the skill and of the dictionary files to other repositories through `mission-control-tools`.
- Code for the delivery model. This change records the terms. The other changes of the campaign add the types and the views.
- A change to the web UI. The Data Dictionary view shows the new files with the functions that it has.
- A rename of a word in the guidance, the requirements or the code. The trial of the draft check gives the list, and a later change makes the renames.
- The promotion of the draft check to the baseline.
- Support of `kb validate` for Windows.

## Capabilities

### New Capabilities

- `cli/dictionary`: the commands `mission-control dictionary show`, `add`, `alias`, `deprecate`, `audit` and `format`, their workspace root, their writes and their exit codes.
- `tooling/domain-language`: the project data dictionary as the source of the vocabulary of this repository, the form and the contents of its files, the skill `domain-language` with its wrappers, the rule for a new term in a code review, and the draft check `term-audit`.

### Modified Capabilities

- `app/data-dictionary`: the Prose Term Audit takes the replacement of a deprecated term from `dcterms:isReplacedBy`, and the server and the command use one audit function.
- `rdf/core`: the library gives the prefix declarations of a Turtle document, gives the same text for the same triples and prefixes (declarations in the order of the list, statements in the order of their characters with `rdf:type` first, a repeated triple one time, the booleans `true` and `false` as words, an `xsd:string` literal as a plain literal), refuses a blank node label that Turtle cannot write, and projects the replacement of a term.
- `cli/jsonl-output`: the record types `dictionary.term`, `dictionary.write`, `dictionary.finding`, `dictionary.audit` and `dictionary.problem`, in the requirement `Record types`. The requirement `Document fields` now applies to a document of a knowledge bundle only.
- `contracts/commands`: the command tree has the noun `dictionary`. The text of the requirement `Command tree` also gets the noun `agent` and the command `token`, which the code already has.

## Tracking

Beads tracks the implementation tasks. Make the issue of the change with `bd` when the work starts, and link it here. The issue of the campaign is https://github.com/moonrockz/mission-control/issues/141.

## Impact

- Published modules: `moonrockz/rdf`, `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server` and `moonrockz/mission-control-cli`.
- Code: `pkgs/rdf` (prefix declarations, the order and the literals of the Turtle text, replacement of a term), `pkgs/contracts` (the noun `dictionary`), `pkgs/server/core` (the audit function, the edits of a dictionary file), `apps/cli` (requests, commands, records, schemas, the file port of the shell).
- Data: new files under `.mission-control/dictionary/`, and a line in `.gitattributes` that gives them LF line ends on each system.
- Guidance: `AGENTS.md`, `SOFTWARE_FACTORY.md`, `.agents/skills/code-review/SKILL.md`, the new skill and its six wrappers, `apps/cli/README.md`, `docs/guides/`.
- Checks: `checks/drafts/term-audit/`, and tests under `tests/cli-acceptance/`, `tests/cli-laws/`, `tests/rdf-acceptance/`, `tests/rdf-laws/` and `tests/server-laws/`.
- Generated files: `pkgs/server/ui/bundle.mbt`, because the web UI uses `pkgs/contracts`.
- The change `add-ci-optimized-campaign-flow` said that a later change adds the terms of its flow to the dictionary. This change adds them, by a decision of the owner, and the orchestrator removed that line from the other change on the integration branch.
- **BREAKING** for `moonrockz/rdf`: the constructor of `BlankNodeId` refuses a label that starts with `-`. `serialize_turtle` gives a different text for the same triples: the prefix declarations are in the order of its list of prefixes, the subjects, the predicates and the objects are in the order of their characters and not of their length, with `rdf:type` first, an `xsd:boolean` literal with the text `true` or `false` is a word, and an `xsd:string` literal is the plain literal with its text. A caller that compares the text with a stored text must write the stored text again. No stored data changes its meaning.
- When Mission Control opens this repository as a workspace, the Data Dictionary view shows the new terms, and the Prose Term Audit reports the non-preferred labels in the live OpenSpec changes.
