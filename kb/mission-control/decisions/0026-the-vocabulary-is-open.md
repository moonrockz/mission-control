---
type: Decision Record
title: The vocabulary is open
state: Accepted
decided: 2026-12-15
tags: [rdf, dictionary, knowledge, extensibility]
status: stable
description: Built-in concepts have strong types, and a team can extend each of them in RDF with no change to the code.
---

# The vocabulary is open

The RDF model, the data dictionary and the knowledge base are a fundamental difference between Mission Control and other tools. Each change protects them.

A built-in concept, such as Product or Effort, has strong types in the code. It is also open: a team can define a more specific concept in RDF, and Mission Control uses it with no change to the code.

## Example

A team defines `Enterprise Suite` as a subclass of `Product Suite` and writes a document of that type. Mission Control must show the document in the catalog, apply the rules of a suite to it and let a person edit it. It must show the name `Enterprise Suite`, not `Product Suite`.

A new concept needs a reason. The author first looks for a concept that exists, and names the relationship to it.

## What follows

An agent proposed these consequences. The owner confirms them with the design of the change that closes the gap.

- The code finds the nearest built-in ancestor of a type and uses its behavior. The exact type stays visible.
- An extension can add fields and stricter rules. It cannot make a built-in rule weaker.
- Mission Control keeps a type that it does not know. It reports a definition that is ambiguous or circular.

## Today

The code does not obey this decision yet. These facts are from 2026-12-15.

- `doc_type` in `pkgs/knowledge/product/profile.mbt` compares the type of a document with a fixed list of names. A document of type `Enterprise Suite` is not a suite.
- The change `add-product-vocabulary-and-products-view` promised RDF subclasses. Its requirement only asked the dictionary to list them, so the tests passed.
- The workflow ledger refuses to read a kind of effort that it does not know.

New work must close this gap and must not make it larger.
