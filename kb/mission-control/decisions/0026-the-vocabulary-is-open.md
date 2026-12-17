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

The owner confirmed these consequences on 2026-12-15 with the design of the change `honor-declared-subtypes`.

- The code finds the nearest built-in ancestor of a type and uses its behavior. The exact type stays visible.
- An extension can add fields and stricter rules. It cannot make a built-in rule weaker.
- Mission Control keeps a type that it does not know. It reports a definition that is ambiguous or circular.

## Today

The code obeys this decision for products, efforts and plans. The changes `honor-declared-subtypes` and `add-planning-concepts` did this work. These facts are from 2026-12-16.

- A document of type `Enterprise Suite` is a suite in the catalog, in the rules and in an edit, and each view shows the name `Enterprise Suite`. The same is true for a subtype of Product, Component, Charter, Requirements and Capability.
- Milestone, Workstream and Roadmap are built-in types. A document of the type `Release Gate`, a subclass of Milestone, can be on a roadmap and gets the rules of a milestone. Each view shows the name `Release Gate`.
- A person can register an effort with a kind that the project declares. The ledger keeps a kind that it does not know. Version 0.18.0 and earlier versions cannot read a ledger that has a declared kind.
- Only `rdfs:subClassOf` makes a subtype. An ambiguous or circular definition is a problem in the dictionary and a warning of `kb validate`, and the document then has no built-in behavior.
- A subtype of a workflow role, of an artifact kind or of a work item does not get the behavior of its parent yet.
- Mission Control shows SHACL shapes and does not evaluate them, so a team cannot yet add a stricter rule with a shape.

New work must close the gaps that stay and must not make them larger.
