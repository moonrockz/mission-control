# Proposal

## Why

A classifier gives facts about the parts of a document, and the rules select and count by these facts. A team has three ways to write one today: a part pattern in a rule pack, a Rego rule, or MoonBit code in a profile of the product. A pattern sees one part. Rego sees the parts in their order, and it cannot call a library of the team, such as a parser of ticket numbers or a model of the team's domain in Scala.

Example: the team of the repository `notes` wants each paragraph that names a ticket, such as `PAY-1042`, to have the facts `type: Fix` and `ticket: PAY-1042`. The rule for a valid ticket number is in a Scala library that the team's other tools use. With this change the team builds that library into the extension `team-facts` and names it in its rule pack:

```yaml
classify:
  - name: release-note-fixes
    in: { type: Release Note }
    extension: team-facts
```

This change is in landing wave B of the campaign of issue #106. It needs the contract and the host of wave A.

## What Changes

- A classifier rule of a YAML rule pack can have the key `extension` with the name of an extension. It is the fourth tier of classifiers, after patterns, Rego and code.
- The request of the export `classify_v1` has the name of the classifier rule and the same document that a Rego classifier at the same place gets as its input: the trusted facts, the parts, the lines and the ranges of one resource.
- The reply has a list of fact objects with the form of the output of a Rego classifier. The library reads it with the same rules: all of the facts or none.
- A fact of an extension classifier has the origin of the rule layer that has its rule pack. The reply cannot give an origin.
- A failed call gives the fact `classifier-problem` and thus the finding `rego-classifier-failed`, as a failed Rego classifier does. Each other classifier still runs. Validation makes the view of each document that an extension classifier applies to, so it reports the failure also when no rule reads a fact.
- A classifier rule that names an extension is a use of that extension in its rule plan. An extension that is unavailable gives the one finding `extension-unavailable` of the host change, and the classifier gives no fact. A call port that the host stopped gives the one finding `extension-stopped`, and the classifier gives no fact for the documents after the stop.
- A classifier calls through the call port of its rule layer, so a guest of the policy root has no memory of a request of a bundle.
- The calls of a validation follow the bundles and the paths of the documents, and a rule plan with a scope calls only for the documents of its scope. The command and the server thus make equal calls.
- A rule plan admits at most 32 extension classifiers.
- The conformance fixtures get the folder `kits/contract/v1/classify/`.
- The Release workflow runs a real module with the released program of each archive for Linux and macOS before it publishes. The owner asked for a check at the release for each point that is not certain, and no released program ran an extension before.

Out of scope:

- An extension classifier in a standalone `.rego` policy or in a profile of the product.
- A classifier that reads a different document, the links of the knowledge or the time. The request has one resource, as the input of a Rego classifier has.
- A new instance for each call, and thus a proof by the host that an extension classifier does not keep state between the documents of one rule layer. The design states the limit.
- A new name for the finding `rego-classifier-failed`.
- Parameters from a rule pack to an extension.

## Capabilities

### New Capabilities

- `okf/extension-classifiers`: a classifier rule of a rule pack that asks an extension for its facts: the key, the request, the reply, the origin of its facts, its limits and its failure.

### Modified Capabilities

- `okf/classifiers`: the requirement "Classifier rules in packs" accepts a classifier rule with the name of an extension.
- `resource/classification`: the requirement "Classifier order" promises equal views for classifiers that each give equal facts for equal inputs.
- `app/resource-views`: the scenario "Same text and same context" of "Pure view function of the server" names that condition, and "Call port of a view request" gets a scenario for a classifier guest that counts its calls.
- `tooling/ci`: the new requirement "Extension run before a release".
- `resource/extensions`: the requirement "Message of a call error" also writes U+FFFD in the place of a control character, because the message of a guest is now the message of a finding.

The requirement "Rego classifier failure finding" of `okf/rego-rules` does not change. The new capability has the requirement that validation makes the view of each document of an extension classifier, and that finding then follows from the fact `classifier-problem` as it does today.

## Tracking

- Campaign: GitHub issue #106, "Campaign: extensions in other languages (Scala, TypeScript, Python)". This change is in landing wave B.
- The campaign has no Beads issue. Issue #106 is the record of the wave plan and of each decision.

## Impact

- Published module `moonrockz/okf`: `pkgs/okf/packs` parses the key, makes the request and reads the reply. It uses the existing builder of the input of a Rego classifier and the existing reader of its output.
- Published modules `moonrockz/mission-control-cli` and `moonrockz/mission-control-server`: they collect the extension names of the admitted rule packs before the merge. No new option and no new wire type.
- No change to `moonrockz/resource` and to the host.
- `kits/contract/v1/classify/` and the generated fixture file.
- Tests: a guest `team_facts` in `tests/extension-guests/`, laws in `tests/okf-laws/`, scenarios in `tests/okf-acceptance/` and a launch scenario in `tests/launch-acceptance/`.
- Documents: `docs/guides/extensions.md` and the guide of the rule packs.
- `.github/workflows/release.yml`, `.github/workflows/smoke-tests.yml` and `scripts/extension-guests.mbtx`: the check of a released program, and the server suites of the extensions on each system.
- `pkgs/server/ui/bundle.mbt` changes if a package that `apps/web` uses changes. `mise run web:bundle` makes it.
