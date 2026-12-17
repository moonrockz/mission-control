---
title: Assist setup
summary: Choose the sources a provider can use, review its setup suggestions and save only the answers you want.
order: 2
---
# Assist setup

Assist setup suggests answers for the [setup checklist](home.md#set-up-from-home)
from sources you select. Use it in Home or in
[interactive terminal setup](project-commands.md#assist-setup).

Choose **Assist setup** when you start, add a repository or resume the
checklist. You can switch back with **Continue manually**. Opening the
source list does not send a request.

## Choose your Claude Code connection

Open **Settings → Application → Claude Code** or run this command on
the same Mission Control instance.

```shell
mission-control config claude
```

1. Check your account and the **provider host**, the computer running the
   server. Your existing trusted Claude Code configuration carries over
   when you upgrade. **Used by** shows the connection for each activity.
2. Choose **Change default** for new Agents, Studio and assistance requests.
   To change only setup and [issue assistance](track-github-issues.md#ask-for-help-with-one-decision),
   choose **Use a different connection for assistance**. This override stays
   in place across default changes until you restore the account default.
3. Review the affected activities and save. In the terminal, type `save`
   to confirm or press Enter to cancel. Existing sessions keep their
   connection. Saving never sends or resumes a request.
4. In the terminal, choose **Check configuration** for the default or
   **Check assistance configuration** for the effective choice. Both
   check suitability for assistance. In Settings, expand **Connection
   details** to find the checks. A local check cannot
   prove access, usage limits or billing. A working Agents session can
   still lack permission for assistance.

| Connection | What to check |
| --- | --- |
| **Use existing Claude Code connection** | Confirm the Amazon Bedrock route, region and model with your administrator. Check your AWS sign-in in the same environment. |
| **API key** | The server needs its own Anthropic key. Check credits, charges and limits in Claude Console. |
| **Subscription** | Run `claude auth status --text` in your own terminal. Resolve conflicting keys that could take precedence. Check plan limits in Claude Code. |

No connection available? Keep working manually. You can open settings
in another terminal, then review your sources again. Mission Control
never switches to another billing method for you.

![Claude Code settings showing the account default and the option to use a different connection for assistance](/assets/screenshots/claude-connections.png)

## Request and review suggestions

1. Check the repository and select the sources you want to use. Expand
   **What will be sent** to inspect the facts. If you have no saved
   **Default persona**, describe a responsibility for a suggestion.
   For example, “I review architecture decisions.”
2. Check the listed connection. **Suggest answers** sends the selected
   facts and your work description. If you see a [guided handoff](#review-a-guided-handoff),
   you decide whether to transfer the request yourself. Setup uses
   references for documents and includes your description exactly as
   typed. Leave out names, private details and credentials.
3. Expand a source under a suggestion to see its evidence. Include the
   answers you want, edit them or leave a question for later. Choose
   **Review draft** to check each destination.
4. Choose **Apply to draft**. Nothing is saved yet. Open a draft item to
   check it in the usual editor. Save each change you want to keep before
   leaving setup. Only saved answers carry over to another client.

![Setup suggestions for Moonbase with the Studio document and a separate question about the owner](/assets/screenshots/setup-assist.png)

## Review a guided handoff

Use a trusted external Claude Code session only if your organization
permits it. Mission Control cannot verify that session's permissions or
billing. A subscription uses this route. An approved Bedrock profile or
SSO login may also require a handoff. Mission Control cannot open the
profile or refresh your login for you. Check your login in the exact
terminal and environment you plan to use.

Choose the handoff action and review the selection. In the terminal,
type `yes` to reveal the request. Check the request before running it in
the approved environment. Paste only the one-line JSON response. Never
paste credentials, login output or a transcript. If access or sources
change, reopen assistance and review the selection again.

## Connect a product and its owner

Check the cited Studio path and any relevant link from the root
`README.md`. Include each Product, Product Suite or Component you want
to review. Open the applied draft to check all the paths together.
**Save links** updates only the local Config DB.

For example, a charter might name an Organization and a Product Suite
with the same name. Select the Suite by its source. Choose **Team** or
**Organization** separately to look for a directory match, or **Decide later**.
A name alone cannot establish ownership or team membership.

If the catalog has no match, enter a product name for a new Studio draft.
Clear the name to see suggestions for existing products and owners again. [Review its files and location](products.md#connect-products-and-people)
before creating it. **Skills & factory** also has a separate file preview.
Only you can verify an identity. Profile and team suggestions open existing
records for review. An Individual is a directory entry and grants no access.

## Recover or continue manually

If a source changes, reopen setup and check it again. Without a repository
you can still describe your work. If no provider qualifies, continue
manually. Assist setup never switches providers on its own.

## Which providers can I use?

For direct requests, install native Claude Code outside your repository
on the provider host shown in Settings. For **API key**, use a trusted
account and keep `ANTHROPIC_API_KEY` in the server environment. Leave
`ANTHROPIC_BASE_URL` unset. Never paste a key into setup.

For direct Bedrock assistance, ask your administrator to check
`CLAUDE_CODE_USE_BEDROCK=1`, `AWS_REGION`, an approved model and AWS
environment credentials on that host. Conflicting routes block the
request. Keep profile-based sign-in separate from environment credentials.

The server checks the installed version and its available options before a
request. It needs [bare mode](https://code.claude.com/docs/en/cli-reference),
a read-only configuration, disabled tools and discovery, and no session
storage. Extra arguments, unapproved environment passthrough or a required
MCP connection prevent a direct request. For inherited Bedrock access, the
trusted launcher must pass the same region, model and credential route. A read-only Codex shell can still read files, so it
cannot protect unselected sources.

| Provider host | What the server needs to check |
| --- | --- |
| Windows | A native `claude.exe` and Windows PowerShell in the standard system folder on drive C. The server checks both machine and user registry policy, Program Files and ProgramData. |
| WSL | A Linux executable, readable kernel information, Linux policy and Windows policy. The Windows C drive must be mounted at `/mnt/c` and Windows interop must work. |
| Linux | Readable kernel information and the system policy location under `/etc/claude-code`. |
| macOS | Managed Preferences and the ClaudeCode folder under Library ▶ Application Support. |

If the server finds [managed settings](https://code.claude.com/docs/en/managed-settings)
or cannot check local policy, choose **Continue manually**. Check remote
account restrictions with your administrator. The local check cannot verify
them. Keep your organization's policies in place.

A provider turn can run for up to 40 seconds. Choose **Cancel** in Home or
press Enter in an interactive terminal to stop it. Check the selected
sources before asking again. A failed or cancelled request leaves your
saved answers unchanged.

## Confirm an enterprise connection

Use approved sample data. For each build and environment, record the
public version, host type and **Pending**, **Confirmed** or **Failed** for
each check separately. Leave untried routes pending.

| Check | Confirm when |
| --- | --- |
| Agents first turn | A new [Agents session](agent-sessions.md) streams its first answer. |
| Agents follow-up | A second request gets an answer in that same session. |
| Direct Bedrock assistance | The approved server request returns suggestions with evidence. |
| Guided handoff | The approved external response opens for review in the original draft. |

On failure, choose **Review diagnostics** in Claude Code settings. Select
the stage and observed result. Check the summary, edit or discard it.
Copy it manually only if you want to share it. Leave out prompts, replies,
logs, identifiers and environment details. Nothing is submitted automatically.

## Next steps

- [Finish the setup checklist](home.md#set-up-from-home) or [resume it in a terminal](project-commands.md#resume-setup).
- [Link or create a product](products.md#connect-products-and-people).
- [Find owners and team members](people.md).
