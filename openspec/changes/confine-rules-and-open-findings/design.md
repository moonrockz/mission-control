# Design

## Context

The server lists paths outside bundles without reading their text. The list contributes to the evaluation digest. Rules shows up to 50 findings for a rule. Problems already routes typed subjects to readers and editors. The Findings tab renders static list items.

## Goals / Non-Goals

Keep rule selection consistent across command, server, scores and views. Preserve existing readers and the normal workspace access limits. Do not add a file browser or give custom policies a new way to read files.

## Decisions

### CFG-1. Select the subjects of a rule

Use “target” for a subject that a rule checks. The scope of the inspector still identifies the plan under inspection. These are settings on existing rules, with no new dictionary concept.

Add this project file at `mission-control.toml` for the repository. The first two roots contain existing fixture bundles. The last reserves a conventional knowledge folder.

```toml
[kb.scope.stray-markdown]
targets = ["tree:rules/fixtures/user-docs", "tree:tests/okf-fixtures", "tree:kb"]
exclude = [
  "path:kb/generated/**",
  "path:tests/okf-fixtures/README.md",
  "path:tests/okf-fixtures/morphir/kb/bundles/morphir/README.md",
]
```

For example, `kb/notes.md` is in scope even when it has the name `README.md` instead. Root and package READMEs are outside. A global filename exemption would lose that distinction. Use `kb.exclude` for shared exclusions. YAML has the same lists and maps. A bundle can use `x-mission-control.scope` with the same rule keys. Merge configuration files by rule and replace each supplied list as a unit. Retain its origin.

Parse settings into immutable selector variants in OKF. Keep wire strings at the boundary. Match canonical workspace paths, with the bundle root prepended exactly once to bundle paths. Resolve CLI paths against the selected project root or the working directory when absent. An external target has no workspace path. A missing attribute cannot match. Use the existing bundle label and resource kind identifier without guessing from extensions. Use a segment matcher with bounded dynamic programming. Reject unknown tags, empty operands, absolute or noncanonical paths and malformed wildcards with a configuration finding. Ignore the complete invalid entry and retain the previous valid setting.

### PLAN-1. Keep the policy root in control

Without a permit, refuse any bundle scope entry for an inherited rule, even one that appears equivalent. This avoids trying to prove inclusion of two glob languages. Allow a bundle to scope its own new rules. With a permit, replace the supplied lists for that bundle only. Shared exclusions always win. A bundle cannot change selection for stray files, which have no owning bundle. Apply the effective scope of a replaced rule to its replacement as an additional condition.

### EVAL-1. Keep context and filter subjects

Use one predicate in OKF before per-subject dispatch and on emitted subjects before deduplication, scoring, counts, sorting and limits. Aggregate checks retain the full reference graph. Preserve plan, load and configuration diagnostics. A rule scope controls findings and is not an access permit. Include effective settings and source changes in cache invalidation.

For the server scan, use the policy root plan. Prune disjoint literal trees where possible. Match paths before charging the stray file limit. Keep the existing traversal bounds, skip directories, truncation signal and no-bundle guard. Keep CLI target discovery intact. Intersect the requested set with rule eligibility.

### UI-1. Explain and open a finding

Show targets, exclusions, origins and refused overrides in Rule and Layers. Adapt a typed finding to the same subject, source and line as a problem. Load destination lists on demand from either entry point. Use a native button for a routable finding and plain text otherwise. Preserve the independent rule pill action and Problems keyboard behavior.

### SRC-1. Read an unmatched document

After existing routes fail, send a typed document path and active workspace reference to a read-only command. Do not infer paths from labels or messages. Require the normal workspace authorization and file access policy. Use the contained file reader, reject links outside the root and nonregular files, and bound the read to the smaller of 1 MiB and the workspace text limit. Require UTF-8 without NUL. Return a typed refusal with no content on failure.

Render escaped source with line numbers. Key each pending read and jump by workspace, path and request generation. Clear it on navigation. A late reply cannot replace the current document. Show a local error on refusal and allow another selection. Keep the text visible with a notice if the line no longer exists.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A new governed root goes unchecked | Document the project list and test a stray inside each root. |
| Two readers compete on a cold start | Resolve known destinations before the fallback and test delayed replies. |
| A custom rule reports another subject | Check the emitted subject as well as the input. |

## Home presentation

The accompanying Home correction groups Work in flight, Action items and Recent in the existing Today layout. Each region uses the border, corner radius and surface of the counter strip. The table scrolls inside its own panel. The narrow layout keeps the same reading order and all the same controls.

## Migration Plan

Ship the parser, contracts, server and embedded web app together. Absent lists preserve existing behavior. Add project settings after the parser works. Remove those settings before a rollback to an older parser.

## Proposal review

An independent adversarial reviewer (GPT-6.2 Astra) checked the planning diff based on `e6a6310f`. The review found two gaps.

- P1. The validation delta now requires both selections for a replacement. Its disjoint selections scenario requires zero findings. Task 1.2 verifies this at runtime.
- P2. The rule views delta now distinguishes an unmatched stray from a known specification. Task 2.3 verifies the two routes from both lists.

Direct inspection confirmed both scenario changes. Strict OpenSpec validation passed. The implementation tests cover disjoint replacements and the two destination routes.

## Implementation review

An independent adversarial reviewer checked the implementation against the same base. Two P1 findings led to changes.

- A malformed higher-priority scope could erase a valid restriction. The CLI and server now replay valid scope entries in source order. Regression tests cover both readers.
- Running validation inside a bundle could shift workspace paths when the project file only granted a permit. The CLI now derives the root from the loaded project files. A regression test runs from inside the bundle.

The combined CLI, server core, OKF acceptance and pack test run passed all 1,039 tests after both changes.
