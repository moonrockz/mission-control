---
okf_version: "0.3"
x-mission-control:
  use: [planning]
title: Mission Control product
description: The home of the product Mission Control. It holds the model of the product, the decisions about it, and the questions that are open.
---

# Mission Control product

The home of the product Mission Control. It holds the model of the product, the decisions about it, and the questions that are open.

This bundle started as the record of a design conversation on 2026-12-09. It is also a first try of the idea that a product lives in a knowledge bundle.

A decision says what the owner decided. Its section `Today` says what the code does, with a date. When the two differ, the decision is the goal and the code has a gap.

## Orientation

* [The product model](/product-model.md) - The owner's model of what Mission Control is for, in nine points, with the pictures of the workflow and of the improvement loop.
* [Glossary](/glossary.md) - The words of the product model, and which of them the specifications use today.
* [Repository facts](/repository-facts.md) - What the code and the specifications had on 2026-12-09 and on 2026-12-15, checked against each point of the model.

## Design work for delivery and authoring

These drafts describe intended behavior and checks to run. They do not record a release.

* [Extract the Rego engine without changing policy results](/plans/rego-extraction.md) - Preserve the MoonBit module, isolate engine dependencies and verify Mission Control against the extracted engine.
* [Keep Rego in files beside a rule pack](/plans/rule-pack-sources.md) - Let a policy author edit one Rego file and see every affected check without copying source into YAML.
* [Verify a change on the trunk](/plans/trunk-verification.md) - Plan task reuse, integration checks and a working download without trusting a stale result.
* [Explain a delivery across products](/plans/delivery-perspective.md) - Let a product owner, contributor and release owner follow one outcome through planning, review and publication.

## Plan

An agent drafted this plan, and the owner has not confirmed it.

* [The next results of Mission Control](/plans/next-results.md) - The order in which the next results of Mission Control must be true, with the confidence of each one.
* [Work intake](/plans/work-intake.md) - All work that brings issues, discussions and pull requests from other tools into Mission Control.
* [A team follows its plan in Mission Control](/plans/follow-a-plan.md) - A team sees its targets, the work for each one and its results in one place, and corrects each gap there.
* [Outside work is traceable to delivery](/plans/traceable-intake.md) - A person follows an issue from GitHub to the release that has its change.
* [The plan reads GitHub milestones](/plans/milestones-from-github.md) - A team that plans with GitHub milestones sees them in the roadmap, with no second list to keep up to date.
* [Create a GitHub milestone from the plan](/plans/create-github-milestone.md) - A person can create a GitHub milestone from an existing milestone and keep the two connected.
* [A team shares one Mission Control](/plans/shared-instance.md) - A person signs in to a Mission Control instance on a different computer and works there with their own name.

## Decisions

The owner made these decisions.

