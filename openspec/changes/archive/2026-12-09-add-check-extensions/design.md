# Design

## Context

See [proposal.md](proposal.md) for the motivation. Wave A gives the call port, the set of extensions, the host and the record of the extensions that a rule plan uses. It also gives one call port for each rule layer of each rule plan, the scope of a rule plan, the stop of a call port and the finding `extension-stopped`. The change `add-classifier-extensions` gives the view document of a request.

Observed facts that shape the design:

- The check of a pack rule is the enum `Check`, with `Require`, `OneOf`, `Links`, `Unique`, `Section`, `Parts` and `Rego` (`pkgs/okf/packs/pack.mbt:268`). The parser takes one of the keys `require`, `one-of`, `links`, `unique`, `section`, `parts` and `rego` (`pack.mbt:701`), and it refuses a part selector with each check except `parts` (`pack.mbt:849`).
- A rule reports an `Issue`, with a subject, an optional line, an optional part, a message, an optional hint and an optional severity (`pkgs/okf/validation.mbt:100`). Validation makes a `Finding` from it, with the rule and the severity (`validation.mbt:71`). The two constructors have optional parameters. No one of the two types has points.
- A report sorts its findings by severity, subject, line, part, rule and message (`compare_findings`, `validation.mbt:413`), with `Array::sort_by`, which does not keep the order of two equal elements. Two findings that differ only in the hint thus have an order that depends on the order of the input.
- `mission-control kb validate` makes one rule plan for each bundle, validates the full knowledge with each plan and keeps, from each report, the findings of that bundle and each finding whose subject is not a document of a bundle (`apps/cli/command/validate.mbt:1173`, `Report::restrict`, `validation.mbt:481`). A rule of the policy root is in each of these plans.
- The requirement "Part selectors of a rule" of `okf/rule-packs` states that a finding on a part has the line where the part starts.
- The scoring gives each finding of a scoring rule the weight of the rule as its points (`pkgs/okf/scoring/scoring.mbt:745`). A scored finding has a points value on the wire already.
- A points value is a decimal text with at most six decimal places and a value of 100 or less (`okf/scoring`, "Points values").
- The policy root sets a weight, and a bundle layer can set a different weight for its bundle (`cli/configuration`, "Bundle rules").
- A rule counts only the facts that its layer trusts, or the facts of lower layers with the permit (`okf/rule-packs`, "Trusted facts of a rule").
- A failed Rego check gives an error finding on its rule pack under the name of the rule. In a scorecard, the findings of a scoring rule on one rule pack are one rule problem (`okf/scoring`, "Rule problems in a scorecard").
- An embedded Rego check gets the full knowledge as its input: each document, bundle and link.
- The rubric digest has the names and the weights of the scoring rules. It does not change when the selector or the Rego module of a rule changes (`okf/scoring`, "Rubric digest").

## Goals / Non-Goals

**Goals:**

- A check in a different language that can read the parts and the facts of one document.
- A finding that costs less than the weight of its rule, with no way for an extension to cost more than the policy root allows.
- The policy keeps what is policy: the name, the severity, the weight and the selection are in the rule pack and the layers, and not in the reply of an extension.
- One failed call does not stop the validation, and it does not look like a clean document.

**Non-Goals:**

- A check across documents. A Rego check does that today.
- A change of the formula of a score.

## Decisions

The worked example is the rule `release-note-fix-has-ticket` of the specification and the release note `releases/1.5.md`, which has two paragraphs with the fact `type: Fix`.

#### One document through an extension check

```mermaid
sequenceDiagram
    participant Rule as Rule of the plan
    participant Lib as Library
    participant Port as Call port
    participant Score as Scoring
    Rule->>Lib: document matches the selector, two parts selected
    Lib->>Port: check_v1 with rule, view, targets
    Port-->>Lib: reply or a call error
    alt valid reply
        Lib->>Rule: findings with the name and the severity of the rule
        Rule->>Score: findings, some with points
        Score->>Score: points = min(weight, points of the check)
    else call error or a reply that is not valid
        Lib->>Rule: one error finding on the rule pack
        Rule->>Score: rule problem, no points
    else stop cause
        Lib->>Rule: no finding for the document
        Note over Lib,Score: the plan reports one extension-stopped finding
    end
```

