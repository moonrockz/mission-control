// Wire DTOs, deterministic comparators, and JSON codecs for capabilities,
// link provenance, and policy applicability summaries (design CAT-1, POL-1).
//
// Every discriminated union uses the coding-standards wrapper encoding: a
// single-key JSON object `{"ConstructorName": payload}` for variants with
// payloads, or a bare JSON string `"ConstructorName"` for payload-free
// variants.

///|
/// Declared availability state of a `type: Capability` document.
#derive(Eq, Debug)
pub(all) enum CapabilityAvailability {
  Available
  Proposed
  Custom(String)
}

///|
/// Parses a capability availability label (`available`, `proposed`, or custom).
pub fn CapabilityAvailability::of_text(
  text : String,
) -> CapabilityAvailability? {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  match trimmed.to_lower() {
    "available" | "active" => Some(Available)
    "proposed" | "planned" | "draft" => Some(Proposed)
    _ => Some(Custom(trimmed))
  }
}

///|
/// Human-readable short label for badges and CLI output.
pub fn CapabilityAvailability::label(self : CapabilityAvailability) -> String {
  match self {
    Available => "available"
    Proposed => "proposed"
    Custom(text) => text
  }
}

///|
pub impl ToJson for CapabilityAvailability with fn to_json(self) {
  match self {
    Available => Json::string("Available")
    Proposed => Json::string("Proposed")
    Custom(name) => Json::object({ "Custom": Json::string(name) })
  }
}

///|
pub impl @json.FromJson for CapabilityAvailability with fn from_json(json, path) {
  match json {
    String("Available") => Available
    String("Proposed") => Proposed
    String(other) =>
      raise path.error("unknown CapabilityAvailability variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(
        cases, path, "CapabilityAvailability",
      )
      match name {
        "Custom" => {
          let raw : String = @json.from_json(payload, path=at)
          let trimmed = raw.trim().to_owned()
          guard !trimmed.is_empty() else {
            raise at.error("CapabilityAvailability::Custom cannot be empty")
          }
          Custom(trimmed)
        }
        _ =>
          raise at.error("unknown CapabilityAvailability variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for CapabilityAvailability",
      )
  }
}

///|
/// Provenance of a catalog link or risk classification.
#derive(Eq, Debug)
pub(all) enum LinkProvenance {
  Declared
  Discovered
}

///|
pub fn LinkProvenance::wire_name(self : LinkProvenance) -> String {
  match self {
    Declared => "Declared"
    Discovered => "Discovered"
  }
}

///|
pub impl ToJson for LinkProvenance with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for LinkProvenance with fn from_json(json, path) {
  case_of_name(json, path, [Declared, Discovered], LinkProvenance::wire_name)
}

///|
/// Cumulative minimum review independence assurance tier on the wire.
#derive(Eq, Debug)
pub(all) enum AssuranceTier {
  SeparateActors
  IndependentReview
  IndependentHumanApproval
}

///|
pub fn AssuranceTier::rank(self : AssuranceTier) -> Int32 {
  match self {
    SeparateActors => 1
    IndependentReview => 2
    IndependentHumanApproval => 3
  }
}

///|
pub fn AssuranceTier::wire_name(self : AssuranceTier) -> String {
  match self {
    SeparateActors => "SeparateActors"
    IndependentReview => "IndependentReview"
    IndependentHumanApproval => "IndependentHumanApproval"
  }
}

///|
pub fn AssuranceTier::label(self : AssuranceTier) -> String {
  match self {
    SeparateActors => "separate-actors"
    IndependentReview => "independent-review"
    IndependentHumanApproval => "independent-human-approval"
  }
}

///|
pub fn AssuranceTier::title(self : AssuranceTier) -> String {
  match self {
    SeparateActors => "Separate actors"
    IndependentReview => "Independent review"
    IndependentHumanApproval => "Independent human approval"
  }
}

///|
pub impl ToJson for AssuranceTier with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for AssuranceTier with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [SeparateActors, IndependentReview, IndependentHumanApproval],
    AssuranceTier::wire_name,
  )
}