* [A product feature that this repository uses first](/decisions/0001-a-product-feature-that-this-repository-uses-first.md) - The work model is a feature of Mission Control for each workspace, and this repository is its first user.
* [Delivery flows are workflows nested in a stage](/decisions/0002-delivery-flows-are-workflows-nested-in-a-stage.md) - A stage can hold a workflow, and the standard, campaign and spike flows are workflows inside the delivery stage.
* [Triggers act within the rules of the owner](/decisions/0003-triggers-act-within-the-rules-of-the-owner.md) - A trigger can do work, a risky action asks first, and each action has an audit record.
* [Each operation is a contract command](/decisions/0004-each-operation-is-a-contract-command.md) - The CLI and the UI call the same command for each piece of information and each operation.
* [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md) - A process definition is reviewed files, and runs, health and audit records are live state outside Git.
* [A tune is a trial before it is a promotion](/decisions/0006-a-tune-is-a-trial-before-it-is-a-promotion.md) - A change to a workflow applies to selected runs first, and a reviewed promotion makes it permanent.
* [Observations are recorded from evidence](/decisions/0007-observations-are-recorded-from-evidence.md) - Mission Control records observations automatically, and they go through learnings and an improvement plan to a trial and a promotion.
* [Each product and each component has a charter](/decisions/0008-each-product-and-each-component-has-a-charter.md) - A charter says why the product or the component exists.
* [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md) - A product has one home, a bundle that is local or linked, and its components can be in different repositories.
* [Intent starts in the bundle or in a framework](/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md) - Intent before Ready lives in the product bundle, and users of OpenSpec, BMAD, SpecKit and Superpowers can move intent in both directions.
* [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md) - Three operations with one authoritative form at a time replace a two-way merge between product intent and a framework.
* [Delivery work lives with the code](/decisions/0012-delivery-work-lives-with-the-code.md) - After Ready, the changes and the tasks stay in the component repositories and link back to the product intent.
* [The improvement loop is a workflow](/decisions/0013-the-improvement-loop-is-a-workflow.md) - Improve is a stage, so an improvement plan is a run that the dashboard and the triggers see.
* [A charter is one short document](/decisions/0014-a-charter-is-one-short-document.md) - One name, three recommended sections, inline or linked form, a rule that fails a product or component without one, and a check of intent at intake.
* [Components are declared](/decisions/0015-components-are-declared.md) - The owner names the components of a product, and a package is not a component by default.
* [A product is a resource](/decisions/0016-a-product-is-a-resource.md) - A product or product suite is a resource of type Product or Product Suite, with its core vocabulary in the intrinsic dictionary and open extensibility.
* [A bundle link is an open extension point](/decisions/0017-a-bundle-link-is-an-open-extension-point.md) - In-tree bundles and folder mounts come first, and a repository link comes later.
* [The order of the projects](/decisions/0018-the-order-of-the-projects.md) - Five projects, from a read-only shell and Home to the improvement loop.
* [The main items are in a left strip of icons](/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md) - The UI shows its main items in a narrow strip of icons at the left edge, as the Codex desktop app does.
* [Home opens on Today](/decisions/0021-home-opens-on-today.md) - Home opens on a view of the work that needs the person and of the health of the runs in flight, not on a list of products.
* [Each AI step selects its model](/decisions/0022-each-ai-step-selects-its-model.md) - Each stage or step that an AI agent does has a default model, and lists of allowed and excluded models limit the choice.
* [Review is a view of Delivery](/decisions/0023-review-is-a-view-of-delivery.md) - The Review perspective has no item in the strip. Delivery shows a switch between its runs and the review of a run.
* [The keys of the strip follow its order](/decisions/0024-the-keys-of-the-strip-follow-its-order.md) - The keys 1 to 7 select the items of the strip in their order from the top. They replace the keys 1 to 4 of the perspectives.
* [The server derives the runs](/decisions/0025-the-server-derives-the-runs.md) - The server derives the runs of Home from Git, the OpenSpec changes and GitHub in parallel, and calculates the convergence numbers itself.
* [The vocabulary is open](/decisions/0026-the-vocabulary-is-open.md) - Built-in concepts have strong types, and a team can extend each of them in RDF with no change to the code.

## Proposals

An agent proposed this in the conversation. The owner has not confirmed it. The code follows a part of it, and that does not make it a decision.

* [Perspectives come from the workflow](/decisions/0019-perspectives-come-from-the-workflow.md) - Each stage names the roles that act in it, and a person sees their products and their stages. This is a guess.

## Open questions

* [Shared state for a team](/questions/shared-state-for-a-team.md) - Mission Control runs on one machine today, and the model has stakeholders and teams.
* [The personas and their home views](/questions/the-personas-and-their-home-views.md) - The owner is not satisfied with the UI, and the personas are not named.
* [The stage names of the workflow](/questions/the-stage-names-of-the-workflow.md) - The names in the pictures are guesses, with the exception of the delivery stage.
* [The charter of Mission Control](/questions/the-charter-of-mission-control.md) - The product has no charter, and no component is declared.

## Answered questions

* [The delivery flow for this work](/questions/the-delivery-flow-for-this-work.md) - Each project selects its delivery flow when its design is approved, and the first project is a spike and then the standard flow.
* [What sync does when both sides change](/questions/what-sync-does-when-both-sides-change.md) - The owner answered that a flag and a draft update for approval are sufficient.
