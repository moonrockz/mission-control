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

## Request and review suggestions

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

## Connect a product and its owner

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

## Recover or continue manually

If a source changes, reopen setup and check it again. Without a repository
you can still describe your work. If no provider qualifies, continue
manually. Assist setup never switches providers on its own.

## Which providers can I use?

For an API request, install native Claude Code outside your repository
on the **provider host** shown in setup. This is where the Mission Control
server runs, even when you open Home on another computer. Use a trusted
account and keep `ANTHROPIC_API_KEY` in the server environment. Leave
`ANTHROPIC_BASE_URL` unset. Never paste a key into setup.

The server checks the installed version and its available options before a
request. It needs [bare mode](https://code.claude.com/docs/en/cli-reference),
a read-only configuration, disabled tools and discovery, and no session
storage. Extra arguments, environment passthrough or a required MCP connection
prevent the request. A read-only Codex shell can still read files, so it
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

## Next steps

- [Finish the setup checklist](home.md#set-up-from-home) or [resume it in a terminal](project-commands.md#resume-setup).
- [Link or create a product](products.md#connect-products-and-people).
- [Find owners and team members](people.md).
