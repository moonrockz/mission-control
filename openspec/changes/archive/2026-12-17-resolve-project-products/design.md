# Design

## Context

Setup stores a Product and an optional Component label. The server filters Studio results by Product kind. The checklist accepts the first saved link. Studio already knows Suite members and Component owners. A Product Suite is an RDF subclass of Product. Treating a Suite as a leaf would complete setup for an empty Suite.

## Goals / Non-Goals

Resolve current Products in both directions and preserve the links that explain them. Keep legacy data. Do not maintain a second catalog, infer ownership or make registration depend on completion.

## Decisions

### RDF-1. Keep the source identity

Use the registered Project and its existing ProjectId URN. The intrinsic vocabulary has a repository URL property but no corresponding Project class for this relationship. Define Project and its association in the intrinsic vocabulary, dictionary and Knowledge. Reuse partOfProduct, partOfSuite and hasMemberProduct, with declared subclass behavior and the existing Studio document identities. Keep Organization separate even if its name matches the Suite.

Store only the chosen edges in Config DB. Read prior versioned records, including instance Products and old Component labels, without inventing a Studio identity. Preserve unrelated records and reject incompatible writes. Use the workspace, bundle and document to distinguish sources with equal titles. Preserve a legacy instance Product as an explicit local record with its existing identity. A direct link to that real instance record counts, but a free Component label cannot identify a Studio document. Detaching the last Project must keep the independent Product for any ownership record. Read versions 1, 2 and the version 3 envelope and guard new fields against loss by older writers.

Resolve each source in its recorded authorized workspace. Distinguish unavailable sources from missing documents. Never substitute the current workspace for a denied source or expose private source details. Keep stale links available for repair without counting them.

### GRAPH-1. Resolve on demand

Use one typed projection for web, CLI, Assist and Linked Data. For each explicit source, follow a Component to its owner and expand Suites before accepting Product leaves. Use path-local cycle detection, retain each distinct path, deduplicate leaves by identity and invert the same paths for reverse lookup. A reverse query must not walk sideways into other Projects. Recompute at read and confirmation, including changed membership. Do not persist completion or expanded Products. Test laws over synthetic graphs and codecs because compiler contracts alone cannot verify external catalog changes.

### UX-1. Review changes

Implementers and reviewers must follow [Home with the Setup tab](../2026-12-17-organize-home-setup/home-setup-comparison-963362b4.html) for Today and the sidebars. Follow [Project setup](home-setup-product-association.html) for the checklist, association and review. Keep both originals unchanged. Use Mission Control controls, themes, appearance, contrast, scaling and accessible interaction. Example data and selections are illustrative only.

Show Personal and Project choices, separate optional status and a required Product association. Search across the three kinds and retain choices when changing kind. Show Direct links and Products with paths before and after save. Finish later leaves registration intact. Keep review separate from confirmation. Use the existing Studio authoring preview and permissions for files. Verify the current target, catalog and prior choices at confirmation. If only files were saved, report them and allow linking on retry. Keep unsaved work on a refusal.

### AI-1. Accept suggestions into a draft

Reuse the configured read-only Assist route with inspected sources, eligible provider and account, evidence, editable suggestions and explicit confirmation. A suggestion supplies no authority. Keep manual operation on absence, cancellation, stale results and failure. Use fake providers only in tests.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A skipped step looks complete | Derive required status from resolved leaves on every reopen. |
| A membership change alters reviewed links | Bind manual and assisted reviews to source identity, relationship inputs and access. Preserve diagnostics for dropped edges. Require Config DB permission to link a readable source, and separate checkout write permission to create. |
| A label binds the wrong document | Require explicit source selection and test duplicate names and missing documents. |

## Migration Plan

Read existing Config DB data without rewriting it on open. Reject writes that could discard unknown relationships. Keep backups and recovery under the existing storage rules.
