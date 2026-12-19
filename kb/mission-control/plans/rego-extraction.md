---
type: Design
title: Extract the Rego engine without changing policy results
description: Preserve the MoonBit module, isolate engine dependencies and verify Mission Control against the extracted engine.
owner: Mission Control maintainers
---

# Extract the Rego engine without changing policy results

**Decision of 19 December 2026.** The suite selected `moonrockz/rego.mbt`
for the MoonBit implementation and `moonrockz/rego-scala` for a Scala port.
See Mission Control Suite ADR 0004. This is a migration design. The
engine still lives in this repository.

## RE1 · Capture what the engine does

A maintainer should be able to run the same policy before and after
extraction and explain any difference. Start with the [decision-owner test](https://github.com/moonrockz/mission-control/blob/51ab24cbfbfe01038b8068b93117b09dad08b8ff/pkgs/knowledge/packs/rego_policy_test.mbt).
Pin the actual source revision before moving files.

- Capture the Rego module, `data.okf.decisions.deny` query, projected JSON, evaluation options and expected result. Include an accepted decision missing its owner and the same decision after repair.
- Keep a separate consumer test from Markdown through metadata loading to the visible finding. The host supplies `input.documents` for this standalone policy. Other checks can also require `input.document`. Compare the host's warning for `status: accepted` separately from the Rego finding.
- Inventory parser, compiler, decimal, built-in, conflict, undefined result and budget cases. Include the OPA corpus version, exclusions, notices and fixture sources. Preserve original IDs and report unsupported cases separately.
- Record baseline results with case IDs, targets, tool versions, revision and fixture digest. Share portable cases with Scala independently of the physical move.

## RE2 · Move the library and keep the product working

| Move with the engine | Keep in Mission Control |
| --- | --- |
| `pkgs/rego` syntax, AST, compiler, VM, values, pattern matching, built-ins and test support | Product-specific rule metadata, document and graph projections, pack loading and trust layers |
| Prepared policies, ABI, bundle creation and the Wasm engine build contract | Product packaging, distribution, workflow authorization, scorecards and application diagnostics |
| Engine laws, acceptance scenarios, portable fixtures and SDK compatibility tests | End-to-end tests that exercise product consumers and the engine together |

Keep the module name `moonrockz/rego`. The [current manifest](https://github.com/moonrockz/mission-control/blob/51ab24cbfbfe01038b8068b93117b09dad08b8ff/pkgs/rego/moon.mod)
imports `moonrockz/numerics` and `moonbit-community/yaml`. Resolve both in
a clean workspace before committing to the cutover. The local numerics
workspace member can mask a missing release. Keep shared decimal semantics
and avoid copying numerics into the engine.

1. Build a candidate in isolation. Compare exported interfaces and required cases on native, Wasm, Wasm GC and JS where supported. The Wasm engine builder itself targets Wasm GC. Check the payload marker and Binaryen step with `scripts/rego-engine.mbtx`.
2. Exercise the OPA SDK checks in npm, Java and the browser. Verify the product can still package and serve the matching engine. Record consumer and engine revisions separately.
3. In an isolated consumer checkout, replace the workspace member with a pinned dependency. Check `pkgs/knowledge`, `pkgs/server`, `pkgs/agents`, `apps/cli` and `tests`. Update workspace paths, locks, scripts and release inputs together. Check web bundle freshness.
4. Compare the owner finding, diagnostics, exit status, policy replay and resource limits against RE1. Keep the in-tree implementation authoritative until the replacement passes. Rehearse reverting the dependency and packaging changes before retiring the old path.

## Coordinate with rule pack work

The [MoonBit plan](/plans/rule-pack-sources.md) implements the suite's
proposed file selection, references, settings and scoring in the host. If a pack needs a new compiler operation,
add a portable case and identify the minimum engine version. Keep pack
changes on the existing engine until a tested replacement is available.
The Scala port can start from RE1 while RE2 proceeds.
