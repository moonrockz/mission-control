///|
let orbit_change = "add-calendar-reminder"

///|
let orbit_intent = "kb/calendar-reminder.md"

///|
/// The application writes these repository-relative paths exclusively after
/// review. Their contents depend on neither the machine nor the source project.
fn orbit_files() -> Array[(String, String)] {
  let change = "openspec/changes/" + orbit_change
  [
    (
      "README.md",
      (
        #|# Orbit Calendar
        #|
        #|Local demo. Start with [Calendar reminder #42](openspec/changes/add-calendar-reminder/proposal.md).
        #|Read the [reminder policy](kb/reminder-policy.md) and [example dates](kb/reminder-example.md).
        #|The sample review, agent suggestions and delivery history stay on this machine.
        #|
      ),
    ),
    (
      "mission-control.toml",
      (
        #|[kb]
        #|use = ["planning"]
        #|
        #|[reviews]
        #|actor = "reviewer"
        #|reviews_fixture = ".mission-control/reminder-review.json"
        #|
      ),
    ),
    (
      "kb/index.md",
      (
        #|---
        #|okf_version: "0.3"
        #|title: Orbit Calendar
        #|---
        #|
        #|# Orbit Calendar
        #|
        #|* [Orbit Calendar](product.md) - Keep appointments across time zones.
        #|* [Reminders](reminders.md) - Schedule one alert per event.
        #|* [Calendar reminder #42](calendar-reminder.md) - Notify people ten minutes before an event.
        #|* [Reminder policy](reminder-policy.md) - Count back from the instant the event begins.
        #|* [Example dates](reminder-example.md) - Verify daylight saving time.
        #|* [Orbit Calendar roadmap](roadmap.md) - Deliver reliable reminders.
        #|* [Reliable reminders](milestone.md) - Review and verify Calendar reminder #42.
        #|
      ),
    ),
    (
      "kb/product.md",
      (
        #|---
        #|type: Product
        #|title: Orbit Calendar
        #|description: Keep appointments across time zones.
        #|owner: Calendar engineering
        #|---
        #|
        #|# Orbit Calendar
        #|
        #|## Charter
        #|
        #|Help people join meetings on time, even when clocks change.
        #|Calendar engineering owns [Reminders](reminders.md) and the [roadmap](roadmap.md).
        #|
      ),
    ),
    (
      "kb/reminders.md",
      (
        #|---
        #|type: Component
        #|title: Reminders
        #|product: /product.md
        #|description: Schedule one alert per event.
        #|---
        #|
        #|## Charter
        #|
        #|Send one local notification for [Calendar reminder #42](calendar-reminder.md).
        #|
      ),
    ),
    (
      orbit_intent,
      (
        #|---
        #|type: Product Intent
        #|id: add-calendar-reminder
        #|product_urn: "urn:mc:product:orbit-calendar"
        #|title: "Calendar reminder #42"
        #|description: Notify people ten minutes before an event.
        #|status: Draft
        #|---
        #|
        #|# Calendar reminder #42
        #|
        #|## Purpose
        #|
        #|Help people join an [Orbit Calendar](product.md) meeting on time.
        #|
        #|## Scope
        #|
        #|Show one alert ten minutes before the event. Apply the [reminder policy](reminder-policy.md).
        #|Read the OpenSpec proposal in `openspec/changes/add-calendar-reminder/proposal.md`.
        #|
      ),
    ),
    (
      "kb/reminder-policy.md",
      (
        #|---
        #|type: Decision Record
        #|title: Reminder policy
        #|description: Count back from the instant the event begins.
        #|state: Proposed
        #|---
        #|
        #|# Reminder policy
        #|
        #|For [Calendar reminder #42](calendar-reminder.md), subtract ten minutes in UTC,
        #|then display the result in the local time zone. This avoids nonexistent local times.
        #|Check the [example dates](reminder-example.md) before approving the proposal.
        #|
      ),
    ),
    (
      "kb/reminder-example.md",
      (
        #|---
        #|type: Article
        #|title: Example dates
        #|description: Verify daylight saving time.
        #|---
        #|
        #|# Verify daylight saving time
        #|
        #|Sample evidence for [Calendar reminder #42](calendar-reminder.md).
        #|In New York on 8 March 2026, the clock jumps from 01:59 to 03:00.
        #|A meeting at 03:05 starts at 07:05 UTC. The reminder at 06:55 UTC
        #|appears at 01:55 local time. The elapsed time is ten minutes.
        #|
        #|Sample check passed. See the [reminder policy](reminder-policy.md).
        #|
      ),
    ),
    (
      "kb/roadmap.md",
      (
        #|---
        #|type: Roadmap
        #|title: Orbit Calendar roadmap
        #|description: Deliver reliable reminders.
        #|owner: Calendar engineering
        #|milestones:
        #|  - milestone: /milestone.md
        #|    confidence: high
        #|---
        #|
        #|Start with [reliable reminders](milestone.md).
        #|
      ),
    ),
    (
      "kb/milestone.md",
      (
        #|---
        #|type: Milestone
        #|id: reliable-reminders
        #|title: Reliable reminders
        #|description: "Review and verify Calendar reminder #42."
        #|owner: Calendar engineering
        #|products: [/product.md]
        #|---
        #|
        #|## Conditions
        #|
        #|- Approve the policy for [Calendar reminder #42](calendar-reminder.md).
        #|- Verify the [example dates](reminder-example.md).
        #|
      ),
    ),
    (
      change + "/proposal.md",
      (
        #|# Calendar reminder #42
        #|
        #|## Why
        #|
        #|People miss meetings when a reminder falls in the hour skipped by the local clock.
        #|
        #|## What Changes
        #|
        #|Send one alert ten minutes before the meeting. Follow the [reminder policy](../../../kb/reminder-policy.md).
        #|
        #|## Impact
        #|
        #|Calendar engineering will review the [example dates](../../../kb/reminder-example.md)
        #|for the Reminders component in Orbit Calendar.
        #|
      ),
    ),
    (
      change + "/tasks.md",
      (
        #|## 1. Calendar reminder #42
        #|
        #|- [x] 1.1 Verify daylight saving time with the example dates.
        #|- [ ] 1.2 Review the reminder policy.
        #|- [ ] 1.3 Schedule one alert per event.
        #|
      ),
    ),
    (
      change + "/specs/reminders/spec.md",
      (
        #|## ADDED Requirements
        #|
        #|### Requirement: Calendar reminder
        #|
        #|Orbit Calendar SHALL show one reminder ten minutes before an event.
        #|
        #|#### Scenario: The clock advances
        #|
        #|- **WHEN** a meeting starts at 03:05 in New York on 8 March 2026
        #|- **THEN** the reminder appears at 01:55 local time
        #|
      ),
    ),
    (
      ".mission-control/workflow.toml", "[workflow]\npreset = \"deliver-reminder\"\n",
    ),
    (
      ".mission-control/workflows/deliver-reminder.yaml",
      (
        #|workflow: deliver-reminder
        #|title: Deliver a reminder
        #|description: Calendar engineering reviews Calendar reminder #42 before implementation.
        #|initial: explore
        #|stages:
        #|  - id: explore
        #|    label: Draft
        #|    produces:
        #|      - kind: proposal
        #|  - id: propose
        #|    label: Review
        #|    requires:
        #|      - kind: proposal
        #|    produces:
        #|      - kind: design
        #|  - id: implement
        #|    label: Build
        #|    requires:
        #|      - kind: design
        #|    produces:
        #|      - kind: code
        #|  - id: verify
        #|    label: Verify
        #|    requires:
        #|      - kind: test
        #|transitions:
        #|  - from: explore
        #|    to: propose
        #|  - from: propose
        #|    to: implement
        #|  - from: implement
        #|    to: verify
        #|
      ),
    ),
    (
      ".mission-control/reminder-review.json",
      (
        #|{
        #|  "workflow_owner": "reviewer",
        #|  "directory": {
        #|    "actors": [
        #|      {"id": "author", "display_name": "Sample author", "kind": "human", "active": true},
        #|      {"id": "reviewer", "display_name": "Sample reviewer", "kind": "human", "active": true}
        #|    ],
        #|    "roles": [{"role": "engineer", "actor": "reviewer"}]
        #|  },
        #|  "rules": [{
        #|    "id": "review-policy", "policy_version": "v1", "role": "Accountable",
        #|    "target": {"kind": "role", "id": "engineer"},
        #|    "participation": "any_member", "required_tier": 1,
        #|    "scope": {"artifact_ref": "add-calendar-reminder"}
        #|  }],
        #|  "requests": [{
        #|    "id": "review-42", "artifact_id": "add-calendar-reminder",
        #|    "artifact_title": "Calendar reminder #42", "artifact_kind": "Proposal",
        #|    "artifact_path": "openspec/changes/add-calendar-reminder/proposal.md",
        #|    "revision": "v1", "author": "author", "policy_version": "v1",
        #|    "required_tier": 1, "activity": "review", "linked_component": "/reminders.md",
        #|    "requested_change_summary": "Show one alert ten minutes before a meeting, even across a clock change.",
        #|    "workflow_trail": "Deliver a reminder · Review", "requester": "Sample author",
        #|    "question": "Does the reminder policy cover the example dates?",
        #|    "progress_effect": "Sample review for Calendar engineering."
        #|  }]
        #|}
        #|
      ),
    ),
  ]
}
