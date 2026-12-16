---
type: Decision Record
title: Delivery work lives with the code
state: Accepted
decided: 2026-12-15
tags: [delivery, intent, repository, hand-off]
status: stable
description: After Ready, the changes and the tasks stay in the component repositories and link back to the product intent.
---

# Delivery work lives with the code

An agent proposed this record in the design conversation of 2026-12-09. The owner confirmed the first half on that day, which is [Intent starts in the bundle or in a framework](/decisions/0010-intent-starts-in-the-bundle-or-in-a-framework.md). The owner accepted this half on 2026-12-15.

After [Ready](/glossary.md#ready), the delivery work lives in the repositories of the components. OpenSpec changes and tasks stay next to the code. Each of them links back to the product intent that it serves.

One intent item can have delivery runs in three repositories. The dashboard shows them together under that item.

## Why

Points 4 and 5 of [the product model](/product-model.md) describe a hand-off. The stakeholders shape intent until it is ready. Then a team takes it and keeps the fine-grained planning. The people who change the code must find the delivery work where the code is.

## Cost

The bundle becomes a place that people write to each day. It is no longer only a reference library.

## Today

These facts are from 2026-12-15.

A part of this record is built. `mission-control intent materialize` writes the artifacts of a framework in the repository of the component and keeps the link to the product intent (`openspec/specs/cli/intent/spec.md`).

## Related

- [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md)
- [Sync is adopt, materialize and reconcile](/decisions/0011-sync-is-adopt-materialize-and-reconcile.md)
