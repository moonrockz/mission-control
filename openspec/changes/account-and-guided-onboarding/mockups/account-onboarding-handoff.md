# Account and first-use setup

[Interactive reference](./account-onboarding-v3.html) · [Product step](./product-setup-v2.html) · [People and teams](./people-teams-v2.html)

Attach all three HTML files to the design, proposal and implementation handoff. Follow the approved layout, label hierarchy, interaction states, keyboard behavior and responsive flow. Respect the app shell and semantic theme tokens. Compare the result with the references in Moonrockz, Minimal, Warm Editorial and Cobalt, each in light and dark appearances at desktop and narrow widths. The example selector, sample people and simulated verification are demonstration controls only.

## What to preserve

- Open setup automatically on first use. Let the user skip optional steps, leave and resume setup. Distinguish setup for the current person from adding other people to the directory.
- Account connects the current user’s verified GitHub identity to their own Config DB Individual. A display name or detected local profile alone cannot establish that link.
- Allow a person to link multiple identities they control. Show the provider, verification status and linked record. Keep the Individual and its relationships when a link is removed.
- Keep My teams directly reachable from Account. Show team responsibilities separately from personal ownership. Team membership and the default persona do not change permissions.
- Adding a colleague creates an Individual only. It grants no sign-in, verified identity, invitation or permissions. Let that person link their own identity later.
- Integrate the detailed product and people flows from the two linked mockups. Preserve shared CLI and web setup progress.

## Decisions to confirm

The sample uses an invitation addressed to a verified GitHub identity for an immediate match, and a pending request for a name-only match. The source of that invitation, who may confirm an existing Individual, and whether team changes require approval are open decisions. The prototype uses editable local team membership, simulated verification and in-memory state.
