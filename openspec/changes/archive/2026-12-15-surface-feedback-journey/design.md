# Design

## Context

People lose their place when they report friction. They need to see their next decision and recheck each outcome on a delivered build. See the [proposal](proposal.md).

## Goals / Non-Goals

Offer Feedback in context and through the palette. Group observations in Process and return personal checks to Today. Teach the process in intrinsic Knowledge. Exercise the five pilot outcomes. A live test dispatch and a claim that the Mando return check passed are out of scope.

## Decisions

### UI-1. Follow the original observation

Start in moonbase Plan and open Feedback without changing the task. Preview the source, subject and material that travels. Save through the shared workbench service. Keep feedback accessible from related work and intents. In Process use a wave filter, stages and a selected record with one next action. Keep operational evidence, trials and adoption reachable.

### UI-2. Preserve the return path

Project accessible personal decisions and checks onto Today. Navigate back to the original work for a delivered build. Preserve evidence of failures and return to the same review. Document five separate observations and rechecks using the [pilot brief](mockups/process-and-factory-feedback.md). Its original hold is superseded by owner dispatch. The Windows reading example is a fixture. Leave real Mando verification pending.

Match the [feedback reference](mockups/improvement-loop.html) faithfully for collection, review, dispatch preview and return checks. Match the [Process reference](mockups/process-workflow.html) faithfully for diagrams. Implement both with native Rabbita and rui controls, semantic theme tokens, all schemes, appearances and contrast modes, keyboard operation, focus recovery and narrow layouts. Preserve spacing and hierarchy. Omit redundant labels and unnecessary copy. Use live data and actions. Exclude demonstration chrome, fixtures and empty stand-ins. The Process reference governs diagrams only. Never ship simulated results or fixed destinations.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A prototype state could be mistaken for evidence | Use service records and show waiting, unavailable and rejected operations honestly. |

## Pilot record

Damian authorized this collection together on 2026-12-15. The [original wording](mockups/process-and-factory-feedback.md) and both linked HTML files are the source evidence. Track delivery, build and each attempt in moonbase-65t. No row is verified by a merge.

| Observation | Intended outcome and change | Individual return check |
| --- | --- | --- |
| F1. Long stage names overlap in Plan | Discover one workflow in Process, move-workflow-to-process | On Mando, open moonbase main in Plan, follow Share a resource, inspect Review in State Machine and BPMN 2.0, read inputs and outputs, then return to the same work. Pending on a delivered build. |
| F2. Repeated labels obscure the task | Teach visual restraint, add-stewardship-reviews | Compare the rendered diagram with the Process reference at narrow and wide widths. Check that counters and headings do not repeat and errors remain discoverable. |
| F3. UI changes need independent scrutiny | Separate UI audit and review, add-stewardship-reviews | A fresh reviewer checks readable stages, keyboard access, themes and contract disclosure against rendered evidence. |
| F4. A matching screen can still strand the user | Sustain product stewardship, add-stewardship-reviews | A different reviewer follows the full Plan round trip and records the owner decision and missing evidence. |
| F5. Feedback is hard to follow across delivery | Connect evidence and each return attempt, track-feedback-outcomes and surface-feedback-journey | Follow a capture to review, authorization, delivery evidence and Today. Fail one check and confirm its linked follow-up preserves the other outcomes. |

## Pilot evidence on 2026-12-15

Damian sent the five observations from Mando to the Mac in one approved handoff. The original wording and attachments remain in this change. The campaign record is moonbase-65t. It records the exact revisions, reviewers, evidence, corrections and remaining checks. No live project service receipt was available for this handoff.

| Item | Change and evidence | Return status |
| --- | --- | --- |
| F1 | In dee6cfff the Plan title and lanes open Workflow. A local Share a resource fixture exposed an unreachable start at high zoom. The corrected diagrams kept the selected work through keyboard inspection and return. | Local regression passed. Damian’s return on moonbase main on Mando still requires a delivered build. |
| F2 | In 435549da the author guidance asks what each visible label helps a person do. The renderer in dee6cfff removes the duplicate stage list and empty counters. The combined Plan, Workflow and palette captures include the feedback action. | Checked on local narrow and wide screens. Real moonbase content still needs a return check. |
| F3 | The UI audit and a separate read-only review of the proposal and implementation found long labels, focus loss and misleading diagram edges. The corrected samples across 36 theme combinations had a minimum text contrast ratio of 5.11 to 1 or better. | Local keyboard and contrast samples passed. Screen reader and forced color results are unknown. |
| F4 | The product audit and a different reviewer traced Plan to Process and back. They found lost context and a failed check that could open unrelated work. Changes dee6cfff and cf07cf09 preserve selection and show when the linked intent is unavailable. | Local return checks passed. Damian retains the product decision on the delivered build. |
| F5 | In d28c4c1b and cf07cf09 an isolated host recorded a manual handoff, a build and a failed check with a linked retry. In fb815770 two readers tested deferral and owner release. A missing receipt stayed unconfirmed on restart. | Local evidence only. No live test dispatch, delivery or verification was recorded for this wave. |

Record the pull request, merge, delivered build, environment and each new attempt against the corresponding item in moonbase-65t. If any check fails, keep its prior evidence and reopen only that outcome.
