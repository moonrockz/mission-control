// Tests of the reply types of `list_profiles`: the rules of each smart
// constructor and the JSON form.

///|
fn profile_id_rule(text : String) -> @app.ProfileIdRule? {
  try @app.ProfileId::ProfileId(text) catch {
    InvalidProfileId(rule~, ..) => Some(rule)
  } noraise {
    _ => None
  }
}

///|
test "profile IDs: each rule with its boundaries" {
  assert_eq(profile_id_rule("github:octocat"), None)
  assert_eq(profile_id_rule("git:Mona Lisa <mona@example.com>"), None)
  assert_eq(profile_id_rule("local:m"), None)
  assert_eq(profile_id_rule("local:" + "a".repeat(506)), None)
  assert_eq(profile_id_rule("local:" + "a".repeat(507)), Some(TooLong))
  assert_eq(profile_id_rule("github:"), Some(EmptyIdentity))
  assert_eq(profile_id_rule("gitlab:octocat"), Some(Prefix))
  assert_eq(profile_id_rule(""), Some(Prefix))
  assert_eq(profile_id_rule("local:a\nb"), Some(Character))
  assert_eq(profile_id_rule("local:a\u{7f}"), Some(Character))
  assert_eq(@app.ProfileId::ProfileId("git:mona").kind(), Git)
  assert_eq(@app.ProfileId::of(GitHub, "octocat").to_string(), "github:octocat")
}

///|
fn profile(
  id : String,
  name : String,
  source : @app.ProfileKind,
  detail~ : String? = None,
) -> @app.Profile raise {
  @app.Profile::Profile(
    id=@app.ProfileId::ProfileId(id),
    display_name=name,
    detail~,
    source~,
  )
}

///|
fn profile_rule(
  id : String,
  name : String,
  source : @app.ProfileKind,
) -> @app.ProfileRule? raise {
  let id = @app.ProfileId::ProfileId(id)
  try
    @app.Profile::Profile(id~, display_name=name, detail=None, source~)
  catch {
    InvalidProfile(rule~, ..) => Some(rule)
  } noraise {
    _ => None
  }
}

///|
test "profiles: a display name is not empty and the ID has the kind of the source" {
  assert_eq(profile_rule("local:mona", "mona", Local), None)
  assert_eq(profile_rule("local:mona", "m", Local), None)
  assert_eq(profile_rule("local:mona", " ", Local), Some(EmptyName))
  assert_eq(profile_rule("local:mona", "", Local), Some(EmptyName))
  assert_eq(profile_rule("local:mona", "mona", Git), Some(IdOfOtherSource))
}

///|
fn profiles_rule(
  profiles : Array[@app.Profile],
  default : String?,
) -> @app.ProfilesRule? raise {
  let default = match default {
    Some(text) => Some(@app.ProfileId::ProfileId(text))
    None => None
  }
  try
    @app.Profiles::Profiles(ReadOnlyArray::from_array(profiles), default~)
  catch {
    InvalidProfiles(rule) => Some(rule)
  } noraise {
    _ => None
  }
}

///|
test "profiles of a reply: the default is a member, and each ID is different" {
  let github = profile("github:octocat", "octocat", GitHub)
  let mona = profile("local:mona", "mona", Local)
  assert_eq(profiles_rule([github, mona], Some("github:octocat")), None)
  assert_eq(profiles_rule([], None), None)
  assert_eq(
    profiles_rule([github, mona], Some("git:mona")),
    Some(DefaultNotMember),
  )
  assert_eq(profiles_rule([], Some("local:mona")), Some(DefaultNotMember))
  assert_eq(profiles_rule([mona], None), Some(MissingDefault))
  assert_eq(profiles_rule([mona, mona], Some("local:mona")), Some(DuplicateId))
}

///|
test "profiles: the JSON form" {
  let git = profile(
    "git:mona@example.com",
    "Mona Lisa",
    Git,
    detail=Some("mona@example.com"),
  )
  let profiles = @app.Profiles::Profiles(
    [git],
    default=Some(@app.ProfileId::ProfileId("git:mona@example.com")),
  )
  let json = profiles.to_json()
  assert_eq(
    json.stringify(),
    "{\"profiles\":[{\"id\":\"git:mona@example.com\",\"display_name\":\"Mona Lisa\",\"source\":\"Git\",\"detail\":\"mona@example.com\"}],\"default\":\"git:mona@example.com\"}",
  )
  let back : @app.Profiles = @json.from_json(json)
  assert_eq(back, profiles)
  assert_eq(back.default_profile(), Some(git))
  let bad : Result[@app.Profiles, Error] = try
    @json.from_json(@json.parse("{\"profiles\":[],\"default\":\"local:x\"}"))
  catch {
    error => Err(error)
  } noraise {
    value => Ok(value)
  }
  assert_true(bad is Err(_))
}
