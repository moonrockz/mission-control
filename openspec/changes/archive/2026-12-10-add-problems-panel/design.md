# Design

## Context

See [proposal.md](proposal.md) for the motivation. This section gives only the facts of the code that the decisions use. Each fact was read in the code at the commit `a7b876bc` of the integration branch, or in the named campaign branch.

**The bottom drawer.** The web UI has one bottom drawer above the status bar, the Diagnostics Monitor (`apps/web/chrome/diagnostics.mbt:459`). Its state is `DiagnosticsState` (`apps/web/state/diagnostics.mbt:374`): `open`, `tab` (`enum DiagnosticsTab { EventStream, ActivityMonitor }`, line 340) and `layout` (`Docked(height)` or `Maximized(restore~)`, line 270). The status bar has one trigger for it (`diagnostics.mbt:66`, used in `chrome.mbt:1332`). The height, the open state and the tab are in memory only: `DiagnosticsResized` returns no effect (`apps/web/state/model.mbt:7234`).

**Where problems are today.** No value on the wire is "a problem of the workspace". These values exist:

| Value | Where | What the UI has of it |
| --- | --- | --- |
| Rule finding (`@okf.Finding`: severity, rule, subject, line, message) | `pkgs/okf/validation.mbt:72` | See the next paragraph |
| Rule plan problem (`WireRulePlanProblem`) | `pkgs/contracts/app/rules.mbt:1253` | Only after the `Rules` view opens |
| Source and configuration problem (`SourceProblem`) | `pkgs/contracts/app/sources.mbt:1231` | In `WorkspaceSources.problems` and `WorkspaceUiConfig.problems` |
| Prose Term Audit finding (`WireTermAuditFinding`) | `pkgs/contracts/app/dictionary.mbt:245` | In `WorkspaceDictionary.findings` |
| Workflow problem (`WireWorkflowProblem`) | branch `add-workflow-contracts`, `pkgs/contracts/app/sdlc_workflow.mbt:761` | In `WorkspaceSdlc.effective_workflow.problems` |
| Resource view problem (`WireViewProblem`) | `pkgs/contracts/app/resource_views.mbt:501` | Only for a document that the user opened |
| Product finding (`ProductFinding`) | `pkgs/contracts/app/products.mbt:1227` | Only after the `Products` view opens |
| Text problems (`problems : ReadOnlyArray[String]`) | knowledge, comments, dictionary, scorecard replies | Text with no severity and no location |

The brief for this change named `project.mbt` and `workspace.mbt` as places with problems. That is not correct: the word "problem" in those files is the text of a decode error (`pkgs/contracts/app/project.mbt:27`), not a value that a reply has.

**The UI does not have all rule findings.** This fact decides SRV-1.

- `evaluate_workspace_sdlc` gives the findings only of the documents of live changes: the loop over `item.packet.documents` in `pkgs/server/core/scorecards.mbt:1025`. A current specification or a Knowledge Base document is not there.
- `read_scorecard` for a document is called only for the open document (`apps/web/state/comments.mbt:842`, `apps/web/state/scoring.mbt:350`).
- `read_rule_plan` is called only from the `Rules` view (`apps/web/state/rules.mbt:1200`), for one scope, and gives at most 50 findings for each rule (`pkgs/contracts/app/rules.mbt:14`).

**The server has the rule findings of the bundles in one pass, and not more.** `evaluate_workspace_scorecards` (`pkgs/server/core/scorecards.mbt:634`) validates each bundle (`all_findings`, line 786) and each Markdown file outside the bundles that the caller gives it (`stray_all_findings`, line 845). The worker keeps its result for each workspace (`CachedWorkspaceState.scorecards`, `pkgs/server/analysis_cache.mbt:84`) while a digest is the same. The same pass gets the dictionary (`dict~`, line 637) and loads the mount configuration with its problems (`pkgs/server/analysis_executor.mbt:355`). The adversarial review found three limits of that pass, and SRV-1 changes each of them:

- The caller of the cached pass gives no Markdown file outside the bundles (`stray_docs = []`, `pkgs/server/analysis_executor.mbt:489`). Only `read_rule_plan` reads those files (`analysis_executor.mbt:747`).
- A workspace with no bundle and no such file gets no validation, so the findings of the policy root that are about no document are not in the result (`scorecards.mbt:775` and `838`).
- The digest of the cache has the policy signature, the workflow configuration, the dictionary and the documents of the bundles (`scorecards_snapshot_digest`, `analysis_cache.mbt:1040`). It does not have the problems of the configuration.

**No file watcher.** The server sends six events: `projects_changed`, `workspaces_changed`, `project_shown`, `diagnostic_recorded` and `app_stopping` (`pkgs/contracts/app/commands.mbt:396`), and `agent_session_event` (`pkgs/contracts/app/agents.mbt:1722`). No code watches the files of a workspace. The UI loads the analysis of a workspace in `Model::ensure_sources` (`apps/web/state/model.mbt:2664`) when a workspace opens, after a reconnect, after a configuration save, after an agent proposal, and after a workspace reset. Home has a timer of 30 seconds that runs only while Home is in view (`apps/web/app.mbt:468`, `apps/web/state/runs.mbt:96`).

## Goals / Non-Goals

**Goals:**

- One wire type for a problem, which each source maps to.
- A complete list for the workspace: each finding of each document, also the documents that the user did not open.
- Exact counts in the status bar without a call for each document.
- A pure projection on each side (server: sources to list; UI: list to groups), with laws.
- A first slice that one change delivers.

**Non-Goals:**

- A change to an existing reply or an existing wire type.
- A server component that watches files.
- One severity type for all contracts. Three types with the same three cases exist (`WireFindingSeverity`, `WireRuleSeverity`, `ProductFindingSeverity`). This change adds no fourth, and does not merge the three.
- A rename of `DiagnosticsState` and its types. See UI-1.

## Decisions

The decisions follow one problem from the server to the screen. The worked example is the running example of the spec [app/problems](specs/app/problems/spec.md): a requirement that is not in EARS form on line 14 of `openspec/changes/add-status/specs/status/spec.md`, a setting in `mission-control.toml` that changes the rule `link-brokn`, which no layer defines, and the non-preferred label `workflow state` in the proposal of the change `add-status`.

#### Data flow of a problem

```mermaid
flowchart LR
  subgraph Worker["Analysis worker (pure evaluation, cached by file digest)"]
    V["Rule findings of each bundle and stray file"]
    P["Rule plan problems"]
    C["Source and configuration problems"]
    D["Prose Term Audit findings"]
    W["Workflow problems"]
    M["problems_of: map, sort, count, cut at 1,000"]
    V --> M
    P --> M
    C --> M
    D --> M
    W --> M
  end
  M -->|"list_workspace_problems"| R["WorkspaceProblems reply"]
  R --> S["ProblemsState of the workspace"]
  S --> G["problem_groups: filter, group, order"]
  S --> N["Counts"]
  G --> T["Problems tab"]
  N --> B["Status bar control"]
```

### UI-1. One bottom drawer, and `Problems` is a tab of it

The owner asked for "a collapsible bottom panel, similar to diagnostics". The orchestrator recommended a tab in the existing drawer and not a second panel. I agree, for these reasons from the code:

- The drawer has one layout state (`DiagnosticsLayout`), one splitter and one maximize control. A second drawer needs a second copy of each, and the two drawers take the same space above the status bar. The minimum height of a drawer is 160 pixels (`apps/web/state/diagnostics.mbt:215`), so two open drawers take 320 pixels of a small window.
- The shortcuts and `Escape` read one fact, "the drawer is maximized" (`apps/web/state/shortcuts.mbt:114`). A second drawer makes each of these rules have two cases.
- VS Code has one panel with tabs.

