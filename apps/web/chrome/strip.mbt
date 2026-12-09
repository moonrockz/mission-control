// The left strip of icons (design UI-1, UI-5): the strip items with a divider
// after `Delivery`, and at the bottom `Settings`.

///|
/// The icon of a strip item.
fn strip_icon(item : StripItem) -> @assets.Icon {
  match item {
    Home => House
    Products => Package
    Intent => Target
    Delivery => Branch
    Knowledge => BookOpen
    Agents => Bot
    Process => Workflow
  }
}

///|
/// The button of one strip item. Its tooltip has its name and its key, and the
/// selected item is the current page.
fn strip_button(
  item : StripItem,
  model : Model,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let action = Action::SelectStripItem(item)
  let attrs = action_attrs(action, model)
    .aria_label(item.label())
    .aria_keyshortcuts(item.key())
  let attrs = if model.strip == item {
    attrs.aria_current("page")
  } else {
    attrs
  }
  @html.button(
    id=item.button_id(),
    class="mc-strip-item",
    title="\{item.label()} (\{item.key()})",
    attrs~,
    on_click=emit(ActionChosen(action)),
    @assets.decorative_icon(strip_icon(item), size=Xl),
  )
}

///|
/// The left strip, a navigation landmark with the name `Main`.
fn strip_view(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let items : Array[@html.Html] = []
  for item in StripItem::all() {
    items.push(strip_button(item, model, emit))
    if item.divider_after() {
      items.push(@html.hr(class="mc-strip-divider"))
    }
  }
  @html.nav(class="mc-strip", attrs=@html.Attrs::build().aria_label("Main"), [
    @html.div(class="mc-strip-group", items),
    @html.div(class="mc-strip-group", [
      @html.button(
        class="mc-strip-item",
        title=Action::OpenSettings.title(),
        attrs=action_attrs(OpenSettings, model).aria_label(
          Action::OpenSettings.title(),
        ),
        on_click=emit(ActionChosen(OpenSettings)),
        @assets.decorative_icon(Settings, size=Xl),
      ),
    ]),
  ])
}

///|
/// The main area of a strip item with a view of its own. The views are not
/// ready in this version.
fn strip_placeholder(item : StripItem) -> @html.Html {
  message_view(item.label(), "This view is not ready.", @html.nothing)
}
