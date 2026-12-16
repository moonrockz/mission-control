# Guided setup on Home

[Open the interactive mockup](./onboarding.html)

## Instructions for designers and implementers

Attach the HTML file alongside this brief in any proposal, design or implementation handoff. Copy both files into the approved change when it is created. A local scratch path will not travel to a different checkout or machine.

Use the approved mockup as the visual and interaction reference. Match the hierarchy, copy, checklist alongside the active step, spacing, selected states, persona preview, relationship preview, skip and resume actions, and narrow layout. The scenario selector, theme switcher and sample data controls are for the prototype only. Use the real application shell, assets and semantic theme tokens. Check Moonrockz, Minimal, Warm Editorial and Cobalt, each in Light and Dark. Preserve contrast, keyboard focus and legibility. Compare implementation captures to the reference at desktop and narrow widths. Explain any necessary deviation and seek agreement before changing the design.

## Two entry points

- Start on Home even with no data. Offer personal setup once. Show what the persona changes. Preserve permissions.
- On entering an unfamiliar repository, recognize existing configuration, reuse personal choices and shared records, and offer only relevant remaining setup. Never assume that an unconfigured checkout represents a new product or that the first person added owns it.
- Keep the setup checklist available from Home. Show what each choice enables and which perspective uses it. Let people skip optional steps without losing completed work. Require only the inputs needed for the action they choose.
- Offer equivalent terminal setup with the same saved choices and progress. The commands in the prototype are proposals.

## Vocabulary for confirmation

**Perspective** means a part of Mission Control that groups the information and actions needed for a particular kind of work. Home helps you choose what to do next. Knowledge helps you find and understand project documents. Define it in the intrinsic data dictionary and illustrate it in the intrinsic knowledge base.

**Persona** means the role whose priorities Mission Control uses to order information and suggest actions within a perspective. A persona grants no permissions.

**Config DB** means the configuration database of records and relationships. The product catalog remains its product-specific section. Include Company, Organization, Foundation, Line of Business (LOB), Department, Team and Individual. Allow partial structures, membership and ownership links. The sample shows one product and one related record. Real setup should support multiple records and reuse. Decide separately how shared records are stored and scoped across repositories.

## Limits of this prototype

The HTML simulates setup in memory. The first-repo scenario uses a sample Git checkout. Scenario buttons reset the example. The CLI panel is a transcript. No actual repository scan, persistence, CLI command or application change is included.