I disagree with one part of the simple form of that recommendation. The drawer has the title `Diagnostics` and the accessible name `Diagnostics Monitor`. Diagnostics are about Mission Control (its commands, events and sessions), and they work with no open project. Problems are about the content of the open workspace. A list of workspace problems under the title `Diagnostics` tells the user a wrong thing. So:

- The tab order is `Problems`, `Events`, `Activity`.
- The title of the drawer header is `Problems` while that tab is selected, and `Diagnostics` for the two other tabs. The owner accepted this.
- The accessible name of the region is `Bottom panel`. It is `Diagnostics Monitor` now (`apps/web/chrome/diagnostics.mbt:691`), and a browser check finds the region by that name (`tests/launch-browser/launch.spec.cjs:2118`). Task 5.1 changes the check with the name.
- The header controls `Pause` and `Clear`, and the chips of the event stream, show only for `Events`, as now. The chips for the connection, the views and the errors show for `Events` and `Activity`, as now, and not for `Problems`, which shows `Checking…` while a call replaces a list. `Refresh` works for each tab: for `Problems` it dispatches the action `RefreshProblems`.
- The header controls that have the title in their name follow the title: `Maximize Problems` and `Close Problems` for that tab, `Maximize Diagnostics` and `Close Diagnostics` for the two other tabs. The splitter has the name `Resize bottom panel`, and the tab list has the name `Bottom panel sections`.

**State types.** `DiagnosticsTab` gets the variant `Problems`. The data of the problems is not in `DiagnosticsState`: it is in a new field `Model.problems : ProblemsState`, because the diagnostics are for the connection and the problems are for one workspace. The name `DiagnosticsState` then is not exact for `open`, `tab` and `layout`. The alternative is a rename to `BottomPanelState` in this change. `apps/web/state/model.mbt` has the word `diagnostics` 151 times in 131 lines (a search of the file without regard to case), so the rename makes the diff of a feature change hard to review. This change keeps the names. A later change with no behavior can rename them.

**Alternative: a panel in the secondary sidebar.** The secondary sidebar already has panels that the user moves between dock slots. A list with a path, a message and a source in each row needs width, and a sidebar is narrow. Not selected.

### CONTR-1. One wire type for a problem

```moonbit
/// One problem of a workspace, from one check.
pub struct WireProblem {
  severity : WireFindingSeverity   // existing: "Error" | "Warning" | "Info"
  source : WireProblemSource       // which check reported it
  subject : WireFindingSubject     // existing: what it is about
  line : Int32?                    // 1-based
  message : ProblemMessage         // at most 4,096 bytes of UTF-8
}

/// The check that reported a problem.
pub(all) enum WireProblemSource {
  Rule(rule~ : String)
  RulePlan
  Configuration
  TermAudit
  Workflow(code~ : WireWorkflowProblemCode)
}
```

The JSON form follows the wrapper rule of CODING_STANDARDS.md and of the requirement `Discriminated union JSON wire encoding`: a case with a payload is an object with one key, a case without a payload is a string.

```json
{
  "severity": "Warning",
  "source": { "Rule": { "rule": "openspec-requirement-not-ears" } },
  "subject": { "Document": { "path": "openspec/changes/add-status/specs/status/spec.md" } },
  "line": 14,
  "message": "the sentence `Status display SHALL show the value.` of `Status` is not EARS: it has no subject that the dialects know"
}
```

The other sources are `"RulePlan"`, `"Configuration"`, `"TermAudit"` and `{"Workflow":{"code":"NotUsable"}}`. The field `line` is absent when the problem has no line, as in `WireRuleFinding` (`pkgs/contracts/app/rules.mbt:1059`).

**The rule has the severity `Warning` by default.** The first form of this design and of the spec said that `openspec-requirement-not-ears` is an `Error`. The profile gives it `Warning` (`pkgs/okf/openspec/profile.mbt`). The running example now has one error and two warnings, and each scenario that counts its errors changed.

**A problem is read-only and has a constructor.** `WireProblem` and `WireProblemCounts` are not `pub(all)`: `WireProblem::WireProblem` refuses a line below 1 (`WireProblem::without_line` is total), and `WireProblemCounts::WireProblemCounts` refuses a count below 0. A value of these types is then valid without a check in the code that reads it. The first form of this design had `pub(all)` for both.

**Reuse of the subject.** `WireFindingSubject` (`pkgs/contracts/app/rules.mbt:998`) has the cases `Document(path~)`, `PolicyFile(path~)`, `Configuration(path~)` and `Other(label~)`. These are the kinds of resource that a problem can be about. The alternative is a new union `WireProblemResource` with the same cases. That gives two types for one concept and two mappers from `@okf.FindingSubject`. Not selected.

**Reuse of the severity.** `WireFindingSeverity` (`pkgs/contracts/app/sdlc.mbt:99`) has the JSON form that this type needs. See the non-goals for the reason not to add a type.

**The source is closed.** A new source needs a new case, and each `match` of the UI then fails to compile until it handles the case. The alternative is `source : String`. That is primitive obsession: the UI cannot give a label or a destination to a string that it does not know. Not selected. The cost is that a later source (SRC-2) changes the wire type, and an old UI cannot decode the new case. That is the same rule as each other union of the contracts, and the UI and the server are always of one build (`pkgs/server/ui/bundle.mbt`). For a different consumer of the published module `moonrockz/mission-control-contracts`, a new case is a breaking change: its exhaustive `match` does not compile, and its decoder refuses the new JSON. The release notes of a change that adds a case must say this.

**The message has a limit.** `ProblemMessage` is a value with at most 4,096 bytes of UTF-8. `ProblemMessage::cut(text)` is total: it returns the text, or the start of the text with the mark `…` at its end, cut between two characters. The JSON decoder refuses a longer message. Without the limit, 1,000 problems with messages of 17 KiB make a reply that is larger than the 16 MiB frame of a worker (`default_frame_byte_limit`, `pkgs/server/core/worker_supervisor.mbt:10`), and the worker then fails the full call. With the limit, 1,000 problems are less than 5 MiB.

**A message has no control character.** JSON writes a control character as six bytes (`\u0001`), so a message of 4,096 control characters is 24 KiB on the wire, and 1,000 of them are larger than the frame. `problems_of` replaces each control character (U+0000 to U+001F, and U+007F) with a space before it cuts the message. A test makes 1,000 problems from messages of only `x`, of only U+0001, of only `"` and of only `\`, and compares each reply with the frame limit.

**No identifier.** A problem has no ID. Two problems of a document can be equal in all five fields (SRC-1), so the five fields are not a key. The reply has a fixed order, in which equal problems are adjacent. The UI key of a problem is its five fields and its number among the equal problems (0 for the first). The UI uses that key for the selection and for the DOM. A stable ID that stays the same after an edit of a file needs a decision on what "the same problem" is. `FindingRef` of the agent contracts makes that decision for agents, and has a document fingerprint that changes with each edit. This change does not need it.

### CONTR-2. The reply, its counts and its limit

```moonbit
pub struct WorkspaceProblems {
  workspace : WorkspaceId
  problems : ReadOnlyArray[WireProblem]   // at most max_workspace_problems
  counts : WireProblemCounts              // of all problems, also the omitted
  omitted : Int32
}

pub struct WireProblemCounts {
  errors : Int32
  warnings : Int32
  infos : Int32
}

