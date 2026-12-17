---
type: Decision Record
title: Components are declared
state: Accepted
decided: 2026-12-10
tags: [component, product, charter]
status: stable
description: The owner names the components of a product, and a package is not a component by default.
---

# Components are declared

The owner of a product declares its components as resources of type `Component`. Mission Control does not find them from packages or folders.

A component attaches to its owning product either through an explicit `product:` link or through single-owner folder containment (without implicit guessing in mixed folders). A component-only bundle with no loaded parent product remains valid without `--strict` (`component-missing-product` at warning severity) and appears under `standalone_components`. Components can declare interactions and dependencies through `depends_on` and structured `connections` (`target`, `relation`, `protocol`, `description`), and can attach versioned `Requirements` documents.

## Why

This repository had 19 modules under `pkgs/` and `apps/` on the day of the decision, and it has 36 on 2026-12-15. A module such as `numerics` does not need a charter only because it is a package. A component is a part that the owner names, such as the knowledge engine or the desktop shell.

If each package is a component, each charter becomes text that nobody reads.

## Today

These facts are from 2026-12-15.

- The type `Component` and its rules exist.
- This repository declares no component of its own.

## Related

- [Each product and each component has a charter](/decisions/0008-each-product-and-each-component-has-a-charter.md)
