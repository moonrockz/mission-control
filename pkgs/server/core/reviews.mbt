// Pure workspace review routing, fixture loading, Wave 5 policy-floor
// enforcement, PersistedReviewResponse v1 JSONL codec, and idempotent response
// submission evaluation (`list_workspace_reviews`, `submit_review_response`,
// design REV-1 / GOV-1).

///|
/// Maximum review fixture file size read from a workspace (1 MiB).
pub let max_reviews_fixture_bytes : Int32 = 1_048_576

///|
/// Current persisted history schema version for `.mission-control/reviews-history.jsonl`.
pub let reviews_history_schema_version : Int32 = 1

///|
/// Versioned JSONL record persisted to `.mission-control/reviews-history.jsonl`.
#derive(Eq, Debug)
pub(all) struct PersistedReviewResponse {
  schema_version : Int32
  request_id : String
  assignment_id : String?
  artifact_revision : String
  policy_version : String
  idempotency_key : String
  actual_actor : String
  actor_authority_kind : @app.ReviewActorAuthorityKind
  represented_principal : String
  delegation_id : String?
  selection_reason : String
  authority_basis : String
  response_kind : @app.ReviewResponseKindDto
  independence_verdict : @app.ReviewIndependenceStatusDto
  independence_summary : String
  evaluated_tier : Int32
  verified_conditions : ReadOnlyArray[String]
  held_roles : ReadOnlyArray[String]
  agent_evidence : Json?
  note : String
  recorded_at_ms : Int64
}

///|
/// Encode one `PersistedReviewResponse` as a single canonical JSONL line.
pub fn PersistedReviewResponse::to_jsonl_line(
  self : PersistedReviewResponse,
) -> String {
  let obj : Map[String, Json] = {
    "schema_version": @json.to_json(self.schema_version),
    "request_id": Json::string(self.request_id),
    "artifact_revision": Json::string(self.artifact_revision),
    "policy_version": Json::string(self.policy_version),
    "idempotency_key": Json::string(self.idempotency_key),
    "actual_actor": Json::string(self.actual_actor),
    "actor_authority_kind": self.actor_authority_kind.to_json(),
    "represented_principal": Json::string(self.represented_principal),
    "selection_reason": Json::string(self.selection_reason),
    "authority_basis": Json::string(self.authority_basis),
    "response_kind": self.response_kind.to_json(),
    "independence_verdict": self.independence_verdict.to_json(),
    "independence_summary": Json::string(self.independence_summary),
    "evaluated_tier": @json.to_json(self.evaluated_tier),
    "verified_conditions": Json::array(
      self.verified_conditions.iter().map(Json::string).collect(),
    ),
    "held_roles": Json::array(
      self.held_roles.iter().map(Json::string).collect(),
    ),
    "note": Json::string(self.note),
    "recorded_at_ms": @json.to_json(self.recorded_at_ms),
  }
  if self.assignment_id is Some(aid) {
    obj["assignment_id"] = Json::string(aid)
  }
  if self.delegation_id is Some(d) {
    obj["delegation_id"] = Json::string(d)
  }
  if self.agent_evidence is Some(ev) {
    obj["agent_evidence"] = ev
  }
  Json::object(obj).stringify()
}

///|
fn parse_int64_field(
  obj : Map[String, Json],
  key : String,
) -> Result[Int64, String] {
  match obj.get(key) {
    Some(String(raw)) => {
      let trimmed = raw.trim().to_owned()
      if trimmed.is_empty() {
        return Err("field `\{key}` cannot be empty")
      }
      let mut acc : Int64 = 0L
      for ch in trimmed {
        let code = ch.to_int()
        if code < '0'.to_int() || code > '9'.to_int() {
          return Err("field `\{key}` must be a non-negative integer")
        }
        acc = acc * 10L + (code - '0'.to_int()).to_int64()
      }
      Ok(acc)
    }
    Some(Number(n, ..)) =>
      if n < 0.0 || n.to_int64().to_double() != n {
        Err("field `\{key}` must be a non-negative integer")
      } else {
        Ok(n.to_int64())
      }
    _ => Err("missing or invalid integer field `\{key}`")
  }
}

///|
fn parse_non_empty_token_field(
  obj : Map[String, Json],
  key : String,
) -> Result[String, String] {
  match json_opt_str(obj, key) {
    Some(v) =>
      if has_control_char(v) {
        Err("field `\{key}` contains control characters")
      } else {
        Ok(v)
      }
    None => Err("missing non-empty string field `\{key}`")
  }
}

