// Whitebox tests for the left strip of icons (spec `app/workspace-shell`, "Left
// strip of icons", "Strip items open views" and "Activity perspectives").

///|
fn strip_html(model : Model) -> String {
  strip_view(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
}

///|
fn count_of(text : String, part : String) -> Int32 {
  text.split(part).count() - 1
}

///|
fn open_model() -> Model raise {
  apply_msgs(connected_model(), [HashChanged(ProjectRoute(make_id(2)))])
}

///|
test "scenario Items and divider" {
  let html = strip_html(connected_model())
  assert_true(html.contains("aria-label=\"Main\""))
  let positions = StripItem::all().map(item => {
    html.find("id=\"\{item.button_id()}\"").unwrap_or(-1)
  })
  assert_eq(positions.length(), 8)
  for i in 1..<positions.length() {
    assert_true(positions[i - 1] >= 0 && positions[i - 1] < positions[i])
  }
  // The divider is after Knowledge and before Linked Data.
  guard html.find("mc-strip-divider") is Some(divider_at) else {
    fail("the strip must have a divider")
  }
  assert_eq(count_of(html, "mc-strip-divider"), 1)
  assert_true(positions[4] < divider_at && divider_at < positions[5])
  // Settings is at the bottom, after the last item.
  guard html.find(Action::OpenSettings.title()) is Some(settings_at) else {
    fail("the strip must have Settings")
  }
  assert_true(settings_at > positions[7])
}

///|
test "each strip item has a name, and a tooltip with its name and its key" {
  let html = strip_html(connected_model())
  for item in StripItem::all() {
    assert_true(html.contains("aria-label=\"\{item.label()}\""))
    assert_true(html.contains("title=\"\{item.label()} (\{item.key()})\""))
    assert_true(html.contains("aria-keyshortcuts=\"\{item.key()}\""))
  }
}

///|
test "scenario Current item for a screen reader" {
  let model = apply_msgs(open_model(), [ActionChosen(SelectStripItem(Delivery))])
  let html = strip_html(model)
  assert_eq(count_of(html, "aria-current=\"page\""), 1)
  let buttons = html.split("<button").map(part => part.to_owned()).to_array()
  let current = buttons.filter(part => part.contains("aria-current=\"page\""))
  assert_eq(current.length(), 1)
  assert_true(current[0].contains("id=\"\{StripItem::Delivery.button_id()}\""))
}

///|
test "scenario Settings at the bottom keeps the selected item" {
  let model = apply_msgs(open_model(), [
    ActionChosen(SelectStripItem(Knowledge)),
    ActionChosen(OpenSettings),
  ])
  assert_true(model.settings is Open(_))
  assert_eq(model.strip, Knowledge)
  let html = strip_html(model)
  assert_eq(count_of(html, "aria-current=\"page\""), 1)
}

///|
test "scenario Agents opens its own canvas" {
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let agents = apply_msgs(open_model(), [ActionChosen(SelectStripItem(Agents))])
  assert_true(
    main_content(agents, emit, agents_view=@html.p("Agents canvas"))
    .render_to_string()
    .contains("Agents canvas"),
  )
}

///|
test "scenario Process opens Automation and keeps shortcut 7" {
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let model = apply_msgs(open_model(), [ActionChosen(SelectStripItem(Process))])
  let html = main_content(model, emit).render_to_string()
  assert_true(html.contains(">Automation<"))
  assert_true(html.contains("New rule"))
  assert_false(html.contains("This view is not ready."))
  assert_eq(model.strip.key(), "7")
}

///|
test "scenario Products opens products_view when a project is open and asks for a project when none is open" {
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let open_m = apply_msgs(open_model(), [
    ActionChosen(SelectStripItem(Products)),
  ])
  let open_html = main_content(
    open_m,
    emit,
    products_view=@html.p("Products workspace canvas"),
  ).render_to_string()
  assert_true(open_html.contains("Products workspace canvas"))
  assert_false(open_html.contains("This view is not ready."))

  let no_proj = apply_msgs(connected_model(), [
    ActionChosen(SelectStripItem(Products)),
  ])
  assert_eq(no_proj.strip, Products)
  let no_proj_html = main_content(no_proj, emit).render_to_string()
  assert_true(no_proj_html.contains("Select a project"))
  assert_false(no_proj_html.contains("This view is not ready."))
}

///|
test "scenario No open project asks for a project" {
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let model = apply_msgs(connected_model(), [
    ActionChosen(SelectStripItem(Intent)),
  ])
  assert_eq(model.strip, Intent)
  let html = main_content(model, emit).render_to_string()
  assert_true(html.contains("Select a project"))
}

///|
test "Delivery has four tabs across plans and run views" {
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let bar = model => {
    shell_top_bar(model, emit, mac=false, has_project=true).render_to_string()
  }
  let intent = apply_msgs(open_model(), [ActionChosen(SelectStripItem(Intent))])
  assert_false(bar(intent).contains("role=\"tablist\""))
  let knowledge = apply_msgs(open_model(), [
    ActionChosen(SelectStripItem(Knowledge)),
  ])
  assert_false(bar(knowledge).contains("role=\"tablist\""))
  let delivery = apply_msgs(open_model(), [
    ActionChosen(SelectStripItem(Delivery)),
  ])
  let html = delivery_planning_view(delivery, emit, @html.nothing).render_to_string()
  assert_eq(count_of(html, "role=\"tab\""), 5)
  assert_true(html.contains("Roadmaps"))
  assert_true(html.contains("Milestones"))
  assert_true(html.contains("Campaigns"))
  assert_true(html.contains("Entire suite"))
  assert_true(html.contains("id=\"\{@state.Perspective::Build.tab_id()}\""))
  assert_true(html.contains("id=\"\{@state.Perspective::Review.tab_id()}\""))
  assert_false(html.contains("id=\"\{@state.Perspective::Plan.tab_id()}\""))
  assert_false(
    html.contains("id=\"\{@state.Perspective::Knowledge.tab_id()}\""),
  )
}

///|
test "the panel of the perspective is labelled by an element of the page" {
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  let delivery = apply_msgs(open_model(), [
    ActionChosen(SelectStripItem(Delivery)),
    ActionChosen(SetPerspective(Review)),
  ])
  let main = main_content(delivery, emit).render_to_string()
  assert_true(
    main.contains("aria-labelledby=\"\{@state.Perspective::Review.tab_id()}\""),
  )
  let bar = shell_top_bar(delivery, emit, mac=false, has_project=true).render_to_string()
  assert_eq(count_of(bar, "role=\"tab\""), 5)
  assert_true(bar.contains("id=\"\{@state.Perspective::Review.tab_id()}\""))
  for item in [StripItem::Intent, Knowledge] {
    let model = apply_msgs(open_model(), [ActionChosen(SelectStripItem(item))])
    let main = main_content(model, emit).render_to_string()
    assert_true(main.contains("aria-labelledby=\"\{item.button_id()}\""))
    assert_false(main.contains("role=\"tabpanel\""))
    assert_true(strip_html(model).contains("id=\"\{item.button_id()}\""))
  }
}

///|
/// The profiles of the server: the Git profile `Mona Lisa` (the default), the
/// GitHub profile `octocat`, and the local profile `mona`.
fn sample_profiles() -> @app.Profiles raise {
  let mona = @app.ProfileId("git:mona@example.com")
  @app.Profiles(
    [
      @app.Profile(
        id=mona,
        display_name="Mona Lisa",
        detail=Some("mona@example.com"),
        source=Git,
      ),
      @app.Profile(
        id=@app.ProfileId("github:octocat"),
        display_name="octocat",
        detail=None,
        source=GitHub,
      ),
      @app.Profile(
        id=@app.ProfileId("local:mona"),
        display_name="mona",
        detail=None,
        source=Local,
      ),
    ],
    default=Some(mona),
  )
}

///|
fn account_model() -> Model raise {
  apply_msgs(connected_model(), [ProfilesListed(sample_profiles())])
}

///|
fn account_trigger(html : String) -> String raise {
  let buttons = html.split("<button").map(part => part.to_owned()).to_array()
  guard buttons.filter(part => part.contains("id=\"mc-account-item\""))
    is [trigger] else {
    fail("the strip must have one account item")
  }
  guard trigger.split("</button>").next() is Some(trigger) else {
    fail("the account item must end")
  }
  trigger.to_owned()
}

///|
test "scenario Initials: the account item shows ML with its accessible name" {
  let html = strip_html(account_model())
  let trigger = account_trigger(html)
  assert_true(trigger.contains("aria-label=\"Account: Mona Lisa (Git)\""))
  assert_true(trigger.contains(">ML</span>"))
  assert_true(trigger.contains("aria-controls=\"mc-account-menu\""))
}

///|
test "the account item is the last item of the strip, below Settings" {
  let html = strip_html(account_model())
  guard html.find(Action::OpenSettings.title()) is Some(settings_at) else {
    fail("the strip must have Settings")
  }
  guard html.find("id=\"mc-account-item\"") is Some(account_at) else {
    fail("the strip must have the account item")
  }
  assert_true(settings_at < account_at)
  assert_eq(count_of(html, "<button"), 10)
  assert_true(html.rev_find("<button").unwrap_or(-1) < account_at)
}

///|
test "scenario Menu: the menu lists the profiles with their sources and distinguishes display profiles from identity verification" {
  let html = strip_html(apply_msgs(account_model(), [AccountMenuChanged(true)]))
  assert_true(account_trigger(html).contains("aria-expanded=\"true\""))
  guard html.find("id=\"mc-account-menu\"") is Some(menu_at) else {
    fail("the strip must have the account menu")
  }
  let menu = html.clamped_view(start=menu_at)
  assert_eq(count_of(menu.to_owned(), "type=\"radio\""), 3)
  for
    part in [
      "Mona Lisa", "mona@example.com", ">Git<", "octocat", ">GitHub<", ">Local<",
    ] {
    assert_true(menu.contains(part))
  }
  assert_true(
    menu.contains(
      "Display profiles change the initials here. Verify your identity in Account.",
    ),
  )
  assert_true(html.contains("aria-describedby=\"mc-account-note\""))
  // The active profile has the mark.
  let radios = menu.split("<input").map(part => part.to_owned()).to_array()
  let checked = radios.filter(part => part.contains("checked"))
  assert_eq(checked.length(), 1)
  assert_true(checked[0].contains("value=\"git:mona@example.com\""))
}

///|
test "the open account menu names the instance and offers sign-out" {
  let html = strip_html(apply_msgs(account_model(), [AccountMenuChanged(true)]))
  let menu = html_part(html, "id=\"mc-account-menu\"", "</nav>")
  assert_true(menu.contains("Signed in to <b>stable</b> from this computer."))
  assert_true(menu.contains(">Sign out</button>"))
  // A closed menu has no button that the keyboard can find.
  assert_false(strip_html(account_model()).contains("Sign out"))
}

///|
test "the sign-out dialog says what ends, and shows each state" {
  let html = (model : Model) => {
    sign_out_dialog(model, @cmd.Emit(_ => @cmd.none)).render_to_string()
  }
  let asking = apply_msgs(account_model(), [ActionChosen(SignOut)])
  assert_false(html(account_model()).contains("Sign out"))
  for
    text in [
      "Sign out of this browser?", "text that you did not save is lost", "the command line stay signed in",
    ] {
    assert_true(html(asking).contains(text), msg=text)
  }
  let desktop = apply_msgs(connected_model(surface=Desktop), [
    ActionChosen(SignOut),
  ])
  assert_true(html(desktop).contains("Sign out of this window?"))
  let ending = apply_msgs(asking, [SignOutConfirmed])
  assert_true(html(ending).contains("Signing out…"))
  assert_eq(count_of(html(ending), "disabled"), 2)
  let failed = apply_msgs(ending, [SignOutFailed("No answer.")])
  assert_true(html(failed).contains("No answer."))
  assert_false(html(failed).contains("disabled"))
}

///|
test "a chosen profile moves the mark and the initials" {
  let model = apply_msgs(account_model(), [
    ProfileChosen(@app.ProfileId("local:mona")),
  ])
  let html = strip_html(model)
  let trigger = account_trigger(html)
  assert_true(trigger.contains("aria-label=\"Account: mona (Local)\""))
  assert_true(trigger.contains(">M</span>"))
  let radios = html.split("<input").map(part => part.to_owned()).to_array()
  let checked = radios.filter(part => part.contains("checked"))
  assert_eq(checked.length(), 1)
  assert_true(checked[0].contains("value=\"local:mona\""))
}

///|
test "before the reply the account item has the name Account" {
  let html = strip_html(connected_model())
  assert_true(account_trigger(html).contains("aria-label=\"Account\""))
  assert_true(html.contains("Reading the profiles."))
}

///|
test "Account offers every Default persona before profiles load and keeps the chosen profile" {
  let html = strip_html(open_model())
  assert_true(html.contains("Default persona"))
  for persona in @state.HomePersona::all() {
    assert_true(html.contains(persona.label()))
  }
  let before = account_model()
  let after = @state.step(before, ActionChosen(SetHomePersona(Architect))).0
  assert_eq(after.active_profile(), before.active_profile())
  assert_eq(after.home_persona, Architect)
}
