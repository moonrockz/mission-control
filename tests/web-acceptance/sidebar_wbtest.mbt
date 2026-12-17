///|
priv struct SidebarWorld {
  mut model : @state.Model
}

///|
fn SidebarWorld::send(self : SidebarWorld, msg : @state.Msg) -> Unit {
  self.model = @state.step(self.model, msg).0
}

///|
impl @moonspec.World for SidebarWorld with fn configure(self, setup) {
  setup.given0("I open Settings from Delivery with my project list hidden", () => {
    self.send(ConnectionChanged(Connected))
    self.send(ActionChosen(SelectStripItem(Delivery)))
    self.send(ActionChosen(OpenSettings))
    @expect.expect(self.model.settings).to_equal(Open(Appearance))
  })
  setup.when0("I choose Icons only and press Escape", () => {
    self.send(SidebarPresentationChosen(IconsOnly))
    @expect.expect(self.model.strip).to_equal(Delivery)
    guard self.model.shortcut_msg(DismissOverlay) is Some(close) else {
      fail("Escape must close Settings")
    }
    self.send(close)
  })
  setup.then0("I can still switch views with the project list hidden", () => {
    @expect.expect(self.model.strip).to_equal(Delivery)
    for item in @state.StripItem::all() {
      guard self.model.shortcut_msg(SelectStrip(item)) is Some(select) else {
        fail("The shortcut for \{item.label()} must select its view")
      }
      self.send(select)
      @expect.expect_all(s => {
        s.expect(self.model.strip).to_equal(item)
        s.expect(self.model.sidebar_presentation).to_equal(IconsOnly)
        s.expect(self.model.primary_sidebar).to_equal(Hidden)
      })
    }
  })
}

///|
test "acceptance: the strip choice is independent of the project list" {
  let feature =
    #|Feature: Sidebar presentation
    #|  Scenario: Preview from Delivery
    #|    Given I open Settings from Delivery with my project list hidden
    #|    When I choose Icons only and press Escape
    #|    Then I can still switch views with the project list hidden
  @moonspec.run_or_fail_sync(
    () => SidebarWorld::{
      model: @state.Model(
        surface=Browser,
        instance=@app.InstanceName::of_channel(Stable),
        primary_sidebar=Hidden,
        window=Wide,
      ),
    },
    @moonspec.RunOptions([
      @moonspec.FeatureSource::Text("sidebar.feature", feature),
    ]),
  )
}
