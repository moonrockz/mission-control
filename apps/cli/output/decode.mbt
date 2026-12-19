///|
/// Raised when a text is not a JSONL line that this command can read.
#derive(Eq, Debug)
pub(all) suberror LineError {
  /// The text is not JSON. The text is the parser message.
  NotJson(String)
  /// The JSON value is not an object.
  NotObject
  /// The object has only reserved keys.
  NoRecordKey
  /// The object has more than one key that is not reserved.
  SeveralRecordKeys(Array[String])
  /// The record key names no record type.
  UnknownRecordType(String)
  /// The object has no `v` text.
  MissingVersion
  /// `v` is not a semantic version.
  InvalidVersion(String)
  /// The version is on another compatibility line than the one this command
  /// reads.
  UnsupportedVersion(RecordType, RecordVersion)
  /// A field of the record is missing or breaks its rule: the record type,
  /// the field and the problem.
  InvalidField(RecordType, String, String)
}

///|
/// Reads one JSONL line into a line value. Reserved keys other than `v` are
/// ignored, and so are fields that this command does not know.
pub fn Line::parse(text : String) -> Line raise LineError {
  let json = @json.parse(text) catch { e => raise NotJson(e.to_string()) }
  guard json is Object(fields) else { raise NotObject }
  let keys = fields.keys().filter(k => !reserved_keys.contains(k)).collect()
  let key = match keys {
    [] => raise NoRecordKey
    [key] => key
    _ => raise SeveralRecordKeys(keys)
  }
  guard RecordType::of_key(key) is Some(record_type) else {
    raise UnknownRecordType(key)
  }
  guard fields.get("v") is Some(String(v)) else { raise MissingVersion }
  let version = RecordVersion::RecordVersion(v) catch {
    _ => raise InvalidVersion(v)
  }
  guard record_type.version().reads(version) is Compatible else {
    raise UnsupportedVersion(record_type, version)
  }
  guard fields.get(key) is Some(Object(payload)) else {
    raise InvalidField(record_type, key, "is not an object")
  }
  { version, record: decode_record(record_type, payload), }
}

///|
/// Field readers for one record type. Each raises `InvalidField`.
priv struct Fields {
  record_type : RecordType
  fields : Map[String, Json]
}

///|
fn Fields::fail(self : Fields, key : String, problem : String) -> LineError {
  InvalidField(self.record_type, key, problem)
}

///|
fn Fields::text(self : Fields, key : String) -> String raise LineError {
  match self.fields.get(key) {
    Some(String(s)) => s
    Some(_) => raise self.fail(key, "is not a text")
    None => raise self.fail(key, "is missing")
  }
}

///|
fn Fields::text_opt(self : Fields, key : String) -> String? raise LineError {
  match self.fields.get(key) {
    Some(String(s)) => Some(s)
    None | Some(Null) => None
    Some(_) => raise self.fail(key, "is not a text")
  }
}

///|
fn Fields::int_of(
  self : Fields,
  key : String,
  json : Json,
) -> Int32 raise LineError {
  guard json is Number(d, ..) && d == d.to_int().to_double() else {
    raise self.fail(key, "is not an integer")
  }
  d.to_int()
}

///|
fn Fields::int(self : Fields, key : String) -> Int32 raise LineError {
  match self.fields.get(key) {
    Some(json) => self.int_of(key, json)
    None => raise self.fail(key, "is missing")
  }
}

///|
fn Fields::count(self : Fields, key : String) -> Count raise LineError {
  let n = self.int(key)
  Count::Count(n) catch {
    _ => raise self.fail(key, "is less than 0")
  }
}

///|
fn Fields::int_opt(self : Fields, key : String) -> Int32? raise LineError {
  match self.fields.get(key) {
    None | Some(Null) => None
    Some(json) => Some(self.int_of(key, json))
  }
}

///|
fn Fields::bool(self : Fields, key : String) -> Bool raise LineError {
  match self.fields.get(key) {
    Some(True) => true
    Some(False) => false
    Some(_) => raise self.fail(key, "is not true or false")
    None => raise self.fail(key, "is missing")
  }
}

///|
fn Fields::array(self : Fields, key : String) -> Array[Json] raise LineError {
  match self.fields.get(key) {
    Some(Array(items)) => items
    Some(_) => raise self.fail(key, "is not an array")
    None => raise self.fail(key, "is missing")
  }
}

///|
fn Fields::texts(self : Fields, key : String) -> Array[String] raise LineError {
  self
  .array(key)
  .map(item => {
    guard item is String(s) else {
      raise self.fail(key, "has an item that is not a text")
    }
    s
  })
}

///|
fn Fields::severity(
  self : Fields,
  key : String,
) -> @knowledge.Severity raise LineError {
  match self.text(key) {
    "error" => Error
    "warn" => Warning
    "info" => Info
    other => raise self.fail(key, "`\{other}` is not error, warn or info")
  }
}

///|
fn Fields::rule_name_of(
  self : Fields,
  key : String,
  text : String,
) -> @knowledge.RuleName raise LineError {
  @knowledge.RuleName::RuleName(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a rule name")
  }
}

///|
fn Fields::rule_name(
  self : Fields,
  key : String,
) -> @knowledge.RuleName raise LineError {
  self.rule_name_of(key, self.text(key))
}

///|
fn Fields::bundle_path(
  self : Fields,
  key : String,
) -> @okf.BundlePath raise LineError {
  let text = self.text(key)
  @okf.BundlePath::BundlePath(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a bundle path")
  }
}

///|
fn Fields::subject(self : Fields) -> Subject raise LineError {
  match self.text("subject") {
    "document" => {
      let label = self.text("bundle")
      Document(
        @okf.BundleLabel::BundleLabel(label) catch {
          _ => raise self.fail("bundle", "`\{label}` is not a bundle label")
        },
        self.bundle_path("path"),
      )
    }
    "stray" => {
      let path = self.text("path")
      Stray(
        @okf.StorePath::StorePath(path) catch {
          _ => raise self.fail("path", "`\{path}` is not a store path")
        },
      )
    }
    "profile" => Profile(self.text("profile"))
    "pack" => Pack(self.text("pack"))
    "config" => Config
    other => raise self.fail("subject", "`\{other}` is not a subject kind")
  }
}

///|
fn Fields::expected(
  self : Fields,
  key : String,
) -> Array[ExpectedFinding] raise LineError {
  self
  .array(key)
  .map(item => {
    guard item is Object(fields) else {
      raise self.fail(key, "has an item that is not an object")
    }
    let inner = { record_type: self.record_type, fields, }
    {
      rule: inner.rule_name("rule"),
      path: inner.bundle_path("path"),
      line: inner.int_opt("line"),
    }
  })
}

///|
fn Fields::instance(self : Fields) -> @app.InstanceName raise LineError {
  let text = self.text("instance")
  @app.InstanceName(text) catch {
    _ => raise self.fail("instance", "`\{text}` is not an instance name")
  }
}

///|
fn Fields::version(self : Fields) -> @contracts.Version raise LineError {
  let text = self.text("version")
  @contracts.Version(text) catch {
    _ => raise self.fail("version", "`\{text}` is not a version")
  }
}

///|
fn Fields::version_opt(
  self : Fields,
  key : String,
) -> @contracts.Version? raise LineError {
  guard self.text_opt(key) is Some(text) else { return None }
  Some(@contracts.Version::Version(text)) catch {
    _ => raise self.fail(key, "is not a version")
  }
}

///|
fn Fields::address(self : Fields) -> @core.ServerAddress raise LineError {
  let text = self.text("address")
  @core.ServerAddress(text) catch {
    _ => raise self.fail("address", "`\{text}` is not the address of a server")
  }
}

///|
fn Fields::project_id(
  self : Fields,
  key : String,
  text : String,
) -> @app.ProjectId raise LineError {
  @app.ProjectId(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a project URN")
  }
}

///|
fn Fields::workspace_id(
  self : Fields,
  key : String,
  text : String,
) -> @app.WorkspaceId raise LineError {
  @app.WorkspaceId(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a workspace URN")
  }
}

///|
fn Fields::project_title(
  self : Fields,
  key : String,
) -> @app.ProjectTitle raise LineError {
  let text = self.text(key)
  @app.ProjectTitle(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a project title")
  }
}

///|
fn Fields::project_caption_opt(
  self : Fields,
  key : String,
) -> @app.ProjectCaption? raise LineError {
  guard self.text_opt(key) is Some(text) else { return None }
  Some(@app.ProjectCaption(text)) catch {
    _ => raise self.fail(key, "`\{text}` is not a project caption")
  }
}

///|
fn Fields::backend_id(
  self : Fields,
  key : String,
) -> @app.BackendId raise LineError {
  let text = self.text(key)
  @app.BackendId(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a backend identifier")
  }
}

///|
fn Fields::workspace_name(
  self : Fields,
  key : String,
) -> @app.WorkspaceName raise LineError {
  let text = self.text(key)
  @app.WorkspaceName(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a workspace name")
  }
}

///|
fn Fields::position(
  self : Fields,
  key : String,
) -> @app.Position raise LineError {
  guard self.fields.get(key) is Some(json) else {
    raise self.fail(key, "is missing")
  }
  @json.from_json(json) catch {
    _ => raise self.fail(key, "is not a checkout position")
  }
}

