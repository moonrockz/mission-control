# cli/dictionary Specification

## Purpose

Let a user, a script or an agent read the Data Dictionary of a workspace, record a term in it, and audit Markdown files against it from the command line, without a server. The commands are `show`, `add`, `alias`, `deprecate`, `audit` and `format`. The command group reads the same dictionary sources as the server and gives the same audit findings.

```console
$ mission-control dictionary add "Stage" --definition "A place where a work item is." --alt "workflow state"
added  Stage  <https://mission-control.local/dict/stage>  .mission-control/dictionary/local.ttl
$ mission-control dictionary audit docs/guides
docs/guides/web-ui.md:41: 'workflow state' is a non-preferred label. Use 'Stage'.
1 finding in 12 files
$ echo $?
1
```

The words of this capability:

- The workspace root is the folder that `--root` names, or the working directory. Its folder `.mission-control/dictionary` is the local dictionary folder.
- A term is a concept, a class or a property of a dictionary file. `TERM` in a command matches a term when it is the IRI of the term, or when it is, without regard to letter case, the preferred label or a non-preferred label of the term.
- A non-preferred label is a `skos:altLabel` of a term.
- The namespace of a concept scheme is the IRI of the scheme to its last `#`, or to its last `/` when it has no `#`, with that character.
- The slug of a label is its letters and digits in lower case, with one `-` between the groups, and a maximum of 64 characters.
- The canonical form is the Turtle text that the command writes for a set of statements and prefix declarations. It is the same text on each system.

## Requirements

### Requirement: Dictionary commands without a server
WHEN a user runs a command of `mission-control dictionary`, the command SHALL read and write the dictionary files on the disk, SHALL start no server and SHALL connect to no server. The command SHALL run on Linux, on macOS and on Windows.

#### Scenario: No server
- **WHEN** no instance of Mission Control runs and a user runs `mission-control dictionary show` in a workspace with a local dictionary
- **THEN** the command prints the terms, exits with 0, and no server runs after the command

#### Scenario: Windows
- **WHEN** a user runs `mission-control dictionary show` on Windows in a folder that has `.mission-control\dictionary\terms.ttl`
- **THEN** the command prints the terms of `terms.ttl` and exits with 0

### Requirement: Workspace root of the dictionary commands
WHEN a user gives `--root FOLDER`, the command SHALL use that folder as the workspace root. WHEN a user gives no `--root`, the command SHALL use the working directory. IF the workspace root has no folder `.mission-control/dictionary`, THEN the command SHALL print a message that names `--root` and SHALL exit with 2, unless the command is `add` with `--root`, which makes the folder.

#### Scenario: Command at the root
- **WHEN** `/code/app/.mission-control/dictionary` exists and a user runs `mission-control dictionary show` in `/code/app`
- **THEN** the command shows the dictionary of `/code/app`

#### Scenario: Command in a subfolder
- **WHEN** `/code/app/.mission-control/dictionary` exists, `/code/app/docs` has no folder `.mission-control`, and a user runs `mission-control dictionary show` in `/code/app/docs`
- **THEN** the command does not search the folders above, prints a message that names `--root`, and exits with 2

#### Scenario: First term of a workspace
- **WHEN** `/code/app` has no folder `.mission-control` and a user runs `mission-control dictionary add "Stage" --definition "A place where a work item is." --root /code/app`
- **THEN** the command makes `/code/app/.mission-control/dictionary/local.ttl` with the concept and exits with 0

#### Scenario: First term without the option
- **WHEN** the working directory has no folder `.mission-control` and a user runs `mission-control dictionary add "Stage" --definition "A place where a work item is."`
- **THEN** the command makes no folder, prints a message that names `--root`, and exits with 2

### Requirement: Sources of the dictionary commands
WHEN a dictionary command loads the dictionary of a workspace root, the command SHALL load the sources that the server loads for `list_workspace_dictionary` of that folder: the local dictionary folder, the mounted dictionary sources of the configuration files, the knowledge bundles and the intrinsic vocabulary. The command SHALL apply the limits and the containment rules of `app/data-dictionary` to these sources.

#### Scenario: Same terms as the server
- **WHEN** a workspace has `.mission-control/dictionary/terms.ttl` and the user configuration mounts the dictionary folder `/org/glossary`
- **THEN** `mission-control dictionary show --intrinsic --format jsonl` gives one record for each term that `list_workspace_dictionary` gives for that workspace, with the same IRI and the same label

