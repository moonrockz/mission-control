# Design

## Context

A reviewer opens the [proposal](proposal.md) to try the [interactive example](mockups/index.html). The workspace scan and the projection in `pkgs/server/core/openspec_adapter.mbt` select Markdown files. The OpenSpec profile in `pkgs/okf/openspec/profile.mbt` recognizes `design.md`. A change that uses the shared HTML design template has no visible Design document in that reader.

The example builds its interface with JavaScript. A preview that only removes scripts would leave an empty page. An external browser window would lose the selected review and its comments.

## Goals / Non-Goals

Read both formats offline. Keep the original review, revision and keyboard position as the reviewer explores the example. Make the example useful on a host that cannot run it.

Keep the existing rules for Markdown, archived changes, document progress and sign-off. Leave the features shown inside the example to their own waves.

## Decisions

### DOC-1. Select one Design document

The [OpenSpec adapter](specs/app/openspec-adapter/spec.md) receives prepared snapshots. Keep file access in the server. Select the role from the paths in the snapshot before building resource views. Use the only design present, or the format declared by the change schema when both files exist. If the schema does not select a format, choose Markdown. Treat the other file as a related file. Retain the normal Design role, order and read obligation. Do not parse HTML as a Markdown requirement or task list.

Share the selection with [scorecards and stage evaluation](specs/app/scorecards-and-sdlc/spec.md). Use the same choice for single-document reads and the full workspace evaluation. Give the selected design a resource identity, one containment fact and one design artifact fact. Exclude the other design and supporting files from membership. Apply only existing rules that support the selected format. Never award a score for an unsupported check.

Keep HTML as an asset in the OKF bundle. Use its path and media type to recognize it in Review. Preserve its path and bytes during import and export. Only Markdown designs use the Markdown concept conversion. This avoids exporting an HTML file as `design.md`.

Add media type and related file references to the packet contract. Preserve the current interpretation of a Markdown packet without these fields. Leave existing requirements, task progress and scores unchanged. A reference from two documents identifies one target with two links back to its callers.

### DOC-2. Read a local file at the selected revision

Resolve each reference from the directory of its referring file. This includes links from a nested page or style sheet. Keep the change root, revision, relative path, media type and content digest with the reference. Use the existing workspace permission check and restrict every resolved path to the selected change. A request takes a packet reference. It cannot select an arbitrary file.

For a live change, record the digests of the supported files during a bounded snapshot. Send file content to the reader on demand. On each read, check permission and verify the bytes against the selected snapshot before returning them. For a stored revision, use only its own content. A missing file stays missing. Do not take a substitute from the current working tree.

Track visited targets. Limit depth, file count and total bytes before the host loads a page. Include styles, images, SVG and local scripts in these limits. Report a failed reference at its link. Offer refresh if content changed. Keep the document and its old comments available when permitted.

### UI-1. Read before starting interaction

In the [workspace shell](specs/app/workspace-shell/spec.md), show Markdown images with descriptions. Keep raw HTML in Markdown inert. A linked page opens in an expandable pane. A standalone HTML design opens in Preview. Keep the path, revision, Back, Source and comment actions in the application. Source shows the original text with line numbers.

Render the static page from supported markup and approved local assets in a separate context. Preserve local styles, figures, fragment links and disclosures. Omit active content and external loads. Show the following captures from the referring documents while interaction is unavailable or starting.

| Journey | What a reviewer can inspect |
| --- | --- |
| [Today](mockups/today.png) and [capability](mockups/capability.png) | Follow an assignment to the product and component. |
| [Finding](mockups/finding.png), [comparison](mockups/compare.png) and [rules](mockups/rules.png) | Follow a recommendation to its source and scoring evidence. |
| [My reviews](mockups/reviews.png) and [approval](mockups/approval.png) | Inspect the selected decision and the proposed response. |

### UI-2. Keep the sample decision inside the example

Follow the [preview states](#preview-states). Only **Start interactive preview** can enable scripts for a selected page and revision. Check host support and permission first. Use a disposable, isolated context with an opaque origin and a closed set of local assets. Keep the application session, workspace, desktop bridge, network, navigation outside the page, pop-ups and downloads unavailable. Accept no review commands from the page. Treat these as conditions to verify on each host. If any condition cannot be met, retain the static view with a reason.

#### Preview states

```mermaid
stateDiagram-v2
    [*] --> Static : Open
    Static --> Starting : Start with permission
    Starting --> Interactive : Host ready
    Starting --> Static : Failure or timeout
    Interactive --> Starting : Reset after checks
    Interactive --> Static : Permission lost
    Interactive --> Closed : Close or change selection
    Starting --> Closed : Close or change selection
    Static --> Closed : Back
    Closed --> [*]
```

On reset, dispose of the old instance before checking the revision and permission again. On close, item change, revision change or loss of permission, cancel pending loads and discard the instance. Ignore replies from any earlier selection. If permission to read is lost, remove the affected content.

### REV-1. Preserve the real review

Choose **My reviews → ADR-08 → Compare revisions → Approve** in the example. Only the example records the response. Opening an attachment does not mark a required document as read. Back restores the invoking link, reading mode, scroll position and keyboard focus. Keep the same sign-off target.

Extend the [comment service](specs/app/comments/spec.md) with a preview target. Include the snapshot reference and optional selection in the request. Before writing either log, the server checks the authorized snapshot again, including each dependency. Refuse a stale write even if the selected quotation still matches. Keep the draft with its original revision.

Store the referring document, selected item, page identity, revision, digest, dependency paths and digests and optional selector in the thread's first comment event. Reconstruct this context on replay. Keep records without that target on the existing document and range paths.
An optional range uses the original Source text. For a dynamic control, use a file comment and describe the state. Keep the earlier comment in history when content changes. Do not attach it to a newer rendering by matching its path alone. Ordinary document comments keep their existing behavior.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A host cannot isolate interaction. | Keep the captures, static content, Source and Back. Record the host limitation. |
| A large example delays packet discovery. | Bound snapshot work, transfer bytes on demand and keep unrelated documents usable. |
| An older client cannot show the example. | Keep the Markdown text and descriptions useful on their own. |

## Migration Plan

Deliver discovery, static review and Source first. Check the browser engines and the desktop shell separately before enabling interaction. To roll back interaction, disable it on the affected host and dispose of running instances. Keep comments, captures and reading progress. Follow the [verification tasks](tasks.md) before landing.
