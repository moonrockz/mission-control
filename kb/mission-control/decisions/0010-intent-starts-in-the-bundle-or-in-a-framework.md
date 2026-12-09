---
type: Decision Record
title: Intent starts in the bundle or in a framework
state: Accepted
decided: 2026-12-09
tags: [intent, openspec, bmad, speckit, superpowers, sync, migration]
status: stable
description: Intent before Ready lives in the product bundle, and users of OpenSpec, BMAD, SpecKit and Superpowers can move intent in both directions.
---

# Intent starts in the bundle or in a framework

Intent before [Ready](/glossary.md#ready) lives in the product bundle. Ideas, discovery notes and refined intent are knowledge of the product. The owner called this the ideal.

Mission Control also serves users who bring a framework for specification-driven development. The owner named OpenSpec, BMAD, SpecKit and Superpowers. Both directions are necessary.

- Intent that starts in a framework can come into the product.
- Intent that starts in the bundle can produce the artifacts of a framework. The owner gave the example of product intent that creates the OpenSpec artifacts.

Intent must be able to migrate to and from a framework, and the two forms must stay in sync.

## Why

Many teams already use one of these frameworks. A product that accepts only its own form of intent does not help them.

## Today

`IntentAdapter` is an open trait for these frameworks, and it only reads. Only the OpenSpec adapter exists. No trait writes the artifacts of a framework. See [Repository facts](/repository-facts.md#intent).

## Not decided

How sync works. See [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md) and [What sync does when both sides change](/questions/what-sync-does-when-both-sides-change.md).

## Related

- [Delivery work lives with the code](/decisions/0012-delivery-work-lives-with-the-code.md)
- [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md)
