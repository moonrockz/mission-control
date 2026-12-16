///|
/// The built-in Claude Code profiles for one account and provider host.
/// Subscription here refers only to that external login.
#derive(Eq, Debug)
pub(all) enum ClaudeMethod {
  ApiKey
  Subscription
  ExistingConnection
}

///|
pub impl ToJson for ClaudeMethod with fn to_json(self) {
  match self {
    ApiKey => Json::string("ApiKey")
    Subscription => Json::string("Subscription")
    ExistingConnection => Json::string("ExistingConnection")
  }
}

///|
pub impl @json.FromJson for ClaudeMethod with fn from_json(json, path) {
  match json {
    String("ApiKey") => ApiKey
    String("Subscription") => Subscription
    String("ExistingConnection") => ExistingConnection
    _ => raise path.error("Unknown Claude Code usage method")
  }
}

///|
/// SaveMethod and ClearMethod affect only Assist. SaveDefault and ResetDefault
/// change the account default. Every write requires the latest revision.
#derive(Eq, Debug)
pub(all) enum ClaudePreferenceAction {
  ReadPreferences
  CheckAccount
  CheckMethod(ClaudeMethod)
  SaveMethod(ClaudeMethod, String)
  ClearMethod(String)
  SaveDefault(ClaudeMethod, String)
  ResetDefault(String)
}

///|
pub impl ToJson for ClaudePreferenceAction with fn to_json(self) {
  match self {
    CheckAccount => Json::string("CheckAccount")
    ReadPreferences => Json::string("ReadPreferences")
    CheckMethod(choice) => union_variant("CheckMethod", ToJson::to_json(choice))
    SaveMethod(choice, revision) =>
      union_variant("SaveMethod", {
        "usage": ToJson::to_json(choice),
        "revision": Json::string(revision),
      })
    SaveDefault(choice, revision) =>
      union_variant("SaveDefault", {
        "usage": ToJson::to_json(choice),
        "revision": Json::string(revision),
      })
    ResetDefault(revision) =>
      union_variant("ResetDefault", Json::string(revision))
    ClearMethod(revision) =>
      union_variant("ClearMethod", Json::string(revision))
  }
}

///|
pub impl @json.FromJson for ClaudePreferenceAction with fn from_json(json, path) {
  if json is String("CheckAccount") {
    return CheckAccount
  }
  if json is String("ReadPreferences") {
    return ReadPreferences
  }
  let (key, value) = expect_union_object(json, path)
  match key {
    "CheckMethod" => CheckMethod(@json.from_json(value, path~))
    "SaveMethod" if value is Object(fields) && fields.length() == 2 =>
      SaveMethod(
        required_field(value, path, "usage"),
        required_field(value, path, "revision"),
      )
    "SaveDefault" if value is Object(fields) && fields.length() == 2 =>
      SaveDefault(
        required_field(value, path, "usage"),
        required_field(value, path, "revision"),
      )
    "ResetDefault" => ResetDefault(@json.from_json(value, path~))
    "ClearMethod" => ClearMethod(@json.from_json(value, path~))
    _ => raise path.error("Unknown Claude Code preference action")
  }
}

///|
/// Usage is the effective Assist method. An absent account default preserves
/// the trusted launcher. Profile IDs are opaque and require a durable account.
/// Available and guided describe the checked method on a check and the effective
/// choice otherwise. Neither establishes authorization, balances or billing.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct ClaudePreferences {
  usage : ClaudeMethod?
  account_default : ClaudeMethod?
  override_method : ClaudeMethod?
  account_profile_id : String?
  assist_profile_id : String?
  host : String
  revision : String
  notice : String
  available : Bool
  guided : Bool
}

///|
/// Read or change the current account's preference for this provider host.
pub let claude_preferences : @proton_contract.Command[
  ClaudePreferenceAction,
  ClaudePreferences,
] = @proton_contract.command("claude_preferences")
