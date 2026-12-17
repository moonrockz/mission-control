---
title: Review a workflow trigger
summary: Find a rule, prepare a file change and decide whether an active run should adopt it.
status: proposed
---
# Review a workflow trigger

Press **7** or choose **Processes**, then select **Automation**. Choose a project
and workspace in the sidebar. The page lists the rules pinned to runs you
can inspect.

This preview needs a server with a verified trigger session. If the server
reports that access is unavailable, you can still draft a rule. Comparing,
saving or changing a run needs server access.

Choose **Workflow** to [inspect a stage](workflows-and-scoring.md#inspect-a-stage-in-processes).
Return to **Automation** to continue an unsaved rule. Choose **Improvements** to [review evidence or try a workflow
change](improvement-workbench.md). To create a draft from a rule,
choose **Draft an improvement plan** as the action.

## Read the rule list

Each row names the event, policy, run and revision. **Access** lists what
you can do with that rule. The server checks again when you confirm a
change. If you see **History restricted**, ask the project owner for audit
access.

![The review rule shows its event, declared and effective policies, access and last result.](automation-overview.png)

**Watching** means the observer reported a successful check. **Observation
unconfirmed** means the server has no recent report. Check the folder
permission or connection before relying on the rule. **Next due** appears
when the observer knows the next time. Times on this list use UTC.

## Check a new report

Suppose a tool writes JSON reports to a folder outside the project. Ask
the project owner for the approved folder name and the name of the check.

1. Choose **New rule**. Enter the workflow file, workflow name and rule ID.
   For example, use `.mission-control/workflows/delivery.yaml`,
   `delivery` and `check-report`.
2. Under **When**, choose **File changes**. Enter the approved root
   `reports` and the pattern `**/*.json`. Put each pattern on its own line.
3. Keep `added, modified` and enter `2s` in **Wait for writes to settle**.
4. Under **Then**, choose **Run a check**. Enter the registered check name
   and choose **Ask for approval**.
5. Choose **Compare changes**. Check the file, the proposed text and
   the effective rule after inheritance. Choose **Save for future runs**.

![A file trigger watches JSON reports and asks for approval before running the verify-report check.](automation-editor.png)

A file change carries no permission to run the check or share the report.
If someone changes the workflow while you review it, keep your draft and
compare again. Check the new difference before you save.

## Review a branch budget

Choose **Budget exceeded**, select **Commits** and choose **Enlist an
agent**. Use the role `delivery-manager`. Add a run health condition of
**Off plan** if the rule should apply only to those runs.

For an active rule, **Simulate current event** shows how the current
observation matches the rule and which permissions are missing. A simulation
creates no request. To test a report path, choose **File added** under
**Test a sample**, enter the root and relative path, then choose **Simulate sample**.
Check both the event match and the conditions.

## Answer a question from Home

Look under **Action items**. In this example the sixth commit puts the run
over its budget. The warning and the question “Split the work?” each count
once.

![Home shows two action items for the budget run, an Off plan warning and a question for the owner.](automation-home.png)

Select the question and choose **Review** in the detail panel.
Enter **Your response**, choose
**Review response** and confirm. The question leaves Home. The warning
stays while the run is over budget.

Select the warning and choose **Show in Delivery** to open the run. Check the
response in its history. Expand **Execution details** to compare the event,
actor, policy decision and input and output references. These references
let you match records without opening private files. Choose **Open artifact**
to read a document when the server permits access and the current workspace
has the matching reading packet. **Inspect rule** opens the rule in Automation.

![Delivery shows one answered request, the response “Split the change” and the Inspect rule button.](automation-history.png)

## Change a run already in progress

Saving a rule leaves active runs on their pinned revisions. To change one,
select its rule, check the run ID and enter the saved revision. Choose
**Review impact**. Check which requests will become obsolete and which
actions are already underway. Confirm adoption only for the intended run.

![The Saved revision field and Review impact button apply to the selected run.](automation-adopt.png)

**Pause all revisions** affects the same rule across runs of the workflow.
Work already dispatched can finish. Resuming does not replay every missed
event.

For a grant, review the revision and expiry before confirming. Keep the
reference for revocation. During this session, open the same project, run
and rule revision and choose **Use grant** to fill in the reference. Choose
**Review revocation** and confirm. The server checks current authority
again before dispatch.
