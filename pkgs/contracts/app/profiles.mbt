// Wire DTOs for `list_profiles` (design ACC-1). A profile is a placeholder of
// an account: an identity that this computer already has. The unions use the
// union encoding of the coding standards.

///|
/// The source of a profile.
#derive(Eq, Hash, Debug)
pub(all) enum ProfileKind {
  /// The login of the active account of the GitHub source for `github.com`.
  GitHub
  /// The global Git identity.
  Git
  /// The user of the operating system.
  Local
}

///|
/// The text of the kind in a profile ID: `github`, `git` or `local`.
pub fn ProfileKind::id_prefix(self : ProfileKind) -> String {
  match self {
    GitHub => "github"
    Git => "git"
    Local => "local"
  }
}

///|
/// The constructor name of the kind, as in its JSON.
fn ProfileKind::name(self : ProfileKind) -> String {
  match self {
    GitHub => "GitHub"
    Git => "Git"
    Local => "Local"
  }
}

///|
pub impl ToJson for ProfileKind with fn to_json(self) {
  Json::string(self.name())
}

///|
pub impl @json.FromJson for ProfileKind with fn from_json(json, path) {
  match json {
    String("GitHub") => GitHub
    String("Git") => Git
    String("Local") => Local
    _ =>
      raise path.error(
        "expected \"GitHub\", \"Git\" or \"Local\" for ProfileKind",
      )
  }
}

///|
/// A rule of a profile ID.
#derive(Eq, Debug)
pub(all) enum ProfileIdRule {
  /// The text does not start with `github:`, `git:` or `local:`.
  Prefix
  /// The identity after the prefix is empty.
  EmptyIdentity
  /// The text has more than 512 characters.
  TooLong
  /// The text has a control character.
  Character
}

///|
/// Raised when a text is not a profile ID.
#derive(Eq, Debug)
pub(all) suberror ProfileIdError {
  /// The text, and the first rule that it breaks.
  InvalidProfileId(text~ : String, rule~ : ProfileIdRule)
}

///|
let max_profile_id_len : Int32 = 512

///|
/// The ID of a profile: its kind and its identity, such as `github:octocat`.
/// The UI keeps the ID of the chosen profile.
#derive(Eq, Hash, Debug)
struct ProfileId {
  text : String
  kind : ProfileKind
}

///|
/// Parses a profile ID: `github:`, `git:` or `local:`, and an identity that is
/// not empty, with no control character, and 512 characters at most in all.
pub fn ProfileId::ProfileId(text : String) -> ProfileId raise ProfileIdError {
  let mut count = 0
  for c in text {
    let code = c.to_int()
    if code < 0x20 || code == 0x7f {
      raise InvalidProfileId(text~, rule=Character)
    }
    count += 1
  }
  guard count <= max_profile_id_len else {
    raise InvalidProfileId(text~, rule=TooLong)
  }
  for kind in [ProfileKind::GitHub, Git, Local] {
    if text.strip_prefix("\{kind.id_prefix()}:") is Some(identity) {
      guard !identity.is_empty() else {
        raise InvalidProfileId(text~, rule=EmptyIdentity)
      }
      return { text, kind, }
    }
  }
  raise InvalidProfileId(text~, rule=Prefix)
}

///|
/// The ID of the profile of `kind` with the identity, such as `octocat`.
pub fn ProfileId::of(
  kind : ProfileKind,
  identity : String,
) -> ProfileId raise ProfileIdError {
  ProfileId("\{kind.id_prefix()}:\{identity}")
}

///|
/// The kind that the prefix of the ID names.
pub fn ProfileId::kind(self : ProfileId) -> ProfileKind {
  self.kind
}

///|
/// The text of the ID.
pub fn ProfileId::to_string(self : ProfileId) -> String {
  self.text
}

///|
pub impl Show for ProfileId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
pub impl ToJson for ProfileId with fn to_json(self) {
  Json::string(self.text)
}

