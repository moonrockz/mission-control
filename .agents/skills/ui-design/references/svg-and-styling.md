# SVG Assets and Theme Styling Guide

This reference documents reusable SVG asset rules (`apps/web/assets`) and CSS theme/contrast rules (`apps/web/theme`).

## 1. Reusable SVG icon catalog (`apps/web/assets`)

- **Closed `Icon` enum backed by real `.svg` files:** Store every standalone previewable 24x24 icon under `apps/web/assets/svg/icons/<name>.svg` and brand artwork under `apps/web/assets/svg/brand/`. Run `mise run web:assets` (`moonbit-community/embed@0.1.7`) to regenerate `apps/web/assets/svg.generated.mbt`, then map the embedded literal in `apps/web/assets/icons.mbt` as a variant of `pub(all) enum Icon`. Never write raw inline `icon("M...")` path strings in view packages (`plan`, `build`, `review`, `knowledge`, `settings`, `chrome`, `ui`, `reconnect`).
- **Two explicit accessibility modes:**
  - **Decorative (`@assets.decorative_icon(icon, size=Sm)`):** Use whenever the icon sits next to visible text or inside a button that already has an `aria-label` (defaults to `size=Icon`). Wraps `@svg.svg(...)` in an inline-flex `<span>` carrying `aria-hidden="true"`.
  - **Labeled (`@assets.labeled_icon(icon, label, size=Sm)`):** Use whenever the icon communicates standalone meaning without visible text. Requires a smart-constructed `@assets.AccessibleLabel(text)` (rejecting empty/whitespace-only text, control characters, and labels longer than 120 characters) and emits `role="img"` + `aria-label`.
- **Why icons wrap `@svg.svg` in `@html.span`:** In Rabbita, `@svg.svg(...)` returns `@html.Html` (while inner elements like `@svg.path` return `@svg.Svg`), and `@svg.Attrs` does not expose `aria_hidden`, `role`, or `aria_label`. Wrapping the SVG inside `@html.span(attrs=...)` guarantees valid ARIA semantics.
- **Standard sizes (`IconSize`):** `Xs` (11px), `Sm` (12px), `Md` (13px), `Lg` (14px), `Icon` (16px, default), `Xl` (20px). Always use an `IconSize` variant rather than ad-hoc pixel strings.
- **Domain helpers:** Use `@assets.project_backend_icon(backend)` and `@assets.position_icon(position)` for repository and Git checkout position indicators, and `@assets.workflow_svg_*` primitives for workflow stage diagrams.
- **Brand emblem (`@assets.moonrockz_emblem`):** Use the built-in vector emblem as the fallback when no `<link rel="icon">` href is present (captured once at startup into `Model.default_icon_url`). Never fall back to plain `"MC"` text or query `document.querySelector('link[rel="icon"]')` during render.

## 2. Theme tokens and WCAG AA contrast (`apps/web/theme`)

- **Three schemes × two appearances:** `ColorScheme` (`Moonrockz`, `Minimal`, `WarmEditorial`) and `Appearance` (`System`, `Light`, `Dark`) are defined in `apps/web/theme/theme.mbt`.
- **Single source of truth for colors:** Every color token is constructed via the validated `Rgb(r, g, b)` smart constructor (`0..=255` per channel, raising `RgbError::ChannelOutOfRange`) inside `SchemeTokens::of(scheme, dark~)`.
- **`light-dark(...)` + explicit appearance overrides:** `build_theme_tokens()` emits `color-scheme: light dark` and `light-dark(<light>, <dark>)` CSS custom properties for `System` appearance, `build_scheme_override_css` generates `.mc-shell-root[data-scheme="..."]` token overrides with `light-dark(...)`, and `styles.mbt` switches `color-scheme` via `[data-appearance="light"]` / `[data-appearance="dark"]`.
- **Contrast invariant (`>= 4.5:1`):**
  - Every foreground token (`foreground`, `muted_foreground`, `primary_foreground`, `brand_fg`, `good_fg`, `wait_fg`, `bad_fg`) must achieve at least `4.5:1` contrast against its rendered background (including alpha-blended tinted surfaces via `Rgb::blend_over`).
  - Notice the separation between fill/accent tokens (`--mc-brand`, `--mc-good`, `--mc-wait`, `--rui-destructive`, used for borders, dots, and fills) and foreground text tokens (`--mc-brand-fg`, `--mc-good-fg`, `--mc-wait-fg`, `--mc-bad-fg`, used for readable text and pills). Always use `*-fg` tokens for text!
  - `SchemeTokens::min_required_contrast()` verifies all required pairs automatically in `apps/web/theme/theme_test.mbt` and in `tests/web-laws/`.

## 3. Stylesheet conventions (`apps/web/theme/styles/page.css`)

- Edit static global CSS rules in the real stylesheet `apps/web/theme/styles/page.css` and run `mise run web:assets` to regenerate `apps/web/theme/page_css.generated.mbt` (composed with generated scheme overrides in `apps/web/theme/styles.mbt`). Never edit `page_css.generated.mbt` by hand.

- Keep CSS classes prefixed with `mc-` (e.g., `mc-surface-card`, `mc-pill-good`, `mc-seg-btn`, `mc-zen-card`, `mc-review-grid`).
- Prefer CSS custom properties (`var(--rui-border)`, `var(--rui-background)`, `var(--rui-foreground)`, `var(--rui-muted-foreground)`, `var(--mc-brand-fg)`, `var(--mc-mono)`) over hardcoded hex colors so every new surface adapts automatically to all six `(ColorScheme, Appearance)` combinations.
- Never hardcode light-only or dark-only backgrounds on cards, badges, code blocks, or SVG diagram surfaces.
