# Design

## Context

See [proposal.md](proposal.md) for the motivation. This section gives the current code that the design builds on. The author read each fact in the code on 2026-12-09, at commit `c6143953` of the branch `campaign/extensions-wave-c`.

How the tests of a pack run today:

- `kb rules test` runs each fixture with `@okf.validate(knowledge, [], host.clock, profiles=[pack.profile()])` (`apps/cli/command/rules.mbt:401`), and compares with `test_case.compare` (`apps/cli/command/rules.mbt:511`).
- The server runs each fixture with `pack.profile()` or `pack.profile_with_step_budget(pack_budget)` (`pkgs/server/core/rule_plan_reply.mbt:685-687` and `:708-710`) in `run_pack_tests_pure` (`:599`).
- `RulePack::profile` makes rules with `to_rule_with_origin` (`pkgs/okf/packs/checks.mbt:716-732`, `:820-822`). That path has no rule plan.
- A rule with an extension check returns no issue when it has no plan: `guard plan is Some(plan) else { return out }` (`pkgs/okf/packs/checks.mbt:565-568`).
- An extension classifier without a plan gives no fact: `guard self.call is Some(call) else { return [] }` (`pkgs/okf/packs/extension_classifier.mbt:160`). The profile path builds its views with `build_document_view` and no `plan` (`pkgs/okf/packs/checks.mbt:609-616`), and it gives each classifier of the pack the origin of the policy root (`:601`).
- The comparison keeps only findings of the rules of the pack, and only findings about a document of a bundle (`pkgs/okf/packs/compare.mbt:18-23`, `:46-51`). So a finding of a rule of the merge, such as `extension-unavailable`, and a finding about the pack, such as the finding of a failed check call (`Issue::pack`, `pkgs/okf/packs/extension_check.mbt:436-451`), never reach the comparison.

How `kb validate` and the server load extensions:

- `kb validate` makes a first merge with `ExtensionSource::none()` to get the uses, reads the file of each used extension one time for the run with `run_extensions`, and then merges each plan with `extensions.source()` (`apps/cli/command/validate.mbt:1234-1258`). It prints the warnings of the permit (`:1272`).
- `run_extensions` reads the permit `extensions.project` and the trust of each declaration, refuses with `NoHost` when the program has no host, refuses with `NoPermit` for a declaration of a project without the permit, and reads the file only after these checks (`apps/cli/command/extensions.mbt:303-344`). `load_extensions(host, uses)` does the same from the configuration of the working folder (`:350-357`). Only a CLI acceptance step calls it today (`tests/cli-acceptance/steps_extensions_wbtest.mbt:305`).
- `RunExtensions::source` gives a source whose each set loads the module again (`apps/cli/command/extensions.mbt:46-48`), so each rule plan has its own call ports.
- The server keeps the extensions of a request in `WorkspaceExtensions` (`pkgs/server/extensions.mbt:35-44`). `read_used` reads a file only after the host and permit checks of `project_extension_step` (`pkgs/server/extensions.mbt:190-221`, `pkgs/server/core/extensions.mbt:77-93`). A declared name that `read_used` did not get is unavailable with the reason "the server did not read the file of the extension" (`pkgs/server/extensions.mbt:69-79`).
- `load_workspace_rule_plans` keeps the extensions, the uses of the policy root and the uses of each bundle in its result (`pkgs/server/scorecards.mbt:736-741`, `:1414-1416`). These uses come from `extension_uses_of` and so have each name of each admitted pack (`:1137-1139`, `:1335-1344`). The files that it read are only those of the uses after the merge (`:1150-1156`, `:1358-1364`).
- `exec_read_rule_plan` has the workspace paths and the loaded rule plans (`pkgs/server/analysis_executor.mbt:579-595`) and calls `build_workspace_rule_plan` (`:771-793`). A worker process builds `ServerExtensions(permit=req.project_extensions, host?=extension_host)` (`pkgs/server/analysis_executor.mbt:1080-1083`).

The parts of a rule plan that this design uses:

