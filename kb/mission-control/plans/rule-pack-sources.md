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
once. The configuration still explains which documents each check covers,
what it costs and whether it blocks validation.

**Design under discussion.** No file reference syntax is available yet.
Decide the authoring and loading contract before migrating a pack.

## What an author can do today

At [3ceeb765](https://github.com/moonrockz/mission-control/commit/3ceeb765a976246a20126602b425445badae7319)
a YAML pack can contain inline entry modules and a `rego-libraries` list.
Six checks in the [documentation pack](https://github.com/moonrockz/mission-control/blob/3ceeb765/rules/user-docs.yaml)
import helpers for prose, lists and visual pacing. The host shares Markdown
analysis for one validation. Each check compiles with its own directly
imported helpers and evaluates under its own budget. All linked modules see
that check's Rego data and input.

A standalone policy selected through `--use` can already be a `.rego` file.
It declares exports through metadata. Loading another standalone policy
does not supply a helper to an embedded check.

## Try the same edit three ways

| Choice | Author experience | Cost |
| --- | --- | --- |
| Inline everything | One portable YAML document, convenient for small checks | Rego tooling has to find code inside strings |
| **Explicit relative files** | Edit and test real modules. A reviewer can enumerate all inputs from the pack | A copied pack must include its referenced files |
| Discover modules in a directory | Fewer declarations when many files change | A stray file can change the policy. Discovery and precedence must agree on every host |

Start with explicit files for **both** entry modules and helpers. Keep inline
forms for examples and portable single-file packs. A team should be able to
move one helper at a time. Do not require a registry or a new service.

## Review the proposed authoring experience

This example is a sketch. The only proposed new spelling is `file`.
The path is relative to the YAML file, even if the command starts elsewhere.

```yaml
pack: editorial
rego-libraries:
  - file: lib/words.rego
rules:
  - name: brief-guide
    select: { type: Guide }
    weight: 5
    rego:
      markdown: true
      file: checks/brief.rego
```

In `lib/words.rego` the author defines a helper.

```rego
package lib.words

total(s) := count(regex.find_n("\\S+", s, -1))
```

In `checks/brief.rego` the author uses its package name. The import never
names a file or requests network access.

```rego
package check

import data.lib.words

deny contains "Add a worked example." if {
  words.total(input.document.markdown.prose) < 30
}
```

Choose one source per module. Reject a check that supplies both `file` and
`module`, or neither. Keep the rule name, severity, weight, selector, entry
rule, budget and Markdown option in the pack. Keep package identity in Rego.
Report both the declaration and the offending file and source location.

## One load must describe one policy

1. **Declare.** Parse the manifest without I/O. Resolve only explicit relative paths under the permitted pack directory. Reject absolute paths, traversal, symlink escapes, ambiguous aliases and unsupported locations. A path never changes a pack's trust layer.
2. **Read once.** The CLI, server or browser storage adapter supplies bounded source snapshots to the pure pack loader. Reapply containment when opening the file. Reject unreadable or changing inputs. A host without access must report that limitation. Never fall back to a stale or empty helper.
3. **Compile.** Check unused declarations too. Reject duplicate packages, missing imports, cycles and invalid entry rules. Keep existing count, UTF-8 size, repeated-link and step limits. Agree how files consume the source allowance before accepting the first reference.
4. **Identify.** Record the manifest, normalized paths, content digests, package identities, compiler settings and exact linked dependencies. An edit invalidates every dependent check even when the YAML is unchanged. A prior report keeps the old identities. A missing required source leaves qualification incomplete.
5. **Explain.** Let the maintainer inspect which checks use a helper, what changed and which results need fresh evidence. Preserve origin, revision and location in diagnostic output. A failed policy-root load must remain visible in the rule plan.

## Handoff and acceptance

**R1 · Knowledge maintainers.** Agree the file grammar, trust root and byte
accounting with CLI and browser maintainers. Inspect `pkgs/knowledge/packs`,
`apps/cli/command/rules.mbt` and the server's rule-plan loader. Start with
the existing list checks and compare an all-inline fixture with a mixed
pack and an all-file pack. Verify the same findings, severity, weights,
score and budget behavior through rules check, rules test and validation.

Change only the helper. Both list checks must change together while an
unrelated rule retains its inputs. Repeat with a missing, replaced,
oversized or escaping file and a conflicting package. A second pack with
the same package name must remain independent. Exercise native, JS, Wasm
and Wasm GC at the pure boundary and real storage adapters where supported.

**R2 · Standards maintainers, after R1.** Compare a pinned standards bundle
containing the file tree with an export that embeds a self-contained pack.
Try offline installation, a local override, a version conflict, an upgrade
and a rollback in a second repository. Require a matching reader and record
the provenance of every module. Leave remote import resolution, transitive
dependencies and classifier support for separate decisions.

**First question for the author.** Should teams also be able to point
several checks at different entry rules in the same file? The sketch keeps
the existing `rule` selector. Test shared module identity and separate
budgets before choosing whether to share compiled plans.