#### Scenario: File that links out of the workspace
- **WHEN** `.mission-control/dictionary/external.ttl` is a symbolic link to a file outside the workspace root
- **THEN** the command loads no term from it and reports a problem that names `external.ttl`

### Requirement: Problems of the dictionary files
IF the load of the dictionary gives a problem, such as a file with a syntax error, THEN a command that reads SHALL write the results that it has, SHALL write each problem with the path of its file to standard error, or as a `dictionary.problem` record in the `jsonl` format, and SHALL exit with 1. IF the load gives a problem, THEN a command that writes SHALL change no file, SHALL write each problem, and SHALL exit with 1.

#### Scenario: Syntax error in one file
- **WHEN** `good.ttl` is valid, `bad.ttl` has a statement without its `.`, and a user runs `mission-control dictionary show`
- **THEN** the command prints the terms of `good.ttl` and a problem that names `bad.ttl` and its line, and exits with 1

#### Scenario: No write with a problem
- **WHEN** `bad.ttl` has a syntax error and a user runs `mission-control dictionary add "Gate" --definition "A check on a transition."`
- **THEN** the command changes no file, prints the problem and exits with 1

### Requirement: Failures of the dictionary commands
IF a dictionary command exits with 1 for a reason other than the findings of an audit or the result of `format --check`, THEN the command SHALL write a message with the reason to standard error. WHEN the format is `jsonl`, the command SHALL also write an `error` record with the reason as the last line of standard output.

#### Scenario: Term that does not match
- **WHEN** a user runs `mission-control dictionary alias "No Such Term" "other name" --format jsonl`
- **THEN** the last line of standard output is an `error` record whose message names `No Such Term`, and the command exits with 1

#### Scenario: Audit with findings
- **WHEN** an audit in the `jsonl` format has two findings and no failure
- **THEN** the last line of standard output is the `dictionary.audit` record, standard output has no `error` record, and the command exits with 1

### Requirement: Show command
WHEN a user runs `mission-control dictionary show` with no term, the command SHALL print one row for each term that is not in the intrinsic vocabulary, with its preferred label, its kind, its deprecation state and its IRI, in the order of the labels. WHEN the user gives `--intrinsic`, the command SHALL also print the terms of the intrinsic vocabulary.

#### Scenario: List of the terms
- **WHEN** the local dictionary has the concept `Stage` and the class `Gate`, and a user runs `mission-control dictionary show`
- **THEN** the output has the rows `Gate` with the kind `class` and `Stage` with the kind `concept`, in this order, and no row for `Product` of the intrinsic vocabulary

#### Scenario: Intrinsic vocabulary on request
- **WHEN** a user runs `mission-control dictionary show --intrinsic`
- **THEN** the output also has the row `Product` of the intrinsic vocabulary

### Requirement: Show of one term
WHEN a user runs `mission-control dictionary show TERM`, the command SHALL print, for each term that `TERM` matches, its preferred label, its non-preferred labels, its kind, its definition, its deprecation state, its replacement, its source and its Turtle text. IF `TERM` matches no term, THEN the command SHALL print a message that names `TERM` and SHALL exit with 1.

#### Scenario: Term by a non-preferred label
- **WHEN** the term `Stage` has the non-preferred label `workflow state` and a user runs `mission-control dictionary show "Workflow State"`
- **THEN** the command prints the term `Stage` with its definition and its labels

#### Scenario: One label in two schemes
- **WHEN** the scheme of the artifact kinds and the scheme of a framework each have a concept with the preferred label `Proposal`, and a user runs `mission-control dictionary show Proposal`
- **THEN** the command prints the two terms, each with its IRI, and exits with 0

#### Scenario: Unknown term
- **WHEN** a user runs `mission-control dictionary show "No Such Term"`
- **THEN** the command prints a message that names `No Such Term` and exits with 1

### Requirement: Add command
WHEN a user runs `mission-control dictionary add LABEL --definition TEXT`, the command SHALL add a SKOS concept with that preferred label and that definition, in English, to the target file, and SHALL add each `--alt LABEL` as a non-preferred label of the concept. IF the label, the definition or a non-preferred label is blank, THEN the command SHALL print a usage message and SHALL exit with 2.

