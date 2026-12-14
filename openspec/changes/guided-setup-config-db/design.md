# Design

## Context

Home already ranks actions by HomePersona. The Account picker calls this a perspective. The server already registers folders and lists products by workspace. Product Studio writes OKF documents explicitly.

## Goals / Non-Goals

Start with any subset of personal, repository and catalog data. Keep the real shell and authoring tools. Exclude synchronization between machines, account management and permission changes.

## Decisions

### UX-1. Start and return

Follow the [interactive mockup](mockups/onboarding.html) and [handoff](mockups/onboarding-handoff.md) together. Keep their hierarchy, copy, preview, navigation, focus, narrow layout and theme behavior. Omit prototype controls. Compare captures at both widths for Moonrockz, Minimal, Warm Editorial and Cobalt in both appearances.

A new visitor can open the checklist from Today, preview Architect and leave. The saved persona orders Today, including after a change from Account. A perspective groups information and actions for a kind of work. Persona selects priorities inside it. Define both in Knowledge and the intrinsic dictionary. Keep existing work sources optional.

Compare the [desktop captures](mockups/compare-1200.png) and [narrow captures](mockups/compare-390.png). Each pair shows the reference on the left and the application on the right. In response to feedback about the space used by the boxed buttons, the application underlines the selected persona. Selecting a role leaves each label in place. The five choices fit on one row at 1200 pixels and two rows at 390 pixels in all eight theme and appearance combinations.

### DB-1. Share between clients

Use the selected local server instance as the scope of personal preferences and a reusable Config DB. Use separate fields for personal progress and records shared across its projects in a versioned instance file. Both clients use the same typed command. Serialize updates on the server, apply one explicit change to the latest state, replace atomically and report errors. Never overwrite unreadable data. A status read does not register a repository. Avoid independent browser storage and checkout writes.

### DB-2. Reuse without inference

Use the registered project ID for repository links and progress, so two unrelated folders with the same name remain separate. Use existing registration and workspace catalog reads. Keep workspace products distinguishable by workspace and bundle document identity. Allow independent instance products before a repo exists. Use a separate optional identifier for same-name people. Reuse a record by its kind, normalized name and identifier. Scope components to their product. Retrying an identical save is idempotent. Saving a team alone implies no ownership. A person can explicitly join that team, and it can own a product. Show links after setup in Config DB and Home. Preserve OKF as the source of workspace products and keep Studio as the explicit publishing path.

### CLI-1. Resume

Run `setup` for personal choices, `setup .` to register the current checkout and inspect its products, and `setup --status` for saved choices. Show existing data, scope, next steps and an explicit save. A skipped step remains editable. On a second project keep Architect and offer relevant remaining work. Preserve deliberate deep links and retain automatic project context on Home.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| Same product title in different bundles | Retain source identity and show the source when choosing. |
| Instance records do not travel with a clone | Explain scope and keep shared document authoring available. |
| Stale form or late project reply | Bind changes to their repository and refresh after saves. |

## Migration Plan

Treat an absent instance file as empty. Existing project and OKF files need no migration. An older version ignores the new file.