///|
/// Whether a policy rule or classification is active or proposed.
#derive(Eq, Debug)
pub(all) enum PolicyStatus {
  Active
  Proposed
}

///|
pub fn PolicyStatus::wire_name(self : PolicyStatus) -> String {
  match self {
    Active => "Active"
    Proposed => "Proposed"
  }
}

///|
pub fn PolicyStatus::label(self : PolicyStatus) -> String {
  match self {
    Active => "active"
    Proposed => "proposed"
  }
}

///|
pub impl ToJson for PolicyStatus with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for PolicyStatus with fn from_json(json, path) {
  case_of_name(json, path, [Active, Proposed], PolicyStatus::wire_name)
}

///|
/// Wire DTO for a mandatory policy obligation.
#derive(Eq, Debug)
pub(all) enum PolicyObligationDto {
  Require(String)
  Prohibit(String)
}

///|
pub fn PolicyObligationDto::label(self : PolicyObligationDto) -> String {
  match self {
    Require(c) => "require:\{c}"
    Prohibit(c) => "prohibit:\{c}"
  }
}

///|
pub impl ToJson for PolicyObligationDto with fn to_json(self) {
  match self {
    Require(c) => Json::object({ "Require": Json::string(c) })
    Prohibit(c) => Json::object({ "Prohibit": Json::string(c) })
  }
}

///|
pub impl @json.FromJson for PolicyObligationDto with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for PolicyObligationDto")
  }
  let (name, payload, at) = single_case(cases, path, "PolicyObligationDto")
  match name {
    "Require" => Require(@json.from_json(payload, path=at))
    "Prohibit" => Prohibit(@json.from_json(payload, path=at))
    _ => raise at.error("unknown PolicyObligationDto variant \"\{name}\"")
  }
}

///|
/// Wire DTO for an explicit policy conflict detected during evaluation.
#derive(Eq, Debug)
pub(all) enum PolicyConflictDto {
  WeakeningAttempted(
    higher_authority~ : String,
    higher_minimum~ : AssuranceTier,
    lower_authority~ : String,
    lower_minimum~ : AssuranceTier,
    rule_id~ : String,
  )
  ObligationContradiction(
    condition~ : String,
    require_authority~ : String,
    prohibit_authority~ : String,
  )
  CategoryContradiction(
    scheme~ : String,
    first_category~ : String,
    first_authority~ : String,
    second_category~ : String,
    second_authority~ : String,
  )
}

///|
pub impl ToJson for PolicyConflictDto with fn to_json(self) {
  match self {
    WeakeningAttempted(
      higher_authority~,
      higher_minimum~,
      lower_authority~,
      lower_minimum~,
      rule_id~,
    ) =>
      Json::object({
        "WeakeningAttempted": Json::object({
          "higher_authority": Json::string(higher_authority),
          "higher_minimum": higher_minimum.to_json(),
          "lower_authority": Json::string(lower_authority),
          "lower_minimum": lower_minimum.to_json(),
          "rule_id": Json::string(rule_id),
        }),
      })
    ObligationContradiction(condition~, require_authority~, prohibit_authority~) =>
      Json::object({
        "ObligationContradiction": Json::object({
          "condition": Json::string(condition),
          "require_authority": Json::string(require_authority),
          "prohibit_authority": Json::string(prohibit_authority),
        }),
      })
    CategoryContradiction(
      scheme~,
      first_category~,
      first_authority~,
      second_category~,
      second_authority~,
    ) =>
      Json::object({
        "CategoryContradiction": Json::object({
          "scheme": Json::string(scheme),
          "first_category": Json::string(first_category),
          "first_authority": Json::string(first_authority),
          "second_category": Json::string(second_category),
          "second_authority": Json::string(second_authority),
        }),
      })
  }
}

