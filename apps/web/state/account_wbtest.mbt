// The account item and the choice of the active profile (spec `app/account`,
// design ACC-2).

///|
fn mona_id() -> @app.ProfileId raise {
  @app.ProfileId::ProfileId("git:mona@example.com")
}

///|
fn octocat_id() -> @app.ProfileId raise {
  @app.ProfileId::ProfileId("github:octocat")
}

///|
fn local_id() -> @app.ProfileId raise {
  @app.ProfileId::ProfileId("local:mona")
}

///|
/// The profiles of the server: the Git profile `Mona Lisa` (the default), the
/// GitHub profile `octocat`, and the local profile `mona`.
fn profiles(github~ : Bool = true) -> @app.Profiles raise {
  let list = [
    @app.Profile::Profile(
      id=mona_id(),
      display_name="Mona Lisa",
      detail=Some("mona@example.com"),
      source=Git,
    ),
  ]
  if github {
    list.push(
      @app.Profile::Profile(
        id=octocat_id(),
        display_name="octocat",
        detail=None,
        source=GitHub,
      ),
    )
  }
  list.push(
    @app.Profile::Profile(
      id=local_id(),
      display_name="mona",
      detail=None,
      source=Local,
    ),
  )
  @app.Profiles(ReadOnlyArray::from_array(list), default=Some(mona_id()))
}

///|
fn active_id(model : Model) -> @app.ProfileId? {
  model.active_profile().map(profile => profile.id)
}

///|
test "the page asks for the profiles one time when it connects" {
  let view = TestView()
  view.send(ConnectionChanged(Connected))
  assert_true(view.waiting().contains(@app.wire_name("list_profiles")))
  assert_eq(view.model.profiles, Loading)
  view.reply("list_profiles", profiles())
  assert_eq(view.model.profiles, Ready(profiles()))
  view.send(ConnectionChanged(Reconnecting))
  view.send(ConnectionChanged(Connected))
  assert_false(view.waiting().contains(@app.wire_name("list_profiles")))
}

///|
test "a failed read of the profiles is asked again at the next connection" {
  let view = TestView()
  view.send(ConnectionChanged(Connected))
  view.refuse("list_profiles", "The profiles are not available.")
  assert_eq(view.model.profiles, Failed("The profiles are not available."))
  assert_eq(view.model.active_profile(), None)
  view.send(ConnectionChanged(Reconnecting))
  view.send(ConnectionChanged(Connected))
  assert_true(view.waiting().contains(@app.wire_name("list_profiles")))
}

///|
test "scenario Initials: the Git profile Mona Lisa gives ML" {
  let view = connected_view()
  guard view.model.active_profile() is Some(profile) else {
    fail("no active profile")
  }
  assert_eq(profile_initials(profile.display_name), "ML")
  assert_eq(account_label(profile), "Account: Mona Lisa (Git)")
}

///|
test "the initials are the first letters of the first two words, in upper case" {
  assert_eq(profile_initials("Mona Lisa"), "ML")
  assert_eq(profile_initials("octocat"), "O")
  assert_eq(profile_initials("  ada  byron lovelace "), "AB")
  assert_eq(profile_initials(""), "")
}

///|
test "scenario Choice survives a reload: the kept Local profile is active" {
  let view = connected_view()
  view.send(ProfileChosen(local_id()))
  assert_eq(active_id(view.model), Some(local_id()))
  let kept = view
    .take_page()
    .filter_map(effect => {
      match effect {
        StoreProfile(id) => Some(id)
        _ => None
      }
    })
  assert_eq(kept, [local_id()])
  // The next page reads the kept text.
  let reload = TestView(
    chosen_profile=profile_of_stored(local_id().to_string()),
  )
  reload.send(ConnectionChanged(Connected))
  reload.reply("list_profiles", profiles())
  assert_eq(active_id(reload.model), Some(local_id()))
}

///|
test "scenario Kept profile is gone: the default profile is active" {
  let view = TestView(chosen_profile=Some(octocat_id()))
  view.send(ConnectionChanged(Connected))
  view.reply("list_profiles", profiles(github=false))
  assert_eq(active_id(view.model), Some(mona_id()))
}

///|
test "a profile that is not in the reply is not chosen and not kept" {
  let view = connected_view()
  view.send(ProfileChosen(@app.ProfileId::ProfileId("github:someone")))
  assert_eq(view.model.chosen_profile, None)
  assert_eq(view.take_page(), [])
  assert_eq(active_id(view.model), Some(mona_id()))
}

///|
test "a kept text that is not a profile ID gives no choice" {
  assert_eq(profile_of_stored(""), None)
  assert_eq(profile_of_stored("mona"), None)
  assert_eq(profile_of_stored("git:mona@example.com"), Some(mona_id()))
}

///|
test "the account menu follows the open state of the browser" {
  let view = connected_view()
  assert_false(view.model.account_menu_open)
  view.send(AccountMenuChanged(true))
  assert_true(view.model.account_menu_open)
  view.send(AccountMenuChanged(false))
  assert_false(view.model.account_menu_open)
}

///|
test "scenario Comment author: a new comment is the same after a change of profile" {
  let (before, _) = comments_view(threads=[])
  before.send(CommentActionTaken(NewCommentTyped("Needs a diagram.")))
  before.send(CommentActionTaken(NewCommentSubmitted))
  let (after, _) = comments_view(threads=[])
  after.send(ProfileChosen(octocat_id()))
  assert_eq(active_id(after.model), Some(octocat_id()))
  after.send(CommentActionTaken(NewCommentTyped("Needs a diagram.")))
  after.send(CommentActionTaken(NewCommentSubmitted))
  assert_eq(after.request("add_comment"), before.request("add_comment"))
}
