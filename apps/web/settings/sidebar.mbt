///|
/// A small example of the strip next to the work area. The button names the
/// choice, so the example does not repeat the destinations to a screen reader.
fn sidebar_example(choice : @state.SidebarPresentation) -> @html.Html {
  let items : Array[@html.Html] = []
  for item in [@state.StripItem::Home, Products, Intent] {
    items.push(
      @html.span(class="mc-sidebar-mini", [
        @assets.decorative_icon(item.icon(), size=Lg),
        if choice is IconsAndNames {
          @html.text(item.label())
        } else {
          @html.nothing
        },
      ]),
    )
  }
  @html.span(
    class="mc-sidebar-example",
    attrs=@html.Attrs::build().aria_hidden("true"),
    [
      @html.span(class="mc-sidebar-mini-strip", items),
      @html.span(class="mc-sidebar-mini-page", [
        @html.span(class="mc-sidebar-mini-line", ""),
        @html.span(class="mc-sidebar-mini-row", ""),
      ]),
    ],
  )
}

///|
fn sidebar_choices(
  selected : @state.SidebarPresentation,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let options : Array[@html.Html] = []
  for choice in [@state.SidebarPresentation::IconsAndNames, IconsOnly] {
    let label = match choice {
      IconsAndNames => "Icons and names"
      IconsOnly => "Icons only"
    }
    let active = choice == selected
    options.push(
      @html.button(
        class="mc-sidebar-choice",
        attrs=@html.Attrs::build().aria_pressed(active.to_string()),
        on_click=emit(SidebarPresentationChosen(choice)),
        [
          @html.span(class="mc-sidebar-choice-title", [
            @html.text(label),
            @html.span(
              class="mc-sidebar-mark",
              if active {
                @assets.decorative_icon(Check, size=Sm)
              } else {
                @html.nothing
              },
            ),
          ]),
          sidebar_example(choice),
        ],
      ),
    )
  }
  @html.div([
    @html.h3(id="mc-sidebar-heading", class="mc-sidebar-heading", "Sidebar"),
    @html.div(
      class="mc-sidebar-choices",
      attrs=@html.Attrs::build()
        .role("group")
        .aria_labelledby("mc-sidebar-heading"),
      options,
    ),
  ])
}
