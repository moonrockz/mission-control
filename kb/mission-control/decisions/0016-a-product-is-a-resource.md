---
type: Decision Record
title: A product is a resource
state: Accepted
decided: 2026-12-10
tags: [product, resource, vocabulary, dictionary]
status: stable
description: A product or product suite is a resource of type Product or Product Suite, with its core vocabulary in the intrinsic dictionary and open extensibility.
---

# A product is a resource

The owner asked if "entity" is the correct word for a product. It is not the word of this repository. The specifications do not use "entity". They use [resource](/glossary.md#resource) for a document with a stable identifier that holds facts, and [concept](/glossary.md#concept) for a term of the dictionary.

A product is a resource of type `Product`, and a suite grouping member products is a resource of type `Product Suite`. Mission Control ships an intrinsic read-only `mc:` (`<urn:mc:vocab#>`) vocabulary aligned with `dcterms:` in the Data Dictionary (`urn:mc:dict:intrinsic`, hidden by default behind `[ui.dictionary] show_intrinsic`), defining `mc:Resource`, `mc:KnowledgeBundle`, `mc:Product`, `mc:ProductSuite`, `mc:Component`, `mc:Charter`, `mc:RequirementsDocument`, and `mc:Connection`.

Products, suites, components, and requirements documents support optional `version` and `versioning_strategy` (`semver`, `calver`, `date`, or custom), structured `connections`, and open custom attributes (`x-*` frontmatter keys and RDF extensions).

## Why

A resource already has an identifier, relationships, scorecards and comments. A product gets them with no new machinery.

## Cost

Each product needs a file that describes it.

## A limit

The definition of a product is knowledge. Its runs and its health are live state. See [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md).

## Today

These facts are from 2026-12-15.

- The vocabulary and the types exist.
- The extensibility is not complete. A team can define a subclass of `Product` in RDF, but the code does not treat a document of that type as a product. See [The vocabulary is open](/decisions/0026-the-vocabulary-is-open.md).

## Related

- [A product lives in a knowledge bundle](/decisions/0009-a-product-lives-in-a-knowledge-bundle.md)
