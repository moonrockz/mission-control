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
            [@state.StripItem::Home, Products, Agents, Process, People].contains(
              item,
            ),
            label="item with a view of its own",
          ).to_be_true()
      }
    },
    count=100,
    seed=2026120902UL,
  )
}

///|
/// The parked folder after a list of clicks from `start`.
fn parked_after(
  start : @state.ParkedFolder,
  clicks : Array[Bool],
) -> @state.ParkedFolder {
  clicks.fold(init=start, (folder, click) => {
    if click {
      folder.other()
    } else {
      folder
    }
  })
}

///|
test "law: the parked folder survives its storage, and two clicks change nothing" {
  @expect.for_all(
    (input : (Bool, Array[Bool], String)) => {
      let start : @state.ParkedFolder = if input.0 {
        FolderOpen
      } else {
        FolderClosed
      }
      let end = parked_after(start, input.1)
      let clicks = input.1.iter().filter(click => click).count()
      @expect.expect_all(s => {
        s
        .expect(@state.ParkedFolder::of_stored(end.stored()), label="storage")
        .to_equal(end)
        s
        .expect(end == start, label="an even number of clicks")
        .to_equal(clicks % 2 == 0)
        s
        .expect(end.expanded() == "true", label="aria-expanded")
        .to_equal(end is FolderOpen)
        // A text that the page did not write is a closed folder.
        if input.2 != "open" {
          s
          .expect(@state.ParkedFolder::of_stored(input.2), label="other text")
          .to_equal(FolderClosed)
        }
      })
    },
    count=300U,
    max_size=20U,
  )
}

///|
test "law: the sidebar round-trips both choices and hides names only for icons-only" {
  @expect.for_all(
    (input : (Bool, String)) => {
      let choice : @state.SidebarPresentation = if input.0 {
        IconsOnly
      } else {
        IconsAndNames
      }
      @expect.expect_all(s => {
        s
        .expect(@state.SidebarPresentation::of_stored(choice.stored()))
        .to_equal(choice)
        s
        .expect(@state.SidebarPresentation::of_stored(input.1) is IconsOnly)
        .to_equal(input.1 == "icons-only")
      })
    },
    count=100,
    max_size=64,
    seed=2026121601UL,
  )
}
