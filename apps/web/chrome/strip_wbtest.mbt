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
  assert_eq(positions.length(), 7)
  for i in 1..<positions.length() {
    assert_true(positions[i - 1] >= 0 && positions[i - 1] < positions[i])
  }
  // The divider is after Delivery and before Knowledge.
  guard html.find("mc-strip-divider") is Some(divider_at) else {
    fail("the strip must have a divider")
  }
  assert_eq(count_of(html, "mc-strip-divider"), 1)
  assert_true(positions[3] < divider_at && divider_at < positions[4])
  // Settings is at the bottom, after the last item.
  guard html.find(Action::OpenSettings.title()) is Some(settings_at) else {
    fail("the strip must have Settings")
  }
  assert_true(settings_at > positions[6])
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
test "scenario Placeholder shows the name of the item and says that it is not ready" {
  let emit : @cmd.Emit[Msg] = @cmd.Emit(_ => @cmd.none)
  for item in [StripItem::Products, Agents, Process] {
    let model = apply_msgs(open_model(), [ActionChosen(SelectStripItem(item))])
    let html = main_content(model, emit).render_to_string()
    assert_true(html.contains(">\{item.label()}<"))
    assert_true(html.contains("This view is not ready."))
    assert_false(html.contains(perspective_panel_id))
  }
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
test "scenario No switch outside Delivery, and a switch of Build and Review in it" {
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
  let html = bar(delivery)
  assert_eq(count_of(html, "role=\"tab\""), 2)
  assert_true(html.contains("id=\"\{Perspective::Build.tab_id()}\""))
  assert_true(html.contains("id=\"\{Perspective::Review.tab_id()}\""))
  assert_false(html.contains("id=\"\{Perspective::Plan.tab_id()}\""))
  assert_false(html.contains("id=\"\{Perspective::Knowledge.tab_id()}\""))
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
    main.contains("aria-labelledby=\"\{Perspective::Review.tab_id()}\""),
  )
  let bar = shell_top_bar(delivery, emit, mac=false, has_project=true).render_to_string()
  assert_true(bar.contains("id=\"\{Perspective::Review.tab_id()}\""))
  for item in [StripItem::Intent, Knowledge] {
    let model = apply_msgs(open_model(), [ActionChosen(SelectStripItem(item))])
    let main = main_content(model, emit).render_to_string()
    assert_true(main.contains("aria-labelledby=\"\{item.button_id()}\""))
    assert_false(main.contains("role=\"tabpanel\""))
    assert_true(strip_html(model).contains("id=\"\{item.button_id()}\""))
  }
}
