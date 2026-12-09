---
type: Decision Record
title: The main items are in a left strip of icons
state: Accepted
decided: 2026-12-09
tags: [ui, navigation, shell, persona]
status: stable
description: The UI shows its main items in a narrow strip of icons at the left edge, as the Codex desktop app does.
---

# The main items are in a left strip of icons

The UI shows its main items in a narrow strip of icons at the left edge. The owner gave the Codex desktop app as the model.

That app has three parts, from left to right.

1. A strip of icons for the main items, with a status icon and the account at the bottom
2. A list column for the item that the user selected
3. The main canvas

## Why

The owner is not satisfied with how the UI serves the modes, the perspectives and the personas of a user. He asked for this layout.

A strip has room for the areas of [the product model](/product-model.md). The four tabs of the top bar do not.

## Today

- The top bar has the perspective switch with Plan, Build, Review and Knowledge, and the keys `1` to `4`. This is the requirement "Activity perspectives" of `app/workspace-shell`.
- The shell has four dock slots around the main canvas. The primary sidebar is the outer left slot, and it shows the projects.
- The UI has no strip of icons.

## What follows

An agent proposed this part. The owner has not confirmed it.

- The strip replaces the perspective switch of the top bar.
- The primary sidebar becomes the list column of the selected item.
- The requirements "Activity perspectives" and "Four-slot workbench dock layout" of `app/workspace-shell` and "Primary sidebar" of `app/ui` change.

## The items

An agent proposed this list, and the owner accepted it on 2026-12-09.

| Item | What it holds | Point of the model |
| --- | --- | --- |
| Home | The products of the person, the work that waits for that person, and the health of the work | 8 |
| Products | The products, their components and their charters | 2 and 3 |
| Intent | Intent from intake to Ready | 4 |
| Delivery | The runs, which are changes, campaigns and spikes | 5 |
| Knowledge | The dictionary, the knowledge base and the rules | 1 |
| Agents | The agent sessions, the triggers and their audit records | 6 |
| Process | The workflow, its stages, the trials and the improvement loop | 5 and 7 |

A thin divider follows Delivery. Products, Intent and Delivery follow a piece of work from an idea to code. Knowledge, Agents and Process are the factory that does that work.

Seven icons are near the limit that a person can tell apart without the labels. When a new item must come in, two items merge first. Agents and Process are the most likely pair.

Settings, the status of the server and the account are at the bottom of the strip.

Scorecards and checks are not an item. Each item shows the score of its own content, and the rules are in Knowledge.

The Review perspective of today is not an item. A review is work that waits for a person, so it is in Home and in the item that holds the document.

## A limit

The strip does not serve the personas by itself, because each person sees the same strip. Home must be different for each person. See [The personas and their home views](/questions/the-personas-and-their-home-views.md).

## Related

- [Perspectives come from the workflow](/decisions/0019-perspectives-come-from-the-workflow.md)
- [Repository facts](/repository-facts.md#the-ui)