#### Scenario: New concept
- **WHEN** a user runs `mission-control dictionary add "Stage" --definition "A place where a work item is." --alt "workflow state"`
- **THEN** `local.ttl` has a `skos:Concept` with the preferred label `Stage`, the definition and the non-preferred label `workflow state`, each with the language `en`, and the command exits with 0

#### Scenario: Blank definition
- **WHEN** a user runs `mission-control dictionary add "Stage" --definition " "`
- **THEN** the command changes no file, prints a usage message and exits with 2

### Requirement: Text of a dictionary command
WHEN a `dictionary` command reads a term, a label, a definition, an IRI or a path from its arguments, the command SHALL remove the space at the start and at the end of that text. IF the text is then blank, THEN the command SHALL print a usage message, SHALL change no file and SHALL exit with 2.

#### Scenario: Blank label of an alias
- **WHEN** a user runs `mission-control dictionary alias Stage " "`
- **THEN** the command changes no file, prints a usage message that names `LABEL`, and exits with 2

#### Scenario: Blank replacement
- **WHEN** a user runs `mission-control dictionary deprecate Stage --replaced-by ""`
- **THEN** the command changes no file, prints a usage message that names `--replaced-by`, and exits with 2

#### Scenario: Space at the ends of a label
- **WHEN** a user runs `mission-control dictionary add " Stage " --definition " A place. "`
- **THEN** the new concept has the preferred label `Stage` and the definition `A place.`

### Requirement: Target file of the add command
WHEN a user gives `--file PATH` to `add`, the command SHALL write the Turtle file at that path in the local dictionary folder. WHEN the user gives no `--file`, the command SHALL write `local.ttl`. IF the path of `--file`, or a `FILE` of `format`, is absolute, has a `.` or `..` segment, a `\` or a `:`, or does not end in `.ttl`, THEN the command SHALL print a usage message that names the path and SHALL exit with 2.

#### Scenario: File in a subfolder
- **WHEN** a user runs `mission-control dictionary add "Runbook" --definition "The steps of an operation." --file kinds/operations.ttl`
- **THEN** the command writes `.mission-control/dictionary/kinds/operations.ttl` and makes the folder `kinds` when it does not exist

#### Scenario: Path that leaves the folder
- **WHEN** a user gives `--file ../../notes.ttl`
- **THEN** the command changes no file, prints a usage message that names the path and exits with 2

#### Scenario: File that is not Turtle
- **WHEN** a user gives `--file terms.rdf`
- **THEN** the command changes no file, prints a usage message that names `terms.rdf` and exits with 2

### Requirement: IRI of a new concept
WHEN the user gives `--iri IRI` to `add`, the command SHALL use that IRI for the concept. WHEN the user gives no `--iri` and the target file has exactly one `skos:ConceptScheme`, the command SHALL make the IRI from the namespace of that scheme and the slug of the label, and SHALL add the concept to the scheme with `skos:inScheme`. WHEN the target file has no scheme or more than one, the command SHALL make the IRI from `https://mission-control.local/dict/` and the slug.

#### Scenario: Concept in the local file
- **WHEN** `local.ttl` has no concept scheme and a user adds the label `Work item`
- **THEN** the concept has the IRI `https://mission-control.local/dict/work-item`

#### Scenario: Concept in a scheme
- **WHEN** `artifact-kinds.ttl` has the one scheme `https://mission-control.local/ns/artifact-kind#scheme` and a user adds the label `Wave plan` with `--file artifact-kinds.ttl`
- **THEN** the concept has the IRI `https://mission-control.local/ns/artifact-kind#wave-plan` and the statement `skos:inScheme` with that scheme

### Requirement: IRI that is taken
IF the IRI that `add` makes from a slug is the subject of a statement of the dictionary, THEN the command SHALL add `-2` to the slug, then `-3`, and so on, until the IRI is free. IF the IRI of `--iri` is not an absolute IRI or is the subject of a statement of the dictionary, THEN the command SHALL write no file, SHALL print a message that names the IRI, and SHALL exit with 1.

#### Scenario: Two labels with one slug
- **WHEN** the local file has the concept `C++` with the IRI `https://mission-control.local/dict/c` and a user adds the label `C#`
- **THEN** the new concept has the IRI `https://mission-control.local/dict/c-2`

