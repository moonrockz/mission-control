---
type: Design
title: Explain a delivery across products
description: Let a product owner, contributor and release owner follow one outcome through planning, review and publication.
owner: Mission Control maintainers
---

# Explain a delivery across products

**Design direction.** Delivery belongs to products and suites. Start with
the [existing Review decision](/decisions/0023-review-is-a-view-of-delivery.md).
The following views and checks describe proposed behavior.

## A product owner asks whether a download is ready

Begin with the journey and its conditions. Follow one condition from the
product decision through the engineering handoff, PR, integrated revision,
target artifact and observed installation. Keep the suite outcome distinct
from member-product outcomes. A missing link should name the gap and the
person who can investigate.

**D1 · Delivery maintainers.** Use a recorded example first. A Linux
download works, WebKit failed and macOS has no runner. Show the digest,
toolchain, tasks selected, evidence reused, unknowns and authority for
any exception. Let the reader move from summary to attempt and back.
Make the same information available to reports and accessible without AI.

- For a fixed Jenkins job, credit Jenkins with its choices. Show which
  actions Mission Control may request, which are external and which are
  observation only. An unavailable action should explain the boundary.
- Show who is responsible, accountable, consulted and informed at the
  handoff. A sole maintainer may fill several roles. Enforce delegated
  authority and applicable separation of duties at the time of action.
- Keep readiness, confidence, decision, waiver and actual availability
  separate. Explain data freshness, inputs, missing checks and policy
  revision. A suite can have its own approval in addition to product ones.

**Acceptance.** A reader can distinguish a failed check from a waived one
and an unavailable runner from a test timeout. The reviewer can identify
who authorized publication and why a green product alone leaves the suite
outcome open. Replaying a report cannot execute an action.

## A contributor asks how to divide a change

**D2 · Planning maintainers.** Compare one combined PR with independent,
stacked and sequenced changes against the same baseline. Include a
generated web bundle, a related API change and an independent guide.
Explain which intermediate states build, how dependencies affect review
and which results from [trunk verification](/plans/trunk-verification.md)
would remain usable. Keep generated line count and reviewable line count
visible separately. Generated files still require provenance.

Allow project policy to distinguish hard limits from advice on files,
lines, components, reviewer time and sensitive work. Suggest a split or
combination when it improves review, cost or risk. Show trade-offs,
missing evidence and confidence per dimension. A user must be able to
edit the plan without AI. Never rewrite branches or spend speculative
runner time just to display a recommendation.

**Acceptance.** Demonstrate one safe split, one combination that removes
repeated work, and a tempting split that fails at an intermediate commit.
A required limit still applies when another option scores higher. A team
can add a measure, threshold and report without changing the application.

## A reviewer asks what the grade means

**D3 · Knowledge and scoring maintainers.** Start from the
[suite rubric design](https://github.com/moonrockz/mission-control-suite/blob/feat/trace-suite-requirements/kb/designs/rubrics.md).
Compose a PRD assessment from requirement quality, clarity, traceability
and link integrity. Trace each deduction to a rule, subject, location,
revision and dictionary meaning. Default to the largest weighted penalty
for a confirmed shared finding. Preserve the contributing assessments.
A suggested duplicate remains separate until confirmed by policy or review.

**Acceptance.** Compare a GitHub account with a bank account in one
document. A resolving link can still identify the wrong concept. Count a
broken target once, show how it affects other checks, and distinguish
missing evidence from a passing result. Reassess a saved review after the
definition changes. A high document score does not prove fulfillment.
