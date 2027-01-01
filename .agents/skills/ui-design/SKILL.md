---
name: ui-design
description: Design, build, refactor, or review Mission Control web UI screens and components in MoonBit, Rabbita, and rui. Routes visual craft to frontend-design, architecture to apps/web/AGENTS.md, and deep Rabbita/rui, accessibility, and SVG/styling idioms to on-demand reference files.
---

# Mission Control UI Design (`ui-design`)

This skill is the single source of truth for designing, shaping, and implementing user interfaces in `apps/web/` (`moonrockz/mission-control-web`). Keep context focused by reading only the reference files your task needs.

## Progressive disclosure map

Read on demand before designing or editing UI code:

| When your task involves | Read |
| --- | --- |
| Visual direction, typography, spatial hierarchy, and aesthetic craft | `.agents/skills/frontend-design/SKILL.md` |
| Web UI sub-package DAG, purity boundaries, and build/bundle commands | `apps/web/AGENTS.md` |
| MoonBit DMMF, smart constructors, immutability, and property-based laws | `CODING_STANDARDS.md` |
| Rabbita TEA patterns, `@rui` components, event types, post-render hooks, and pitfalls | `.agents/skills/ui-design/references/rabbita-rui-guide.md` |
| Keyboard navigation, ARIA roles, `<dialog>` focus traps, focus recovery, and mobile sheets | `.agents/skills/ui-design/references/accessibility-and-focus.md` |
| Reusable SVG icons (`apps/web/assets`), CSS theme tokens (`apps/web/theme`), WCAG AA contrast, and `@rui` style overrides | `.agents/skills/ui-design/references/svg-and-styling.md` |
| Choosing Strict, opt-in Focused, or opt-in Rapid Prototyping test scopes, inner-loop filters, and browser/bundle verification gates | `.agents/skills/test-director/SKILL.md` |
| Updating user-facing guides, refreshing UI orientation screenshots, or running a doc review after a visible UI change | `.agents/skills/user-docs/SKILL.md` and `docs/WRITING_FOR_THE_SITE.md` |

## Before adding a control

Apply [Remove clutter before review](../frontend-design/SKILL.md#remove-clutter-before-review) to each label and action. In a workflow diagram, make each stage reachable directly, keep the full label and contract available on selection and preserve useful counts and errors. Compare against the approved reference with real data. Use [UI and UX review](../ui-ux-reviewer/SKILL.md) for interaction risk and [product review](../product-reviewer/SKILL.md) for discovery and return paths.

## Design & implementation workflow

1. **Establish visual intent first.** When creating a new screen or reshaping an existing surface, read `.agents/skills/frontend-design/SKILL.md` to choose an intentional visual direction that fits Mission Control's persisted schemes in both `Light` and `Dark` appearances at `Standard` and `High` contrast.
2. **Follow the dependency layers in `apps/web/AGENTS.md`.**
   - Put tokens and styles in `apps/web/theme`.
   - Put icons and vector primitives in `apps/web/assets` (never inline raw `icon("M...")` paths in views).
   - Put reusable components in `apps/web/ui` and diagram views in `apps/web/diagrams`.
   - Put state, messages, declarative effects, and pure transitions in `apps/web/state` (`step(Model, Msg) -> (Model, ReadOnlyArray[Effect])`).
   - Keep screen views free of `extern "js"`. Put shared Reading controls in `reader` below both `review` and `knowledge`. Neither perspective imports the other or the browser and connection adapters.
   - Put DOM, storage, pointer drag, clipboard, file picker, and CodeMirror adapters in `apps/web/browser`, and SignalR/Proton RPCs in `apps/web/connection`.
3. **Keep every user operation unified.** If a control triggers an operation that also belongs in the command palette or keyboard shortcuts, add a variant to `@state.Action`, compute availability once in `Action::enabled`, and dispatch `ActionChosen(action)`.
4. **Verify accessibility and contrast.**
   - Every icon is either explicitly decorative (`@assets.decorative_icon`) or labeled with a validated `@assets.AccessibleLabel` (`@assets.labeled_icon`).
   - Every foreground/background token pair satisfies WCAG AA `>= 4.5:1` across all 36 resolved combinations of scheme, appearance and contrast.
   - Every dialog, overlay, splitter, and perspective tab supports full keyboard navigation and predictable focus restoration.
5. **Verify builds, laws, bundle, and browsers.**
   - Run `mise exec -- moon check apps/web/* --deny-warn --target js`.
   - Run `mise exec -- moon test apps/web/* --target js` and `mise exec -- moon test tests/web-laws --target js`. Keep the `/*`: without it, `moon` uses only the top package and skips the tests of each sub-package.
   - Regenerate and verify the server bundle with `mise run web:bundle` and `mise run validate:web-bundle`.
   - Follow [Browser checks](../../../SOFTWARE_FACTORY.md#browser-checks) for interactive changes. Report the engines exercised locally and any remaining `test-browser` coverage to the caller. Verify the full result before merge.
   - Review the diff against `.agents/skills/code-review/SKILL.md`.
6. **Pair documentation and screenshot updates for visible UI changes.**
   - Whenever a change adds or alters visible screens, navigation, labels, controls, dialogs, drawers, keyboard shortcuts, or layout, follow the user-documentation item of section 7 of `.agents/skills/code-review/SKILL.md` and the section **Documentation of a change** of `.agents/skills/user-docs/SKILL.md`: update the affected guides (`docs/guides/web-ui.md`, `docs/guides/desktop.md`, or the project's UI docs), recapture stale screenshots in `site/assets/screenshots/`, and verify with `mise run checks -- draft user-docs-quality` and `mise run build:site -- --main && mise run check:site`.
   - Run a read-only `user-docs` doc review before opening a pull request, or explicitly record why no visible user surface changed.