- `RulePlan::merge(builtin, root, layers, extensions~, extension_uses~, scope?)` (`pkgs/okf/packs/layers.mbt:1776-1788`). A plan with no built-in rule set and one pack in the policy root is valid (`pkgs/okf/packs/README.mbt.md:346-349`).
- `RulePlan::unusable_extensions` and `RulePlan::stopped_extensions` (`pkgs/okf/packs/extensions.mbt:315`, `:356`), with the message ``the extension `team-checks` is unavailable: ...`` (`:264-270`). The merge rules `extension-unavailable` and `extension-stopped` report them (`pkgs/okf/packs/layers.mbt:2495-2510`).
- The rules of the merge are `rule-override-refused`, `rule-disabled`, `rule-pack-invalid`, `rego-classifier-failed`, `extension-unavailable` and `extension-stopped` (`pkgs/okf/packs/layers.mbt:634-660`).

The result forms that do not change:

- The JSONL record `test` has `error : String?`, and `passed()` is false when `error` is set (`apps/cli/output/record.mbt:119-138`).
- `WirePolicyTests::Ran` has `errors` and `not_run`, and `WireTestsNotRunReason` has `LimitReached` (`pkgs/contracts/app/rules.mbt:352-356`, `:409-420`). The server counts a fixture that it cannot read as an error with a problem `File(path=fixture, reason)` (`pkgs/server/core/rule_plan_reply.mbt:645-648`).
- `RulePlanLimits` has four limits (`pkgs/server/core/rule_plan_reply.mbt:56-112`), and the worker protocol writes each of them (`pkgs/server/core/worker_protocol.mbt:510-556`).
- `verify_rego_rule_overlay` also runs the tests of a pack through `evaluate_policy_file_input` and blocks a proposal with an error (`pkgs/server/core/agent_verify.mbt:680-693`, `:820-833`).

## Goals / Non-Goals

**Goals:**

- A fixture can test an extension check and an extension classifier, in the command and in the server.
- A test case that did not run its extension is never a pass.
- One runner for a test case, in `okf/packs`, for the two programs.
- The result of a test case does not depend on the other test cases.

**Non-Goals:**

- No change of the run of a pack that names no extension.
- No new key in a wire format or in the JSONL format. Only the internal worker protocol gets one more limit.
- No configuration setting in a test case (see RUN-2).

## Decisions

The worked example is the pack `rules/notes.yaml` of the guide, with the rule `release-note-fix-has-ticket` (`extension: team-checks`) and two test cases:

```yaml
pack: team-notes
classify:
  - name: release-note-fixes
    in: { type: Release Note }
    match: { kind: paragraph }
    assert: { type: Fix }
rules:
  - name: release-note-fix-has-ticket
    severity: warn
    weight: "8"
    select: { type: Release Note, part: { type: Fix } }
    extension: team-checks
tests:
  - fixture: fixtures/open-ticket
    expect:
      - { rule: release-note-fix-has-ticket, path: /releases/1.4.md }
  - fixture: fixtures/closed-ticket
    expect: []
```

`fixtures/open-ticket` has a release note whose fix starts with `PAY-1042`, which the module `tests/extension-guests/team_checks` reports as open. `fixtures/closed-ticket` has a fix with the ticket `PAY-2000`, which gives no finding.

### RUN-1. One runner of a test case in `okf/packs`

The package `okf/packs` gets one function that runs one test case of a pack on a knowledge:

```moonbit
pub fn PackTest::run(
  self : PackTest,
  pack : RulePack,
  knowledge : @okf.Knowledge,
  clock : &@okf.Clock,
  extensions~ : ExtensionSource = ExtensionSource::none(),
  limits~ : RegoClassifierLimits = RegoClassifierLimits::default(),
  step_budget? : PackStepBudget,
) -> PackTestRun

pub struct PackTestRun {
  outcome : TestOutcome
  /// At most 8 faults, one for each cause, in the order of the findings of the run.
  faults : ReadOnlyArray[ExtensionFault]
  /// The number of the faults after the first 8.
  more_faults : Int
  /// The extension loads of the test case: the uses of its fixture plan. 0 for a pack
  /// that names no extension and for a pack that the merge refused.
  loads : Int
}

/// The loads that a test case of the pack needs, without a run and without a question to
/// a source: the uses of a merge of the pack alone with `ExtensionSource::none()`.
pub fn PackTest::extension_loads(self : PackTest, pack : RulePack) -> Int
```

