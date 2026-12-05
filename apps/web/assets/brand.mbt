// Built-in Mission Control / Moonrockz vector brand emblem used when no raster
// favicon link is supplied by the host page. The source SVG lives in
// `apps/web/assets/svg/brand/moonrockz-emblem.svg` and is embedded into
// `svg.generated.mbt` by `mise run web:assets`.

///|
/// Returns the raw embedded SVG document for the built-in Mission Control brand emblem.
pub fn moonrockz_emblem_source() -> String {
  svg.brand.moonrockz_emblem_svg
}

///|
/// Pure SVG element for the built-in Mission Control Flight Director vector mark.
pub fn moonrockz_emblem_svg(size~ : IconSize = Xl) -> @html.Html {
  render_embedded_svg(svg.brand.moonrockz_emblem_svg, size)
}

///|
/// Renders the built-in decorative Moonrockz vector emblem inside a brand mark frame.
pub fn moonrockz_emblem(size~ : IconSize = Xl) -> @html.Html {
  @html.span(
    class="mc-brand-mark",
    attrs=@html.Attrs::build().aria_hidden("true"),
    moonrockz_emblem_svg(size~),
  )
}
