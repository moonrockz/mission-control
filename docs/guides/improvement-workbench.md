---
title: Try an improvement and review the results
summary: Follow repeated check requests from a report to a time-limited trial, then choose which runs adopt the change.
status: proposed
---
# Try an improvement and review the results

A check runs after every small edit. Would a five-minute cooldown
reduce duplicate requests? Start with **Home → Today** or press **7**
and choose **Improvements** in **Processes**. For a trial, open
**Evidence and trials**.

You need a server with a [verified session](trigger-authorization.md).
The host supplies access to the project and any agent, issue tracker
or review provider. A standalone server without that setup reports
that access is unavailable.

## Follow feedback to a delivered build

1. Choose **Add feedback** in the toolbar or command palette. Describe
   what happened. Edit **Where you noticed it** if needed. The subject
   can be different from the screen you used. Leave **About** on
   **General feedback** when you don’t know who owns the change.
2. Check **Save in**, the build, environment and references before you
   save. For a subject in another project, select **Affected project**.
   Saving returns you to the same task. To find the observation,
   open **Processes → Improvements**. From a product or change inspector,
   **Related feedback** takes you to a linked record.
3. Under **Collect**, choose **Review feedback**, select the supporting
   observations and propose the outcome you want. **Add to wave** groups
   related work. The wave selector narrows the list without changing
   anyone’s decision.

![A reviewer compares the desired outcome with the original report](feedback-review.png)

4. Under **Review**, refine or combine claims, defer a decision, dismiss
   a claim or accept the exact revision. Use **Assign to me** to take
   responsibility for the review. To follow a product change, link an
   accepted outcome to an intent. Create the intent first if needed.
   On the linked outcome, choose **Assign to me → Confirm assignment**
   if you’ll check the delivered build.
5. Under **Dispatch**, choose **Preview dispatch**. Check each intended
   outcome, destination, attachment reference and return step. Only an
   authorized owner can confirm. A **manual handoff** still needs you
   to send the packet. If a receipt is missing, check the destination
   before retrying. If the server refuses a preview, choose **Refresh**,
   correct the draft and preview it again.
6. Open **Record delivery** to add evidence the host can verify.
   A thread, pull request or merge records progress. A delivered build
   with its revision lets the responsible person check the outcome.
   Use **Build coverage** to identify the one outcome the build covers
   or include the whole handoff if it delivers every outcome.

## Check one result at a time

Open **Home → Today** and choose **Verify build**. Read the original
observation and steps. Choose **Open intent in Plan**, try the task
and choose **Return to feedback**.

- If the task worked, choose **Mark verified**. Enter the environment
  and evidence, then choose **Confirm verification**.
- If it failed, choose **Still an issue**. Enter the environment and
  evidence, then choose **Reopen with evidence**. The attempt stays in
  **History** and **Recheck issue** returns you to that same outcome.

If you lose a reply, open **Check earlier submissions** and look up the
request before sending it again. If no check appears on Today, check the
assignment under **Verify**, the delivered revision and your access.

For the shared records, permissions and command examples, see
[Check an outcome after delivery](feedback-outcomes.md).

## Find the next decision

**Your improvement work** lists your decisions and return checks.
**Waiting on others** shows who can move the work forward.
Choose a decision to see the plan, measure and accepted learning
revisions. From a participating run, open **Improvements** in its
timeline to see its settings and deadline.

![Today shows a plan that needs its owner's decision](improvements-home.png)

## Review the claim

1. In **Evidence and trials**, choose **Add feedback**. Enter `work:task-1`, `product:editor`,
   `run:parent` or `step:parent:deliver:verify`. Describe the repeated
   checks and add supporting references if you have them.
2. Use **Group evidence** to write a claim, **Ask an agent** to
   suggest one, or **Detect repeated failures** to set a minimum
   count and time window. Check the cited IDs against **Evidence**.
3. Refine, merge or dismiss proposals. Choose **Accept learning**
   for the revision you want to use. Only a person can accept it.

## Choose where the plan runs

Use **Draft a plan** to describe the change and how to measure it.
You can also ask an agent to draft from selected accepted revisions.

- For a child plan, enter `run:parent` while the parent is in the
  **Improve** stage. Replace `parent` with its run ID.
- For an independent plan, use a work item or product as the target.
- To automate drafting, go **Back to rules**, choose **New rule**
  and select **Draft an improvement plan**. Pick the target, accepted
  revisions, change and measure. The trigger stops at a draft.

![A work item plan awaiting trial review and a child draft in Processes → Improvements](improvements-plans.png)

## Try a five-minute cooldown

1. Choose **Send for trial decision** on the draft.
2. Choose **Preview trial**. Select runs A and B. Leave C out.
   Supply the complete replacement rule and start and end times in
   Unix milliseconds. The preview shows the times in UTC.
3. Check the original and proposed rules, participants, duration and
   baseline. Only the owner can choose **Approve trial**. Preview
   again after an edit, restart or change to a selected run.
4. Compare requests per active hour and completed checks. A missing
   rate can mean no check finished during that period.

**Cancel trial** restores the previous settings for remaining
participants. Expiry does the same automatically. Check which actions
were suppressed and which were already running. To close an issue,
review that specific effect, authorize closure, then dispatch it.
See [trial results and rollback](workflow-trials.md).

## Make the change permanent

Choose **Preview promotion**. Compare the source change, trial results
and automatic candidates. After **Approve promotion**, choose
**Prepare change for review**. Follow the repository's review process.

Once the reviewed merge reaches your workspace, choose **Check merge
and resume**. Matching participants can move automatically. Check each
result. For C, use **Preview selective adoption** and confirm only the
runs you selected. A skipped run keeps its settings. If its revision
changed, preview again. See [promotion and adoption](workflow-promotion.md).

## Use the command line

Run these commands in the registered project folder. Use a fresh
request ID for each write.

```text
mission-control improve --help
mission-control improve feedback --request note --target work:task-1 --text Repeated-checks
mission-control improve overview --format jsonl
mission-control improve history --lookup note
```

The JSONL record is `improvement.report` version `0.1.0`.
Use the evidence ID from `report.rows` with `assist --evidence`.
Review the result before using `accept --learning`. For approval,
pass the exact `report.preview` value to `approve-trial --preview`,
`approve-promotion --preview` or `adopt --preview`.

If a reply is lost, look up the original request. An unconfirmed
request may have taken effect. Check the current results and provider
history before issuing another write. If access changes, refresh the
view and ask the project owner to check your permissions.