pub let max_workspace_problems : Int32 = 1000
```

`WorkspaceProblems` has a smart constructor, and its JSON decoder calls it (parse, do not validate). The constructor refuses a value that breaks one of these rules, so no code of the UI checks them again:

- `problems.length() <= max_workspace_problems`.
- `omitted >= 0`, and each count is `>= 0`.
- `omitted == 0`, or `problems.length() == max_workspace_problems`.
- The number of the problems of each severity in `problems` is not more than the count of that severity.
- `errors + warnings + infos == problems.length() + omitted`. The constructor calculates both sides as `Int64`, so three large counts cannot wrap to a correct sum.
- The severity cut: when `problems` has a warning, it has all errors (`kept_errors == errors`). When it has an info, it has all errors and all warnings.
- A line is `>= 1` (the existing `optional_positive_int32` of `rules.mbt`).

**One function makes a reply from all problems.** `WorkspaceProblems::of_all(workspace~, problems~)` is in the contracts package. It sorts the problems, counts them, and cuts the list as SRV-3 says, and its result always passes the constructor. `problems_of` of the server calls it, and the laws of the UI use it to make valid replies. The first form of this design had the sort and the cut in the server package. They are next to the constructor now, so the rule of the cut and the check of the cut cannot differ.

The adversarial review gave four replies that the first form of this list accepted: omitted problems with an empty list, counts that contradict the severities of the problems, an omitted error next to kept warnings, and a sum that wraps in 32 bits. Each is a test of the constructor (task 1.1).

The request is the existing `WorkspaceRef`. The command name is `list_workspace_problems`, like `list_workspace_sources`, `list_workspace_intent` and `list_workspace_dictionary`. The brief proposed `list_problems`. The longer name tells that the list is for one workspace, and leaves `list_problems` free for a list of all projects.

### SRV-1. The server builds the list in the evaluation that it already runs

**Selected: a new command.** `list_workspace_problems` is the ninth command behind `AnalysisExecutor` (`pkgs/server/analysis_executor.mbt:9`). It calls `exec_evaluate_all_scorecards`, as `evaluate_workspace_sdlc` does, and returns a new part of its result. `WorkspaceScorecards` (`pkgs/server/core/scorecards.mbt:574`) gets the field `problems : @app.WorkspaceProblems`. A pure function `problems_of` in `pkgs/server/core/problems.mbt` makes it from the findings of the evaluation and from typed values that the shell gives (SRC-1). `problems_of` reads no file.

**Three changes to the cached pass.** The context gives three limits of the pass. Each needs a change, because a list that claims to be complete must have these problems:

1. *Markdown files outside the bundles.* `exec_evaluate_all_scorecards` lists them with the walk that `exec_read_rule_plan` uses (`read_bundle_markdown_files` with the folders of the bundles as the folders to skip, `pkgs/server/analysis_executor.mbt:747`), and gives their paths to the evaluation. It does not read their text. The digest of the cache gets the paths. A workspace with a bundle at its root has no such file.
2. *One validation of the policy root.* The evaluation runs `root_plan.validate_with_selections` one time with no bundle and with the paths of the files outside the bundles. This validation reports the findings of those files, and the findings that are about no document, also for a workspace with no bundle. The validation of each bundle reports a file outside the bundles again, and `problems_of` takes the findings of such a file only from the validation of the policy root.
3. *Problems of the configuration.* The digest gets a fingerprint of the problems of the mount configuration and of the source composition. A change of a configuration file of the user then gives a new evaluation.

**No rule reads the text of a file outside the bundles.** The ruling on the adversarial review said: read these files, and put their fingerprints in the digest. The code shows that this is not necessary. The validation gets the files outside the bundles as paths (`Knowledge(bundles, strays~)`, `pkgs/okf/knowledge.mbt`), and the only rule that reports one is `stray-markdown` (a `Warning` with no line: "the Markdown file belongs to no bundle"). `exec_read_rule_plan` reads the text for the scoring selections of the `Rules` view, not for a rule. So a broken link in `README.md` outside the bundles gives no `link-broken` problem, in the `Rules` view now and in this list. The first form of the spec had a scenario with that problem; it now has `stray-markdown`. A change of the text of such a file is no change of the list, so the digest needs the paths only, and a call reads no file outside the bundles. The walk differs from the walk of `read_rule_plan` in three cases, because it does not open a file: it also lists a folder whose name ends in `.md`, a file that is larger than the read limit, and a link that leaves the workspace.

No reply of a different command of the pass changes: the scorecards get no new document.

**Rejected: a projection in the UI of data that the UI has.** The cost is in the list of facts under "The UI does not have all rule findings" in the context:

- The list has only the documents of live changes. The counts in the status bar are then not the counts of the workspace, and a user reads `0 errors` for a workspace whose current specifications have errors.
- To get the other documents, the UI must call `read_scorecard` one time for each document. For 300 documents that is 300 calls when a workspace opens.
- The findings of the `Rules` view stop at 50 for each rule, for one scope.

The projection in the UI has one advantage: it adds no command. It is not enough for a list that claims to be the problems of the workspace.

**Cost of the selected option.**

- When no file changed, a call does no evaluation of rules, and the worker counts that (`scorecard_computations`, `pkgs/server/analysis_cache.mbt:22`). A scenario of the spec uses that counter. The call is not free. The first form of this design said that it costs only a walk of the file stamps. That was wrong. Before the cache can answer, `exec_evaluate_all_scorecards` reads the committed configuration and the policy files for the policy signature, loads the mount configuration, composes the sources (which reads the external mounts), inspects the dictionary with its Prose Term Audit, and makes the JSON of the dictionary for its digest (`pkgs/server/analysis_executor.mbt:334` to `461`). `evaluate_workspace_sdlc` has that cost now. This change adds a walk of the folders outside the bundles to each call, which lists the Markdown files and reads none. `mise run bench:server` measures a call without a change: 337 ms for the workspace of the bench, which is near the time of the same call of `evaluate_workspace_sdlc` (see "Measurements of the server bench" in the risks).
- Two calls for one workspace do not run at the same time in the worker pool. A workspace has one worker slot (`slot_for_workspace`, `pkgs/server/core/worker_routing.mbt:208`), and a slot runs one event loop (`pkgs/server/worker_pool.mbt:72`). So `evaluate_workspace_sdlc` and `list_workspace_problems` at the same moment give one evaluation. The first form of this design said "not checked"; the adversarial review checked it.
- The executor without workers (`InProcessAnalysisExecutor`, used on wasm and in tests) has no lock for a workspace. Two calls at the same moment can then evaluate the rules two times. The two results are equal, and the second replaces the first in the cache. This change adds no lock: the cost is one more evaluation in a mode that has no user with a large workspace.
- The cache does not keep the result when the workspace has a Wasm extension (`can_cache_scorecards`, `pkgs/server/analysis_executor.mbt:344`). Each call then evaluates the rules. See the risks.
- The size of the reply has a limit: at most 1,000 problems, each with a message of at most 4,096 bytes (CONTR-1). Task 2.1 has a test that a reply at both limits is smaller than the frame of a worker.
- `problems_of` maps and sorts each finding before it cuts the list at 1,000. The findings are in memory at that time, because the scorecards need them. The sort of 100,000 findings is small next to their evaluation.

**Failure.** When the evaluation raises a `ScoringError`, the command is refused with the text, as `evaluate_workspace_sdlc` is. The server does not return a list of the sources that did not fail: a short list looks like a clean workspace. A list with a note "these sources are not in the list" is possible later (SRC-2), and needs a new field in the reply.

### SRC-1. The sources of the first slice and their mapping

Each source of the first slice is a value that `evaluate_workspace_scorecards` has now, or gets from the caller that loads it now.

| Source | Input | `source` | `subject` | `line` | `severity` |
| --- | --- | --- | --- | --- | --- |
| Rule finding | Findings of the validation of each bundle, and of one validation of the policy root with the paths of the files outside the bundles | `Rule(rule~)` | From `@okf.FindingSubject`, see below | Of the finding | Of the finding |
| Rule plan problem | The merge problems (`@packs.MergeProblem`), the setting problems, and the configuration and index files that did not load, of the plan of the policy root and of each bundle layer | `RulePlan` | The file that the problem names: `Configuration`, `PolicyFile`, or `Document` for the `index.md` of a bundle. `Other` with the rule name when it names no file | None | `Error` |
| Source and configuration problem | `problems` of the mount configuration, with the configuration layer of each, and of the source composition | `Configuration` | See "Subject of a configuration problem" below. `Other` with the container for a discovery problem | None | `Error`. `Warning` for `DiscoveryLimitReached` and `DiscoveryScopeUnreadable` |
| Scan limit | A scan of the Markdown files of a bundle, or of the files outside the bundles, that stopped at its file limit | `Configuration` | `Other` with the folder | None | `Warning` |
| Prose Term Audit finding | `dict.findings` | `TermAudit` | `Document(path = document_path)` | None | `Warning` |
| Workflow problem | `effective_workflow.problems` (SRC-3) | `Workflow(code~)` | From `WireWorkflowSource`: `PolicyFile` for `PackFile`, `Configuration` for `Setting`, `Other` with the name for `BuiltIn` or for no source | None | `Error` for `NotUsable` and `PackInvalid`. `Warning` for each other code |

**Rule findings include the EARS findings and the OpenSpec checks.** `openspec-requirement-not-ears` and the other checks of the OpenSpec profile are rules. They need no source of their own.

**Subject of a rule finding.** `InBundle` and `Stray` give `Document` with the path from the workspace root. `PackSubject(path)` gives `PolicyFile(path)`. `ConfigSubject` gives `Configuration` with the path of the configuration file of the plan. `ProfileSubject(name)` gives `Other(name)`. A function of the rule plan reply does this mapping now (`pkgs/server/core/rule_plan_reply.mbt:1196`). `problems_of` uses that function and adds no second one.

**Rule plan problems.** The mapper from a merge problem to its wire form exists (`merge_problem_to_wire`, `pkgs/server/core/rule_plan_reply.mbt:506`), and `problems_of` makes the message from it. The running example is the merge problem `UnknownRule` with the source `Setting(file = "mission-control.toml", key~)`, so its subject is `Configuration(path = "mission-control.toml")`. The setting problems reach the evaluation as text now (`ScoringBundleInput.extra_problems`, `pkgs/server/core/scorecards.mbt:552`). The loader of the rule plans gives the evaluation the typed values next to that text (task 2.2).

**What is not a rule plan problem in the list.** `read_rule_plan` gives three more kinds of problem for a scope. The list does not make a `RulePlan` problem from them, because the validation reports each as a finding of a rule of the merge (`is_merge_rule`, `pkgs/okf/packs/layers.mbt:653`), and a second row for the same fault helps no user:

- A policy file that did not load. Each entry of the failed sources has a profile that reports `rule-pack-invalid` (`layers.mbt:1235` and `1469`).
- An extension that is not usable or that the host stopped. The validation reports `extension-unavailable` and `extension-stopped`.
- A merge issue (`Merge` in the wire type). The validation reports it as `rule-override-refused`, `rule-disabled` or `rego-classifier-failed`.

**Subject of a configuration problem.** A `ConfigOrigin` has the text of the file as the loader read it: an absolute path of the host in its native form (`display_origin_of`, `pkgs/server/core/mount_config.mbt:185`), for a file in the workspace and for a file of the user or of the system. The first form of this design copied that text into the subject. That was wrong: a test of the spec expects `mission-control.toml`, two problems of one file then have two groups, and a path of the home folder of the user is on the wire. So:

- The loader of the mount configuration records the layer of each problem: system, user or workspace. It reads the three layers one after the other (`load_workspace_mounts`, `mount_config.mbt:948`), so it knows the layer.
- A pure function gives the subject from the layer, the origin and the workspace root. For the workspace layer, it removes the root from the origin and writes the rest with `/`: `Configuration(path = "mission-control.toml")`. The root can have the form of Linux or of Windows, and the function has a test for each.
- For the user layer the subject is `Other(label = "User configuration")`, and for the system layer `Other(label = "System configuration")`. An origin of the workspace layer that is not below the root gives `Other(label = "Workspace configuration")`.

**The message of a configuration problem has no path of its file.** The first form of this design accepted a path of the host in the message. The code shows that each read or parse failure has one: the reason of `ConfigParseFailed` starts with the path of the file, and on Windows that path has `/` while the origin has `\`. So a pure function replaces the path of the file (in both forms) with the name of the file, and makes a path below the workspace root relative to the root. It runs for the reasons of `ConfigReadFailed`, `ConfigParseFailed` and `DiscoveryScopeUnreadable`. A value that the user wrote in a configuration file, such as the path of a mount, stays in a message as the user wrote it.

**The mount loader repeats a problem.** The loader reports a file that does not parse one time for each part of the file that it reads (nine or ten times in the tests). The list has one problem, because equal problems that are about no document are one problem. This change does not correct the loader.

**A configuration file that does not load gives one problem.** A `mission-control.toml` that is not valid TOML is a problem of the mount loader (`ConfigParseFailed`), a configuration problem of the rule plan (`RulePlan::with_configuration_problem`, `pkgs/server/scorecards.mbt:777`), and a workflow section read failure (`CommittedWorkflowPolicy::not_readable` emitting `PackInvalid` for `Setting(file~, key="workflow")`). The owner decided: one problem for that file, with the source `Configuration`. `problems_of` removes a `RulePlan` `NotLoaded` problem and a workflow `PackInvalid` problem for `Setting(file~, key="workflow")` whose subject is a configuration file for which a `Configuration` problem of a read or a parse exists. The separate workflow `NotUsable` problem (with no file source, grouped under the effective workflow name) stays so the user knows the workflow fell back to `openspec-sdlc-v1`.

**One problem for a fault that two checks report.** The code has two more cases of one fault with two reports, and the list keeps one report of each:

- *A term of the dictionary.* Each Prose Term Audit finding is also a finding of the rule `dictionary-deprecated-synonym` or `dictionary-synonym-normalization`, which the validation of the bundle reports. The list has the `TermAudit` problem, which names the preferred label, and no `Rule` problem of these two rules (`is_term_audit_rule`, `pkgs/server/core/dictionary_profile.mbt`).
- *A setting that names no rule.* The merge reports the name as the problem `UnknownRule`, with the setting and its file, and the validation of the policy root and of each bundle reports it again as a finding of `validation-config-unknown-rule`. The list has the rule plan problem, and no problem of that rule for a name that a merge problem of the same plan has.

The requirement `One problem for a fault that two checks report` states both.

**Problems that the plan records for the scorecards are not read.** `RulePlan::plan_problems()` has the scan limit and a configuration file that did not load, as text for the scorecard replies. `problems_of` does not read it: the shell gives the same facts as typed values (`ScanLimit`, `RulePlanProblemInput::NotLoaded`).

**Equal reports that are about no document are one problem.** The validation of each bundle reports again a finding that is about no document. A test of the rule plan reply has the finding of the pack `rules/bad.yaml` one time for the policy root and one time for the bundle `design` (`pkgs/server/core/rule_plan_reply_test.mbt:2056`). The scorecards also give such a finding to each document (`pkgs/server/core/scorecards.mbt:820`). So `problems_of` reads the validation findings and not the scorecards, and keeps one problem for the problems that are equal in all five fields when the subject is not a document. This is the rule of the rule plan reply (`is_non_document_subject`, `pkgs/server/core/rule_plan_reply.mbt:1214`).

**Findings of a document are never merged.** The first form of this design merged each two equal problems. The adversarial review showed the cost: a rule can report two findings for one document with the same message and no line, and they differ only in the fields that a problem does not have (`part`, `hint`, `points`). The gate `Error Findings` and the `Rules` view count two, so the list must count two. A user who corrects one of them then sees the count go down.

**The message of a rule finding** is the message of the finding. The hint of the finding (`Finding.hint`) is not on the wire in the first slice.

**Severities that this design selects.** The wire types of the Prose Term Audit, the source problems, the rule plan problems and the workflow problems have no severity. The table gives my selection:

- A rule plan problem is an `Error`, because the plan that the server uses is not the plan that the files ask for.
- A Prose Term Audit finding is a `Warning`. It stops the gate `Data Dictionary Hygiene`, but it is about the words of a text and not about a broken file.
- A discovery limit is a `Warning`, because the server did its work for the part that it read.
- `NotUsable` and `PackInvalid` are an `Error`, because the server uses a different workflow, or does not use a pack, from what the workspace selects. The other workflow codes are a `Warning`, because the server uses the selected workflow without one change.

These selections are in the requirement `Severity of problems that are not rule findings`. The owner accepted them.

### SRC-2. Sources that come later

| Source | Why not in the first slice |
| --- | --- |
| Resource view problems (`NoOutline`, `InputNotUsed`) | The evaluation builds the views, but its result does not keep the problems of each view. It needs a change to the view cache. |
| Problems of the tests of the policies | `read_rule_plan` finds them when it runs the tests and the fixtures of each policy, with a step limit (`pkgs/server/core/rule_plan_reply.mbt:647`). The evaluation of the scorecards does not run those tests. |
| Product findings | `list_products` composes the mounted sources in a different call (`pkgs/server/analysis_executor.mbt:228`), which no cache keeps. To add it to each call of the list makes each call read the mounts. |
| Intent adapter diagnostics (`WireIntentDiagnostic`) | The value has a `kind` as text and no severity. It needs a decision on the severity of each kind. |
| Text problems of the knowledge base, the comments, the dictionary and the scorecards | They are text with no location and no severity. They first need a typed form. |
| Problems of agent configuration and of extensions | They are for the machine or the project, and not for the content of a workspace. They need a decision on where they show. |

Each later source adds one case to `WireProblemSource` and one mapper, and changes no other part of this design.

**Comments are not problems.** The brief named comments as a place with problems. An open comment thread is a question or a note of a person. VS Code has a different panel for comments. This change does not show them.

### SRC-3. How the workflow and the dictionary problems join

Both changes are on the integration branch before the implementation of this change starts (the campaign plan). The design does not need their code to be final, only these two facts.

**Workflow problems.** The branch `add-workflow-contracts` adds `WorkspaceSdlc.effective_workflow : WireEffectiveWorkflow`, with `problems : ReadOnlyArray[WireWorkflowProblem]` (`code`, `message`, optional `source`). The evaluation builds the `WorkspaceSdlc`, so `problems_of` has the value. The case `Workflow(code~ : WireWorkflowProblemCode)` uses the code type of that branch. The codes are `OverrideRefused`, `ChangeRefused`, `ChangeNotApplied`, `NameConflict`, `NotUsable`, `PolicyNotApplied` and `PackInvalid`. Task group 3 has this mapper and names the dependency. If that change is not on the integration branch when group 3 starts, group 3 waits and the other groups continue: only the case `Workflow` and its mapper need the type.

**Dictionary problems.** `WorkspaceDictionary.findings` exists on the integration branch now, and the evaluation already gets the dictionary. The branch `add-project-domain-language` keeps the wire type `WireTermAuditFinding`. It changes which findings the server reports (one for each label of each document) and which term the finding suggests. So the mapper of this change needs no type of that branch, and the list shows what that change decides. The message of the problem is made from the fields of the finding: ``Use `Requirements specification` in place of `Spec Delta`.``

Two limits follow from that wire type, and the design accepts them for the first slice:

- A Prose Term Audit problem has no line. The audit function of that branch has the line of each occurrence (`TermOccurrence.line`, `pkgs/server/core/dictionary_audit.mbt`), but the wire finding does not. A later change can add the line of the first occurrence.
- The server audits intent documents only. The command `mission-control dictionary audit` audits other files, and its `dictionary.finding` records are not in this list.

### SRV-2. The list is current at each call, and the UI decides when to call

**Selected: no push event.** The UI calls the command:

1. When it loads or reloads the analysis of a workspace. `Model::ensure_sources` gets one more step, `ensure_problems`. The counts of the status bar are then as current as the scores and the gates that the user sees.
2. Each 30 seconds while the `Problems` tab is in view, the page is visible, and the UI is connected. This is the pattern of the Home timer (`@sub.every`, `apps/web/app.mbt:468`), which reads the same page visibility of the model (`Model::home_visible`, `apps/web/state/runs.mbt:120`). The subscription exists only while the condition is true.
3. When the user activates `Refresh` in the tab, or `View: Refresh Problems` in the palette.
4. When the `Problems` tab comes into view and the UI has no current list for the workspace: no list, a failed call, or a list that is not current. This is `ensure_problems` without `force`, so a current list and a call in progress stay. Without this step, a user who opens the tab after a failed call waits for the timer.

**Rejected for the first slice: an event `workspace_problems_changed`.** An event needs a part of the server that knows that a file changed. No such part exists. A file watcher for three operating systems is a change of its own, with platform behavior that CI runs only on Linux. When it exists, the event can replace the timer and the UI state does not change, because the event only starts the same call.

**Cost.** While the drawer is closed, the counts of the status bar do not change after an edit of a file in a different program, until one of the moments of item 1. The scores and the gates have the same limit now. The owner decided that the UI makes no timed call while the drawer is closed or shows a different tab. The requirement `Load and refresh of the problem list` states it.

**One call at a time, and no old reply.** Two calls for one workspace can be in progress: the timer starts one, and a configuration save then starts a second with `ensure_sources(force=true)`. Their replies can come in the other order. So the state of a workspace has a generation number, as the rule plans have (`rule_plans.bump_generation`, `apps/web/state/rules.mbt:1198`). Each call has the generation of its start, and the step ignores a reply or a failure with an older generation. A timer message does nothing while a call for the workspace is in progress, as the Home timer does (`apps/web/state/runs.mbt:138`). A reload of the analysis and `Refresh` always start a new call with a new generation.

#### Load states of the problem list

```mermaid
stateDiagram-v2
  [*] --> NotLoaded
  NotLoaded --> Loading: workspace opens
  Loading --> Ready: reply
  Loading --> Failed: call refused
  Failed --> Loading: Retry
  Ready --> Refreshing: timer, Refresh, or reload of the analysis
  Refreshing --> Ready: reply
  Refreshing --> NotCurrent: call refused
  Ready --> NotCurrent: connection lost
  NotCurrent --> Refreshing: Retry, or connection comes back
