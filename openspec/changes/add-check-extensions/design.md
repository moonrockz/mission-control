# Design

## Context

See [proposal.md](proposal.md) for the motivation. Wave A gives the call port, the set of extensions, the host and the record of the extensions that a rule plan uses. The change `add-classifier-extensions` gives the view document of a request.

Observed facts that shape the design:

- The check of a pack rule is the enum `Check`, with `Require`, `OneOf`, `Links`, `Unique`, `Section`, `Parts` and `Rego` (`pkgs/okf/packs/pack.mbt:268`). The parser takes one of the keys `require`, `one-of`, `links`, `unique`, `section`, `parts` and `rego` (`pack.mbt:701`), and it refuses a part selector with each check except `parts` (`pack.mbt:849`).
- A finding is `Finding`, with a severity, a rule, a subject, an optional line, an optional part, a message and an optional hint (`pkgs/okf/validation.mbt:71`). Its constructor has optional parameters.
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
    end
```

The [One document through an extension check](#one-document-through-an-extension-check) diagram shows the two ends of a call. No end gives a part of a reply.

### KEY-1. The check `extension` has the name of a declared extension

`Check` gets the alternative `Extension(ExtensionName)`, and `check_keys` gets `extension`. The existing rule for exactly one check gives the error for `extension` together with a different check.

The check can read a part, so the guard for a part selector accepts it together with `parts`.

### CALL-1. One call for each selected document

The library calls the extension one time for a document, with each selected part as a target. A call for each part would copy the view of the document for each part: a specification with 40 requirements would cost 40 calls and 40 copies.

A document that the selector does not match, and a document with no selected part, cost no call. The selector thus bounds the work, and the author of a rule pack controls it.

The calls have the order of the rules of the plan and, for one rule, the order in which validation reads the documents. The specification has a requirement for a fixed order, for the reason of ORD-1 of the classifier change.

### REQ-1. The request has the rule, the view and the targets

```json
{ "rule": "release-note-fix-has-ticket", "view": { "resource": { "facts": {} }, "parts": [], "lines": [], "ranges": [] }, "targets": ["0.0", "0.1"] }
```

The value of `view` comes from the builder of the classifier change, with the set of facts that the rule counts in place of the facts that a classifier layer trusts. The selector, the check `parts` and the extension check of one rule thus read the same facts. A rule of the policy root without the permit does not give its extension a fact of a bundle.

The request does not have the weight. A check that knows the weight can only copy it, and the weight of a bundle layer is different for each bundle.

The request does not have the path. A check that reads the path can give a different result for the same text in a different place, and the document of a finding is always the document of the call.

Alternative: the knowledge projection of a Rego check. It has each document of the knowledge, so a request would grow with the knowledge, and an extension would read each document of each bundle.

### REP-1. A finding object has a message and can have a part, a line, a hint and points

The library adds what the rule owns: the name, the effective severity, and the subject. A reply cannot name a different document, so an extension cannot put a finding on a document that its rule did not select.

For a rule with a part selector, each finding names a target. This is the rule of "Part selectors of a rule": each finding of such a rule has the key of a part. The scoring then attributes the finding to that part with no search by line.

The strict reader refuses a reply as a whole. A reply with one wrong finding is a failure of the check (FAIL-1), and not some findings.

### PTS-1. The points of a finding are the lower of its points and the weight

`Finding` gets the optional field `points`, a points value. The scoring takes `min(weight, points)` for a finding with points and the weight for a finding without points. A rule with the weight zero is not a scoring rule, and its findings have zero points, as today.

The weight is thus the most that one finding of a rule can cost, in each layer. The policy root, or a bundle layer for its bundle, lowers the cost of each finding of an extension by a lower weight.

I planned at first that points above the weight make a reply that is not valid. I changed this. An extension does not know the weight, a bundle layer can set a different weight for one bundle, and a change of a weight in the configuration would then break a check that did not change.

Alternative: a share of the weight from 0 to 1 in place of points. It needs a rounding rule for the product, and "2 points" is what the owner asked for and what a scorecard shows.

The rubric and its digest do not change. The rubric shows the weight. A new module of an extension can change a score with no change of the digest, as a new Rego module does today.

### FAIL-1. A failed call is an error finding on the rule pack

The finding has the name of the rule, the severity error and the rule pack as its subject, and its message names the document, the extension and the cause. This is the form of a failed Rego check. In a scorecard it is a rule problem, so a failed scoring rule does not look like a document with a full score.

An extension that is unavailable is reported one time for the plan, as `extension-unavailable`, and the rule reports nothing.

### LIM-1. The limits of a reply and of a plan

A reply has at most 4194304 bytes and 10000 finding objects, and a message and a hint have at most 2000 characters. A rule plan admits at most 64 rules with an extension check. The numbers are estimates. The cost of a rule is one call for each selected document, and the selector and the limits of the declaration bound each call.

### FIX-1. Fixtures and the guest of the example

`kits/contract/v1/check/` gets one file for each case of the reply. The guest `tests/extension-guests/team_checks` exports `check_v1` and gives the findings of the example: it reads a ticket number from the first word of a target, gives 8 points for a target without a ticket, and 2 points for a ticket in its list of open tickets.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| An extension gives points that make a score that the team did not intend. | PTS-1: the weight is the most that a finding costs, and a scorecard shows the points of each finding. |
| A reader of the rubric thinks that each finding of a rule costs its weight. | Stated in the guide. A mark in the rubric is a follow-up. |
| A new module changes the scores with no change of the rubric digest. | As for a Rego module today. The key `sha256` of the declaration pins a module, and the configuration file is in the history of the repository. |
| A check gives findings in a different order in a different run. | The library sorts the findings as it does for each rule. The specification does not let the order of a reply reach a report. |
| A guest keeps state, and the findings of one document depend on a different document. | CALL-1 fixes the order. The kits state the rule and test each example in two orders. |
| A failed check gives one error finding for each document. | As for a Rego check. After four failed calls the call port answers with no call (host change), and a scorecard has one rule problem. |

## Open Questions

- Does the owner want a mark in the rubric and in the Rules view for a rule whose findings can cost less than its weight? It needs a field in two wire types and a change of the web UI.