#### Scenario: Given IRI that exists
- **WHEN** a user gives `--iri https://mission-control.local/dict/stage` and that IRI has statements
- **THEN** the command changes no file, prints a message that names the IRI and exits with 1

### Requirement: Label that is taken
IF a label that `add` or `alias` gives is, without regard to letter case, a non-preferred label of a different term, or IF a non-preferred label that the command gives is a preferred label of a different term, or IF the preferred label of `add` is a label of a different term of the target file, THEN the command SHALL write no file, SHALL print a message that names that term, and SHALL exit with 1. The command SHALL NOT apply this rule to the terms of the intrinsic vocabulary.

#### Scenario: Concept that exists
- **WHEN** `local.ttl` has the concept `Stage` and a user runs `mission-control dictionary add "stage" --definition "A second definition."`
- **THEN** the command changes no file, prints a message that names the IRI of `Stage`, and exits with 1

#### Scenario: Non-preferred label that is a preferred label
- **WHEN** the dictionary has the terms `Stage` and `Gate` and a user runs `mission-control dictionary alias Stage "gate"`
- **THEN** the command changes no file, prints a message that names the term `Gate`, and exits with 1

#### Scenario: One preferred label in two files
- **WHEN** `artifact-kinds.ttl` has the concept `Proposal` and a user adds the label `Proposal` with `--file frameworks/openspec.ttl`
- **THEN** the command adds the concept to `frameworks/openspec.ttl`

### Requirement: Alias command
WHEN a user runs `mission-control dictionary alias TERM LABEL`, the command SHALL add `LABEL` as a non-preferred label in English (`skos:altLabel`) to the term in the file that defines it, and SHALL keep each other statement of that file. WHEN the term already has that non-preferred label, the command SHALL change no file and SHALL exit with 0.

#### Scenario: New non-preferred label of a class
- **WHEN** `delivery-model.ttl` defines the class `Stage` with a subclass statement and a user runs `mission-control dictionary alias Stage "workflow node"`
- **THEN** the class has the statement `skos:altLabel "workflow node"@en`, the subclass statement is the same, and the command exits with 0

#### Scenario: Same label a second time
- **WHEN** a user runs the same `alias` command a second time
- **THEN** the bytes of the file are the same, the command reports no change and exits with 0

### Requirement: Deprecate command
WHEN a user runs `mission-control dictionary deprecate TERM`, the command SHALL mark the term with `owl:deprecated true` in the file that defines it. WHEN the user gives `--replaced-by OTHER`, the command SHALL also record the term `OTHER` as the one replacement, with `dcterms:isReplacedBy`. IF `OTHER` matches no term or more than one term, is the term itself or is deprecated, THEN the command SHALL write no file and SHALL exit with 1.

#### Scenario: Term with its replacement
- **WHEN** the dictionary has the concepts `Spec Delta` and `Requirements specification`, and a user runs `mission-control dictionary deprecate "Spec Delta" --replaced-by "Requirements specification"`
- **THEN** the concept `Spec Delta` has `owl:deprecated true` and `dcterms:isReplacedBy` with the IRI of `Requirements specification`

#### Scenario: New replacement
- **WHEN** a deprecated term has the replacement `A` and a user runs `deprecate` for it with `--replaced-by B`
- **THEN** the term has one `dcterms:isReplacedBy` statement, with the IRI of `B`

#### Scenario: Replacement that is deprecated
- **WHEN** the term `B` is deprecated and a user gives `--replaced-by B`
- **THEN** the command changes no file, prints a message that names `B`, and exits with 1

### Requirement: Deprecate command without a replacement
WHEN a user runs `deprecate` with no `--replaced-by`, the command SHALL keep each `dcterms:isReplacedBy` statement that the term has. WHEN the term already has `owl:deprecated true` and the replacement that the user gives, or no replacement is given, the command SHALL change no file and SHALL exit with 0.

#### Scenario: Replacement stays
- **WHEN** the deprecated term `Spec Delta` has the replacement `Requirements specification` and a user runs `mission-control dictionary deprecate "Spec Delta"`
- **THEN** the term has the same `dcterms:isReplacedBy` statement, the command reports no change, and exits with 0