The [One document through an extension check](#one-document-through-an-extension-check) diagram shows the three ends of a call. No end gives a part of a reply. The call port is the port of the rule layer that has the rule pack of the rule.

### KEY-1. The check `extension` has the name of a declared extension

`Check` gets the alternative `Extension(ExtensionName)`, and `check_keys` gets `extension`. The existing rule for exactly one check gives the error for `extension` together with a different check.

The check can read a part, so the guard for a part selector accepts it together with `parts`.

### CALL-1. One call for each selected document

The library calls the extension one time for a document, with each selected part as a target. A call for each part would copy the view of the document for each part: a specification with 40 requirements would cost 40 calls and 40 copies.

A document that the selector does not match, and a document with no selected part, cost no call. The selector thus bounds the work, and the author of a rule pack controls it.

A rule plan with a scope calls only for the documents of its scope. The command validates the full knowledge one time for each bundle, and a rule of the policy root is in the plan of each bundle. Without the scope, a project of five bundles calls the extension five times for each document and keeps one of the five results. The adversarial review found this in the first form of this design. With the scope of the host change, a document costs one call for a rule in one run of the command, as in the server.

The calls have the order of the rules of the plan and, for one rule, the order of the bundles and the paths of the documents. The rule sorts its selected documents before it calls. The order thus does not depend on how a program read the knowledge, and the command and the server make equal calls in an equal order. The specification has a requirement for the order, for the reason of ORD-1 of the classifier change.

### REQ-1. The request has the rule, the view and the targets

```json
{ "rule": "release-note-fix-has-ticket", "view": { "resource": { "facts": {} }, "parts": [], "lines": [], "ranges": [] }, "targets": ["0.0", "0.1"] }
```

The value of `view` comes from the builder of the classifier change, with the set of facts that the rule counts in place of the facts that a classifier layer trusts. The selector, the check `parts` and the extension check of one rule thus read the same facts. A rule of the policy root without the permit does not give its extension a fact of a bundle, and the call port of the rule layer keeps a guest of the policy root from the memory of a call for a bundle.

The library writes `view` and `targets` with `Value::to_json_string`, as the classifier change does, and the name of the rule with the writer of a request text of the contract change. Each of the two puts U+FFFD in the place of a surrogate that is not in a pair.

The request does not have the weight. A check that knows the weight can only copy it, and the weight of a bundle layer is different for each bundle.

The request does not have the path. A check that reads the path can give a different result for the same text in a different place, and the document of a finding is always the document of the call.

Alternative: the knowledge projection of a Rego check. It has each document of the knowledge, so a request would grow with the knowledge, and an extension would read each document of each bundle.

### REP-1. A finding object has a message and can have a part, a line, a hint and points

The library adds what the rule owns: the name, the effective severity, and the subject. A reply cannot name a different document, so an extension cannot put a finding on a document that its rule did not select.

For a rule with a part selector, each finding names a target. This is the rule of "Part selectors of a rule": each finding of such a rule has the key of a part. The scoring then attributes the finding to that part with no search by line.

A finding object can have a line inside its part, for a part of many lines, such as a section. The requirement "Part selectors of a rule" states today that a finding on a part has the line where the part starts, so the first form of this design broke a requirement that it did not change. This change moves the sentences about the line into the new requirement "Line of a finding on a part", which allows a line of the part from an extension check. A line for a part with a selector in a named scheme is not valid, because such a part has no lines that the library can check.

A message and a hint cannot have a control character. The command prints a message in one line of its output, and a message with a line break or an escape character can draw a line that looks like a different finding or a different program. The limit of 2000 counts code points, as the message of a call error does in the contract change.

The reader runs the nesting check of the contract (ENC-5 of `add-extension-contract`) on the parsed reply before it reads a finding object.

The strict reader refuses a reply as a whole. A reply with one wrong finding is a failure of the check (FAIL-1), and not some findings.

### SORT-1. The order of a reply does not reach a report

`compare_findings` gets the hint and the points as its last two keys, after the message. Two findings are then in a fixed order unless they are equal in each field, and two equal findings have no order to see. A law gives a rule each order of a list of finding objects and checks that the reports are equal.

Two finding objects of one reply that give equal findings are one finding. `kb validate` merges the reports of its rule plans and keeps an equal finding one time, and the server does not merge reports. Without this rule the command showed such a finding one time, and a scorecard of the server took its points two times.

The requirement "Finding order" of `okf/validation` gets the part, the hint and the points. The part is in the code today and not in the requirement, so the new text also corrects the requirement.

### PTS-1. The points of a finding are the lower of its points and the weight

`Issue` and `Finding` each get the optional field `points`, a points value, and each constructor gets an optional parameter, so no caller of today changes. A rule reports an `Issue`, so the points must be in that type to reach the `Finding`. The first form of this design named only `Finding`, and the adversarial review found that the value had no path from the check to the finding. The scoring takes `min(weight, points)` for a finding with points and the weight for a finding without points. A rule with the weight zero is not a scoring rule, and its findings have zero points, as today.

One public function of `moonrockz/okf/scoring`, `finding_points`, makes this decision from the planned rule and the finding. The scorecard of a resource and the rule plan reply of the server call it, because a copy of the decision in the server gave a finding the weight in the rule plan and the points of its check in the scorecard.

The weight is thus the most that one finding of a rule can cost, in each layer. The policy root, or a bundle layer for its bundle, lowers the cost of each finding of an extension by a lower weight.

The first plan was that points above the weight make a reply that is not valid. This design changed it. An extension does not know the weight, a bundle layer can set a different weight for one bundle, and a change of a weight in the configuration would then break a check that did not change.

Alternative: a share of the weight from 0 to 1 in place of points. It needs a rounding rule for the product, and "2 points" is what the owner asked for and what a scorecard shows.

The rubric and its digest do not change. The rubric shows the weight. A new module of an extension can change a score with no change of the digest, as a new Rego module does today.

### FAIL-1. A failed call is an error finding on the rule pack

The finding has the name of the rule, the severity error and the rule pack as its subject, and its message names the document, the extension and the cause. This is the form of a failed Rego check. In a scorecard it is a rule problem, so a failed scoring rule does not look like a document with a full score.

An extension that is unavailable is reported one time for the plan, as `extension-unavailable`, and the rule reports nothing.

A call that ends with the stop cause gives no finding. The host stops a call port after four calls that end with a limit, with a refused capability or with a failure of the engine, or after the total time of the port. Each later call ends with the stop cause and no call of the guest. The rule plan reports the one finding `extension-stopped` of the host change. A rule that fails for 500 documents thus gives four findings on its rule pack and one `extension-stopped` finding, and not 500 findings. An error that the guest reports does not stop a port, so a guest that reports an error for each document gives one finding for each.

In the command, the finding of a failed call is on the rule pack, so each report of a bundle keeps it. With the scope of CALL-1, only the plan of the bundle of the document makes the call, so the finding is in the result one time.

### LIM-1. The limits of a reply and of a plan

A reply has at most 4194304 bytes and 10000 finding objects, and a message and a hint have at most 2000 code points. A rule plan admits at most 64 rules with an extension check. The numbers are estimates. The cost of a rule is one call for each selected document, and the selector, the limits of the declaration and the total time of the call port bound the calls.

### FIX-1. Fixtures and the guest of the example

`kits/contract/v1/check/` gets one file for each case of the reply, which include a message with a line break, a line for a part in a named scheme, a key that an object has two times and a reply that is nested more than 128 levels. A file for a case that a JSON value cannot hold has the reply in `reply_base64`, and the kits do not read it. The guest `tests/extension-guests/team_checks` exports `check_v1` and gives the findings of the example: it reads a ticket from the first word of a target, gives a finding without points for a target without a ticket, which costs the weight of the rule, and gives a finding with 2 points for a ticket in its list of open tickets.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An extension gives points that make a score that the team did not intend. | PTS-1: the weight is the most that a finding costs, and a scorecard shows the points of each finding. |
| A reader of the rubric thinks that each finding of a rule costs its weight. | Stated in the guide. A mark in the rubric is a follow-up. |
| A new module changes the scores with no change of the rubric digest. | As for a Rego module today. The key `sha256` of the declaration pins a module, and the configuration file is in the history of the repository. |
| A check gives findings in a different order in a different run. | SORT-1: the sort has the hint and the points as its last keys, and a law checks each order of a reply. |
| A guest keeps state, and the findings of one document depend on a different document of the same rule layer. | CALL-1 fixes the order, and the call port of a rule layer keeps the layers apart. The kits state the rule and test each example in two orders. |
| A failed check gives one error finding for each document. | FAIL-1: after four calls that end with a limit, the host stops the call port, the rule gives no more findings and the plan reports one `extension-stopped` finding. A scorecard has one rule problem. An error that the guest reports for each document still gives one finding for each. |
| A message of an extension draws a false line in the output of the command. | REP-1: a message and a hint with a control character are not valid. |
| The new optional field of `Issue` and `Finding` breaks a caller outside this repository that makes the struct with a literal. | The two types have constructors, and their fields are read-only outside their package. Task 3.1 checks each target of the workspace. |

## Open Questions

- Does the owner want a mark in the rubric and in the Rules view for a rule whose findings can cost less than its weight? It needs a field in two wire types and a change of the web UI.
