# Design

## Context

The CLI and the setup checklist send a create draft to the server. The preview builds an in-memory bundle. The save path also writes files on disk.

## Goals / Non-Goals

**Goals**

Make the first strict check pass for the reported product. Preserve existing index content.

**Non-Goals**

Leave existing product records and non-OKF files alone.

## Decisions

### IDX-1. Plan the index entry before the write

For Moonbase, derive `products/moonbase/product.md` from the normalized document path. Encode characters that would break a Markdown destination. Use the product title and any supplied description. Include the entry in the new root index or append it to the existing OKF index. Check parsed entries by target so a prose link cannot hide a missing entry. Reuse the planned index text in preview, setup review and save. A later CLI repair would leave other clients with an incomplete bundle.

### IDX-2. Check the previous index before replacement

The writer creates files in sequence. It has no transaction across files. Keep new files separate from edits to an existing index. Compare the current text with the expected text before replacement. Reject a stale review. On failure, undo only writes that still match the content of this request.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A retry or concurrent edit changes the index twice. | Keep the duplicate product refusal. Test an intervening edit and a failed write. |
