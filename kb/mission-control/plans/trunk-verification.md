---
type: Design
title: Verify a change on the trunk
description: Plan task reuse, integration checks and a working download without trusting a stale result.
owner: Delivery maintainers
---

# Verify a change on the trunk

**Target design.** The merge queue stays disabled. This record grants no
permission to change required checks, start a workflow or publish a build.

A contributor pushes a small fix. Another change lands before review ends.
The maintainer wants to see which results still apply and why. A Linux user
wants a working download while a macOS runner is busy.

## Start from the evidence

These campaign observations concern December 2026. Reinspect the active
workflows, branch rules and actual releases before relying on them.

| Case | What the investigation needs to explain |
| --- | --- |
| [#280](https://github.com/moonrockz/mission-control/pull/280), merged at `100b9a4a` | Four queue admissions and 1h54m53s from final PR green to merge. Combined trees changed. The delay alone cannot quantify wasted work. Separate the fixed Chromium race, two unresolved Wasm failures, timeouts and runner interruptions. Inspect [49891120831](https://github.com/moonrockz/mission-control/actions/runs/49891120831) and [49915874863](https://github.com/moonrockz/mission-control/actions/runs/49915874863). |
| [#285](https://github.com/moonrockz/mission-control/actions/runs/50052643063), merged at `963362b4` | Guidance plus acceptance tests selected broad CI. Two runners shut down around minutes five and six of native tests, before the 30-minute limit. Attempt three passed on `44c0556`. Green to direct merge took 15m38s. |
| [diagrams.mbt #76](https://github.com/moonrockz/diagrams.mbt/pull/76) | Separate the npm expectation fix from Zig raster acceptance near the 30-minute limit. Compare timing and capacity across [attempts](https://github.com/moonrockz/diagrams.mbt/actions/runs/50055363173). A 28m18s success leaves little margin. |
| [#269](https://github.com/moonrockz/mission-control/pull/269) and [#270](https://github.com/moonrockz/mission-control/pull/270) | An embedded web bundle still reported 0.18.0 after the move to 0.19.0. A source-only key misses generated output and version inputs. |

## What should run

| Stage | Intended work |
| --- | --- |
| Local | Discover mise tasks, show affected inputs and allow explicit full verification. Local evidence qualifies only for permitted producers, checks and destinations. |
| PR | Lint, static analysis, validation, affected unit, property and acceptance tests, backend compatibility and Chromium. Offer manual smoke. Fork code has no release credentials or authority to write trusted results. |
| Landing | Prefer verification of changed interactions before merge. Bind it to the exact base, head and combined tree. Recheck atomically where supported. If the base moves, replan. |
| Main | Resolve the landed tree and associated PR evidence. Recompute task inputs and interaction coverage. Verify missing or changed work, run Firefox and WebKit independently and report each outcome. Block downstream use of unverified integration. |
| Delivery | Build optimized outputs only for changed targets. Reuse immutable bytes for additional checks and manual Stable promotion. Independent operating systems do not wait on one another. |

A push event alone does not establish that a reviewed PR landed. Verify the
association and tested tree, including squash and rebase cases. Treat absent
or ambiguous evidence as a direct push. A concurrent landing must never
inherit a check by branch name. Publish results against the revision tested
and condition any channel pointer update on the expected current state.

When two changes touch an account API and its UI, run the combined contract
and browser path even if both branches passed separately. If a shared tool,
generator, dependency graph or policy change leaves the impact uncertain,
run the full affected suite. Widen to full verification when the boundary
itself is unknown. Never infer a pass from a skip or a partial run.

## First experiment

**C1 · CI maintainers.** Replay one Linux task against recorded runs.
Inspect `.github/actions/scope`, `scripts/ci-scope.mbtx`, `ci.yml`, `ci-ok`,
mise and the release workflows at the implementation base. Existing slice
passes distinguish platforms and selected work. A partial Linux pass cannot
justify a full one. Historical `merge_group` results describe a particular
combined tree. Keep today's checks running during the experiment.

- Key a result by task definition, input content, dependency outputs, generated sources, version, toolchain, flags, target, environment and applicable trust policy. Show changed inputs and missing evidence.
- Treat compiler cache, verified check and deliverable as separate records. Native, Wasm, Wasm GC and JS prove different compatibility. Wasm GC has no corresponding CLI download here. A debug launch stub cannot replace a release CLI.
- Compare identical native release CLI requests across build, browser and smoke consumers. Count transfer and waiting time. Preserve web generation and freshness checks. Count macOS and Windows minutes separately.
- Report push-to-green, ready-to-land to merge, green-to-merge, runner minutes, reused versus eligible decisions, false reuse, unexpected reruns and missing baselines. Show queue, setup, execution, exit reason and attempt ID separately.

Compare a clean pass, a version-only invalidation, a direct push, concurrent
merges and a missing dependency against full verification. Investigate every
disagreement. Unknown ground truth stays inconclusive. Propose a gate change
only after an owner reviews the evidence.

## From verification to a download

**C2 · Release maintainers.** First rehearse one Linux target locally.
Trace the isolated source commit, generated bundle, artifact, signature,
provenance and installed version through the download manifest. Add
fixtures for a broken link, mismatched version and a delayed second target.
Check the actual status of `openspec/changes/add-insiders-fast-track` before
claiming a hosted download. Its unfinished tasks are not authorization to
dispatch a release or remove old builds.

**C3 · Release maintainers, after C2.** Rehearse explicit promotion,
target completion and withdrawal with a local manifest. Apply the
[suite policy](https://github.com/moonrockz/mission-control-suite/blob/feat/trace-suite-requirements/kb/decisions/delivery.md).
Verify that a concurrent update, revoked digest or invalid producer blocks
publication. Verify that resuming leaves successful downloads unchanged.
Do not promote `dev-2`.