///|
pub impl @json.FromJson for ProfileId with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  ProfileId::ProfileId(text) catch {
    InvalidProfileId(rule~, ..) =>
      raise path.error("the profile ID \"\{text}\" \{rule.problem()}")
  }
}

///|
fn ProfileIdRule::problem(self : ProfileIdRule) -> String {
  match self {
    Prefix => "does not start with github:, git: or local:"
    EmptyIdentity => "has no identity after its prefix"
    TooLong => "has more than 512 characters"
    Character => "has a control character"
  }
}

///|
/// A rule of a profile.
#derive(Eq, Debug)
pub(all) enum ProfileRule {
  /// The display name is empty or has only whitespace.
  EmptyName
  /// The kind of the ID is not the source of the profile.
  IdOfOtherSource
}

///|
/// Raised when the fields of a profile do not fit.
#derive(Eq, Debug)
pub(all) suberror ProfileError {
  /// The ID, and the rule that the profile breaks.
  InvalidProfile(id~ : ProfileId, rule~ : ProfileRule)
}

///|
/// A profile of the person who uses this computer. It holds no token, no
/// password and no other secret.
#derive(Eq, Debug)
pub struct Profile {
  id : ProfileId
  /// The name that the account item shows. It is free text.
  display_name : String
  /// More text about the profile, such as the email of the Git identity. It
  /// is free text.
  detail : String?
  source : ProfileKind
}

///|
/// Makes a profile. The display name is not empty, and the ID has the kind of
/// the source.
pub fn Profile::Profile(
  id~ : ProfileId,
  display_name~ : String,
  detail~ : String?,
  source~ : ProfileKind,
) -> Profile raise ProfileError {
  guard !display_name.trim().is_empty() else {
    raise InvalidProfile(id~, rule=EmptyName)
  }
  guard id.kind() == source else {
    raise InvalidProfile(id~, rule=IdOfOtherSource)
  }
  { id, display_name, detail, source, }
}