```

### SRV-3. The limit and the order

The server sorts the problems before it cuts the list, so the reply is the same for the same files:

1. The full list is sorted by subject, line (no line first), severity (`Error`, `Warning`, `Info`), source, and message. The subject order is `Configuration`, `PolicyFile`, `Other`, `Document`, and then the path or the label. That is the order of `FindingSubject::sort_key` (`pkgs/okf/validation.mbt:59`).
2. The counts are made from the full list.
3. When the list has more than 1,000 problems, the server keeps all errors, then warnings, then infos, each in the order of step 1, until it has 1,000. It then sorts the kept problems in the order of step 1.

**Why a limit.** The tab makes one DOM row for each problem. A workspace with a new rule can have thousands of findings: a scenario of `app/rule-views` has 120 findings for one rule. 1,000 rows is a list that a person can use with the filters. The counts stay exact, so the status bar is correct when the list is cut. The alternative, a limit for each rule as in the rule plan (50), hides errors of a rule with many findings behind infos of other rules. Not selected.

### UI-2. The state of the UI and the pure projection

```moonbit
/// The problems of the workspaces, and what the user selected in the tab.
pub struct ProblemsState {
  loads : ReadOnlyArray[(@app.WorkspaceId, ProblemsLoad)]
  generations : ReadOnlyArray[(@app.WorkspaceId, Int32)] // of the last call for each workspace
  severities : SeverityFilter            // three toggles, all on at the start
  query : String
  collapsed : ReadOnlyArray[@app.WireFindingSubject]
  selected : ProblemKey?                 // the five fields and the number among equal problems
  focus : ProblemsTreeItem?              // the header or the row with the tab stop of the list
}

