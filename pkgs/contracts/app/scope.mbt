///|
/// Closed wire classification of which scope list a `WireScopeDecision` configures.
#derive(Eq, Debug)
pub(all) enum WireScopeField {
  /// Shared workspace exclusions (`kb.exclude`).
  SharedExclusions
  /// Per-rule target confinement (`kb.scope.<rule>.targets`).
  Targets
  /// Per-rule exclusions (`kb.scope.<rule>.exclude`).
  Exclusions
}

///|
fn WireScopeField::json_name(self : WireScopeField) -> String {
  match self {
    SharedExclusions => "SharedExclusions"
    Targets => "Targets"
    Exclusions => "Exclusions"
  }
}

///|
pub impl ToJson for WireScopeField with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireScopeField with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [SharedExclusions, Targets, Exclusions],
    WireScopeField::json_name,
  )
}

///|
pub extend WireScopeField with Eq::{equal, not_equal}

///|
pub extend WireScopeField with @debug.Debug::{to_repr}

///|
pub extend WireScopeField with ToJson::{to_json}

///|
pub extend WireScopeField with @json.FromJson::{from_json}

///|
/// Closed wire outcome for a single scope decision in a rule plan reply.
#derive(Eq, Debug)
pub(all) enum WireScopeOutcome {
  /// Decision won for its `WireScopeField` and is currently in effect.
  Effective
  /// Decision was accepted by the merge but replaced by a later layer.
  Superseded
  /// Decision was refused by the layer permit rules.
  Refused
}

///|
fn WireScopeOutcome::json_name(self : WireScopeOutcome) -> String {
  match self {
    Effective => "Effective"
    Superseded => "Superseded"
    Refused => "Refused"
  }
}

///|
pub impl ToJson for WireScopeOutcome with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireScopeOutcome with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Effective, Superseded, Refused],
    WireScopeOutcome::json_name,
  )
}

///|
pub extend WireScopeOutcome with Eq::{equal, not_equal}

///|
pub extend WireScopeOutcome with @debug.Debug::{to_repr}

///|
pub extend WireScopeOutcome with ToJson::{to_json}

///|
pub extend WireScopeOutcome with @json.FromJson::{from_json}

///|
/// External format for one ordered selection decision of a planned rule.
#derive(Eq, Debug)
pub(all) struct WireScopeDecision {
  /// Which scope list this decision configures.
  field : WireScopeField
  /// Optional owning rule name (present for per-rule targets/exclusions, including inherited replacement owners).
  owner : String?
  /// Canonical selector strings (`bundle:`, `tree:`, `kind:`, or `path:`).
  selectors : ReadOnlyArray[String]
  /// Optional normalized configuration file path that contributed this decision.
  origin : String?
  /// Policy layer that contributed this decision.
  layer : WireRuleLayer
  /// Whether this decision is effective, superseded, or refused.
  outcome : WireScopeOutcome
}

///|
pub impl ToJson for WireScopeDecision with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("field", self.field.to_json()),
    (
      "selectors",
      Json::array(self.selectors.iter().map(Json::string).collect()),
    ),
    ("layer", self.layer.to_json()),
    ("outcome", self.outcome.to_json()),
  ])
  if self.owner is Some(v) {
    fields["owner"] = Json::string(v)
  }
  if self.origin is Some(v) {
    fields["origin"] = Json::string(v)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireScopeDecision with fn from_json(json, path) {
  let selectors : Array[String] = required_field(json, path, "selectors")
  {
    field: required_field(json, path, "field"),
    selectors: ReadOnlyArray::from_array(selectors),
    owner: optional_field(json, path, "owner"),
    origin: optional_field(json, path, "origin"),
    layer: required_field(json, path, "layer"),
    outcome: required_field(json, path, "outcome"),
  }
}

///|
pub extend WireScopeDecision with Eq::{equal, not_equal}

///|
pub extend WireScopeDecision with @debug.Debug::{to_repr}

///|
pub extend WireScopeDecision with ToJson::{to_json}

///|
pub extend WireScopeDecision with @json.FromJson::{from_json}
