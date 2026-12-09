---
type: Decision Record
title: A product feature that this repository uses first
state: Accepted
decided: 2026-12-09
tags: [scope, dogfooding, factory]
status: stable
description: The work model is a feature of Mission Control for each workspace, and this repository is its first user.
---

# A product feature that this repository uses first

The work model, the dashboard, the triggers and the tuning of a workflow are features of Mission Control. Each workspace gets them.

This repository is the first user. Its factory rules in `SOFTWARE_FACTORY.md` become one process that the feature defines.

## Why

The owner wants to dogfood the product. A tool for this repository only is a different and smaller project, and it does not help other users of Mission Control.

## Related

- [The product model](/product-model.md)
- [The definition is files and the state is live](/decisions/0005-the-definition-is-files-and-the-state-is-live.md)
