---
title: Validate knowledge bundles
summary: Check OKF bundles, sets of related documents or one document with mission-control kb validate, add your own rules as YAML rule packs, and send JSONL findings to other tools.
order: 5
---
# Validate knowledge bundles

`mission-control kb validate` checks OKF bundles. It runs the OKF conformance
rules, the advisory rules, the built-in profiles that you turn on, and your own
rule packs. It writes findings as text or as JSONL.

## Check a bundle, a set or one document

| Command | What it reports |
| --- | --- |
| `mission-control kb validate` | every OKF bundle at or below the working directory, plus an `openspec/` tree at, directly under, or enclosing the target |
| `mission-control kb validate docs/design` | every document at or below `docs/design` |
| `mission-control kb validate docs/design/decisions/0001.md` | one document |
| `mission-control kb validate docs --select type=Decision --select tag=api` | the documents that match every filter |
| `mission-control kb validate 0001.md --related` | the document and the documents linked to it or from it |
| `mission-control kb validate 0001.md --related=2 --direction in` | the documents that link to it, two steps away |

When a target is at, directly above, or inside an `openspec/` directory that
contains `specs/`, `changes/`, or `config.yaml`, `kb validate` discovers the
OpenSpec tree and turns on the built-in `openspec` profile automatically (no
`--use openspec` needed). Run `mission-control kb help` or
`mission-control help kb` to list the `kb` subcommands.

Every rule reads the whole bundle and its link graph. The targets select
which findings the command reports. With `--related`, a check of one file
also reports broken links to it from other files. The command includes
`index.md` and `log.md` without following their links to most of the bundle.

The command exits with 0 when the check passes, 1 when it fails (any error, or
any warning with `--strict`) or cannot run, and 2 for a usage error.

## Fix a missing index entry

If you see `concept-not-indexed`, check how the index links to the concept.
A link in a paragraph can stay there. The index also needs a list item that
starts with the link.

Copy the bullet from the warning into the named `index.md`. For example, the
root index of a bundle could contain this entry.

```markdown
* [Moonbase](products/moonbase/product.md) - Plan a mission.
```

Keep the description in sync with the concept's `description` field. Run
`mission-control kb validate` again to check the change.

## Add your own rules

A rule pack is a YAML file. This pack makes each decision record name an owner,
and checks that each accepted decision links to an intent:

```yaml
pack: team-decisions
vocabulary:
  - key: owner
rules:
  - name: decision-needs-owner
    severity: error
    select: { type: Decision }
    require: { fields: [owner] }
  - name: accepted-decision-cites-intent
    select: { type: Decision, status: accepted }
    links: { to: { type: Intent }, min: 1 }
tests:
  - fixture: fixtures/missing-owner
    expect:
      - { rule: decision-needs-owner, path: /decisions/0001.md }
```

Turn it on for one run with `--use rules/decisions.yaml`, for a repository in
`.config/mission-control/config.toml` (or `.yaml`), or for one bundle in the frontmatter of
its root `index.md`:

```toml
# .config/mission-control/config.toml
[kb]
use = ["openspec", "./rules/decisions.yaml"]
overridable = ["accepted-decision-cites-intent"]

[kb.weight]
decision-needs-owner = "8"
```

```yaml
# docs/design/index.md frontmatter
x-mission-control:
  use: [.rules/design.yaml]
  disable: [accepted-decision-cites-intent]
  weight:
    decision-needs-owner: "12"
```

Write each weight as text (for example `"0.125"`) so every decimal digit stays exact; a TOML number is read through IEEE-754 floating point before conversion to the shortest plain decimal text.

A bundle and the command line can add rules, raise a severity, raise the weight of a rule with a positive configuration weight, and replace a rule of the same layer (`replaces:`). They can lower a severity or a weight, turn off a rule, or replace an inherited rule only when the configuration marks it as overridable. They never give a weight to a rule whose configuration weight is zero, and never replace a policy rule of the merge. Each refused change is a `rule-override-refused` finding, so a copied bundle cannot hide or weaken a house rule.

The [rule pack format](../../pkgs/knowledge/packs/README.mbt.md) lists every check:
`require`, `field` with `one-of`, `links`, `unique`, `section`, `parts`, `rego`, and
`extension`. The [configuration guide](../../apps/cli/settings/README.mbt.md) lists
every file that the command reads.