///|
pub impl @json.FromJson for PolicyConflictDto with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for PolicyConflictDto")
  }
  let (name, payload, at) = single_case(cases, path, "PolicyConflictDto")
  match name {
    "WeakeningAttempted" =>
      WeakeningAttempted(
        higher_authority=required_field(payload, at, "higher_authority"),
        higher_minimum=required_field(payload, at, "higher_minimum"),
        lower_authority=required_field(payload, at, "lower_authority"),
        lower_minimum=required_field(payload, at, "lower_minimum"),
        rule_id=required_field(payload, at, "rule_id"),
      )
    "ObligationContradiction" =>
      ObligationContradiction(
        condition=required_field(payload, at, "condition"),
        require_authority=required_field(payload, at, "require_authority"),
        prohibit_authority=required_field(payload, at, "prohibit_authority"),
      )
    "CategoryContradiction" =>
      CategoryContradiction(
        scheme=required_field(payload, at, "scheme"),
        first_category=required_field(payload, at, "first_category"),
        first_authority=required_field(payload, at, "first_authority"),
        second_category=required_field(payload, at, "second_category"),
        second_authority=required_field(payload, at, "second_authority"),
      )
    _ => raise at.error("unknown PolicyConflictDto variant \"\{name}\"")
  }
}

///|
/// Wire DTO for one matched policy rule contributing to a target's evaluation.
#derive(Eq, Debug)
pub(all) struct MatchedPolicyRuleDto {
  rule_id : String
  scheme : String
  status : PolicyStatus
  authority : String
  minimum : AssuranceTier
  obligations : ReadOnlyArray[PolicyObligationDto]
  rationale : String?
}

