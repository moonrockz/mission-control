# Design

## Context

Home and the terminal send guided_setup to the same instance. The version 1 file contains records, links, skips and a persona. The strip lists display profiles. Studio already validates and saves OKF documents.

## Goals / Non-Goals

Let a person start with a checkout, return later in either client and know what each save changes. Keep the instance personal. No external invitation, delegated claim, team approval service or change to authorization is part of this work.

Follow the approved [Account and setup](mockups/account-onboarding-v3.html), [Product catalog](mockups/product-setup-v2.html), [People and teams](mockups/people-teams-v2.html) and [handoff](mockups/account-onboarding-handoff.md). Preserve their layout, labels, focus order, keyboard actions and responsive flow in the real shell with semantic theme tokens. Omit example controls, simulated verification and sample records.

## Decisions

### HOME-1. Start and return

On initial Home entry, wait for the current setup reply. Use prior instance activity and saved choices to distinguish a new launch from a return. Preserve an intentional route. Offer a repository suggestion for an unlinked checkout without forcing a second personal setup. Keep personal deferrals independent of project skips. Save Finish later and completion. Resume from the first relevant unsaved step. Keep a draft local until confirmation and ignore responses from an older workspace.

### ACC-1. Verify the owner

An Account is the personal view of this single-user instance. An Individual is a Config DB record. A verified external identity records a provider and stable subject verified at link time. A default persona orders Today. The browser can still choose a display profile. None of these choices change authority.

For example, Sam verifies the active GitHub account through the local GitHub CLI. Use only a fixed read of the [authenticated user](https://docs.github.com/en/rest/users/users#get-the-authenticated-user) with [gh api](https://cli.github.com/manual/gh_api) on github.com. Return only the numeric ID and login. Refuse inherited automation credentials. Never read a token, use the profile cache for proof or forward diagnostic output. Show the identity, then require an explicit choice of a new Individual or a separate review and personal confirmation of an existing record. Recheck the active subject on save. Bind additional verified identities to that same Individual. Removing the last link leaves Sam in the directory.

This is a local association by the instance owner. GitHub establishes control of the identity only. The owner confirms their own directory entry. No third party certification is implied. A shared service would require its own sign-in and matching authority. Do not simulate a pending request.

### DIR-1. Review the affected relationships

Sam explicitly creates a Team, then selects it and a second Team. Use the same Individual-to-Team edges for both editors. Compare the reviewed relationships with the latest data under the instance write lock before saving. Preserve other groups, parent links and direct owners. Adding a colleague cannot call the identity path.

### PROD-1. Use Studio as the writer

Sam searches by title and inspects the workspace source. A link names a project and optionally a component, separately from the product source. Reuse Studio's create draft, preview and save. Show file paths and content before confirmation. Resolve the saved document by workspace, bundle and path. On link failure after a write, recover by selecting that document. Never create a name-only fallback. Opening a saved product uses its source workspace.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| GitHub unavailable | Keep setup optional and leave stored links intact. |
| Equal names or stale selections | Show identifiers and source paths. Reject stale reviews. |
| A new checkout appears during setup | Scope repository choices and refresh the catalog. |

## Migration Plan

Read previous instance files with absent new fields. Keep name-only products and their relationships. Reject damaged and unknown versions before a write. Keep a private backup before downgrading. Earlier clients cannot preserve new fields. Exercise round trips and transitions with laws and real clients. An interface declaration alone cannot check file and provider behavior.

## Review decisions

- Take the project file presence at server start, before launch can open a project. A deliberate checkout URL is a deep link. Only an initial Home view with no previous project file and no setup file qualifies. A read never writes setup. A saved choice, skip, finish or deferral suppresses automatic entry on return.
- Write version 2 on the first real edit. Refuse unknown versions. An older version 1 writer must stop before changing version 2. Use private replacement under the existing lock.
- Keep the personal Individual association when the last identity is removed. Refuse a new record that collides with an existing key under lock. Require a separate confirmation to reuse that record. The local decisions here supersede the invitation, pending approval and colleague self-link copy in the examples. Show who confirmed the match and that GitHub verification took place at link time.
- Permit only the exact GitHub read with fixed arguments and a private working directory. Reject inherited credential overrides and discard provider errors.
- Limit creation here to a product document, an optional first component and the bootstrap index if required. Render the component with the Studio parent reference and include it in the same batch. Show all files before saving and verify the reviewed output under the Studio write lock. Use Studio for more complex authoring.
