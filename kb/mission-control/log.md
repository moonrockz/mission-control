# Log

## 2026-12-19

* **Update**: Moved the shared rule pack proposal to `moonrockz/mission-control-suite` under `kb/proposals/rule-pack-sources.md`. The [MoonBit plan](/plans/rule-pack-sources.md) tracks reader work and the original baseline.

* **Update**: Recorded the [MoonBit Rego extraction](/plans/rego-extraction.md) and its relationship to the planned Scala port. The engine remains in this repository.

* **Update**: Split [rule pack delivery](/plans/rule-pack-sources.md) into five milestones with acceptance checks. Cross-repository distribution follows in R2.

* **Update**: Confirmed that [project bindings](/plans/rule-pack-sources.md) are mandatory for sharing a value even when both parameters have the same name.

* **Update**: Agreed on [shared parameters in packs and projects](/plans/rule-pack-sources.md). The proposed bindings make the affected checks and source of each value visible.

* **Update**: Agreed on [defaulted, missing and invalid parameters](/plans/rule-pack-sources.md). A configuration problem earns no pass and carries no document penalty.

* **Update**: Agreed that [typed parameter definitions](/plans/rule-pack-sources.md) should drive validation, documentation and configuration forms. The paragraph example shows how to explain an effective value.

* **Update**: Agreed that [rule overrides can supply parameters](/plans/rule-pack-sources.md). The proposal distinguishes changing a paragraph limit from changing its scoring weight.

* **Update**: Agreed on [opt-in discovery of checks from Rego metadata](/plans/rule-pack-sources.md). The proposal reuses standalone export names and keeps explicit YAML checks available.

## 2026-12-18

* **Update**: Agreed that [library file selection](/plans/rule-pack-sources.md) accepts a single string or a list under `files`. Bare strings remain inline Rego.

* **Update**: Added [glob selection for Rego libraries](/plans/rule-pack-sources.md) to the design. The proposed syntax uses patterns for both direct and recursive folder selection.

* **Update**: Agreed that [several files can supply one Rego library](/plans/rule-pack-sources.md). A change to any member invalidates all consumers of that package.

* **Update**: Agreed that [Rego library names](/plans/rule-pack-sources.md) can have several segments. Moving a file preserves the package name and its imports.

* **Update**: Agreed on [imports between libraries in one pack](/plans/rule-pack-sources.md). The design covers shared dependencies, cycle diagnostics and limits. The current loader still rejects these imports.

* **Update**: Agreed on [inline Rego, direct files and named modules](/plans/rule-pack-sources.md). Several checks may use one file with independent scores and budgets. File loading remains proposed.

* **Creation**: Added [Delivery across products](/plans/delivery-perspective.md) for readiness, change planning and scoring.

* **Creation**: Recorded the proposal for [file-backed Rego](/plans/rule-pack-sources.md) and the design for [trunk verification](/plans/trunk-verification.md). File references and CI policy changes remain future work.

## 2026-12-16

* **Update**: The owner confirmed [the next results of Mission Control](/plans/next-results.md) with its order, its confidence and the conditions of each milestone.
* **Creation**: Added a draft of [the next results of Mission Control](/plans/next-results.md) with four milestones and one workstream. The owner has not confirmed it.
* **Update**: The section `Today` of [The vocabulary is open](/decisions/0026-the-vocabulary-is-open.md) now has the three planning types.

## 2026-12-15

* **Update**: The owner confirmed the consequences of [The vocabulary is open](/decisions/0026-the-vocabulary-is-open.md). The section `Today` of that record and of [A product is a resource](/decisions/0016-a-product-is-a-resource.md) now says that the code honors a declared subtype for products and efforts.
* **Creation**: Added [The vocabulary is open](/decisions/0026-the-vocabulary-is-open.md), which the owner decided.
* **Update**: Moved this bundle to `main`. The records before this date were only on the branch `docs/product-knowledge-bundle`.
* **Update**: Checked the facts of each record against `main` at commit `60c086a9` and added a section `Today`. The check changed no decision.
* **Update**: The owner accepted [Delivery work lives with the code](/decisions/0012-delivery-work-lives-with-the-code.md), [The improvement loop is a workflow](/decisions/0013-the-improvement-loop-is-a-workflow.md) and [A bundle link is an open extension point](/decisions/0017-a-bundle-link-is-an-open-extension-point.md). [Perspectives come from the workflow](/decisions/0019-perspectives-come-from-the-workflow.md) stays a proposal, because nobody tested it.

## 2026-12-10

* **Update**: Accepted [A charter is one short document](/decisions/0014-a-charter-is-one-short-document.md), [Components are declared](/decisions/0015-components-are-declared.md), and [A product is a resource](/decisions/0016-a-product-is-a-resource.md) after landing Project 2 ([issue #116](https://github.com/moonrockz/mission-control/issues/116), PR #138 and archive PR #140), noting inline `## Charter` and linked `type: Charter` forms, `Product Suite` resources, optional `version` / `versioning_strategy`, versioned `Requirements`, structured `connections`, and the intrinsic `mc:` vocabulary.

## 2026-12-09

* **Creation**: Added [The product model](/product-model.md), the [Glossary](/glossary.md) and the [Repository facts](/repository-facts.md) from a design conversation with the owner.
* **Creation**: Added the decision records 0001 to 0010, which the owner decided, from [A product feature that this repository uses first](/decisions/0001-a-product-feature-that-this-repository-uses-first.md) to [Intent starts in the bundle or in a framework](/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md).
* **Creation**: Added the proposed records 0011 to 0019, which the owner has not confirmed, from [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md) to [Perspectives come from the workflow](/decisions/0019-perspectives-come-from-the-workflow.md).
* **Creation**: Added six open questions. The first to answer is [What sync does when both sides change](/questions/what-sync-does-when-both-sides-change.md).
* **Update**: The owner accepted [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md), which answers [What sync does when both sides change](/questions/what-sync-does-when-both-sides-change.md).
* **Creation**: Added [The main items are in a left strip of icons](/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md), which the owner decided. Its list of items is a proposal.
* **Creation**: Added [Home opens on Today](/decisions/0021-home-opens-on-today.md), which the owner decided from an early mockup of the shell. The owner named the items that need the person "Action items".
* **Update**: The owner accepted the seven items of [The main items are in a left strip of icons](/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md), with a divider after Delivery.
* **Update**: The owner accepted [The order of the projects](/decisions/0018-the-order-of-the-projects.md), with a read-only shell and Home as the first project.
* **Update**: The owner answered [The delivery flow for this work](/questions/the-delivery-flow-for-this-work.md): each project selects its flow when its design is approved.
* **Creation**: Added [Each AI step selects its model](/decisions/0022-each-ai-step-selects-its-model.md), which the owner decided. The levels of its rules are open.
* **Update**: The owner accepted five levels for the model rules, from the workspace to the run, and each level can only narrow the one above it.
* **Creation**: Added the findings of the spike of the shell ([issue #115](https://github.com/moonrockz/mission-control/issues/115)) as three decisions that the owner accepted: [Review is a view of Delivery](/decisions/0023-review-is-a-view-of-delivery.md), [The keys of the strip follow its order](/decisions/0024-the-keys-of-the-strip-follow-its-order.md) and [The server derives the runs](/decisions/0025-the-server-derives-the-runs.md). The spike showed that the strip can sit on top of the perspectives of today.
