# Give setup a place in Home

## Why

In Windows feedback at 963362b4, setup and activity controls took space above the work on Today. Opening setup also hid the Home tabs.

## What Changes

Move Your setup to the secondary sidebar and Tracked activity to the companion sidebar. Add Setup beside Today and My reviews. Keep the automatic first visit, existing routes, drafts and a way back.

Implementers and reviewers must follow [Home with the Setup tab](home-setup-comparison-963362b4.html) for Today and the sidebars. Follow [Project setup](../2026-12-17-resolve-project-products/home-setup-product-association.html) for the checklist, association and review. Keep both originals unchanged. Use Mission Control controls, themes, appearance, contrast, scaling and accessible interaction. Example data and selections are illustrative only.

## Capabilities

### Modified Capabilities

- `app/home` covers the two panels and navigation into and out of setup.

## Impact

F1–F3 of moonbase-9ss affect mission-control-web, the embedded mission-control-server bundle, browser checks, guides and screenshots. Product resolution belongs to resolve-project-products. No application settings or repository writes change here.
