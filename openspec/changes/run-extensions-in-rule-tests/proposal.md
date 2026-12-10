# Proposal

## Why

A rule pack can have a classifier rule or a rule with the key `extension`. `kb validate` and the server call that extension through a rule plan. The tests of a pack do not. `kb rules test` and the tests of a pack in the `read_rule_plan` reply run each fixture with the pack as a profile, and that path has no rule plan and no call port. So an extension check gives no finding, and an extension classifier gives no fact, with no message.

The result is wrong in two ways:

- A test case that expects no finding passes, but the extension did not run.
- A test case that expects a finding of the extension, or a finding that needs a fact of an extension classifier, can never pass.

For example, `rules/notes.yaml` has the rule `release-note-fix-has-ticket` with `extension: team-checks`, and a test case that expects one finding on `/releases/1.4.md`. Today `kb rules test` reports `missing: release-note-fix-has-ticket /releases/1.4.md`, also on a machine with the permit and the module. A test case with a fixture that has no open ticket passes on a machine without the module.

A review of pull request #135 found this. The owner decided on 2026-12-09, in issue #106: run the extension. A fixture can then test an extension check or an extension classifier, and a test case that cannot run the extension does not pass.

## What Changes

- The tests of a rule pack that names an extension run with the extensions of the program. `kb rules test` loads them with the declarations, the permit `extensions.project` and the limits of `kb validate`. The server loads them with the declarations of the committed project configuration and the permit that the program gave, as for its rule plans.
- Each test case of such a pack gets its own call ports. A guest that keeps state thus gives the same result for a test case in each order of the test cases.
- A test case whose extension cannot run is an error, not a pass. This includes an extension that is unavailable (no declaration, no host, no permit, a file that is refused, a digest that does not agree, a module that does not load), a call that fails or gives a reply that is not valid, a classifier of the pack that fails, a call port that the host stopped, a pack that the rule plan refuses, and, in `kb rules test`, a configuration that does not load. The error has a message that names the cause. A test case keeps the first 8 faults and the number of the others.
- `kb rules test` prints each such message on a line `error:` below the line `fail` of the test case, and writes it in the key `error` of the JSONL record `test`. It prints the warnings of the permit, as `kb validate` does.
- The server counts such a test case as an error in the test result of the pack, and the reply has a problem that names the fixture and gives the message.
- A rule that the configuration turns off still runs in a test case, and its extension loads, because a test case runs the pack alone.
- The server has a new limit of each `read_rule_plan` request: 32 extension loads, where one load is one extension for one test case. A test case after the limit does not run, and the reply names it as omitted work with the existing reason `LimitReached`. `kb rules test` has no such limit.
- A rule pack that names no extension runs its tests as before. The program reads no module for it.

No wire format changes. The JSONL record `test` already has the key `error`, and the test result of a policy already has `errors` and `not_run`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `okf/rule-packs`: a test case of a pack that names an extension runs with the extensions of the caller, with its own call ports, in a fixed order, and a test case with an extension fault is an error.
- `okf/extension-checks`: the finding of an extension check counts in the comparison of a test case, and a failed call is an error of the test case.
- `okf/extension-classifiers`: the facts of an extension classifier reach the rules of a test case, and a failed call is an error of the test case.
- `cli/kb-rules`: `kb rules test` loads the extensions as `kb validate` does, reports an extension fault as an error of the test case, and has no limit of extension loads.
- `app/rule-views`: the server runs the tests of a pack with the extensions of the workspace, reports an extension fault as an error, and has a limit of the extension loads of a request.

## Tracking

GitHub issue #106, landing wave C of the extensions campaign. The campaign has no Beads issue.

## Impact

Published modules that change:

- `moonrockz/okf`: the package `okf/packs` gets one function that runs a test case of a pack with an optional source of extensions, and gives the outcome with the faults of the extensions.
- `moonrockz/mission-control-cli`: `kb rules test` (`apps/cli/command/rules.mbt`) loads the extensions once for the run through `load_extensions` and gives their source to each test case.
- `moonrockz/mission-control-server`: the pure core (`pkgs/server/core/rule_plan_reply.mbt`) takes a source of extensions for the tests of a pack and the new limit. `RulePlanLimits` and its form in the worker protocol get the new limit. The read of `read_rule_plan` (`pkgs/server/analysis_executor.mbt`) reads the files of the extensions that the tested packs name.

Other files: `docs/guides/extensions.md` (a section on the tests of a rule pack), the CLI acceptance features of extension checks and classifiers, server tests and a law in `tests/okf-laws`.

Out of scope:

- A test case of a pack that names no extension. Its run, its result and its speed do not change. A failed Rego classifier in such a pack stays without an error, as today.
- A change to the JSONL record `test`, to `WirePolicyTests` or to `WireTestsNotRunReason`.
- The verification of a rule that an agent proposes (`verify_rego_rule_overlay`). It gets no source of extensions, so a test case of a proposal that names an extension is an error with the reason that no declaration names the extension. It is never a pass.
- The structure provider (`outline_v1`). A test case reads only Markdown fixtures.
- The settings of the configuration in a test case: severities, weights, turned-off rules and trusted facts of lower layers. A test case runs the rules of the pack at their default values, as today.
- A test of a standalone Rego policy. It cannot name an extension.
