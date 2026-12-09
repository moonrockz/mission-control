// Laws of the left strip on top of the perspectives (design UI-1).

///|
let strip_perspectives : ReadOnlyArray[@state.Perspective] = [
  Plan,
  Build,
  Review,
  Knowledge,
]

///|
let strip_delivery_views : ReadOnlyArray[@state.DeliveryView] = [
  DeliveryBuild,
  DeliveryReview,
]

///|
test "law: the strip item of a perspective maps back to that perspective" {
  @expect.for_all(
    (pair : (UInt32, UInt32)) => {
      let perspective = strip_perspectives[pick(
          pair.0,
          strip_perspectives.length(),
        )]
      let other = strip_delivery_views[pick(
          pair.1,
          strip_delivery_views.length(),
        )]
      // The last view of Delivery is the perspective itself when it is in Delivery.
      let delivery = @state.DeliveryView::of_perspective(perspective).unwrap_or(
        other,
      )
      let item = @state.StripItem::of_perspective(perspective)
      @expect.expect_all(s => {
        s
        .expect(item.perspective(delivery), label="item maps back")
        .to_equal(Some(perspective))
        s
        .expect(@state.StripItem::all().contains(item), label="item is shown")
        .to_be_true()
      })
    },
    count=100,
    seed=2026120901UL,
  )
}

///|
test "law: a strip item with a perspective is the item of that perspective" {
  @expect.for_all(
    (pair : (UInt32, UInt32)) => {
      let items = @state.StripItem::all()
      let item = items[pick(pair.0, items.length())]
      let delivery = strip_delivery_views[pick(
          pair.1,
          strip_delivery_views.length(),
        )]
      match item.perspective(delivery) {
        Some(perspective) =>
          @expect.expect(
            @state.StripItem::of_perspective(perspective),
            label="item of the perspective",
          ).to_equal(item)
        None =>
          @expect.expect(
            [@state.StripItem::Home, Products, Agents, Process].contains(item),
            label="item with a view of its own",
          ).to_be_true()
      }
    },
    count=100,
    seed=2026120902UL,
  )
}