///|
fn Fields::folder_state(
  self : Fields,
  key : String,
) -> @app.FolderState raise LineError {
  let text = self.text(key)
  @json.from_json(Json::string(text)) catch {
    _ => raise self.fail(key, "`\{text}` is not Present or Missing")
  }
}

///|
fn Fields::source_role(
  self : Fields,
  key : String,
) -> @app.SourceRole raise LineError {
  let text = self.text(key)
  @json.from_json(Json::string(text)) catch {
    _ => raise self.fail(key, "`\{text}` is not a source role")
  }
}

///|
fn Fields::source_access(
  self : Fields,
  key : String,
) -> @app.SourceAccess raise LineError {
  let text = self.text(key)
  @json.from_json(Json::string(text)) catch {
    _ => raise self.fail(key, "`\{text}` is not a source access")
  }
}

///|
fn Fields::time_of(
  self : Fields,
  key : String,
  text : String,
) -> @app.UnixMillis raise LineError {
  guard @okf.Instant::parse(text) is Some(instant) else {
    raise self.fail(key, "`\{text}` is not an RFC 3339 time")
  }
  @app.UnixMillis(instant.millis()) catch {
    _ => raise self.fail(key, "`\{text}` is before 1970")
  }
}

///|
fn Fields::strategy_id(
  self : Fields,
  key : String,
  text : String,
) -> @app.StrategyId raise LineError {
  @app.StrategyId::StrategyId(text) catch {
    _ => raise self.fail(key, "`\{text}` is not a strategy ID")
  }
}

///|
/// The container of a bundle: `workspace`, or the URN of a mount.
fn Fields::bundle_container(
  self : Fields,
  key : String,
) -> @app.BundleContainer raise LineError {
  match self.text(key) {
    "workspace" => Workspace
    text =>
      Mount(
        @app.SourceId::SourceId(text) catch {
          _ =>
            raise self.fail(key, "`\{text}` is not workspace or a source URN")
        },
      )
  }
}

///|
/// An object field that the contracts decode, such as the size of a run.
fn[T : @json.FromJson] Fields::decoded(
  self : Fields,
  key : String,
  json : Json,
  what : String,
) -> T raise LineError {
  @json.from_json(json) catch {
    _ => raise self.fail(key, "is not \{what}")
  }
}

///|
/// A field that a contract union decodes in the wrapper form, such as the kind
/// of a run.
fn[T : @json.FromJson] Fields::union(
  self : Fields,
  key : String,
  what : String,
) -> T raise LineError {
  guard self.fields.get(key) is Some(json) else {
    raise self.fail(key, "is missing")
  }
  self.decoded(key, json, what)
}

///|
/// The pull request of a run (design REC-2). The head of an open pull request is
/// the branch of the run (design REC-3), so an open pull request needs a branch.
fn Fields::run_pull_request(
  self : Fields,
  branch : @app.LineName?,
) -> RunPullRequest raise LineError {
  let key = "pull_request"
  let forms = "is not \"NotOpen\", {\"Unknown\": reason} or {\"Open\": pull request}"
  guard self.fields.get(key) is Some(json) else {
    raise self.fail(key, "is missing")
  }
  match json {
    String("NotOpen") => NotOpen
    Object(cases) => {
      guard cases.length() == 1 && cases.iter().head() is Some((name, payload)) else {
        raise self.fail(key, forms)
      }
      match (name, payload) {
        ("Unknown", String(reason)) => Unknown(reason)
        ("Unknown", _) =>
          raise self.fail(key, "has a reason that is not a text")
        ("Open", Object(pr)) => {
          guard branch is Some(head_branch) else {
            raise self.fail(key, "is open, but the run has no branch")
          }
          let part = (name : String) => pr.get(name).unwrap_or(Json::null())
          let n = self.int_of(key, part("number"))
          Open({
            number: @app.PullRequestNumber(n) catch {
              _ => raise self.fail(key, "the number \{n} is not 1 or more")
            },
            title: self.decoded(
              key,
              part("title"),
              "a pull request with a title",
            ),
            draft: self.decoded(
              key,
              part("draft"),
              "a pull request with a draft flag",
            ),
            url: self.decoded(key, part("url"), "a pull request with a URL"),
            head_branch,
          })
        }
        ("Open", _) =>
          raise self.fail(key, "has an open pull request that is not an object")
        _ => raise self.fail(key, forms)
      }
    }
    _ => raise self.fail(key, forms)
  }
}

///|
fn Fields::delivery_run(self : Fields) -> DeliveryRunRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let name_text = self.text("name")
  let name = @app.RunName(name_text) catch {
    _ => raise self.fail("name", "`\{name_text}` is not a run name")
  }
  let branch = match self.text_opt("branch") {
    None => None
    Some(text) =>
      Some(
        @app.LineName(text) catch {
          _ => raise self.fail("branch", "`\{text}` is not a branch name")
        },
      )
  }
  let changes : Array[@app.ChangeTasks] = self
    .array("tasks")
    .map(json => self.decoded("tasks", json, "the tasks of a change"))
  let size : @app.RunSize? = self.decoded_opt("size", "the size of a run")
  let last_commit_at = self.time_of(
    "last_commit_at",
    self.text("last_commit_at"),
  )
  let (pull_requests, pull_request) = self.run_pull_request(branch).facts()
  let kind : @app.RunKind = self.union(
    "kind", "\"Spike\", \"Campaign\", \"Change\" or \"Branch\"",
  )
  let health : @app.RunHealth = self.union(
    "health", "\"OffPlan\", \"Stuck\", \"Drifting\", \"OnPlan\" or \"Idle\"",
  )
  let live : @app.LiveRunOverlay? = self.decoded_opt(
    "live", "a live workflow overlay",
  )
  let run = (@app.Run(
    name~,
    kind~,
    branch~,
    changes=ReadOnlyArray::from_array(changes),
    size~,
    last_commit_at~,
    pull_request~,
    health~,
  ) catch {
    InvalidRun(..) => raise self.fail("name", "the facts are not a run")
  }).with_live(live)
  { project, run, pull_requests, }
}

///|
fn Fields::positive_int64(self : Fields, key : String) -> Int64 raise LineError {
  match self.fields.get(key) {
    None => raise self.fail(key, "is missing")
    Some(Number(n, repr~)) =>
      match repr {
        Some(text) => {
          guard text.length() > 0 &&
            text.length() <= 18 &&
            text.iter().all(c => c >= '0' && c <= '9') else {
            raise self.fail(key, "is not a positive integer")
          }
          let mut acc = 0L
          for c in text {
            acc = acc * 10L + (c.to_int() - '0'.to_int()).to_int64()
          }
          if acc <= 0L {
            raise self.fail(key, "must be at least 1")
          }
          acc
        }
        None => {
          let v = n.to_int64()
          if v.to_double() != n || v <= 0L {
            raise self.fail(key, "is not a positive integer")
          }
          v
        }
      }
    Some(_) => raise self.fail(key, "is not an integer")
  }
}

///|
fn Fields::delivery_live_run(
  self : Fields,
) -> DeliveryLiveRunRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let run_id : @app.LiveRunId = match self.fields.get("run_id") {
    Some(json) => self.decoded("run_id", json, "a live run id")
    None => raise self.fail("run_id", "is missing")
  }
  let binding : @app.LiveRunBinding = match self.fields.get("binding") {
    Some(json) => self.decoded("binding", json, "a live run binding")
    None => raise self.fail("binding", "is missing")
  }
  let workflow : @app.WireWorkflowName = match self.fields.get("workflow") {
    Some(json) => self.decoded("workflow", json, "a workflow name")
    None => raise self.fail("workflow", "is missing")
  }
  let workflow_digest : @app.WorkflowDigest = match
    self.fields.get("workflow_digest") {
    Some(json) => self.decoded("workflow_digest", json, "a workflow digest")
    None => raise self.fail("workflow_digest", "is missing")
  }
  let stage : @app.WireStageId = match self.fields.get("stage") {
    Some(json) => self.decoded("stage", json, "a stage id")
    None => raise self.fail("stage", "is missing")
  }
  let step : @app.WireStepId? = self.decoded_opt("step", "a step id")
  let status : @app.LiveRunStatus = match self.fields.get("status") {
    Some(json) => self.decoded("status", json, "a live run status")
    None => raise self.fail("status", "is missing")
  }
  let version = self.positive_int64("version")
  let open_blocked_count = self.count("open_blocked_count").to_int()
  let audit_count = self.count("audit_count").to_int()
  let last_model_audit : @app.WireModelAuditSummary? = self.decoded_opt(
    "last_model_audit", "a model audit summary",
  )
  let created_at = self.time_of("created_at", self.text("created_at"))
  let updated_at = self.time_of("updated_at", self.text("updated_at"))
  let policy : @app.WirePolicyLayer? = self.decoded_opt(
    "policy", "a policy layer",
  )
  let open_blocked_items : ReadOnlyArray[@app.WireBlockedActionItem] = match
    self.fields.get("open_blocked_items") {
    None | Some(Null) => []
    Some(Array(items)) =>
      ReadOnlyArray::from_array(
        items.map(j => {
          self.decoded("open_blocked_items", j, "a blocked action item")
        }),
      )
    Some(_) => raise self.fail("open_blocked_items", "is not an array")
  }
  let resolved_blocked_items : ReadOnlyArray[@app.WireBlockedActionItem] = match
    self.fields.get("resolved_blocked_items") {
    None | Some(Null) => []
    Some(Array(items)) =>
      ReadOnlyArray::from_array(
        items.map(j => {
          self.decoded("resolved_blocked_items", j, "a blocked action item")
        }),
      )
    Some(_) => raise self.fail("resolved_blocked_items", "is not an array")
  }
  let children : ReadOnlyArray[@app.LiveRunChildNode] = match
    self.fields.get("children") {
    None | Some(Null) => []
    Some(Array(items)) =>
      ReadOnlyArray::from_array(
        items.map(j => self.decoded("children", j, "a child run node")),
      )
    Some(_) => raise self.fail("children", "is not an array")
  }
  let workflow_drifted : Bool = match self.fields.get("workflow_drifted") {
    None | Some(Null) => false
    Some(True) => true
    Some(False) => false
    Some(_) => raise self.fail("workflow_drifted", "is not a boolean")
  }
  let summary : @app.LiveRunSummary = {
    project,
    run_id,
    binding,
    workflow,
    workflow_digest,
    stage,
    step,
    status,
    version,
    open_blocked_count,
    audit_count,
    last_model_audit,
    created_at,
    updated_at,
  }
  {
    project,
    summary,
    policy,
    open_blocked_items,
    resolved_blocked_items,
    children,
    workflow_drifted,
  }
}

