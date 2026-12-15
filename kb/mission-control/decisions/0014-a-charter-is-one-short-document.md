---
type: Decision Record
title: A charter is one short document
state: Accepted
decided: 2026-12-10
tags: [charter, rule, intake]
status: stable
description: One name, three recommended sections, inline or linked form, a rule that fails a product or component without one, and a check of intent at intake.
---

# A charter is one short document

## One name

The charter has the name charter. Vision and mission are sections of a charter, not separate documents.

"Mission statement" is not a good name here. "Mission" is in the name of the product, and the owner also uses it for the work to tune.

## Three sections

A charter says why the thing exists, who it serves and what it does not do. It stays short. `ProductProfile` requires non-empty charter content (`charter-empty` at error severity) and emits an informational advisory (`charter-recommended-section`) when any of the three sub-sections (`Why it exists`, `Who it serves`, `What it does not do`) is omitted.

## Inline or linked resource with a rule

A charter can be either an inline `## Charter` section inside a `Product`, `Product Suite`, or `Component` document, or a standalone resource of type `Charter` linked via `charter:` (or bound as a sole sibling in a single-owner folder). `ProductProfile` fails a product, suite, or component that has no charter (`product-missing-charter` and `component-missing-charter` at error severity).

## A check at intake

The charter gives intent something to be compared with. At intake, an idea that serves no charter gets a flag before a person uses time to refine it. The charter of a component must fit inside the charter of its product.

This makes the charter the first quality gate of the workflow.

## Today

These facts are from 2026-12-15.

- The name, the sections, the two forms and the rules exist.
- The check at intake does not exist. A search of the specifications found no requirement that compares an idea with a charter.

## Related

- [Each product and each component has a charter](/decisions/0008-each-product-and-each-component-has-a-charter.md)
- [The charter of Mission Control](/questions/the-charter-of-mission-control.md)
