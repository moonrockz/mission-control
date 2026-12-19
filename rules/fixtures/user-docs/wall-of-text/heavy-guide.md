---
type: Guide
title: Heavy Specification Guide
description: A guide that passes basic structure checks while hiding walls of text behind long bullets and long unanchored stretches.
---
# Heavy Specification Guide

Trace explicit dependencies across local folders without modifying your workspace.

## Quick lookup

| Field | Interpretation |
| --- | --- |
| `depends-on` | Explicit prerequisite edge followed in reverse during queries. |
| `source` | Display reference pointing back to the defining document. |

```sh
tool impact workspace concept --dictionary suite=../suite/dictionary
```

## Working with external folders

Keep the default layout when one team owns every definition and requirement in a single checkout. When another team maintains shared vocabulary or product requirements in a separate repository, pass each folder explicitly on the command line so you avoid duplicating files or maintaining fragile symbolic links across local clones during day-to-day maintenance.

Relative paths resolve from your current working directory, and every selected folder contributes all matching files to the in-memory graph before any traversal begins. If two folders define conflicting preferred labels or descriptions for the same identifier in the same language, the query stops and reports the exact conflict rather than silently picking one winner over the other.

Remember to keep saved forecast history outside every selected input folder so repeated inspection runs never alter the baseline digest or leave unexpected files inside version-controlled source trees. Moving a checkout to another parent directory keeps the same logical paths and baseline digest as long as you keep the same folder name on subsequent commands.

## Detailed output contract

- `baseline` is a SHA-256 digest of the relative names and bytes of all contributing input files, each prefixed by a four-byte big-endian length so the loader reads dictionary files first, then graph files, then requirement maps and their linked documents in relative path order while keeping unrelated Markdown files out of the digest and rejecting any concurrent modification detected on a second read.
- Each report begins with the queried concept and lists every reachable dependent using a breadth-first traversal that picks one deterministic shortest path by sorting competing edges on subject, predicate, and source file before emitting steps from prerequisite to dependent.
- Mapped subjects include trace metadata describing whether the node represents a requirement, a planned check, or an implementation claim along with the revision identifier, evidence reference, and stated limits recorded in the source document.
- Coverage counts distinct publishing routes inside the selected scope, including the root when applicable, so a failing observation increases the observed count while leaving the passing count unchanged and an absent observation stays unknown.
- Comparison differences list both root identifiers and every reachable subject unique to each scope, remaining null for single-concept queries while workspace gaps collect every unresolved dependency across the entire loaded graph.

## Additional constraints and lifecycle rules

Keep your local declarations trustworthy because the offline reader accepts assertions from the workspace without authenticating producers or verifying external file contents behind source links. Every input file is loaded directly into memory, and no network requests are made to resolve identifiers or fetch remote schemas while evaluating a query.

When a document moves or a heading changes, its generated workspace identifier changes with it. Update any saved references or rerun your planning comparison against the new revision before relying on earlier applicability assessments, because stale identifiers no longer match the updated graph nodes during reassessment.

Reopening an older history archive created before scorecards or applicability checks existed returns empty assessment lists for those earlier forecasts so historical conclusions are never fabricated retroactively. Teams comparing forecasts across tool upgrades should review the baseline digest alongside each saved version to verify which inputs changed between runs.

### Automation and exit status

For automation scripts, pass `--json` as the final argument after all positional arguments and folder selections so downstream tooling can parse structured output cleanly. Standard output carries the formatted report while standard error carries argument, lookup, and input validation failures without mixing diagnostics into machine-readable payloads.

A successful query always exits with status zero even when workspace gaps exist so pipelines can inspect open gaps explicitly. Unreadable files or malformed inputs exit with status one, while unknown flags, ambiguous labels, and missing subjects exit with status two so callers can distinguish broken inputs from command-line mistakes.

Teams integrating offline queries into continuous verification should archive the JSON payload alongside the baseline digest so reviewers can compare route counts, open responsibility gaps, and trace metadata across consecutive revisions without re-running queries against older working copies or reconstructing transient terminal logs after a build completes.