#### Scenario: Same command a second time
- **WHEN** a user runs the same `deprecate` command with the same `--replaced-by` a second time
- **THEN** the bytes of the file are the same and the command exits with 0

### Requirement: Term of a write
IF `TERM` of `alias` or of `deprecate` matches no term or more than one term, or IF the statements of the term are not in exactly one Turtle file of the local dictionary folder, THEN the command SHALL write no file, SHALL print a message that gives the reason and the IRI of each term that matches, and SHALL exit with 1.

#### Scenario: Label of two terms
- **WHEN** two terms have the preferred label `Proposal` and a user runs `mission-control dictionary deprecate Proposal`
- **THEN** the command changes no file, prints the two IRIs and exits with 1, and the same command with one of the IRIs as `TERM` marks that term

#### Scenario: Term of a mounted dictionary
- **WHEN** the term `Ledger` is only in a mounted dictionary source and a user runs `mission-control dictionary alias Ledger "general ledger"`
- **THEN** the command changes no file, prints that the term is not in the local dictionary folder, and exits with 1

#### Scenario: Term in an RDF/XML file
- **WHEN** the term `Loan` is in `.mission-control/dictionary/terms.rdf` and a user runs `mission-control dictionary deprecate Loan`
- **THEN** the command changes no file, prints that it writes only Turtle files, and exits with 1

### Requirement: Containment of a write
WHEN a command writes a dictionary file, the command SHALL first resolve the real path of `.mission-control`, of the local dictionary folder, of each folder of the path of the file, and of the file. IF one of these real paths is outside the real path of the workspace root, or cannot be resolved for a reason other than that the entry does not exist, THEN the command SHALL write no file and SHALL exit with 1.

#### Scenario: Dictionary folder that is a link out of the workspace
- **WHEN** `.mission-control/dictionary` is a symbolic link to `/tmp/elsewhere` and a user runs `mission-control dictionary add "Stage" --definition "A place."`
- **THEN** the command writes nothing in `/tmp/elsewhere`, prints that the folder is outside the workspace root, and exits with 1

#### Scenario: File that is a link out of the workspace
- **WHEN** `.mission-control/dictionary/local.ttl` is a symbolic link to a file outside the workspace root
- **THEN** a write command changes no file and exits with 1

### Requirement: Canonical form of a written file
WHEN a command writes a dictionary file, the command SHALL write each statement of the file, with the change, in the canonical form: the prefix declarations of the file that the statements use, the statements in one fixed order, UTF-8 and LF line ends. The command SHALL write the same bytes for the same statements and prefix declarations on each system.

#### Scenario: Small change of a file
- **WHEN** a file in the canonical form has 40 concepts and a user adds a non-preferred label to one concept
- **THEN** only the lines of that concept are different in the file

#### Scenario: Prefix of the file
- **WHEN** a file declares `@prefix kind: <https://mission-control.local/ns/artifact-kind#> .` and a user adds a concept to it
- **THEN** the new text has the same declaration and writes the new concept as `kind:<slug>`

#### Scenario: Declaration that no statement uses
- **WHEN** `local.ttl` declares `@prefix skos: <https://unused.example/> .`, no statement uses that declaration, the statements have the SKOS IRIs in full, and a user runs `mission-control dictionary format local.ttl`
- **THEN** the command exits with 0, the new text has no declaration of `https://unused.example/` and writes the SKOS terms with the prefix `skos` of the dictionary, and `mission-control dictionary format --check` then exits with 0

#### Scenario: Same bytes on two systems
- **WHEN** a user runs the same `add` command on Windows and on Linux for files with the same bytes
- **THEN** the two new files have the same bytes

### Requirement: Base IRI of a dictionary file
WHEN a command parses a file of the local dictionary folder, the command SHALL resolve each relative IRI reference of the file against the base IRI that `app/data-dictionary` gives to that file. The canonical form SHALL have the resolved IRI and no `@base` declaration.

#### Scenario: Relative IRI
- **WHEN** `terms.ttl` has the subject `<#stage>` and no `@base`, and a user runs `mission-control dictionary format terms.ttl`
- **THEN** the file has the subject `<https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#stage>`, and `mission-control dictionary show` gives the same IRI before and after the command

### Requirement: File that is not in the canonical form
IF `add`, `alias` or `deprecate` needs to add a statement to a file whose text is different from the canonical form of its statements, without regard to CRLF line ends, THEN the command SHALL write no file, SHALL print a message that names the file and the command `mission-control dictionary format`, and SHALL exit with 1.

