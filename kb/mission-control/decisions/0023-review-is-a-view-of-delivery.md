---
type: Decision Record
title: Review is a view of Delivery
state: Accepted
decided: 2026-12-09
tags: [ui, navigation, shell, review]
status: draft
description: The Review perspective has no item in the strip. Delivery shows a switch between its runs and the review of a run.
---

# Review is a view of Delivery

The Review perspective has no item in the left strip. Delivery shows a switch with two views: Build, the runs and their gates, and Review, the reading packet of a run.

The owner accepted this on 2026-12-09, after the spike of the shell ([issue #115](https://github.com/moonrockz/mission-control/issues/115)).

## Why

- The strip has seven items, near the limit that a person can tell apart. An eighth item for Review goes over it.
- A review is a step in the delivery of a run. It reads the documents of the run that Delivery shows.
- The spike showed that the switch works with the views of today and no change to them.

## What follows

- The perspective switch of the top bar shows only in Delivery, with Build and Review.
- The other perspectives open from their strip items: Intent opens Plan, and Knowledge opens Knowledge.

## Today

These facts are from 2026-12-15.

The top bar shows the switch between Build and Review only in Delivery.

## Related

- [The main items are in a left strip of icons](/decisions/0020-the-main-items-are-in-a-left-strip-of-icons.md)
- [The keys of the strip follow its order](/decisions/0024-the-keys-of-the-strip-follow-its-order.md)