`ExtensionFault` is a value with the message of the fault. A test case passes only when `outcome.passed()`, `faults` is empty and `more_faults` is 0.

`limits` goes to `RulePlan::merge(limits~)` of the fixture plan. The server gives the classifier limits of its loaded plans (`loaded.limits`, `pkgs/server/analysis_executor.mbt:785-790`), so a test plan has the same Rego classifier limits as the live plan. The CLI gives the default, as `kb validate` does (its merge passes no `limits`, `apps/cli/command/validate.mbt:1220-1228`). The profile path of a pack without extension keeps its default limits (`pkgs/okf/packs/classify.mbt:1000-1002`), as today.

The cap of 8 faults keeps a reply and a line of output small when a guest fails for each document of a large fixture. A guest error does not count toward the stop of a call port, so such a fixture can give one fault for each document.

For a pack that names no extension (`RulePack::extension_names` is empty, `pkgs/okf/packs/pack.mbt:495`), the function runs `pack.profile()` or `pack.profile_with_step_budget(budget)` as the two programs do today, gives no fault, and asks the source nothing. A law in `tests/okf-laws` states this: for each pack without an extension, the outcome is equal to the outcome of the old path.

The CLI calls it in `run_fixture`, and the server calls it in `run_pack_tests_pure`. So the two programs have one definition of a fault and one fixture plan.

Alternatives:

- Build the fixture plan in each program. Rejected: two copies of the same rules, and the two programs could give different results for one fixture.
- Run each pack through the plan path, also without an extension. Rejected for this change: the plan path differs from the profile path in small ways (for example, the merge rules run), and the owner asked for a fix of the extension case. The law keeps the two paths equal where it counts.

### RUN-2. The fixture rule plan

For a pack that names an extension, the runner makes a rule plan for each test case:

- no built-in rule set;
- the policy root with the one source `PackSource(Loaded(pack))` and no settings;
- no other rule layer, no scope and no facts of the caller;
- `extension_uses` of that source in the policy root, and the source of the caller.

It then validates the fixture with `plan.rule_sets()`, `plan.config()` and `plan.profiles()`, as `kb validate` does (`apps/cli/command/validate.mbt:1278-1284`).

Because the fixture plan has no settings, a rule that the configuration turns off still runs in a test case, and it is a use of its extension. The two programs therefore load the extension of such a rule for a test case. `kb validate` and the live plans of the server do not load it, because their merge has the setting (`tests/cli-acceptance/features/extension-checks.feature:118-135`). In the server, the uses that `load_workspace_rule_plans` keeps have the names of each admitted pack, also of a turned-off rule (`pkgs/server/scorecards.mbt:1137-1139`), so `read_used` with them reads that file (RUN-7).

The merge applies the admission limits, for example at most 64 extension checks (`pkgs/okf/packs/layers.mbt:1312-1323`). A pack above a limit is refused with `rule-pack-invalid`, and the merge asks the source nothing for a use of a refused pack (`pkgs/okf/packs/extensions.mbt:158-173`). Its test case thus has one fault and 0 loads.

The policy root keeps the origin of the facts that the profile path gives (`pkgs/okf/packs/checks.mbt:601`), so a rule counts the facts of the classifiers of its pack in the two paths. Without settings, each rule has its default severity and weight, as in a test case today. Without a scope, the plan calls the extension for each document of the fixture.

Alternatives:

- Put the pack in the layer where the configuration uses it, with the settings of the configuration. Rejected: a test case is a unit test of the pack. It runs the same on each machine and in each project that uses the pack, and `kb validate` already tests the configured result.
- Give the fixture plan the facts of the caller, such as `member-of`. Rejected: the profile path gives none today, and a fixture is not a live OpenSpec change.

### RUN-3. New call ports for each test case

The runner makes a new fixture plan for each test case. The merge asks the source for a new set (`pkgs/okf/packs/extensions.mbt:179-210`), and each set of the CLI and of the server loads the module again. So each test case has its own instance, its own count of failures and its own `total_ms`.

