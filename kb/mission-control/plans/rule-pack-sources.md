---
type: Proposal
title: Keep Rego in files beside a rule pack
description: Let a policy author edit one Rego file and see every affected check without copying source into YAML.
owner: Knowledge maintainers
---

# Keep Rego in files beside a rule pack

**Requested outcome.** A documentation maintainer opens a normal `.rego` file
in their editor, changes how list items are counted and runs the same pack
checks as before. Both list checks use the edit. A reviewer sees the change
once. The rule plan explains which documents each check covers, what
it costs and whether it blocks validation.

**Agreed direction.** Authors can choose inline Rego, a direct file path
or a named module. Several checks can select different entry rules from
one file and receive independent scores. Libraries may import other
libraries in the same pack. Library names can have several segments
independent of the file layout. Several files may contribute to one
library package. Authors can select files with globs and opt into
discovering checks from Rego metadata alongside explicit YAML checks.
These capabilities are design decisions awaiting implementation.

## What an author can do today

At [3ceeb765](https://github.com/moonrockz/mission-control/commit/3ceeb765a976246a20126602b425445badae7319)
a YAML pack can contain inline entry modules and a `rego-libraries` list.
Six checks in the [documentation pack](https://github.com/moonrockz/mission-control/blob/3ceeb765/rules/user-docs.yaml)
import helpers for prose, lists and visual pacing. The host shares Markdown
analysis for one validation. Each check compiles with its own directly
imported helpers and evaluates under its own budget. All linked modules see
that check's Rego data and input.
The current loader requires one module per `lib.NAME` package and
rejects imports of another library inside a helper.

A standalone policy selected through `--use` can already be a `.rego` file.
Rule-level `# METADATA` with `custom.okf.rule` exports a named check.
It can supply a title, description, severity and step budget. Loading a
standalone policy does not supply a helper to an embedded check.

## Choose where the Rego lives

| Choice | Author experience | Cost |
| --- | --- | --- |
| Inline source | Keep a small check in a portable YAML document | Rego tooling has to find code inside strings |
| Direct file | Open the file named by the check | A rename touches each check that names the path |
| Named module | Rename a shared file in one place | Readers follow the name to its declaration |

Allow all three forms in one pack so teams can move one check at a time.
An entry check still names one source. For helper libraries, an explicit
pattern can select a whole folder. No folders are scanned by default.

## Review the proposed authoring experience

For one check, put the path next to the entry rule. Resolve it relative
to the YAML file, even if the command starts elsewhere.

```yaml
rego:
  file: checks/guide.rego
  rule: too_short
  markdown: true
```

For two checks, name the file once. Moving it now changes just the
`guide` declaration. The two checks retain their names and settings.

```yaml
pack: editorial
rego-modules:
  guide: checks/guide.rego
rego-libraries:
  - files: "lib/words.rego"
rules:
  - name: brief-guide
    select: { type: Guide }
    severity: warn
    weight: 5
    rego:
      markdown: true
      ref: guide
      rule: too_short
      budget: 50000
  - name: unfinished-guide
    select: { type: Guide }
    severity: error
    weight: 10
    rego:
      markdown: true
      ref: guide
      rule: unfinished
      budget: 20000
```

In `lib/words.rego` the author defines a helper.

```rego
package lib.words

total(s) := count(regex.find_n("\\S+", s, -1))
```

In `checks/guide.rego` the author uses its package name. The import never
names a file or requests network access.

```rego
package check

import data.lib.words

too_short contains "Add a worked example." if {
  words.total(input.document.markdown.prose) < 30
}

unfinished contains "Finish the TODO in the guide." if {
  contains(input.document.markdown.prose, "TODO")
}
```

For a short guide containing a TODO, the reviewer sees both findings.
Removing the TODO clears the error and leaves the length warning.
With explicit YAML checks, adding a third Rego rule creates no new scored
check until the pack selects it. Omitting `rule` retains the existing
default of `deny`.

Keep the existing inline string shorthand. In a mapping, require exactly
one of `module`, `file` or `ref`. Resolve `ref` only in this pack's
`rego-modules` map. Reject duplicate names, unknown references and
ambiguous source choices. A misspelled name must never trigger a path
lookup. Keep the Rego package and imports independent of YAML names.
Report the check, declaration and source location when resolution fails.

## Let the Rego author publish a check

**Proposed syntax.** A team can keep the default settings beside the rule
and opt into discovery in the manifest. Use the same file selection rules
for `rego-rules` and `rego-libraries`. Only the former discovers checks.

```yaml
pack: readability
rego-rules:
  - files: "checks/**/*.rego"
```

In `checks/guide.rego`, the author gives the check a stable public name.
The Rego entry rule can keep its own name.

```rego
package readability

# METADATA
# title: Unfinished guide
# custom:
#   okf:
#     rule: unfinished-guide
#     severity: warn
#     budget: 20000
#     weight: 5
#     select:
#       type: Guide
unfinished contains "Finish the TODO." if {
  contains(input.document.body, "TODO")
}
```

The proposed additions are pack discovery, `custom.okf.weight` and
`custom.okf.select`. Existing standalone exports receive the collection
in `input.documents`. A selected pack check also gets `input.document`.
Do not rely on today's standalone reader to apply a selector or score
this example.

**Recommended behavior for review**

- Discover only rule-level `custom.okf.rule` exports from opted-in files.
  Skip unannotated helpers. Keep classifiers separate. Reject an export
  declaring both a classifier and a check.
- Without a selector, preserve standalone evaluation once per collection.
  With a selector, run once per matching document. Never infer the mode
  from a rule's source or silently discard an unsupported selector.
- Treat metadata as defaults. Permit explicit pack settings to refine
  them by public rule name. Apply inherited policy and host limits to
  the result. Show the origin of each effective value and any refusal.
- Reject duplicate public names within a pack, including collisions with
  explicit YAML checks. Use a distinct override declaration for intentional
  changes. Never resolve competing definitions by file order.

## Tune a check without editing Rego

**Agreed direction.** A pack can override settings and parameters by
public rule name. Projects can refine permitted values. The rule plan
must explain the effective settings and any changes it refused.

Today, `user-docs-long-paragraph` in `rules/user-docs.yaml` uses 100
words in both the comparison and the finding. Suppose a team wants
an 80-word limit. Once the rule author exposes that parameter, the
team could use this proposed pack fragment.

```yaml
overrides:
  user-docs-long-paragraph:
    weight: 15
    parameters:
      maximum_words: 80
```

An 81-word paragraph should trigger a finding that names the 80-word
limit. A paragraph of exactly 80 words should pass. Changing only the
weight changes the score impact of the finding. Changing the limit
changes which paragraphs produce findings.

**Recommended resolution for review**

1. Start with the rule author's declared defaults. Resolve pack overrides
   and then permitted project settings by rule and parameter name. Keep
   unspecified values. Apply inherited constraints throughout.
2. Validate names, types and allowed values before evaluation. Reject
   an unknown rule or parameter. A refused policy change should preserve
   the authorized value and explain who set it. Never infer that a larger
   or smaller number always makes a check stricter.
3. Expose only the current check's resolved values through
   `input.parameters`. Helpers called by that check see the same values.
   Use `input.parameters.maximum_words` in both the comparison and the
   message. Keep the entry rule callable without function arguments.
4. Include effective parameters in evaluation identity. Invalidate only
   affected evaluations and their dependent scores. Preserve the origin
   of each setting in the report, including when a default supplied it.

## Inspect a parameter before changing it

**Agreed direction.** A rule exposes its parameter definitions for
inspection without running the check. The CLI, generated documentation
and configuration forms should use the same definitions. Start with
strings, integers, decimals, booleans, enumerations and lists. Defer
nested objects until a rule needs them.

**Proposed metadata fragment** for the paragraph check above

```rego
# METADATA
# custom:
#   okf:
#     rule: user-docs-long-paragraph
#     parameters:
#       maximum_words:
#         type: integer
#         description: Maximum words per prose paragraph
#         default: 100
#         minimum: 10
#         maximum: 500
```

When the project owner inspects this rule, show the description, the
allowed range of 10–500 words, the default of 100 and the effective
value of 80. Link the declaration and the override to their source
locations. Show whether the owner can edit the setting. A valid value
still needs permission to replace a protected value.

Validate the definition itself before accepting overrides. A bad default
must be visible even if the project supplies a valid replacement. Check
enumeration membership and list item types. Identify the parameter and
offending value's location in each diagnostic.

## Explain why a check could not run

**Agreed direction.** Provide a usable default when possible. When only
the project knows the right value, let the rule author require it.
For example, a team checking links in a guide supplies its own approved
domains. The proposed declaration lives under `custom.okf.parameters`.

```yaml
approved_domains:
  type: list
  items: string
  description: Domains the project permits in published guides
  required: true
```

| Situation | What the reviewer sees |
| --- | --- |
| No paragraph limit supplied | The check runs with its declared default of 100 words. |
| Required domain list missing | The check is incomplete. Identify the rule, the missing setting and where to supply it. |
| Domain list supplied as a string | Configuration validation fails before evaluation. Identify the setting and expected type. |
| Valid list supplied and a link points outside it | The check runs and reports the offending link in the guide. |

Missing or invalid configuration earns no pass and incurs no document
penalty. Keep the gap visible in the scorecard. For example, if four
checks pass and a fifth required check lacks its domain list, show
**Incomplete · 4 of 5 checks evaluated**. Keep the four results visible.
When the owner supplies the list, evaluate the affected check before
crediting it. Never infer that the guide changed because its coverage did.

## Share one value across checks and packs

**Agreed direction.** A pack can declare a typed parameter for several
checks. A project can supply one value to several packs. Each reference
must be explicit, type compatible and traceable to its source.

**Proposed pack fragment.** The editorial pack declares one input. Both
checks receive it as `input.parameters.domains`.

```yaml
pack: editorial
parameters:
  approved_domains:
    type: list
    items: string
    required: true
overrides:
  external-links:
    parameters:
      domains: { ref: approved_domains }
  approved-references:
    parameters:
      domains: { ref: approved_domains }
```

**Proposed project fragment.** The owner connects one project setting to
two packs. Both bindings are explicit, even though the editorial pack
uses the same name as the project.

```yaml
parameters:
  approved_domains:
    type: list
    items: string
    value: ["docs.example.org", "support.example.org"]
bindings:
  editorial:
    approved_domains: { ref: approved_domains }
  architecture:
    reference_hosts: { ref: approved_domains }
```

**Agreed scope rule.** Matching names never connect settings. The key
under `bindings.editorial` names the pack input. Its `ref` names the
project value. Remove that binding and the two editorial checks become
incomplete because the pack requires a list and has no default. The
architecture pack keeps its binding. A pack with a default would keep
that default in the absence of a binding or other authorized override.

**Recommended controls.** Only the project owner or a delegate can bind
a project value. An installed pack cannot enumerate project settings.

- Validate the source type, list item type and each consumer's constraints
  before evaluation. Apply inherited permissions to each binding. Report
  an unknown reference as a configuration error. A declared required input
  with no value leaves its dependent checks incomplete.
- Show the route from `external-links.domains` through
  `editorial.approved_domains` to the project's `approved_domains`. Let the owner
  inspect all affected checks before changing the shared list.
- When the owner removes `support.example.org`, mark every dependent
  assessment stale and rerun checks whose effective inputs changed.
  Recompute their scorecards and keep the old evidence. The independent
  paragraph check remains eligible for reuse.

## Share the source and keep separate results

Resolve all forms to the same module representation with source origin.
Read the same path once per pack snapshot, including when a direct path
and a named reference select it.
Each check keeps its own name, applicability, input options, budget,
findings and score. A budget exhausted by one check must be visible and
leave the other check's full allowance available.

Record the selected entry rule in each check's identity. An edit to the
shared file invalidates both checks initially. Changing one weight requires
rescoring that check and the aggregate. It leaves the other check's input
unchanged. Sharing compilation is an optimization to measure separately.

## Give helpers names that survive a move

Keep `lib.words` valid and allow longer names such as `lib.markdown.lists`.
The Rego package declaration gives a library its identity within the pack.
Moving the source from `helpers/lists.rego` to `editorial/items.rego` changes
the pack's file reference and recorded origin. Existing imports still work.

Two libraries may end in `lists`. Give them distinct local names when
using both in one module.

```rego
import data.lib.markdown.lists as markdown_lists
import data.lib.html.lists as html_lists
```

Match the complete declared package. Importing `data.lib.markdown` never
pulls in all its children. If only `lib.markdown` exists and it defines
a rule called `lists`, import the package and use `markdown.lists` in the
rule body. Reject conflicting local aliases and identify both imports.

## Split a library without changing its callers

An author moves the list and paragraph helpers into separate files.
Both declare `package lib.markdown`. A check still needs only one
`import data.lib.markdown` to call `markdown.lists(body)` and
`markdown.paragraphs(body)`.

**Proposed manifest.** Use a single pattern for the two files. Each
Rego declaration determines which package its file contributes to.

```yaml
rego-libraries:
  - files: "lib/markdown/*.rego"
```

- **Membership.** Group distinct selected library files by full package
  name within this pack. Keep independently scored entry modules separate.
- **Compilation.** Preserve each module's local imports and source locations.
  Follow dependencies from every member. Compile the modules together and
  report conflicting definitions with their locations. File order cannot
  select a winner.
- **Cost.** Count the UTF-8 bytes of every member once per importing check,
  even when several paths reach the same package.
- **Reuse.** Record a stable, order-independent list of member paths and
  content digests. Adding, removing or editing a member invalidates every
  direct and indirect consumer of the package. Even a check that only
  calls `lists` must rerun after an edit to `paragraphs.rego`. Leave
  unrelated checks eligible for reuse. Measure the cost before tracking
  dependencies at individual rule level.

## Select files with one pattern language

Keep `rego-libraries` as a list. A string item always means inline Rego,
even when it looks like a path. Only a mapping with `files` requests file
selection. Accept a single string or a list of strings for `files`.
Treat `files: "lib/**/*.rego"` exactly like `files: ["lib/**/*.rego"]`
before matching paths, applying exclusions or counting bytes.

Use the existing rule scope conventions for `*` and `**`. Resolve library
paths from the pack's folder. A pattern expresses whether to descend
into subfolders, so authors need no `directory` or `recursive` setting.

```yaml
rego-libraries:
  - files: ["lib/common.rego", "lib/markdown/*.rego", "lib/statistics/**/*.rego"]
    exclude: ["lib/statistics/experimental/**"]
```

| Selection | Files included |
| --- | --- |
| `lib/common.rego` | Only that file. A missing exact path is an error. |
| `lib/markdown/*.rego` | Rego files directly under `markdown`. A single star stays within a name. |
| `lib/statistics/**/*.rego` | Rego files directly under `statistics` and at any depth below it. A whole `**` segment matches zero or more folders. |

**Proposed resolution rules.** Match case sensitively using `/`. Limit
selection to regular `.rego` files and skip `*_test.rego` by default.
Within a list, take the union of matches, then apply exclusions. An
overlap contributes the same normalized path once. Reject duplicate
literal declarations and report a pattern that selects no eligible files.

Bound the scan before reading sources. Fail on an incomplete scan or
an escape from the pack root. Sort the final paths and record each digest.
Show which pattern selected each file and which files joined or left
the pack since the last run. A new matching file can change behavior
even when the YAML and previously selected files are unchanged.

## Follow a helper through its imports

Keep entry modules in `rego-modules` and helpers in `rego-libraries`.
An author declares each helper once, inline or by file. Both checks and
helpers use whole-package imports to select a declared library. A YAML
alias names an entry module only. An import never discovers a file.

Suppose two helpers use the same definition of a word.

```text
guide check
├── lib.paragraphs ── lib.words
└── lib.lists ─────── lib.words
```

The check links three libraries. The two routes to `lib.words` count
once for that check. A second check importing just `lib.lists` links
two libraries. Editing `lib.words` invalidates both checks. Editing
`lib.paragraphs` affects only the first.

- **Resolve locally.** Index all declared packages before following imports.
  Declaration order must not change the result. Only explicit imports add
  dependencies. Resolve aliases to package identity before counting.
- **Explain failures.** Validate unused declarations too. Report a missing
  package or a cycle with the import chain and source locations. Reject a
  self-import. A second route to an already resolved package is valid.
- **Bound work.** Traverse each reachable package once per check. Preserve
  the pack's 262,144-byte linked library allowance, counting UTF-8 source
  again for a separate check. Bound graph traversal even during validation
  of unused helpers. Helper calls spend the calling check's step budget.
- **Preserve evidence.** Record the reachable packages and their source
  digests with each check. Show why each indirect dependency was included.

## One load must describe one policy

1. **Declare.** Parse the manifest without I/O. Resolve declared paths and patterns under the permitted pack directory. Reject absolute paths, traversal, symlink escapes, ambiguous aliases and unsupported locations. A path never changes a pack's trust layer.
2. **Read once.** The CLI, server or browser storage adapter supplies bounded source snapshots to the pure pack loader. Reapply containment when opening the file. Reject unreadable or changing inputs. A host without access must report that limitation. Never fall back to a stale or empty helper.
3. **Compile.** Check unused declarations too. Reject duplicate file declarations, conflicting definitions, missing imports, cycles and invalid entry rules. Keep existing count, UTF-8 size, repeated-link and step limits. Agree how files consume the source allowance before accepting the first reference.
4. **Identify.** Record the manifest, normalized paths, content digests, package identities, compiler settings and exact linked dependencies. An edit invalidates every dependent check even when the YAML is unchanged. A prior report keeps the old identities. A missing required source leaves qualification incomplete.
5. **Explain.** Let the maintainer inspect which checks use a helper, what changed and which results need fresh evidence. Preserve origin, revision and location in diagnostic output. A failed policy-root load must remain visible in the rule plan.

## Milestones and acceptance checks

Each milestone describes a proposed outcome. Record the revision, commands,
observed results and gaps for each one. Exercise native, JS, Wasm and Wasm GC
at the pure boundary and real storage adapters where supported.

### R1.1 · Edit checks and helpers in external files

**Knowledge maintainers.** Agree the file grammar, trust root and byte
accounting with CLI and browser maintainers. Inspect `pkgs/knowledge/packs`,
`apps/cli/command/rules.mbt` and the server's rule-plan loader. Start with
the existing list checks and compare inline, direct, named and mixed
fixtures. Verify the same findings, severity, weights,
score and budget behavior through rules check, rules test and validation.
Rename the shared file and update its declaration. Verify both checks
still run. Reject unknown names and combinations of source keys.

Compare a scalar and a one-item list for both a literal path and a glob.
Verify identical selections, findings and byte charges. A path-like
string directly in `rego-libraries` must never initiate a file read.
Compare exact paths with equivalent globs across storage adapters. Check
direct and nested matches, exclusions, test files, overlaps, empty results
and interrupted scans. Add and remove a matching file without touching YAML.
Reject missing, replaced, oversized or escaping files.

### R1.2 · Compose a library across files and packages

**Knowledge maintainers, after R1.1.** Use the same source snapshots.
Move a nested package without editing imports. Test two packages ending
in `lists` with and without distinct aliases. Preserve flat packages and
reject an import that names only a rule within a declared package.
Split one library across files and reverse their order. Verify unchanged
results and byte charges. Edit one member and check invalidation through
an indirect import. Distinguish a removed declaration from a listed file
that went missing. The latter must fail the load.

Exercise the shared dependency above with reordered declarations and
aliases. Test a missing indirect import, a cycle in unused helpers, a
long chain and the linked byte limit exactly at and one byte over the cap.
Reject conflicting definitions. A second pack with the same package name
must remain independent.

### R1.3 · Discover named checks from Rego metadata

**Rule pack maintainers, after R1.1.** Use single-file fixtures to start.
Compare an explicit check with a metadata export on a matching guide and
an unrelated document. Verify identical findings, severity, score and
budget. Confirm a collection rule runs once, helpers stay private and
duplicate names fail. Show a permitted override and a refused attempt
to weaken inherited policy. Keep the standalone reader's tests passing.

### R1.4 · Configure typed parameters and shared values

**Configuration maintainers, after R1.3.** Use the paragraph limit and
approved domains examples.
Test the 80 and 81 word cases, an unchanged default, an unknown parameter,
an invalid type and a policy refusal. Give two checks sharing a module
different limits and verify isolation. Compare the work repeated for a
threshold change with a weight-only edit.
Inspect the paragraph parameter without executing the rule. Compare the
declared range, default, resolved value and origin across readers. Cover
invalid defaults, inverted bounds, unknown enum values and a list with
one invalid element.

Omit a required list, supply a scalar, then supply a valid list. Verify
the first two cases never evaluate the check or penalize the guide.
Confirm the final run reports only actual link violations and updates
coverage without losing the earlier record.
Declare `approved_domains` in the project and the editorial pack. Verify
that only adding the explicit binding supplies the project value. Remove
it and check that the architecture binding remains effective. Test a
missing reference, incompatible item types and a refused binding.

### R1.5 · Preview the impact of a change

**Reporting maintainers, after R1.2 and R1.4.** Trace a check to its
entry rule, imported files, effective parameters and policy decisions.
Change the shared domain list and compare the preview of affected checks
with actual invalidation. Explain why an unrelated result is reusable.
Change only the helper. Both list checks must change together while an
unrelated rule retains its inputs. Preserve the earlier assessment.

### R2 · Install the same rule in another project

**Standards maintainers, after R1.5.** Compare a pinned standards bundle
containing the file tree with an export that embeds a self-contained pack.
Try offline installation, a local override, a version conflict, an upgrade
and a rollback in a second repository. Require a matching reader and record
the provenance of every module. Leave imports across packs, remote
resolution and classifier support for separate decisions.