///|
fn Fields::delivery_run_audit(
  self : Fields,
) -> DeliveryRunAuditRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let run_id : @app.LiveRunId = match self.fields.get("run_id") {
    Some(json) => self.decoded("run_id", json, "a live run id")
    None => raise self.fail("run_id", "is missing")
  }
  let sequence = self.positive_int64("sequence")
  let recorded_at = self.time_of("recorded_at", self.text("recorded_at"))
  let detail : @app.LiveRunAuditDetail = match self.fields.get("detail") {
    Some(json) => self.decoded("detail", json, "a live run audit detail")
    None => raise self.fail("detail", "is missing")
  }
  { project, run_id, entry: { sequence, recorded_at, detail, }, }
}

///|
/// The text of the form of a declared type, for an error.
let declared_type_form = "an object with an iri and a label"

///|
/// The text of each wrapper form of a versioning strategy, for an error.
let versioning_strategy_forms = "\"SemVer\", \"CalVer\", \"DateBased\" or {\"Custom\": text}"

///|
/// The text of each wrapper form of a lifecycle, for an error.
let lifecycle_forms = "\"Experimental\", \"Active\", \"Deprecated\" or {\"Custom\": text}"

///|
/// An optional field that the contracts decode, such as the size of a run or
/// the lifecycle of a product. An absent field and `null` give `None` (design
/// REC-7).
fn[T : @json.FromJson] Fields::decoded_opt(
  self : Fields,
  key : String,
  what : String,
) -> T? raise LineError {
  match self.fields.get(key) {
    None | Some(Null) => None
    Some(json) => Some(self.decoded(key, json, what))
  }
}

///|
/// A connection of a product. The target kind is read first, so that an error
/// names the target kind only when the target kind is wrong.
fn Fields::product_connection(
  self : Fields,
  json : Json,
) -> @app.ResourceConnection raise LineError {
  let key = "connections"
  guard json is Object(item) else {
    raise self.fail(key, "has an item that is not an object")
  }
  guard item.get("target_kind") is Some(kind) else {
    raise self.fail(key, "has an item with no target_kind")
  }
  let _ : @app.ConnectionTargetKind = @json.from_json(kind) catch {
    _ =>
      raise self.fail(
        key, "has a target_kind that is not \"Product\", \"Component\" or \"Unresolved\"",
      )
  }
  self.decoded(
    key, json, "a connection with the texts target_title, target_bundle, target_path and relation",
  )
}

///|
/// A component of a product. Each error names the field `components` of the
/// record (design REC-7).
fn Fields::product_component_summary(
  self : Fields,
  json : Json,
) -> ProductComponentSummary raise LineError {
  guard json is Object(map) else {
    raise self.fail("components", "has an item that is not an object")
  }
  let sub : Fields = { record_type: self.record_type, fields: map, }
  let attributes : Array[@app.ResourceAttribute] = match
    sub.fields.get("attributes") {
    None | Some(Null) => []
    Some(_) =>
      sub
      .array("attributes")
      .map(item => sub.decoded("attributes", item, "a resource attribute"))
  }
  let source_paths : Array[String] = match sub.fields.get("source_paths") {
    None | Some(Null) => []
    Some(_) => sub.texts("source_paths")
  }
  let policy_summary : @app.PolicyApplicabilitySummary? = sub.decoded_opt(
    "policy_summary", "a policy applicability summary",
  )
  {
    title: sub.text("title"),
    description: sub.text("description"),
    bundle_label: sub.text("bundle_label"),
    document_path: sub.text("document_path"),
    kind: sub.text_opt("kind"),
    version: sub.text_opt("version"),
    versioning_strategy: sub.decoded_opt(
      "versioning_strategy", versioning_strategy_forms,
    ),
    lifecycle: sub.decoded_opt("lifecycle", lifecycle_forms),
    owner: sub.text_opt("owner"),
    attributes: ReadOnlyArray::from_array(attributes),
    source_paths: ReadOnlyArray::from_array(source_paths),
    policy_summary,
    problem_count: sub.count("problem_count"),
    declared_type: sub.decoded_opt("declared_type", declared_type_form),
  } catch {
    InvalidField(_, key, problem) =>
      raise self.fail("components", "has an item whose \{key} \{problem}")
    other => raise other
  }
}

///|
fn Fields::product_record(self : Fields) -> ProductRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let workspace_text = self.text("workspace")
  let workspace = @app.WorkspaceId(workspace_text) catch {
    _ =>
      raise self.fail("workspace", "`\{workspace_text}` is not a workspace id")
  }
  let kind : ProductRecordKind = self.union(
    "kind", "\"Product\", \"Suite\" or \"Component\"",
  )
  let suite : @app.ProductRef? = self.decoded_opt(
    "suite", "a product reference",
  )
  let member_products : Array[@app.ProductRef] = self
    .array("member_products")
    .map(json => self.decoded("member_products", json, "a product reference"))
  let attributes : Array[@app.ResourceAttribute] = self
    .array("attributes")
    .map(json => self.decoded("attributes", json, "a resource attribute"))
  let charter : @app.CharterStatus = self.union(
    "charter", "\"Missing\" or {\"Present\": charter}",
  )
  let requirements : Array[@app.ProductRequirementDoc] = self
    .array("requirements")
    .map(json => self.decoded("requirements", json, "a requirement document"))
  let connections : Array[@app.ResourceConnection] = self
    .array("connections")
    .map(json => self.product_connection(json))
  let components : Array[ProductComponentSummary] = self
    .array("components")
    .map(json => self.product_component_summary(json))
  let title = self.text("title")
  let description = self.text("description")
  let bundle_label = self.text("bundle_label")
  let document_path = self.text("document_path")
  let version = self.text_opt("version")
  let versioning_strategy : @app.VersioningStrategy? = self.decoded_opt(
    "versioning_strategy", versioning_strategy_forms,
  )
  let lifecycle : @app.ProductLifecycle? = self.decoded_opt(
    "lifecycle", lifecycle_forms,
  )
  let owner = self.text_opt("owner")
  let shared_components : Array[@app.ProductRef] = match
    self.fields.get("shared_components") {
    None | Some(Null) => []
    Some(_) =>
      self
      .array("shared_components")
      .map(json => {
        self.decoded("shared_components", json, "a product reference")
      })
  }
  let source_paths : Array[String] = match self.fields.get("source_paths") {
    None | Some(Null) => []
    Some(_) => self.texts("source_paths")
  }
  let policy_summary : @app.PolicyApplicabilitySummary? = self.decoded_opt(
    "policy_summary", "a policy applicability summary",
  )
  let problem_count = self.count("problem_count")
  let archived = match self.fields.get("archived") {
    Some(True) => true
    Some(False) | None | Some(Null) => false
    Some(_) => raise self.fail("archived", "expected a boolean")
  }
  let archived_at = self.text_opt("archived_at")
  let archived_note = self.text_opt("archived_note")
  let declared_type : @app.DeclaredType? = self.decoded_opt(
    "declared_type", declared_type_form,
  )
  ProductRecord(
    project~,
    workspace~,
    kind~,
    title~,
    description~,
    bundle_label~,
    document_path~,
    version~,
    versioning_strategy~,
    lifecycle~,
    owner~,
    suite~,
    member_products=ReadOnlyArray::from_array(member_products),
    attributes=ReadOnlyArray::from_array(attributes),
    charter~,
    requirements=ReadOnlyArray::from_array(requirements),
    connections=ReadOnlyArray::from_array(connections),
    components=ReadOnlyArray::from_array(components),
    problem_count~,
    shared_components=ReadOnlyArray::from_array(shared_components),
    source_paths=ReadOnlyArray::from_array(source_paths),
    policy_summary~,
    archived~,
    archived_at~,
    archived_note~,
    declared_type~,
  ) catch {
    ComponentWithSuite(_) as err => raise self.fail("suite", err.message())
    ComponentWithMemberProducts(_) as err =>
      raise self.fail("member_products", err.message())
    ComponentWithNestedComponents(_) as err =>
      raise self.fail("components", err.message())
  }
}