In the example, a guest that counts its calls gives `0` in the first call of each of the two test cases. A stop of the call port in `fixtures/open-ticket` does not stop the calls of `fixtures/closed-ticket`.

Alternative: one call port for all test cases of a pack. Rejected: a guest that keeps state, or a stop after four failures, would make the result of a test case depend on the test cases before it. The cost is one load of the module for each test case. A module of a guest kit loads in about 0.2 seconds (the measurement of `add-extension-guest-kits`), so a pack with 20 test cases costs about 4 seconds more.

### RUN-4. The step budget of the server in the fixture plan

The server runs each test case of a pack with Rego under one budget of Rego steps for the request (SRV-6, `pkgs/server/core/rule_plan_reply.mbt:666-700`). The public `RulePlan::merge` takes no step budget, and `PackRule::to_planned_rule` does not pass one to `run_check` (`pkgs/okf/packs/checks.mbt:735-755`).

The fixture plan gets the budget through a field of `RulePlan` that only the package sets. `run_check` and `build_document_view`, which already take `step_budget?` (`pkgs/okf/packs/checks.mbt:56`, `:322-329`), get it from the plan. The public signature of `RulePlan::merge` does not change, and a plan of `kb validate` or of a scorecard has no budget.

Alternative: add `step_budget?` to `RulePlan::merge`. Rejected: no caller except the runner needs it, and a public parameter invites a second use.

### RUN-5. What a fault is

The runner reads the faults from typed data of the fixture plan and of its report, and never from the text of a message:

| Cause | Where the runner finds it | Message |
| --- | --- | --- |
| The extension is unavailable or has no declaration | each finding of `extension-unavailable` | ``the extension `team-checks` is unavailable: the program has no extension host`` |
| The host stopped a call port | each finding of `extension-stopped` | ``the extension `team-checks`: the host stopped it in the policy root: ...`` |
| A check call failed or its reply is not valid | each finding about the pack (subject `Pack`) of a rule of the pack with an extension check | `/releases/1.5.md in the bundle notes: extension team-checks: the call reached the instruction limit` |
| A classifier call failed or its reply is not valid | each finding of `rego-classifier-failed` | `release-note-fixes in rules/notes.yaml: extension team-facts: it reported the error: bad ticket table` |
| The merge refused the pack, for example for more than 64 extension checks | each finding of `rule-pack-invalid` | the message of the refusal |
| The configuration does not load (CLI only, RUN-6) | the `ConfigError` of `load_extensions`, before the run | `cannot read the configuration: ...` |

The runner keeps the first 8 faults and counts the others in `more_faults` (RUN-1).

A finding of `rego-classifier-failed` can also come from a Rego classifier of the same pack. The runner counts it as a fault too, because the facts of the test case are then not complete. A pack without an extension keeps the profile path, where such a failure gives no finding (out of scope, see the proposal).

The comparison stays as it is: it gets the findings of the run and keeps only the findings of the rules of the pack about a document. A fault thus does not hide a missing or an unexpected finding: the outcome has both.

Alternatives:

- A new kind of test result, "not run", with a reason. Rejected: the reason is often one call of many, and the other calls of the test case did run. The result forms already have an error with a message in the two programs.
- A log of failed calls in the call ports. Rejected: a reply that is not valid is not an error of the port, and the findings already have each cause with its message.

### RUN-6. `kb rules test` loads the extensions one time for the run

#### Run of `kb rules test`

```mermaid
sequenceDiagram
    participant Cmd as kb rules test
    participant Load as load_extensions
    participant Run as PackTest::run
    participant Host as extension host
    Cmd->>Cmd: read each pack, collect the extension names
    Cmd->>Load: names of the packs (only when there are names)
    Load-->>Cmd: RunExtensions (one read of each file)
    Cmd->>Cmd: print the warnings of the permit
    loop each test case of each pack, in order
        Cmd->>Run: test case, fixture, extensions.source()
        Run->>Host: load the module (new call ports)
        Run->>Host: calls of classify_v1, then check_v1
        Run-->>Cmd: outcome and faults
        Cmd->>Cmd: line pass or fail, lines missing, unexpected and error
    end
```

