# Design

## Context

See [proposal.md](proposal.md) for the motivation. Wave A of the campaign gives the call port, the set of extensions, the host, the declaration of an extension and the record of the extensions that a rule plan uses. It also gives one call port for each rule layer of each rule plan, the scope of a rule plan, the stop of a call port after four failed calls or after its total time, and the finding `extension-stopped`.

Observed facts that shape the design:

- The body of a classifier rule of a rule pack is `ClassifierBody`, with the alternatives `Pattern` and `Rego` (`pkgs/okf/packs/classify.mbt:388`). The parser accepts the keys `name`, `in`, `match`, `where`, `ignore-case`, `assert` and `rego` (`classify.mbt:499`).
- A classifier is the trait `Classifier` (`pkgs/resource/view/view.mbt:485`). Its method `classify` is synchronous and gives a list of facts.
- `build_rego_classifier_input` (`pkgs/okf/packs/rego_classifier.mbt:711`) makes the input of a Rego classifier: `resource.facts`, `parts`, `lines` and `ranges`, with only the facts that the rule layer trusts, and with no origin, no path and no fact `classifier-problem`.
- `decode_rego_classifier_output` reads a list of fact objects and gives all of the facts or none.
- `decode_rego_classifier_output` takes a JSON value. A reader that calls itself for each level of a value, such as `@value.Value::from_json` (`pkgs/rego/value/codec.mbt:4`), ends the program for a value that is nested deep enough on the native and wasm-gc targets, and `@json.parse` accepts 2,000,000 levels. The adversarial review measured this.
- A failed Rego classifier gives the fact `classifier-problem` about the full resource. Validation reports one `rego-classifier-failed` finding for each origin of such a fact (`okf/rego-rules`, "Rego classifier failure finding").
- Validation makes the view of each document of a bundle only when the plan has a Rego classifier or a profile classifier for that bundle (`RulePlan::has_rego_or_profile_classifier_for`, `pkgs/okf/packs/layers.mbt:2124`). For each other bundle it reports a classifier problem only for a view that a rule made.
- A rule plan makes the view of a document when the first rule asks for it, and keeps it for the validation (`RulePlan::rule_sets`, `layers.mbt:2306`). The order of the views thus depends on the rules.
- `mission-control kb validate` makes one rule plan for each group of bundles with equal rule settings, and validates the full knowledge with each plan (`apps/cli/command/validate.mbt:1264`). A project whose bundles have no settings of their own has one rule plan.
- A rule plan admits at most 128 Rego classifiers (`okf/rego-rules`, "Rego classifier admission limits").
- A fact of a classifier of a rule pack has the origin of the layer that uses the pack (`okf/classifiers`, "Fact origin of a classifier").
- Measured in wave A's design: a call of a small guest takes 1 ms, and a call of a guest with a JavaScript engine takes 17 ms for a small request.

## Goals / Non-Goals

**Goals:**

- An extension classifier gets what a Rego classifier gets and can give what a Rego classifier can give. It is a different language for the same tier, and not a tier with more rights.
- The trust model does not change: an origin comes from the layer, and a rule counts a fact by its origin.
- One failed call does not stop the view of a document or the validation.

**Non-Goals:**

- More input than one resource.
- A limit for the total time of the extension classifiers of one view. The total time of a call port, which the host change gives, bounds the calls of one extension in one rule layer of one rule plan.
- A proof that a guest keeps no state between two documents of one rule layer.

## Decisions

The worked example is the rule pack `rules/notes.yaml` of the specification and the document `releases/1.4.md`, with the type `Release Note` and the paragraph `PAY-1042 No crash on start.` in the section `Fixes`.

#### One document through an extension classifier

```mermaid
flowchart LR
    V[View so far: outline and facts of earlier classifiers] --> B[Builder of the Rego classifier input]
    B --> R["Request: classifier name + view"]
    R --> P[Call port of the rule layer: classify_v1]
    P -->|reply bytes| C[Strict reader and nesting check of the contract]
    P -->|call error| X[classifier-problem fact]
    P -->|stop cause| S[No fact; the plan reports extension-stopped]
    C -->|at most 128 levels| D[Reader of the Rego classifier output]
    C -->|refused| X
    D -->|valid| F[Facts with the origin of the layer]
    D -->|not valid| X
    F --> N[Next classifier]
    X --> N
    S --> N
```

