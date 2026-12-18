---
title: Work and setup in Home
summary: Set up a project, choose a persona, inspect an assignment, check active runs and respond to a review request.
order: 2
---
# Work and setup in Home

Press `1` or select **Home** (`#/home`). Use **Today** for your next action,
**My reviews** for requests and **Setup** for your checklist. Press Left or
Right on a tab to switch views.

Under **Your improvement work** or **Waiting on others**, choose a plan
to [compare trial results](improvement-workbench.md).

![Today with the Engineer question and action items beside Tracked activity and Your setup](/assets/screenshots/home-today.png)

[Set up a repository or explore Orbit Calendar](orbit-calendar.md) from **Today**.

## Set up from Home

**Setup** opens on first use, even without a repository. Direct project links
still open the project. Choose **Skip for now** for optional questions or
**Finish later** to browse. To complete a registered Project’s setup,
[link at least one active Product](products.md#connect-products-and-people) directly
or through a Product Suite or Component.

![Welcome screen with GitHub verification and the option to skip setup](/assets/screenshots/first-use.png)

1. Select **Setup** and check **Project for setup** beside the tabs.
2. Choose a **Personal** or **Project** step. **Setup checklist** opens the overview.
   Some forms also list steps beside them or offer **Setup step** on small screens.
3. **Back to Today** or **Back to My reviews** restores your selection,
   project filter and draft review note.

![Setup for moonbase with separate Personal and Project steps and a link back to Today](/assets/screenshots/home-setup.png)

| Step | What you can do | Where it stays |
| --- | --- | --- |
| My profile | [Link GitHub](#connect-your-own-account) and [choose your Individual](#choose-your-individual) | Account in this instance |
| Default persona | Preview Today’s question and priorities | Your settings in this instance |
| My teams | Review memberships | Config DB |
| People & teams | [Find owners and members](people.md) | Config DB |
| Repository | Browse Knowledge and Intents | Local project list |
| Product association | [Link or create Products](products.md#connect-products-and-people) | Links in Config DB, reviewed documents in the checkout |
| Skills & factory | Install skills, agent wrappers, language profile, optional OpenSpec schema and `.gitattributes` LF rules | Managed files and lock files in the checkout after review |

![Skills and factory setup with agent tool choices for a sample repository](/assets/screenshots/setup-skills-factory.png)

A **perspective** groups related actions. Your **persona** sets priorities
within it without changing permissions.

You can also [resume in a terminal](project-commands.md#resume-setup).
To see assignments on Today, [connect a personal work source](#connect-personal-work-sources).

## Assist setup

Choose **Assist setup** for [source-backed suggestions](assist-setup.md).
You review every answer before saving.

## Connect your own Account

Your **Account** shows your directory record, linked identities, teams
and default persona. Adding a colleague creates only an **Individual** in Config DB.

1. Open **Account → My profile and identities** at the bottom of the strip.
2. Choose a verification method.
   - **Enter a personal access token** opens a hidden field. Paste your own
     token and select **Verify token**. For this [GitHub identity check](https://docs.github.com/en/rest/users/users#get-the-authenticated-user),
     a fine-grained token needs no extra permissions. Leave repository access off.
   - **Approve on GitHub** gives you a [one-time user code](#approve-on-github).
3. Check the GitHub login and numeric ID. If the GitHub account is wrong,
   select **Cancel** and verify again. Then choose **Link without a directory
   record**, **Create my directory record** or your own Individual. Check the
   identifier and memberships if names match.
4. Choose **Use once** or, when available, **Save in this computer’s secure store**.
5. Select **Review link**. Check the instance, Individual and storage choice.
   **Back** resets storage to **Use once**. Confirmation rechecks the GitHub ID.
   If it changed, start a new review.

Reopen **Account** to see the linked login and numeric ID even after **Use once**.
**Saved credentials** tells you separately whether a credential is available.
Linking alone gives no project permissions and checks no repositories.

![Account with GitHub verification choices and Sam Lee’s linked identity](/assets/screenshots/account.png)

### Choose your Individual

Your Account works without a directory record. Choose one to see your teams and
responsibilities.

1. In **Account**, select **Choose your Individual** or **Change**.
2. Open your own record. If it is not there, choose **Add a person** first.
3. Select **This is me**, check the record and confirm.

Your linked identities and both directory records stay. In a terminal, run
`mission-control setup`, choose **My profile** and then **Choose my
Individual**. If that choice is refused, a new record stays in the directory.

### Approve on GitHub

Choose **Copy code and open GitHub**, or **Copy code** if GitHub is open.
Clipboard history may retain the code. You can also type it at
[github.com/login/device](https://github.com/login/device).
Check your login and **Moonrockz Mission Control** before approving.
Return here to confirm. After denial or expiry, choose **Approve on GitHub** again.

![Account waiting for GitHub approval with a sample code and instructions to return for review](/assets/screenshots/account-device.png)

App owners can skip **Generate a private key**.
[Device Flow](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-user-access-token-for-a-github-app#using-the-device-flow-to-generate-a-user-access-token)
needs no private key or GitHub CLI.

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

1. Choose **Entire suite** or one project beside the tabs. This filters
   Today, My reviews and the pending count. On Setup it selects the Project.
2. The first **Action items** row starts selected. Click another row or press
   `Enter` or `Space` to show details. On narrow screens they appear below the selected row.
3. Follow a product, capability or component into **Linked Data**, or open a
   document in **Knowledge**. **< Back · ID in focus** restores the row.

For **NW-42** in **Billing**, **View capability** opens **Policy Review**
in **Linked Data** (full title **Review risk policy**). **Policy PRD** opens its requirements.
These links work before a run exists.

## Answer a trigger request

Select the question in **Action items**. Choose **Review** in the detail
panel to [answer it in Automation](automation.md#answer-a-question-from-home).
For an approval, check the worker, destination and expiry before you choose
**Approve** or **Reject** and confirm. **Show in Delivery** opens the run.

Each pending request counts once. A warning about the run stays in the
list until its cause clears, even after you answer the question.

## Switch Today personas

In **Setup**, select **Default persona** to preview the question for each role.

![The seven personas in Setup and the preview of Today for an Engineer](/assets/screenshots/guided-setup.png)

Press `Enter` on **Account** at the bottom of the strip, then `Tab` to
**Default persona**. Or open **Find** with Ctrl+K (Cmd+K on macOS) and
search for **Today persona**.

![Account menu with the Default persona picker set to Engineer, the local profile choices and Sign out](/assets/screenshots/home-perspective.png)

Your persona appears above the question. Switching changes the question,
ordering and main button while keeping your selection, profile and permissions.

| Persona | Header question | Action items ordering |
| --- | --- | --- |
| **Product owner** | Are we building the right things? | Capability- and product-linked work first, then other assignments, pull requests, off-plan runs and stuck runs |
| **Director of Engineering** | Where are the delivery risks and policy gaps? | Off-plan and stuck runs first, then connected work and pull requests |
| **Director of Product** | Which product priorities are at risk? | Product-linked work, off-plan runs, stuck runs, other assignments and pull requests |
| **Architect** | Are our implementations consistent with our architecture? | Component- and document-linked work first, then other assignments, off-plan runs, pull requests and stuck runs |
| **Engineering Lead** | What is blocked or waiting on review right now? | Stuck runs, then off-plan runs, assignments and pull requests |
| **Team Lead** | Where does the team need help or coordination? | Stuck runs, assignments, off-plan runs and pull requests |
| **Engineer** | What should I work on, and what can I reuse? | Assignments or pull requests first, then stuck and off-plan runs |

When available, the main button opens a capability for engineers, a product
for product owners and product directors, a component for architects or
the source for leads. Engineering directors can inspect a capability with policy details.
Other links remain available. Items without destinations show details only.

## Connect personal work sources

Configure [work sources](capabilities-and-policy.md) under `[work]` in
`mission-control.toml` or `mission-control.local.toml`. Workflow presets
use a separate file, `.mission-control/workflow.toml`.

- `github_assignments = true` lists open issues and pull requests assigned
  to you, excluding review-only requests.
- `jira_fixture` reads a local JSON fixture in the workspace.

Today explains unavailable sources and keeps others visible. Unverified
identities get a read-only notice.

## Read the Today panels

With personal sources configured, **Action items** lists your assignments;
otherwise it lists open pull requests ready for review. Both include active
**Stuck** and **Off plan** runs, plus [damaged ledger repairs](damaged-records.md).
Select **Show in Delivery** to inspect a run, or select a row for details.

The strip under the question counts active branch runs, runs **Off plan**
and **Open pull requests**. A dash means the pull request count is unknown.
The note below the actions explains why. Blocked assignments and open
findings appear when the source reports them.

Select the run count to jump to **Work in flight**.

![Work in flight and Recent beside Tracked activity for the northwind project](/assets/screenshots/home-activity.png)

| Section | What to look for |
| --- | --- |
| **Work in flight** | Each active run’s name, its branch if that has a different name, tasks, idle time and health. A full red bar means the run exceeds 2,000 requirement lines or 5 commits since the last delivery commit. |
| **Parked (N)** | Expand the folder with `Enter` or `Space` to see the branch, reason and time since the last commit. Parked runs do not count toward active runs. The folder stays open or closed across Home and Delivery. |
| **Recent** | Up to 10 events, newest first. The list combines merges from the last 24 hours with the latest commits of active runs. |

### Show or hide a Home panel

In the top bar, choose **Show Your setup** or **Show Tracked activity**.
You can close either panel and still change the filter beside the tabs.
On a narrow screen, open one panel at a time.

- **Your setup** shows your progress. Choose **Resume setup** to keep going.
  When the required steps are complete, choose **Manage setup** to revisit
  an answer or finish an optional step. This panel hides while **Setup** is open.
- **Tracked activity** shows the projects in your scope. Expand a project
  and choose **Set up project** to check its repository and workspace.

### Tracked activity

**Tracked activity** shows work on the local branches checked out in the
[workspaces you added](web-ui.md#choose-your-workspaces). Switching branches in a
checkout changes what appears on the next refresh. A missing folder, a
detached HEAD or a branch without a commit contributes no branch activity.

Check the time of the last reply and the age of the base, such as
`origin/main`, in the panel. The server does not fetch, so run `git fetch`
to see new work from other people. Tracked activity refreshes every
30 seconds while Home is visible and connected.

Expand a project and choose **Discover** to see other branches,
changes on the base and runs without a checkout. This loads one report and
leaves your workspace list alone. **Back to tracked activity** restores the
usual view. Opening **My reviews** also ends discovery. Delivery has the same
controls for its open project. Select a discovered run there and choose **Add
workspace…** to review its checkout or local branch before adding it.

### Parked runs

- **Merged** (for example, `merged #96`) means the branch’s pull request
  merged and none remains open. A squash merge can leave the original
  branch commits outside the base history.
- **Idle** means a branch has no commit in three days or a change on the
  base has **Idle** health.

### Runs in Delivery

**Delivery** lists the open project’s runs in Home order, then **Parked (N)**.
Each row shows name, kind, health and a distinct branch name or **On the base**.
Use branches to distinguish runs of the same change.

Select a run to open its branch’s workspace. If none exists, Delivery marks
the run and shows its numbers above the current workspace.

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