pub(all) enum ProblemsLoad {
  Loading
  Ready(@app.WorkspaceProblems)
  Refreshing(@app.WorkspaceProblems)
  NotCurrent(@app.WorkspaceProblems, reason~ : String)
  Failed(String)
}
```

`ProblemsLoad` is a union, so "a failed first call that shows an old list" and "a list with no load state" cannot be values. The filters, the collapsed groups and the selection are in memory only. They stay when a reply comes, and a key that the new reply does not have is removed.

The call number is one number for each workspace, and not one number for the page. With one number, a call for a second workspace makes the reply of the first workspace an old reply, and the list of the first workspace then stays in `Loading`. The requirement `One timed call at a time` states the rule for each workspace.

The field `focus` is the item that the user moved to last with the keyboard. The list has one tab stop, and that stop is on this item, or on the first header when the field has no value (`tree_tab_stop`). `ProblemsTreePlace` gives the place of an item among the groups in view and its DOM identifier, so the step and the view use the same identifier for the effect that moves the focus.

The view reads one pure function:

```moonbit
pub fn problem_groups(
  problems : ReadOnlyArray[@app.WireProblem],
  severities : SeverityFilter,
  query : String,
  collapsed : ReadOnlyArray[@app.WireFindingSubject],
) -> ReadOnlyArray[ProblemGroup]
```

`ProblemGroup` has the subject, its label, the rows that pass the filters (the matching problems of the spec), and the fact that it is collapsed. The class of a group for the order comes from its matching problems, so a group whose only error is hidden by a toggle is not before a group with a visible warning. The order has a rule for each tie (requirement `Order of groups and rows`), so two inputs with the same problems give the same groups. The text filter keeps a problem when its message, the label of its source or the label of its subject contains the text. It uses the case folding of the palette (`lower_case` in `apps/web/state`) and takes the spaces off the two ends of the text. It does not use `finds` of the palette, which tests each word of a query alone: the requirement `Filters of the Problems tab` says that the text is in the field, and a path or a message with spaces must match as one text. The functions `next_problem` and `previous_problem` read the same groups, so the keyboard order is the order on the screen.

The view reads three more pure values of the model, so that the view has no rule of its own. `Model::problems_tab_body` gives a `ProblemsTabBody`: no workspace, the first load, no list with its reason, a clean workspace, filters that hide each problem, or the groups. `Model::document_destinations` gives the documents that a reader can show, by path, one time for all rows of the tab. `problems_tree_key` gives a `ProblemsTreeStep` for a key on an item of the list, or nothing for a key that does nothing there, and the step gives its message. The view gives the function no key with `Ctrl`, `Alt` or the command key, so `Alt+ArrowLeft` stays the shortcut that goes back.

The laws in `tests/web-laws/problems_laws_wbtest.mbt`:

- **Partition.** The rows of all groups are the problems that pass the filters, each one time.
- **Filter only removes.** For each filter, the rows with the filter are a part of the rows without it.
- **Counts ignore the filters.** The counts of the toggles and of the status bar are equal for each filter value.
- **Collapse keeps the rows.** A collapsed group has the same rows and the same count.
- **Order.** The groups and the rows have the order of the requirement `Order of groups and rows`, for each permutation of the input.
- **Next and previous.** `next` and then `previous` gives the first problem again. `next`, applied as many times as the matching problems, gives each matching problem one time. With no selection, `next` gives the first matching problem and `previous` gives the last.

The laws of the server in `tests/server-laws/problems_laws_wbtest.mbt`:

- **Round trip.** `WireProblem` and `WorkspaceProblems` are equal after JSON encoding and decoding.
- **One problem for each finding of a document.** For each list of findings of documents below the limit, also with equal findings, the reply has as many `Rule` problems as findings, with equal severity, line and message.
- **No equal problems that are about no document.** No two problems of a reply whose subject is not a document are equal, for each list of inputs with repeated values.
- **Constructor.** Each reply of `problems_of` passes the smart constructor of `WorkspaceProblems`.
- **Message limit.** No message of a reply is longer than 4,096 bytes, for each input text, and a cut message is valid UTF-8.
- **Counts.** `errors + warnings + infos == problems.length() + omitted`.
- **Cut by severity.** No omitted problem has a higher severity than a kept problem.
- **Order.** The reply is equal for each permutation of the inputs.

### UI-3. The status bar control

The status bar gets a second trigger, `Problems`, before `Diagnostics`: an error icon with the number of errors, a warning icon with the number of warnings. It is a `button` with `aria-expanded`, `aria-controls` for the drawer, and the accessible name `Problems: 1 error, 2 warnings`. It shows no number of infos: the status bar tells if the user must act.

The two triggers follow one rule: a trigger shows its tab, and closes the drawer when its tab is in view. For `Diagnostics`, "its tab" is the diagnostics tab that the user selected last. `DiagnosticsState` gets the field `monitor_tab : MonitorTab` for it. `MonitorTab` has the cases `Events` and `Activity` only, so the field cannot name the `Problems` tab. Both triggers dispatch `ActionChosen`: `ToggleProblems(Bool)` and the existing `ToggleDiagnostics(Bool)`.

The palette follows the same rule. It makes its entry from `ToggleDiagnostics(!model.diagnostics.open)` now (`apps/web/state/actions.mbt:504`), so with the drawer on `Problems` it shows `Close Diagnostics`, and the entry closes a drawer that shows no diagnostics. The value becomes "a diagnostics tab is not in view". The requirement `Diagnostics toggle in the palette` of `app/command-palette` changes with it (a MODIFIED requirement of this change).

The control is in view also with no open workspace, with the word `Problems` and no number, so its place in the status bar does not move when a workspace opens.

### UI-4. Where a problem opens

A pure function gives the destination from the model and the problem. The view shows a row as a control only when the destination is not `NoDestination`.

```moonbit
pub(all) enum ProblemDestination {
  ChangeDocument(item_id~ : String, doc_index~ : Int32)
  SpecDocument(index~ : Int32)
  KnowledgeDocument(doc_id~ : String)
  RulesView
  WorkflowView
  NoDestination
}
```

| Problem | Destination | Existing state that it sets |
| --- | --- | --- |
| `Document` that is in the packet of a live change | `ChangeDocument` | As `LiveIntentSelected` and `LiveDocSelected` in Review |
| `Document` that is a current specification | `SpecDocument` | As `JumpToSpec` (`apps/web/state/model.mbt:3406`) |
| `Document` that is a Knowledge Base document | `KnowledgeDocument` | As `JumpToKbDoc` (`model.mbt:3430`) |
| Source `RulePlan`, or subject `PolicyFile` | `RulesView` | As `SetKnowledgeView(Rules)` |
| Source `Workflow` | `WorkflowView` | `SetPerspective(Plan)` with the plan view that shows the effective workflow |
| Each other problem | `NoDestination` | Text with no control |

A problem with a line also sets the `Source` mode and the focused line, and gives the effect `ScrollToSourceLine`, as the `Scoring` tab does for a finding (`apps/web/state/scoring.mbt:384`). The step pushes one entry to the navigation history when the perspective changes, so `Alt+Left` goes back.

A Knowledge Base document opens with `Model::open_kb_document_from_elsewhere`, the step that the `Comments` surface uses for a document of a different perspective. It sets the perspective, the Knowledge Base view and the document, and pushes the entry of the navigation history. A `Workflow` problem maps to `WorkflowView` before the `PolicyFile` check so workflow pack files open `Plan` on `StateMachine` rather than `Rules`, and uses the canonical `workflow-*` labels from `docs/guides/workflow-packs.md`. A row with a destination has a `title` that says where it opens: `Open in Review`, `Open in the Knowledge Base`, `Open the Rules view` or `Open the workflow view`.

**A document is tested in the order of the table.** A document of a live change is also a file of the workspace, so the first match wins. `Model::document_destinations` makes the map from a path to a destination in this order, one time for all rows of the tab.

**A document that no loaded list has** gives `NoDestination`. The lists come from `list_workspace_intent` and `list_workspace_knowledge`, which the UI loads with the workspace.

**Configuration files have no destination in the first slice.** The action `OpenConfigEditor(scope)` opens an editor for a scope (`Project`, `LocalOverride`, `User`, `Global`), not for a path. The mapping from the path of a problem to a scope needs the list of the configuration files, which the UI loads only for Settings. A later change adds it. The row shows the path, so the user can find the file.

**Focus.** The focus stays on the row, and the drawer stays open. A user who goes down a list of 20 problems with `Enter` and `ArrowDown` then does not lose the list after each problem. The alternative, to move the focus to the document, is what VS Code does for `Enter`. It makes the keyboard walk of the list slow, and the UI has no stable focus target in each reader.

### UI-5. Keyboard and accessibility

The list is an ARIA tree: `role="tree"` on the list, `role="treeitem"` with `aria-expanded` and `aria-level="1"` on a group header, `role="group"` on its rows, and `role="treeitem"` with `aria-level="2"` on a row. It has one tab stop (roving `tabindex`), so a user does not press `Tab` 1,000 times to leave the list. The keys are in the requirement `Keyboard use of the problem list`. The `Rules` view has the same kind of key movement with focus targets (`RulesRuleKeyMoved`), and the new `FocusTarget` cases follow it.

The tree is flat in the DOM: a header and the `role="group"` of its rows are siblings, and `aria-level` gives the level. A header has the name of its subject and the number of its matching problems, for example `mission-control.toml, 1 problem`, and its severity mark is decorative. A row has the name of the requirement `Severity that does not use color only`: the word of the severity, the message, the source and the line.

The tab list of the drawer has three tabs. Its keys become `ArrowLeft`, `ArrowRight`, `Home` and `End` with wrap, as the perspective tabs have. Today the two tabs switch with each arrow key (`apps/web/chrome/diagnostics.mbt:591`). A key selects the tab and moves the focus to it: the message `DiagnosticsTabKeyMoved` gives the effect `Focus(BottomPanelTab(tab))`. A click on a tab keeps the message `DiagnosticsTabChosen`, which moves no focus.

Each severity has an icon with a different shape from `@assets` and a text label (`labeled_icon`): `OctagonX` for an error, `Warning` for a warning and `Info` for an info. `OctagonX` and `Info` are new icons. The mark of a severity is the icon on a color pair that the theme law already tests: `--rui-destructive-surface` with `--mc-bad-fg`, `--mc-wait-surface` with `--mc-wait-fg`, and `--mc-brand-surface` with `--mc-brand-fg`. So the change adds no color pair and no case to the theme law. The toggles are buttons with `aria-pressed`, as the filter pills of `Events`.

The `svg` of an icon can take the focus of a click, and the middle of the status bar control is an icon. The icons of the status bar controls, of the toggles and of the list take no pointer (`pointer-events:none`), so the focus of a click goes to the button, the header or the row. The browser check of task 5.4 tests this for the control and for a row.

**`F8` and `Shift+F8`.** These are the keys of VS Code for the next and the previous problem. `Shortcut` gets two cases. They work with the focus in any place, also in a text field such as the Problems filter input, because `F8` types no character. They have the guards of the other navigation shortcuts (`Model::shortcut_msg`, `apps/web/state/shortcuts.mbt:119` to `155`) plus the configuration editor guard (`!(self.main_surface is ConfigEditorSurface)`): they do nothing while a dialog, a diagram overlay, the Settings page or a configuration editor is open, or while the drawer is maximized. Without these guards, `F8` opens a document behind Settings or discards unsaved TOML configuration edits. The keys move over the matching problems, also in a collapsed group, and expand the group. `ArrowDown` and `ArrowUp` move over the rows that are in view. The spec uses "matching problem" for the first and "the rows of the expanded groups" for the second. A problem with `NoDestination` is selected and opens nothing.

No one of Chromium, Firefox and WebKit takes `F8` or `Shift+F8` from the page. The browser check of task 5.4 is the gate for the keys, and it passes in the three browsers (Playwright, headless, on Windows): `F8` in the text filter selects the problem and opens its document, and `Shift+F8` goes back. The check does not run the desktop shell. On a Mac keyboard, `F8` without the `Fn` key is the Play/Pause key of the system, unless the user selected standard function keys. The user documentation says this, and the palette entries are the path that needs no function key.

**No shortcut for show and hide.** VS Code uses `Ctrl+Shift+M`. The owner decided: no key, because a browser uses that key (Firefox has it for the Responsive Design Mode). The status bar control and the palette entry are enough.

### UI-6. The browser keeps the state of the drawer

The brief asked if `ui_config` can keep the state. It is the wrong place. `ui_config` is the layout that the server reads from the configuration files under `[ui.panels]`, and writes in the scopes `LocalProject`, `User` and `Global` (`UiConfigScope`, `pkgs/contracts/app/ui_config.mbt:325`). A team can commit the file of the project. The height of a drawer on one screen is not a setting of a project, and a write to a file for each drag of the splitter is not acceptable.

The state of each other part of the window (the widths of the sidebars, the open panels) is in the storage of the browser: an effect `Store…` of the pure step, and `@browser.store_text` in the shell (`apps/web/browser/dom.mbt:104`). The drawer follows that:

- A value `BottomPanelPrefs` with `open : Bool`, `tab : DiagnosticsTab` and `height : DiagnosticsHeight`, and one effect `StoreBottomPanel(BottomPanelPrefs)`.
- The step gives the effect when one of the three fields changes. A drag of the splitter gives many `DiagnosticsResized` messages. The shell writes the value for each one, as it does for the sidebar widths.
- `Model::Model` gets the value at the start. The parser gives the default for a text that is not valid, and `DiagnosticsHeight::clamped` clamps the height.
- The maximized layout is not kept. A page that starts with a maximized drawer hides the workspace, and the user did not ask for that in this page.

A restored open drawer on `Activity` starts the calls that a reconnect starts now (`apps/web/state/model.mbt:4925`). That code starts `ReadDiagnostics` for each open drawer. With the drawer on `Problems` the call has no reader, so the step starts the diagnostics calls only when a diagnostics tab is in view, and starts them when the user selects one (requirement `Diagnostics calls only for the diagnostics tabs`).

### UI-7. The tab when it has no row

The texts are in the requirements `States of the tab without problems in view` and `Failed and old problem lists`. Two rules of the design:

- **The tab never shows "no problems" for a list that it does not have.** `Failed`, `Loading` and "no open workspace" each have a different text. This is the reason for the union `ProblemsLoad`.
- **A filter that hides each problem is not a clean workspace.** The text names the filters and gives `Clear filters`.

The empty state of a clean workspace is one line with a check icon. It gives no instruction, because the user has nothing to do.

### UI-8. The command palette

| Entry | Action | Enabled |
| --- | --- | --- |
| `View: Show Problems` / `View: Hide Problems` | `ToggleProblems(Bool)` | Always, also disconnected |
| `Navigation: Go to Next Problem` (`F8`) | `GoToNextProblem` | The list has a visible problem |
| `Navigation: Go to Previous Problem` (`Shift+F8`) | `GoToPreviousProblem` | The list has a visible problem |
| `View: Refresh Problems` | `RefreshProblems` | Connected, and a workspace is open |

Each is a case of `@state.Action`, with its availability in `Action::enabled`. The controls of the tab, the status bar, the shortcuts and the palette dispatch `ActionChosen` with the same action (rule 4 of `apps/web/AGENTS.md`). The entries use the existing categories `View` and `Navigation`, so the requirement `Category prefixes in the command palette` does not change.

The palette does not list each problem as an entry. A mode of the palette for problems is possible later.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| The counts of the status bar are old while the drawer is closed and a file changes in a different program. | The same limit as the scores and the gates now. The counts change at each reload of the analysis. The owner decided that the closed drawer has no timer. |
| A workspace with a Wasm extension gets no cache, so each call of the timer evaluates the rules. | The bench measures 690 to 700 ms for each call of such a workspace. With the timer that is one evaluation of less than a second in each 30 seconds, in the worker process, only while the tab is in view. That cost is accepted, and the reply gets no field that stops the timer. The cost of the program of an extension is not in this number: the bench declares an extension that no host can run. |
| A call without a change is not free: it reads the configuration, the policy files, the mounts and the dictionary, and after this change it lists the folders outside the bundles. | The bench measures 337 ms for a call without a change. The timer runs only with the tab in view, and makes no call while a call is in progress. |
| The executor without workers can evaluate the rules two times for two calls at the same moment. | The results are equal. No lock is added. See SRV-1. |
| The walk of the folders outside the bundles makes each call longer for a workspace with many folders. | The walk reads no file and has the file limit of a bundle scan, and the list has a `Warning` when the walk stops at it. The bench measures 411 ms for a call without a change after 300 Markdown files in 10 folders outside the bundles are new, which is 74 ms more than the call before these files. |
| A workspace with many Markdown files outside the bundles has one `stray-markdown` warning for each, up to the scan limit of 1,024. | The `Rules` view shows the same findings now, 50 for each rule. The tab has the toggle `Warnings` and the text filter, and the errors show first. A user who wants no such warning puts the files in a bundle or disables the rule in the policy root. |
| A document of an OpenSpec bundle with no `description` has the warning `concept-missing-description`, and a spec delta of a new capability has `link-broken` for the specification that does not exist yet. A workspace with many OpenSpec documents then has many warnings. | These are findings of the default rule plan, and the `Rules` view counts them now. This change does not change a rule. The counts of the status bar show errors and warnings as two numbers. |
| The message of a rule finding, or a value that a user wrote in a configuration file, can have a path of the host. | The subject has none, and the message of a read or parse failure has none (SRC-1). The view is of the same machine and session. |
| A row of a configuration problem does not open a file. | The row shows the path. The later change with the mapping from a path to a scope adds the control. |
| The names `DiagnosticsState` and `DiagnosticsTab` are not exact after this change. | Recorded in UI-1. A later change with no behavior renames them. |
| The desktop shell takes `F8`. On a Mac keyboard it is a media key. | The check of task 5.4 passes in Chromium, WebKit and Firefox, so no browser takes the key. No check runs the desktop shell. The palette entries stay as the keyboard path, and the user documentation tells the Mac limit. |
| A reply with 1,000 problems is large. | The bench measures 272,020 bytes for 1,000 problems with the message of a real rule, and 8,378,020 bytes when each message is at its limit of 4,096 bytes and has only quotation marks. The frame limit of a worker is 16 MiB (16,777,216 bytes). |
| The limit of 1,000 hides infos of a workspace with many problems. | The counts are exact, the tab tells how many problems are not in view, and the errors show first. |
| The new status bar control is in each screenshot of the user documentation that shows the full window. | Task 8.3 compares the six screenshots of `site/assets/screenshots/` with the new UI and captures again each one that shows the status bar. |

### Measurements of the server bench

`mise run bench:server` (native, release build) gives these numbers for the command `list_workspace_problems`. The workspace of the bench has 295 small documents and two documents of 1 MB in the bundle `kb`, and two OpenSpec documents. The calls go to the analysis worker of the real command. The machine of the measurement ran other work at the same time, so the numbers show the size of each cost and not its exact value.

| Metric | Value | What it measures |
| --- | --- | --- |
| `problems_warm_ms` | 337 ms | A call without a change. The cache answers, and no rule is evaluated. |
| `problems_outside_first_ms` | 617 ms | The first call after 300 Markdown files in 10 folders outside the bundles are new. The rules are evaluated again. |
| `problems_outside_warm_ms` | 411 ms | The next call without a change, with these 300 files. |
| `problems_extension_first_ms` | 700 ms | The first call after the configuration declares a Wasm extension. |
| `problems_extension_repeat_ms` | 690 ms | The next call without a change. A workspace with an extension has no cache, so the rules are evaluated again. |
| `problems_reply_bytes` | 272,020 bytes | The JSON of a reply with 1,000 problems that have the message of the rule `openspec-requirement-not-ears`. |
| `problems_reply_max_bytes` | 8,378,020 bytes | The JSON of a reply with 1,000 problems whose messages are at the limit of 4,096 bytes and have only quotation marks. |

For comparison, the same run gives 430 ms for `warm_board_ms`: one call of `list_workspace_intent` and one of `evaluate_workspace_sdlc` without a change.

## Migration Plan

The change adds one command and adds no field to an existing reply. The server and the UI are of one build, so no version of the UI meets a server without the command. The stored state of the drawer is new: a browser without it starts with the drawer closed. To remove the change, revert it. The storage key that stays in a browser is not read.

## Open Questions

No question is open. The owner decided the three questions of the first form of this design, and the decisions are in the requirements:

1. **Severities.** The selections of SRC-1 are accepted: Prose Term Audit findings are a `Warning`, and the workflow codes `NotUsable` and `PackInvalid` are an `Error`.
2. **Timer with the drawer closed.** No timed call while the drawer is closed. The counts refresh when the analysis loads, on `Refresh`, and while the `Problems` tab is in view.
3. **Shortcut for show and hide.** No key. The palette entry and the status bar control are enough. `F8` and `Shift+F8` stay.

The adversarial review of the first form (Gemini 4 Neon, at commit `d0ce313d`) gave the verdict "does not hold", with four findings of the first priority. Each finding has a correction in this design: the files outside the bundles and the workspace with no document (SRV-1), the digest of the cache and the real cost of a call (SRV-1), the paths of the host (SRC-1), the constructor of the reply (CONTR-2), the calls out of order (SRV-2), the message limit (CONTR-1), the merge of equal findings (SRC-1), the palette entry and the name of the region (UI-1, UI-3), the guards of `F8` (UI-5), and the order with ties (UI-2).
