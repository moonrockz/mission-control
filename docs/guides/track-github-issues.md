---
title: Track a GitHub issue through delivery
summary: Save an issue locally, choose what enters a product bundle, and follow the selected Ready revision to its merge and verification evidence.
order: 15
---

# Track a GitHub issue through delivery

A maintainer reports a missing calendar reminder. Nobody owns the issue yet.
You can save it in Mission Control, then decide whether it warrants a product
change. GitHub stays read-only throughout this walkthrough.

Start in a [registered checkout](project-commands.md) with one workspace.
Sign in to GitHub CLI with read access to the repository. Replace the
example URL with an issue you can read. If you already have a proposal,
start with `work plan`. To start in the knowledge base instead,
[inspect and save the report](#inspect-and-save-the-report).

## Start with an OpenSpec proposal

In **Today** or **Plan**, choose **Track issue**, check the workspace
and paste the GitHub URL. Choose **Inspect issue**, then **Track & continue**
for a proposal. You can also start in the terminal.

```shell
mission-control work plan https://github.com/example/calendar/issues/42
```

Check the workspace, issue title and source. Choose **Track only** to
save the observation privately or **Track and continue** to plan the work.
Use the number beside a choice or type its name. At a confirmation,
type `yes` to proceed. Enter declines.

![Plan showing an editable OpenSpec proposal for the Calendar issue before creating the change](/assets/screenshots/issue-planning.png)

1. Choose **New change** and enter a slug such as `fix-reminders`. Edit
   **Why**, **What changes**, examples and questions. If the proposal
   exists, choose **Link existing** and select it from the workspace instead.
2. Check the file preview and confirm. Linking keeps the original files.
   If the destination is occupied, inspect it before choosing another slug.
3. Choose **Import to Knowledge** and a writable bundle. Compare **Purpose**
   and **Scope** with the proposal. Enter a producer reference such as
   `pm:maya`. Preview and confirm the linked Draft.
4. Record the Draft revision for review. In Plan, choose **Preview handoff
   review**, then **Request handoff review**. After review, choose **Preview
   Ready status** and **Mark Ready**. In the terminal, choose **Request
   handoff review**, then **Mark reviewed Draft Ready** after review.
5. Record the new revision. In Plan choose **Review Ready revision**, then
   **Request handoff review**. In the terminal, choose **Request handoff
   review** again. Review the Ready revision before continuing.
6. Enter the review reference and required check names separated by commas.
   In Plan, choose **Preview handoff**, check the revision and checks, then
   **Confirm handoff**. In the terminal, start with **Hand off the reviewed
   revision**. This uses the linked change. Continue at
   [Verify the merged change](#verify-the-merged-change).

## Recover an interrupted change

If creation stops partway through, choose **Retry proposal** and **Preview
retry** in Plan or **Retry interrupted proposal** in the terminal.
Enter the same content and review the preview again.

If the proposal changes, choose **Compare versions**. Check exclusions
before accepting a wider scope. Enter defers the decision.
**Reconcile** lets you edit the new Draft and review it again.
If the source changes while you edit in the terminal, choose **Refresh comparison**.
Compare your unsaved text with the current source before keeping it.

## Ask for help with one decision

You can complete every step manually. When you choose assistance, check
the listed sources. Leave the optional excerpt out for a title-only proposal
request. Keep private details out of temporary text.

| Choice | What happens |
| --- | --- |
| **Find related work** | Compare the selected proposal before deciding whether to link it. |
| **Draft with AI** | Keep, edit or omit each suggestion. Answer a scope question to see its effect or leave it open. |
| **Check scope** | Compare suggested Purpose and Scope with the proposal before import. |
| **Explain changes** | Inspect a disagreement before deciding whether to reconcile. |
| **What needs me?** | Check the next action against the underlying records. |
| **Explain checks** | Identify missing evidence. Only the recorded results establish verification. |

Configure Claude Code separately in the same Mission Control instance.

```shell
mission-control config claude
```

Review [your account default and any assistance override](assist-setup.md#choose-your-claude-code-connection).
Setup and issue planning share a connection. To change just these two
activities, choose **Use a different connection for assistance**. Type
`save` to confirm or press Enter to cancel. If the connection is
unavailable, continue manually or reopen configuration in a second terminal.

For a [guided handoff](assist-setup.md#review-a-guided-handoff), type `yes` to reveal the request.
Review the request, run it yourself in Claude Code and paste only the
one-line JSON response. If the sources or permissions changed, reopen
assistance. Check the evidence, select the edits you want and review the
unsaved draft. Saving still needs a separate confirmation.

## Return to a saved issue

```shell
mission-control work plan
mission-control work plan WORK_ID
```

The first command lists configured GitHub issue assignments and saved
issues in your workspace. The second opens one work item directly.
Choose **Follow privately on Today** to see it under Following.
An assignment takes precedence. **Stop following** keeps the links and
any assignment. Tracking by itself leaves Today unchanged.

![A privately followed Calendar issue selected in Today with its linked Knowledge Draft](/assets/screenshots/issue-today.png)

## Inspect and save the report

```shell
url=https://github.com/example/calendar/issues/42
mission-control work inspect "$url"
```

Check the title, state and link. Copy the **GitHub ID** from the response
into the next command in place of `ISSUE_ID`. This opaque ID differs from
the issue number. Mission Control checks it again before saving.

```shell
mission-control work track "$url" --expect ISSUE_ID
mission-control work list
```

**You can stop here.** The work item lives in your instance outside the
checkout. Tracking leaves Today, assignments, the workflow ledger and
live runs unchanged. If you lose the reply, repeat the same command or use
`work list` offline. If the identity changed, inspect again.

Copy the **work item** ID in place of `WORK_ID`.

```shell
item=WORK_ID
mission-control work show "$item" --format jsonl
```

The `work.item` record includes the last observation time in Unix
milliseconds. List and show use the saved issue snapshot. Track again to
refresh it. Use `--workspace PROJECT/WORKSPACE` to select another workspace
and `--instance NAME` to select a separate installation.

## Review what goes into the product bundle

Choose an existing writable local bundle. This example uses
`kb/calendar`. Preview the document and destination before writing.

```shell
mission-control work promote "$item" --bundle kb/calendar \
  --slug fix-reminders --producer pm:maya \
  --rationale "Recover missed reminders"
```

The Draft contains the reviewed title, rationale and source URL. Issue
bodies and comments stay out. If the title exceeds 160 characters, supply
`--title "Missing calendar reminders"` and preview again. Keep the same
arguments when applying that preview.

```shell
mission-control work promote "$item" --bundle kb/calendar \
  --slug fix-reminders --producer pm:maya \
  --rationale "Recover missed reminders" --apply --plan-digest DIGEST
```

Replace `DIGEST` with the returned digest. Copy the **discovery** ID
from the result. If the command stops halfway, retry with the same arguments.
Use `ledger show DISCOVERY_ID` to check progress. Inspect any conflicting
file before deciding what to keep. A retry preserves edits to a completed Draft.

## Hand off the reviewed revision

Use the [workflow ledger](workflow-ledger.md) to record each refinement.
Keep the document path, product identity and intent ID unchanged.

```shell
discovery=DISCOVERY_ID
doc=kb/calendar/fix-reminders.md
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Initial reminder Draft"
```

Add the reminder scope to the document and save it. Record revision 2.

```shell
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Specify which events get reminders"
```

After review, satisfy the workspace gate and set `status: Ready` in the
document. Record revision 3. Replace `review:calendar` with the reference
to your actual review. A reference cannot bypass an active gate.

```shell
mission-control ledger revise "$discovery" --source "$doc" \
  --producer pm:maya --rationale "Ready for delivery"
mission-control ledger handoff "$discovery" --revision 3 \
  --producer pm:maya --rationale "Ready for delivery" --evidence review:calendar
mission-control work materialize "$item" --revision 3 --slug fix-reminders \
  --capability calendar/reminders --require-check test
```

Check `openspec/changes/fix-reminders/` and copy the reported **stream** ID.
Repeat `--require-check` for each additional check. A lost acknowledgement
can be recovered by repeating the same materialization command. If the files
changed, inspect the conflict before proceeding. A later revision 4 leaves
the original delivery bound to revision 3.

## Verify the merged change

Open the reserved [factory stream](factory-ledger.md) in this checkout.
Use the same change slug and required checks. Replace `STREAM_ID` with the
stream ID and `main` with your base branch.

```shell
stream=STREAM_ID
mission-control-tools factory open "$stream" --storage local --base-branch main \
  --openspec-change fix-reminders --require-check test
```

Deliver the change through your normal review and merge process. In the
same workspace, check out the actual merged commit with a clean tree.
Run the required checks and record their real outcomes **before closing**
the stream. This example records a passing test only if the command succeeds.

```shell
merge=$(git rev-parse HEAD)
mise run test &&
  mission-control-tools factory record-evidence "$stream" --storage local \
    --evidence-id ev-test --check test --kind behavioral --revision "$merge" \
    --outcome passed --command "mise run test"
```

After recording every result, close the stream and return to the issue.

```shell
mission-control-tools factory close "$stream" --storage local --merged "$merge"
mission-control work show "$item"
```

| Result | What to check |
| --- | --- |
| Merged and verified | Each required check has fresh passing evidence for the exact merge. The GitHub issue can still be open. |
| Merged and failed | Inspect the named check, evidence ID and tested revision. |
| Merged and unknown | Check the checkout, full commit ID and evidence. A closed stream cannot accept missing evidence. |
| Published and unknown | Check the reserved ID, opening slug and checks in this workspace’s local `.dev/factory` store. |

A different checkout or a dirty tree can leave verification unknown while
the recorded merge remains visible. GitHub closure alone never proves delivery.

## Next steps

See [Today](home.md) for personal assignments and [Intent sync](intent-sync.md)
for comparing proposals with product documents.
