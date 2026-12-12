// Root theme tokens and global page stylesheet rules for the Mission Control UI.
// Static CSS rules live in `apps/web/theme/styles/page.css` and are embedded into
// `page_css.generated.mbt` by `mise run web:assets`.

///|
/// The colors of the UI over the ones of `rui`. Each color uses CSS `light-dark()`
/// so the page needs no script to follow the operating system.
pub let theme_tokens : String = build_theme_tokens()

///|
/// The CSS rules that inline styles cannot express. `rui` writes its own styles
/// inline and clears button focus rings, so focus overrides use `!important`.
pub let page_styles : String = [
  page_css,
  build_scheme_override_css(
    Minimal,
    "light-dark(rgba(9,9,11,0.1),rgba(255,255,255,0.1))",
  ),
  build_scheme_override_css(
    WarmEditorial,
    "light-dark(rgba(45,38,28,0.12),rgba(236,227,211,0.13))",
  ),
  build_scheme_override_css(Cobalt, "light-dark(#e4e4e7,#232327)"),
].join("\n")
