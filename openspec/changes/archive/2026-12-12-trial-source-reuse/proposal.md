# Proposal

## Why

The Knowledge view repeats the public UI helper that labels a bundle. An engineer needs to see where reuse is possible and which changes add copies, even when a compiler cannot list all callers.

## What Changes

- Compare two authorized sets of source resources with optional reference implementations. Keep the same evidence format for MoonBit, Scala 3 and other providers.
- Add a report-only DRY trial to the CLI and factory. Separate confidence in a match from confidence in reuse. Explain the effect on the change score and show gaps in coverage.
- Use the [comparison](https://github.com/moonrockz/mission-control/blob/0c26e9b8/openspec/changes/archive/2026-12-12-review-html-designs/mockups/compare.png) and [finding](https://github.com/moonrockz/mission-control/blob/0c26e9b8/openspec/changes/archive/2026-12-12-review-html-designs/mockups/finding.png) from [campaign #184](https://github.com/moonrockz/mission-control/issues/184) as examples of the evidence that the report must support.

## Capabilities

### New Capabilities

- `resource/source-analysis` — collect observations across authorized revisions, with bounded WebAssembly and explicitly permitted native providers.
- `tooling/dry-assessment` — attribute duplication and explain potential reuse, coverage and score.

### Modified Capabilities

- `cli/jsonl-output` — include the versioned `dry.report` record for the source reuse trial.

## Impact

Add pure packages to `moonrockz/resource` and a command to `moonrockz/mission-control-contracts` and `moonrockz/mission-control-cli`. Reuse `moonrockz/resource-extism` and the existing draft runner. Leave document extensions and default validation unchanged.

This wave excludes the review UI, exception decisions, policy enforcement and automatic code changes. Later waves consume the report. No change to a threshold can enable a gate here.
