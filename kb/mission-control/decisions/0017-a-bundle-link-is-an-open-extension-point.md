---
type: Decision Record
title: A bundle link is an open extension point
state: Proposed
tags: [bundle, link, mount, repository]
status: draft
description: In-tree bundles and folder mounts come first, and a repository link comes later.
---

# A bundle link is an open extension point

An agent proposed this record in the design conversation of 2026-12-09. The owner has not confirmed it.

The owner named a resource, a store and a repository as kinds of link to a product bundle. The link is an open extension point, so a new kind does not change the code that uses a bundle.

The first release has the two kinds that exist today, which are a bundle in the tree of the workspace and a folder mount. A repository link comes later.

## Cost

Until a repository link exists, each person who works on a product with more than one repository must clone the repository of the bundle and mount it.

This repository does not have that cost, because its bundle is in its tree.

## Today

These facts are from 2026-12-15.

The owner has not confirmed this record. A bundle can be in the tree of the workspace or in a mount. `mission-control-tools` can also install a shared bundle from a pinned Git revision, which makes a copy in the tree and not a link (`openspec/specs/tools/standards-bundles/spec.md`).

## Related

- [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md)
