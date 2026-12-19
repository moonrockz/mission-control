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

## Follow the shared design

Use `moonrockz/mission-control-suite` at a reviewed revision. Start with
`kb/designs/policy-contracts.md` for the responsibilities of each reader
and `kb/proposals/rule-pack-sources.md` for the proposed grammar
and examples. See `kb/requirements/rule-pack-tests.md` for acceptance
checks. The original proposal at `2042dbee`
provides the migration history. Maintain shared examples in the suite.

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

## Implement the MoonBit reader

These are proposed changes. Keep the [engine extraction](/plans/rego-extraction.md)
independent. Use the existing engine while its replacement is unproven.

| Suite milestone | Work in this repository |
| --- | --- |
| R1.1 | Trace `pkgs/knowledge/packs`, `apps/cli/command/rules.mbt` and the server rule-plan loader. Compare inline and file-backed versions of the list checks in `rules/user-docs.yaml`. |
| R1.2 | Exercise package composition and dependency tracking in the loader. Repeat the suite import cases with permuted file order. |
| R1.3 | Compare the existing standalone metadata reader with pack discovery. Verify CLI and server diagnostics agree. |
| R1.4 | Connect project configuration and the effective rule plan. Test invalid settings, binding isolation and policy refusals before evaluation. |
| R1.5 | Compare the plan shown to a reviewer with the checks and scores actually recomputed after each edit. |
| R2 | Trial the suite distribution cases with Mission Control Tools and a clean consumer. Keep local activation explicit. |

Follow the dependencies in the suite handoffs. Record implementation
choices and OpenSpec changes here. Exercise native, JS, Wasm and Wasm GC
at the pure boundary and real storage adapters where supported. Compare
`kb rules check`, `kb rules test` and `kb validate` with the same inputs.
Capture target, suite revision, case IDs, commands and gaps. A successful
MoonBit run leaves Scala coverage open.