///|
fn Fields::product_capability_record(
  self : Fields,
) -> ProductCapabilityRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let workspace_text = self.text("workspace")
  let workspace = @app.WorkspaceId(workspace_text) catch {
    _ =>
      raise self.fail("workspace", "`\{workspace_text}` is not a workspace id")
  }
  let components : Array[@app.ProductRef] = self
    .array("components")
    .map(json => self.decoded("components", json, "a product reference"))
  let source_paths = self.texts("source_paths")
  let linked_documents : Array[@app.ProductRef] = self
    .array("linked_documents")
    .map(json => self.decoded("linked_documents", json, "a product reference"))
  let attributes : Array[@app.ResourceAttribute] = self
    .array("attributes")
    .map(json => self.decoded("attributes", json, "a resource attribute"))
  let archived = match self.fields.get("archived") {
    Some(True) => true
    Some(False) | None | Some(Null) => false
    Some(_) => raise self.fail("archived", "expected a boolean")
  }
  {
    project,
    workspace,
    title: self.text("title"),
    description: self.text("description"),
    bundle_label: self.text("bundle_label"),
    document_path: self.text("document_path"),
    availability: self.decoded_opt("availability", "a capability availability"),
    components: ReadOnlyArray::from_array(components),
    source_paths: ReadOnlyArray::from_array(source_paths),
    linked_documents: ReadOnlyArray::from_array(linked_documents),
    attributes: ReadOnlyArray::from_array(attributes),
    policy_summary: self.decoded_opt(
      "policy_summary", "a policy applicability summary",
    ),
    problem_count: self.count("problem_count"),
    archived,
    archived_at: self.text_opt("archived_at"),
    archived_note: self.text_opt("archived_note"),
    declared_type: self.decoded_opt("declared_type", declared_type_form),
  }
}

///|
/// An item of `planning list`. `form` names the item in a problem.
fn[T : @json.FromJson] Fields::planning_record(
  self : Fields,
  form : String,
) -> PlanningRecord[T] raise LineError {
  {
    workspace: {
      project: self.project_id("project", self.text("project")),
      workspace: self.workspace_id("workspace", self.text("workspace")),
    },
    scope: match self.fields.get("scope") {
      Some(value) => self.decoded("scope", value, "a scope of the ledger")
      None => raise self.fail("scope", "is missing")
    },
    item: self.decoded(self.record_type.key(), Json::object(self.fields), form),
  }
}

///|
fn Fields::product_policy_baseline_record(
  self : Fields,
) -> ProductPolicyBaselineRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let workspace_text = self.text("workspace")
  let workspace = @app.WorkspaceId(workspace_text) catch {
    _ =>
      raise self.fail("workspace", "`\{workspace_text}` is not a workspace id")
  }
  let policy_summary : @app.PolicyApplicabilitySummary = match
    self.fields.get("policy_summary") {
    Some(val) =>
      self.decoded("policy_summary", val, "a policy applicability summary")
    None => raise self.fail("policy_summary", "is missing")
  }
  { project, workspace, policy_summary, }
}

///|
fn Fields::product_mutation_record(
  self : Fields,
) -> ProductMutationRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let workspace_text = self.text("workspace")
  let workspace = @app.WorkspaceId(workspace_text) catch {
    _ =>
      raise self.fail("workspace", "`\{workspace_text}` is not a workspace id")
  }
  let action : ProductMutationAction = match self.text("action") {
    "create" => Create
    "update" => Update
    "archive" => Archive
    "restore" => Restore
    "bin" => Bin
    "purge" => Purge
    other =>
      raise self.fail(
        "action",
        "`\{other}` is not create, update, archive, restore, bin or purge",
      )
  }
  {
    project,
    workspace,
    action,
    bundle_label: self.text_opt("bundle_label"),
    document_path: self.text_opt("document_path"),
    trash_id: self.text_opt("trash_id"),
    written_files: ReadOnlyArray::from_array(self.texts("written_files")),
  }
}

///|
fn Fields::product_trash_record(
  self : Fields,
) -> ProductTrashRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let workspace_text = self.text("workspace")
  let workspace = @app.WorkspaceId(workspace_text) catch {
    _ =>
      raise self.fail("workspace", "`\{workspace_text}` is not a workspace id")
  }
  let kind : @app.ProductResourceKind = match self.text("kind") {
    "product" => Product
    "suite" => Suite
    "component" => Component
    other =>
      raise self.fail("kind", "`\{other}` is not product, suite or component")
  }
  let files : Array[@app.TrashedFileRecord] = self
    .array("files")
    .map(json => self.decoded("files", json, "a trashed file record"))
  {
    project,
    workspace,
    entry: {
      id: self.text("id"),
      kind,
      title: self.text("title"),
      bundle_label: self.text("bundle_label"),
      document_path: self.text("document_path"),
      was_archived: self.bool("was_archived"),
      trashed_at: self.text("trashed_at"),
      files: ReadOnlyArray::from_array(files),
    },
  }
}

///|
fn Fields::delivery_parked_run(
  self : Fields,
) -> DeliveryParkedRunRecord raise LineError {
  let project = self.project_id("project", self.text("project"))
  let name = self.text("name")
  let subject : @app.ParkedSubject = match self.text_opt("branch") {
    Some(text) => {
      let branch = @app.LineName(text) catch {
        _ => raise self.fail("branch", "`\{text}` is not a branch name")
      }
      guard name == text else {
        raise self.fail("name", "the name of a parked branch is its branch")
      }
      Branch(branch)
    }
    None =>
      BaseChange(
        @app.ChangeName(name) catch {
          _ => raise self.fail("name", "`\{name}` is not a change name")
        },
      )
  }
  let last_commit_at = self.time_of(
    "last_commit_at",
    self.text("last_commit_at"),
  )
  let reason : @app.ParkedReason = self.union(
    "reason", "\"Idle\" or {\"Merged\": number}, with a number of 1 or more",
  )
  let parked = @app.ParkedRun(subject~, last_commit_at~, reason~) catch {
    MergedWithoutBranch(_) =>
      raise self.fail("reason", "a change with no branch cannot be merged")
  }
  { project, parked, }
}

///|
/// The change of a `dictionary.write` record: an object with the name of the
/// case as its one key.
fn Fields::dictionary_change(
  self : Fields,
) -> @core.DictionaryChange raise LineError {
  guard self.fields.get("change") is Some(json) else {
    raise self.fail("change", "is missing")
  }
  guard json is Object(wrapper) && wrapper.length() == 1 else {
    raise self.fail("change", "is not an object with one key")
  }
  guard wrapper.iter().head() is Some((name, Object(payload))) else {
    raise self.fail("change", "has a case that is not an object")
  }
  let f : Fields = { record_type: self.record_type, fields: payload, }
  match name {
    "Add" => Add(iri=f.text("iri"), label=f.text("label"))
    "Alias" =>
      Alias(
        iri=f.text("iri"),
        label=f.text("label"),
        alt_label=f.text("alt_label"),
      )
    "Deprecate" =>
      Deprecate(
        iri=f.text("iri"),
        label=f.text("label"),
        replaced_by=f.text_opt("replaced_by"),
      )
    "Format" => Format(canonical=f.bool("canonical"))
    other =>
      raise self.fail(
        "change",
        "`\{other}` is not Add, Alias, Deprecate or Format",
      )
  }
}

