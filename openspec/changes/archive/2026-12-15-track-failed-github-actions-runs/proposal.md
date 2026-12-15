# Proposal

## Why

The calendar test fails on the first GitHub Actions attempt and passes
on the next one. Maya wants to keep the failed attempt for investigation
and decide later if missed reminders need a product change.

## What Changes

- Inspect a GitHub Actions run URL. Confirm one failed attempt as its own
  private work item without creating a GitHub issue.
- Keep the attempt number, commit and failure available offline. A later
  successful run cannot close the item or verify delivery.
- Let the maintainer stop there or review and approve a Draft with the
  failed attempt as its source. Use the existing handoff and delivery checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `app/work-intake` gains a failed GitHub Actions attempt as a source.
  Apply the Issue, Discussion and Projects changes first. This capability
  still lives in their change folders.

## Tracking

Beads epic `moonbase-mie` covers the [two stories](tasks.md). The base is
the Mission Control intake branch through `7fd39b4e`.

## Impact

Change `moonrockz/mission-control-contracts`, `moonrockz/mission-control-server`
and `moonrockz/mission-control-cli`. Use the installed GitHub CLI for reads.
Keep the existing Issue, Discussion and Project commands and records.

Exclude logs, artifacts, job links, automatic import, GitHub writes,
rerun controls, linking runs to issues, Today and web changes. Keep
Mission Control runs, the workflow ledger and Moon Lander unchanged.
