///|
fn products_mode_tabs(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let tabs = @state.ProductsMode::all()
    .iter()
    .map(mode => {
      let active = model.products_mode == mode
      @html.button(
        type_="button",
        class=if active {
          "mc-prod-mode-tab mc-prod-mode-tab-active"
        } else {
          "mc-prod-mode-tab"
        },
        attrs=@html.Attrs::build().role("tab").aria_selected(active.to_string()),
        on_click=emit(ActionChosen(SetProductsMode(mode))),
        mode.label(),
      )
    })
    .collect()
  @html.div(
    class="mc-prod-mode-tabs",
    attrs=@html.Attrs::build().role("tablist").aria_label("Products views"),
    tabs,
  )
}