///|
fn decode_record(
  record_type : RecordType,
  fields : Map[String, Json],
) -> Record raise LineError {
  let f : Fields = { record_type, fields, }
  match record_type {
    FindingType =>
      Finding({
        severity: f.severity("severity"),
        rule: f.rule_name("rule"),
        subject: f.subject(),
        line: f.int_opt("line"),
        message: f.text("message"),
        hint: f.text_opt("hint"),
      })
    SummaryType =>
      Summary({
        errors: f.count("errors"),
        warnings: f.count("warnings"),
        info: f.count("info"),
        fails: f.bool("fails"),
        checked: f.count("checked"),
      })
    RuleType =>
      Rule({
        name: f.rule_name("name"),
        severity: f.severity("severity"),
        default_severity: f.severity("default_severity"),
        source: f.text("source"),
        layer: f.text("layer"),
        overridable: f.bool("overridable"),
        replaces: f.text_opt("replaces").map(t => f.rule_name_of("replaces", t)),
        description: f.text_opt("description"),
      })
    ProfileType =>
      Profile({
        name: f.text("name"),
        description: f.text("description"),
        keys: ReadOnlyArray::from_array(f.texts("keys")),
        rules: ReadOnlyArray::from_array(
          f.texts("rules").map(t => f.rule_name_of("rules", t)),
        ),
      })
    TestType =>
      Test({
        pack: f.text("pack"),
        fixture: f.text("fixture"),
        missing: ReadOnlyArray::from_array(f.expected("missing")),
        unexpected: ReadOnlyArray::from_array(f.expected("unexpected")),
        error: f.text_opt("error"),
      })
    SettingType =>
      Setting({
        key: f.text("key"),
        value: match fields.get("value") {
          Some(v) => v
          None => raise f.fail("value", "is missing")
        },
        origin: f.text("origin"),
      })
    WebReadyType =>
      WebReady({
        instance: f.instance(),
        version: f.version(),
        address: f.address(),
        link: f.text("link"),
        project: f.text_opt("project").map(id => f.project_id("project", id)),
      })
    TokenIssuedType =>
      TokenIssued({
        instance: f.instance(),
        version: f.version(),
        address: f.address(),
        code: {
          let raw = f.text("code")
          @core.AccessCode(raw) catch {
            _ => raise f.fail("code", "is not an 8-digit access code")
          }
        },
        expires_in_seconds: f.count("expires_in_seconds"),
        copied: f.bool("copied"),
      })
    DesktopStartedType =>
      DesktopStarted({
        instance: f.instance(),
        version: f.version(),
        address: f.address(),
        project: f.text_opt("project").map(id => f.project_id("project", id)),
      })
    DesktopInstalledType =>
      DesktopInstalled({
        instance: f.instance(),
        version: f.version_opt("version"),
        program: f.text("program"),
        changed: f.bool("changed"),
        replaced: f.version_opt("replaced"),
      })
    ServerStatusType =>
      ServerStatus({
        instance: f.instance(),
        version: f.version(),
        address: f.address(),
        views: f.count("views"),
      })
    ServerStoppedType =>
      ServerStopped({
        instance: f.instance(),
        was_running: f.bool("was_running"),
      })
    ProjectType =>
      Project({
        id: f.project_id("id", f.text("id")),
        title: f.project_title("title"),
        caption: f.project_caption_opt("caption"),
        name: f.text("name"),
        backend: f.backend_id("backend"),
        path: f.text("path"),
        folder: f.folder_state("folder"),
        added: f.time_of("added", f.text("added")),
        opened: f.text_opt("opened").map(t => f.time_of("opened", t)),
      })
    ProjectRemovedType =>
      ProjectRemoved({
        id: f.project_id("id", f.text("id")),
        name: f.text("name"),
        path: f.text("path"),
      })
    WorkspaceType =>
      Workspace({
        id: f.workspace_id("id", f.text("id")),
        project: f.project_id("project", f.text("project")),
        name: f.workspace_name("name"),
        backend: f.backend_id("backend"),
        folder: f.folder_state("folder"),
        position: f.position("position"),
        path: f.text("path"),
        opened: f.text_opt("opened").map(t => f.time_of("opened", t)),
        is_default: f.bool("default"),
      })
    WorkspaceSourceType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let id_text = f.text("id")
      let id = @app.SourceId::SourceId(id_text) catch {
        _ => raise f.fail("id", "`\{id_text}` is not a source URN")
      }
      let name_text = f.text("name")
      let name = @app.SourceName::SourceName(name_text) catch {
        _ => raise f.fail("name", "`\{name_text}` is not a source name")
      }
      let origin_kind = f.text("origin_kind")
      let status_text = f.text("status")
      let source : @app.WorkspaceSource = match origin_kind {
        "in_tree" => {
          let adapter_text = f.text("adapter")
          let adapter = @app.AdapterId::AdapterId(adapter_text) catch {
            _ =>
              raise f.fail("adapter", "`\{adapter_text}` is not an adapter ID")
          }
          let role = f.source_role("role")
          let access = f.source_access("access")
          let location : @app.InTreeLocation = match fields.get("location") {
            Some(json) =>
              @json.from_json(json) catch {
                _ => raise f.fail("location", "is not an in-tree location")
              }
            None => raise f.fail("location", "is missing")
          }
          let status : @app.InTreeStatus = match status_text {
            "available" => Available
            "escapes_workspace" => EscapesWorkspace
            "unavailable" => Unavailable(f.text("reason"))
            other =>
              raise f.fail("status", "`\{other}` is not an in-tree status")
          }
          InTree({
            id,
            name,
            adapter,
            role,
            location,
            path: f.text("path"),
            access,
            status,
          })
        }
        "mounted" => {
          let trust : @app.TrustTier = @json.from_json(
            Json::string(f.text("trust")),
          ) catch {
            _ => raise f.fail("trust", "is not a trust tier")
          }
          let origin_text = f.text("origin")
          let origin = @app.ConfigOrigin::ConfigOrigin(origin_text) catch {
            _ =>
              raise f.fail("origin", "`\{origin_text}` is not a config origin")
          }
          if status_text == "refused" {
            let kind : @app.MountKind? = match f.text_opt("mount_kind") {
              None => None
              Some(k) =>
                Some(
                  @app.MountKind::MountKind(k) catch {
                    _ =>
                      raise f.fail("mount_kind", "`\{k}` is not a mount kind")
                  },
                )
            }
            let role : @app.SourceRole? = match f.text_opt("role") {
              None => None
              Some(r) =>
                Some(
                  @json.from_json(Json::string(r)) catch {
                    _ => raise f.fail("role", "`\{r}` is not a source role")
                  },
                )
            }
            let reason : @app.MountRefusalReason = match fields.get("refusal") {
              Some(json) =>
                @json.from_json(json) catch {
                  _ => raise f.fail("refusal", "is not a mount refusal reason")
                }
              None => raise f.fail("refusal", "is missing")
            }
            Mounted(
              Refused({
                id,
                name,
                kind,
                role,
                target: f.text_opt("target"),
                trust,
                origin,
                reason,
              }),
            )
          } else {
            let kind_text = f.text("mount_kind")
            let kind = @app.MountKind::MountKind(kind_text) catch {
              _ =>
                raise f.fail("mount_kind", "`\{kind_text}` is not a mount kind")
            }
            let role = f.source_role("role")
            let access = f.source_access("access")
            let status : @app.ResolvedMountStatus = match status_text {
              "available" => Available
              "missing" => Missing
              "unavailable" => Unavailable(f.text("reason"))
              other =>
                raise f.fail(
                  "status",
                  "`\{other}` is not a resolved mount status",
                )
            }
            Mounted(
              Resolved({
                id,
                name,
                kind,
                role,
                target: f.text("target"),
                resolved_path: f.text("path"),
                access,
                trust,
                origin,
                status,
              }),
            )
          }
        }
        "bundle" => {
          let kind : @app.BundleKind = match f.text("bundle_kind") {
            "okf" => Okf(version=f.text("okf_version"))
            "folder" => Folder
            other =>
              raise f.fail("bundle_kind", "`\{other}` is not okf or folder")
          }
          let access = f.source_access("access")
          let location : @app.BundleLocation = match fields.get("location") {
            Some(json) =>
              @json.from_json(json) catch {
                _ => raise f.fail("location", "is not a bundle location")
              }
            None => raise f.fail("location", "is missing")
          }
          let status : @app.BundleStatus = match status_text {
            "available" => Available
            "escapes_container" => EscapesContainer
            "unavailable" => Unavailable(f.text("reason"))
            other => raise f.fail("status", "`\{other}` is not a bundle status")
          }
          Bundle({
            id,
            name,
            kind,
            container: f.bundle_container("container"),
            location,
            path: f.text("path"),
            access,
            status,
            found_by: ReadOnlyArray::from_array(
              f.texts("found_by").map(text => f.strategy_id("found_by", text)),
            ),
          })
        }
        other =>
          raise f.fail(
            "origin_kind",
            "`\{other}` is not in_tree, mounted or bundle",
          )
      }
      WorkspaceSource({ workspace, source, })
    }
    WorkspaceSourceProblemType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let problem : @app.SourceProblem = match fields.get("problem") {
        Some(json) =>
          @json.from_json(json) catch {
            _ => raise f.fail("problem", "is not a source problem")
          }
        None => raise f.fail("problem", "is missing")
      }
      WorkspaceSourceProblem({ workspace, problem, })
    }
    DoctorCheckType => {
      let status : DoctorCheckStatus = match f.text("status") {
        "pass" => Pass
        "warn" => Warn
        "fail" => Fail
        other => raise f.fail("status", "`\{other}` is not pass, warn or fail")
      }
      DoctorCheck({
        id: f.text("id"),
        category: f.text("category"),
        status,
        summary: f.text("summary"),
        remediation: f.text_opt("remediation"),
      })
    }
    DoctorSummaryType =>
      DoctorSummary({
        passed: f.count("passed"),
        warned: f.count("warned"),
        failed: f.count("failed"),
        ok: f.bool("ok"),
      })
    DeliveryRunType => DeliveryRun(f.delivery_run())
    DeliveryParkedRunType => DeliveryParkedRun(f.delivery_parked_run())
    DeliveryLiveRunType => DeliveryLiveRun(f.delivery_live_run())
    TriggerEditType =>
      match f.fields.get("edit") {
        Some(json) => TriggerEdit(f.decoded("edit", json, "a trigger edit"))
        None => raise f.fail("edit", "is missing")
      }
    ImprovementType =>
      match f.fields.get("report") {
        Some(json) =>
          Improvement(f.decoded("report", json, "an improvement report"))
        None => raise f.fail("report", "is missing")
      }
    TriggerEntryType =>
      match f.fields.get("entry") {
        Some(json) => TriggerEntry(f.decoded("entry", json, "a trigger entry"))
        None => raise f.fail("entry", "is missing")
      }
    TriggerReceiptType =>
      match f.fields.get("receipt") {
        Some(json) =>
          TriggerReceipt(f.decoded("receipt", json, "a trigger receipt"))
        None => raise f.fail("receipt", "is missing")
      }
    DeliveryRunAuditType => DeliveryRunAudit(f.delivery_run_audit())
    ProductType => Product(f.product_record())
    ProductCapabilityType => ProductCapability(f.product_capability_record())
    ProductPolicyBaselineType =>
      ProductPolicyBaseline(f.product_policy_baseline_record())
    ProductMutationType => ProductMutation(f.product_mutation_record())
    ProductTrashType => ProductTrash(f.product_trash_record())
    PlanningRoadmapType =>
      PlanningRoadmap(f.planning_record("a planning roadmap"))
    PlanningMilestoneType =>
      PlanningMilestone(f.planning_record("a planning milestone"))
    PlanningWorkstreamType =>
      PlanningWorkstream(f.planning_record("a planning workstream"))
    WorkflowPackType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let name = @app.WireWorkflowName::WireWorkflowName(f.text("name")) catch {
        _ => raise f.fail("name", "is not a valid workflow name")
      }
      let title = f.text("title")
      let description = f.text_opt("description")
      let kind : @app.WirePackKind = match f.text("kind") {
        "definition" => Definition
        "change-pack" => ChangePack
        other =>
          raise f.fail("kind", "`\{other}` is not definition or change-pack")
      }
      let extends : @app.WireWorkflowName? = match f.text_opt("extends") {
        Some(raw) =>
          Some(
            @app.WireWorkflowName::WireWorkflowName(raw) catch {
              _ => raise f.fail("extends", "is not a valid workflow name")
            },
          )
        None => None
      }
      let layer : @app.WireWorkflowLayer = match f.text("layer") {
        "preset" => Preset
        "policy-root" => PolicyRoot
        "workspace" => Workspace
        other =>
          raise f.fail(
            "layer",
            "`\{other}` is not preset, policy-root or workspace",
          )
      }
      let source : @app.WireWorkflowSource = match fields.get("source") {
        Some(json) =>
          @json.from_json(json) catch {
            _ => raise f.fail("source", "is not a workflow source")
          }
        None => raise f.fail("source", "is missing")
      }
      let active = f.bool("active")
      let shape : WorkflowPackShape = if fields.contains("stages") {
        let score_floor : @app.WireScoreFloor? = match
          fields.get("score_floor") {
          Some(json) =>
            Some(
              @json.from_json(json) catch {
                _ => raise f.fail("score_floor", "is not a valid score floor")
              },
            )
          None => None
        }
        let initial : @app.WireStageId? = match fields.get("initial") {
          Some(json) =>
            Some(
              @json.from_json(json) catch {
                _ => raise f.fail("initial", "is not a valid stage id")
              },
            )
          None => None
        }
        let stages : Array[@app.WirePackStage] = match fields.get("stages") {
          Some(json) =>
            @json.from_json(json) catch {
              _ => raise f.fail("stages", "is not a list of pack stages")
            }
          None => []
        }
        let transitions : Array[@app.WireStageTransition] = match
          fields.get("transitions") {
          Some(json) =>
            @json.from_json(json) catch {
              _ => raise f.fail("transitions", "is not a list of transitions")
            }
          None => []
        }
        Detail(
          score_floor~,
          initial~,
          stages=ReadOnlyArray::from_array(stages),
          transitions=ReadOnlyArray::from_array(transitions),
        )
      } else {
        Summary(
          stage_count=f.count("stage_count"),
          nested_count=f.count("nested_count"),
        )
      }
      WorkflowPack({
        workspace,
        name,
        title,
        description,
        kind,
        extends,
        layer,
        source,
        active,
        shape,
      })
    }
    WorkflowEffectiveType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let workflow : @app.WireEffectiveWorkflow = @json.from_json(
        Json::object(fields),
      ) catch {
        err => raise f.fail("workflow", err.to_string())
      }
      let applied : Array[@app.WireAppliedPack] = match fields.get("applied") {
        Some(json) =>
          @json.from_json(json) catch {
            _ => raise f.fail("applied", "is not a list of applied packs")
          }
        None => raise f.fail("applied", "is missing")
      }
      WorkflowEffective({
        workspace,
        workflow,
        applied: ReadOnlyArray::from_array(applied),
      })
    }
    WorkflowFindingType => {
      let source : @app.WireWorkflowSource? = match fields.get("source") {
        Some(json) =>
          Some(
            @json.from_json(json) catch {
              _ => raise f.fail("source", "is not a workflow source")
            },
          )
        None => None
      }
      WorkflowFinding({
        pack: f.text_opt("pack"),
        stage: f.text_opt("stage"),
        code: f.text("code"),
        message: f.text("message"),
        source,
      })
    }
    WorkflowValidationType =>
      WorkflowValidation({
        workspace: f.workspace_id("workspace", f.text("workspace")),
        packs_checked: f.count("packs_checked"),
        findings: f.count("findings"),
        valid: f.bool("valid"),
      })
    IntentSyncStatusType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let item : @app.WireSyncStatusItem = @json.from_json(Json::object(fields)) catch {
        err => raise f.fail("item", err.to_string())
      }
      IntentSyncStatus({ workspace, item, })
    }
    IntentSyncPlanType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let operation = f.text("operation")
      let link : @app.WireSyncLink = match fields.get("link") {
        Some(j) =>
          @json.from_json(j) catch {
            err => raise f.fail("link", err.to_string())
          }
        None => raise f.fail("link", "is missing")
      }
      let drift : @app.WireDriftState? = match fields.get("drift") {
        Some(j) =>
          Some(
            @json.from_json(j) catch {
              err => raise f.fail("drift", err.to_string())
            },
          )
        None => None
      }
      let writes : Array[@app.WirePlannedFileWrite] = match
        fields.get("writes") {
        Some(j) =>
          @json.from_json(j) catch {
            err => raise f.fail("writes", err.to_string())
          }
        None => raise f.fail("writes", "is missing")
      }
      let expected_tokens : Array[@app.WireExpectedFileToken] = match
        fields.get("expected_tokens") {
        Some(j) =>
          @json.from_json(j) catch {
            err => raise f.fail("expected_tokens", err.to_string())
          }
        None => raise f.fail("expected_tokens", "is missing")
      }
      IntentSyncPlan({
        workspace,
        operation,
        link,
        drift,
        draft_digest: f.text_opt("draft_digest"),
        product_exact_digest: f.text_opt("product_exact_digest"),
        framework_exact_digest: f.text_opt("framework_exact_digest"),
        writes: ReadOnlyArray::from_array(writes),
        expected_tokens: ReadOnlyArray::from_array(expected_tokens),
        approval_required: f.bool("approval_required"),
        dry_run: f.bool("dry_run"),
      })
    }
    IntentSyncConflictType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let product_path = f.text("product_path")
      let conflict : @app.WireSyncConflict = @json.from_json(
        Json::object(fields),
      ) catch {
        err => raise f.fail("conflict", err.to_string())
      }
      IntentSyncConflict({ workspace, product_path, conflict, })
    }
    IntentSyncResultType => {
      let workspace = f.workspace_id("workspace", f.text("workspace"))
      let operation = f.text("operation")
      let link : @app.WireSyncLink = match fields.get("link") {
        Some(j) =>
          @json.from_json(j) catch {
            err => raise f.fail("link", err.to_string())
          }
        None => raise f.fail("link", "is missing")
      }
      IntentSyncResult({
        workspace,
        operation,
        link,
        written_files: ReadOnlyArray::from_array(f.texts("written_files")),
        draft_digest: f.text_opt("draft_digest"),
      })
    }
    DictionaryTermType =>
      DictionaryTerm({
        iri: f.text("iri"),
        label: f.text("label"),
        kind: match f.text("kind") {
          "Concept" => Concept
          "Class" => Class
          "Property" => Property
          other =>
            raise f.fail("kind", "`\{other}` is not Concept, Class or Property")
        },
        deprecated: f.bool("deprecated"),
        alt_labels: ReadOnlyArray::from_array(f.texts("alt_labels")),
        origin: match f.text("origin") {
          "Local" => Local
          "Mount" => Mount
          "Bundle" => Bundle
          "Intrinsic" => Intrinsic
          other =>
            raise f.fail(
              "origin",
              "`\{other}` is not Local, Mount, Bundle or Intrinsic",
            )
        },
        graph: f.text("graph"),
        definition: f.text_opt("definition"),
        replaced_by: if fields.contains("replaced_by") {
          ReadOnlyArray::from_array(f.texts("replaced_by"))
        } else {
          []
        },
        file: f.text_opt("file"),
      })
    DictionaryWriteType =>
      DictionaryWrite({
        file: f.text("file"),
        changed: f.bool("changed"),
        change: f.dictionary_change(),
      })
    DictionaryFindingType => {
      let number = f.int("line")
      let preferred : @core.PreferredTerm? = match
        (f.text_opt("preferred"), f.text_opt("preferred_iri")) {
        (Some(label), Some(iri)) => Some({ label, iri, })
        (None, None) => None
        (Some(_), None) => raise f.fail("preferred_iri", "is missing")
        (None, Some(_)) => raise f.fail("preferred", "is missing")
      }
      DictionaryFinding({
        file: f.text("file"),
        line: @core.LineNumber::LineNumber(number) catch {
          _ => raise f.fail("line", "is less than 1")
        },
        label: f.text("label"),
        kind: match f.text("kind") {
          "Deprecated" => Deprecated
          "NonPreferred" => NonPreferred
          other =>
            raise f.fail("kind", "`\{other}` is not Deprecated or NonPreferred")
        },
        iri: f.text("iri"),
        excerpt: f.text("excerpt"),
        preferred,
      })
    }
    DictionaryAuditType =>
      DictionaryAudit({
        files: f.count("files"),
        findings: f.count("findings"),
      })
    DictionaryProblemType => DictionaryProblem({ message: f.text("message"), })
    ToolSummaryType => {
      let decoded : @app.ToolSummary = @json.from_json(Json::object(fields)) catch {
        err => raise f.fail("tool.summary", err.to_string())
      }
      ToolSummary(decoded)
    }
    ToolDescriptionType => {
      let decoded : @app.ToolDescription = @json.from_json(Json::object(fields)) catch {
        err => raise f.fail("tool.description", err.to_string())
      }
      ToolDescription(decoded)
    }
    DryReportType =>
      match fields.get("assessment") {
        Some(Object(data) as report) => {
          let assessment = Fields::{ record_type: DryReportType, fields: data, }
          guard report
            is {
              "format": 1,
              "mode": "report",
              "scope": String(_),
              "rubric": Object(_),
              "files": Array(_),
              "symbols": Array(_),
              "findings": Array(_),
              "missing": Array(_),
              "excluded": Array(_),
              "coverage": String(coverage),
              "change_score": _,
              ..
            } &&
            (coverage == "partial" || coverage == "complete") else {
            raise f.fail("assessment", "expected a format 1 source assessment")
          }
          ignore(assessment.count("withheld"))
          ignore(assessment.text_opt("diagnostic"))
          ignore(assessment.text_opt("provider"))
          if assessment.int_opt("change_score") is Some(points) &&
            (points < 0 || points > 100) {
            raise f.fail(
              "assessment.change_score", "expected null or an integer from 0 to 100",
            )
          }
          DryReport(report)
        }
        _ => raise f.fail("assessment", "expected a source assessment object")
      }
    DecisionReplayType => {
      let item_slug = f.text_opt("item_slug")
      let verification : @app.DecisionReplayVerification = match
        fields.get("verification") {
        Some(v) =>
          @json.from_json(v) catch {
            err => raise f.fail("verification", err.to_string())
          }
        None => raise f.fail("verification", "is missing")
      }
      let evidence : @app.DecisionReplayEvidence = @json.from_json(
        Json::object(fields),
      ) catch {
        err => raise f.fail("decision.replay", err.to_string())
      }
      DecisionReplay({ item_slug, verification, evidence, })
    }
    WorkProjectType =>
      match f.fields.get("item") {
        Some(j) =>
          WorkProject(f.decoded("item", j, "a GitHub Project observation"))
        None => raise f.fail("item", "is missing")
      }
    WorkActionsType =>
      match f.fields.get("item") {
        Some(j) => {
          let row : ActionsRecord = f.decoded(
            "item", j, "a failed GitHub Actions attempt",
          )
          ignore(@core.FailedAttempt(row.actions)) catch {
            _ => raise f.fail("item", "has invalid Actions metadata")
          }
          let valid = match (row.id, row.actions.confirmation) {
            (None, Some(reference)) => @app.is_work_reference(reference)
            (Some(id), None) =>
              id.to_string().strip_prefix("work-actions-") is Some(hash) &&
              @app.is_work_reference(hash.to_owned())
            _ => false
          }
          guard valid else {
            raise f.fail("item", "has invalid Actions identity or confirmation")
          }
          WorkActions(row)
        }
        None => raise f.fail("item", "is missing")
      }
    WorkDiscussionType =>
      match f.fields.get("item") {
        Some(j) => WorkDiscussion(f.decoded("item", j, "a tracked Discussion"))
        None => raise f.fail("item", "is missing")
      }
    WorkItemType =>
      match f.fields.get("item") {
        Some(j) => WorkItem(f.decoded("item", j, "a tracked item"))
        None => raise f.fail("item", "is missing")
      }
    WorkflowLedgerDiscoveryType => {
      let project = f.project_id("project", f.text("project"))
      let discovery_id : @app.WireDiscoveryId = match
        f.fields.get("discovery_id") {
        Some(j) => f.decoded("discovery_id", j, "a discovery id")
        None => raise f.fail("discovery_id", "is missing")
      }
      let title : @app.WireDiscoveryTitle = match f.fields.get("title") {
        Some(j) => f.decoded("title", j, "a discovery title")
        None => raise f.fail("title", "is missing")
      }
      let lifecycle : @app.WireDiscoveryLifecycle = match
        f.fields.get("lifecycle") {
        Some(j) => f.decoded("lifecycle", j, "a discovery lifecycle")
        None => raise f.fail("lifecycle", "is missing")
      }
      let current_revision : @app.WireRevisionNumber? = f.decoded_opt(
        "current_revision", "a revision number",
      )
      let latest_handoff_revision : @app.WireRevisionNumber? = f.decoded_opt(
        "latest_handoff_revision", "a revision number",
      )
      let revision_count = f.count("revision_count")
      let handoff_count = f.count("handoff_count")
      let freshness : @app.WireLedgerFreshness = match
        f.fields.get("freshness") {
        Some(j) => f.decoded("freshness", j, "ledger source freshness")
        None => raise f.fail("freshness", "is missing")
      }
      let created_at = f.time_of("created_at", f.text("created_at"))
      let updated_at = f.time_of("updated_at", f.text("updated_at"))
      let producer : @app.WireProducerRef? = f.decoded_opt(
        "producer", "a producer reference",
      )
      let source_ref : @app.WireSourceRef? = f.decoded_opt(
        "source_ref", "a source reference",
      )
      let rationale : @app.WireRationale? = f.decoded_opt(
        "rationale", "a rationale",
      )
      let revisions : ReadOnlyArray[@app.WireLedgerRevision] = match
        f.fields.get("revisions") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("revisions", j, "a ledger revision")),
          )
        _ => raise f.fail("revisions", "must be an array")
      }
      let handoffs : ReadOnlyArray[@app.WireIntentHandoff] = match
        f.fields.get("handoffs") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("handoffs", j, "an intent handoff")),
          )
        _ => raise f.fail("handoffs", "must be an array")
      }
      let decisions : ReadOnlyArray[@app.WireLedgerDecision] = match
        f.fields.get("decisions") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("decisions", j, "a ledger decision")),
          )
        _ => raise f.fail("decisions", "must be an array")
      }
      WorkflowLedgerDiscovery({
        project,
        discovery_id,
        title,
        lifecycle,
        current_revision,
        latest_handoff_revision,
        revision_count,
        handoff_count,
        freshness,
        created_at,
        updated_at,
        producer,
        source_ref,
        rationale,
        revisions,
        handoffs,
        decisions,
      })
    }
    WorkflowLedgerLinksType => {
      let project = f.project_id("project", f.text("project"))
      let effort_count = f.count("effort_count")
      let active_link_count = f.count("active_link_count")
      let discrepancy_count = f.count("discrepancy_count")
      let freshness : @app.WireLedgerFreshness = match
        f.fields.get("freshness") {
        Some(j) => f.decoded("freshness", j, "ledger source freshness")
        None => raise f.fail("freshness", "is missing")
      }
      let efforts : ReadOnlyArray[@app.WireLedgerEffortRecord] = match
        f.fields.get("efforts") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("efforts", j, "a ledger effort record")),
          )
        _ => raise f.fail("efforts", "must be an array")
      }
      let links : ReadOnlyArray[@app.WireLedgerLinkRecord] = match
        f.fields.get("links") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("links", j, "a ledger link record")),
          )
        _ => raise f.fail("links", "must be an array")
      }
      let observations : ReadOnlyArray[@app.WireLedgerObservationRecord] = match
        f.fields.get("observations") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("observations", j, "a ledger observation")),
          )
        _ => raise f.fail("observations", "must be an array")
      }
      let discrepancies : ReadOnlyArray[@app.WireLedgerDiscrepancyRecord] = match
        f.fields.get("discrepancies") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("discrepancies", j, "a ledger discrepancy")),
          )
        _ => raise f.fail("discrepancies", "must be an array")
      }
      let corrections : ReadOnlyArray[@app.WireLedgerCorrectionRecord] = match
        f.fields.get("corrections") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("corrections", j, "a ledger correction")),
          )
        _ => raise f.fail("corrections", "must be an array")
      }
      let releases : ReadOnlyArray[@app.WireReleaseOutcomeSummary] = match
        f.fields.get("releases") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("releases", j, "a release outcome summary")),
          )
        _ => raise f.fail("releases", "must be an array")
      }
      WorkflowLedgerLinks({
        project,
        efforts,
        links,
        observations,
        discrepancies,
        corrections,
        releases,
        effort_count,
        active_link_count,
        discrepancy_count,
        freshness,
      })
    }
    WorkflowLedgerPublicationPreviewType => {
      let project = f.project_id("project", f.text("project"))
      let branch : @app.WireJournalBranchName = match f.fields.get("branch") {
        Some(j) => f.decoded("branch", j, "a journal branch name")
        None => raise f.fail("branch", "is missing")
      }
      let workspace : @app.WorkspaceId = match f.fields.get("workspace") {
        Some(j) => f.decoded("workspace", j, "a workspace id")
        None => raise f.fail("workspace", "is missing")
      }
      let selection : @app.WirePublicationSelection = match
        f.fields.get("selection") {
        Some(j) => f.decoded("selection", j, "a publication selection")
        None => raise f.fail("selection", "is missing")
      }
      let selection_digest : @app.WirePreviewDigest = match
        f.fields.get("selection_digest") {
        Some(j) => f.decoded("selection_digest", j, "a preview digest")
        None => raise f.fail("selection_digest", "is missing")
      }
      let batch_count = f.count("batch_count")
      let excluded_count = f.count("excluded_count")
      let already_published_count = f.count("already_published_count")
      let already_pending_count = f.count("already_pending_count")
      let batches : ReadOnlyArray[@app.WireExportBatchPreview] = match
        f.fields.get("batches") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("batches", j, "an export batch preview")),
          )
        _ => raise f.fail("batches", "must be an array")
      }
      let excluded : ReadOnlyArray[@app.WireExcludedFactNotice] = match
        f.fields.get("excluded") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("excluded", j, "an excluded fact notice")),
          )
        _ => raise f.fail("excluded", "must be an array")
      }
      let verified_at : @app.UnixMillis = match f.fields.get("verified_at") {
        Some(j) => f.decoded("verified_at", j, "a verification timestamp")
        None => raise f.fail("verified_at", "is missing")
      }
      WorkflowLedgerPublicationPreview({
        project,
        branch,
        workspace,
        selection,
        selection_digest,
        batch_count,
        excluded_count,
        already_published_count,
        already_pending_count,
        batches,
        excluded,
        verified_at,
      })
    }
    WorkflowLedgerPublicationStatusType => {
      let project = f.project_id("project", f.text("project"))
      let journal_configured = f.bool("journal_configured")
      let branch : @app.WireJournalBranchName? = match f.fields.get("branch") {
        None | Some(Null) => None
        Some(j) => Some(f.decoded("branch", j, "a journal branch name"))
      }
      let adapter_available = f.bool("adapter_available")
      let adapter_unavailable_reason = f.text_opt("adapter_unavailable_reason")
      let publication_state : @app.WirePublicationState = match
        f.fields.get("publication_state") {
        Some(j) => f.decoded("publication_state", j, "a publication state")
        None => raise f.fail("publication_state", "is missing")
      }
      let published_commit_id : @app.WireGitCommitId? = match
        f.fields.get("published_commit_id") {
        None | Some(Null) => None
        Some(j) =>
          Some(f.decoded("published_commit_id", j, "a git commit object id"))
      }
      let published_stream_count = f.count("published_stream_count")
      let published_fact_count = f.count("published_fact_count")
      let pending_export_ids : ReadOnlyArray[@app.WireExportId] = match
        f.fields.get("pending_export_ids") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("pending_export_ids", j, "an export id")),
          )
        _ => raise f.fail("pending_export_ids", "must be an array")
      }
      let conflicts : ReadOnlyArray[@app.WirePublicationConflict] = match
        f.fields.get("conflicts") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("conflicts", j, "a publication conflict")),
          )
        _ => raise f.fail("conflicts", "must be an array")
      }
      let receipts : ReadOnlyArray[@app.WirePublicationReceipt] = match
        f.fields.get("receipts") {
        None | Some(Null) => []
        Some(Array(items)) =>
          ReadOnlyArray::from_array(
            items.map(j => f.decoded("receipts", j, "a publication receipt")),
          )
        _ => raise f.fail("receipts", "must be an array")
      }
      let verified_at : @app.UnixMillis = match f.fields.get("verified_at") {
        Some(j) => f.decoded("verified_at", j, "a verification timestamp")
        None => raise f.fail("verified_at", "is missing")
      }
      WorkflowLedgerPublicationStatus({
        project,
        journal_configured,
        branch,
        adapter_available,
        adapter_unavailable_reason,
        publication_state,
        published_commit_id,
        published_stream_count,
        published_fact_count,
        pending_export_ids,
        conflicts,
        receipts,
        verified_at,
      })
    }
    WorkflowLedgerReportHandoffsType =>
      WorkflowLedgerReportHandoffs(
        f.decoded(
          "workflow.ledger_report_handoffs",
          Json::object(fields),
          "a workflow ledger handoffs report",
        ),
      )
    WorkflowLedgerReportProgressType =>
      WorkflowLedgerReportProgress(
        f.decoded(
          "workflow.ledger_report_progress",
          Json::object(fields),
          "a workflow ledger progress report",
        ),
      )
    WorkflowLedgerReportOutcomesType =>
      WorkflowLedgerReportOutcomes(
        f.decoded(
          "workflow.ledger_report_outcomes",
          Json::object(fields),
          "a workflow ledger outcomes report",
        ),
      )
    WorkflowLedgerReportHistoryType =>
      WorkflowLedgerReportHistory(
        f.decoded(
          "workflow.ledger_report_history",
          Json::object(fields),
          "a workflow ledger history report",
        ),
      )
    WorkflowLedgerCheckType =>
      WorkflowLedgerCheck(
        f.decoded(
          "workflow.ledger_check",
          Json::object(fields),
          "a workflow ledger check",
        ),
      )
    WorkflowLedgerRepairPreviewType =>
      WorkflowLedgerRepairPreview(
        f.decoded(
          "workflow.ledger_repair_preview",
          Json::object(fields),
          "a workflow ledger repair preview",
        ),
      )
    WorkflowLedgerRepairConfirmType =>
      WorkflowLedgerRepairConfirm(
        f.decoded(
          "workflow.ledger_repair_confirm",
          Json::object(fields),
          "a workflow ledger repair confirmation",
        ),
      )
    WorkflowLedgerRepairUndoType =>
      WorkflowLedgerRepairUndo(
        f.decoded(
          "workflow.ledger_repair_undo",
          Json::object(fields),
          "a workflow ledger repair undo",
        ),
      )
    WorkflowLedgerReportIndexType =>
      WorkflowLedgerReportIndex(
        f.decoded(
          "workflow.ledger_report_index",
          Json::object(fields),
          "a workflow ledger report index status",
        ),
      )
    WorkflowLedgerArchiveCompletionType =>
      WorkflowLedgerArchiveCompletion(
        f.decoded(
          "workflow.ledger_archive_completion",
          Json::object(fields),
          "a workflow ledger archive completion record",
        ),
      )
    WorkflowLedgerArchiveHoldType =>
      WorkflowLedgerArchiveHold(
        f.decoded(
          "workflow.ledger_archive_hold",
          Json::object(fields),
          "a workflow ledger retention hold record",
        ),
      )
    WorkflowLedgerArchivePreviewType =>
      WorkflowLedgerArchivePreview(
        f.decoded(
          "workflow.ledger_archive_preview",
          Json::object(fields),
          "a workflow ledger retention preview",
        ),
      )
    WorkflowLedgerArchiveSummaryType =>
      WorkflowLedgerArchiveSummary(
        f.decoded(
          "workflow.ledger_archive_summary",
          Json::object(fields),
          "a workflow ledger verified archive summary",
        ),
      )
    WorkflowLedgerArchiveCompactionType =>
      WorkflowLedgerArchiveCompaction(
        f.decoded(
          "workflow.ledger_archive_compaction",
          Json::object(fields),
          "a workflow ledger local compaction scope report",
        ),
      )
    WorkflowLedgerArchiveDetailType =>
      WorkflowLedgerArchiveDetail(
        f.decoded(
          "workflow.ledger_archive_detail",
          Json::object(fields),
          "a workflow ledger archive detail view",
        ),
      )
    WorkflowLedgerArchiveRestorationType =>
      WorkflowLedgerArchiveRestoration(
        f.decoded(
          "workflow.ledger_archive_restoration",
          Json::object(fields),
          "a workflow ledger detail restoration view",
        ),
      )
    AttestationRecordType =>
      AttestationRecord(
        f.decoded(
          "attestation.record",
          Json::object(fields),
          "an attestation record view",
        ),
      )
    AttestationVerificationType =>
      AttestationVerification(
        f.decoded(
          "attestation.verification",
          Json::object(fields),
          "an attestation verification view",
        ),
      )
    AttestationPublishType =>
      AttestationPublish(
        f.decoded(
          "attestation.publish",
          Json::object(fields),
          "an attestation publication view",
        ),
      )
    ReleaseStatusType =>
      ReleaseStatus(
        f.decoded(
          "release.status",
          Json::object(fields),
          "a release channel status view",
        ),
      )
    ReleaseChannelsType =>
      ReleaseChannels(
        f.decoded(
          "release.channels",
          Json::object(fields),
          "a release channel catalog view",
        ),
      )
    ReleaseVersionType =>
      ReleaseVersion(
        f.decoded(
          "release.version",
          Json::object(fields),
          "a release version status view",
        ),
      )
    FlagRecordType =>
      FlagRecord(
        f.decoded("flag.record", Json::object(fields), "a feature flag entry"),
      )
    FlagEvaluationType =>
      FlagEvaluation(
        f.decoded(
          "flag.evaluation",
          Json::object(fields),
          "a feature flag evaluation result",
        ),
      )
    FlagPublishType =>
      FlagPublish(
        f.decoded(
          "flag.publish",
          Json::object(fields),
          "a feature flag publication view",
        ),
      )
    ToolResultType => {
      let tool = f.text("tool")
      let result = match fields.get("result") {
        Some(v) => v
        None => raise f.fail("result", "is missing")
      }
      ToolResult({ tool, result, })
    }
    ErrorType => {
      let partial_sync_failure : @app.WirePartialSyncFailure? = match
        fields.get("partial_sync_failure") {
        Some(j) =>
          Some(
            @json.from_json(j) catch {
              err => raise f.fail("partial_sync_failure", err.to_string())
            },
          )
        None => None
      }
      Error({
        message: f.text("message"),
        path: f.text_opt("path"),
        partial_sync_failure,
      })
    }
  }
}

///|
pub extend LineError with Eq::{not_equal, equal}

///|
pub extend LineError with @debug.Debug::{to_repr}