### Skip code examples when checking prose

Suppose a guide shows a sample file that contains `TODO`. Your team wants
to find unfinished instructions without flagging that example. Add
`markdown: true` to the Rego check and search the prose.

```yaml
pack: guide-review
rules:
  - name: unfinished-guide
    select: { type: Guide }
    rego:
      markdown: true
      module: |
        package check
        deny contains "Finish the TODO in the guide." if {
          contains(input.document.markdown.prose, "TODO")
        }
```

This skips fenced blocks. Inline code and indented code still count.
Use `input.document.body` to check the original Markdown, including examples.
The [rule pack reference](../../pkgs/knowledge/packs/README.mbt.md#embedded-rego-check-in-a-rule-pack)
shows how to check fence labels and keep paragraph breaks.

### Share a helper across checks

Suppose a decision needs a title and a description. A blank title should
fail validation, while a blank description should prompt a reminder.
Define what counts as blank once and give each check its own severity.

Save this pack as `rules/decision-fields.yaml`.

```yaml
pack: decision-fields
rego-libraries:
  - |
    package lib.fields
    has_text(fields, key) if {
      value := object.get(fields, key, "")
      is_string(value)
      trim_space(value) != ""
    }
rules:
  - name: missing-title
    severity: error
    select: { type: Decision }
    rego: |
      package check
      import data.lib.fields
      deny contains "Add a title." if { not fields.has_text(input.document.fields, "title") }
  - name: missing-description
    severity: warn
    select: { type: Decision }
    rego: |
      package check
      import data.lib.fields
      deny contains "Describe the decision." if {
        not fields.has_text(input.document.fields, "description")
      }
```

Check the pack, then try it on your decisions.

```shell
mission-control kb rules check rules/decision-fields.yaml
mission-control kb validate docs/design --use rules/decision-fields.yaml
```

A decision with a title and an empty description gets the reminder
“Describe the decision.” Both checks use the helper in this file.
See the [library reference](../../pkgs/knowledge/packs/README.mbt.md#shared-rego-libraries)
for the import rules and limits.

### Extension checks

A rule can ask an extension for its findings. An extension is a WebAssembly module
that your team writes in its own language. The rule has the key `extension` with the
name of a declared extension, and no other check:

```yaml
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

The extension gets one request for each document that the rule selects, with the
document and the keys of the selected parts. It replies with findings: a message,
and optionally a part, a line, a hint and points. Each finding has the name and the
severity of the rule. In a scorecard, a finding costs its points, at most the weight
of the rule, and a finding without points costs the weight.

A call that fails gives one error finding with the name of the rule on the rule
pack, and takes no points. A rule plan admits at most `64` rules with an extension
check. [Extensions](extensions.md#a-check) has the declaration, the permit, the
request, the reply, the points and the limits.

## Choose which files a rule checks

To check for stray Markdown under `kb/` and leave repository files such as
`AGENTS.md` and package READMEs alone, add this to `mission-control.toml`.

```toml
[kb.scope.stray-markdown]
targets = ["tree:kb"]
exclude = ["path:kb/generated/**"]
```

With these settings and an OKF bundle in the workspace, Problems and
`mission-control kb validate .` report `kb/notes.md` when it belongs to no
bundle. They skip `kb/generated/notes.md` and the root `README.md`.

Directory validation checks unbundled Markdown when you configure a scope for
`stray-markdown` or a shared exclusion. It uses the paths found while looking
for bundles under the requested directory. A document filter (`--select`)
limits the command to bundled documents.

Use the same settings for a built-in rule or a rule you add. Put shared
exclusions in `exclude` under `[kb]`. YAML uses the same keys and lists.

| Selector | Matches |
| --- | --- |
| `bundle:kb/design` | The bundle with that exact label |
| `tree:kb/design` | That folder and its descendants |
| `path:kb/**/draft-*.md` | Draft files directly under `kb` or in any subfolder |
| `kind:concept` | A concept document. Other kinds are `root_index`, `sub_index`, `log`, `non_concept` and `stray`. |

Paths start at the workspace root. Use `/` and match the case of each name.
A single `*` stays within a name. A whole segment `**` matches zero or more
segments. To select one file, use its exact path after `path:`.

Any target can match. Omit `targets` to keep all eligible files, or set it
to `[]` to select none. Exclusions always win. The rule still has its own
checks. For example, `kb validate` checks only the requested targets.

A bundle can set `scope` under `x-mission-control` in its root index for
its own rules. For an inherited rule, the policy root must grant
`overridable`. Each supplied list replaces the corresponding list in that
bundle. Shared exclusions remain in force. A replacement rule must also
match the selection of the rule it replaces.

## Classify document parts and control fact trust

A rule pack can add a `classify:` section that matches outline parts (sections,
lists, code blocks, paragraphs, tables) and attaches facts to them. Rules can
select parts with `select: { part: { ... } }` and count matching parts inside a
document or part with `parts: { of: { ... }, min, max }`.

```yaml
pack: team-runbooks
classify:
  - name: runbook-step
    in: { type: Runbook }
    match: { kind: section, level: 2, title: "Step {number}: {name}" }
    assert: { type: Step, number: "{number}", name: "{name}" }
  - name: runbook-command
    match: { kind: code-block, inside: { type: Step } }
    assert: { type: Command }
rules:
  - name: runbook-needs-step
    select: { type: Runbook }
    parts: { of: { type: Step }, min: 1 }
```

### Select requirements specifications by baseline

The OpenSpec profile gives each specification file the type
`Requirements Specification` and the field `baseline`. The value `current` is
for a specification that is accepted, and `proposed` is for a specification
that a change proposes. Put the `baseline` key in a selector to select one of
the two:

```yaml
rules:
  - name: proposed-requirement-needs-scenario
    select: { type: Requirements Specification, baseline: proposed, part: { type: Requirement } }
    parts: { of: { type: Scenario }, min: 1 }
```

A selector with no `baseline` selects the two baselines.
[OKF and OpenSpec](okf-and-openspec.md#requirements-specifications-baselines-and-changes)
has the facts, and the table of the selectors that an earlier pack must change.

### Fact origins and trust

Every fact keeps the origin that stated it: the resource itself (frontmatter),
built-in code and profiles, the configuration (`PolicyRoot`), one bundle layer
(`BundleLayer`), or the command line (`CommandLine`). A rule counts only facts
from the resource, built-in code, its own layer, and higher layers. A bundle
layer (`team-x`) therefore cannot bypass a configuration rule such as
`requirement-needs-scenario` by classifying ordinary lists as `Scenario`: the
configuration rule still reports the requirement and notes how many untrusted
parts came from `the bundle team-x`.

To let a rule count facts from lower layers, either set `trust-lower-facts: true`
on the rule in its pack or list the rule name under `kb.trust_lower_facts` in
the configuration file:

```toml
# .config/mission-control/config.toml
[kb]
use = ["./rules/specs.yaml"]
trust_lower_facts = ["requirement-needs-scenario"]
```

Only the configuration accepts `trust_lower_facts`; setting it in a bundle's
`x-mission-control` frontmatter is reported as an unknown setting.

### Rego classifiers and host limits

When a classifier needs to inspect multiple parts or lines in order, write a
Rego classifier in a YAML pack (`classify:` with `rego:`) or in a standalone
`.rego` policy with rule-scope `# METADATA` (`custom.okf.classifier`).

- **Single-document input:** `input` provides `resource.facts`, `parts`
  (omitting `parent`, `level`, `title`, and range keys when absent, with no
  `null`), `lines` (omitting `part` when a line lies outside all parts), and
  `ranges`, with only the facts that the classifier's layer trusts and no
  `origin`, path, links, or other documents. `time.now_ns()` is fixed at `0`.
- **Output and origin:** The target rule returns a set or array of
  `{"part", "key", "value"}` objects (with optional `"start"` and `"end"` code
  points). Each fact gets the origin of its rule layer (or `BuiltIn` for a
  built-in profile); an `"origin"` key in the output is rejected.
- **Failures and `classifier-problem`:** A failing Rego classifier gives none
  of its facts and records one full-resource `classifier-problem` fact
  (`<name> in <source>: <cause>`). No classifier of any tier sees
  `classifier-problem` in its input. `kb validate` reports each non-frontmatter
  origin under `rego-classifier-failed` (default `error`; only the policy root
  can change or turn it off, and user checks named `rego-classifier-failed` are
  refused with `rule-override-refused`).
- **Host limits:** `1,000,000` steps per classifier, `4,000,000` granted steps
  per view across non-built-in classifiers, `max(10,000, 4 * lines)` fact
  objects, and `max(1,048,576, 4 * text_code_points)` code points.
- **Admission limits (`ADMIT-1`):** `kb validate`, `kb rules check`, and the
  server admit at most `256` rule packs and standalone policies per rule plan
  (in order: policy root, bundle layers, command line), at most `262,144` bytes
  per file, and at most `128` Rego classifiers, checked before reading or
  compiling.
- **Reserved metadata key (`FMT-1`):** Starting with the wave B release of
  `moonrockz/okf` (development `0.10.0`), `custom.okf.classifier` is reserved:

| Policy file | Earlier reader | Current reader |
| --- | --- | --- |
| One rule with `custom.okf.rule` and `custom.okf.classifier` | Loads one check | Refuses the file, naming the rule and `custom.okf.classifier` |
| Separate check rule and classifier rule | Loads only the check | Loads both check and classifier |
| Only classifier rules | Refuses the file | Loads the classifiers |

### Extension classifiers

A classifier rule can ask an extension for its facts. An extension is a WebAssembly
module that your team writes in its own language. The rule has the key `extension`
with the name of a declared extension, the key `name` and the optional key `in`:

```yaml
classify:
  - name: release-note-fixes
    in: { type: Release Note }
    extension: team-facts
```

The extension gets the input of a Rego classifier and replies with fact objects of
the same form. A failure gives the fact `classifier-problem` and the finding
`rego-classifier-failed`, as a failed Rego classifier does. A rule plan admits at most
`32` extension classifiers. [Extensions](extensions.md#a-classifier) has the
declaration, the permit, the request, the reply and the limits.

## Scoring rules, weights and the formula

Any rule with a positive `weight` (`0` to `100`, up to 6 decimal places) is a
scoring rule. A rule with weight `0` still reports findings, but deducts no
points and does not make a document scored.

| Rule set | Rule | Default weight | Severity |
| --- | --- | --- | --- |
| `openspec` | `openspec-requirement-no-shall` | `12` | warning |
| `openspec` | `openspec-requirement-no-scenario` | `8` | warning |
| `openspec-quality` | `openspec-document-too-short` | `15` | warning |
| `openspec-quality` | `openspec-document-no-summary` | `8` | warning |
| `openspec-quality` | `openspec-spec-no-requirements` | `25` | error |
| `openspec-quality` | `openspec-tasks-no-items` | `20` | warning |
| Dictionary profile (server) | `dictionary-deprecated-synonym` | `15` | warning |
| Dictionary profile (server) | `dictionary-synonym-normalization` | `8` | warning |

The server builds a scorecard for each document, live intent item and workspace
using exact decimal arithmetic:

- **Part score:** `max(0, 100 - sum of weights of findings on the part)`.
- **Points of a finding:** A finding costs the weight of its rule. A finding of an
  [extension check](#extension-checks) can state its own points, and it then costs
  the lower of its points and the weight of the rule. The formulas of this section
  count that number for such a finding.
- **Document score:** When the document has scored parts, the mean of its part
  scores (rounded to 2 decimal places, half away from zero), minus the weights
  of findings on the document itself, clamped to `0`. When the document has no
  scored parts and at least one scoring rule selects it, `max(0, 100 - sum of
  weights of document findings)`. When no scoring rule selects the document, it
  has no score (`Unscored`).
- **Container score (item or workspace):** The mean of its scored members,
  rounded to 2 decimal places. When no member has a score, the container has no
  score.
- **Grade bands:** `A` ≥ `90`, `B` ≥ `80`, `C` ≥ `70`, `D` ≥ `60`, `F` < `60`.
- **Rule problems and the `Error Findings` gate:** When a scoring rule cannot
  run (for example, a Rego policy fails to compile or hits its step limit), the
  scorecard records a rule problem, marks the score incomplete, and counts the
  problem in `error_findings`. The default Rego workflow policy includes an
  **Error Findings** gate that fails when `error_findings > 0`. An unscored
  item passes the score floor gate with the detail `no score`.
- **Rubric and digest:** Every scorecard carries its rubric: the formula lines,
  the grade bands, each weighted rule with its source and the layer that set its
  weight, and a SHA-256 digest. The digest is a human label and not a proof of
  equal rules.

### Old scores and new scores

Because requirement findings are now averaged per requirement part instead of
subtracted flat from one document total, and unscored documents no longer
default to `100`, existing scores can shift:

| Case | Old score | New score |
| --- | --- | --- |
| Spec with 3 requirements, 1 missing a scenario (`-8`) | `92` (flat deduction) | `97.33` (mean of `100`, `92`, `100`) |
| Proposal with 1 deprecated synonym (`-15`) | `85` | `85` |
| Change with 4 documents (`85`, `100`, `97.17`, `100`) | `95` (integer truncation) | `95.54` (exact decimal mean) |
| Knowledge Base document selected by no scoring rule | `100` (default) | `No score` (`Unscored`) |
| Proposed requirements specification with no requirements (`-25`, error) | `75` | `75`, and **Error Findings** gate fails |

Review the `min_scorecard` floor in `.mission-control/workflow.toml` after
upgrading, because per-part averaging raises scores on specs with many clean
requirements while the **Error Findings** gate now blocks error findings and
rule problems.

### Configuration scope and file limits

- The server reads configuration only from the committed project files of the
  workspace (such as `mission-control.toml` or
  `.config/mission-control/config.toml`), and not from
  `mission-control.local.*`, the user file, the system file, or environment
  variables. A setting in those local or personal places can make a
  `mission-control kb validate` result different from the `Scoring` tab.
- A rule pack or standalone Rego policy of a bundle layer must be inside the
  folder of that bundle. Both `kb validate` and the server refuse a
  configuration file or source that is not a regular file or is larger than
  2 MiB (256 KiB for a rule pack), and refuse a source that a project file names
  outside the workspace root, before reading it.

### Comparing the web UI Rules view with `kb rules list` and `kb validate`

The **Rules** view in the Knowledge perspective (`read_rule_plan`) shows the
exact rule plan that the server builds for scores of the same scope and
committed files. Comparing it with `mission-control kb rules list` or
`mission-control kb validate` can differ for four reasons:

- **Command-line options:** `kb rules list` and `kb validate` accept
  command-line sources and overrides (`--use`, `--severity`, `--skip`) that the
  server never reads.
- **Server-added product profiles:** The server automatically adds the
  `openspec` profile, `openspec-quality`, and the workspace `dictionary` rules
  to the policy root when the configuration does not already name them.
- **Configuration files:** `kb validate` reads the system file, the user file,
  `mission-control.local.toml`, and environment variables, whereas the server
  reads only the committed project configuration files in the workspace root.
  As a result, `kb validate` reproduces findings past the **Rules** view's
  50-finding-per-rule display cap only when it builds the same plan from the
  same committed sources, settings, and scope.
- **Inactive rules:** `kb rules list` omits rules that are turned off or
  replaced, whereas the **Rules** view shows them (under **All** and **Not
  active**) together with the layer step that disabled or replaced them.

### Upgrade and compatibility notes

- **Pack `weight` key and rollback:** Rule packs now accept `weight` on rules.
  An older release refuses any pack with `weight` and drops all its rules, so
  remove every `weight` key from your packs before rolling back to an older
  release.
- **Requirement headings:** `kb validate` no longer reports a requirement
  heading inside a list item or a block quote.
- **Bundle pack vocabulary trust:** A rule of the policy root without
  `trust-lower-facts` no longer uses the vocabulary of a bundle pack, so
  `kb validate` reports a field that only a bundle pack defines.
- **Bundle-layer product profiles:** A built-in profile of the product named by
  a bundle layer now applies to the documents of that bundle for each rule.
- **File safety limits:** `kb validate` refuses a configuration file or a source
  that is not a regular file or is larger than 2 MiB, a pack larger than
  256 KiB, and a source that a project file names outside the workspace, before
  reading it.

## On Windows

The `kb` commands run on Windows, Linux and macOS. A check of a bundle in
PowerShell:

```powershell
PS C:\Users\ana> mission-control kb validate kb
kb\decisions\0001.md:1: warn markdown-not-concept: the Markdown file has no non-empty `type` and is not a concept
0 errors, 1 warnings, 0 info in 2 documents: the check passes
```

### Paths on the command line

A path on the command line can have these forms:

| Form | Example |
| --- | --- |
| A drive and `\` or `/` | `C:\Users\ana\kb`, `C:/Users/ana/kb` |
| The same path in double quotes | `"C:\Users\ana\kb"` |
| `\\?\` and a drive | `\\?\C:\Users\ana\kb` |
| A root without a drive, on the drive of the working folder | `\code\docs` |
| A relative path with `\` or `/` | `docs\decisions\0001.md`, `docs/decisions` |

On a folder that ignores case (the Windows default), `C:\Code\Docs` and
`c:\code\docs` are one folder, and Windows reads `docs.` as `docs`. The command
loads and reports such a folder one time.

The command refuses these forms with the exit code 2:

```text
mission-control: the path 'C:docs' has a drive and no '\' after it. Windows reads it from the current folder of drive C:, which the command cannot know. Give 'C:\<folder>\docs', or a path without a drive.
mission-control: the kb commands do not read a network path yet: '\\fileserver\team\kb'. Map the share to a drive letter, or copy the files to a local folder.
mission-control: 'NUL' is not a path of a file or a folder.
```

The second message is also for `\\?\UNC\fileserver\team\kb`, and for a working
folder on a network share, with the exit code 1. The third is for a device name
such as `NUL` or `con.md`, a name with `:` such as `a.md::$DATA`, a name of only
dots such as `...`, and `\\.\x`.

On Linux and macOS, `\` is a character of a name, so a target with `\` stops with
the exit code 2:

```text
mission-control: the path 'notes\old' has a name with '\', which the kb commands cannot read.
```

### Paths in committed files

| Key | File |
| --- | --- |
| `kb.use` | a project file |
| `file` of an extension | a project file or the user file |
| `fixture` of a test case | a rule pack |

In these keys, `\` and `/` both separate names on each system. In TOML, write
such a path in single quotes (`'rules\notes.yaml'`), because `\` starts an escape
in double quotes.

### Paths in the output

The text output names a path below the working folder with `\`, such as
`docs\decisions\0001.md:2:`, and else the absolute path. A JSONL record uses `/` on
each system, such as `"source":"rules/notes.yaml"`, so a project has the same
records on Windows and Linux.

### Label of a bundle on another drive

A bundle outside the working folder has a label of its drive letter and names:
`D:\kb` has the label `D/kb`, which `--stdin` reads back.

### Hidden entries

Below the folder of a search, the command leaves out each name that starts with
`.`, and on Windows each entry with the attribute "hidden". A bundle below a dot
folder, such as a worktree in `C:\Users\ana\.t3\worktrees\repo`, is found.

### An entry that the command cannot read

The command stops with the exit code 1, and names the entry and the text of the
system, such as:

```text
mission-control: cannot read 'docs\locked.md': Access is denied.
```

Windows gives this text in the language of the system.

### Length of a path

The command opens a path of less than 260 characters on Windows. For a longer
path, the message names the path, its length and the limit. A target stops with
the exit code 2, and an entry inside a bundle with the exit code 1.

## Use the output in a pipeline

With `--format jsonl`, each line of standard output is one record: the version
`v` of the record type, and one key that names the type.

```json
{"v":"0.1.0","finding":{"severity":"warn","rule":"link-broken","subject":"document","bundle":"design","path":"/decisions/0001.md","line":6,"message":"the link to `/intents/0009.md` does not resolve"}}
{"v":"0.1.0","summary":{"errors":0,"warnings":1,"info":0,"fails":false,"checked":3}}
```

Select records with `jq`, and send them back to the command to check the same
documents and their neighbours again:

```shell
mission-control kb validate docs --format jsonl \
  | jq -c 'select(.finding.rule == "link-broken")' \
  | mission-control kb validate --stdin --related --format jsonl
```

A record type keeps its key when it changes. Before version 1.0.0, a change of
the minor part breaks compatibility and a change of the patch part only adds
fields. The [record schemas](../../apps/cli/schemas/README.md) describe each
type.
