// The account item of the strip (design ACC-2). Mission Control has no user
// accounts: the item shows a profile of the person who uses this computer, and
// the profile changes nothing else (spec `app/account`).

///|
/// The profiles of the server, as the page knows them.
#derive(Eq, Debug)
pub(all) enum ProfilesLoad {
  /// The page did not ask yet.
  Idle
  /// The page asked and has no reply.
  Loading
  Ready(@app.Profiles)
  /// The call failed. The text is for the user.
  Failed(String)
}

///|
pub extend ProfilesLoad with Eq::{equal, not_equal}

///|
pub extend ProfilesLoad with @debug.Debug::{to_repr}

///|
/// The key of the chosen profile in the storage of the browser.
pub let profile_key : String = "mission-control-profile"

///|
/// The DOM ID of the account item, which opens the account menu.
pub let account_item_id : String = "mc-account-item"

///|
/// The DOM ID of the account menu.
pub let account_menu_id : String = "mc-account-menu"

///|
/// The DOM ID of the text of the account menu that says that accounts are not ready.
pub let account_note_id : String = "mc-account-note"

///|
/// The chosen profile from the text that the browser kept. A text that is not a
/// profile ID, also the empty text of a browser that kept nothing, gives `None`.
pub fn profile_of_stored(text : String) -> @app.ProfileId? {
  Some(@app.ProfileId(text)) catch {
    _ => None
  }
}

///|
/// The name of the source of a profile, for the user.
pub fn profile_source_label(source : @app.ProfileKind) -> String {
  match source {
    GitHub => "GitHub"
    Git => "Git"
    Local => "Local"
  }
}

///|
/// The initials of a name: the first letter of its first two words, in upper
/// case. `Mona Lisa` gives `ML`, and `octocat` gives `O`.
pub fn profile_initials(name : String) -> String {
  let initials = StringBuilder()
  let mut count = 0
  for word in name.split(" ") {
    guard count < 2 else { break }
    match word.iter().find_first(ch => !ch.is_whitespace()) {
      Some(ch) => {
        initials.write_char(
          if ch >= 'a' && ch <= 'z' {
            (ch.to_int() - 32).unsafe_to_char()
          } else {
            ch
          },
        )
        count += 1
      }
      None => ()
    }
  }
  initials.to_string()
}

///|
/// The accessible name of the account item for a profile, such as
/// `Account: Mona Lisa (Git)`.
pub fn account_label(profile : @app.Profile) -> String {
  "Account: \{profile.display_name} (\{profile_source_label(profile.source)})"
}

///|
/// The profiles of the reply, or none before the reply.
pub fn Model::profile_list(self : Model) -> ReadOnlyArray[@app.Profile] {
  match self.profiles {
    Ready(profiles) => profiles.profiles
    Idle | Loading | Failed(_) => []
  }
}

///|
/// The active profile: the profile that the user chose, or the default profile
/// when the reply does not have the chosen one (spec "Choice of the active
/// profile").
pub fn Model::active_profile(self : Model) -> @app.Profile? {
  guard self.profiles is Ready(profiles) else { None }
  let chosen = self.chosen_profile.bind(id => {
    profiles.profiles.iter().find_first(profile => profile.id == id)
  })
  match chosen {
    Some(profile) => Some(profile)
    None => profiles.default_profile()
  }
}

///|
/// The model after the user chose the profile `id`. A profile that is not in the
/// reply changes nothing. The browser keeps the choice for its next page.
fn Model::choose_profile(
  self : Model,
  id : @app.ProfileId,
) -> (Model, Array[Effect]) {
  guard self.profile_list().iter().any(profile => profile.id == id) else {
    (self, [])
  }
  ({ ..self, chosen_profile: Some(id), }, [StoreProfile(id)])
}

///|
/// The model that asks for the profiles one time, when the page connects.
fn Model::ensure_profiles(self : Model) -> (Model, Array[Effect]) {
  match self.profiles {
    Ready(_) | Loading => (self, [])
    Idle | Failed(_) => ({ ..self, profiles: Loading, }, [Call(ReadProfiles)])
  }
}
