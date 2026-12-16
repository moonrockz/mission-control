# From a GitHub link to useful work

[Walk through the screens](github.html) · [Wave 2 design](../design.md) · [Delivery tasks](../tasks.md) · [Accounts #125](https://github.com/moonrockz/mission-control/issues/125)

Sam wants to connect a GitHub login and know what it can do. Lee wants to accept an invitation and get to work on the same computer. The first two priorities apply to personal use today. Shared sign-in is a separate journey.

## Roadmap in priority order

These are experience priorities within the approved campaign. Rows 1 and 2 start from the same [merged implementation](https://github.com/moonrockz/mission-control/pull/254). Keep both choices visible. Delivery order leaves the existing recommended device option intact.

| Order | Outcome | Starting point and work remaining | Evidence to move on |
| --- | --- | --- | --- |
| 1 | Connect with my own personal access token | Shipped for personal use. Make the token path easy to find and distinguish a saved link from a saved credential. | Complete G1 and G3 through Account and native setup. Reopen without the token. Repeat with a wrong subject, locked store and disconnect. |
| 2 | Ask GitHub to verify me without pasting a token | Device approval shipped. Make the return to the original client and the final confirmation explicit. | Complete G2 and G3 on a machine without GitHub CLI. Deny, cancel, expire, switch accounts and retry. A late approval never creates a link. |
| 3 | Check a repository I choose | New optional action after either link. Coordinate the small read with [GitHub API #126](https://github.com/moonrockz/mission-control/issues/126). Broader Home ingestion stays there. | Complete R1 with public, permitted private, empty, inaccessible and temporarily unavailable repositories. The link survives every outcome. |
| 4 | Sign in and return to the right place | Wave 2. Keep offline personal access, separate sign-in enrollment and verified shared launch. | P1–P3 and C1–C3 on browser, desktop and CLI. No other user sees a prior session's work. |
| 5 | Join a shared instance and understand my access | Wave 2. Invitations by default, optional self-registration and eligible first provider sign-in. Give a new member a useful destination even with zero projects. | S1–S4 and W1–W2 under two separate users. Show work only with an independent current grant. |
| 6 | Administer access and recover ownership | Wave 3. Approval, lifecycle controls, owner transfer and explicit conversion. Decide recovery and project grant administration before promising either outcome. | Prove an owner cannot be stranded, a removed member loses access and the successor can administer the instance. Remote connections remain [#255](https://github.com/moonrockz/mission-control/issues/255). |

Rows 1–3 are ordered by owner priority. They do not require shared accounts. Reuse both verification methods with one review and one result. The cost of a separate read is another explicit consent step and possibly another credential prompt. This keeps a one-time identity check useful even when project access is unavailable.

## What the user can trust

| What the screen says | What it means |
| --- | --- |
| Verified by GitHub | GitHub returned a login and numeric subject for the supplied credential at this moment. Possession alone cannot establish who is at the keyboard or whether someone else delegated permission. Only use your own credentials. |
| Linked to Sam Lee | The User confirmed the external identity for one instance Account. The personal flow associates an Individual. Matching a display name or email never claims someone else's record. |
| Credential saved | The User opted in and secure storage succeeded. A persisted link can exist without a credential. |
| Pull requests readable | The specified read succeeded for one repository at the displayed time. A public result gives no evidence of private access. An empty list still succeeds. |
| Sign-in enabled | A separate enrollment and current instance policy allow that method. Neither a token nor a link alone signs a User in. |

A User is the person interacting, even before sign-in. An Individual represents a person in the directory. An Account records instance access. A verified external identity names the provider and stable subject. A Principal is the actor whose permissions are evaluated. An agent can be a Principal. A displayed persona or a workspace statement about a User grants no rights.

Use **Link GitHub** for the action and **Review link** for consent. Avoid “claim ownership”. A pre-existing Individual on a shared instance requires its own bound invitation.

## Priority walkthroughs

Start with a personal instance, Sam's directory record and no GitHub link. Use synthetic credentials in automated checks. In the browser or desktop open **Account → My profile and identities** at the bottom of the strip or **Home → Today → Open setup checklist → My profile**. Choose **Resume setup** for an unfinished checklist. In an interactive native terminal run `mission-control setup` and choose **My profile** from the checklist after the initial persona prompt. No existing GitHub CLI login is required. Continue locally remains available.

### G1 · I already have a token

1. Sam chooses **Enter a personal access token**. Explain the identity read before entry. Show a masked field or a protected terminal prompt. Refuse ordinary line input if protection fails.
2. **Verify token** asks GitHub for the authenticated user. Clear the field on submission, cancel or reload. An invalid or expired token offers retry or device approval. An outage offers retry later. Never switch methods automatically.
3. Show the returned login and exact numeric ID. If Sam sees the wrong GitHub account, cancel and retry. No saved link, directory edit or credential survives an abandoned review.
4. Continue to G3. On return, Sam can identify the linked login after restart even when the credential was used once.

### G2 · I want GitHub to approve the connection

1. Sam chooses **Approve on GitHub**. Show the expected GitHub App, verification address, one-time user code, remaining time and Cancel in the initiating view. The terminal offers Q to cancel.
2. Sam opens GitHub's device page, checks the active login and app, and approves only the request just started. Keep the original view waiting without asking Sam to paste an access token.
3. Return to that view. Denial, expiry or cancellation returns to a clean method choice. Ignore late approval after client loss. Never resume a cancelled attempt in another tab.
4. Show the same G3 review. Approval alone changes no local links. A fresh attempt can use a different login.

### G3 · That is my GitHub account

1. Show GitHub login, stable ID, instance and Individual together. In personal setup, choose an existing record by identifier and relationships or explicitly create one. Preserve an existing association when adding a second login. Refuse a subject already held by another Account without exposing the holder.
2. Default to **Use once**. Offer secure saving only where available. **Review link** shows the effect. Back returns to selection. Cancel discards the proof. **Confirm link** rechecks the exact subject and record revision. A change restarts review.
3. Show independent outcomes for link and credential. A failed credential save leaves the confirmed link intact. Offer **Check repository read** and **Done**. Neither action is required to keep the link. A lost reply leads to Account status before any retry.
4. Later, **Saved credentials** permits fresh verification for the same subject. **Disconnect** reviews the exact link and local cleanup. Keep the Individual, other links, history and team relationships. Explain provider revocation separately. Require another usable method first if this is the last sign-in method.

### R1 · Can this connection read pull requests here?

**Proposed first read for #126.** From the result or a specific linked identity in Account, Sam selects a known repository or enters an exact GitHub owner and repository. Do not enumerate repositories automatically. Show the login, repository and operation before **Check read**. Offer the same choice after linking in native setup. A user who skips returns to their starting page.

- Check that the caller may use the link. Use only a credential explicitly chosen for this check. A one-time link credential is gone. Ask for fresh token entry or device approval, or let Sam choose a stored credential. Recheck the exact linked subject. Stop on mismatch, disconnection or expired authority. Never substitute the host login.
- Request one page of at most one open pull request from the selected repository. Do not fetch source files or show returned titles. A valid list, including an empty one, succeeds. Show repository, operation and check time. The result says nothing about writes, other repositories, future access or Mission Control project grants.
- If GitHub cannot confirm access, suggest checking the spelling, authorization and repository selection. Avoid revealing whether a private repository exists. If throttled or offline, show **Could not check** and a retry time when known. If the credential expired, offer verification again. Keep the identity linked.
- A selection or account change clears the previous result. Ignore any response for a superseded selection. Cancel returns to the identity. Reopening requires a fresh check before showing a current success.

GitHub references for the proposed checks are [Get the authenticated user](https://docs.github.com/en/rest/users/users#get-the-authenticated-user), [GitHub App user authorization](https://docs.github.com/en/apps/creating-github-apps/authenticating-with-a-github-app/generating-a-user-access-token-for-a-github-app) and [List pull requests](https://docs.github.com/en/rest/pulls/pulls#list-pull-requests). A fine-grained token can identify its user without repository permissions. Request only the read needed for the selected operation.

## Remaining journeys and return checks

Each row describes the expected acceptance trial. The terminal column names the intended operation when command syntax is still open. Browser and desktop use the same Account screens after verified launch.

| Trial and starting point | Decision and handoff | Interruption and measurable return | Terminal and evidence |
| --- | --- | --- | --- |
| P1 · Sam launches a fresh personal instance offline | Home → Continue locally → open setup later | Open two clients at once, restart and find one owner with no forced GitHub step | `mission-control web` or `setup` · first personal use · 1.2, 3.1 |
| P2 · Sam upgrades a linked personal instance | Open Account, inspect both existing links and storage choices | Restart offline. Same ID, Individual and history. Neither link silently enables sign-in | Setup status and My profile · personal account continuity · 1.2, 2.3 |
| P3 · Sam wants explicit sign-in | Account → verify a password or enable a specific subject by fresh device approval → confirm policy | Interrupt activation and resume as operator. Old automatic sessions close. Prove only the enabled method works | Method and policy controls · personal access policy · 2.2, 2.3, 3.1 |
| S1 · Operator creates a shared service | Choose a new root, verify the first administrator, confirm invitations only | Reopen interrupted initialization as operator. A visitor cannot take over or convert a personal instance | Shared initialization · first shared administrator · 4.1 |
| S2 · Administrator invites Lee | Account → invite a reserved login or GitHub subject → optionally bind an unclaimed Individual → share privately once | Lose the invitation or withdraw it. Reissue privately and prove only the replacement works | Invite and withdraw · invitation lifecycle · 4.2 |
| S3 · Lee receives an invitation | Open the installed launcher on this computer → choose the shared instance → join → prove the named method → review and confirm → W1 | Expired or changed invitation gives a generic refusal and a way to ask for a replacement. Lost reply leads to status or sign-in before retry | Join and status · invitation lifecycle · 2.1, 4.2 |
| S4 · Lee joins without an invitation | If separately enabled, choose local registration or first sign-in with an eligible GitHub subject. Review a new Account or return to an existing one | Default policy sends Lee to request an invitation privately. Close registration mid-review and prove no Account is created | Register or sign in · registration policy and first provider sign-in · 4.3 |
| W1 · Lee reaches Home with no projects | Identify the signed-in Account and instance. Explain that no projects are available and suggest contacting the administrator outside the app. Offer Account and sign-out | Reopen after signing in. No project names, peer activity or misleading GitHub retry. Lee can manage their own Account | Account status · initial access grants · 3.3, 5.2 |
| W2 · Lee already has a current project grant | Open permitted work from Home or a saved route, then return to Home | With a seeded grant, open the named project. Revoke it during loading and verify no data arrives. Denied return goes to safe Home | Authorized project operation · authorization at use · 3.2, 3.3 |
| C1 · Sam leaves a shared computer | Account → sign out. Warn before discarding unsaved edits on voluntary sign-out. Lee signs in on the same browser | No prior drafts, cached results, reviews or subscriptions remain. A separate CLI session stays independent | Sign out and status · session isolation · 3.1, 5.2 |
| C2 · Lee loses a session while working | Clear private content, relaunch if needed and sign in. Restore only an authorized destination | Lose the launcher or expire during an edit. No pasted-code bypass, private draft disclosure or repeated mutation. Explain any unsaved work lost | Sign-in-required result, then explicit retry · browser reconnect · 3.1, 5.3 |
| C3 · Sam loses a method | Use another enrolled method if available, verify anew and replace the unusable method | Block removal of the last usable method. If all proofs are lost, explain the limit and direct Sam to the operator. No reset by link or profile | Method controls · usable sign-in methods · 2.3, 3.1 |

### What remains a product decision

**Blocked without a grant.** A new shared member cannot reach a project from self-service alone. W1 is useful onboarding. W2 needs a current grant. I recommend a narrow administrator action to grant read access to one existing project if contributing to a shared project is a wave 2 exit criterion. This adds authorization, withdrawal and audit work. It remains outside the approved wave until the owner decides. GitHub read success cannot supply it.

**Blocked without any remaining proof.** C3 protects the last method but cannot restore a lost one. Keep administrator recovery in wave 3. Offer a second method before enabling explicit sign-in. Do not promise recovery from an unavailable provider.

## Evidence and handoff

Baseline at `c4870b12` on Windows. The [Account screen](../../../../apps/web/home/github.mbt), [Home instructions](../../../../docs/guides/home.md) and [terminal entry](../../../../docs/guides/project-commands.md) show both methods. The [browser fixture](../../../../tests/launch-browser/launch.spec.cjs#L6150) checks masked entry, cancellation and review. The [provider tests](../../../../pkgs/server/github_provider_wbtest.mbt) exercise changed subjects, expiry and fresh confirmation. These fixtures cannot establish live GitHub success.

| Trial | Requirement and implementation check |
| --- | --- |
| G1, G2 | [Account verification choices](../../../specs/app/account/spec.md) and [provider sign-in boundary](../specs/app/access/spec.md). Extend browser and CLI trials through confirmation and reopen. Tasks 2.3, 5.1–5.3. |
| G3 | [Account isolation and enabled subject binding](../specs/app/account/spec.md). Repeat with two Accounts and a stale review. Tasks 1.2, 2.3, 3.1. |
| R1 | Proposed #126 acceptance. Test each credential source against the same repository, then switch identity during the read. No existing task claims this coverage. |
| P, S, W, C | Use the named requirements in [enrollment](../specs/app/account-enrollment/spec.md), [access](../specs/app/access/spec.md), [Account](../specs/app/account/spec.md) and [launch](../specs/cli/launch/spec.md). Tasks refer to the wave 2 list. |

For each trial record the revision, client, platform, starting account state, result and redacted return evidence. Repeat with keyboard only and a narrow window. Mark a live provider check pending until an authorized person completes it. Never collect tokens, device codes or invitation values as evidence. Failure frequency is unknown. Priority reflects the owner's order and the impact of a failed handoff.

### Prototype review

The independent product review by `journey_product_review` covered the candidate on `c4870b12`. It found that the mockup preselected a namesake, lost the selected record after disconnect, hid fresh token entry when a stored credential existed and conflated joining an instance with joining a team. It also found a mismatch with the recommended device option. The revised screens require an explicit choice, preserve the record, offer fresh proof, say **Accept invitation** and show device approval first.

The Windows Chromium recheck used only synthetic data. At 728 px in light mode and 360 px in dark mode, each run exercised 88 keyboard actions and 37 headings without horizontal overflow or external requests. It covered both namesakes, a new record, cancellation, changed ID, locked storage, a revoked credential, five read outcomes, disconnect, withdrawn invitation, expiry and return. The tabs start separate examples. Storage, provider replies, sign-in, grant changes and the clock are simulated. These checks do not establish runtime behavior.
