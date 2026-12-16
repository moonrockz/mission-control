# Design

## Context

A report can concern a different product from the place where a person saw the problem. A merged change alone cannot prove the experience improved. See the [proposal](proposal.md).

## Goals / Non-Goals

Extend improvement evidence and revision decisions. Link subjects, intents and voluntary feedback waves. Preview and authorize handoff, track delivery evidence, and preserve every return check. Share one service across the CLI, application and agent paths. New remote execution providers, automatic merges and changes to trial authority are out of scope.

## Decisions

### FB-1. Follow the original observation

Keep Improvement observation as the immutable occurrence, with separate context, subject, author, build, environment and permitted references. Reuse Learning and Learning revision for the claim and decision. A feedback handoff is the authorized packet of outcomes, destination, attachments and verification steps. It can be prepared without a dispatch receipt. A feedback wave is a collection independent of landing waves and squash waves. Retain Improvement plan for a workflow trial. Link many observations and accepted outcomes to ordinary intents. Keep product intent handoff and delivery evidence compatible with the existing workflow ledger.

### FB-2. Preserve the return path

Extend the project service and journal with typed, replayable records and stable request identities. Preserve older records. Recheck access to every linked source on read and write. Fail closed across inaccessible projects. Require a human decision on the exact preview. Bind authorization to the selected revisions, intent, destination, attachments and check steps. Without a capable provider, prepare an explicit handoff and wait for a real receipt. Keep uncertain receipts pending for manual reconciliation. Assign each action to a verified person and filter by current access. Track thread, PR, merge and build separately. A build fact covers either the full packet or one named linked outcome. Require the host to confirm that exact coverage and retain separate revisions for siblings. Preserve failed and successful attempts individually. Reject stale, duplicate or conflicting writes safely.

Match the [feedback reference](mockups/improvement-loop.html) faithfully for collection, review, dispatch preview and return checks. Match the [Process reference](mockups/process-workflow.html) faithfully for diagrams. Implement both with native Rabbita and rui controls, semantic theme tokens, all schemes, appearances and contrast modes, keyboard operation, focus recovery and narrow layouts. Preserve spacing and hierarchy. Omit redundant labels and unnecessary copy. Use live data and actions. Exclude demonstration chrome, fixtures and empty stand-ins. The Process reference governs diagrams only. Never ship simulated results or fixed destinations.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A batch could grant excess authority or mask a failed check | Test revision changes, revoked access, retries, restart and mixed outcomes. |
