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

## Next steps

- [Finish the setup checklist](home.md#set-up-from-home) or [resume it in a terminal](project-commands.md#resume-setup).
- [Link or create a product](products.md#connect-products-and-people).
- [Find owners and team members](people.md).
