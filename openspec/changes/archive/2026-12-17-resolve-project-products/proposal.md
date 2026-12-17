# Resolve Products for Project setup

## Why

A saved name cannot show whether a Project still contributes to a Product. A Product Suite can change after confirmation. A Component can belong to a Suite. The owner needs to see each path and confirm only the intended links.

## What Changes

Require a resolved Product to complete Project setup. Keep registration, partial setup and browsing available. Use the existing Project identity, Config DB and Studio documents. Extend the intrinsic RDF vocabulary for Project associations and follow subclasses without program changes. Preserve explicit links separately from the Products they resolve. Use one rule in Home, Linked Data, Assist and the CLI.

Implementers and reviewers must follow [Home with the Setup tab](../2026-12-17-organize-home-setup/home-setup-comparison-963362b4.html) for Today and the sidebars. Follow [Project setup](home-setup-product-association.html) for the checklist, association and review. Keep both originals unchanged. Use Mission Control controls, themes, appearance, contrast, scaling and accessible interaction. Example data and selections are illustrative only.

## Capabilities

### Modified Capabilities

- `app/guided-setup` covers progress, selection, review, assistance and saving.
- `app/products` covers current membership, ownership and reverse lookup.

## Impact

F4 of moonbase-9ss affects mission-control-contracts, mission-control-knowledge, mission-control-server, mission-control-agents, mission-control-web and mission-control-cli, tests, dictionary, Knowledge and guides. No automatic ownership, provider calls, checkout edits or data conversion on read.