The [One document through an extension classifier](#one-document-through-an-extension-classifier) diagram has two boxes that exist today: the builder and the reader of the Rego classifier output. The new code is the key, the request wrapper, the call, the use of the nesting check of the contract and the map of a call error to a problem.

### KEY-1. The key `extension` has the name of a declared extension

`ClassifierBody` gets the alternative `Extension(ExtensionClassifierBody)`, with an `ExtensionName`. The key goes with `name` and `in` only, as `rego` does.

A rule pack names the extension, and the configuration says which module the name is. Thus a pack of a bundle can use an extension that the policy root declared, and it cannot bring a module. The facts of that classifier still have the origin of the bundle, so the pack gets no more trust.

Alternative: a mapping with the name and parameters. No example needs parameters yet, and the request has the name of the rule, so one module can serve many rules.

### REQ-1. The request is the name of the rule and the input of a Rego classifier

```json
{ "classifier": "release-note-fixes", "view": { "resource": { "facts": { "type": ["Release Note"] } }, "parts": [], "lines": [], "ranges": [] } }
```

The value of `view` comes from `build_rego_classifier_input` with the same arguments that a Rego classifier at that place gets. The equality with the input of a Rego classifier is thus a property of the code, and a law tests it: for each generated document and rule plan, a Rego classifier and an extension classifier at the same place get equal documents.

The value of `view` is a Rego value, and `Value::to_json_string` writes it. That function puts U+FFFD in the place of a surrogate that is not in a pair (`write_char_at`, `pkgs/rego/value/value.mbt:548`). The name of the rule goes through the writer of a request text of the contract change, which has the same rule. The library must not write the request with `Json::stringify` and `@utf8.encode`: that pair stops the program for such a text on the native and wasm-gc targets. For a text with such a surrogate the bytes of `view` thus differ from the Rego input in that one place, and the law compares the two after the same replacement. The adversarial review found that the first form of this design named no writer and had no rule for such a text.

The name of the rule is outside `view`, so `view` stays equal to the Rego input. The name lets one module serve many classifier rules. A module with a JavaScript engine has megabytes, and one module for each rule would cost a load for each.

A request has what the trust model lets its layer read: no fact of a lower layer that the layer does not trust, and no origin. A fact that the program gives is in the request, because the policy root trusts it. One such fact has an identifier: `member-of` of a document of a live OpenSpec change, whose value has a number that the program makes from the folder of the workspace. The request for such a document is thus different in a different folder, and a module whose facts depend on the letters of that value gives different facts there. The specification has a scenario for this fact, and the guide states it. Alternative: no `member-of` in the view of a request. That breaks the equality with the input of a Rego classifier, which is a requirement. The request alone does not keep the layers apart, because one module can serve a pack of a bundle and a pack of the policy root, and a guest can keep what it read. The first form of this design said that an extension of the policy root does not see a fact of a bundle, and the adversarial review showed that one instance for the two layers breaks that. The host change now gives one call port for each rule layer of a rule plan, and the classifier calls through the port of its layer. A guest of the policy root thus starts with a memory that no request of a bundle touched.

### REP-1. The reply is an object with the fact objects of a Rego classifier

The reply is `{ "facts": [...] }`. An object, and not a bare list, has the same form as the outline reply, and the strict reader of the contract refuses each other key. Each fact object goes through `decode_rego_classifier_output`. An extension can thus give a fact about a part or about a range inside a text range of a part, and nothing else.

The reader runs the nesting check of the contract (ENC-5 of `add-extension-contract`, 128 levels) on the parsed reply before it gives a value to `decode_rego_classifier_output`. Without the check, a reply with a deeply nested `value` ends the program on two targets. A refused reply is a failure of the classifier (FAIL-1).

A reply is all of its facts or none. Half of the facts of a classifier would give a rule a count that no person can explain.

### ORG-1. The origin comes from the rule layer

The existing code gives the facts of each classifier of a rule pack the origin of the layer that uses the pack. The extension classifier is a classifier of a rule pack, so no new rule is necessary. The specification states it again, because a reader can think that the declaration in the configuration gives the facts the origin of the policy root.

### FAIL-1. A failed call is the fact `classifier-problem`

A call error and a refused reply each give one fact `classifier-problem` about the full resource, with the value `<rule> in <pack>: extension <name>: <cause>`. Each rule about that fact then holds with no new code: no classifier gets the fact in its input, validation reports a finding for it, a bundle cannot turn the finding off, and a scorecard counts the finding as an error with no points.

Cost: the finding has the rule name `rego-classifier-failed` for a classifier that is not in Rego. The message names the extension. A new rule name for the same fact would need a second copy of the rules of the trust, the severity and the scoring. A rename of the rule to a name without `rego` breaks each configuration that sets its severity. That is a decision for the owner and not a part of this change.

The cause is text that a guest decides: the message of its error, and the key or the part of a reply that the reader refuses. `kb validate` writes the message of a finding as it is, so a line end in the cause would start a line that looks like a second finding, and U+001B would give a command to a terminal. The cause goes through `GuestMessage`, and `GuestMessage` now writes U+FFFD in the place of each control character (U+0000 to U+001F and U+007F to U+009F). The adversarial review of the code found this. The rule is in the type and not in the output of the command, so the server and each later caller have it also. Cost: a message of the engine with more than one line is one line with U+FFFD between its parts.

An extension that is unavailable is a different case. The state is the same for each document, so the rule plan reports it one time as `extension-unavailable`, and the classifier gives nothing. A fact `classifier-problem` on each of 500 documents would give 500 findings with one cause.

A stopped call port is the same case. After the host stops a port, each later call ends with the stop cause. The classifier gives nothing for such a call, and the rule plan reports the one finding `extension-stopped` of the host change, which names the extension, the rule layer and the reason.

Validation must see the fact `classifier-problem` of a document that no rule reads. `RulePlan::has_rego_or_profile_classifier_for` gets the extension classifiers, and the new capability has the requirement "View of each document of an extension classifier". The requirement "Rego classifier failure finding" of `okf/rego-rules` keeps its text: it reports the finding for each view with the fact. Without this, a plan whose only classifier is an extension classifier reports no finding for a failed call. The adversarial review found this.

### LIM-1. The limits of a reply and of a plan

The reply has the output limit of a Rego classifier, which grows with the number of lines of the document, and the limit of 4194304 bytes of the contract. The call has the limits of the declaration of the extension.

A rule plan admits at most 32 extension classifiers. The count is separate from the 128 Rego classifiers: a call of an extension can cost thousands of times the steps of a Rego classifier.

The total time of a call port, with the default of 120000 ms, bounds the calls of one extension in one rule layer of one rule plan. A team with more calls sets `total_ms` in the declaration of the extension, up to 3600000.

Task 1.2 measured the calls in the engine, and the result corrects an earlier form of this design. That form gave 17 ms for a call of a guest with a JavaScript engine and about 7000 calls for the default. The 17 ms are the time of a small request. The request of a classifier has the text of the document, so the time grows with the document: a guest of the Extism JavaScript kit needs about 0.1 s for a document of 10 KiB, 0.8 s for 100 KiB and 9 s for 1 MiB. A validation of 500 documents of 10 KiB with 8 classifiers of one extension is 4000 calls. The host stopped that port after 997 calls and 120 seconds, and the plan reported `extension-stopped`. The default thus lets about 1000 calls of that size through one port on the machine of the measurement, which runs the program under emulation. The guide has these numbers, and issue #106 has the record with the machine. A larger default is a question for the owner.

The worst case of a plan is the number of its call ports times the total time of each. With 32 classifiers that each name a different extension, the default bound is 64 minutes for one rule plan. The limit of 32 keeps this bound finite, and it is not a promise of a fast validation.

The total steps for one view, which the Rego classifiers have, do not count a call of an extension. A total for the instructions of all extension calls of one view needs a counter that the call port does not give.

### ORD-1. The calls follow the bundles and the paths of the documents

Before the first rule of a validation runs, the library makes the view of each document that is in the scope of the rule plan and in a bundle for which the plan has an extension classifier, in the order of the bundles and then of the paths of the documents. The classifiers of one document run in the order of the plan. The view of a document stays in the store of the validation, so each later rule reads it, and no document gets a second call of one classifier.

Without this pass the order of the calls depends on which rule asks first for which view. Two programs with different rules before an extension classifier would then give a guest with state different orders. With the pass, the order depends only on the knowledge, the plan and its scope. The command gives each of its rule plans the scope of one bundle, and the server makes its rule plans with the same scopes (PLAN-1 of the host change), so the two programs make equal calls in an equal order.

Cost: validation makes the view of each such document, also when no rule reads it. The rule `rego-classifier-failed` already does this for a bundle with a Rego classifier.

Cost of the scope of one bundle: when a rule source of a group of bundles names an extension, the command makes one rule plan for each bundle of the group (`PlanDraft::for_each_call_port`, `apps/cli/command/validate.mbt:995`) and not one for the group. Each plan validates the full knowledge, because a check such as `links` or `unique` reads the documents of each bundle. A group that names no extension keeps its one plan. Measured after the code review, with 1000 release notes of 150 bytes, the built-in rules, the rule pack of the example and a call port that replies at once (release build for native, on a machine that runs the program under emulation):

| Bundles | One plan for the group | One plan for each bundle |
| --- | --- | --- |
| 1 | 0.4 s | 0.4 s |
| 10 | 0.5 s | 2.4 s |
| 40 | 0.4 s | 9.0 s |

The time grows with the number of bundles, and the two forms give equal findings.

The scope rests on one assumption, which is a guess until a test proves it: no rule gives a finding for a document of the scope from a fact that an extension classifier gives about a part of a document outside the scope. A check across bundles, such as `links` or `unique`, reads the fields of a document and not the facts of its parts. Task 3.5 has the law for it: with a guest that is a function of its request, the findings for the documents of a scope are equal with the scope and without it. If the law fails, the scope of a classifier must grow to each document that a rule of the plan reads.

The specification has a requirement for the order, because the instance rule of the host change depends on it.

### FIX-1. Fixtures and the guest of the example

`kits/contract/v1/classify/` gets one file for each case of the reply: valid facts, an empty list, a part that is absent, a range outside its part, an unknown key, a null value, a key that an object has two times and a value that is nested more than 128 levels. The last file has the reply in `reply_base64`, as the contract change allows, and the kits do not read it. The guest `tests/extension-guests/team_facts` exports `classify_v1` and gives the facts of the example for a paragraph that starts with a ticket number.

### REL-1. The Release workflow runs a real module with each released program for Linux and macOS

The job `smoke` of the Release workflow ran only `mission-control version` with the program of each archive. The programs for Linux and macOS are built with zig on Linux, and the tests of the extension host build the engine with the C compiler of each system. So no check ran the engine of a released program, and the first run was on the machine of a user.

The job `build` writes the project of the check with `moonx scripts/extension-guests.mbtx --smoke-project <folder>`: the module of the guest `team_facts`, the rule pack of the example, one release note with a ticket and one without. The job `smoke` runs `mission-control kb validate` in that project with the program of each archive for Linux and macOS. It needs the finding `note-needs-fix` for the note without a ticket, no finding for the other note, and none of the findings `rego-classifier-failed`, `extension-unavailable` and `extension-stopped`. A Release dry run of a pull request runs the same step.

The archives for Windows get no such run: `kb validate` does not support Windows. Their program comes from `moon build --target native --release` on Windows, and the launch scenarios of the smoke tests on Windows build the command in the same way and give the real module `team_notes` to its server. The publication needs these smoke tests.

Cost: the job `build` builds one guest, and each of five runners runs one more command. Alternative: the launch scenarios with the program of the archive on each system, which needs the toolchain on each runner of `smoke` and about ten more minutes for each.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A guest keeps state, and the view of one document depends on a different document of the same rule layer. | ORD-1 fixes the order, and the call port of a rule layer keeps the layers apart. The kits state the rule for an author and test each example in two orders. |
| The view of a document in `read_resource_view` differs from its view in a validation, for a guest that keeps state. | Stated. The server makes a new rule plan, and thus new call ports, for the view request, so the call for that document is the first call of its port, and two requests for one view give equal facts. The guide states that an export is a function of its request. |
| A guest that keeps state breaks the promise of equal views of `resource/classification` and of `app/resource-views`. | The requirement "Same input, same request" gives the promise of an extension classifier: equal requests for equal inputs, and equal facts for equal replies. The two older promises now name the condition that each classifier gives equal facts for equal inputs. The model is the one of the structure providers of wave A. |
| A request for a document of a live OpenSpec change has the identifier of the change, which is different in a different folder. | REQ-1: stated in the specification and in the guide. A Rego classifier gets the same value. |
| The finding name `rego-classifier-failed` confuses a user. | FAIL-1: the message names the extension. The guide has the name. The rename is an open question. |
| Extension classifiers make a validation slow. | LIM-1: 32 in a plan, the limits of each call and the total time of each call port. The key `in` keeps a classifier away from the documents that it does not need. |
| A module without the export `classify_v1` gives one finding for each document. | Stated. A missing export does not stop a call port, because it is not a limit or a failure of the engine. A check of the exports at the load is a possible later change of the host. |
| The request copies the text of the document for each classifier, in `lines`. | Stated. A later contract version can give the text one time. Task 1.2 measured a document of 1 MiB: the request has 2.9 MB, and a call of a guest with a JavaScript engine takes 9 seconds and 0.62 billion instructions. |
| A pack of a bundle uses an extension of the policy root and costs time. | The classifier applies only to the documents of that bundle, and it counts in the 32. |
| A project with many bundles validates more slowly in the command when a rule source names an extension: 9.0 seconds in place of 0.4 for 40 bundles and 1000 small documents (ORD-1). | Stated. Only a group of bundles whose rule sources name an extension pays this. A later change can let a rule plan give findings only for the documents of its scope and read the other documents only for its checks across bundles. |

## Open Questions

- Does the owner want the rule `rego-classifier-failed` to get a name without `rego`, with the old name as an alias? This change works with each answer.
- Does the owner want a larger default of `total_ms`? Task 1.2 measured about 1000 calls for documents of 10 KiB with the default of 120000 ms on a slow machine. A larger default lets a larger project through without a setting, and it raises the worst case of a plan in LIM-1 by the same factor. The default is a requirement of the host change of wave A, so this change keeps it.
