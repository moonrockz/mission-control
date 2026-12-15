---
title: Check an outcome after delivery
summary: Follow feedback from the original report to a reviewed intent, an authorized handoff and a return check on a delivered build.
status: proposed
---
# Check an outcome after delivery

You noticed a clipped label while reviewing a workflow. Keep the route back to
that screen with the report. After delivery, repeat the journey on the new
build and record what happened.

Run these commands from a registered project with a [verified host](trigger-authorization.md).
The standalone server has no project authority. Use a new request ID for each
write. Replace the uppercase IDs below with values from the previous report.

## Capture the original report

```text
mission-control improve feedback --request note-1 --target journey:review --context "Plan to Review" --text "The stage label is clipped" --build build-26 --environment desktop --links screenshot-26
mission-control improve overview --format jsonl
```

Use `--target general` when you do not know what needs to change.
Other targets use a prefix and value, such as `component:diagram`.
The prefixes are `project`, `product`, `component`, `capability`, `journey`,
`workflow`, `practice`, `work`, `run`, `step` and `intent`.
A step needs all three IDs, as in `step:parent:deliver:verify`.
Use `--scope PROJECT_URN` for a subject in another project.

Only include permitted references in `--links`. Use commas between references.
The server records the time and verified identity. Read `report.feedback`
in the JSONL output. Find the `Observation` with your original words and
copy its `id`.

## Review one revision

```text
mission-control improve suggest --request claim-1 --evidence OBSERVATION --claim "Read the whole stage name"
mission-control improve assign-feedback --request take-1 --item LEARNING --responsible me
mission-control improve group-feedback --request group-1 --wave December --evidence OBSERVATION --learnings LEARNING
mission-control improve accept --request decision-1 --learning LEARNING
mission-control improve link-intent --request link-1 --learning LEARNING --intent improve-review
```

Use the `Claim` ID for `LEARNING`. A feedback wave groups records for review.
It creates no campaign or delivery work. You can skip the grouping step.

A person can also use `defer`, `dismiss`, `refine` or `combine`. Review a new
revision before linking it. Link the accepted claim to each applicable
intent, using a work item key or a portable intent URI. Create any new intent
in the project's usual planning flow first. Several claims can cite the same
report or link to the same intent. Use a [workflow trial](workflow-trials.md)
only when evaluating a workflow change.

## Inspect what will travel

Use the ID printed beside **Outcome** (`IntentLink` in JSONL) for `OUTCOMES`.
Separate multiple IDs with commas. As the project owner, check the exact claim revisions, intents, destination, attachments and
return steps in the preview. Only selected attachment references travel.

```text
mission-control improve preview-handoff --outcomes OUTCOMES --destination product-team --attachments screenshot-26 --steps "Open Review and read the stage label"
mission-control improve authorize-handoff --request approval-1 --preview PREVIEW
mission-control improve history --lookup approval-1
```

Authorization can send the packet when a provider is installed. Preview
again after a restart or a revision change. A preview grants no permission
to merge, run a trial or promote a workflow.

| Feedback handoff state | What to do |
| --- | --- |
| Prepared | No provider sent the packet. Use the reviewed details for a manual handoff. |
| Unconfirmed | Check the destination before taking any further action. Record the real receipt. A retry cannot send a second packet. |
| Confirmed | Inspect the linked thread, pull request or merge. Wait for a build. |
| Delivered | Return to the original journey on the recorded build. |

## Record evidence and check each outcome

The owner records external facts separately. For a build that delivers one
outcome in a shared packet, include `--outcome OUTCOME`. Omit it only when
the host can confirm the build covers the entire packet. Use `thread`, `pr`, `merge` or
`build` as the kind. Only a build takes a revision. Use the handoff ID from
the report and a reference that the host can confirm for that handoff.

```text
mission-control improve record-delivery --request delivery-1 --handoff HANDOFF --kind build --reference build-27 --revision commit-27
mission-control improve assign-feedback --request take-2 --item OUTCOME --responsible me
mission-control improve check-outcome --request check-1 --outcome OUTCOME --build build-27 --revision commit-27 --environment desktop --result fail --evidence screenshot-27
```

Use one `IntentLink` ID for `OUTCOME`. Only the person who took responsibility
can record the check. Use `--responsible none` to release it. A person with
read access alone has no personal action.

A failure reopens that outcome. Follow its learning back to the original
journey. After another check, use a fresh request ID, the current build,
the new evidence and `--previous ATTEMPT` with the last attempt ID.
Use `--result pass` when the outcome holds. Both attempts remain in history.

## Configure agent and host access

The workspace tool `contribute_feedback` takes `request`, `target`, `text` and
the optional capture fields above. It requires write access. The server
uses the verified non-person worker and returns only the observation ID.
An agent cannot accept a claim or authorize a handoff through this tool.

Register [evidence permissions](improvement-evidence.md) for the project,
exact source and subject, and each supporting reference. Use `Agent` as the
worker source. For a remote subject, register source grants in both projects.
For intent links, grant read and review on the relevant project and intent.

The owner needs `improvement.dispatch` on the project, destination, linked
intents and their projects, attachments and delivery references. Checkers need
`improvement.review` on the project and check evidence. Keep read access to
all linked records. Configure `evidence_available` for references and
`ImprovementPorts.delivery_proof` to confirm the exact handoff and external
fact, including the build revision. Both lookups run under the journal lock
and must use local snapshots. With no proof the server refuses the record.
A `FeedbackProvider` declares which project and destination pairs it supports.
The server checks that capability during preview and again before sending.
Unsupported destinations use a manual packet. If access changes before
the provider starts, preview again. After a send with an uncertain result,
check the destination before any further action.
