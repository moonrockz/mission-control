---
type: Decision Record
title: A product is a resource
state: Proposed
tags: [product, resource, vocabulary, dictionary]
status: draft
description: A product is a resource of type Product, with its shape in the dictionary.
---

# A product is a resource

An agent proposed this record in the design conversation of 2026-12-09. The owner has not confirmed it.

The owner asked if "entity" is the correct word for a product. It is not the word of this repository. The specifications do not use "entity". They use [resource](/glossary.md#resource) for a document with a stable identifier that holds facts, and [concept](/glossary.md#concept) for a term of the dictionary.

A product is a resource of type `Product`. The dictionary defines the shape that a product must have.

## Why

A resource already has an identifier, relationships, scorecards and comments. A product gets them with no new machinery.

## Cost

Each product needs a file that describes it.

## A limit

The definition of a product is knowledge. Its runs and its health are live state. See [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md).

## Related

- [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md)