#### Scenario: File with a comment
- **WHEN** `local.ttl` has a comment line and a user runs `mission-control dictionary alias Stage "workflow node"`
- **THEN** the command changes no file, prints a message that names `local.ttl` and `mission-control dictionary format`, and exits with 1

#### Scenario: Checkout with CRLF line ends
- **WHEN** a file is in the canonical form but its line ends are CRLF
- **THEN** a write command accepts the file and writes LF line ends

#### Scenario: Change that is already there
- **WHEN** `local.ttl` has a comment line, the term `Stage` already has the label `workflow node`, and a user runs `mission-control dictionary alias Stage "workflow node"`
- **THEN** the command changes no file, reports no change and exits with 0

### Requirement: Format command
WHEN a user runs `mission-control dictionary format [FILE...]`, the command SHALL write each named Turtle file of the local dictionary folder in the canonical form with the same statements, and SHALL write each Turtle file of that folder when the user names no file. WHEN the user gives `--check`, the command SHALL write no file, SHALL name each file that is not in the canonical form, and SHALL exit with 1 when it names a file.

#### Scenario: File that a person wrote
- **WHEN** `delivery-model.ttl` has comment lines and its statements in the order of the writer, and a user runs `mission-control dictionary format delivery-model.ttl`
- **THEN** the file is in the canonical form, has each statement that it had and no comment line, and the command exits with 0

#### Scenario: File in the canonical form
- **WHEN** each file is in the canonical form and a user runs `mission-control dictionary format`
- **THEN** the command changes no file, reports no change for each file, and exits with 0

#### Scenario: Check without a write
- **WHEN** a contributor adds a statement to `artifact-kinds.ttl` by hand at the end of the file, and a user runs `mission-control dictionary format --check`
- **THEN** the command changes no file, names `artifact-kinds.ttl`, and exits with 1

### Requirement: Line ends of the format command
WHEN `format` compares a file with the canonical form, the command SHALL compare the bytes of the file, so that a file with CRLF line ends is not in the canonical form. WHEN `format` writes a file with CRLF line ends, the command SHALL write LF line ends.

#### Scenario: Check of a file with CRLF line ends
- **WHEN** a file has the text of the canonical form with CRLF line ends and a user runs `mission-control dictionary format --check`
- **THEN** the command changes no file, names the file as not canonical, and exits with 1

#### Scenario: Format of a file with CRLF line ends
- **WHEN** a file has the text of the canonical form with CRLF line ends and a user runs `mission-control dictionary format`
- **THEN** the command reports the file as formatted, the file has LF line ends and no CR character, and the command exits with 0

### Requirement: Files that the format command refuses
IF a `FILE` of `format` does not exist, THEN the command SHALL print a usage message that names the file and SHALL exit with 2. IF a file of `format` has a syntax error or has no statement, THEN the command SHALL change no file, SHALL print a message that names the file, and SHALL exit with 1.

#### Scenario: File that does not exist
- **WHEN** a user runs `mission-control dictionary format nothing.ttl` and the local dictionary folder has no such file
- **THEN** the command prints a usage message that names `nothing.ttl` and exits with 2

#### Scenario: File with a syntax error
- **WHEN** `bad.ttl` has a syntax error and a user runs `mission-control dictionary format bad.ttl`
- **THEN** the command changes no file, prints the problem with its line, and exits with 1

#### Scenario: File with comments only
- **WHEN** `notes.ttl` has only comment lines and a user runs `mission-control dictionary format notes.ttl`
- **THEN** the command does not write an empty file, prints that `notes.ttl` has no statement, and exits with 1

### Requirement: Safe replacement of a dictionary file
WHEN a command writes a dictionary file, the command SHALL parse the new text before the write and SHALL compare its statements with the statements that the change needs. The command SHALL replace the file in one step, so that a reader gets the old text or the new text. IF the comparison or the replacement fails, THEN the command SHALL keep the old file and SHALL exit with 1.

#### Scenario: Write that fails
- **WHEN** the system refuses the replacement of `local.ttl`
- **THEN** `local.ttl` has its old bytes, the command prints a message that names the file, and exits with 1