///|
pub impl ToJson for Profile with fn to_json(self) {
  let fields : Map[String, Json] = {
    "id": self.id.to_json(),
    "display_name": Json::string(self.display_name),
    "source": self.source.to_json(),
  }
  if self.detail is Some(detail) {
    fields["detail"] = Json::string(detail)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for Profile with fn from_json(json, path) {
  let id : ProfileId = required_field(json, path, "id")
  let display_name : String = required_field(json, path, "display_name")
  let detail : String? = optional_field(json, path, "detail")
  let source : ProfileKind = required_field(json, path, "source")
  Profile::Profile(id~, display_name~, detail~, source~) catch {
    InvalidProfile(rule=EmptyName, ..) =>
      raise path.error("the profile \"\{id}\" has an empty display name")
    InvalidProfile(rule=IdOfOtherSource, ..) =>
      raise path.error("the profile \"\{id}\" has an ID of another source")
  }
}

///|
/// A rule of the profiles of a reply.
#derive(Eq, Debug)
pub(all) enum ProfilesRule {
  /// The default is not one of the profiles.
  DefaultNotMember
  /// The reply has profiles and no default.
  MissingDefault
  /// Two profiles have the same ID.
  DuplicateId
}

///|
/// Raised when the profiles of a reply do not fit.
#derive(Eq, Debug)
pub(all) suberror ProfilesError {
  InvalidProfiles(ProfilesRule)
}

///|
/// The reply to `list_profiles`: the profiles in the order of their sources,
/// and the default profile.
#derive(Eq, Debug)
pub struct Profiles {
  profiles : ReadOnlyArray[Profile]
  /// The ID of the default profile. `None` only when there is no profile.
  default : ProfileId?
}

///|
/// Makes the profiles of a reply. Each ID is different, and the default is
/// one of the profiles. With no profile there is no default.
pub fn Profiles::Profiles(
  profiles : ReadOnlyArray[Profile],
  default~ : ProfileId?,
) -> Profiles raise ProfilesError {
  let seen : Array[ProfileId] = []
  for profile in profiles {
    guard !seen.contains(profile.id) else { raise InvalidProfiles(DuplicateId) }
    seen.push(profile.id)
  }
  match default {
    Some(id) =>
      if !seen.contains(id) {
        raise InvalidProfiles(DefaultNotMember)
      }
    None => if !seen.is_empty() { raise InvalidProfiles(MissingDefault) }
  }
  { profiles, default, }
}

///|
/// The reply with no profile and no default.
pub fn Profiles::none() -> Profiles {
  { profiles: [], default: None, }
}

///|
/// The default profile, or `None` when there is no profile.
pub fn Profiles::default_profile(self : Profiles) -> Profile? {
  guard self.default is Some(id) else { return None }
  self.profiles.iter().find_first(profile => profile.id == id)
}

///|
pub impl ToJson for Profiles with fn to_json(self) {
  let fields : Map[String, Json] = {
    "profiles": Json::array(
      self.profiles.iter().map(p => p.to_json()).collect(),
    ),
  }
  if self.default is Some(id) {
    fields["default"] = id.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for Profiles with fn from_json(json, path) {
  let profiles : Array[Profile] = required_field(json, path, "profiles")
  let default : ProfileId? = optional_field(json, path, "default")
  Profiles::Profiles(ReadOnlyArray::from_array(profiles), default~) catch {
    InvalidProfiles(DefaultNotMember) =>
      raise path.error("the default profile is not one of the profiles")
    InvalidProfiles(MissingDefault) =>
      raise path.error("the profiles have no default profile")
    InvalidProfiles(DuplicateId) =>
      raise path.error("two profiles have the same ID")
  }
}

///|
pub extend ProfileKind with Eq::{not_equal, equal}

///|
pub extend ProfileKind with Hash::{hash, hash_combine}

///|
pub extend ProfileKind with @debug.Debug::{to_repr}

///|
pub extend ProfileKind with ToJson::{to_json}

///|
pub extend ProfileKind with @json.FromJson::{from_json}

///|
pub extend ProfileIdRule with Eq::{not_equal, equal}

///|
pub extend ProfileIdRule with @debug.Debug::{to_repr}

///|
pub extend ProfileIdError with Eq::{not_equal, equal}

///|
pub extend ProfileIdError with @debug.Debug::{to_repr}

///|
pub extend ProfileId with Eq::{not_equal, equal}

///|
pub extend ProfileId with Hash::{hash, hash_combine}

///|
pub extend ProfileId with @debug.Debug::{to_repr}

///|
pub extend ProfileId with Show::{output}

///|
pub extend ProfileId with ToJson::{to_json}

///|
pub extend ProfileId with @json.FromJson::{from_json}

///|
pub extend ProfileRule with Eq::{not_equal, equal}

///|
pub extend ProfileRule with @debug.Debug::{to_repr}

///|
pub extend ProfileError with Eq::{not_equal, equal}

///|
pub extend ProfileError with @debug.Debug::{to_repr}

///|
pub extend Profile with Eq::{not_equal, equal}

///|
pub extend Profile with @debug.Debug::{to_repr}

///|
pub extend Profile with ToJson::{to_json}

///|
pub extend Profile with @json.FromJson::{from_json}

///|
pub extend ProfilesRule with Eq::{not_equal, equal}

///|
pub extend ProfilesRule with @debug.Debug::{to_repr}

///|
pub extend ProfilesError with Eq::{not_equal, equal}

///|
pub extend ProfilesError with @debug.Debug::{to_repr}

///|
pub extend Profiles with Eq::{not_equal, equal}

///|
pub extend Profiles with @debug.Debug::{to_repr}

///|
pub extend Profiles with ToJson::{to_json}

///|
pub extend Profiles with @json.FromJson::{from_json}
