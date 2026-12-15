---
type: Decision Record
title: The keys of the strip follow its order
state: Accepted
decided: 2026-12-09
tags: [ui, navigation, shell, keyboard, accessibility]
status: draft
description: The keys 1 to 7 select the items of the strip in their order from the top. They replace the keys 1 to 4 of the perspectives.
---

# The keys of the strip follow its order

The keys `1` to `7` select the items of the left strip in their order from the top: Home, Products, Intent, Delivery, Knowledge, Agents and Process. They replace the keys `1` to `4` of the perspectives.

The owner asked for the best choice and did not want to force one. The agent of the spike of the shell ([issue #115](https://github.com/moonrockz/mission-control/issues/115)) chose this, and the owner accepted it by delegation on 2026-12-09.

## Why

- A number key has a position that the person sees. The tooltip of each item can show its key.
- The first letter of an item does not work alone: Products and Process both start with P.
- A bare letter key conflicts with the quick navigation keys of screen readers, such as `h` and `k` in browse mode, and with find-as-you-type.
- A key that changes with the context is difficult to learn and to show.
- The keys work only when the focus is not in a text field, as the keys of the perspectives do today.

## Cost

The keys `2`, `3` and `4` change their meaning for a person who uses them today.

## Open

- Delivery switches between Build and Review with the arrow keys of its tab list. A key for each view is not decided.
- A two-key sequence with letters, such as `g` and then `h` for Home, can come later as an addition.

## Today

These facts are from 2026-12-15.

The keys `1` to `7` work as this record says.

## Related

- [The main items are in a left strip of icons](/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md)
- [Review is a view of Delivery](/decisions/0023-review-is-a-view-of-delivery.md)