#### Scenario: Result that can be read
- **WHEN** a write command exits with 0
- **THEN** `mission-control dictionary show` loads the file with no problem and shows the change

### Requirement: Conflict with a second writer
WHEN a command is ready to replace a dictionary file, the command SHALL read the file again. IF the text of the file is different from the text that the command parsed, or the file is new but now exists, THEN the command SHALL keep the file, SHALL print a message that names the file and the conflict, and SHALL exit with 1.

#### Scenario: File that changed during the command
- **WHEN** a second program writes `local.ttl` after the command parsed it and before the command replaces it
- **THEN** `local.ttl` has the text of the second program, the command prints that the file changed, and exits with 1

### Requirement: Permissions of a dictionary file
WHEN a command writes a dictionary file on Linux or on macOS, the command SHALL give the file the permissions of a shared file, which each user can read and only the owner can write (`0o644`). The command SHALL give these permissions for each file mode creation mask (`umask`) of the process. WHEN the command makes a folder for the file, the command SHALL give the new folder the permissions `0o755`.

#### Scenario: File of a repository
- **WHEN** a user runs `mission-control dictionary add "Stage" --definition "A place where a work item is." --root /code/app` on Linux
- **THEN** `local.ttl` has the permissions `0o644`, and a second user of the machine can read it

#### Scenario: File in place of a private file
- **WHEN** `local.ttl` has the permissions `0o600` on Linux and a command writes the file
- **THEN** `local.ttl` has the permissions `0o644`

#### Scenario: New dictionary folder
- **WHEN** a user runs `mission-control dictionary add "Stage" --definition "A place where a work item is." --root /code/app` on Linux and `/code/app` has no folder `.mission-control`
- **THEN** each folder that the command makes has the permissions `0o755`

#### Scenario: Folder that exists
- **WHEN** `.mission-control/dictionary` has the permissions `0o700` on Linux and a command writes a file in it
- **THEN** the folder has the permissions `0o700`

### Requirement: Audit command
WHEN a user runs `mission-control dictionary audit PATH...`, the command SHALL read each Markdown file that a path names and each Markdown file at each depth of a folder that a path names. The command SHALL report each line that has the label of a deprecated term or a non-preferred label of a term, for the terms that are not in the intrinsic vocabulary. Each finding SHALL give the file, the line number, the label, and the preferred term when the dictionary has one.

#### Scenario: Non-preferred label
- **WHEN** the term `Stage` has the non-preferred label `workflow state`, and line 41 of `docs/guides/web-ui.md` is `Each workflow state has a contract.`
- **THEN** the audit of `docs/guides` gives a finding for `docs/guides/web-ui.md`, line 41, the label `workflow state` and the preferred term `Stage`

#### Scenario: Deprecated term with a replacement
- **WHEN** the concept `Spec Delta` is deprecated with the replacement `Requirements specification`, and line 7 of `notes.md` has the text `spec delta`
- **THEN** the audit of `notes.md` gives a finding for line 7 with the label `Spec Delta` and the preferred term `Requirements specification`

#### Scenario: Deprecated term without a replacement
- **WHEN** the concept `Sprint` is deprecated with no replacement and no related concept, and a line has the text `sprint`
- **THEN** the finding says that `Sprint` is deprecated and names no preferred term

#### Scenario: Line with the preferred label
- **WHEN** a line is `A stage, which older text names a workflow state, has a contract.`
- **THEN** the audit gives no finding for that line

#### Scenario: Each line of a file
- **WHEN** lines 3 and 90 of one file each have `workflow state` and no preferred label
- **THEN** the audit gives two findings for that file

### Requirement: Audit findings of the command and of the server
WHEN the command audits a document that the Prose Term Audit of the server also reads, with the same dictionary, the command SHALL report each label that the server reports for that document, and SHALL report no other label.

#### Scenario: OpenSpec proposal
- **WHEN** `openspec/changes/add-status/proposal.md` has the non-preferred labels `workflow state` and `workflow item`, and the server reports these two labels for it in `list_workspace_dictionary`
- **THEN** `mission-control dictionary audit openspec/changes/add-status/proposal.md` reports the labels `workflow state` and `workflow item` and no other label