///|
fn parse_persisted_review_response_line(
  line : String,
) -> Result[PersistedReviewResponse, String] {
  let root = @json.parse(line) catch {
    err => return Err("malformed JSON: \{err}")
  }
  guard root is Object(obj) else { return Err("expected JSON object") }
  let schema_version : Int32 = match obj.get("schema_version") {
    Some(Number(n, ..)) if n == 1.0 => 1
    Some(_) => return Err("unsupported `schema_version` (expected 1)")
    None => return Err("missing `schema_version`")
  }
  let request_id = match parse_non_empty_token_field(obj, "request_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let artifact_revision = match
    parse_non_empty_token_field(obj, "artifact_revision") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let policy_version = match
    parse_non_empty_token_field(obj, "policy_version") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let idempotency_key = match
    parse_non_empty_token_field(obj, "idempotency_key") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let actual_actor = match parse_non_empty_token_field(obj, "actual_actor") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let represented_principal = match
    parse_non_empty_token_field(obj, "represented_principal") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let selection_reason = match
    parse_non_empty_token_field(obj, "selection_reason") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let authority_basis = match
    parse_non_empty_token_field(obj, "authority_basis") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let actor_authority_kind : @app.ReviewActorAuthorityKind = match
    obj.get("actor_authority_kind") {
    Some(v) =>
      @json.from_json(v) catch {
        err => return Err("invalid `actor_authority_kind`: \{err}")
      }
    None => return Err("missing `actor_authority_kind`")
  }
  let response_kind : @app.ReviewResponseKindDto = match
    obj.get("response_kind") {
    Some(v) =>
      @json.from_json(v) catch {
        err => return Err("invalid `response_kind`: \{err}")
      }
    None => return Err("missing `response_kind`")
  }
  let independence_verdict : @app.ReviewIndependenceStatusDto = match
    obj.get("independence_verdict") {
    Some(v) =>
      @json.from_json(v) catch {
        err => return Err("invalid `independence_verdict`: \{err}")
      }
    None => return Err("missing `independence_verdict`")
  }
  let independence_summary = json_opt_str(obj, "independence_summary").unwrap_or(
    independence_verdict.label(),
  )
  let note = match obj.get("note") {
    Some(String(s)) => s
    None | Some(Null) => ""
    Some(_) => return Err("field `note` must be a string")
  }
  let recorded_at_ms = match parse_int64_field(obj, "recorded_at_ms") {
    Ok(ts) => ts
    Err(e) => return Err(e)
  }
  let assignment_id = json_opt_str(obj, "assignment_id")
  let delegation_id = json_opt_str(obj, "delegation_id")
  let evaluated_tier : Int32 = match obj.get("evaluated_tier") {
    None | Some(Null) => 1
    Some(Number(n, ..)) if n >= 1.0 && n <= 3.0 && n.to_int().to_double() == n =>
      n.to_int()
    Some(_) => return Err("field `evaluated_tier` must be integer 1, 2, or 3")
  }
  let verified_conditions = ReadOnlyArray::from_array(
    json_str_list(obj, "verified_conditions"),
  )
  let held_roles = ReadOnlyArray::from_array(json_str_list(obj, "held_roles"))
  let agent_evidence : Json? = match obj.get("agent_evidence") {
    None | Some(Null) => None
    Some(v) => Some(v)
  }
  Ok({
    schema_version,
    request_id,
    assignment_id,
    artifact_revision,
    policy_version,
    idempotency_key,
    actual_actor,
    actor_authority_kind,
    represented_principal,
    delegation_id,
    selection_reason,
    authority_basis,
    response_kind,
    independence_verdict,
    independence_summary,
    evaluated_tier,
    verified_conditions,
    held_roles,
    agent_evidence,
    note,
    recorded_at_ms,
  })
}

///|
/// Parse `.mission-control/reviews-history.jsonl` with torn-last-line tolerance
/// and per-line problem diagnostics (never crashing reads on corrupt lines).
pub fn parse_reviews_history_jsonl(
  text : String,
) -> (ReadOnlyArray[PersistedReviewResponse], ReadOnlyArray[String]) {
  let records : Array[PersistedReviewResponse] = []
  let problems : Array[String] = []
  let raw_lines : Array[String] = text
    .split("\n")
    .map(v => v.to_owned().trim_end(chars="\r").to_owned())
    .collect()
  let mut last_non_empty = -1
  for i in 0..<raw_lines.length() {
    if !raw_lines[i].trim().is_empty() {
      last_non_empty = i
    }
  }
  for i in 0..<raw_lines.length() {
    let line = raw_lines[i].trim().to_owned()
    if line.is_empty() {
      continue
    }
    let line_no = i + 1
    match parse_persisted_review_response_line(line) {
      Ok(rec) => records.push(rec)
      Err(err) =>
        if i == last_non_empty && !text.has_suffix("\n") {
          problems.push(
            "Ignored torn trailing line \{line_no} in `.mission-control/reviews-history.jsonl`: \{err}",
          )
        } else {
          problems.push(
            "Ignored invalid line \{line_no} in `.mission-control/reviews-history.jsonl`: \{err}",
          )
        }
    }
  }
  (ReadOnlyArray::from_array(records), ReadOnlyArray::from_array(problems))
}

///|
/// One fixture-declared review request entry before routing and policy folding.
#derive(Eq, Debug)
pub(all) struct FixtureReviewRequest {
  id : String
  artifact_id : String
  artifact_title : String
  artifact_kind : String
  artifact_path : String?
  revision : String
  author : String?
  authored_revision : String?
  author_model_family : String?
  author_provider : String?
  author_supervisor : String?
  policy_version : String?
  required_tier : @product.AssuranceTier
  extra_conditions : ReadOnlyArray[@reviews.IndependenceCondition]
  activity : String
  previous_revision_label : String?
  previous_revision_summary : String
  requested_change_summary : String
  workflow_trail : String
  scope : @reviews.ActivityContext
  requester : String
  question : String
  progress_effect : String
  linked_product : String?
  linked_capability : String?
  linked_component : String?
  history : ReadOnlyArray[PersistedReviewResponse]
}

///|
/// One fixture-declared `Informed` notice entry.
#derive(Eq, Debug)
pub(all) struct FixtureReviewNotice {
  id : String
  artifact_id : String
  artifact_title : String
  artifact_kind : String
  artifact_path : String?
  revision : String
  workflow_trail : String
  selection_reason : String
  summary : String
  recorded_at_ms : Int64
  audience : ReadOnlyArray[String]
}

///|
/// Complete parsed `reviews_fixture` file.
#derive(Eq, Debug)
pub(all) struct ParsedReviewsFixture {
  directory : @reviews.ParticipantDirectory
  rules : ReadOnlyArray[@reviews.RaciRule]
  requests : ReadOnlyArray[FixtureReviewRequest]
  notices : ReadOnlyArray[FixtureReviewNotice]
}

///|
fn parse_scope_obj(obj : Map[String, Json]) -> @reviews.AssignmentScope {
  let artifact_ref : @reviews.ArtifactRef? = match
    json_opt_str(obj, "artifact_ref") {
    Some(s) => Some(@reviews.ArtifactRef(s)) catch { _ => None }
    None => None
  }
  {
    organization: json_opt_str(obj, "organization"),
    suite: json_opt_str(obj, "suite"),
    product: json_opt_str(obj, "product"),
    component: json_opt_str(obj, "component"),
    capability: json_opt_str(obj, "capability"),
    stage: json_opt_str(obj, "stage"),
    step: json_opt_str(obj, "step"),
    artifact_kind: json_opt_str(obj, "artifact_kind"),
    artifact_ref,
  }
}

///|
fn parse_raci_role_text(raw : String) -> @reviews.RaciRole? {
  match raw.trim().to_owned().to_lower() {
    "responsible" | "r" => Some(Responsible)
    "accountable" | "a" => Some(Accountable)
    "consulted" | "c" => Some(Consulted)
    "informed" | "i" => Some(Informed)
    _ => None
  }
}

///|
fn parse_tier_json(value : Json?) -> Result[@product.AssuranceTier, String] {
  match value {
    None | Some(Null) => Ok(SeparateActors)
    Some(Number(n, ..)) =>
      if n.to_int().to_double() != n {
        Err("`required_tier` must be an integer 1, 2, or 3")
      } else {
        match @product.AssuranceTier::of_level(n.to_int()) {
          Some(tier) => Ok(tier)
          None =>
            Err("invalid `required_tier` \{n.to_int()} (expected 1, 2, or 3)")
        }
      }
    Some(String(raw)) =>
      match @product.AssuranceTier::of_text(raw) {
        Some(tier) => Ok(tier)
        None => Err("invalid `required_tier` `\{raw}`")
      }
    Some(_) => Err("`required_tier` must be an integer or tier name")
  }
}

///|
fn parse_independence_condition_text(
  raw : String,
) -> @reviews.IndependenceCondition? {
  match raw.trim().to_owned().to_lower() {
    "separate-model-family" | "separate_model_family" | "separatemodelfamily" =>
      Some(SeparateModelFamily)
    "separate-provider" | "separate_provider" | "separateprovider" =>
      Some(SeparateProvider)
    "separate-supervisor" | "separate_supervisor" | "separatesupervisor" =>
      Some(SeparateSupervisor)
    "require-human-approval"
    | "require_human_approval"
    | "requirehumanapproval" => Some(RequireHumanApproval)
    _ => None
  }
}

///|
fn parse_extra_conditions_json(
  obj : Map[String, Json],
  key : String,
) -> Result[ReadOnlyArray[@reviews.IndependenceCondition], String] {
  match obj.get(key) {
    None | Some(Null) => Ok([])
    Some(Array(items)) => {
      let out : Array[@reviews.IndependenceCondition] = []
      for item in items {
        guard item is String(raw) else {
          return Err("`\{key}` entries must be strings")
        }
        match parse_independence_condition_text(raw) {
          Some(cond) => if !out.contains(cond) { out.push(cond) }
          None => return Err("unknown independence condition `\{raw}`")
        }
      }
      Ok(ReadOnlyArray::from_array(out))
    }
    Some(_) => Err("`\{key}` must be an array of condition names")
  }
}

///|
fn parse_target_json(
  obj : Map[String, Json],
) -> Result[@reviews.ParticipantTarget, String] {
  guard obj.get("target") is Some(Object(t)) else {
    return Err("rule is missing `target` object")
  }
  let kind = json_opt_str(t, "kind").unwrap_or("").to_lower()
  guard json_opt_str(t, "id") is Some(id_raw) else {
    return Err("rule `target` is missing non-empty `id`")
  }
  try {
    match kind {
      "person" | "named_person" | "named-person" =>
        Ok(NamedPerson(@reviews.ActorId(id_raw)))
      "team" => Ok(Team(@reviews.TeamId(id_raw)))
      "role" | "organizational_role" | "organizational-role" =>
        Ok(OrganizationalRole(@reviews.OrgRoleId(id_raw)))
      "ai_agent" | "ai-agent" | "agent" => Ok(AiAgent(@reviews.ActorId(id_raw)))
      other => Err("unknown target kind `\{other}`")
    }
  } catch {
    err => Err("invalid target id `\{id_raw}`: \{err}")
  }
}

///|
fn parse_participation_json(
  obj : Map[String, Json],
) -> Result[@reviews.ParticipationRule, String] {
  match obj.get("participation") {
    None | Some(Null) => Ok(AnyMember)
    Some(String(raw)) =>
      match raw.trim().to_owned().to_lower() {
        "designated" => Ok(Designated)
        "any" | "any_member" | "any-member" => Ok(AnyMember)
        "all" | "all_members" | "all-members" => Ok(AllMembers)
        other => Err("unknown participation rule `\{other}`")
      }
    Some(Object(p)) => {
      let kind = json_opt_str(p, "kind").unwrap_or("").to_lower()
      match kind {
        "designated" => Ok(Designated)
        "any" | "any_member" | "any-member" => Ok(AnyMember)
        "all" | "all_members" | "all-members" => Ok(AllMembers)
        "quorum" => {
          let req = match p.get("required") {
            Some(Number(n, ..)) if n >= 1.0 && n.to_int().to_double() == n =>
              n.to_int()
            _ =>
              return Err(
                "quorum participation requires a positive integer `required` >= 1",
              )
          }
          Ok(Quorum(required=req))
        }
        "role_combination" | "role-combination" => {
          let roles : Array[@reviews.OrgRoleId] = []
          for r in json_str_list(p, "required_roles") {
            let parsed = @reviews.OrgRoleId(r) catch {
              err => return Err("invalid required role `\{r}`: \{err}")
            }
            roles.push(parsed)
          }
          if roles.is_empty() {
            return Err(
              "role_combination participation requires at least one entry in `required_roles`",
            )
          }
          let distinct = match p.get("require_distinct_actors") {
            Some(False) => false
            _ => true
          }
          Ok(
            RoleCombination(
              required_roles=ReadOnlyArray::from_array(roles),
              require_distinct_actors=distinct,
            ),
          )
        }
        other => Err("unknown participation kind `\{other}`")
      }
    }
    Some(_) => Err("`participation` must be a string or object")
  }
}

///|
/// Parse a workspace-confined `reviews_fixture` JSON file into a
/// `ParsedReviewsFixture`.
pub fn parse_reviews_fixture(
  text : String,
) -> Result[ParsedReviewsFixture, String] {
  let root = @json.parse(text) catch {
    err => return Err("Reviews fixture JSON is invalid: \{err}")
  }
  guard root is Object(obj) else {
    return Err("Reviews fixture JSON must be an object.")
  }
  let owner_raw = json_opt_str(obj, "workflow_owner").unwrap_or(
    "workflow-owner",
  )
  let workflow_owner = @reviews.ActorId(owner_raw) catch {
    err => return Err("Invalid `workflow_owner` `\{owner_raw}`: \{err}")
  }

  let actors : Array[@reviews.ActorRecord] = []
  let team_members : Array[@reviews.TeamMember] = []
  let role_holders : Array[@reviews.RoleHolder] = []
  let delegations : Array[@reviews.DelegationRecord] = []
  if obj.get("directory") is Some(Object(dir)) {
    if dir.get("actors") is Some(Array(items)) {
      for idx, item in items {
        guard item is Object(a) else {
          return Err("directory.actors[\{idx}] must be an object.")
        }
        guard json_opt_str(a, "id") is Some(id_raw) else {
          return Err("directory.actors[\{idx}] is missing `id`.")
        }
        let id = @reviews.ActorId(id_raw) catch {
          err => return Err("Invalid actor id `\{id_raw}`: \{err}")
        }
        let display_name = json_opt_str(a, "display_name").unwrap_or(id_raw)
        let kind : @reviews.ActorKind = match a.get("kind") {
          None | Some(Null) => Human
          Some(String(raw)) =>
            match raw.trim().to_owned().to_lower() {
              "human" => Human
              "ai" | "ai_agent" | "ai-agent" | "agent" => AiAgent
              other =>
                return Err(
                  "directory.actors[\{idx}] has unknown `kind` `\{other}` (expected `human` or `ai_agent`).",
                )
            }
          Some(_) =>
            return Err("directory.actors[\{idx}] `kind` must be a string.")
        }
        let active = match a.get("active") {
          Some(False) => false
          _ => true
        }
        actors.push({ id, display_name, kind, active, })
      }
    }
    if dir.get("teams") is Some(Array(items)) {
      for idx, item in items {
        guard item is Object(t) else {
          return Err("directory.teams[\{idx}] must be an object.")
        }
        guard json_opt_str(t, "team") is Some(team_raw) else {
          return Err("directory.teams[\{idx}] is missing `team`.")
        }
        guard json_opt_str(t, "actor") is Some(actor_raw) else {
          return Err("directory.teams[\{idx}] is missing `actor`.")
        }
        let team = @reviews.TeamId(team_raw) catch {
          err => return Err("Invalid team id `\{team_raw}`: \{err}")
        }
        let actor = @reviews.ActorId(actor_raw) catch {
          err => return Err("Invalid team actor `\{actor_raw}`: \{err}")
        }
        let is_designated_contact = json_opt_bool(t, "is_designated_contact")
        team_members.push({ team, actor, is_designated_contact, })
      }
    }
    if dir.get("roles") is Some(Array(items)) {
      for idx, item in items {
        guard item is Object(r) else {
          return Err("directory.roles[\{idx}] must be an object.")
        }
        guard json_opt_str(r, "role") is Some(role_raw) else {
          return Err("directory.roles[\{idx}] is missing `role`.")
        }
        guard json_opt_str(r, "actor") is Some(actor_raw) else {
          return Err("directory.roles[\{idx}] is missing `actor`.")
        }
        let role = @reviews.OrgRoleId(role_raw) catch {
          err => return Err("Invalid role id `\{role_raw}`: \{err}")
        }
        let actor = @reviews.ActorId(actor_raw) catch {
          err => return Err("Invalid role actor `\{actor_raw}`: \{err}")
        }
        let scope = match r.get("scope") {
          Some(Object(s)) => parse_scope_obj(s)
          _ => @reviews.AssignmentScope::any()
        }
        role_holders.push({ role, actor, scope, })
      }
    }
    if dir.get("delegations") is Some(Array(items)) {
      for idx, item in items {
        guard item is Object(d) else {
          return Err("directory.delegations[\{idx}] must be an object.")
        }
        guard json_opt_str(d, "id") is Some(id_raw) else {
          return Err("directory.delegations[\{idx}] is missing `id`.")
        }
        guard json_opt_str(d, "principal") is Some(p_raw) else {
          return Err("directory.delegations[\{idx}] is missing `principal`.")
        }
        guard json_opt_str(d, "delegate") is Some(del_raw) else {
          return Err("directory.delegations[\{idx}] is missing `delegate`.")
        }
        let id = @reviews.DelegationId(id_raw) catch {
          err => return Err("Invalid delegation id `\{id_raw}`: \{err}")
        }
        let principal = @reviews.ActorId(p_raw) catch {
          err => return Err("Invalid delegation principal `\{p_raw}`: \{err}")
        }
        let delegate = @reviews.ActorId(del_raw) catch {
          err => return Err("Invalid delegation delegate `\{del_raw}`: \{err}")
        }
        let role_filter : @reviews.OrgRoleId? = match
          json_opt_str(d, "role_filter") {
          Some(rf) =>
            Some(
              @reviews.OrgRoleId(rf) catch {
                err =>
                  return Err("Invalid delegation role_filter `\{rf}`: \{err}")
              },
            )
          None => None
        }
        let scope = match d.get("scope") {
          Some(Object(s)) => parse_scope_obj(s)
          _ => @reviews.AssignmentScope::any()
        }
        let valid_until_ms : Int64? = match d.get("valid_until_ms") {
          None | Some(Null) => None
          Some(_) =>
            match parse_int64_field(d, "valid_until_ms") {
              Ok(ts) => Some(ts)
              Err(e) => return Err("directory.delegations[\{idx}]: \{e}")
            }
        }
        delegations.push({
          id,
          principal,
          delegate,
          role_filter,
          scope,
          valid_until_ms,
        })
      }
    }
  }
  let directory : @reviews.ParticipantDirectory = {
    workflow_owner,
    actors: ReadOnlyArray::from_array(actors),
    team_members: ReadOnlyArray::from_array(team_members),
    role_holders: ReadOnlyArray::from_array(role_holders),
    delegations: ReadOnlyArray::from_array(delegations),
  }

  let rules : Array[@reviews.RaciRule] = []
  if obj.get("rules") is Some(Array(items)) {
    for idx, item in items {
      guard item is Object(r) else {
        return Err("rules[\{idx}] must be an object.")
      }
      let id = json_opt_str(r, "id").unwrap_or("rule-\{idx + 1}")
      let pv_raw = json_opt_str(r, "policy_version").unwrap_or("v1")
      let policy_version = @reviews.PolicyVersion(pv_raw) catch {
        err => return Err("rules[\{idx}] invalid `policy_version`: \{err}")
      }
      let role = match json_opt_str(r, "role").bind(parse_raci_role_text) {
        Some(role) => role
        None => return Err("rules[\{idx}] has missing or invalid `role`.")
      }
      let target = match parse_target_json(r) {
        Ok(t) => t
        Err(e) => return Err("rules[\{idx}]: \{e}")
      }
      let participation = match parse_participation_json(r) {
        Ok(p) => p
        Err(e) => return Err("rules[\{idx}]: \{e}")
      }
      let scope = match r.get("scope") {
        Some(Object(s)) => parse_scope_obj(s)
        _ => @reviews.AssignmentScope::any()
      }
      let required_tier = match parse_tier_json(r.get("required_tier")) {
        Ok(t) => t
        Err(e) => return Err("rules[\{idx}]: \{e}")
      }
      let extra_conditions = match
        parse_extra_conditions_json(r, "extra_conditions") {
        Ok(c) => c
        Err(e) => return Err("rules[\{idx}]: \{e}")
      }
      rules.push({
        id,
        policy_version,
        scope,
        role,
        target,
        participation,
        required_tier,
        extra_conditions,
        rationale: json_opt_str(r, "rationale"),
      })
    }
  }

  let requests : Array[FixtureReviewRequest] = []
  if obj.get("requests") is Some(Array(items)) {
    for idx, item in items {
      guard item is Object(q) else {
        return Err("requests[\{idx}] must be an object.")
      }
      guard json_opt_str(q, "id") is Some(id) else {
        return Err("requests[\{idx}] is missing non-empty `id`.")
      }
      guard json_opt_str(q, "artifact_id") is Some(artifact_id) else {
        return Err("requests[\{idx}] is missing non-empty `artifact_id`.")
      }
      guard json_opt_str(q, "artifact_title") is Some(artifact_title) else {
        return Err("requests[\{idx}] is missing non-empty `artifact_title`.")
      }
      guard json_opt_str(q, "revision") is Some(revision) else {
        return Err("requests[\{idx}] is missing non-empty `revision`.")
      }
      let artifact_kind = json_opt_str(q, "artifact_kind").unwrap_or("Document")
      let activity = json_opt_str(q, "activity").unwrap_or("review")
      let artifact_ref = @reviews.ArtifactRef(artifact_id) catch {
        err => return Err("requests[\{idx}] invalid `artifact_id`: \{err}")
      }
      let activity_id = @reviews.ActivityId(activity) catch {
        err => return Err("requests[\{idx}] invalid `activity`: \{err}")
      }
      let scope_obj : Map[String, Json] = match q.get("scope") {
        Some(Object(s)) => s
        _ => {}
      }
      let linked_product = json_opt_str(q, "linked_product")
      let linked_capability = json_opt_str(q, "linked_capability")
      let linked_component = json_opt_str(q, "linked_component")
      let scope : @reviews.ActivityContext = {
        organization: json_opt_str(scope_obj, "organization"),
        suite: json_opt_str(scope_obj, "suite"),
        product: match json_opt_str(scope_obj, "product") {
          Some(v) => Some(v)
          None => linked_product
        },
        component: match json_opt_str(scope_obj, "component") {
          Some(v) => Some(v)
          None => linked_component
        },
        capability: match json_opt_str(scope_obj, "capability") {
          Some(v) => Some(v)
          None => linked_capability
        },
        stage: json_opt_str(scope_obj, "stage"),
        step: json_opt_str(scope_obj, "step"),
        artifact_kind: Some(
          json_opt_str(scope_obj, "artifact_kind").unwrap_or(artifact_kind),
        ),
        artifact_ref,
        activity_id,
      }
      let history : Array[PersistedReviewResponse] = []
      if q.get("history") is Some(Array(h_items)) {
        for h_idx, h_item in h_items {
          match parse_persisted_review_response_line(h_item.stringify()) {
            Ok(rec) => history.push(rec)
            Err(e) =>
              return Err("requests[\{idx}].history[\{h_idx}] is invalid: \{e}")
          }
        }
      }
      let req_tier = match parse_tier_json(q.get("required_tier")) {
        Ok(t) => t
        Err(e) => return Err("requests[\{idx}]: \{e}")
      }
      let req_conds = match parse_extra_conditions_json(q, "extra_conditions") {
        Ok(c) => c
        Err(e) => return Err("requests[\{idx}]: \{e}")
      }
      requests.push({
        id,
        artifact_id,
        artifact_title,
        artifact_kind,
        artifact_path: json_opt_str(q, "artifact_path"),
        revision,
        author: json_opt_str(q, "author"),
        authored_revision: json_opt_str(q, "authored_revision"),
        author_model_family: json_opt_str(q, "author_model_family"),
        author_provider: json_opt_str(q, "author_provider"),
        author_supervisor: json_opt_str(q, "author_supervisor"),
        policy_version: json_opt_str(q, "policy_version"),
        required_tier: req_tier,
        extra_conditions: req_conds,
        activity,
        previous_revision_label: json_opt_str(q, "previous_revision_label"),
        previous_revision_summary: json_opt_str(q, "previous_revision_summary").unwrap_or(
          "",
        ),
        requested_change_summary: json_opt_str(q, "requested_change_summary").unwrap_or(
          "",
        ),
        workflow_trail: json_opt_str(q, "workflow_trail").unwrap_or(activity),
        scope,
        requester: json_opt_str(q, "requester").unwrap_or("Workflow"),
        question: json_opt_str(q, "question").unwrap_or(
          "Review the requested change.",
        ),
        progress_effect: json_opt_str(q, "progress_effect").unwrap_or(""),
        linked_product,
        linked_capability,
        linked_component,
        history: ReadOnlyArray::from_array(history),
      })
    }
  }

  let notices : Array[FixtureReviewNotice] = []
  if obj.get("notices") is Some(Array(items)) {
    for idx, item in items {
      guard item is Object(n) else {
        return Err("notices[\{idx}] must be an object.")
      }
      guard json_opt_str(n, "id") is Some(id) else {
        return Err("notices[\{idx}] is missing `id`.")
      }
      let artifact_id = json_opt_str(n, "artifact_id").unwrap_or(id)
      let artifact_title = json_opt_str(n, "artifact_title").unwrap_or(
        artifact_id,
      )
      let recorded_at_ms = match parse_int64_field(n, "recorded_at_ms") {
        Ok(ts) => ts
        Err(_) => 0L
      }
      notices.push({
        id,
        artifact_id,
        artifact_title,
        artifact_kind: json_opt_str(n, "artifact_kind").unwrap_or("Document"),
        artifact_path: json_opt_str(n, "artifact_path"),
        revision: json_opt_str(n, "revision").unwrap_or("v1"),
        workflow_trail: json_opt_str(n, "workflow_trail").unwrap_or("Published"),
        selection_reason: json_opt_str(n, "selection_reason").unwrap_or(
          "Informed subscriber",
        ),
        summary: json_opt_str(n, "summary").unwrap_or("No response needed"),
        recorded_at_ms,
        audience: json_str_list(n, "audience"),
      })
    }
  }

  Ok({
    directory,
    rules: ReadOnlyArray::from_array(rules),
    requests: ReadOnlyArray::from_array(requests),
    notices: ReadOnlyArray::from_array(notices),
  })
}

///|
/// Loaded inputs returned by `load_workspace_reviews_inputs` before folding
/// with `.mission-control/reviews-history.jsonl`.
#derive(Eq, Debug)
pub(all) struct WorkspaceReviewsInputs {
  reviews_config : WorkspaceReviewsConfig
  work_config : WorkspaceWorkConfig
  policy_rules : ReadOnlyArray[@product.PolicyRule]
  catalog_products : @app.WorkspaceProducts?
  authenticated_login : String?
  fixture : ParsedReviewsFixture?
  problems : ReadOnlyArray[String]
}

///|
fn query_gh_login_for_reviews(
  workspace_root : FolderPath,
  enabled : Bool,
) -> Inquiry[String?] {
  if !enabled {
    return Done(None)
  }
  gh_call(
    workspace_root,
    ["api", "user", "--jq", ".login"],
    parse_gh_user_login,
  ).then(res => {
    match res {
      Ok(login) => Done(Some(login))
      Err(_) => Done(None)
    }
  })
}

///|
fn read_confined_reviews_fixture(
  workspace_root : FolderPath,
  rel_path : String,
) -> Inquiry[Result[ParsedReviewsFixture, String]] {
  let tree_path = match parse_fixture_tree_path(rel_path) {
    Ok(p) => p
    Err(reason) =>
      return Done(
        Err("Reviews fixture path `\{rel_path}` is invalid: \{reason}"),
      )
  }
  let target = workspace_root.join_tree(tree_path)
  RealPath(workspace_root, root_ans => {
    guard root_ans is Resolved(real_root) else {
      return Done(
        Err(
          "Workspace root could not be resolved to verify reviews fixture containment.",
        ),
      )
    }
    RealPath(target, target_ans => {
      match target_ans {
        Missing => Done(Err("Reviews fixture `\{rel_path}` was not found."))
        TimedOut =>
          Done(Err("Timed out resolving reviews fixture `\{rel_path}`."))
        Failed(err) =>
          Done(Err("Cannot resolve reviews fixture `\{rel_path}`: \{err}"))
        Resolved(real_target) => {
          guard real_root.contains(real_target) else {
            return Done(
              Err("Reviews fixture `\{rel_path}` escapes the workspace root."),
            )
          }
          ReadFileUpTo(
            real_target,
            ReadLimit::locked(max_reviews_fixture_bytes),
            read_ans => {
              match read_ans {
                Found(content) => Done(parse_reviews_fixture(content))
                Missing =>
                  Done(Err("Reviews fixture `\{rel_path}` was not found."))
                TooLarge =>
                  Done(
                    Err(
                      "Reviews fixture `\{rel_path}` exceeds the 1 MiB read limit.",
                    ),
                  )
                TimedOut =>
                  Done(Err("Timed out reading reviews fixture `\{rel_path}`."))
                Failed(err) =>
                  Done(Err("Cannot read reviews fixture `\{rel_path}`: \{err}"))
              }
            },
          )
        }
      }
    })
  })
}

///|
/// Pure `Inquiry` reading `[reviews]`, `[work]`, `[policy]`, optional
/// authenticated `gh` login, and workspace-confined `reviews_fixture`.
pub fn load_workspace_reviews_inputs(
  workspace_root : FolderPath,
  offline~ : Bool = false,
) -> Inquiry[WorkspaceReviewsInputs] {
  read_workspace_layered_config_files(workspace_root).then(files => {
    let reviews_config = parse_workspace_reviews_config(files[:])
    let work_config = parse_workspace_work_config(files[:])
    let policy_config = parse_workspace_policy_config(files[:])
    let problems : Array[String] = []
    for p in reviews_config.problems {
      problems.push(p)
    }
    for p in policy_config.problems {
      problems.push(p)
    }
    let query_gh = !offline &&
      work_config.github_assignments &&
      reviews_config.has_configured_sources()
    query_gh_login_for_reviews(workspace_root, query_gh).then(auth_login => {
      match reviews_config.reviews_fixture {
        None =>
          Done({
            reviews_config,
            work_config,
            policy_rules: policy_config.all_rules(),
            catalog_products: None,
            authenticated_login: auth_login,
            fixture: None,
            problems: ReadOnlyArray::from_array(problems),
          })
        Some(rel_path) =>
          read_confined_reviews_fixture(workspace_root, rel_path).then(res => {
            let fixture = match res {
              Ok(f) => Some(f)
              Err(err) => {
                problems.push(err)
                None
              }
            }
            Done({
              reviews_config,
              work_config,
              policy_rules: policy_config.all_rules(),
              catalog_products: None,
              authenticated_login: auth_login,
              fixture,
              problems: ReadOnlyArray::from_array(problems),
            })
          })
      }
    })
  })
}

///|
/// Resolve the acting identity for workspace reviews with strict precedence:
/// 1. Authenticated `gh` login (ALWAYS overrides configured fallback actors)
/// 2. `[reviews] actor`
/// 3. `[work] actor`
/// 4. `ReadOnly` (when configured) or `NotRequired` (when unconfigured)
pub fn resolve_reviews_actor(
  inputs : WorkspaceReviewsInputs,
) -> @app.WorkActorSummary {
  let configured = inputs.reviews_config.has_configured_sources()
  match inputs.authenticated_login {
    Some(login) => Authenticated(login~, sources=[GitHub])
    None =>
      match inputs.reviews_config.actor {
        Some(actor) => ConfiguredActor(actor~)
        None =>
          match inputs.work_config.actor {
            Some(actor) => ConfiguredActor(actor~)
            None =>
              if configured {
                ReadOnly(
                  reason="No authenticated login or configured `[reviews] actor`; review actions are read-only.",
                )
              } else {
                NotRequired
              }
          }
      }
  }
}

///|
fn dto_role_of(role : @reviews.RaciRole) -> @app.ReviewRaciRole {
  match role {
    Responsible => Responsible
    Accountable => Accountable
    Consulted => Consulted
    Informed => Informed
  }
}

///|
fn domain_response_kind_of(
  kind : @app.ReviewResponseKindDto,
) -> @reviews.ReviewResponseKind {
  match kind {
    Approve => Approve
    RequestChanges => RequestChanges
    ReturnForRevision => ReturnForRevision
    Advise => Advise
  }
}

///|
fn dto_independence_status_of(
  status : @reviews.IndependenceStatus,
) -> @app.ReviewIndependenceStatusDto {
  match status {
    Verified => Verified
    Failed => Failed
    Unverified => Unverified
  }
}

///|
fn domain_independence_status_of(
  status : @app.ReviewIndependenceStatusDto,
) -> @reviews.IndependenceStatus {
  match status {
    Verified => Verified
    Failed => Failed
    Unverified => Unverified
  }
}

///|
fn tier_level_of(tier : @product.AssuranceTier) -> Int32 {
  match tier {
    SeparateActors => 1
    IndependentReview => 2
    IndependentHumanApproval => 3
  }
}

///|
fn tier_label_of(tier : @product.AssuranceTier) -> String {
  match tier {
    SeparateActors => "Tier 1 · Separate actors"
    IndependentReview => "Tier 2 · Independent review"
    IndependentHumanApproval => "Tier 3 · Independent human approval"
  }
}

///|
fn stronger_tier(
  a : @product.AssuranceTier,
  b : @product.AssuranceTier,
) -> @product.AssuranceTier {
  if tier_level_of(b) > tier_level_of(a) {
    b
  } else {
    a
  }
}

///|
fn product_tier_of_app(tier : @app.AssuranceTier) -> @product.AssuranceTier {
  match tier {
    SeparateActors => SeparateActors
    IndependentReview => IndependentReview
    IndependentHumanApproval => IndependentHumanApproval
  }
}

///|
fn normalize_catalog_token(raw : String) -> String {
  let trimmed = raw.trim().to_owned().to_lower()
  if trimmed.has_prefix("/") {
    trimmed[1:].to_owned()
  } else {
    trimmed
  }
}

///|
fn stem_of_doc_path(path : String) -> String {
  let norm = normalize_catalog_token(path)
  let base = match norm.rev_find("/") {
    Some(idx) => norm[idx + 1:].to_owned()
    None => norm
  }
  if base.has_suffix(".md") && base.length() > 3 {
    base[:base.length() - 3].to_owned()
  } else {
    base
  }
}

///|
fn catalog_ref_matches(
  ref_text : String,
  doc_path : String,
  title : String,
) -> Bool {
  let needle = normalize_catalog_token(ref_text)
  if needle.is_empty() {
    return false
  }
  let norm_path = normalize_catalog_token(doc_path)
  let norm_title = title.trim().to_owned().to_lower()
  if needle == norm_path || needle == norm_title {
    return true
  }
  if needle == stem_of_doc_path(norm_path) {
    return true
  }
  // Also allow matching `<dir>/product.md` by `<dir>` (e.g. `billing` -> `products/billing/product.md`).
  if norm_path.has_suffix("/product.md") || norm_path.has_suffix("/suite.md") {
    match norm_path.rev_find("/") {
      Some(slash) => {
        let parent = norm_path[:slash].to_owned()
        let dir_name = match parent.rev_find("/") {
          Some(p2) => parent[p2 + 1:].to_owned()
          None => parent
        }
        if needle == parent || needle == dir_name {
          return true
        }
      }
      None => ()
    }
  }
  false
}

///|
fn merge_catalog_policy_summary(
  summary : @app.PolicyApplicabilitySummary,
  current_tier : @product.AssuranceTier,
  conds : Array[@reviews.IndependenceCondition],
  enforced : Bool,
) -> (@product.AssuranceTier, Bool) {
  let mut next_tier = current_tier
  let mut next_enforced = enforced
  let cat_tier = product_tier_of_app(summary.effective_minimum)
  if tier_level_of(cat_tier) > tier_level_of(next_tier) {
    next_tier = cat_tier
    next_enforced = true
  }
  for ob in summary.obligations {
    if ob is Require(cond_name) {
      if parse_independence_condition_text(cond_name) is Some(c) &&
        !conds.contains(c) {
        conds.push(c)
        next_enforced = true
      }
    }
  }
  (next_tier, next_enforced)
}

///|
fn effective_policy_requirements(
  req : FixtureReviewRequest,
  assignment : @reviews.ResolvedAssignment,
  policy_rules : ReadOnlyArray[@product.PolicyRule],
  catalog_products : @app.WorkspaceProducts?,
) -> (
  @product.AssuranceTier,
  ReadOnlyArray[@reviews.IndependenceCondition],
  Bool,
) {
  let declared_tier = stronger_tier(req.required_tier, assignment.required_tier)
  let conds : Array[@reviews.IndependenceCondition] = []
  for c in req.extra_conditions {
    if !conds.contains(c) {
      conds.push(c)
    }
  }
  for c in assignment.extra_conditions {
    if !conds.contains(c) {
      conds.push(c)
    }
  }
  let mut eff_tier = declared_tier
  let mut enforced = false
  if !policy_rules.is_empty() {
    let eval = @product.evaluate_policy(policy_rules, {
      suite: req.scope.suite,
      product: req.scope.product,
      component: req.scope.component,
      capability: req.scope.capability,
      source_paths: [],
      activity: Some(req.activity),
      classifications: [],
    })
    if tier_level_of(eval.effective_minimum) > tier_level_of(eff_tier) {
      eff_tier = eval.effective_minimum
      enforced = true
    }
    for ob in eval.obligations {
      if ob is Require(cond_name) {
        if parse_independence_condition_text(cond_name.to_string()) is Some(c) &&
          !conds.contains(c) {
          conds.push(c)
          enforced = true
        }
      }
    }
  }
  // Combine Wave 5 product-catalog policy floors across all matching linked
  // targets (capabilities, products/suites, owned & standalone components).
  if catalog_products is Some(Available(catalog)) {
    if catalog.baseline_policy is Some(base_pol) {
      let (t, e) = merge_catalog_policy_summary(
        base_pol, eff_tier, conds, enforced,
      )
      eff_tier = t
      enforced = e
    }
    let cap_refs : Array[String] = []
    if req.linked_capability is Some(v) {
      cap_refs.push(v)
    }
    if req.scope.capability is Some(v) && !cap_refs.contains(v) {
      cap_refs.push(v)
    }
    for cap in catalog.capabilities {
      if cap.policy is Some(pol) &&
        cap_refs
        .iter()
        .any(r => catalog_ref_matches(r, cap.document_path, cap.title)) {
        let (t, e) = merge_catalog_policy_summary(
          pol, eff_tier, conds, enforced,
        )
        eff_tier = t
        enforced = e
      }
    }
    let prod_refs : Array[String] = []
    if req.linked_product is Some(v) {
      prod_refs.push(v)
    }
    if req.scope.product is Some(v) && !prod_refs.contains(v) {
      prod_refs.push(v)
    }
    if req.scope.suite is Some(v) && !prod_refs.contains(v) {
      prod_refs.push(v)
    }
    let comp_refs : Array[String] = []
    if req.linked_component is Some(v) {
      comp_refs.push(v)
    }
    if req.scope.component is Some(v) && !comp_refs.contains(v) {
      comp_refs.push(v)
    }
    for prod in catalog.products {
      if prod.policy is Some(pol) &&
        prod_refs
        .iter()
        .any(r => catalog_ref_matches(r, prod.document_path, prod.title)) {
        let (t, e) = merge_catalog_policy_summary(
          pol, eff_tier, conds, enforced,
        )
        eff_tier = t
        enforced = e
      }
      for comp in prod.components {
        if comp.policy is Some(pol) &&
          comp_refs
          .iter()
          .any(r => catalog_ref_matches(r, comp.document_path, comp.title)) {
          let (t, e) = merge_catalog_policy_summary(
            pol, eff_tier, conds, enforced,
          )
          eff_tier = t
          enforced = e
        }
      }
    }
    for comp in catalog.standalone_components {
      if comp.policy is Some(pol) &&
        comp_refs
        .iter()
        .any(r => catalog_ref_matches(r, comp.document_path, comp.title)) {
        let (t, e) = merge_catalog_policy_summary(
          pol, eff_tier, conds, enforced,
        )
        eff_tier = t
        enforced = e
      }
    }
  }
  (eff_tier, ReadOnlyArray::from_array(conds), enforced)
}

///|
fn authorship_of_request(
  req : FixtureReviewRequest,
) -> @reviews.AuthorshipEvidence {
  match req.author {
    None => UnknownAuthor
    Some(author_raw) => {
      let actor = @reviews.ActorId(author_raw) catch {
        _ => return UnknownAuthor
      }
      let rev_raw = req.authored_revision.unwrap_or(req.revision)
      let revision = @reviews.ArtifactRevision(rev_raw) catch {
        _ => return UnknownAuthor
      }
      let supervisor : @reviews.ActorId? = match req.author_supervisor {
        Some(sup) => Some(@reviews.ActorId(sup)) catch { _ => None }
        None => None
      }
      VerifiedAuthor(
        actor~,
        revision~,
        model_family=req.author_model_family,
        provider_id=req.author_provider,
        supervisor~,
      )
    }
  }
}

///|
fn actor_display_name_in(
  dir : @reviews.ParticipantDirectory,
  actor_id : String,
) -> String {
  match (@reviews.ActorId(actor_id) catch { _ => return actor_id }) {
    aid =>
      match dir.find_actor(aid) {
        Some(rec) => rec.display_name
        None => actor_id
      }
  }
}

///|
fn participation_rule_label(rule : @reviews.ParticipationRule) -> String {
  match rule {
    Designated => "Designated"
    AnyMember => "Any member"
    AllMembers => "All members"
    Quorum(required~) => "Quorum (\{required})"
    RoleCombination(required_roles~, ..) =>
      "Role combination (\{required_roles.length()})"
  }
}

///|
fn assignment_source_label(assignment : @reviews.ResolvedAssignment) -> String {
  match assignment.resolution {
    UnresolvedFallback(..) => "Workflow owner fallback"
    Resolved(..) =>
      match assignment.target {
        NamedPerson(_) => "Named person"
        Team(team_id) => "Team: \{team_id.to_string()}"
        OrganizationalRole(role_id) => "Role: \{role_id.to_string()}"
        AiAgent(_) => "AI agent"
      }
  }
}

///|
fn assignment_selection_reason(
  assignment : @reviews.ResolvedAssignment,
) -> String {
  match assignment.resolution {
    Resolved(selection_reason~, ..) => selection_reason
    UnresolvedFallback(reason~, ..) => reason
  }
}

///|
fn actor_matches_assignment(
  dir : @reviews.ParticipantDirectory,
  assignment : @reviews.ResolvedAssignment,
  ctx : @reviews.ActivityContext,
  actor_id : @reviews.ActorId,
  at_ms : Int64,
) -> Bool {
  match @reviews.check_actor_authority(dir, assignment, ctx, actor_id, at_ms) {
    Authorized(..) => true
    AuthorityDenied(..) => false
  }
}

///|
fn persisted_to_domain_response(
  dir : @reviews.ParticipantDirectory,
  req : FixtureReviewRequest,
  rec : PersistedReviewResponse,
) -> @reviews.ReviewResponse? {
  try {
    let request_id = @reviews.ReviewRequestId(rec.request_id)
    let artifact_revision = @reviews.ArtifactRevision(rec.artifact_revision)
    let policy_version = @reviews.PolicyVersion(rec.policy_version)
    let idempotency_key = @reviews.IdempotencyKey(rec.idempotency_key)
    let actual_actor = @reviews.ActorId(rec.actual_actor)
    let represented_principal = @reviews.ActorId(rec.represented_principal)
    let delegation_id : @reviews.DelegationId? = match rec.delegation_id {
      Some(d) => Some(@reviews.DelegationId(d))
      None => None
    }
    let actual_actor_kind : @reviews.ActorKind = match
      dir.find_actor(actual_actor) {
      Some(a) => a.kind
      None => Human
    }
    let actor_authority_kind : @reviews.ActorAuthorityKind = match
      rec.actor_authority_kind {
      Authenticated => Authenticated
      Configured => Configured
    }
    let stored_tier = @product.AssuranceTier::of_level(rec.evaluated_tier).unwrap_or(
      SeparateActors,
    )
    let response_kind = domain_response_kind_of(rec.response_kind)
    let checks : Array[@reviews.ConditionCheck] = []
    for cond_name in rec.verified_conditions {
      checks.push({
        condition_name: cond_name,
        verdict: Verified(evidence_ref=rec.independence_summary),
      })
    }
    // Re-check authorship on persisted history lines (DEC-1 / F6) so a hand-edited
    // JSONL line falsely marked `Verified` for the author (or author's delegate)
    // is downgraded to `Failed` and can never satisfy participation or approvals.
    let mut effective_status = domain_independence_status_of(
      rec.independence_verdict,
    )
    let is_creditable = response_kind == Approve || response_kind == Advise
    if is_creditable {
      match authorship_of_request(req) {
        VerifiedAuthor(actor=author_actor, revision=authored_rev, ..) =>
          if artifact_revision == authored_rev &&
            (
              actual_actor == author_actor ||
              represented_principal == author_actor
            ) {
            effective_status = Failed
            checks.push({
              condition_name: "separate-actors",
              verdict: Failed(
                reason="Persisted response matches the artifact author for revision `\{authored_rev.to_string()}`.",
                evidence_ref=Some(rec.idempotency_key),
              ),
            })
          }
        UnknownAuthor => ()
      }
    }
    let held_roles : Array[@reviews.OrgRoleId] = []
    for role_raw in rec.held_roles {
      if (Some(@reviews.OrgRoleId(role_raw)) catch { _ => None }) is Some(rid) {
        held_roles.push(rid)
      }
    }
    let independence : @reviews.IndependenceEvaluation = {
      status: effective_status,
      required_tier: stored_tier,
      checks: ReadOnlyArray::from_array(checks),
    }
    Some({
      request_id,
      artifact_revision,
      policy_version,
      idempotency_key,
      actual_actor,
      actual_actor_kind,
      actor_authority_kind,
      authority_snapshot: Authorized(
        basis=rec.authority_basis,
        principal=represented_principal,
        delegation_id~,
        held_roles=ReadOnlyArray::from_array(held_roles),
      ),
      response_kind,
      independence,
      agent_evidence: None,
      note: rec.note,
      recorded_at_ms: rec.recorded_at_ms,
    })
  } catch {
    _ => None
  }
}

///|
fn response_matches_assignment(
  rec : PersistedReviewResponse,
  assignment_id : String,
  allow_unbound~ : Bool = false,
) -> Bool {
  match rec.assignment_id {
    Some(aid) => aid == assignment_id
    None => allow_unbound
  }
}

///|
fn effective_policy_version(
  req : FixtureReviewRequest,
  assignment : @reviews.ResolvedAssignment,
) -> Result[@reviews.PolicyVersion, String] {
  let rule_pv = assignment.policy_version.to_string()
  match req.policy_version {
    None => Ok(assignment.policy_version)
    Some(req_pv) => {
      let parsed_req = @reviews.PolicyVersion(req_pv) catch {
        err => return Err("Invalid policy version: \{err}")
      }
      if parsed_req.to_string() == rule_pv {
        Ok(assignment.policy_version)
      } else {
        let combined = "\{parsed_req.to_string()}@\{rule_pv}"
        let parsed = @reviews.PolicyVersion(combined) catch {
          err => return Err("Invalid combined policy version: \{err}")
        }
        Ok(parsed)
      }
    }
  }
}

///|
fn persisted_to_dto_decision(
  dir : @reviews.ParticipantDirectory,
  rec : PersistedReviewResponse,
  active_revision : String,
  active_policy_version : String,
  active_tier : @product.AssuranceTier,
  source_label : String,
) -> @app.ReviewDecisionRecord {
  let superseded = rec.artifact_revision != active_revision ||
    rec.policy_version != active_policy_version ||
    rec.evaluated_tier < tier_level_of(active_tier)
  {
    idempotency_key: rec.idempotency_key,
    request_id: rec.request_id,
    artifact_revision: rec.artifact_revision,
    policy_version: rec.policy_version,
    actual_actor: rec.actual_actor,
    actor_display_name: actor_display_name_in(dir, rec.actual_actor),
    actor_authority_kind: rec.actor_authority_kind,
    represented_principal: rec.represented_principal,
    delegation_id: rec.delegation_id,
    selection_reason: rec.selection_reason,
    authority_basis: rec.authority_basis,
    response_kind: rec.response_kind,
    independence_status: rec.independence_verdict,
    independence_summary: rec.independence_summary,
    note: rec.note,
    recorded_at_ms: rec.recorded_at_ms,
    is_historical: superseded,
    trusted_writer_source: source_label,
  }
}

///|
fn dto_independence_summary(
  eval : @reviews.IndependenceEvaluation,
  policy_enforced : Bool,
) -> @app.ReviewIndependenceSummary {
  let conditions : Array[@app.ReviewConditionResultDto] = []
  let mut first_issue : String? = None
  for check in eval.checks {
    let (status, detail, evidence_ref) : (
      @app.ReviewIndependenceStatusDto,
      String,
      String?,
    ) = match check.verdict {
      Verified(evidence_ref~) => (Verified, "Verified", Some(evidence_ref))
      Failed(reason~, evidence_ref~) => {
        if first_issue is None {
          first_issue = Some(reason)
        }
        (Failed, reason, evidence_ref)
      }
      Unverified(reason~) => {
        if first_issue is None {
          first_issue = Some(reason)
        }
        (Unverified, reason, None)
      }
    }
    conditions.push({
      condition: check.condition_name,
      status,
      detail,
      evidence_ref,
    })
  }
  let status = dto_independence_status_of(eval.status)
  let summary = match status {
    Verified =>
      "All Tier \{tier_level_of(eval.required_tier)} independence checks verified."
    Failed => first_issue.unwrap_or("Independence check failed.")
    Unverified =>
      first_issue.unwrap_or(
        "Independence could not be verified from available evidence.",
      )
  }
  {
    required_tier: tier_level_of(eval.required_tier),
    required_tier_label: tier_label_of(eval.required_tier),
    policy_enforced,
    status,
    summary,
    conditions: ReadOnlyArray::from_array(conditions),
  }
}

///|
fn default_creditable_response_for(
  role : @reviews.RaciRole,
) -> @reviews.ReviewResponseKind {
  match role {
    Consulted => Advise
    Responsible | Accountable | Informed => Approve
  }
}

///|
fn select_assignment_for_actor(
  dir : @reviews.ParticipantDirectory,
  assignments : ReadOnlyArray[@reviews.ResolvedAssignment],
  ctx : @reviews.ActivityContext,
  actor_id : @reviews.ActorId?,
  at_ms : Int64,
) -> (@reviews.ResolvedAssignment?, Array[@reviews.ResolvedAssignment]) {
  let informed : Array[@reviews.ResolvedAssignment] = []
  let actionable : Array[@reviews.ResolvedAssignment] = []
  for a in assignments {
    if a.role == Informed {
      match actor_id {
        Some(aid) =>
          if actor_matches_assignment(dir, a, ctx, aid, at_ms) {
            informed.push(a)
          }
        None => informed.push(a)
      }
    } else {
      actionable.push(a)
    }
  }
  match actor_id {
    Some(aid) => {
      for a in actionable {
        if actor_matches_assignment(dir, a, ctx, aid, at_ms) {
          return (Some(a), informed)
        }
      }
      // If the actor is not directly authorized on any actionable assignment,
      // still check if there is an actionable assignment (shown disabled / read-only)
      // ONLY when the actor has no informed-only match; otherwise keep informed-only clean.
      if !informed.is_empty() {
        return (None, informed)
      }
      if !actionable.is_empty() {
        return (Some(actionable[0]), informed)
      }
      (None, informed)
    }
    None =>
      if !actionable.is_empty() {
        (Some(actionable[0]), informed)
      } else {
        (None, informed)
      }
  }
}

///|
/// Pure projection building a deterministic `WorkspaceReviewsReport` from
/// loaded workspace inputs and `.mission-control/reviews-history.jsonl` entries.
pub fn build_workspace_reviews_report(
  workspace_id : @app.WorkspaceId,
  inputs : WorkspaceReviewsInputs,
  persisted_history : ReadOnlyArray[PersistedReviewResponse],
  history_problems : ReadOnlyArray[String],
  now_ms : Int64,
) -> @app.WorkspaceReviewsReport {
  let configured = inputs.reviews_config.has_configured_sources()
  let actor = resolve_reviews_actor(inputs)
  let problems : Array[String] = []
  for p in inputs.problems {
    problems.push(p)
  }
  for p in history_problems {
    problems.push(p)
  }
  guard inputs.fixture is Some(fixture) else {
    return {
      workspace: workspace_id,
      configured,
      actor,
      requests: [],
      recent_notices: [],
      problems: ReadOnlyArray::from_array(problems),
    }
  }
  let actor_id_opt : @reviews.ActorId? = match actor {
    Authenticated(login~, ..) =>
      Some(@reviews.ActorId(login)) catch {
        _ => None
      }
    ConfiguredActor(actor=a) => Some(@reviews.ActorId(a)) catch { _ => None }
    ReadOnly(..) | NotRequired => None
  }
  let actor_lower : String? = actor_id_opt.map(a => a.to_string().to_lower())
  let requests_out : Array[@app.ReviewRequestSummary] = []
  let notices_out : Array[@app.ReviewNotice] = []
  let seen_notice_ids : Map[String, Unit] = Map([])

  for req in fixture.requests {
    let resolved_all = @reviews.resolve_raci_assignments(
      fixture.directory,
      fixture.rules,
      req.scope,
      now_ms,
    )
    let (selected_opt, informed_list) = select_assignment_for_actor(
      fixture.directory,
      resolved_all,
      req.scope,
      actor_id_opt,
      now_ms,
    )
    for inf in informed_list {
      let nid = "notice:\{req.id}:\{inf.rule_id}"
      if seen_notice_ids.get(nid) is None {
        seen_notice_ids[nid] = ()
        notices_out.push({
          id: nid,
          artifact_id: req.artifact_id,
          artifact_title: req.artifact_title,
          artifact_kind: req.artifact_kind,
          artifact_path: req.artifact_path,
          revision: req.revision,
          workflow_trail: req.workflow_trail,
          selection_reason: assignment_selection_reason(inf),
          summary: "No response needed",
          recorded_at_ms: now_ms,
        })
      }
    }
    guard selected_opt is Some(assignment) else { continue }
    let (eff_tier, eff_conds, policy_enforced) = effective_policy_requirements(
      req,
      assignment,
      inputs.policy_rules,
      inputs.catalog_products,
    )
    let active_policy_ver = match effective_policy_version(req, assignment) {
      Ok(pv) => pv
      Err(_) => assignment.policy_version
    }
    let active_policy_ver_text = active_policy_ver.to_string()
    let effective_assignment : @reviews.ResolvedAssignment = {
      ..assignment,
      policy_version: active_policy_ver,
      required_tier: eff_tier,
      extra_conditions: eff_conds,
    }
    let non_informed_count = resolved_all
      .iter()
      .filter(a => a.role != Informed)
      .count()
    let allow_unbound = non_informed_count == 1
    let dto_decisions : Array[@app.ReviewDecisionRecord] = []
    let domain_responses : Array[@reviews.ReviewResponse] = []
    for h in req.history {
      if h.request_id == req.id &&
        response_matches_assignment(
          h,
          effective_assignment.rule_id,
          allow_unbound~,
        ) {
        dto_decisions.push(
          persisted_to_dto_decision(
            fixture.directory,
            h,
            req.revision,
            active_policy_ver_text,
            eff_tier,
            "fixture",
          ),
        )
        if persisted_to_domain_response(fixture.directory, req, h) is Some(dr) {
          domain_responses.push(dr)
        }
      }
    }
    for h in persisted_history {
      if h.request_id == req.id &&
        response_matches_assignment(
          h,
          effective_assignment.rule_id,
          allow_unbound~,
        ) {
        dto_decisions.push(
          persisted_to_dto_decision(
            fixture.directory,
            h,
            req.revision,
            active_policy_ver_text,
            eff_tier,
            "history-log",
          ),
        )
        if persisted_to_domain_response(fixture.directory, req, h) is Some(dr) {
          domain_responses.push(dr)
        }
      }
    }

    let active_rev = @reviews.ArtifactRevision(req.revision) catch {
      _ => continue
    }
    let part_eval = @reviews.evaluate_participation(
      fixture.directory,
      effective_assignment,
      req.scope,
      active_rev,
      ReadOnlyArray::from_array(domain_responses),
    )
    let (satisfied, blocked, outstanding_roles, part_summary) : (
      Bool,
      Bool,
      ReadOnlyArray[String],
      String,
    ) = match part_eval.outcome {
      Satisfied => (true, false, [], "Satisfied on \{req.revision}")
      BlockedByResponse(reason~, ..) => (false, true, [], reason)
      Pending(reason~, outstanding_roles~, ..) =>
        (
          false,
          false,
          ReadOnlyArray::from_array(
            outstanding_roles.iter().map(r => r.to_string()).collect(),
          ),
          reason,
        )
      NoticeOnly => (true, false, [], "Notice only")
    }
    let participation : @app.ReviewParticipationSummary = {
      rule_label: participation_rule_label(effective_assignment.participation),
      satisfied,
      blocked,
      credited_count: part_eval.credited_count,
      required_count: part_eval.required_count,
      outstanding_roles,
      summary: part_summary,
    }

    let authorship = authorship_of_request(req)
    let (
      can_respond,
      cannot_respond_reason,
      authority_statement,
      independence_summary,
    ) : (Bool, String?, String, @app.ReviewIndependenceSummary) = match
      actor_id_opt {
      None => {
        let preview_actor = fixture.directory.workflow_owner
        let ind = @reviews.evaluate_independence(
          eff_tier,
          eff_conds,
          authorship,
          preview_actor,
          Human,
          preview_actor,
          effective_assignment.role,
          default_creditable_response_for(effective_assignment.role),
          active_rev,
          None,
        )
        let reason = match actor {
          ReadOnly(reason~) => reason
          _ => "No active actor configured; review actions are read-only."
        }
        (
          false,
          Some(reason),
          "Read-only mode (no active actor)",
          dto_independence_summary(ind, policy_enforced),
        )
      }
      Some(aid) => {
        let auth_snap = @reviews.check_actor_authority(
          fixture.directory,
          effective_assignment,
          req.scope,
          aid,
          now_ms,
        )
        let actor_kind : @reviews.ActorKind = match
          fixture.directory.find_actor(aid) {
          Some(rec) => rec.kind
          None => Human
        }
        match auth_snap {
          AuthorityDenied(reason~) => {
            let ind = @reviews.evaluate_independence(
              eff_tier,
              eff_conds,
              authorship,
              aid,
              actor_kind,
              aid,
              effective_assignment.role,
              default_creditable_response_for(effective_assignment.role),
              active_rev,
              None,
            )
            (
              false,
              Some(reason),
              "Not authorized for this assignment",
              dto_independence_summary(ind, policy_enforced),
            )
          }
          Authorized(basis~, principal~, ..) => {
            let ind = @reviews.evaluate_independence(
              eff_tier,
              eff_conds,
              authorship,
              aid,
              actor_kind,
              principal,
              effective_assignment.role,
              default_creditable_response_for(effective_assignment.role),
              active_rev,
              None,
            )
            let ind_dto = dto_independence_summary(ind, policy_enforced)
            match ind.status {
              Failed => (false, Some(ind_dto.summary), basis, ind_dto)
              Verified | Unverified => (true, None, basis, ind_dto)
            }
          }
        }
      }
    }

    let role_dto = dto_role_of(effective_assignment.role)
    requests_out.push({
      id: req.id,
      artifact_id: req.artifact_id,
      artifact_title: req.artifact_title,
      artifact_kind: req.artifact_kind,
      artifact_path: req.artifact_path,
      revision: req.revision,
      raci_role: role_dto,
      action_label: role_dto.action_label(),
      workflow_trail: req.workflow_trail,
      requester: req.requester,
      author: req.author,
      selection_reason: assignment_selection_reason(effective_assignment),
      assignment_source: assignment_source_label(effective_assignment),
      authority_statement,
      policy_version: active_policy_ver_text,
      question: req.question,
      progress_effect: req.progress_effect,
      previous_revision_label: req.previous_revision_label,
      previous_revision_summary: req.previous_revision_summary,
      requested_change_summary: req.requested_change_summary,
      linked_product: req.linked_product,
      linked_capability: req.linked_capability,
      linked_component: req.linked_component,
      can_respond,
      cannot_respond_reason,
      participation,
      independence: independence_summary,
      decisions: ReadOnlyArray::from_array(dto_decisions),
    })
  }

  for n in fixture.notices {
    let audience_ok = if n.audience.is_empty() {
      true
    } else {
      match actor_lower {
        None => true
        Some(al) =>
          n.audience.iter().any(a => a.trim().to_owned().to_lower() == al)
      }
    }
    if audience_ok && seen_notice_ids.get(n.id) is None {
      seen_notice_ids[n.id] = ()
      notices_out.push({
        id: n.id,
        artifact_id: n.artifact_id,
        artifact_title: n.artifact_title,
        artifact_kind: n.artifact_kind,
        artifact_path: n.artifact_path,
        revision: n.revision,
        workflow_trail: n.workflow_trail,
        selection_reason: n.selection_reason,
        summary: n.summary,
        recorded_at_ms: n.recorded_at_ms,
      })
    }
  }

  requests_out.sort_by(@app.ReviewRequestSummary::compare)
  notices_out.sort_by(@app.ReviewNotice::compare)
  {
    workspace: workspace_id,
    configured,
    actor,
    requests: ReadOnlyArray::from_array(requests_out),
    recent_notices: ReadOnlyArray::from_array(notices_out),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Outcome of pure review-response submission evaluation before the server
/// shell appends to `.mission-control/reviews-history.jsonl`.
#derive(Eq, Debug)
pub(all) enum SubmitReviewEval {
  Persist(
    persisted~ : PersistedReviewResponse,
    reply~ : @app.SubmitReviewResponseReply,
  )
  Immediate(@app.SubmitReviewResponseReply)
}

///|
/// Pure evaluator for `submit_review_response`:
/// 1. Checks exact `idempotency_key` matches FIRST (returning `Duplicate` even
///    after the active revision advances, or `IdempotencyConflict` on mismatch).
/// 2. Checks actor authority (`ReadOnly` -> `AuthorityDenied`).
/// 3. Checks `expected_revision == request.revision` (`StaleRevision` with fresh report).
/// 4. Checks RACI role compatibility, directory authority at `now_ms`, and
///    independence (rejecting author self-approval or Tier 3 AI approval).
/// 5. Produces a versioned `PersistedReviewResponse` (`schema_version = 1`)
///    and updated `WorkspaceReviewsReport`.
pub fn evaluate_submit_review_response(
  workspace_id : @app.WorkspaceId,
  inputs : WorkspaceReviewsInputs,
  persisted_history : ReadOnlyArray[PersistedReviewResponse],
  history_problems : ReadOnlyArray[String],
  cmd : @app.SubmitReviewResponse,
  now_ms : Int64,
) -> SubmitReviewEval {
  guard inputs.fixture is Some(fixture) else {
    return Immediate(
      Unavailable(
        reason="Workspace reviews are not configured (`[reviews] reviews_fixture` missing or unreadable).",
      ),
    )
  }
  let actor = resolve_reviews_actor(inputs)
  let (actor_raw, authority_kind) : (String, @app.ReviewActorAuthorityKind) = match
    actor {
    Authenticated(login~, ..) => (login, Authenticated)
    ConfiguredActor(actor=a) => (a, Configured)
    ReadOnly(reason~) => return Immediate(AuthorityDenied(reason~))
    NotRequired =>
      return Immediate(
        Unavailable(reason="Workspace reviews are not configured."),
      )
  }
  let trimmed_key = cmd.idempotency_key.trim().to_owned()
  let parsed_key = @reviews.IdempotencyKey(trimmed_key) catch {
    err =>
      return Immediate(
        IdempotencyConflict(
          idempotency_key=cmd.idempotency_key,
          reason="Invalid idempotency_key: \{err}",
        ),
      )
  }
  let canonical_key = parsed_key.to_string()

  // Step 1: Idempotency check FIRST (before revision and authority checks) so
  // lost-reply retries return Duplicate even after the active revision advances.
  let current_report = build_workspace_reviews_report(
    workspace_id, inputs, persisted_history, history_problems, now_ms,
  )
  for existing in persisted_history {
    if existing.idempotency_key == canonical_key {
      let same = existing.request_id == cmd.request_id &&
        existing.artifact_revision == cmd.expected_revision &&
        existing.actual_actor == actor_raw &&
        existing.response_kind == cmd.response_kind &&
        existing.note == cmd.note
      if same {
        let active_req_opt = fixture.requests
          .iter()
          .find_first(r => r.id == existing.request_id)
        let active_rev = active_req_opt
          .map(r => r.revision)
          .unwrap_or(existing.artifact_revision)
        let active_pv = match active_req_opt {
          Some(r) =>
            match
              current_report.requests.iter().find_first(sr => sr.id == r.id) {
              Some(sr) => sr.policy_version
              None => r.policy_version.unwrap_or(existing.policy_version)
            }
          None => existing.policy_version
        }
        let active_tier = @product.AssuranceTier::of_level(
          existing.evaluated_tier,
        ).unwrap_or(SeparateActors)
        let record = persisted_to_dto_decision(
          fixture.directory,
          existing,
          active_rev,
          active_pv,
          active_tier,
          "history-log",
        )
        return Immediate(Duplicate(record~, report=current_report))
      } else {
        return Immediate(
          IdempotencyConflict(
            idempotency_key=canonical_key,
            reason="Idempotency key `\{canonical_key}` was already used with different response parameters.",
          ),
        )
      }
    }
  }

  // Step 2: Locate request and validate domain identifiers before persistence.
  let req = match
    fixture.requests.iter().find_first(r => r.id == cmd.request_id) {
    Some(r) => r
    None =>
      return Immediate(
        Unavailable(reason="Review request `\{cmd.request_id}` was not found."),
      )
  }
  let _ = @reviews.ReviewRequestId(req.id) catch {
    err => return Immediate(Unavailable(reason="Invalid request id: \{err}"))
  }

  // Step 3: Revision check
  if cmd.expected_revision != req.revision {
    return Immediate(
      StaleRevision(
        expected=req.revision,
        received=cmd.expected_revision,
        report=current_report,
      ),
    )
  }

  // Step 4: Resolve RACI assignment, check role compatibility, directory
  // authority at `now_ms`, and three-valued independence via `@reviews`.
  let actual_actor = @reviews.ActorId(actor_raw) catch {
    err => return Immediate(AuthorityDenied(reason="Invalid actor id: \{err}"))
  }
  let resolved_all = @reviews.resolve_raci_assignments(
    fixture.directory,
    fixture.rules,
    req.scope,
    now_ms,
  )
  let (selected_opt, _) = select_assignment_for_actor(
    fixture.directory,
    resolved_all,
    req.scope,
    Some(actual_actor),
    now_ms,
  )
  guard selected_opt is Some(assignment) else {
    return Immediate(
      AuthorityDenied(
        reason="Actor `\{actor_raw}` has no actionable review assignment on `\{req.id}`.",
      ),
    )
  }
  let active_policy_ver = match effective_policy_version(req, assignment) {
    Ok(pv) => pv
    Err(reason) => return Immediate(Unavailable(reason~))
  }
  let active_policy_ver_text = active_policy_ver.to_string()
  let (eff_tier, eff_conds, policy_enforced) = effective_policy_requirements(
    req,
    assignment,
    inputs.policy_rules,
    inputs.catalog_products,
  )
  let effective_assignment : @reviews.ResolvedAssignment = {
    ..assignment,
    policy_version: active_policy_ver,
    required_tier: eff_tier,
    extra_conditions: eff_conds,
  }
  let domain_kind = domain_response_kind_of(cmd.response_kind)
  if effective_assignment.role == Informed {
    return Immediate(
      AuthorityDenied(reason="Informed notices do not accept responses."),
    )
  }
  if !effective_assignment.role.is_response_kind_compatible(domain_kind) {
    return Immediate(
      AuthorityDenied(
        reason="Response kind `\{cmd.response_kind.label()}` is not valid for role `\{dto_role_of(effective_assignment.role).label()}`.",
      ),
    )
  }
  let auth_snap = @reviews.check_actor_authority(
    fixture.directory,
    effective_assignment,
    req.scope,
    actual_actor,
    now_ms,
  )
  let (authority_basis, principal_id, delegation_id, held_roles) : (
    String,
    @reviews.ActorId,
    String?,
    ReadOnlyArray[String],
  ) = match auth_snap {
    AuthorityDenied(reason~) => return Immediate(AuthorityDenied(reason~))
    Authorized(basis~, principal~, delegation_id~, held_roles~) =>
      (
        basis,
        principal,
        delegation_id.map(d => d.to_string()),
        ReadOnlyArray::from_array(
          held_roles.iter().map(r => r.to_string()).collect(),
        ),
      )
  }
  let active_rev = @reviews.ArtifactRevision(req.revision) catch {
    err => return Immediate(Unavailable(reason="Invalid revision: \{err}"))
  }
  let actor_kind : @reviews.ActorKind = match
    fixture.directory.find_actor(actual_actor) {
    Some(rec) => rec.kind
    None => Human
  }
  let authorship = authorship_of_request(req)
  let ind_eval = @reviews.evaluate_independence(
    eff_tier,
    eff_conds,
    authorship,
    actual_actor,
    actor_kind,
    principal_id,
    effective_assignment.role,
    domain_kind,
    active_rev,
    None,
  )
  let ind_dto = dto_independence_summary(ind_eval, policy_enforced)
  if ind_eval.status == Failed {
    return Immediate(AuthorityDenied(reason=ind_dto.summary))
  }

  let verified_conditions : Array[String] = []
  for chk in ind_eval.checks {
    if chk.verdict is Verified(..) {
      verified_conditions.push(chk.condition_name)
    }
  }
  let persisted : PersistedReviewResponse = {
    schema_version: reviews_history_schema_version,
    request_id: req.id,
    assignment_id: Some(effective_assignment.rule_id),
    artifact_revision: req.revision,
    policy_version: active_policy_ver_text,
    idempotency_key: canonical_key,
    actual_actor: actor_raw,
    actor_authority_kind: authority_kind,
    represented_principal: principal_id.to_string(),
    delegation_id,
    selection_reason: assignment_selection_reason(effective_assignment),
    authority_basis,
    response_kind: cmd.response_kind,
    independence_verdict: ind_dto.status,
    independence_summary: ind_dto.summary,
    evaluated_tier: tier_level_of(eff_tier),
    verified_conditions: ReadOnlyArray::from_array(verified_conditions),
    held_roles,
    agent_evidence: None,
    note: cmd.note,
    recorded_at_ms: now_ms,
  }
  let next_history = persisted_history.iter().collect()
  next_history.push(persisted)
  let updated_report = build_workspace_reviews_report(
    workspace_id,
    inputs,
    ReadOnlyArray::from_array(next_history),
    history_problems,
    now_ms,
  )
  let record = persisted_to_dto_decision(
    fixture.directory,
    persisted,
    req.revision,
    active_policy_ver_text,
    eff_tier,
    "history-log",
  )
  Persist(persisted~, reply=Accepted(record~, report=updated_report))
}

///|
/// One actor-independent evaluated review obligation across every non-Informed
/// RACI assignment of one request, preserving request scope metadata for
/// per-item decision projection (DEC-1 / DEC-2).
#derive(Eq, Debug)
pub(all) struct EvaluatedReviewObligation {
  request_id : String
  rule_id : String
  artifact_id : String
  artifact_path : String?
  scope_artifact_ref : String
  role : @app.ReviewRaciRole
  target_label : String
  effective_tier : Int32
  satisfied : Bool
  blocked : Bool
  summary : String
}

///|
/// Pure actor-independent evaluation of every non-Informed RACI assignment for
/// every request in `inputs`. Never consults the current viewer or
/// `select_assignment_for_actor`. Returns `(obligations, problem_count, configured)`.
pub fn evaluate_workspace_review_obligations(
  inputs : WorkspaceReviewsInputs,
  persisted_history : ReadOnlyArray[PersistedReviewResponse],
  history_problems : ReadOnlyArray[String],
  now_ms : Int64,
) -> (ReadOnlyArray[EvaluatedReviewObligation], Int32, Bool) {
  let configured = inputs.reviews_config.has_configured_sources()
  let mut problem_count = inputs.problems.length() + history_problems.length()
  let obligations : Array[EvaluatedReviewObligation] = []
  guard inputs.fixture is Some(fixture) else {
    return (ReadOnlyArray::from_array(obligations), problem_count, configured)
  }
  for req in fixture.requests {
    let active_rev = @reviews.ArtifactRevision(req.revision) catch {
      _ => {
        problem_count += 1
        continue
      }
    }
    let resolved_all = @reviews.resolve_raci_assignments(
      fixture.directory,
      fixture.rules,
      req.scope,
      now_ms,
    )
    let non_informed_count = resolved_all
      .iter()
      .filter(a => a.role != Informed)
      .count()
    let allow_unbound = non_informed_count == 1
    // Fail closed if any history record for this request cannot construct a
    // valid domain ReviewResponse (e.g., overlong idempotency key or invalid
    // actor/revision/policy token), so corrupt blocking records never vanish.
    for h in req.history {
      if h.request_id == req.id &&
        persisted_to_domain_response(fixture.directory, req, h) is None {
        problem_count += 1
      }
    }
    for h in persisted_history {
      if h.request_id == req.id &&
        persisted_to_domain_response(fixture.directory, req, h) is None {
        problem_count += 1
      }
    }
    for assignment in resolved_all {
      if assignment.role == Informed {
        continue
      }
      let (eff_tier, eff_conds, _) = effective_policy_requirements(
        req,
        assignment,
        inputs.policy_rules,
        inputs.catalog_products,
      )
      let active_policy_ver = match effective_policy_version(req, assignment) {
        Ok(pv) => pv
        Err(_) => {
          problem_count += 1
          continue
        }
      }
      let effective_assignment : @reviews.ResolvedAssignment = {
        ..assignment,
        policy_version: active_policy_ver,
        required_tier: eff_tier,
        extra_conditions: eff_conds,
      }
      let domain_responses : Array[@reviews.ReviewResponse] = []
      for h in req.history {
        if h.request_id == req.id &&
          response_matches_assignment(
            h,
            effective_assignment.rule_id,
            allow_unbound~,
          ) {
          if persisted_to_domain_response(fixture.directory, req, h) is Some(dr) {
            domain_responses.push(dr)
          }
        }
      }
      for h in persisted_history {
        if h.request_id == req.id &&
          response_matches_assignment(
            h,
            effective_assignment.rule_id,
            allow_unbound~,
          ) {
          if persisted_to_domain_response(fixture.directory, req, h) is Some(dr) {
            domain_responses.push(dr)
          }
        }
      }
      let part_eval = @reviews.evaluate_participation(
        fixture.directory,
        effective_assignment,
        req.scope,
        active_rev,
        ReadOnlyArray::from_array(domain_responses),
      )
      let (satisfied, blocked, summary) : (Bool, Bool, String) = match
        part_eval.outcome {
        Satisfied => (true, false, "Satisfied on \{req.revision}")
        BlockedByResponse(reason~, ..) => (false, true, reason)
        Pending(reason~, ..) => (false, false, reason)
        NoticeOnly => (true, false, "Notice only")
      }
      obligations.push({
        request_id: req.id,
        rule_id: effective_assignment.rule_id,
        artifact_id: req.artifact_id,
        artifact_path: req.artifact_path,
        scope_artifact_ref: req.scope.artifact_ref.to_string(),
        role: dto_role_of(effective_assignment.role),
        target_label: assignment_source_label(effective_assignment),
        effective_tier: tier_level_of(eff_tier),
        satisfied,
        blocked,
        summary,
      })
    }
  }
  (ReadOnlyArray::from_array(obligations), problem_count, configured)
}

///|
/// Fold a slice of evaluated review obligations into a
/// `DecisionReviewsSummaryDto` for Rego `input.reviews`.
pub fn summarize_review_obligations(
  configured : Bool,
  problem_count : Int32,
  obligations : ReadOnlyArray[EvaluatedReviewObligation],
) -> @app.DecisionReviewsSummaryDto {
  let required_count = obligations.length()
  let mut satisfied_count = 0
  let mut pending_count = 0
  let mut blocked_count = 0
  let mut effective_tier = 0
  let missing : Array[String] = []
  for ob in obligations {
    if ob.effective_tier > effective_tier {
      effective_tier = ob.effective_tier
    }
    if ob.satisfied {
      satisfied_count += 1
    } else if ob.blocked {
      blocked_count += 1
      missing.push(
        "\{ob.request_id} (\{ob.role.label()} · \{ob.target_label}): \{ob.summary}",
      )
    } else {
      pending_count += 1
      missing.push(
        "\{ob.request_id} (\{ob.role.label()} · \{ob.target_label}): \{ob.summary}",
      )
    }
  }
  let approvals_complete = problem_count == 0 &&
    pending_count == 0 &&
    blocked_count == 0
  {
    configured,
    problem_count,
    required_count,
    satisfied_count,
    pending_count,
    blocked_count,
    approvals_complete,
    effective_tier,
    missing_approvals: ReadOnlyArray::from_array(missing),
  }
}

///|
/// Actor-independent workspace-wide review gate summary for Rego decision
/// evaluation (DEC-1).
pub fn evaluate_workspace_review_gates(
  inputs : WorkspaceReviewsInputs,
  persisted_history : ReadOnlyArray[PersistedReviewResponse],
  history_problems : ReadOnlyArray[String],
  now_ms : Int64,
) -> @app.DecisionReviewsSummaryDto {
  let (obligations, problem_count, configured) = evaluate_workspace_review_obligations(
    inputs, persisted_history, history_problems, now_ms,
  )
  summarize_review_obligations(configured, problem_count, obligations)
}

///|
pub extend EvaluatedReviewObligation with Eq::{not_equal, equal}

///|
pub extend EvaluatedReviewObligation with @debug.Debug::{to_repr}

///|
pub extend PersistedReviewResponse with Eq::{not_equal, equal}

///|
pub extend PersistedReviewResponse with @debug.Debug::{to_repr}

///|
pub extend FixtureReviewRequest with Eq::{not_equal, equal}

///|
pub extend FixtureReviewRequest with @debug.Debug::{to_repr}

///|
pub extend FixtureReviewNotice with Eq::{not_equal, equal}

///|
pub extend FixtureReviewNotice with @debug.Debug::{to_repr}

///|
pub extend ParsedReviewsFixture with Eq::{not_equal, equal}

///|
pub extend ParsedReviewsFixture with @debug.Debug::{to_repr}

///|
pub extend WorkspaceReviewsInputs with Eq::{not_equal, equal}

///|
pub extend WorkspaceReviewsInputs with @debug.Debug::{to_repr}

///|
pub extend SubmitReviewEval with Eq::{not_equal, equal}

///|
pub extend SubmitReviewEval with @debug.Debug::{to_repr}
