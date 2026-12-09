# Design

## Context

See [proposal.md](proposal.md) for the motivation. Wave A of the campaign gives the call port, the set of extensions, the host, the declaration of an extension and the record of the extensions that a rule plan uses.

Observed facts that shape the design:

- The body of a classifier rule of a rule pack is `ClassifierBody`, with the alternatives `Pattern` and `Rego` (`pkgs/okf/packs/classify.mbt:388`). The parser accepts the keys `name`, `in`, `match`, `where`, `ignore-case`, `assert` and `rego` (`classify.mbt:499`).
- A classifier is the trait `Classifier` (`pkgs/resource/view/view.mbt:485`). Its method `classify` is synchronous and gives a list of facts.
- `build_rego_classifier_input` (`pkgs/okf/packs/rego_classifier.mbt:711`) makes the input of a Rego classifier: `resource.facts`, `parts`, `lines` and `ranges`, with only the facts that the rule layer trusts, and with no origin, no path and no fact `classifier-problem`.
- `decode_rego_classifier_output` reads a list of fact objects and gives all of the facts or none.
- A failed Rego classifier gives the fact `classifier-problem` about the full resource. Validation reports one `rego-classifier-failed` finding for each origin of such a fact (`okf/rego-rules`, "Rego classifier failure finding").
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
- A limit for the total time of the extension classifiers of one view.
- A proof that a guest keeps no state between two documents.

## Decisions

The worked example is the rule pack `rules/notes.yaml` of the specification and the document `releases/1.4.md`, with the type `Release Note` and the paragraph `PAY-1042 No crash on start.` in the section `Fixes`.

#### One document through an extension classifier

```mermaid
flowchart LR
    V[View so far: outline and facts of earlier classifiers] --> B[Builder of the Rego classifier input]
    B --> R["Request: classifier name + view"]
    R --> P[Call port: classify_v1]
    P -->|reply bytes| D[Reader of the Rego classifier output]
    P -->|call error| X[classifier-problem fact]
    D -->|valid| F[Facts with the origin of the layer]
    D -->|not valid| X
    F --> N[Next classifier]
    X --> N
```

The [One document through an extension classifier](#one-document-through-an-extension-classifier) diagram has two boxes that exist today: the builder and the reader. The new code is the key, the request wrapper, the call and the map of a call error to a problem.

### KEY-1. The key `extension` has the name of a declared extension

`ClassifierBody` gets the alternative `Extension(ExtensionClassifierBody)`, with an `ExtensionName`. The key goes with `name` and `in` only, as `rego` does.

A rule pack names the extension, and the configuration says which module the name is. Thus a pack of a bundle can use an extension that the policy root declared, and it cannot bring a module. The facts of that classifier still have the origin of the bundle, so the pack gets no more trust.

Alternative: a mapping with the name and parameters. No example needs parameters yet, and the request has the name of the rule, so one module can serve many rules.

### REQ-1. The request is the name of the rule and the input of a Rego classifier

```json
{ "classifier": "release-note-fixes", "view": { "resource": { "facts": { "type": ["Release Note"] } }, "parts": [], "lines": [], "ranges": [] } }
```

The value of `view` comes from `build_rego_classifier_input` with the same arguments that a Rego classifier at that place gets. The equality with the input of a Rego classifier is thus a property of the code, and a law tests it: for each generated document and rule plan, a Rego classifier and an extension classifier at the same place get equal documents.

The name of the rule is outside `view`, so `view` stays equal to the Rego input. The name lets one module serve many classifier rules. A module with a JavaScript engine has megabytes, and one module for each rule would cost a load for each.

The request has what the trust model lets this layer read. An extension of the policy root does not see a fact of a bundle, and no extension sees an origin.

### REP-1. The reply is an object with the fact objects of a Rego classifier

The reply is `{ "facts": [...] }`. An object, and not a bare list, has the same form as the outline reply, and the strict reader of the contract refuses each other key. Each fact object goes through `decode_rego_classifier_output`. An extension can thus give a fact about a part or about a range inside a text range of a part, and nothing else.

A reply is all of its facts or none. Half of the facts of a classifier would give a rule a count that no person can explain.

### ORG-1. The origin comes from the rule layer

The existing code gives the facts of each classifier of a rule pack the origin of the layer that uses the pack. The extension classifier is a classifier of a rule pack, so no new rule is necessary. The specification states it again, because a reader can think that the declaration in the configuration gives the facts the origin of the policy root.

### FAIL-1. A failed call is the fact `classifier-problem`

A call error and a refused reply each give one fact `classifier-problem` about the full resource, with the value `<rule> in <pack>: extension <name>: <cause>`. Each rule about that fact then holds with no new code: no classifier gets the fact in its input, validation reports a finding for it, a bundle cannot turn the finding off, and a scorecard counts the finding as an error with no points.

Cost: the finding has the rule name `rego-classifier-failed` for a classifier that is not in Rego. The message names the extension. A new rule name for the same fact would need a second copy of the rules of the trust, the severity and the scoring. A rename of the rule to a name without `rego` breaks each configuration that sets its severity. That is a decision for the owner and not a part of this change.

An extension that is unavailable is a different case. The state is the same for each document, so the rule plan reports it one time as `extension-unavailable`, and the classifier gives nothing. A fact `classifier-problem` on each of 500 documents would give 500 findings with one cause.

### LIM-1. The limits of a reply and of a plan

The reply has the output limit of a Rego classifier, which grows with the number of lines of the document, and the limit of 4194304 bytes of the contract. The call has the limits of the declaration of the extension.

A rule plan admits at most 32 extension classifiers. The count is separate from the 128 Rego classifiers: a call of an extension can cost thousands of times the steps of a Rego classifier. With 32 classifiers, 500 documents and 17 ms for a call, a validation takes about four and a half minutes in the worst case that the measurement gives. The number is an estimate that task 1.2 tests with the guest of the example.

The total steps for one view, which the Rego classifiers have, do not count a call of an extension. A total for the instructions of all extension calls of one view needs a counter that the call port does not give. The limit of each call and the limit of 32 bound the work.

### ORD-1. The calls have a fixed order

The library calls the classifiers of a document in the order of the plan, and the documents in the order in which validation reads them, which is the same for equal knowledge. A guest that keeps state thus gives equal results in two equal runs. The specification has a requirement for it, because the instance rule of the host change depends on it.

### FIX-1. Fixtures and the guest of the example

`kits/contract/v1/classify/` gets one file for each case of the reply: valid facts, an empty list, a part that is absent, a range outside its part, an unknown key and a null value. The guest `tests/extension-guests/team_facts` exports `classify_v1` and gives the facts of the example for a paragraph that starts with a ticket number.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A guest keeps state, and the view of one document depends on a different document. | ORD-1 and the instance rule of the host change. The kits state the rule for an author and test each example in two orders. |
| The finding name `rego-classifier-failed` confuses a user. | FAIL-1: the message names the extension. The guide has the name. The rename is an open question. |
| Extension classifiers make a validation slow. | LIM-1: 32 in a plan, and the limits of each call. The key `in` keeps a classifier away from the documents that it does not need. |
| The request copies the text of the document for each classifier, in `lines`. | Stated. A later contract version can give the text one time. Task 1.2 measures a document of 1 MiB. |
| A pack of a bundle uses an extension of the policy root and costs time. | The classifier applies only to the documents of that bundle, and it counts in the 32. |

## Open Questions

- Does the owner want the rule `rego-classifier-failed` to get a name without `rego`, with the old name as an alias? This change works with each answer.
