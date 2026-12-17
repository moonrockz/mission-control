---
type: Decision Record
title: Home opens on Today
state: Accepted
decided: 2026-12-09
tags: [ui, home, dashboard, persona]
status: draft
description: Home opens on a view of the work that needs the person and of the health of the runs in flight, not on a list of products.
---

# Home opens on Today

Home opens on a view named Today. It shows the work that needs the person, and the health of the runs in flight. It does not open on a list of products.

The owner chose this from an early mockup of the shell, with the real work of this repository in it.

## What Today holds

These parts were in the mockup. The owner accepted the view, and did not confirm each part.

- Four numbers: the items that need the person, the runs in flight, the runs that are off plan, and the open pull requests.
- A table of the runs in flight: where each run is, its size against its budget, how long it has been idle, and its health.
- The items that need the person: a decision, a review, or a proposal to confirm, each with one button.
- The recent events from Git, CI and the agents.

## The name of the items that need the person

The items that need the person are named "Action items".

The mockup said "Waits for you", and the owner did not like that phrase. The owner named "Action items" and "Inbox" as better, and chose "Action items". Each item needs an act of the person: an answer, a review or a confirmation. An inbox suggests messages to read and clear. Events that need no act belong in the recent events.

## Open on the day of the decision

- The rules of health in the mockup were a first guess: off plan over the budget of the delivery-convergence check, stuck when all tasks are ticked and the change is not archived, drifting when requirements grow with no pull request, and idle when no work has started.
- The other views of Home in the list column, for each persona. See [The personas and their home views](/questions/the-personas-and-their-home-views.md).
- The verdicts of the delivery manager were not recorded, so Today could not show them.

## Today

These facts are from 2026-12-15.

Home opens on Today (`openspec/specs/app/home/spec.md`), with four numbers, the work in flight, the action items and the recent events. `openspec/specs/app/runs/spec.md` has the rules of health.

## Related

- [The main items are in a left strip of icons](/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md)
- [The product model](/product-model.md)
