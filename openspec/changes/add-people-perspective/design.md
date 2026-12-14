# Design

## Context

The product catalog and the setup checklist share a directory. Review rules resolve actors separately.

## Goals / Non-Goals

Find owners and record leadership across projects. Preserve personal identity, review policy and workflow participation. Leave charts and metrics for later.

## Decisions

### UI-1. People in the strip

Append People on key 8 to keep shortcuts stable. Use the shell sidebar for the five sections and a searchable directory with inline relationships and edit actions. Reuse the reviewed setup editor. Keep a link from Config DB. A separate page makes the directory available without a repository. Use theme tokens, existing type and a single column on small screens.

### DB-1. Scope a role to a group

Sarah can hold Team Lead for Platform and Engineering Lead for Tools. Add a Holds relationship with a typed title and group to the Individual. Preserve full record identity, including identifiers. Check group existence and the directory snapshot before saving. Reuse the existing atomic file writer and reject unknown variants. People displays ownership and the current actor's review data separately. A name match cannot establish review identity.

The serialized relationship is `{"Holds":{"role":"TeamLead","group":{"kind":"Team","name":"Platform","identifier":"platform"}}}`. Other roles are DirectorOfEngineering, DirectorOfProduct and EngineeringLead. Only Directory edits can add or remove these links. Reject direct Record writes. Parse stored links independently of order. Compare ownership by source identity so a catalog title refresh cannot invalidate an unrelated edit. Reject any change to the actual directory links.

Use workflow identifiers director-of-engineering, director-of-product, team-lead and engineering-lead in the role namespace. Show visible workspace requests with their RACI role, source and authority statement. A read-only request can belong to another person. Show delegated decisions as history.

### UX-1. Keep the four meanings separate

A persona orders Today. An organizational role records a position in a group. A workflow role describes participation at a stage or step. RACI describes responsibility for a particular decision. Reuse the four labels across contexts without inferring links. Keep the saved engineering-director and engineering-lead keys. Use product-director and team-lead for the new choices. Use the existing work data to show portfolio risk and coordination needs.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A stale save loses an edit | Reject stale snapshots and offer a fresh read. |
| A local title appears to grant review rights | Show the source of review responsibilities and keep policy independent. |

## Migration Plan

Read versions 1 and 2 and write version 2 on change. Older clients cannot read new relationships or new persona keys. Before rollback, remove the new relationships and select an older persona with the updated client.

## Design review

An independent adversarial review by gpt-6.2-sol covered the proposed format and navigation at e799016a with design digest `8b4fae044eb149683ed731359bf0c0bf92c6622320cfa0de24a840e2aeb3c7db` (SHA-256).

- A direct Record write could bypass review. The server now rejects it and tests stale edits and invalid scopes in the same suite.
- A catalog rename could invalidate a directory edit. The ownership test now exercises a role change across a rename using the product source.
- The role identifiers and downgrade path needed explicit definitions. Dictionary acceptance tests cover the four identifiers. The setup file test adds and removes the new values while preserving existing ownership.
- A visible review can belong to someone else. The rendering test covers read-only authority and delegated decisions. The browser scenario exercises People, key 8 and the command palette without a project.
