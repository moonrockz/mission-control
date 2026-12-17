---
title: Set up a repository and explore Orbit Calendar
summary: Follow reminder #42 through all eight perspectives, then reset or leave your local demo.
order: 3
---
# Set up a repository and explore Orbit Calendar

A meeting starts at 03:05 on the day the clocks go forward. When should
a ten-minute reminder appear? Use the Orbit Calendar demo to check the
answer and find the evidence a reviewer needs.

```mermaid
flowchart LR
  Issue["Issue #42"] --> Change["OpenSpec proposal"]
  Change --> Policy["Reminder policy"]
  Policy --> Check["Example dates"]
  Check --> Review["Review on Today"]
```

## Choose a repository on Today

Use **New repository** to explore Orbit Calendar or
choose **Starter repository** for your own work. Both create local Git
repositories. A starter has no sample activity or remote.

![New repository with the Orbit Calendar demo selected and the clean starter beside it](/assets/screenshots/repository-new.png)

For an existing checkout, choose **Set up existing repository** or open
[Tracked activity](home.md#tracked-activity), expand a project and choose
**Set up project**. Check the selected workspace.
Choose **Guided setup** to inspect the checkout, or **Demo copy** for a
separate example that leaves your checkout alone.

Review the detected configuration and links. Choose the additions you
want, then select **Review setup**. Check the full path, what stays and
what will be added. **Back** lets you change the selection. **Cancel**
leaves your files and registrations alone.

Choose **Apply setup** to confirm. If the review is stale or a file
conflicts, check the path and review again. Setup preserves existing
work, including staged edits. You can [resume a partial setup](project-commands.md#recover-reset-or-exit)
in the terminal.

## Create a local demo

You need Git and Mission Control. No account or remote repository is required.

1. Run `mission-control web`. If the welcome checklist opens, choose
   **Finish later** to reach **Today**.
2. Choose **New repository**, enter an unused name, and select
   **Demo repository**.
3. Choose **Review setup**. Check the local destination and the sample
   files, then choose **Apply setup**.

Look for **Orbit Calendar · Local demo** on Home. The issue, review,
delivery progress and agent conversations are simulated. The repository
and its documents are real local files. The example does not contact
GitHub, start an agent or send a notification. Exit the demo before
changing your profile or teams in **Account**.

![Today with the Orbit Calendar demo, the assigned review for reminder 42 and its linked work](/assets/screenshots/repository-today.png)

> [!TIP]
> To start from a project you already have, select **Set up project** and
> **Demo copy**. You get a separate Orbit example. Your files, Git history,
> settings and credentials stay in the original project.

## Find the work and its owner

| Open | What to check |
| --- | --- |
| **Home** (`1`) | On **Today**, find the review for **Calendar reminder #42**. Look for the related policy and example dates. |
| **Linked Data** (`6`) | Open **Orbit Calendar**. Find **Reminders** and the **Reliable reminders** milestone on the roadmap. |
| **People** (`8`) | Find **Calendar engineering**, the sample author and the reviewer. |
| **Intents** (`2`) | Open `add-calendar-reminder`. Check the proposal and the requirement for one alert ten minutes before the event. |

## Check the reminder

On **Today**, select **Review calendar reminder #42**. In the details,
open **OpenSpec**, then **Open in Knowledge** to see the product intent.
Choose **Delivery evidence** and look for **Verify daylight saving time**.
Select **Today** to return to the issue and **Open sample review**.

![Delivery evidence for reminder 42 shows the sample check and the document with the example dates](/assets/screenshots/repository-evidence.png)

In **Knowledge** (`5`), open **Reminder policy** and **Example dates**.
The policy says to subtract ten minutes in UTC, then convert to local time.

On 8 March 2026 in New York, the clock jumps from 01:59 to 03:00.
The meeting at 03:05 starts at 07:05 UTC. Subtract ten minutes and you get
06:55 UTC, or **01:55 in New York**. The reminder is ten minutes early,
even though the clock faces are an hour and ten minutes apart.

1. In **Agents** (`3`), read **Draft reminder acceptance criteria**.
   Compare the sample suggestion with your result.
2. In **Processes** (`7`), find the **Deliver a reminder** workflow.
   Inspect the stages and the evidence they call for.
3. In **Delivery** (`4`), look for the change under **Build**. One of
   three tasks is complete. The review is for the proposal. Return to
   **Home** and find the request under **My reviews**.

You can inspect the evidence without publishing a review. Sending a real
response, starting automation and asking a live provider require a project
outside the demo with the appropriate permissions.

## Reset or leave

On **Today**, choose **Reset demo** and check both paths before you
confirm. Mission Control creates a fresh example with a new project ID.
Your previous files stay at the old path. Find the same issue and check
the example dates again.

Choose **Exit demo** and **Confirm exit** to remove the demo from the
project list. The files stay on disk. If setup stops partway through,
keep the folder and use another name for a new demo.

## Next steps

Choose **Starter repository** for a clean project without sample work.
You can also [review an existing checkout in the terminal](project-commands.md#review-a-repository-before-setup)
or [resume the setup checklist](home.md#set-up-from-home).
