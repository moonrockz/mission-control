---
title: Extensions
summary: Declare a WebAssembly module as an extension of Mission Control, give the permit for the extensions of a project, make an extension the structure provider of a file format, the classifier of a rule pack or the check of a rule, run the tests of a rule pack with its extensions, write an extension in TypeScript or in Scala with a guest kit, set the limits of a module, and find the cause of an extension that is unavailable.
order: 10
---
# Extensions

An extension is a WebAssembly module that Mission Control calls. A person can write
it in each language that compiles to WebAssembly. Mission Control loads the module
with [`moonrockz/extism`](https://github.com/moonrockz/extism) and gives it no
capability of the machine: the module reads no file, opens no connection and reads no
variable of the environment. It gets the bytes of a request and gives the bytes of a
reply.

Mission Control loads an extension only when something uses it. A declaration that
nothing uses costs nothing: the program reads no byte of its file.

## Analyze source across files

For a [DRY assessment](source-reuse.md), select one collection provider by
setting `provider` to a name and version such as `notes@1` in the snapshot.
The native CLI accepts one separate permit. Neither a document extension nor
a bundle can grant it.

Use the absolute path to a trusted installation, the SHA-256 digest of the
provider file and the SHA-256 digest of the exact snapshot bytes. Check the
digests independently before the call. Use 64 lowercase hexadecimal digits.

```shell
mission-control dry --permit-wasm "$MODULE" "$MODULE_SHA256" "$INPUT_SHA256" --format jsonl < snapshot.json
mission-control dry --permit-native "$PROGRAM" "$PROGRAM_SHA256" "$INPUT_SHA256" --format jsonl < snapshot.json
```

A WebAssembly module exports `analyze_v1` on the existing bounded call port.
The Wasm build of the CLI lacks this host. It retains the built-in findings
and explains why the provider is unavailable.

> [!WARNING]
> A native executable runs as your user. Use a protected installation outside
> the checkout. Keep it stable during the call. Its working directory is the
> installation directory. It gets no arguments or inherited settings. The
> three-second deadline covers the direct process. Only use programs you
> trust with access to your machine and the selected source.

### Collection contract

Both adapters receive UTF-8 JSON. Native programs read standard input and
write one JSON object to standard output. The host sets
`MISSION_CONTROL_SOURCE_FORMAT=1` itself and passes no variables from the
calling environment. The size limits are 64 MiB for a provider, 512 KiB for
a reply and 64 KiB for native diagnostics.

| Field | Request and reply |
| --- | --- |
| `format` | Use the number 1. |
| `scope` | Copy the request token to the reply. It correlates responses. |
| `provider` | Return the requested name and version. |

The request adds a `files` array. Each entry has an `index`, normalized
`text` and a `source` object with the role, repository, revision, resource
ID, path, language, package, targets and fingerprint. The host sends the
authorized set without excluded resources.

The reply adds a `definitions` array. For example, if file 0 contains
`pub fn a() { 1 }` and file 1 contains `fn b() { a() }`, return this entry
inside the array.

```json
{
  "file": 0, "name": "a", "start": 7, "body": 11, "end": 16,
  "visible": true, "complete": true,
  "uses": [{"file": 1, "start": 9, "end": 10}]
}
```

Count Unicode code points from zero. Start the definition at its name and
the body at its first token. Stop before `end`. Each use spans just the
name. Set `complete` only when the list covers all callers in the supplied
scope and targets. Include `assessed_files` with the file indices for which
you verified complete definition coverage. A complete caller list for one
definition cannot establish coverage for another.

If a lookup fails, return the successful definitions and a short
`diagnostic`. The host marks caller counts unknown. It discards an invalid
reply as a unit and retains independent observations. Limit a reply to 512
definitions and 4,096 uses.

## Declare an extension

A declaration is a table of the configuration, below `kb.extensions`. The name of the
table is the name of the extension.

```toml
[kb.extensions.team-notes]
file = "extensions/team-notes.wasm"
sha256 = "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"
memory_mib = 32
deadline_ms = 2000
```

| Key | Value | Default |
| --- | --- | --- |
| `file` | the path of the module file. It is necessary | |
| `sha256` | the SHA-256 digest that the file must have, as 64 lower-case hexadecimal digits | no check |
| `memory_mib` | the most memory of the module, from 1 to 1024 mebibytes | 64 |
| `instructions` | the most instructions of one call, from 1000000 to 20000000000 | 4000000000 |
| `deadline_ms` | the most time of one call, from 100 to 300000 milliseconds | 60000 |
| `total_ms` | the most time of the calls of one call port together, from 1000 to 3600000 milliseconds | 120000 |
| `structure` | the media type and the file extensions for which the extension is the structure provider. See [A structure provider](#a-structure-provider) | no structure provider |

`mission-control config show` prints each declaration with the file that it comes
from. An unknown key or a wrong value is a problem of the configuration, and the
declaration does not count.

Only a configuration file declares an extension. A variable of the environment
declares none and changes no key of a declaration, and the `index.md` of a bundle
declares none.

## The file of an extension

- A relative `file` starts at the root folder of the project of the configuration
  file, which is the folder from which a rule pack of `kb.use` of the same file
  starts.
- The file is a regular file of at most 67108864 bytes (64 MiB).
- A project declares only a file inside the project. An absolute path, a path with
  `..` that leaves the project, and a link to a file outside the project are refused,
  and the program reads no byte of the file.
- The user file and the system file can name a file at each place of the machine,
  also with an absolute path.

## The permit for the extensions of a project

The engine of an extension runs in the process of Mission Control. It gives the
module no capability, but a module can still use the processor and the memory inside
its limits, and a fault in the engine is a risk for the process. So a repository that
you clone does not load its own modules on your machine.

Mission Control decides this for each declaration:

- A declaration is **trusted** when each of its keys comes from the system file or
  from the user file. Only the owner of the machine writes these files. A trusted
  declaration needs no permit.
- Each other declaration is a declaration **of a project**: a file of the project
  sets one of its keys, or `mission-control.local.toml` or
  `mission-control.user.toml` does. It loads only with the permit.

The permit is the key `extensions.project`. Its values are `allow` and `deny`, and
the default is `deny`. Mission Control reads it only from the user file, from the
system file and from the environment:

```toml
# ~/.config/mission-control/mission-control.toml
[extensions]
project = "allow"
```

On Windows, the user file is `%APPDATA%\mission-control\mission-control.toml`.

```shell
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb validate
```

In PowerShell on Windows, set the variable for the run and remove it after:

```powershell
$env:MISSION_CONTROL__EXTENSIONS__PROJECT = "allow"
mission-control kb validate
Remove-Item Env:MISSION_CONTROL__EXTENSIONS__PROJECT
```

The key has no effect in a file of a project, and the command prints a warning for
it. A wrong value is a warning, and the command uses `deny`.

The permit is for the machine, not for one project. With `allow`, each project that
you open loads the modules that it declares. Give it on a machine where you trust
each repository that you open, such as a CI job for one repository.

On other machines, keep `deny` and declare an extension that you reviewed in the user
file, with a name that no file of a project declares. A `sha256` in the user file
makes sure that the module is the one that you reviewed. A table with a key from a
file of a project stays a declaration of the project, also when the user file has
the same table, so the user file cannot make an extension of a project trusted.

### Restart a server after a permit change

A server keeps the permit that the command read when it started the server. A
server in the background that you start with the variable in the environment keeps
`allow` for each workspace that you open later, until `mission-control stop`. A
change of the permit in the user file reaches a server only after you stop it and
start it again. `mission-control serve` prints the warnings of the permit on
standard error; for a server in the background they are in its log.

## The programs that have a host

| Program | Extension host |
| --- | --- |
| The `mission-control` release binaries for Linux, macOS and Windows | yes |
| The server that such a binary starts (`serve`, `web`, `start`) | yes, with the permit that the command read |
| `mission-control` as a WebAssembly program, which `moonx` runs | no |
| The desktop app | no |

A program without a host loads no extension. Each used extension is then unavailable
with the reason "the program has no extension host".

The server reads the declarations of a workspace only from the committed
configuration files of that workspace, and each of them is a declaration of a
project. So an extension of a workspace loads in the server only with the permit.
The server does not read the permit: the command that starts it gives it.

## A structure provider

A structure provider gives the outline of a file: its sections, its paragraphs and
its other parts. Mission Control has the provider for Markdown. An extension can be
the provider for a format of your team. The key `structure` of the declaration says
for which files:

```toml
[kb.extensions.team-notes]
file = "extensions/team-notes.wasm"
structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
```

| Key | Value |
| --- | --- |
| `media_type` | the media type of the format, such as `text/x-team-notes`. It is necessary |
| `file_extensions` | one or more file extensions without the dot, in ASCII letters and digits. Mission Control reads them in lower case. It is necessary |

The module exports `outline_v1`. It gets the media type and the text of the file, and
it replies with the outline.

The outline is in the reply of the server command `read_resource_view`. For the file
`releases/1.4.tnote` with the two lines `Fixes` and `No crash on start.`, the module
of the example gives a section with one paragraph, and the reply has these parts:

```json
{
  "parts": [
    {
      "key": "0",
      "kind": { "Section": { "level": 1 } },
      "title": "Fixes",
      "selector": { "TextSpan": { "start": 0, "end": 24 } }
    },
    {
      "key": "0.0",
      "kind": "Paragraph",
      "selector": { "TextSpan": { "start": 6, "end": 24 } }
    }
  ],
  "problems": []
}
```

A classifier rule of a rule pack of the workspace then gives its facts to these parts,
as it does for the parts of a Markdown file.

### Select a structure provider

- **Only a project file makes an extension a structure provider.** The key
  `structure` has an effect in `mission-control.toml` and in the other committed
  configuration files of the project. In the system file, in the user file, in
  `mission-control.local.toml` and in `mission-control.user.toml` it has no effect,
  and `kb validate` reports it with the finding `config-invalid`. The server reads
  only the committed files of a workspace, so the command and the server give each
  file extension to the same provider. To try a provider, use a branch.
- **The key `file` of a structure provider is in a file of the project.** When a
  project file has the key `structure` and only the system file or the user file has
  the key `file` of the same declaration, the server has no declaration of the
  extension. The key `structure` then has no effect, and `kb validate` reports it
  with the finding `config-invalid` and the file of the key `file`.
- **A provider cannot take what an earlier provider has.** The Markdown provider is
  first, with `md`, `markdown` and `text/markdown`. The extensions come after it in
  the order of their names. A declaration that names a media type or a file
  extension of an earlier provider is refused as a whole: the extension is the
  provider of none of its file extensions. It stays a declared extension.
  `kb validate` reports the refusal with the finding `config-invalid`, and the Rules
  view shows it as a problem of the configuration.
- **A view is a use of the extension only for a file of its format.** The server
  reads the module for the view of `releases/1.4.tnote`. It reads no module for the
  view of a Markdown file. Such a view needs the permit, as each use of an extension
  of a project does.
- **Each request loads the module again.** The module of one request has the memory
  of a new instance, so a module that keeps state gives the same outline for the
  same text.

### Diagnose a missing outline

When the extension gives no outline, the server does not refuse the command. The
reply has no parts and one problem of the kind `NoOutline`, with a reason that names
the extension and the cause:

| Cause | Example of the reason |
| --- | --- |
| The extension is unavailable | ``the extension `team-notes` is unavailable: the program has no extension host``. The table of [An extension that is unavailable](#an-extension-that-is-unavailable) has each reason |
| The module reports an error | ``the extension `team-notes` gave no outline: ... line 3: no heading`` |
| The call reached a limit | the reason names the limit |
| The reply is not an outline | ``the extension `team-notes` gave a reply that is not an outline: ...``, with the rule of the contract or of the outline that the reply breaks |
| The declaration is refused | ``the extension `team-notes` is not a structure provider: the Markdown provider has the file extension `md` `` |

This version has these limits:

- No screen of the app opens a file of a declared format. The outline is only in the
  reply of `read_resource_view`.
- Rules and scores read only Markdown documents. `kb validate` checks the
  declaration and reads no module for it, and it gives no finding for
  `releases/1.4.tnote`.
- The server keeps no outline and no compiled module between two requests.

`tests/extension-guests/team_notes` is the module of the example, in MoonBit. In its
format, the first line of a block is the title of a section, the lines after it are
one paragraph, and an empty line ends the block.

## A classifier

A classifier rule of a rule pack gives facts to the parts of a document. An extension
can be the classifier, so a team can write it in its own language and with its own
libraries. The key `extension` of the classifier rule names the extension:

```yaml
# rules/notes.yaml
pack: team-notes
classify:
  - name: release-note-fixes
    in: { type: Release Note }
    extension: team-facts
rules:
  - name: note-needs-fix
    severity: error
    select: { type: Release Note }
    parts: { of: { type: Fix }, min: 1 }
```

```toml
# mission-control.toml
[kb]
use = ["./rules/notes.yaml"]

[kb.extensions.team-facts]
file = "extensions/team-facts.wasm"
```

A classifier rule with the key `extension` has the key `name`, and it can have the key
`in`. It has none of the keys `match`, `where`, `ignore-case`, `assert` and `rego`.
The value is the name of a declared extension. A rule pack of the configuration, of a
bundle or of the command line can have such a rule.

The module exports `classify_v1`. Mission Control calls it one time for each document
that the rule is in. The request is a JSON object with two keys:

| Key | Value |
| --- | --- |
| `classifier` | the name of the classifier rule |
| `view` | the document, as a Rego classifier at the same place of the same rule pack gets it as its input: `resource.facts`, `parts`, `lines` and `ranges`. [Rego classifiers and host limits](validate-knowledge.md#rego-classifiers-and-host-limits) describes it |

The reply is a JSON object with the one key `facts`. Each fact object has the keys
`part`, `key` and `value`, and it can have `start` and `end`, in code points of the
text, for a fact about a range of a part. These are the fact objects of the output of
a Rego classifier, and an `origin` key is refused. Each fact gets the origin of the
rule layer of its rule pack.

For this release note, the module of the example gives the fact `type: Fix` about the
paragraph and the fact `ticket` about the range of the ticket:

```markdown
---
type: Release Note
---
## Fixes

PAY-1042 No crash on start.
```

```json
{
  "facts": [
    { "part": "0.0", "key": "type", "value": "Fix" },
    { "part": "0.0", "start": 37, "end": 45, "key": "ticket", "value": "PAY-1042" }
  ]
}
```

The rule `note-needs-fix` then finds one part with the type `Fix`, and `kb validate`
reports nothing for the note. A release note without a ticket gets no fact, and the
rule reports it.

### Keep classifier results repeatable

- **An export is a function of its request.** Write the module so that an equal
  request gives an equal reply. Mission Control gives an equal request for an equal
  rule name, an equal document and equal trusted facts of the classifiers before it.
  A module that keeps state between its calls gives facts that depend on the order
  and on the number of the documents.
- **A request has no path, but one fact can have an identifier.** Mission Control
  writes no path, no identifier of the document and no time into a request. A fact
  that the program gives is in the view, as it is in the input of a Rego classifier.
  A document of a live OpenSpec change has such a fact: `member-of`, with the
  identifier of the change. Mission Control makes a part of that identifier from the
  folder of the workspace, so the request for such a document is different in a
  different folder or on a different machine. A module whose facts depend on the
  letters of that value gives different facts there.
- **The order of the calls is fixed.** A validation calls the extension classifiers
  before its first rule runs: the bundles in the order of their labels, the documents
  of a bundle in the order of their paths, and the classifiers of one document in the
  order of the rule plan.
- **Each bundle has its own rule plan.** `kb validate` and the server make one rule
  plan for each bundle when a rule source names an extension, and the rule plan of a
  bundle calls the extension only for the documents of its bundle. For the documents
  of the bundles, the two programs give the extension equal requests in an equal
  order. `kb validate` is slower for a project with many bundles, because each rule
  plan validates the full knowledge.
- **The server also asks for a Markdown file that is in no bundle.** The server has
  one more rule plan, for the policy root, and this plan calls an extension classifier
  of the policy root for each Markdown file of the workspace that is outside each
  bundle. `kb validate` makes no request for such a file.

### Check the reply and limits

- **A reply is used as a whole or not at all.** When one fact object is not valid,
  the classifier gives no fact for that document.
- **A rule plan has at most 32 extension classifiers.** The rule pack that goes above
  the count is refused with the finding `rule-pack-invalid`, and the classifiers
  before it run.
- **The reply has the limits of a Rego classifier and at most 4194304 bytes.** The
  call has the limits of the declaration.

When the classifier fails for a document, the other classifiers still give their
facts, and the document gets one fact `classifier-problem`. `kb validate` reports it
with the error finding `rego-classifier-failed`, which is the finding of a failed Rego
classifier. The message names the rule, the rule pack, the extension and the cause:

| Cause | Example of the message |
| --- | --- |
| The call reached a limit | `release-note-fixes in rules/notes.yaml: extension team-facts: the call reached the instruction limit` |
| The module reports an error | `... extension team-facts: it reported the error: bad ticket table` |
| The module has no export `classify_v1` | ``... extension team-facts: it has no export `classify_v1` `` |
| A fact object names no part of the document | ``... extension team-facts: unknown part `9` `` |
| A range is outside its part | ``... extension team-facts: range 6..99 is outside part `0.0` `` |
| The reply has a key that the contract does not have | ``... extension team-facts: the reply has the key `more`, which the contract does not have`` |

### Read the cause of a classifier problem

The cause has at most 1024 code points, and it is one line: Mission Control writes the
character `�` (U+FFFD) in the place of each control character, such as a line end. A
module thus cannot start a line that looks like a second finding with the text of its
error. The value of a fact and the title of a part are also text of a module. A
finding that names a part by such a text has the same replacement.

An extension that is unavailable gives no fact and no `classifier-problem`: the rule
plan has the one finding `extension-unavailable`. After the host stops a call port,
the classifier gives no fact for each later document, and the rule plan has the one
finding `extension-stopped`. The facts of the documents before the stop stay.

### Allow time for each document

The time of the calls of one call port together has the limit `total_ms`, with the
default of 120000 milliseconds. A call port is for one extension in one rule layer of
one rule plan.

A classifier makes one call for each document that its key `in` selects. The request
has the text of the document, so the time of a call grows with the size of the
document. A module with a JavaScript engine was measured with these times:

| Document | Request | Time of a call |
| --- | --- | --- |
| 10 KiB | 27 kB | 0.1 seconds |
| 100 KiB | 272 kB | 0.8 seconds |
| 1 MiB | 2.9 MB | 9 seconds |

In a validation of documents of 10 KiB, the default let about 1000 calls through one
call port. That is 1000 documents for one classifier, or 125 documents for eight
classifiers of one extension. The measurement ran on a machine that runs the program
under emulation, which is slow. A project with more calls in one bundle, or with a
slower module, sets `total_ms` in the declaration of the extension, up to 3600000.
The key `in` keeps the calls of a classifier away from the documents that it does not
need.

`tests/extension-guests/team_facts` is the module of the example, in MoonBit.

## A check

A rule of a rule pack can ask an extension for its findings. A team can thus write a
check in its own language and with its own libraries, and a finding can say how many
points it costs. The key `extension` of the rule names the extension:

```yaml
# rules/notes.yaml
pack: team-notes
classify:
  - name: release-note-fixes
    in: { type: Release Note }
    match: { kind: paragraph }
    assert: { type: Fix }
rules:
  - name: release-note-fix-has-ticket
    severity: warn
    weight: "8"
    select: { type: Release Note, part: { type: Fix } }
    extension: team-checks
```

```toml
# mission-control.toml
[kb]
use = ["./rules/notes.yaml"]

[kb.extensions.team-checks]
file = "extensions/team-checks.wasm"
```

The key `extension` is the check of the rule, so the rule has no other check, such as
`rego` or `parts`. The value is the name of a declared extension. The rule keeps its
other keys, such as `severity`, `weight` and `select`. A rule pack of the
configuration, of a bundle or of the command line can have such a rule.

The module exports `check_v1`. Mission Control calls it one time for each document
that the rule selects. A rule with a part selector, as in the example, makes a call
only for a document in which it selects one or more parts. The request is a JSON
object:

| Key | Value |
| --- | --- |
| `rule` | the name of the rule |
| `view` | the document, as a classifier gets it: `resource.facts`, `parts`, `lines` and `ranges`. It has only the facts that the rule counts, so a fact of a layer that the rule does not trust is not in it |
| `targets` | the keys of the parts that the rule selects, in the order of the outline. Only the request of a rule with a part selector has this key |

### Read a check reply

The reply is a JSON object with the one key `findings`, which has a list of finding
objects. An empty list is a document without a finding. A finding object has these
keys:

| Key | Value |
| --- | --- |
| `message` | the text of the finding. It is necessary |
| `part` | the key of the part that the finding is about. For a rule with a part selector it is necessary, and it is one of the targets. A finding object of a rule without a part selector can name each part of the outline, or no part, for a finding about the document |
| `line` | the line of the finding. It is a line of the document, and with `part` it is a line of that part. Without `line`, the finding has the line where its part starts |
| `hint` | what the writer of the document can do |
| `points` | the points that the finding costs, as the text of a number, such as `"2"` or `"0.5"` |

The reply names no rule, no severity and no document: the finding has the name and the
severity of the rule, and its subject is the document of the call. A key that the
table does not have, such as `severity`, makes the reply not valid.

This release note has two fixes. The first names the open ticket `PAY-1042`, and the
second names no ticket:

```markdown
---
type: Release Note
---
## Fixes

PAY-1042 No crash on start.

Faster start of the app.
```

The request has `"targets": ["0.0", "0.1"]`, and the module of the example gives this
reply:

```json
{
  "findings": [
    { "part": "0.0", "message": "PAY-1042 is still open", "hint": "Close the ticket or move the fix.", "points": "2" },
    { "part": "0.1", "message": "the fix names no ticket" }
  ]
}
```

`kb validate` then reports two warnings of the rule `release-note-fix-has-ticket` for
the note: `PAY-1042 is still open` on line 6, with the hint, and
`the fix names no ticket` on line 8.

### The points and the weight

The weight of the rule is the most that one finding of the rule costs in a scorecard:

- A finding without `points` costs the weight of the rule.
- A finding with `points` costs its points, or the weight of the rule when the weight
  is lower. So a finding can cost less than the weight, and not more.
- A rule with the weight 0 is no scoring rule. Its findings cost nothing, also with
  `points`.

In the example, the part of the first fix has the score 98, because its finding has 2
points. The part of the second fix has the score 92, because its finding has no points
and the weight of the rule is 8. The configuration and a bundle set the weight as for
each other rule, and the request does not have the weight.

The value of `points` is text, with digits, and optionally a decimal point and one to
six digits after it. It is a number from 0 to 100. A JSON number, a sign, an exponent
and a number above 100 are not valid.

### The text of a finding

The `message` and the `hint` of a finding object are not empty. Each has at most 2000
code points, and no control character: no code point from U+0000 to U+001F and none
from U+007F to U+009F. A message with a line end is thus not valid, so a module cannot
start a line that looks like a second finding.

### Rules of a check

These rules apply:

- **An export is a function of its request.** Write the module so that an equal
  request gives an equal reply. A module that keeps state between its calls gives
  findings that depend on the order and on the number of the documents.
- **A request has little more than the document.** Mission Control writes no path, no
  identifier of the document, no other document, no link of the knowledge, no weight,
  no origin of a fact and no time into a request. Two documents with equal text and
  equal facts that the rule counts get equal requests. As for a classifier, one fact
  of the program can have an identifier: `member-of`, for a document of a live
  OpenSpec change.
- **The order of the calls is fixed.** A validation makes the calls of its extension
  checks in the order of the rules of the rule plan. For one rule, the order is the
  bundles in the order of their labels and the documents of a bundle in the order of
  their paths.
- **The order of a reply does not count.** Two replies with the same finding objects
  in a different order give an equal report. Two finding objects of one reply that
  give equal findings are one finding, and it takes its points one time.
- **A reply is used as a whole or not at all.** When one finding object is not valid,
  the rule reports no finding of that reply.
- **A rule plan has at most 64 rules with an extension check.** The rule pack that
  goes above the count is refused with the finding `rule-pack-invalid`, and the rules
  before it run.
- **A reply has at most 4194304 bytes and at most 10000 finding objects.** The call
  has the limits of the declaration.

### A check that fails

When the call for a document fails, or its reply is not valid, the rule reports no
finding of that call. `kb validate` reports one error finding with the name of the
rule, on the rule pack of the rule. The rule still runs for each other document, and
each other rule runs. The message names the document, its bundle, the extension and
the cause:

| Cause | Example of the message |
| --- | --- |
| The call reached a limit | `/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit` |
| The module reports an error | `... extension team-checks: it reported the error: ticket table is absent` |
| The module has no export `check_v1` | ``... extension team-checks: it has no export `check_v1` `` |
| The reply has a key that the contract does not have | ``... extension team-checks: the reply has the key `score`, which the contract does not have`` |
| A finding object has no valid message | ``... extension team-checks: the finding object at index 1 is not valid: the value of `message` is empty`` |
| A finding object names a part that is not a target | ``... extension team-checks: the finding object at index 0 is not valid: the value of `part` is `0.2`, which is not a target of the request`` |
| A line is outside its part | ``... extension team-checks: the finding object at index 0 is not valid: the value of `line` is 12, and the part `0.0` has the lines 6 to 9`` |
| The points are a JSON number | ``... extension team-checks: the finding object at index 0 is not valid: the value of `points` is not a text`` |

The finding of a failure has the severity error, also when the rule has the severity
`warn`: a check that did not run is not a document that passed. In a scorecard, a
failure takes no points from a part or a document. The scorecard has one rule problem
that names the rule and the rule pack, and the score is not complete.

#### When the extension makes no call

- **An unavailable extension.** The extension makes no call: the rule reports no
  finding, and the rule plan has the one finding `extension-unavailable`.
- **A stopped extension.** After the host stops a call port, the rule reports no
  finding for each later document and no finding of a failure for it, and the rule
  plan has the one finding `extension-stopped`. The findings of the documents before
  the stop stay.
- **A rule that is turned off.** A rule that the configuration turns off is no use of
  its extension. When nothing else uses the extension, the program reads no byte of
  its file.

#### An extension that is a classifier and a check

An extension can be a classifier and a check in one rule layer. `kb validate` and the
server then count its calls in a different way:

| Program | Instances of the module | Failed calls and `total_ms` |
| --- | --- | --- |
| `kb validate` | one for the classifier calls and the check calls together | counted together |
| The server | one for the classifier calls, and a second one for the check calls | counted apart |

The server makes its views before it validates, with a second set of rule plans, so
it has the second instance. When the host stops the extension for its classifier, the
check makes no call in either program. The findings of the two programs can still be
different when calls of the two kinds fail, or when the calls together come near
`total_ms`.

`tests/extension-guests/team_checks` is the module of the example, in MoonBit.

## The tests of a rule pack

A rule pack can have test cases: a fixture folder and the findings that the rules of
the pack give on it. `mission-control kb rules test` and the Rules view of the server
run each test case. When the pack names an extension, each test case runs the
extension as `kb validate` does. The tutorial
[Test a rule pack with an extension](../tutorials/test-a-rule-pack-with-an-extension.md)
takes you through it step by step.

Run the tests of a pack with the permit for the extensions of the project:

```shell
MISSION_CONTROL__EXTENSIONS__PROJECT=allow mission-control kb rules test rules/notes.yaml
```

For a pack with two test cases that pass, the command prints:

```text
pass rules/notes.yaml fixtures/open-ticket
pass rules/notes.yaml fixtures/closed-ticket
```

The command prints one line for each test case on standard output, and the count,
such as `2 test cases, 0 failed`, on standard error. It exits with 0 when each test
case passes, and with 1 when a test case fails.

### How a test case loads its extensions

- **One read of each file.** The command reads the file of each extension that the
  tested packs name one time for a run, and checks its trust and its digest as for
  the other uses. It uses the declarations, the permit `extensions.project` and the
  limits of `kb validate` in the same folder, and it prints the same warnings of the
  permit.
- **The pack alone.** A test case runs its pack alone, without the settings of the
  configuration. A rule that the configuration turns off thus runs in a test case,
  and its extension loads, also when `kb validate` reads no byte of its file.
- **A fresh start for each test case.** Each test case gets a new instance of each
  module, a new count of failed calls and a new time budget (`total_ms`). A guest that
  counts its calls starts from zero in each test case. When the host stops an
  extension in one test case, the next test case calls it again.

### Faults

A test case with an extension fault does not pass, also when its findings are the
expected ones: a check that did not run is not a test that passed. The faults are in
the order of the report, each equal fault one time:

| Fault | Example of the message |
| --- | --- |
| The extension is unavailable | ``the extension `team-checks` is unavailable: the program has no extension host`` |
| The host stopped the extension | ``the extension `team-checks`: the host stopped it in the configuration: four of its calls failed`` |
| A check call failed | `/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit` |
| A classifier failed | `release-note-fixes in rules/notes.yaml: extension team-facts: it reported the error: bad ticket table` |
| The pack is above a limit of the extensions, such as 64 extension checks | the message of the finding `rule-pack-invalid` |

A test case keeps its first 8 faults, and one more line gives the number of the
others, such as `12 more faults` or `1 more fault`. A failed Rego classifier, such as
``release-note-work in rules/notes.yaml: host limit of 1000 steps for one classifier exceeded``,
is a fault only in a pack that names an extension.

`kb rules test` prints one `error:` line below the line of the test case for each
fault:

```text
fail rules/notes.yaml fixtures/many
  error: /releases/1.01.md in the bundle notes: extension team-checks: it reported the error: ticket table is absent
  ...
  error: 12 more faults
```

With `--format jsonl`, the record `test` has the messages in the key `error`, joined
by `; `. When the configuration does not load, each test case of a pack that names
an extension fails with an `error:` line that starts with
`cannot read the configuration:`, and the test cases of the other packs run as
before.

> [!NOTE]
> A program without an extension host, such as the WebAssembly program that `moonx`
> runs or the server of the desktop app, fails each test case of a pack that names an
> extension with ``the extension `team-checks` is unavailable: the program has no extension host``.

### The tests in the Rules view

The Rules view reads the file of each extension at most one time each time it reads
the rule plan. It uses the declarations of the committed project configuration and
the permit that the command that started the server read.

- **The test counts.** The header of the pack counts a test case with a fault as an
  error, not as passed or failed, such as `0 passed, 2 errors`.
- **The notices.** A notice above the rules names the fixture and the fault, such as
  `fixtures/many: 12 more faults`. An equal notice shows one time: two test cases on
  one fixture with an unavailable extension give two errors and one notice.
- **The Rego classifiers.** The Rego classifiers of a test case have the same step
  limits as in the other views of the server.

### The limit of extension loads

The Rules view loads at most 32 extensions for the tests each time it reads the rule
plan, such as when you select **Refresh**. One load is one extension for one test
case. A test case whose fixture cannot be read or has no bundle, and a test case of a
pack without an extension, spend nothing.

When a test case needs more loads than remain:

1. That test case does not run, and neither does a later test case of a pack that
   names an extension.
2. The header of the pack counts these test cases as not run, such as
   `2 passed, 3 not run (limit reached)`.
3. A notice above the rules starts with
   `Plan is incomplete because a request limit omitted: tests of` and names the pack.

A pack without an extension runs its test cases as before. `kb rules test` has no
such limit: you run it on purpose and can stop it, and each call still has the limits
of its declaration.

## Write an extension with a guest kit

A guest kit is a folder of source files for one language. You write a handler from a
typed request to a typed reply. The kit gives the export, the encoding of the reply
and the report of an error. The repository has a kit for TypeScript, `kits/typescript`,
and a kit for Scala, `kits/scala`. Each implements version 1 of the contract, with the
exports `outline_v1`, `classify_v1` and `check_v1`. A module has only the exports that
you write.

A kit is not a package of a registry. Copy its folder `kit` into your repository at a
release tag of Mission Control, and write the tag in your copy. The header of each
file names the contract version.

These rules are for a handler in each language:

- **An export is a function of its request.** The host keeps one instance of the
  module for the calls of one rule layer of a rule plan. A value that a handler keeps
  between two calls can thus change a result. Keep no such value: read the request,
  and give the reply.
- **A position counts code points.** The positions of a request and of a reply count
  the code points of the text. A text of JavaScript and of Scala.js counts UTF-16 code
  units, which is a different number after a character such as `😀`. Each kit has
  `codePointIndex` and `sliceCodePoints` for the change.
- **An error of a handler is an error of the guest.** Throw an error with a message
  for a person. The call has no reply, and Mission Control reports a text that has
  your message, with the place of the error in the JavaScript engine around it. The
  next call works as before.
- **A reply has no null.** A field that is absent gives no key. The writer of a kit
  stops with an error that names the key for a number that is not a whole number,
  such as `NaN`, and for a text that is null.
- **The kit does not check the rules of a reply.** Mission Control checks the outline,
  the facts and the findings, and the limits of a reply. The sections
  [A structure provider](#a-structure-provider), [A classifier](#a-classifier) and
  [A check](#a-check) give the rules.

A module of a kit is larger and slower than a module in MoonBit or Rust, because it
has a JavaScript engine: about 2.5 MB for TypeScript and 5 MB for Scala. The defaults
of [The limits](#the-limits) are for such a module.

`kits/examples/release-notes` has one extension with the three exports in each
language, and the cases that each language must answer equally. `mise run
extension:kits` builds its modules into `_build/extension-kits/`, and `mise run
test:extension-kits` tests the kits and runs each module through the host.

## Write an extension in TypeScript

1. **Copy the kit.** Copy `kits/typescript/kit` into your repository, for example to
   `extension/kit`.

2. **Write the handlers.** An export is a constant with the name of the export. The
   kit function takes your handler:

   ```typescript
   // extension/src/index.ts
   import { check, classify, outline } from "../kit";

   export const outline_v1 = outline((request) => ({ parts: partsOf(request.text) }));

   export const classify_v1 = classify((request) => ({ facts: factsOf(request.view) }));

   export const check_v1 = check((request) => ({
     findings: findingsOf(request.view, request.targets ?? []),
   }));
   ```

   `partsOf`, `factsOf` and `findingsOf` are your functions.
   `kits/examples/release-notes/typescript/src/notes.ts` has them for the examples of
   this guide. The types of the kit, such as `Part`, `Fact` and `Finding`, have one
   field for each key of the contract, and an optional field for each optional key.

   The Extism JavaScript kit needs a declaration of the exports:

   ```typescript
   // extension/index.d.ts
   declare module "main" {
     export function outline_v1(): I32;
     export function classify_v1(): I32;
     export function check_v1(): I32;
   }
   ```

3. **Build the module.** `bun build` makes one CommonJS file, and `extism-js` makes
   the module from it:

   ```shell
   bun build extension/src/index.ts --format=cjs --outfile=build/index.js
   extism-js build/index.js -i extension/index.d.ts -o extensions/team-notes.wasm
   ```

   `extism-js` is the tool of the
   [Extism JavaScript kit](https://github.com/extism/js-pdk). It needs `wasm-merge`
   and `wasm-opt` of [Binaryen](https://github.com/WebAssembly/binaryen) on `PATH`.
   This repository uses `extism-js` 1.7.0, Binaryen 126 and Bun 1.4.5. The release of
   `extism-js` for Windows is one file without a file extension, which Windows does
   not start: give it the ending `.exe`.

4. **Declare the extension.** Name the module in the configuration, and name the
   extension in the place that uses it: the key `structure` of the declaration, or the
   key `extension` of a classifier rule or of a rule.

   ```toml
   # mission-control.toml
   [kb.extensions.team-notes]
   file = "extensions/team-notes.wasm"
   structure = { media_type = "text/x-team-notes", file_extensions = ["tnote"] }
   ```

5. **Give the permit.** A declaration of a project loads only with the permit
   `extensions.project = "allow"` of the machine. See
   [The permit for the extensions of a project](#the-permit-for-the-extensions-of-a-project).

Check the types with `tsc --noEmit`, because `bun build` removes the types and checks
none. `kits/typescript/README.md` describes the files of the kit and its tests.

## Write an extension in Scala

The Scala kit is Scala 3 for [Scala.js](https://www.scala-js.org/). Scala.js gives a
JavaScript file, and the Extism JavaScript kit makes the module from it, as for
TypeScript.

1. **Copy the kit.** Copy `kits/scala/kit` into your repository, for example to
   `extension/kit`.

2. **Write the handlers.** An export is a function with the mark `@JSExportTopLevel`
   and the name of the export. The kit function is its body:

   ```scala
   // extension/Notes.scala
   //> using scala 3.10.0
   //> using platform scala-js
   //> using jsModuleKind es
   //> using file kit

   import missioncontrol.kit.*
   import scala.scalajs.js.annotation.JSExportTopLevel

   object Notes:
     @JSExportTopLevel("outline_v1")
     def outlineV1(): Int = outline(request => Outline(partsOf(request.text)))

     @JSExportTopLevel("classify_v1")
     def classifyV1(): Int = classify(request => ClassifyReply(factsOf(request.view)))

     @JSExportTopLevel("check_v1")
     def checkV1(): Int = check { request =>
       CheckReply(findingsOf(request.view, request.targets.getOrElse(Seq.empty)))
     }
   ```

   `partsOf`, `factsOf` and `findingsOf` are your functions.
   `kits/examples/release-notes/scala/ReleaseNotes.scala` has them for the examples of
   this guide. A union of the contract is an `enum`, such as `PartKind.Section(1)`,
   and an optional key is an `Option`.

   The declaration of the exports is the file `index.d.ts` of the TypeScript section.

3. **Build the module.** `scala-cli` links an ES module, `bun build` makes one
   CommonJS file from it, and `extism-js` makes the module:

   ```shell
   mkdir build
   scala-cli --power package extension/Notes.scala --js --js-mode release -o build/index.js -f --server=false
   bun build build/index.js --format=cjs --outfile=build/bundle.js
   extism-js build/bundle.js -i extension/index.d.ts -o extensions/team-notes.wasm
   ```

   `scala-cli` does not make the folder of its output, so make it first. A CommonJS
   file that Scala.js links does not load in `extism-js` 1.7.0, so the setting is
   `jsModuleKind es`. This repository uses `scala-cli` 1.19.0 with a JDK 25, and the
   tools of the TypeScript section.

4. **Declare the extension and give the permit.** These steps are the steps 4 and 5
   of the TypeScript section.

`kits/scala/README.md` describes the files of the kit and its tests.

## The limits

Each rule plan loads an extension again, one time for each rule layer that uses it.
Each request for the view of a file of a structure provider loads its extension
again. A load gives a call port with a new instance of the module, so two rule plans
or two requests share no memory of a module.

A call that reaches a limit ends with a failure, and the instance of that call is not
used again. The next call through the call port gets a new instance. These failures
also end the instance of a call:

- a call that uses a capability that the host refuses;
- a call that the engine ends for a different cause, such as a trap or an exit of the
  guest;
- a module that does not start.

After four failures that end an instance, the host stops the call port. An error that
the guest reports and an export that the module does not have are not such failures:
the instance stays, and the host does not count them. The host also stops the call
port when its calls together reach `total_ms`. A stopped call port calls nothing, and
the finding `extension-stopped` reports the stop one time.

The limit of the instructions does not bound each module: the engine counts an
instruction that fills or copies a range of memory as one instruction. The limit of
the time bounds each call.

The defaults are for a module of the Extism JavaScript kit that reads a file of
1 MiB. Such a call was measured with about 1.84 billion instructions, 6 MiB of
memory and 20 seconds for an outline, and with about 0.62 billion instructions and
9 seconds for the facts of a classifier.

### Adjust the limits

A module that reads a larger file, or that
does more work for each character, needs a larger `instructions` and `deadline_ms`.
A module whose work grows with the square of the size of a file reaches the limit of
the instructions far below 1 MiB: read the lines of a request one time, and do not
search them again for each part.

## An extension that is unavailable

A rule plan that uses an extension without a call port has the error finding
`extension-unavailable` on the configuration, one for each extension. The finding
gives the reason. The server gives the same reason as a problem of the rule plan.

| Reason | What to do |
| --- | --- |
| no declaration names it | Declare the extension below `kb.extensions`, or correct the name in the place that uses it |
| the program has no extension host | Use a release binary of `mission-control` |
| the file ... of a project declares it, and the user configuration does not have the permit `extensions.project = "allow"` | Give the permit in the user file or in the environment, or declare the extension in the user file |
| the file ... has an absolute path, and the file of an extension that a project declares must be inside the project | Put the module into the project and use a relative path |
| the file ... is outside the project folder | Put the module into the project. A link must not go out of the project |
| the file ... is absent | Build the module, or correct `file` |
| the path ... is a folder, not a regular file | Correct `file` |
| the file ... has ... bytes, and the limit is 67108864 bytes | Make the module smaller |
| the declaration has the digest ..., and the file has the digest ... | Build the reviewed module again, or change `sha256` after a review of the new module |
| the module did not load: ... | The text after the colon is the cause from the engine, such as a file that is not a WebAssembly module. Build the module again |

## The contract of a module

The requests and the replies of an extension are in the package
`moonrockz/resource/extension`, and `kits/contract` has its conformance fixtures.
`tests/resource-extism-acceptance` runs the real engine with the small guest modules
of `tests/extension-guests`, which are examples of a module. `mise run
extension:guests` builds them. `mise run test:launch` gives the modules `team_notes`,
`team_facts` and `team_checks` to the real command and to its server.

`kits/typescript` and `kits/scala` are the guest kits, and their tests read the same
conformance fixtures. `mise run test:extension-kits` builds the example
`kits/examples/release-notes` in each language and runs each module through the host.
