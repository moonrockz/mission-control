# Design

## Context

A milestone is the target in the project dictionary. A GitHub milestone can be its counterpart. Only a person records the result. The current mapping editor knows the exact file edit only after GitHub assigns a number.

## Goals / Non-Goals

Create one open milestone, then offer the ordinary mapping. Keep all reads and existing mappings independent of this action. Exclude updates, deletion, issue assignment, automatic synchronization and exposure through agent tools.

## Decisions

### UI-1. Review two changes separately

A person opens the mapping editor from the milestone detail. The new action asks for an explicit owner and repository, prefills title, description and target from the document, and lets the person change or clear optional fields. A target month needs an explicit day or an empty field. The CLI trusts its operator. The internal command is excluded from agent tools. The review shows the personal GitHub CLI login, destination and outgoing fields. An edited draft needs a new review. Use the same service from the CLI. The client keeps the returned address available for a later mapping. Only the existing mapping confirmation writes the document. A stale document gets a fresh mapping preview.

### API-1. Bind a single confirmation to the review

Resolve the active milestone with the existing workspace, bundle, authorization and confined file checks. Use a short-lived server-held review with an opaque reference. Bind it to the source, file fingerprint, repository node ID and full name, personal account ID and login and validated input. Consume it before any awaited write. Verify source and identity again at confirmation. Refuse demo, mounted, denied and stale cases. Keep neither personal tokens nor a new record on disk.

### GH-1. Isolate creation from all reads

Use a dedicated typed writer. Keep the ordinary Machine allowlist read-only. Validate the owner and name, use absolute URLs under https://api.github.com for the user, repository and milestone calls and use the [fixed GitHub endpoint](https://docs.github.com/en/rest/issues/milestones#create-a-milestone). Send the JSON body on standard input with [gh api](https://cli.github.com/manual/gh_api), without shell expansion. Omit empty optional fields. Convert a valid calendar date to midnight UTC. Bound output and time. Verify the response and construct the canonical address from the repository and positive number. Never display raw diagnostics. Use a fake writer in tests.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| GitHub succeeds and the local write fails | Give the address before asking to save. Never delete a remote milestone as compensation. |
| Server restart or uncertain result | Discard pending confirmations. Check the repository before starting a new review. Never resend on refresh or reconnect. |
| Shared or private plan | Publish only fields the person reviewed. Verify the active CLI identity. |

## Review

Independent review identified risks from a changed account, a different repository at the same address, a stale file, and a repeated request. Check the account and repository identities again, recheck local access and file contents after the last network read, and consume each confirmation before any network call. A GitHub CLI account or repository can still change between the final check and the write. Do not export credentials to close that gap.

The CLI sends the request in a private control body. The web view keeps each unmapped address in memory for the session and shows an uncertain result on the original milestone. Offline tests use a private substitute for the GitHub CLI.

## Migration Plan

No stored schema changes. Reverting restores the mapping-only view. Mappings already made remain valid.
