---
type: Decision Record
title: A product lives in a knowledge bundle
state: Accepted
decided: 2026-12-09
tags: [product, bundle, repository, link]
status: stable
description: A product has one home, a bundle that is local or linked, and its components can be in different repositories.
---

# A product lives in a knowledge bundle

A product has one home, and the home is a knowledge bundle. The bundle holds the definition of the product, its charter and its workflow.

The components of a product can be in different repositories. Thus the bundle is local, or Mission Control gets it through a link. The owner gave a resource, a store and a repository as examples of a link.

## Why

A product with a UI in one repository and a service in another has no natural home in either. One home gives one place for the charter and one place where the process changes.

## What follows

An agent found these consequences in the repository.

- Bundle discovery already finds bundles in the tree of a workspace and in its mounts. The product file needs no new discovery code.
- A resource identifier is made one time and does not come from a path. A product keeps one identifier from each repository that links its bundle.
- A mount is read-only today. From the repository of a component, a person can read the workflow of the product and cannot change it. A promotion changes the files in the home.
- An intent identifier comes from the workspace, so it is different in each checkout. Product intent needs a resource identifier.

## This bundle

This bundle, `kb/mission-control/`, is a first try of the idea. It is the home of the product Mission Control, and it is in the tree of the one repository that has each component.

## Today

These facts are from 2026-12-15.

- The Products view and `mission-control product` read the products of each bundle (`openspec/specs/app/products/spec.md`).
- `mission-control-tools` can install a shared bundle from a pinned Git revision (`openspec/specs/tools/standards-bundles/spec.md`).
- This bundle holds the decisions of the product. It does not hold a `Product` document yet.

## Related

- [A bundle link is an open extension point](/decisions/0017-a-bundle-link-is-an-open-extension-point.md)
- [A product is a resource](/decisions/0016-a-product-is-a-resource.md)
- [Repository facts](/repository-facts.md#knowledge-and-bundles)
