---
type: Decision Record
title: Components are declared
state: Proposed
tags: [component, product, charter]
status: draft
description: The owner names the components of a product, and a package is not a component by default.
---

# Components are declared

An agent proposed this record in the design conversation of 2026-12-09. The owner has not confirmed it.

The owner of a product declares its components. Mission Control does not find them from packages or folders.

## Why

This repository has 19 modules under `pkgs/` and `apps/`. A module such as `numerics` does not need a charter only because it is a package. A component is a part that the owner names, such as the knowledge engine or the desktop shell.

If each package is a component, each charter becomes text that nobody reads.

## Related

- [Each product and each component has a charter](/decisions/0008-each-product-and-each-component-has-a-charter.md)
