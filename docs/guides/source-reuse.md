---
title: Assess source reuse
summary: Compare a change with an earlier revision, find a shared implementation and check the evidence for reuse.
order: 12
---
# Assess source reuse

Use `mission-control dry` before a review to see which copies a change adds.
The trial can suggest a function to call and tell you which checks are missing.
It leaves your files and delivery status unchanged.

## Try a Scala change

Install [Mission Control](getting-started.md) and check that
`mission-control dry --help` lists the provider options. From the root of a
matching Mission Control checkout, run the sample with a shell that supports
input redirection.

```shell
mission-control dry < checks/drafts/dry/fixtures/scala3-copy.json
```

The new method `advance` in `Writer.scala` repeats `next` in `Shared.scala`.
The sample declares that the writer can depend on the shared package. The
trial counts one copy across JVM, JavaScript and native builds.

| Result | How to read it |
| --- | --- |
| Match confidence of 80 | Equal body tokens earn 60 points. Equal written signatures earn 20. No behavioral test was supplied. |
| Reuse confidence of 92 | The target is public, the sample permits the import, the targets agree and the signatures match. Substitution remains untested. |
| Change score of 90 | A single new group costs 10 points. Existing debt and moves cost zero. |
| Partial coverage | The scanner can locate possible uses. It cannot certify a complete list of callers. |

These points measure the evidence available under a rubric. They have no
statistical calibration. Check the proposed dependency and run the tests that
exercise both implementations before you replace one.

## Compare your sources

Supply one UTF-8 JSON object on standard input. Use the sample as a template.
Select only source text that you have permission to analyze. The command
reads the supplied text directly. It does not fetch Git revisions or open
paths listed in the snapshot.

1. Set `format` to `1`. Put both revisions in `files`. For an added file,
   supply only its candidate entry. For a deletion, supply only its base entry.
2. Give each entry a `side` of `base`, `candidate` or `reference`. A reference
   is a permitted comparison source on both sides. Supply `repo`, `revision`,
   `id`, `path`, `language`, `package_name`, `targets` and `text`.
   Keep the same resource ID on a rename. Use a different ID for a copy.
3. Use `moonbit` or `scala3` for the built-in scanners. Give each file one
   list of target names. Include the package manifest or policy citation in
   the caller's `dependencies` map. For example, `{"ui":"allow:moon.pkg:9"}`
   says the caller can use the UI package on all listed targets.
   Use `deny:` with a reason to record a restriction.
4. Leave private resources out entirely. Set `withheld` to the number omitted.
   For a generated file or test fixture, set `exclude` to the reason and
   leave `text` empty. The provider never receives excluded entries.

Use `tags` to label named definitions. The values `component` and
`abstraction` describe reuse candidates. Apply the same `decision:tax-rounding`
tag to two implementations of one domain rule, or `parity:wire-format`
to intentional ports of a contract. The latter carry no debit.

> [!IMPORTANT]
> The caller supplies the revision, package and policy facts. Verify them
> against the build. A target list alone does not prove that a build passed.
> Keep the snapshot under 2 MiB with at most 256 files and 512 definitions.

## Read the evidence

Save a versioned JSONL record when you need the exact locations or want to
compare the result with another run.

```shell
mission-control dry --format jsonl < checks/drafts/dry/fixtures/scala3-copy.json > report.jsonl
```

Open `dry.report` and read its `assessment`. The file numbers in `findings`
and `symbols` are zero-based indices into `files`. A range starts at
`start` and stops before `end`. Count Unicode code points after normalizing
line ends. The report includes fingerprints and omits the source text.

- Check `status`, `focus`, `target` and the contributions under `evidence`.
  A missing dependency citation between packages prevents direct reuse advice.
- A null `caller_count` means that the list is incomplete. A null
  `change_score` means that a required check is missing or attribution is
  uncertain. Check `missing` and `diagnostic`.
- A successful report exits with 0, including findings. Invalid input exits
  with 1. A command usage error exits with 2.

The built-in scanners compare named functions and simple Scala methods.
They can miss nested functions, overloads, complex expressions, renamed
parameters and behavior expressed in different code. They do not type-check
imports, infer effects or compile the source.

## Select a rubric

The optional `rubric` field takes the complete object in
`standards/trial/dry/rubric.json`. Pick a distinct version for changed
weights. Each confidence measure has a maximum of 100. Missing facts earn
zero points. Set `require_references` to `true` to require a complete caller
list before you accept a change score.

To try the shared vocabulary and rubric in a **fresh** project, copy the
`standards/trial` directory next to it and use a version of
`mission-control-tools` that lists `standards` in its help.

```shell
mission-control-tools standards install --selection ../trial
mission-control-tools standards check
mission-control dictionary show "Match confidence"
```

Use the installed `rubric.json` under `.mission-control/standards/<digest>/`
as the value of `rubric` in the snapshot. Installation alone leaves the
command defaults unchanged. In a project with an existing lock, compose
the selection before an explicit update.

## Inspect DRY in Delivery Review

Point `mission-control.toml` at a workspace-confined snapshot file (at most 2 MiB,
using the same UTF-8 JSON format as `mission-control dry` input; its resolved path
must stay inside the workspace) to inspect source reuse and live Rego delivery
decisions inside the web UI:

```toml
[dry]
snapshot = "fixtures/dry-snapshot.json"
```

Create `fixtures/dry-snapshot.json` from the template in
[Compare your sources](#compare-your-sources) (or copy a sample such as
`checks/drafts/dry/fixtures/scala3-copy.json`), then open
**Delivery -> Review -> Decision & DRY** (or use **Find reusable code**,
**Compare source**, or **Explain the score** on a focused work card in **Today**,
which opens the matching change when its slug matches the work item, or the last
selected change otherwise).

| Sub-tab | What you see |
| --- | --- |
| **Finding** | Advisory change score, match and reuse confidence meters, candidate vs target code locations, and the first blocking mandatory reason (open **Scoring rules** to see all blocking checks). |
| **Compare source** | Side-by-side line-numbered excerpts sliced from the snapshot by Unicode code points. |
| **Scoring rules** | Real analyzer contribution factors, honest dimension scores (such as `90 / 100` when assessed, or `Incomplete` / `Not assessed` without invented points), and live Rego **Decision replay** digests and checks. |

DRY findings stay **report-only (advisory)** and never block delivery on their
own. When `[dry]` is omitted, **Decision & DRY** shows no DRY score while
keeping mandatory Rego checks and review approval gates visible.

## Next steps

- [Supply a collection provider](extensions.md#analyze-source-across-files) for compiler evidence.
- [Inspect shared terms](domain-terms.md) and their origins.
