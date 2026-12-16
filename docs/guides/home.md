---
title: Home, Today and My reviews
summary: Choose a persona, inspect an assignment, check active runs and respond to a review request.
order: 2
---
# Home, Today and My reviews

Press `1` or select **Home** in the left strip. The address ends in
`#/home`. Use **Today** to choose your next action and **My reviews** to
see who needs a response. Home remembers your open project and workspace
when you return to **Delivery**.

For a trial decision, look under **Your improvement work** or
**Waiting on others**. Choose a plan to [review its evidence and
compare the results](improvement-workbench.md).

![Today in the Engineer persona with the project scope, health summary, selected assignment and linked resources](/assets/screenshots/home-today.png)

## Set up from Home

When you first open Home in a new instance, setup opens automatically.
A link to a project still takes you there. If you already use Mission Control,
open the checklist from **Today**. You can start without a repository.
Choose **Skip for now** to move past a question or **Finish later** to return
to Today. **Resume setup** keeps your saved choices. Select any checklist
entry to revisit it. On a small screen, use **Setup step**.

![Welcome screen with GitHub verification and the option to skip setup](/assets/screenshots/first-use.png)

![The Home setup checklist beside the seven personas and the live preview of Today for an Engineer](/assets/screenshots/guided-setup.png)

| Step | What it makes available | Where it stays |
| --- | --- | --- |
| My profile | [Connect your GitHub login](#connect-your-own-account) to your Individual | Account in this instance |
| My teams | Review the teams you belong to | Config DB in this instance |
| Default persona | Preview the question and priorities on Today before saving | Your personal settings in this instance |
| Repository | Browse documents in Knowledge and changes in Intent | The project list on this computer |
| Skills & factory | Install shared factory skills, agent wrappers, a language profile, an optional OpenSpec schema and `.gitattributes` LF rules | Managed files and lock files in the checkout after review |
| Product catalog | [Link or create a product](products.md#connect-products-and-people) | Links stay in Config DB. New product documents go in the checkout after review. |
| People & teams | [Find owners and team members](people.md) | Config DB in this instance |

![Skills and factory setup screen for the moonbase repository showing the 7-step setup checklist and agent tool selection](/assets/screenshots/setup-skills-factory.png)

A **perspective** groups information and actions for a kind of work. Home
helps you choose what to do next. Knowledge helps you understand project
documents. A **persona** sets priorities within a perspective. You can switch
personas without changing permissions.

You can also [resume in a terminal](project-commands.md#resume-setup).
To see assignments on Today, [connect a personal work source](#connect-personal-work-sources)
when you are ready.

## Assist setup

Choose **Assist setup** when you start, add a repository or resume the
checklist. You can switch back with **Continue manually**. Opening the
source list does not send a request.

1. Check the repository and select the sources you want to use. Expand
   **What will be sent** to inspect the facts. If you have no saved
   **Default persona**, describe a responsibility for a suggestion.
   For example, “I review architecture decisions.”
2. Check **Read-only provider**. **Suggest answers** sends the selected
   facts and your work description. Setup replaces source names, paths
   and documents with references. It sends your description exactly as
   typed, even if you already have a persona. Leave out names, private
   details and credentials.
3. Expand a source under a suggestion to see its evidence. Include the
   answers you want, edit them or leave a question for later. Choose
   **Review draft** to check each destination.
4. Choose **Apply to draft**. Nothing is saved yet. Open a draft item to
   check it in the usual editor. Save each change you want to keep before
   leaving setup. Only saved answers carry over to another client.

![Setup suggestions for Moonbase with the product document, scope choices and a separate question about the owner](/assets/screenshots/setup-assist.png)

For example, the Moonbase charter names `moonrockz` as its owner. Choose
**Whole product** or **Component** and enter a component name. Linking the
existing product changes only the local Config DB. Choose **Team** or
**Organization** to look for a directory match, or **Decide later**.
A name alone cannot establish ownership or team membership.

If the catalog has no match, enter a product name for a new Studio draft.
Clear the name to see suggestions for existing products and owners again. [Review its files and location](products.md#connect-products-and-people)
before creating it. **Skills & factory** also has a separate file preview.
Only you can verify an identity. Profile and team suggestions open existing
records for review. An Individual is a directory entry and grants no access.

If a source changes, reopen setup and check it again. Without a repository
you can still describe your work. If no provider qualifies, continue
manually. Assist setup never switches providers on its own.

### Which providers can I use?

Use a trusted Claude Code installation outside the repository on unmanaged
macOS or Linux. The running server needs `ANTHROPIC_API_KEY` in its
environment. Leave `ANTHROPIC_BASE_URL` unset, even for the default endpoint.
Never paste a key into setup. The provider must allow
read-only requests without extra arguments, environment passthrough or a
required MCP connection. Setup checks that the CLI can turn off tools,
automatic discovery and session storage. It rejects detected local managed
policies. Check your organization's provider policy separately.

Codex's read-only shell can still read files. Setup leaves it unavailable
to protect unselected sources. On Windows and WSL, use manual setup because
the policy checks are unavailable. A provider turn can run for up to 40
seconds. After cancellation, check the sources again.

## Connect your own Account

Your **Account** shows your own directory record, linked identities, teams
and default persona for this personal instance. An **Individual** is a person
in Config DB. Adding a colleague creates only that directory record.

1. Open **Account** at the bottom of the strip. Choose **My profile and identities**.
2. Choose how to verify your GitHub identity.
   - **Enter a personal access token** opens a hidden field. Paste your own
     token and select **Verify token**. For this [GitHub identity check](https://docs.github.com/en/rest/users/users#get-the-authenticated-user),
     a fine-grained token needs no extra permissions. Leave repository access off.
   - **Approve on GitHub** gives you a code. Open [github.com/login/device](https://github.com/login/device),
     enter the code and approve the request you started. Return to the same window.
3. Check the GitHub login and numeric ID. Choose **Create my directory record**
   or select your own Individual. Check the identifier and memberships if names match.
   If the GitHub account is wrong, select **Cancel** and verify again.
4. Leave **Use once** selected for temporary verification. To reuse a credential,
   choose **Save in this computer’s secure store** when available.
5. Select **Review link**. Check the instance, Individual and storage choice.
   Choose **Back** to change your selection. Saving defaults to **Use once** again.
   When you confirm, Mission Control checks the GitHub ID again. If it changed,
   start a new review.

Reopen **Account** to see the linked login and numeric ID even after **Use once**.
**Saved credentials** tells you separately whether a credential is available.
Linking alone gives no project permissions and checks no repositories.

![Account with GitHub verification choices and Sam Lee’s linked identity](/assets/screenshots/account.png)

### Other ways to verify

| Choice | What happens |
| --- | --- |
| **Use active GitHub CLI login** | Verify the personal login on the server computer. To change it, run `gh auth switch` there first. The CLI keeps its own credentials. |
| **Saved credentials** | Check storage, reuse a saved credential for another review or retry removal. |
| **Continue locally** | Keep working without contacting GitHub. |

Choose another method to add another login you control. **Disconnect** opens
a review. **Disconnect locally** removes that link and its saved credential.
Your Individual, teams and responsibilities stay in Config DB. To retire a
test token, delete it in [Personal access tokens](https://github.com/settings/tokens).
For device approval, revoke the app in [Authorized GitHub Apps](https://github.com/settings/apps/authorizations).

Select **My teams** to review memberships. A team can own a product without
making you its direct owner. Membership, ownership, identity links and
persona choices grant no permissions. A display profile changes the initials
in the strip.

### Check a repository

To follow a product decision, you may need issues and discussions only.
In **Account** → **My profile and identities**, choose **Check a repository**
beside the linked login. In a native terminal, run `mission-control setup`,
choose **My profile**, then choose the check for that login.

1. Pick a repository from the current product catalog or enter `owner/name`.
   Select **Issues**, **Discussions**, **Pull requests** or any combination.
2. Enter a fresh token, approve on GitHub or reuse a saved credential.
   Check the verified login, numeric ID, repository and list names.
3. Choose **Check selected reads**. Each [GitHub list query](https://docs.github.com/en/graphql/reference/repos)
   requests at most one ID and discards it. No work is imported.

![Sam selects Issues and Discussions for org/demo and leaves Pull requests unchecked](/assets/screenshots/account-reads.png)

| Result | What it tells you |
| --- | --- |
| Readable | The list responded, even if empty. Public access says nothing about private access or an individual item. |
| Disabled | Ask the repository administrator about the feature. |
| Access unconfirmed | Check the repository name and credential permissions. |
| Could not check | Try later if GitHub is unavailable or throttling requests. |
| Not checked | You left this list out. |

From a GitHub source in **Focused work**, choose **Check repository access**
to start with that repository. **Return to work** restores your selection.
Use **Review and retry** to change the selection and verify again.

### Check the GitHub app

Device approval uses the public [Mission Control app](https://github.com/apps/moonrockz-mission-control)
from `moonrockz`. Its client ID is `Iv23liDElK3P9G8dl1Ju`. You do not need
to configure a client secret or a private key.

If you cancel or the code expires, start a new review or choose **Continue locally**.

### Keep or remove a GitHub credential

Verification is temporary by default. If you choose to remember a credential,
the server uses Windows Credential Manager, macOS Keychain, Linux Secret
Service or the managed store supplied by your host. A locked or unavailable
store still lets you verify temporarily. Mission Control never copies a token
into `setup.json` or imports one from the GitHub CLI.

After you confirm a link, check whether Mission Control saved both the link
and the credential you chose to keep.

| Result | What to do |
| --- | --- |
| Could not verify the token | Check that GitHub is reachable and the token is valid. Enter it again or choose **Approve on GitHub**. |
| Account status is unknown | Choose **Retry Account status** to see whether the link was saved before trying again. |
| Link saved, credential save failed | Keep the link. Unlock the store and verify again to save a new credential. |
| Saved credential missing, revoked or expired | Verify again. Mission Control checks the numeric GitHub ID before reuse. |
| Cleanup pending | Unlock the same store. In **My profile and identities**, choose **Saved credentials** and **Retry removal**, or restart the instance. Keep the setup file in place until cleanup finishes. |

Replacing a saved credential or switching to temporary use retires the
previous one. Disconnecting also retires it. Even if deletion fails, the
server cannot use the retired entry. After an interrupted save, the server
removes the incomplete entry on restart. Other links remain independent.

## Choose what to work on

1. Use the selector beside the tabs to choose **Entire suite** or one project.
   The selection applies to both tabs, including the pending review count.
2. Select a row in **Action items** with a click, `Enter` or `Space`. The first
   row starts selected. On a narrow screen the detail panel follows the list.
3. Follow a product, capability or component into **Config DB**, or open a
   linked document in **Knowledge**. Choose **< Back · ID in focus** to
   return to the same row.

In the example, **NW-42** belongs to **Billing**. Choose **View capability**
to follow **Policy Review** into **Config DB**, where the catalog shows its
full title, **Review risk policy**. To read the requirements instead, select
**Policy PRD** in the same panel. The links come from the work item, so
you can follow them before a run exists.

## Answer a trigger request

Select the question in **Action items**. Choose **Review** in the detail
panel to [answer it in Automation](automation.md#answer-a-question-from-home).
For an approval, check the worker, destination and expiry before you choose
**Approve** or **Reject** and confirm. **Show in Delivery** opens the run.

Each pending request counts once. A warning about the run stays in the
list until its cause clears, even after you answer the question.

## Switch Today personas

Open **Account** using your initials at the bottom of the strip. With
the keyboard, press `Enter` on Account and `Tab` to **Default persona**.
You can also open **Find** with Ctrl+K (Cmd+K on macOS) and search for
**Today persona**.

![Account with the Default persona picker set to Engineer above the local profile choices](/assets/screenshots/home-perspective.png)

The breadcrumb shows the current persona. The question, ordering and
main button change with it. Your selected item, profile and permissions stay
the same.

| Persona | Header question | Action items ordering |
| --- | --- | --- |
| **Product owner** | Are we building the right things? | Capability- and product-linked work first, then other assignments, pull requests, off-plan runs and stuck runs |
| **Director of Engineering** | Where are the delivery risks and policy gaps? | Off-plan and stuck runs first, then connected work and pull requests |
| **Director of Product** | Which product priorities are at risk? | Product-linked work, off-plan runs, stuck runs, other assignments and pull requests |
| **Architect** | Are our implementations consistent with our architecture? | Component- and document-linked work first, then other assignments, off-plan runs, pull requests and stuck runs |
| **Engineering Lead** | What is blocked or waiting on review right now? | Stuck runs, then off-plan runs, assignments and pull requests |
| **Team Lead** | Where does the team need help or coordination? | Stuck runs, assignments, off-plan runs and pull requests |
| **Engineer** | What should I work on, and what can I reuse? | Assignments or pull requests first, then stuck and off-plan runs |

When the links are available, the main button opens a capability for
engineers, a product for product owners and directors of product, and a component for architects.
Directors of engineering can inspect a capability with policy details. Leads go to the
source first. The other links stay in the panel. An item without a
destination shows only its details.

## Connect personal work sources

Add an optional `[work]` table to `mission-control.toml` or
`mission-control.local.toml` (kept separate from `.mission-control/workflow.toml`
so saving workflow presets never overwrites work settings). Setting
`github_assignments = true` lists open GitHub issues and pull requests assigned
to you. It excludes pull requests that only await your review.
`jira_fixture` reads a local JSON fixture in the workspace. See [Configure work sources, capabilities, and risk policies](capabilities-and-policy.md)
for the complete `[work]` and JSON fixture format.

If a source is unavailable, Today shows the reason and keeps the other
sources visible. If Mission Control cannot verify your identity, the
source shows a read-only notice.

## Read the Today panels

With personal sources configured, **Action items** lists your assignments.
Otherwise it lists open pull requests that are ready for review. Both lists
include active **Stuck** and **Off plan** runs. Choose **Show in Delivery**
to inspect a run.

The strip under the question counts active branch runs, runs **Off plan**
and **Open pull requests**. A dash means the pull request count is unknown.
The note below the actions explains why. Blocked assignments and open
findings appear when the source reports them.

Select the run count to jump to **Work in flight**.

![Work in flight and Recent above the tracked activity controls for the northwind project](/assets/screenshots/home-activity.png)

| Section | What to look for |
| --- | --- |
| **Work in flight** | Each active run’s name, branch, tasks, idle time and health. A full red bar means the run exceeds 2,000 requirement lines or 5 commits since the last delivery commit. |
| **Parked (N)** | Expand the folder with `Enter` or `Space` to see the branch, reason and time since the last commit. Parked runs do not count toward active runs. The folder stays open or closed across Home and Delivery. |
| **Recent** | Up to 10 events, newest first. The list combines merges from the last 24 hours with the latest commits of active runs. |

Below the table, Today shows the time of the last reply and the time since the
last update of the base, such as `origin/main`. The server does not fetch, so
run `git fetch` to see new work of other people. Tracked activity refreshes every
30 seconds while Home is visible and connected. Discovery is a one-time read.

### Tracked activity

**Tracked activity** shows work on the local branches checked out in the
[workspaces you added](web-ui.md#choose-your-workspaces). Switching branches in a
checkout changes what appears on the next refresh. A missing folder, a
detached HEAD or a branch without a commit contributes no branch activity.

Choose **Discover repository activity** for one project to see other branches,
changes on the base and runs without a checkout. This loads one report and
leaves your workspace list alone. **Back to tracked activity** restores the
usual view. Opening **My reviews** also ends discovery. Delivery has the same
controls for its open project. Select a discovered run there and choose **Add
workspace…** to review its checkout or local branch before adding it.

### Parked runs

The server parks two kinds of runs to keep active work easy to find.

- a branch whose pull request merged, and that has no open pull request. GitHub
  merges a pull request with a squash, so Git still finds the commits of its
  branch. The row says `merged #96`.
- a branch with no commit in the last 3 days, or a change on the base with the
  health **Idle**. The row says `idle`.

### Runs in Delivery

In **Delivery**, the primary sidebar lists the active runs of the open project,
in the order of Home, each with its name, its branch (or **On the base** for a
change with no branch), its kind and its health, and then the folder
**Parked (N)** of Home. Two runs of one change have the same name, and their
branches tell them apart. Select a run to open the peer
workspace of its branch. When no workspace has the branch, the page marks the
run and shows its numbers above the view, and the open workspace does not
change.

## My reviews and Approval

Use the Left and Right arrow keys on the Home tabs, or choose
`Home: My reviews` in the Command Palette. The badge counts pending
requests in the selected project or across the entire suite.

![My reviews with three pending requests, an informed notice and the selected ADR-08 decision](/assets/screenshots/home-my-reviews.png)

| Label | Your role | How to respond |
| --- | --- | --- |
| **Advise** | Consulted | Send advice. |
| **Review** | Responsible | Approve or request changes. |
| **Decide** | Accountable | Approve or return for revision. |
| **Informed** | Informed | Read the notice under **Recent**. It needs no response. |

Select a request to see who asked, which revision they sent and what your
response will change. Expand **Assignment details** to see why you received
it. Choose **Compare revisions** to read the previous and requested changes.

![ADR-08 revision v4 with the previous revision, historical decision, independence checks and response controls](/assets/screenshots/home-review-approval.png)

1. Check the revision and any linked capability or component. **Decision
   history** marks earlier responses that do not satisfy this revision.
2. Check **Independence** for the required assurance tier and its checks.
   **Policy floor** appears when policy raises the minimum.
3. Add a note if needed and choose a response. If the revision changed,
   Mission Control keeps your draft and asks you to check the new revision
   before submitting again.

Choose **‹ All reviews** to return to your request. To change project scope,
submit your response or clear your note and close the comparison. Changing
persona in Account keeps your comparison and draft in place.

## Next steps

- [Configure review routing and approvals](capabilities-and-policy.md#configure-review-routing-and-approvals) to load local review requests and record decisions.
- [Read and comment on a document](review-documents.md) or [inspect a capability](products.md#browse-capabilities-and-policy).