### Requirement: Paths of an audit
WHEN a `PATH` of an audit is relative, the command SHALL resolve it against the workspace root, and not against the working directory. IF a path does not exist, or is outside the workspace root, or the real path of a `PATH` is outside the real path of the workspace root, or IF the user gives no path, THEN the command SHALL print a usage message and SHALL exit with 2.

#### Scenario: Root that is not the working directory
- **WHEN** a user runs `mission-control dictionary audit docs --root /code/app` in the folder `/tmp`
- **THEN** the command reads the Markdown files below `/code/app/docs`, and reads no file below `/tmp/docs`

#### Scenario: Path that does not exist
- **WHEN** a user runs `mission-control dictionary audit nothing-here`
- **THEN** the command prints a usage message that names `nothing-here` and exits with 2

#### Scenario: No path
- **WHEN** a user runs `mission-control dictionary audit`
- **THEN** the command prints a usage message that names the argument `PATH` and exits with 2

#### Scenario: Path that is a link out of the workspace
- **WHEN** `docs` is a symbolic link to a folder outside the workspace root and a user runs `mission-control dictionary audit docs`
- **THEN** the command reads no file, prints a usage message that names `docs`, and exits with 2

### Requirement: Files of an audit
WHEN the command walks a folder that a path of an audit names, the command SHALL skip, below that folder, each hidden entry and each folder with the name `node_modules`, `_build` or `target`, and SHALL read each file whose name ends in `.md`, without regard to letter case.

#### Scenario: Hidden folder as a path
- **WHEN** a user runs `mission-control dictionary audit .agents/skills`
- **THEN** the command reads the Markdown files below `.agents/skills`, and skips a folder `.cache` below it

#### Scenario: Name with capital letters
- **WHEN** a folder of the audit has the file `README.MD`
- **THEN** the command reads it

### Requirement: Containment of an audit
WHEN the walk of an audit reaches a folder or a Markdown file, the command SHALL first resolve its real path. IF the real path is outside the real path of the workspace root, or cannot be resolved, THEN the command SHALL NOT read the entry, SHALL write a problem that names it to standard error, or as a `dictionary.problem` record in the `jsonl` format, and SHALL exit with 1 after it reports the findings of the other files.

#### Scenario: Linked file below a path
- **WHEN** `docs/guides/secret.md` is a symbolic link to `/etc/secret.md`, outside the workspace root, and a user runs `mission-control dictionary audit docs`
- **THEN** the command does not read `/etc/secret.md`, reports the findings of the other files and a problem that names `docs/guides/secret.md`, and exits with 1

#### Scenario: Linked folder below a path
- **WHEN** `docs/shared` is a symbolic link to a folder outside the workspace root
- **THEN** the command reads no file below `docs/shared` and reports one problem that names `docs/shared`

### Requirement: Exit code of an audit
WHEN an audit reads one or more Markdown files and has no finding, the command SHALL exit with 0. IF an audit has one or more findings, reads no Markdown file, or cannot read a file that it found, THEN the command SHALL exit with 1.

#### Scenario: Clean files
- **WHEN** the audit of `docs/guides` reads 12 Markdown files and finds no label
- **THEN** the command reports 12 files and 0 findings and exits with 0

#### Scenario: Folder without Markdown files
- **WHEN** a user runs `mission-control dictionary audit assets` and `assets` has no Markdown file
- **THEN** the command prints that it read no Markdown file and exits with 1

#### Scenario: File that cannot be read
- **WHEN** the system refuses the read of `docs/guides/secret.md`
- **THEN** the command reports the findings of the other files, prints a message that names `docs/guides/secret.md`, and exits with 1

### Requirement: Output of the dictionary commands
WHEN the format is `text`, the command SHALL write each term, each result of a write and each finding to standard output, and each finding line SHALL start with the file, a `:`, the line number and a `:`. WHEN the format is `jsonl`, the command SHALL write the records of `Dictionary record types` of `cli/jsonl-output`. The command SHALL write each path of its output from the workspace root, with `/` between the names on each system.

#### Scenario: Finding line
- **WHEN** the audit finds `workflow state` in line 41 of `docs/guides/web-ui.md` in text format
- **THEN** one line of standard output starts with `docs/guides/web-ui.md:41:` and names `workflow state` and `Stage`

#### Scenario: Path on Windows
- **WHEN** the same audit runs on Windows
- **THEN** the line starts with `docs/guides/web-ui.md:41:`, with `/` between the names
