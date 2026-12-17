# Design

## Context

Today already opens guided setup. The CLI and Home share project selection, saved choices and a review step for factory files. The [approved design](mockups/sidebar-and-repository-setup.html) adds a choice of target and purpose. Use the real theme and components, with the compact icon above each sidebar name. Example projects and buttons in the prototype do not determine behavior.

## Goals / Non-Goals

Let a person follow reminder #42 offline, create a starter to keep or add missing structure to a dirty checkout. Keep remote setup, live account checks, automatic trust, agents and notifications outside this path.

## Decisions

### SET-1. Choose a target in guided setup

Add New repository and Set up existing repository on Today and Set up project in project context. Preserve the selected project and workspace, even if a different one was last open. Allow a local path before registration. Reuse the setup command and server from both clients. Dispatch repository review separately before positional registration or workspace reconciliation. Use a read-only snapshot for preview. Keep the existing explicit registration route available. Keep a draft separate from saved setup. Invalidate a review when a choice or target changes and discard late responses. Keep focus on the current step, including on small screens and after Back, cancel or an error.

### SET-2. Review additions before saving

For an existing checkout, inspect local configuration, product and team links, knowledge, dictionary, OpenSpec and workflow locations without activating project code or integrations. Prefill safe choices. Show the resolved destination, retained records, each optional addition, registration and conflicts. A starter creates a local Git repository with the selected structure. A demo uses a separate managed location. Reject occupied new destinations, unsafe names, links and paths outside the allowed target. Use isolated Git settings.

Bind confirmation to a server-computed digest of the canonical target, choices, observations and proposed contents. Recheck identity, trust, permissions and the plan before writing. Serialize changes and create files exclusively. Refuse collisions and uncertain ownership. Never stage, clean or replace existing work. Use stable identifiers to reuse records and links. Report partial progress and let a fresh review complete missing additions. After interrupted starter creation, use existing-repository review for the retained checkout. For a demo, keep the partial directory and offer a fresh destination. Do not roll back by deleting a tree.

### SET-3. Follow one example

Use deterministic local project data and existing readers. Connect the tracked issue to a proposal, tasks, specification, decision, knowledge article, review and delivery evidence. Use the same references for Today, the product, team, roadmap, workflow and sample agent activity. Label sample records and external-only actions. Scope Today to the selected demo with a pending review action. Resolve local demo records before any provider, credential, global session or cross-project query. Reject direct live actions for a demo. The starter has none of this data.

### SET-4. Keep the demo separate

Demo copy means another Orbit example associated with the selected project by context. Use a safe local name and fresh data instead of cloning the checkout. Task 2.3 will add dictionary definitions of Demo repository and Starter repository as setup choices. Neither a label nor a file in a checkout proves ownership. Bind demo controls to an instance record and a verified managed target. Reset by creating a fresh generation and switching only after success. Keep the old files for recovery. Exit restores the prior context or unscoped Today without deleting data. Do not grant integrations access to the demo.

## Risks / Trade-offs

| Risk | Mitigation |
| --- | --- |
| A path or a review changes | Recheck at apply, reject redirection and test stale and concurrent writes. |
| A user edits the demo | Keep earlier generations and show the retained location. |
| Sample work looks live | Mark the demo across views and test offline with isolated homes. |

## Migration Plan

Keep old setup records readable and existing setup routes available. Create new local records only on confirmation. Explain recovery and limits in the walkthrough.

## Open Questions

None.
