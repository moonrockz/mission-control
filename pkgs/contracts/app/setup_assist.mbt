///|
/// A request to inspect local inputs, ask once, or check freshness without asking.
#derive(Eq, Debug)
pub(all) enum SetupAssistAction {
  Inspect
  Suggest(SetupAssistSelection)
  Recheck(String)
  CancelSetupAssist(String)
}

///|
pub impl ToJson for SetupAssistAction with fn to_json(self) {
  match self {
    Inspect => Json::string("Inspect")
    Suggest(value) => union_variant("Suggest", ToJson::to_json(value))
    CancelSetupAssist(stamp) =>
      union_variant("CancelSetupAssist", Json::string(stamp))
    Recheck(stamp) => union_variant("Recheck", Json::string(stamp))
  }
}

///|
pub impl @json.FromJson for SetupAssistAction with fn from_json(json, path) {
  if json is String("Inspect") {
    return Inspect
  }
  let (key, value) = expect_union_object(json, path)
  match key {
    "Suggest" => Suggest(@json.from_json(value, path~))
    "CancelSetupAssist" => CancelSetupAssist(@json.from_json(value, path~))
    "Recheck" => Recheck(@json.from_json(value, path~))
    _ => raise path.error("Unknown setup assistance action")
  }
}

///|
/// The server resolves all sources in this registered setup context.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct SetupAssistRequest {
  project : ProjectId?
  workspace : WorkspaceId?
  action : SetupAssistAction
}

///|
/// The user's choices. The proposed title stays local to Mission Control.
#derive(Eq, Debug, ToJson)
pub(all) struct SetupAssistSelection {
  stamp : String
  provider : String
  sources : ReadOnlyArray[String]
  work : String
  title : String
}

///|
pub impl @json.FromJson for SetupAssistSelection with fn from_json(json, path) {
  {
    stamp: required_field(json, path, "stamp"),
    provider: required_field(json, path, "provider"),
    sources: ReadOnlyArray::from_array(required_field(json, path, "sources")),
    work: required_field(json, path, "work"),
    title: required_field(json, path, "title"),
  }
}

///|
/// The server returns local facts and references, never provider prose.
/// README indices refer to this report's Studio catalog.
#derive(Eq, Debug, ToJson)
pub(all) struct SetupAssistOffer {
  guided : Bool
  usage : ClaudeMethod?
  host : String
  report : SetupReport
  stamp : String
  providers : ReadOnlyArray[String]
  readme : ReadOnlyArray[Int32]
  picks : ReadOnlyArray[String]
  notice : String?
}

///|
pub impl @json.FromJson for SetupAssistOffer with fn from_json(json, path) {
  {
    stamp: required_field(json, path, "stamp"),
    guided: optional_field(json, path, "guided").unwrap_or(false),
    usage: optional_field(json, path, "usage"),
    host: optional_field(json, path, "host").unwrap_or("Unknown"),
    report: required_field(json, path, "report"),
    providers: ReadOnlyArray::from_array(
      required_field(json, path, "providers"),
    ),
    readme: ReadOnlyArray::from_array(required_field(json, path, "readme")),
    picks: ReadOnlyArray::from_array(required_field(json, path, "picks")),
    notice: optional_field(json, path, "notice"),
  }
}

///|
/// Inspect and request advice separately from setup writes.
pub let setup_assist : @proton_contract.Command[
  SetupAssistRequest,
  SetupAssistOffer,
] = @proton_contract.command("setup_assist")

///|
/// A local disclosure for one selectable source.
#derive(Eq, Debug)
pub(all) struct SetupAssistSource {
  id : String
  label : String
  detail : String
}

///|
/// An anonymous option for the provider. Only the host supplies the fact.
#derive(Eq, Debug, ToJson)
pub(all) struct SetupAssistCandidate {
  id : String
  fact : String
}

///|
/// A proposed input to a setup editor. Text can be incomplete during editing.
#derive(Eq, Debug)
pub(all) enum SetupChoice {
  Link(SetupProduct, String?)
  DraftProduct(String, String?)
  Owner(PartyKind?, String)
  DefaultPersona(String)
  Repository(String)
  VerifiedProfile(GitHubIdentity)
  Teams(Party)
  Factory(FactoryAgentId)
}

///|
/// One editable row with a local citation and an independent inclusion choice.
#derive(Eq, Debug)
pub(all) struct SetupAdvice {
  /// Kept during scope changes and never included in a whole-product link.
  previous_component : String
  choice : SetupChoice
  selected : Bool
  evidence : String
  detail : String
}

///|
/// Provider names in the source picker and the review header.
pub fn setup_provider_label(id : String) -> String {
  match id {
    "codex" => "Codex"
    "claude" => "Claude Code"
    _ => id
  }
}

///|
/// Stable setup keys and their labels in checklist order.
pub fn setup_personas() -> Array[(String, String)] {
  [
    ("engineer", "Engineer"),
    ("engineering-lead", "Engineering Lead"),
    ("architect", "Architect"),
    ("product-owner", "Product owner"),
    ("engineering-director", "Director of Engineering"),
    ("product-director", "Director of Product"),
    ("team-lead", "Team Lead"),
  ]
}
