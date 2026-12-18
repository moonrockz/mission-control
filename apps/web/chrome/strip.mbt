// The left strip of icons (design UI-1, UI-5): the strip items with a divider
// after `Knowledge`, and at the bottom `Settings` and the account item (ACC-2).

///|
/// Use the same spacing for Settings and the eight destinations.
fn strip_content(
  model : Model,
  icon : @assets.Icon,
  label : String,
) -> Array[@html.Html] {
  let content = [@assets.decorative_icon(icon, size=Xl)]
  if model.sidebar_presentation is IconsAndNames {
    content.push(@html.span(class="mc-strip-label", label))
  }
  content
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
    strip_content(model, item.icon(), item.label()),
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
  @html.nav(
    class=if model.sidebar_presentation is IconsAndNames {
      "mc-strip mc-strip-named"
    } else {
      "mc-strip"
    },
    attrs=@html.Attrs::build().aria_label("Main"),
    [
      @html.div(class="mc-strip-group", items),
      @html.div(class="mc-strip-group", [
        @html.button(
          class="mc-strip-item",
          title=Action::OpenSettings.title(),
          attrs=action_attrs(OpenSettings, model).aria_label(
            Action::OpenSettings.title(),
          ),
          on_click=emit(ActionChosen(OpenSettings)),
          strip_content(model, Settings, "Settings"),
        ),
        if model.strip is Home {
          @html.button(
            class="mc-strip-item",
            title=Action::StopApp.title(),
            attrs=action_attrs(StopApp, model).aria_label(
              Action::StopApp.title(),
            ),
            on_click=emit(ActionChosen(StopApp)),
            @assets.decorative_icon(Power, size=Xl),
          )
        } else {
          @html.nothing
        },
        account_item(model, emit),
      ]),
    ],
  )
}

///|
/// The account item, the last item of the strip (design ACC-2). It shows the
/// initials of the active profile in a circle and opens the account menu.
fn account_item(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let active = model.active_profile()
  let (label, initials) = match active {
    Some(profile) =>
      (
        @state.account_label(profile),
        @state.profile_initials(profile.display_name),
      )
    None => ("Account", "")
  }
  @html.div(class="mc-account", [
    @rui.popover_trigger(
      target_id=@state.account_menu_id,
      id=@state.account_item_id,
      open=model.account_menu_open,
      variant=Ghost,
      size=Icon,
      class="mc-strip-item mc-account-item",
      title=label,
      attrs=@html.Attrs::build().aria_label(label),
      on_click=@rui.popover_toggle(@state.account_menu_id),
      @html.span(
        class="mc-account-initials",
        attrs=@html.Attrs::build().aria_hidden("true"),
        initials,
      ),
    ),
    @rui.popover_content(
      id=@state.account_menu_id,
      trigger_id=@state.account_item_id,
      open=model.account_menu_open,
      side=Right,
      align=End,
      initial_focus=false,
      description_id=@state.account_note_id,
      class="mc-account-menu",
      attrs=@html.Attrs::build().aria_label("Account"),
      account_menu_rows(model, active, emit),
    ),
  ])
}

///|
/// Keep the Default persona independent of profile availability and identity.
fn perspective_picker(model : Model, emit : @cmd.Emit[Msg]) -> @html.Html {
  let personas = @state.HomePersona::all()
  @html.label(class="mc-account-perspective", [
    @html.text("Default persona"),
    @html.select(
      attrs=@html.Attrs::build().aria_label("Default persona"),
      on_change=@cmd.Emit(key => {
        match personas.iter().find_first(p => p.key() == key) {
          Some(persona) => emit(ActionChosen(SetHomePersona(persona)))
          None => @cmd.none
        }
      }),
      personas
      .iter()
      .map(p => {
        @html.option(value=p.key(), selected=p == model.home_persona, p.label())
      })
      .collect(),
    ),
  ])
}

///|
fn account_menu_rows(
  model : Model,
  active : @app.Profile?,
  emit : @cmd.Emit[Msg],
) -> Array[@html.Html] {
  let demo = model.demo_project() is Some(_)
  let rows : Array[@html.Html] = [perspective_picker(model, emit)]
  if model.account_menu_open {
    rows.push(
      @html.button(
        type_="button",
        class="mc-account-row",
        disabled=demo,
        on_click=emit(SetupChanged(Account(Profile))),
        "My profile and identities",
      ),
    )
    rows.push(
      @html.button(
        type_="button",
        class="mc-account-row",
        disabled=demo,
        on_click=emit(SetupChanged(Account(Teams))),
        "My teams",
      ),
    )
  }
  match model.profiles {
    Ready(_) =>
      for profile in model.profile_list() {
        let id = profile.id
        let detail = match profile.detail {
          Some(detail) => @html.span(class="mc-account-detail mc-cut", detail)
          None => @html.nothing
        }
        rows.push(
          @html.label(class="mc-account-row", [
            @html.input(
              input_type=Radio,
              name="mc-profile",
              value=id.to_string(),
              checked=active.map(a => a.id == id).unwrap_or(false),
              on_change=@cmd.Emit(_ => emit(ProfileChosen(id))),
            ),
            @html.span(class="mc-account-text", [
              @html.span(class="mc-account-name mc-cut", profile.display_name),
              @html.span(
                class="mc-account-source",
                @state.profile_source_label(profile.source),
              ),
              detail,
            ]),
          ]),
        )
      }
    Failed(text) => rows.push(@html.p(class="mc-account-status", text))
    Idle | Loading =>
      rows.push(@html.p(class="mc-account-status", "Reading the profiles."))
  }
  rows.push(
    @html.p(
      id=@state.account_note_id,
      class="mc-account-note",
      if demo {
        "Exit the offline demo to manage your profile and teams."
      } else {
        "Display profiles change the initials here. Verify your identity in Account."
      },
    ),
  )
  if model.account_menu_open {
    rows.push(
      @html.div(class="mc-account-session", [
        @html.p(class="mc-account-status", [
          @html.text("Signed in to "),
          @html.b(model.instance.to_string()),
          @html.text(" from this computer."),
        ]),
        @rui.button(
          variant=Outline,
          size=Sm,
          attrs=action_attrs(SignOut, model),
          // WebKit gives the first Escape to a menu that is open below a dialog. The
          // end of the menu also gives the focus back to the account item.
          on_click=@cmd.batch([
            @rui.popover_close(@state.account_menu_id),
            emit(ActionChosen(SignOut)),
          ]),
          Action::SignOut.title(),
        ),
      ]),
    )
  }
  rows
}
