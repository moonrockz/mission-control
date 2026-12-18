# Design

## Context

The planning guide separates a milestone in the knowledge bundle from work and results in the ledger. A change can supply only some of the evidence.

## Goals / Non-Goals

Let an owner trace a journey across repositories. Keep single fixes inexpensive. Do not require a new framework, service or set of forms.

## Decisions

### PLAN-1. Reuse the milestone and user journey

Give the journey a stable reference. Link each condition to work and evidence for the revision tested. For a download that fails after a successful build, keep the build result, record the failed step and link the retry. A count of merged changes cannot decide the outcome.

### DOC-1. Share the document kinds

Install a reviewed vocabulary snapshot from Mission Control Suite. An Architecture Decision Record relates to Design. Product and Engineering Requirements Documents refine Requirements specification. A Test Plan describes intended verification. It cannot stand in for a Test or Check result. Keep the BMAD PRD term distinct. Teams can add terms and mappings in RDF. An explicit rule or workflow selects the kind it needs. A dictionary entry alone grants no approval and executes no rule.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A changed condition makes evidence stale | Recheck the affected step and retain prior results. |
| A shared term changes | Pin a digest. Check a fresh checkout offline. |

## Migration Plan

Apply the guidance first in this repository. To roll back, revert the guide and restore the previous standards lock and its snapshots. On a first install, remove only the new lock, snapshot and attributes introduced by the change. Keep local dictionary terms. Removing the selection alone leaves the lock active.