The command first reads the packs and collects the names of the extensions that they name. When there is a name, it calls `load_extensions(host, names)` one time (see [Run of `kb rules test`](#run-of-kb-rules-test)). This is the function that `kb validate` uses through `run_extensions`, with the same configuration of the working folder, the same permit and the same trust of a declaration. It reads no file for a pack without an extension.

When the configuration does not load, `load_extensions` raises `ConfigError` (`apps/cli/command/extensions.mbt:350-357`). The command then runs no test case of a pack that names an extension: each one fails with the one fault `cannot read the configuration: ...`, the message that `pack_paths` gives for the same error (`apps/cli/command/rules.mbt:115-117`). A pack without an extension runs as before. With explicit pack paths, `pack_paths` returns before it reads the configuration (`apps/cli/command/rules.mbt:112-114`), so this is the first place where the error shows. Without pack paths, `pack_paths` already stops the command with that message.

The command has no limit on the extension loads of a run. A user runs `kb rules test` on purpose and can stop it, and each call still has the limits of its declaration. The server has a limit (RUN-8), because each `read_rule_plan` request of the UI runs the tests again.

The command prints `RunExtensions.warnings` with `out.warn`, as `kb validate` does.

The output of a test case with a fault, in the text form:

```text
fail rules/notes.yaml fixtures/open-ticket
  missing: release-note-fix-has-ticket /releases/1.4.md
  error: the extension `team-checks` is unavailable: the file `mission-control.toml` of a project declares it, and the user configuration does not have the permit `extensions.project = "allow"`
```

The JSONL record `test` has the messages of the faults in `error`, joined by `; ` in their order. When `more_faults` is not 0, the text form has one more line `  error: 12 more faults`, and the JSONL `error` ends with `; 12 more faults`. A program without a host, such as the WebAssembly form, gets the reason `NoHost` from `run_extensions` (`apps/cli/command/extensions.mbt:335-336`), so each test case of an extension pack fails with ``the extension `team-checks` is unavailable: the program has no extension host``.

### RUN-7. The server gives the source to the pure core

`RulePlanEvalOptions` gets the field `test_extensions : @packs.ExtensionSource`, with the default `ExtensionSource::none()`. `build_workspace_rule_plan` gives it through `evaluate_policy_file_input` to `run_pack_tests_pure`, which calls `PackTest::run`. The core stays without I/O: the source loads a module from bytes that the shell read before.

Before the call of `build_workspace_rule_plan`, `exec_read_rule_plan` calls `loaded.extensions.read_used(paths, uses)` with the uses of the policy root and of each bundle that `load_workspace_rule_plans` kept. These uses have each name of each admitted pack, also a name of a rule that the configuration turns off, which the merge did not read. `read_used` reads a name only one time for the loaded plans (`pkgs/server/extensions.mbt:199`).

`run_pack_tests_pure` gives `PackTest::run` the classifier limits of `RulePlanEvalOptions` (`classifier_limits`, which the shell sets to `loaded.limits`).

For a test case with faults, `run_pack_tests_pure` counts one error, and adds one problem `File(path=fixture, reason=message)` for each fault, and one problem `File(path=fixture, reason="12 more faults")` when `more_faults` is not 0, as it does for a fixture that it cannot read. `push_unique_problem` keeps an equal problem one time (`pkgs/server/core/rule_plan_reply.mbt:579-586`). So two test cases on one fixture with an unavailable extension give two errors and one problem. The requirement states this: the problems are a list of causes, and the test result counts the test cases. A server without a host, as in the desktop app, thus gives an error with the reason of `NoHost` for each such test case.

`verify_rego_rule_overlay` keeps the default source. A test case of a proposal that names an extension is thus an error with the reason "no declaration names it", and the proposal is blocked.

### RUN-8. A limit of the extension loads of a request

A `read_rule_plan` request runs each test case of each pack again. Each call has the limits of its declaration, and the calls of one call port have `total_ms`. But a count of test cases does not bound the work: each test case loads each extension that its pack names (the merge asks the source one time for each use, `pkgs/okf/packs/extensions.mbt:179-210`), each load gives a call port with its own `total_ms`, and many test cases can name one large fixture.

So the unit of the limit is an **extension load**: one extension for one test case. The work of one load is bounded by the `total_ms` of its declaration, so the work of a request is bounded by the limit times the largest `total_ms`.

`RulePlanLimits` gets `max_extension_loads`, with the default 32, and the worker protocol writes it as the other limits. 32 is a guess: no measurement of a request with many extension test cases exists. With the 0.2 seconds of a load of a guest-kit module, the loads alone take about 6 seconds.

The pure core keeps the remaining loads of the request in a `Ref`, as it does for the Rego steps:

1. A test case whose fixture fails, whose fixture has no bundle, or whose pack names no extension spends nothing. Neither does a test case of a pack that the merge refuses, because its fixture plan has no use (RUN-2).
2. Before each other test case, the core asks `PackTest::extension_loads(pack)`, which merges with `ExtensionSource::none()` and asks no source.
3. When that number is not more than the remaining loads, the core runs the test case and takes the number from the remaining loads.
4. When it is more, the core sets the remaining loads to 0. That test case and each later test case of a pack that names an extension do not run: the pack gets `NotRun(LimitReached)` when its first test case did not run, or `not_run` with the count of its test cases that did not run, and the key of the pack goes to the omitted work, as for the Rego steps (`pkgs/server/core/rule_plan_reply.mbt:617-625`). A pack without an extension runs its test cases as before.

The count is of questions to the source, not of modules that load. A test case on a machine without the permit spends the same number as on a machine with it, so the same request stops at the same test case on each machine.

The parent server and its worker are the same program, so the new key of the worker protocol needs no compatibility rule.

The command `kb rules test` has no such limit (RUN-6).

Alternatives:

- A count of test cases. Rejected by the review: it does not bound the work, as the first paragraph shows.
- A limit of the time of all extension calls of a request. Rejected: the pure core has no clock that measures time, and a count gives the same result on each machine.

### RUN-9. Order and determinism

The order of the calls has three levels, and each one is fixed:

1. The packs: `kb rules test` in the order of its paths (`apps/cli/command/rules.mbt:439-440`), and the server in the order of its policies (the policy root, then the bundles by location key).
2. The test cases of a pack, in the order of the pack.
3. The calls of one test case, in the order of `okf/extension-classifiers` and `okf/extension-checks`: the classifiers when the views are made, then the checks in the order of the rules, and for each in the order of the bundles and paths.

Because each test case has new call ports (RUN-3), level 3 is the only order that a guest sees.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A slow module makes `read_rule_plan` slow. The worst case is 32 extension loads, each with the `total_ms` of its declaration (120 seconds by default). | RUN-8 bounds the loads. The guide tells a team to keep its fixtures small and to set `total_ms`. |
| A rule that the configuration turns off loads its extension in a test case, but not in `kb validate` (RUN-2). | The requirements state it, with a scenario in each program. A test case is a unit test of the pack, not of the configuration. |
| The cap of 8 faults hides causes after the eighth. | The number of the others is in the result, and the first faults are in the order of the paths, so a rerun gives the same first 8. |
| A test case of an extension pack now fails on a machine without the permit or without the module, where it passed before. | This is the goal. The message names the cause, and the guide says how to give the permit. CI with the permit runs the tests. |
| A failed Rego classifier is a fault only in a pack that names an extension (RUN-5). | The proposal states it as out of scope. A later change can use the plan path for each pack. |
| The fixture plan differs from the profile path, so a pack can give a different result after it names an extension. | The law of RUN-1 covers the packs without extension. A unit test runs one pack with a Rego rule, a pattern classifier and an extension check on both paths and compares the findings of the rules without extension. |
| One module load for each test case (RUN-3). | About 0.2 seconds for a module of a guest kit. The isolation is worth the cost. |

## Migration Plan

No migration. A pack that names no extension gives the same results. A pack that names an extension gives real results where it gave none before. A team whose CI has no permit sees the faults and gives the permit in the environment of the job.

## Open Questions

- The default of `max_extension_loads` (32) is a guess. A measurement with the TypeScript kit can change it before task 4.3 without a change of the approach.