///|
pub impl ToJson for MatchedPolicyRuleDto with fn to_json(self) {
  let obj : Map[String, Json] = {
    "rule_id": Json::string(self.rule_id),
    "scheme": Json::string(self.scheme),
    "status": self.status.to_json(),
    "authority": Json::string(self.authority),
    "minimum": self.minimum.to_json(),
    "obligations": Json::array(
      self.obligations.iter().map(o => o.to_json()).collect(),
    ),
  }
  if self.rationale is Some(r) {
    obj["rationale"] = Json::string(r)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for MatchedPolicyRuleDto with fn from_json(json, path) {
  let obligations : Array[PolicyObligationDto] = optional_field(
    json, path, "obligations",
  ).unwrap_or([])
  {
    rule_id: required_field(json, path, "rule_id"),
    scheme: required_field(json, path, "scheme"),
    status: required_field(json, path, "status"),
    authority: required_field(json, path, "authority"),
    minimum: required_field(json, path, "minimum"),
    obligations: ReadOnlyArray::from_array(obligations),
    rationale: optional_field(json, path, "rationale"),
  }
}

///|
/// Wire DTO for a target's resolved risk classification state.
#derive(Eq, Debug)
pub(all) enum RiskClassificationDto {
  Classified(
    scheme~ : String,
    category~ : String,
    status~ : PolicyStatus,
    reason~ : String?,
    provenance~ : LinkProvenance,
  )
  MissingRequired(scheme~ : String, reason~ : String)
  NotRequired
}

///|
pub impl ToJson for RiskClassificationDto with fn to_json(self) {
  match self {
    NotRequired => Json::string("NotRequired")
    MissingRequired(scheme~, reason~) =>
      Json::object({
        "MissingRequired": Json::object({
          "scheme": Json::string(scheme),
          "reason": Json::string(reason),
        }),
      })
    Classified(scheme~, category~, status~, reason~, provenance~) => {
      let inner : Map[String, Json] = {
        "scheme": Json::string(scheme),
        "category": Json::string(category),
        "status": status.to_json(),
        "provenance": provenance.to_json(),
      }
      if reason is Some(r) {
        inner["reason"] = Json::string(r)
      }
      Json::object({ "Classified": Json::object(inner) })
    }
  }
}

///|
pub impl @json.FromJson for RiskClassificationDto with fn from_json(json, path) {
  match json {
    String("NotRequired") => NotRequired
    String(other) =>
      raise path.error("unknown RiskClassificationDto variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(
        cases, path, "RiskClassificationDto",
      )
      match name {
        "MissingRequired" =>
          MissingRequired(
            scheme=required_field(payload, at, "scheme"),
            reason=required_field(payload, at, "reason"),
          )
        "Classified" =>
          Classified(
            scheme=required_field(payload, at, "scheme"),
            category=required_field(payload, at, "category"),
            status=required_field(payload, at, "status"),
            reason=optional_field(payload, at, "reason"),
            provenance=optional_field(payload, at, "provenance").unwrap_or(
              Declared,
            ),
          )
        _ => raise at.error("unknown RiskClassificationDto variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for RiskClassificationDto",
      )
  }
}

///|
/// Wire summary of effective and proposed policy applicability on a resource
/// or workspace baseline.
#derive(Eq, Debug)
pub(all) struct PolicyApplicabilitySummary {
  effective_minimum : AssuranceTier
  proposed_minimum : AssuranceTier?
  obligations : ReadOnlyArray[PolicyObligationDto]
  proposed_obligations : ReadOnlyArray[PolicyObligationDto]
  classification : RiskClassificationDto
  unknown_classification : Bool
  matched_rules : ReadOnlyArray[MatchedPolicyRuleDto]
  conflicts : ReadOnlyArray[PolicyConflictDto]
}

///|
/// Default baseline summary (`SeparateActors`, no obligations or conflicts).
pub fn PolicyApplicabilitySummary::baseline_default() -> PolicyApplicabilitySummary {
  {
    effective_minimum: SeparateActors,
    proposed_minimum: None,
    obligations: [],
    proposed_obligations: [],
    classification: NotRequired,
    unknown_classification: false,
    matched_rules: [],
    conflicts: [],
  }
}

///|
pub impl ToJson for PolicyApplicabilitySummary with fn to_json(self) {
  let obj : Map[String, Json] = {
    "effective_minimum": self.effective_minimum.to_json(),
    "obligations": Json::array(
      self.obligations.iter().map(o => o.to_json()).collect(),
    ),
    "classification": self.classification.to_json(),
    "unknown_classification": Json::boolean(self.unknown_classification),
    "matched_rules": Json::array(
      self.matched_rules.iter().map(r => r.to_json()).collect(),
    ),
    "conflicts": Json::array(
      self.conflicts.iter().map(c => c.to_json()).collect(),
    ),
  }
  if self.proposed_minimum is Some(pm) {
    obj["proposed_minimum"] = pm.to_json()
  }
  if !self.proposed_obligations.is_empty() {
    obj["proposed_obligations"] = Json::array(
      self.proposed_obligations.iter().map(o => o.to_json()).collect(),
    )
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for PolicyApplicabilitySummary with fn from_json(
  json,
  path,
) {
  let obligations : Array[PolicyObligationDto] = optional_field(
    json, path, "obligations",
  ).unwrap_or([])
  let proposed_obligations : Array[PolicyObligationDto] = optional_field(
    json, path, "proposed_obligations",
  ).unwrap_or([])
  let matched_rules : Array[MatchedPolicyRuleDto] = optional_field(
    json, path, "matched_rules",
  ).unwrap_or([])
  let conflicts : Array[PolicyConflictDto] = optional_field(
    json, path, "conflicts",
  ).unwrap_or([])
  {
    effective_minimum: required_field(json, path, "effective_minimum"),
    proposed_minimum: optional_field(json, path, "proposed_minimum"),
    obligations: ReadOnlyArray::from_array(obligations),
    proposed_obligations: ReadOnlyArray::from_array(proposed_obligations),
    classification: optional_field(json, path, "classification").unwrap_or(
      NotRequired,
    ),
    unknown_classification: optional_field(json, path, "unknown_classification").unwrap_or(
      false,
    ),
    matched_rules: ReadOnlyArray::from_array(matched_rules),
    conflicts: ReadOnlyArray::from_array(conflicts),
  }
}

///|
/// Declared active capability (`type: Capability`), read-only in Wave 5.
#derive(Eq, Debug)
pub(all) struct DeclaredCapability {
  title : String
  description : String
  bundle_label : String
  document_path : String
  access : SourceAccess
  availability : CapabilityAvailability?
  components : ReadOnlyArray[ProductRef]
  source_paths : ReadOnlyArray[String]
  linked_documents : ReadOnlyArray[ProductRef]
  attributes : ReadOnlyArray[ResourceAttribute]
  policy : PolicyApplicabilitySummary?
  problem_count : Int32
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : DeclaredType?
}

///|
pub fn DeclaredCapability::compare(
  self : DeclaredCapability,
  other : DeclaredCapability,
) -> Int32 {
  let c1 = compare_code_points(self.title, other.title)
  if c1 != 0 {
    return c1
  }
  let c2 = compare_code_points(self.bundle_label, other.bundle_label)
  if c2 != 0 {
    return c2
  }
  compare_code_points(self.document_path, other.document_path)
}

///|
pub impl ToJson for DeclaredCapability with fn to_json(self) {
  let obj : Map[String, Json] = {
    "title": Json::string(self.title),
    "description": Json::string(self.description),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "access": self.access.to_json(),
    "components": Json::array(
      self.components.iter().map(c => c.to_json()).collect(),
    ),
    "source_paths": Json::array(
      self.source_paths.iter().map(s => Json::string(s)).collect(),
    ),
    "linked_documents": Json::array(
      self.linked_documents.iter().map(d => d.to_json()).collect(),
    ),
    "attributes": Json::array(
      self.attributes.iter().map(a => a.to_json()).collect(),
    ),
    "problem_count": @json.to_json(self.problem_count),
  }
  if self.availability is Some(av) {
    obj["availability"] = av.to_json()
  }
  if self.policy is Some(p) {
    obj["policy"] = p.to_json()
  }
  if self.declared_type is Some(v) {
    obj["declared_type"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DeclaredCapability with fn from_json(json, path) {
  let components : Array[ProductRef] = optional_field(json, path, "components").unwrap_or([],
  )
  let source_paths : Array[String] = optional_field(json, path, "source_paths").unwrap_or([],
  )
  let linked_documents : Array[ProductRef] = optional_field(
    json, path, "linked_documents",
  ).unwrap_or([])
  let attributes : Array[ResourceAttribute] = optional_field(
    json, path, "attributes",
  ).unwrap_or([])
  {
    title: required_field(json, path, "title"),
    description: required_field(json, path, "description"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    access: required_field(json, path, "access"),
    availability: optional_field(json, path, "availability"),
    components: ReadOnlyArray::from_array(components),
    source_paths: ReadOnlyArray::from_array(source_paths),
    linked_documents: ReadOnlyArray::from_array(linked_documents),
    attributes: ReadOnlyArray::from_array(attributes),
    policy: optional_field(json, path, "policy"),
    problem_count: required_non_negative_int32(json, path, "problem_count"),
    declared_type: optional_field(json, path, "declared_type"),
  }
}

///|
/// Archived capability (`type: Capability` with `archived: true`).
#derive(Eq, Debug)
pub(all) struct ArchivedCapability {
  title : String
  description : String
  bundle_label : String
  document_path : String
  access : SourceAccess
  availability : CapabilityAvailability?
  archived_at : String?
  archived_note : String?
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : DeclaredType?
}

///|
pub fn ArchivedCapability::compare(
  self : ArchivedCapability,
  other : ArchivedCapability,
) -> Int32 {
  let c1 = compare_code_points(self.title, other.title)
  if c1 != 0 {
    return c1
  }
  let c2 = compare_code_points(self.bundle_label, other.bundle_label)
  if c2 != 0 {
    return c2
  }
  compare_code_points(self.document_path, other.document_path)
}

///|
pub impl ToJson for ArchivedCapability with fn to_json(self) {
  let obj : Map[String, Json] = {
    "title": Json::string(self.title),
    "description": Json::string(self.description),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "access": self.access.to_json(),
  }
  if self.availability is Some(av) {
    obj["availability"] = av.to_json()
  }
  if self.archived_at is Some(d) {
    obj["archived_at"] = Json::string(d)
  }
  if self.archived_note is Some(n) {
    obj["archived_note"] = Json::string(n)
  }
  if self.declared_type is Some(v) {
    obj["declared_type"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ArchivedCapability with fn from_json(json, path) {
  {
    title: required_field(json, path, "title"),
    description: required_field(json, path, "description"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    access: required_field(json, path, "access"),
    availability: optional_field(json, path, "availability"),
    archived_at: optional_field(json, path, "archived_at"),
    archived_note: optional_field(json, path, "archived_note"),
    declared_type: optional_field(json, path, "declared_type"),
  }
}

///|
pub extend CapabilityAvailability with Eq::{not_equal, equal}

///|
pub extend CapabilityAvailability with @debug.Debug::{to_repr}

///|
pub extend CapabilityAvailability with ToJson::{to_json}

///|
pub extend CapabilityAvailability with @json.FromJson::{from_json}

///|
pub extend LinkProvenance with Eq::{not_equal, equal}

///|
pub extend LinkProvenance with @debug.Debug::{to_repr}

///|
pub extend LinkProvenance with ToJson::{to_json}

///|
pub extend LinkProvenance with @json.FromJson::{from_json}

///|
pub extend AssuranceTier with Eq::{not_equal, equal}

///|
pub extend AssuranceTier with @debug.Debug::{to_repr}

///|
pub extend AssuranceTier with ToJson::{to_json}

///|
pub extend AssuranceTier with @json.FromJson::{from_json}

///|
pub extend PolicyStatus with Eq::{not_equal, equal}

///|
pub extend PolicyStatus with @debug.Debug::{to_repr}

///|
pub extend PolicyStatus with ToJson::{to_json}

///|
pub extend PolicyStatus with @json.FromJson::{from_json}

///|
pub extend PolicyObligationDto with Eq::{not_equal, equal}

///|
pub extend PolicyObligationDto with @debug.Debug::{to_repr}

///|
pub extend PolicyObligationDto with ToJson::{to_json}

///|
pub extend PolicyObligationDto with @json.FromJson::{from_json}

///|
pub extend PolicyConflictDto with Eq::{not_equal, equal}

///|
pub extend PolicyConflictDto with @debug.Debug::{to_repr}

///|
pub extend PolicyConflictDto with ToJson::{to_json}

///|
pub extend PolicyConflictDto with @json.FromJson::{from_json}

///|
pub extend MatchedPolicyRuleDto with Eq::{not_equal, equal}

///|
pub extend MatchedPolicyRuleDto with @debug.Debug::{to_repr}

///|
pub extend MatchedPolicyRuleDto with ToJson::{to_json}

///|
pub extend MatchedPolicyRuleDto with @json.FromJson::{from_json}

///|
pub extend RiskClassificationDto with Eq::{not_equal, equal}

///|
pub extend RiskClassificationDto with @debug.Debug::{to_repr}

///|
pub extend RiskClassificationDto with ToJson::{to_json}

///|
pub extend RiskClassificationDto with @json.FromJson::{from_json}

///|
pub extend PolicyApplicabilitySummary with Eq::{not_equal, equal}

///|
pub extend PolicyApplicabilitySummary with @debug.Debug::{to_repr}

///|
pub extend PolicyApplicabilitySummary with ToJson::{to_json}

///|
pub extend PolicyApplicabilitySummary with @json.FromJson::{from_json}

///|
pub extend DeclaredCapability with Eq::{not_equal, equal}

///|
pub extend DeclaredCapability with @debug.Debug::{to_repr}

///|
pub extend DeclaredCapability with ToJson::{to_json}

///|
pub extend DeclaredCapability with @json.FromJson::{from_json}

///|
pub extend ArchivedCapability with Eq::{not_equal, equal}

///|
pub extend ArchivedCapability with @debug.Debug::{to_repr}

///|
pub extend ArchivedCapability with ToJson::{to_json}

///|
pub extend ArchivedCapability with @json.FromJson::{from_json}
