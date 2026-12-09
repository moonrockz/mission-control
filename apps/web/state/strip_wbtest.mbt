// Whitebox tests for the left strip on top of the perspectives (design UI-1,
// spec `app/workspace-shell` "Strip items open views").

///|
/// A connected view with the project `research` open.
fn open_view() -> TestView raise {
  let view = connected_view()
  view.send(HashChanged(ProjectRoute(id(1))))
  view.take_page() |> ignore
  view
}

///|
test "each perspective has a strip item that shows it again" {
  for perspective in [Plan, Build, Review, Knowledge] {
    let item = StripItem::of_perspective(perspective)
    let delivery = DeliveryView::of_perspective(perspective).unwrap_or(
      DeliveryBuild,
    )
    assert_eq(item.perspective(delivery), Some(perspective))
  }
  assert_eq(StripItem::all().map(StripItem::key), [
    "1", "2", "3", "4", "5", "6", "7",
  ])
  for item in StripItem::all() {
    assert_eq(StripItem::of_key(item.key()), Some(item))
  }
  assert_eq(StripItem::of_key("8"), None)
  assert_eq(StripItem::all().filter(StripItem::divider_after), [Delivery])
}

///|
test "scenario Intent opens Plan" {
  let view = open_view()
  view.send(ActionChosen(SetPerspective(Knowledge)))
  view.send(ActionChosen(SelectStripItem(Intent)))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.perspective, Plan)
  assert_eq(view.model.open_id(), Some(id(1)))
}

///|
test "scenario Placeholder: Process keeps the project and the perspective" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Process)))
  assert_eq(view.model.strip, Process)
  assert_eq(view.model.perspective, Plan)
  assert_eq(view.model.open_id(), Some(id(1)))
  // Agents shows its placeholder and does not open the drawer.
  view.send(ActionChosen(SelectStripItem(Agents)))
  assert_eq(view.model.strip, Agents)
  assert_false(view.model.agents.open)
}

///|
test "scenario No open project: the strip marks Intent alone" {
  let view = connected_view()
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.send(ActionChosen(SelectStripItem(Intent)))
  assert_eq(view.model.strip, Intent)
  assert_eq(view.model.open_id(), None)
  assert_eq(view.model.perspective, Plan)
  assert_eq(view.take_page(), [])
}

///|
test "scenario Jump to Review keeps the strip correct" {
  let view = open_view()
  assert_eq(view.model.strip, Intent)
  view.send(LivePacketOpened("chg-audit", 1))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
}

///|
test "Delivery opens Build, then the last of Build and Review" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.perspective, Build)
  view.send(ActionChosen(SetPerspective(Review)))
  assert_eq(view.model.delivery_view, DeliveryReview)
  view.send(ActionChosen(SelectStripItem(Knowledge)))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.delivery_view, DeliveryReview)
  view.send(ActionChosen(SelectStripItem(Delivery)))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
}

///|
test "Back returns to the strip item of the last step" {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Products)))
  view.send(ActionChosen(SelectStripItem(Delivery)))
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Products)
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Intent)
  view.send(ActionChosen(NavigateForward))
  assert_eq(view.model.strip, Products)
}

///|
/// The view with the project `research` open and the strip on `Products`, so
/// that each step must change the strip.
fn products_view() -> TestView raise {
  let view = open_view()
  view.send(ActionChosen(SelectStripItem(Products)))
  view
}

///|
test "step 1 of 9: SetPerspective sets the strip" {
  let view = products_view()
  view.send(ActionChosen(SetPerspective(Build)))
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.delivery_view, DeliveryBuild)
}

///|
test "step 2 of 9: JumpToSymbol sets the strip" {
  let view = products_view()
  view.send(
    ActionChosen(JumpToSymbol(iri="urn:x:pan", label="PAN", kind="Concept")),
  )
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 3 of 9: JumpToSpec sets the strip and the last Delivery view" {
  let view = products_view()
  view.send(
    ActionChosen(JumpToSpec(index=0, title="Spec", path="openspec/specs/a.md")),
  )
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.delivery_view, DeliveryReview)
}

///|
test "step 4 of 9: JumpToKbDoc sets the strip" {
  let view = products_view()
  view.send(
    ActionChosen(JumpToKbDoc(doc_id="kb-1", title="Runbook", path="kb/run.md")),
  )
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 5 of 9: SetKnowledgeView sets the strip" {
  let view = products_view()
  view.send(ActionChosen(SetKnowledgeView(Rules)))
  assert_eq(view.model.knowledge_view, Rules)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 6 of 9: LivePacketOpened sets the strip" {
  let view = products_view()
  view.send(LivePacketOpened("chg-audit", 2))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
  assert_eq(view.model.delivery_view, DeliveryReview)
}

///|
test "step 7 of 9: LiveSpecOpened sets the strip" {
  let view = products_view()
  view.send(LiveSpecOpened(0))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
}

///|
test "step 8 of 9: OpenConceptInDictionary sets the strip" {
  let view = products_view()
  view.send(OpenConceptInDictionary(Pan))
  assert_eq(view.model.perspective, Knowledge)
  assert_eq(view.model.strip, Knowledge)
}

///|
test "step 9 of 9: OpenBacklinkInReview sets the strip" {
  let view = products_view()
  view.send(OpenBacklinkInReview(ChgRefund, Spec))
  assert_eq(view.model.perspective, Review)
  assert_eq(view.model.strip, Delivery)
  // Back from the jump gives the item before it.
  view.send(ActionChosen(NavigateBack))
  assert_eq(view.model.strip, Products)
}
