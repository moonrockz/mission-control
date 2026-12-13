# Design

## Context

The public function `bundle_kind_label` and the local function `kb_bundle_kind_label` have the same body. Three calls in Knowledge use the local function. Document extensions see one document. The resource library already supplies identifiers, normalized text and call limits. The native CLI already has an extension host.

## Goals / Non-Goals

Give an engineer a reproducible answer for a selected change. Use the [source contract](specs/resource/source-analysis/spec.md) and [assessment](specs/tooling/dry-assessment/spec.md) without a catalog. Do not infer team policy, run a build from the input, or claim semantic equivalence from a text match.

## Decisions

### SRC-1. Select the evidence

An engineer runs `mission-control dry` with an explicit JSON snapshot on standard input. The caller supplies the authorized set, including any permitted comparisons. This makes the caller responsible for accurate revision labels and bindings. The CLI reads no paths from this data. Use one manifest for both sides. Include repository, revision, resource ID, relative path, language, package, targets and text. Record allowed or forbidden dependency edges on the calling resource, with a citation to the package manifest or policy for its revision and targets. A missing edge gives unknown permission. Only the two sides of the same repository can share a binding. Compare reference resources against both sides. Permit an opaque count of withheld resources and explicit exclusions for generated code, fixtures and ports. Report the scope and reasons. Never send excluded text to a provider.

Normalize with the resource text package and record its fingerprint. Refer to a symbol by the snapshot, binding and half-open code point range. Keep the path for navigation. Preserve literals and skip comments in token comparisons. Recognize simple MoonBit functions and Scala 3 methods. Show lexical calls as candidates. Unsupported forms and unavailable semantic checks reduce coverage. Do not report a definitive caller count on the strength of the scanner.

### SRC-2. Add a provider

Use an open provider contract and a version 1 collection request. Give a provider the selected resources with normalized text, roles and targets. Bind the reply to that request and the configured provider identity and version. Validate every returned range and relationship against its endpoints, snapshot and target. Reject the whole reply on error. Keep independent observations. Bound the input, output, number of observations and comparison work. Do not cache across runs.

Keep document checks unchanged. Use a separate versioned export on the existing limited WebAssembly call port. A host without the engine reports unavailable. A native executable is trusted host code. Require an explicit operator permit separate from the snapshot, with an absolute executable path, SHA-256 pin and approved input scope. The operator pins the digest of the exact input bytes on the command line. Identical labels do not authorize changed bytes. The operator supplies a trusted executable in a protected installation directory outside the checkout and keeps both stable during the run. Start the process there. Refuse native providers on unsupported hosts. Invoke directly with a fixed deadline, bounded pipes, no inherited settings and no command from the request. Refuse unsupported controls. Neither a source file nor a standards declaration gives permission. Never use a failed provider to conclude that a function has no callers.

### DRY-1. Compare the two sides

Index implementations by normalized tokens. Compare within each side under one rubric. Group duplicate behavior before assigning penalties. Use a stable binding and symbol to distinguish an added copy from a move. Match existing members first by binding, name and signature, independent of range. Reconcile a single unmatched pair of identical bodies as a possible move even across files. Mark ambiguous correspondences uncertain and withhold affected scores. Report unchanged debt and removals separately. Show expansion when copies grow together or gain uses. Count a gain in uses only with complete comparable reference coverage on both sides. Otherwise show unknown attribution and no debit for uses. Include a cited component, abstraction or common domain decision when the input supplies that evidence. An intentional port can explain similar behavior across languages. Never recommend an incompatible import.

The [comparison](https://github.com/moonrockz/mission-control/blob/0c26e9b8/openspec/changes/archive/2026-12-12-review-html-designs/mockups/compare.png) shows what an engineer needs to locate. In a base with only the public helper, the candidate adds one implementation and three potential uses. In a base with both helpers, an unrelated edit incurs no penalty. Deduplicate target builds. Use a stable finding key and record separate revision evidence so later decisions can detect stale evidence.

### DRY-2. Explain the result

Keep the [sample rules](https://github.com/moonrockz/mission-control/blob/0c26e9b8/openspec/changes/archive/2026-12-12-review-html-designs/mockups/rules.png) illustrative. Version the rubric, record contributions and allow the consumer to set weights. Confidence points express the strength of evidence. They have no probability calibration. For example, award 60 match points for equal bodies and 20 for equal signatures. Reserve the remaining 20 for behavioral evidence. Score reuse independently from visibility, allowed package direction, target coverage and signature compatibility. Unknown inputs get no points. A contrary fact prevents a direct recommendation.

Charge each new or expanded duplication once. Cap the debit and subtract from 100. Report the contributing keys. Withhold the score when required evidence is missing. Optional reference checks can be incomplete while a structural score is available. Report the distinction. Neither a low score nor partial evidence fails the draft check.

The default report names the path and revision of each unsupported file. The JSONL form carries a single `dry.report` record. Validate the envelope and the assessment format separately. Format 1 requires the scope, rubric, file and symbol lists, findings, exclusions, missing evidence, withheld count, coverage and change score. A null score means required evidence is missing.

The trial bundle `moonrockz/dry@0.1.0` distributes the four terms with stable identifiers under `https://moonrockz.org/standards/dry#` and the same `dry-trial/1` weights as the built-in defaults. Consumers explicitly select the bundle and pass the rubric with their inputs. Installing a bundle alone cannot enable enforcement.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The MoonBit reference tool fails across packages | Run it separately at the pinned revision and preserve evidence from definition lookup. |
| A simple parser misses complex code | Publish the supported subset, diagnostic gaps and trial errors for each language. |
| A provider runs with user privileges | Require a separate permit for trusted native code. Offer bounded WebAssembly for isolated computation. |

## Migration Plan

Run `mise run checks -- draft dry` on fixture inputs by default. Use `mission-control dry < snapshot.json` on the real helper. Use the native CLI for the WebAssembly and executable trials. Record results in [issue #184](https://github.com/moonrockz/mission-control/issues/184). To roll back, stop requesting the trial. The command writes no ledger or project data.
