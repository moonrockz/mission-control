// Shared typed wire DTOs and RPC commands for product-to-framework intent
// synchronization (`intent_sync_status`, `adopt_intent`, `materialize_intent`,
// `plan_intent_reconcile`, `apply_intent_reconcile`) using constructor-wrapper
// JSON union encoding (CONT-1). Pure, four-target.

///|
/// Workspace side targeted by a planned file write or concurrency token.
#derive(Eq, Debug)
pub(all) enum WireSyncWorkspaceRole {
  ProductWorkspace
  FrameworkWorkspace
}

///|
fn WireSyncWorkspaceRole::json_name(self : WireSyncWorkspaceRole) -> String {
  match self {
    ProductWorkspace => "ProductWorkspace"
    FrameworkWorkspace => "FrameworkWorkspace"
  }
}

///|
pub impl ToJson for WireSyncWorkspaceRole with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireSyncWorkspaceRole with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [ProductWorkspace, FrameworkWorkspace],
    WireSyncWorkspaceRole::json_name,
  )
}

///|
/// Whether a planned file write creates a new file exclusively (`CreateNew`)
/// or updates an existing file atomically.
#derive(Eq, Debug)
pub(all) enum WirePlannedWriteKind {
  CreateFile
  UpdateFile
}

///|
fn WirePlannedWriteKind::json_name(self : WirePlannedWriteKind) -> String {
  match self {
    CreateFile => "CreateFile"
    UpdateFile => "UpdateFile"
  }
}

///|
pub impl ToJson for WirePlannedWriteKind with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WirePlannedWriteKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [CreateFile, UpdateFile],
    WirePlannedWriteKind::json_name,
  )
}

///|
/// Wire DTO for drift classification and degraded peer availability.
#derive(Eq, Debug)
pub(all) enum WireDriftState {
  InSync
  ProductChanged
  FrameworkChanged
  BothChanged
  MissingProduct
  MissingFramework
  PeerWorkspaceUnavailable(uri~ : String, reason~ : String)
}

///|
/// Human-readable kebab-case label for `WireDriftState`.
pub fn WireDriftState::label(self : WireDriftState) -> String {
  match self {
    InSync => "in-sync"
    ProductChanged => "product-changed"
    FrameworkChanged => "framework-changed"
    BothChanged => "both-changed"
    MissingProduct => "missing-product"
    MissingFramework => "missing-framework"
    PeerWorkspaceUnavailable(..) => "peer-workspace-unavailable"
  }
}

///|
/// True when `--check` treats this drift state as a failure.
pub fn WireDriftState::is_drifted_or_degraded(self : WireDriftState) -> Bool {
  !(self is InSync)
}

///|
pub impl ToJson for WireDriftState with fn to_json(self) {
  match self {
    InSync => Json::string("InSync")
    ProductChanged => Json::string("ProductChanged")
    FrameworkChanged => Json::string("FrameworkChanged")
    BothChanged => Json::string("BothChanged")
    MissingProduct => Json::string("MissingProduct")
    MissingFramework => Json::string("MissingFramework")
    PeerWorkspaceUnavailable(uri~, reason~) =>
      union_variant(
        "PeerWorkspaceUnavailable",
        Json::object({
          "uri": Json::string(uri),
          "reason": Json::string(reason),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireDriftState with fn from_json(json, path) {
  match json {
    String("InSync") => InSync
    String("ProductChanged") => ProductChanged
    String("FrameworkChanged") => FrameworkChanged
    String("BothChanged") => BothChanged
    String("MissingProduct") => MissingProduct
    String("MissingFramework") => MissingFramework
    String(other) =>
      raise path.error(
        "\"\{other}\" is not a valid payloadless WireDriftState variant",
      )
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "PeerWorkspaceUnavailable" =>
          PeerWorkspaceUnavailable(
            uri=required_field(payload, inner, "uri"),
            reason=required_field(payload, inner, "reason"),
          )
        other =>
          raise inner.error("\"\{other}\" is not PeerWorkspaceUnavailable")
      }
    }
    _ => raise path.error("expected a WireDriftState string or wrapper object")
  }
}

///|
/// Wire DTO for the section affected by a `BothChanged` sync conflict.
#derive(Eq, Debug)
pub(all) enum WireSyncConflictKind {
  Purpose
  Scope
  Requirements
}

///|
fn WireSyncConflictKind::json_name(self : WireSyncConflictKind) -> String {
  match self {
    Purpose => "Purpose"
    Scope => "Scope"
    Requirements => "Requirements"
  }
}

///|
pub impl ToJson for WireSyncConflictKind with fn to_json(self) {
  Json::string(self.json_name())
}

///|
pub impl @json.FromJson for WireSyncConflictKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Purpose, Scope, Requirements],
    WireSyncConflictKind::json_name,
  )
}

///|
/// Wire DTO for an explicit human conflict resolution choice.
#derive(Eq, Debug)
pub(all) enum WireConflictResolution {
  KeepProductScope
  KeepFramework
  ManualMergedDraft(String)
}

///|
pub impl ToJson for WireConflictResolution with fn to_json(self) {
  match self {
    KeepProductScope => Json::string("KeepProductScope")
    KeepFramework => Json::string("KeepFramework")
    ManualMergedDraft(text) =>
      union_variant("ManualMergedDraft", Json::string(text))
  }
}

///|
pub impl @json.FromJson for WireConflictResolution with fn from_json(json, path) {
  match json {
    String("KeepProductScope") => KeepProductScope
    String("KeepFramework") => KeepFramework
    String(other) =>
      raise path.error(
        "\"\{other}\" is not one of: KeepProductScope, KeepFramework",
      )
    Object(_) => {
      let (ctor, payload) = expect_union_object(json, path)
      let inner = path.add_key(ctor)
      match ctor {
        "ManualMergedDraft" =>
          ManualMergedDraft(@json.from_json(payload, path=inner))
        other => raise inner.error("\"\{other}\" is not ManualMergedDraft")
      }
    }
    _ =>
      raise path.error(
        "expected a WireConflictResolution string or wrapper object",
      )
  }
}

///|
/// Wire DTO pairing a conflict section with its explicit resolution choice.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireConflictDecision {
  section : WireSyncConflictKind
  resolution : WireConflictResolution
}

///|
/// Wire DTO for an explicit sync conflict in a reconcile draft.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireSyncConflict {
  section : WireSyncConflictKind
  summary : String
  product_excerpt : String
  framework_excerpt : String
}

///|
/// Wire DTO for a sync link between a product intent document and a framework
/// artifact.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WireSyncLink {
  product_urn : String
  intent_id : String
  product_path : String
  portable_uri : String
  framework : AdapterId
  target_workspace : String
  origin_path : String
  product_fingerprint : String
  framework_fingerprint : String
}

///|
/// Wire DTO for one planned file write in a sync plan or reconcile draft.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct WirePlannedFileWrite {
  workspace_role : WireSyncWorkspaceRole
  path : String
  write_kind : WirePlannedWriteKind
  content : String
}

///|
/// Wire DTO for an expected raw-byte concurrency token.
#derive(Eq, Debug)
pub(all) struct WireExpectedFileToken {
  workspace_role : WireSyncWorkspaceRole
  path : String
  expected_digest : String?
}

///|
pub impl ToJson for WireExpectedFileToken with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("workspace_role", self.workspace_role.to_json()),
    ("path", Json::string(self.path)),
  ])
  if self.expected_digest is Some(d) {
    obj["expected_digest"] = Json::string(d)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireExpectedFileToken with fn from_json(json, path) {
  {
    workspace_role: required_field(json, path, "workspace_role"),
    path: required_field(json, path, "path"),
    expected_digest: optional_field(json, path, "expected_digest"),
  }
}

///|
/// Structured recovery report returned when a mid-batch sync write fails after
/// publishing at least one file.
#derive(Eq, Debug)
pub(all) struct WirePartialSyncFailure {
  succeeded_files : ReadOnlyArray[String]
  rolled_back_files : ReadOnlyArray[String]
  remaining_files : ReadOnlyArray[String]
  reason : String
  recovery_action : String
}

///|
pub impl ToJson for WirePartialSyncFailure with fn to_json(self) {
  Json::object({
    "succeeded_files": Json::array(
      self.succeeded_files.iter().map(Json::string).collect(),
    ),
    "rolled_back_files": Json::array(
      self.rolled_back_files.iter().map(Json::string).collect(),
    ),
    "remaining_files": Json::array(
      self.remaining_files.iter().map(Json::string).collect(),
    ),
    "reason": Json::string(self.reason),
    "recovery_action": Json::string(self.recovery_action),
  })
}

///|
pub impl @json.FromJson for WirePartialSyncFailure with fn from_json(json, path) {
  let succeeded : Array[String] = required_field(json, path, "succeeded_files")
  let rolled_back : Array[String] = required_field(
    json, path, "rolled_back_files",
  )
  let remaining : Array[String] = required_field(json, path, "remaining_files")
  {
    succeeded_files: ReadOnlyArray::from_array(succeeded),
    rolled_back_files: ReadOnlyArray::from_array(rolled_back),
    remaining_files: ReadOnlyArray::from_array(remaining),
    reason: required_field(json, path, "reason"),
    recovery_action: required_field(json, path, "recovery_action"),
  }
}

///|
/// Wire DTO for one linked item's live sync status.
#derive(Eq, Debug)
pub(all) struct WireSyncStatusItem {
  link : WireSyncLink
  drift : WireDriftState
  current_product_fingerprint : String?
  current_framework_fingerprint : String?
  product_exact_digest : String?
  framework_exact_digest : String?
  relocated_product_path : String?
  relocation_candidate : String?
}

///|
pub impl ToJson for WireSyncStatusItem with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("link", self.link.to_json()),
    ("drift", self.drift.to_json()),
  ])
  if self.current_product_fingerprint is Some(v) {
    obj["current_product_fingerprint"] = Json::string(v)
  }
  if self.current_framework_fingerprint is Some(v) {
    obj["current_framework_fingerprint"] = Json::string(v)
  }
  if self.product_exact_digest is Some(v) {
    obj["product_exact_digest"] = Json::string(v)
  }
  if self.framework_exact_digest is Some(v) {
    obj["framework_exact_digest"] = Json::string(v)
  }
  if self.relocated_product_path is Some(v) {
    obj["relocated_product_path"] = Json::string(v)
  }
  if self.relocation_candidate is Some(v) {
    obj["relocation_candidate"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireSyncStatusItem with fn from_json(json, path) {
  {
    link: required_field(json, path, "link"),
    drift: required_field(json, path, "drift"),
    current_product_fingerprint: optional_field(
      json, path, "current_product_fingerprint",
    ),
    current_framework_fingerprint: optional_field(
      json, path, "current_framework_fingerprint",
    ),
    product_exact_digest: optional_field(json, path, "product_exact_digest"),
    framework_exact_digest: optional_field(json, path, "framework_exact_digest"),
    relocated_product_path: optional_field(json, path, "relocated_product_path"),
    relocation_candidate: optional_field(json, path, "relocation_candidate"),
  }
}

///|
/// Request for `intent_sync_status`.
#derive(Eq, Debug)
pub(all) struct IntentSyncStatusRequest {
  workspace : WorkspaceRef
  item : String?
}

///|
pub impl ToJson for IntentSyncStatusRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([("workspace", self.workspace.to_json())])
  if self.item is Some(it) {
    obj["item"] = Json::string(it)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for IntentSyncStatusRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    item: optional_field(json, path, "item"),
  }
}

///|
/// Reply for `intent_sync_status`.
#derive(Eq, Debug)
pub(all) enum IntentSyncStatusReply {
  Status(workspace~ : WorkspaceId, items~ : ReadOnlyArray[WireSyncStatusItem])
  UnauthorizedWorkspace(
    workspace~ : String,
    permission~ : String,
    reason~ : String,
  )
  Unavailable(reason~ : String)
}

///|
pub impl ToJson for IntentSyncStatusReply with fn to_json(self) {
  match self {
    Status(workspace~, items~) =>
      union_variant(
        "Status",
        Json::object({
          "workspace": workspace.to_json(),
          "items": Json::array(items.iter().map(i => i.to_json()).collect()),
        }),
      )
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      union_variant(
        "UnauthorizedWorkspace",
        Json::object({
          "workspace": Json::string(workspace),
          "permission": Json::string(permission),
          "reason": Json::string(reason),
        }),
      )
    Unavailable(reason~) =>
      union_variant(
        "Unavailable",
        Json::object({ "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for IntentSyncStatusReply with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Status" => {
      let items : Array[WireSyncStatusItem] = required_field(
        payload, inner, "items",
      )
      Status(
        workspace=required_field(payload, inner, "workspace"),
        items=ReadOnlyArray::from_array(items),
      )
    }
    "UnauthorizedWorkspace" =>
      UnauthorizedWorkspace(
        workspace=required_field(payload, inner, "workspace"),
        permission=required_field(payload, inner, "permission"),
        reason=required_field(payload, inner, "reason"),
      )
    "Unavailable" =>
      Unavailable(reason=required_field(payload, inner, "reason"))
    other =>
      raise inner.error(
        "\"\{other}\" is not one of: Status, UnauthorizedWorkspace, Unavailable",
      )
  }
}

///|
/// Request for `adopt_intent`.
#derive(Eq, Debug)
pub(all) struct AdoptIntentRequest {
  workspace : WorkspaceRef
  framework_path : String
  bundle : String
  framework : AdapterId?
  source_workspace : WorkspaceRef?
  intent_id : String?
  dry_run : Bool
}

///|
pub impl ToJson for AdoptIntentRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("workspace", self.workspace.to_json()),
    ("framework_path", Json::string(self.framework_path)),
    ("bundle", Json::string(self.bundle)),
    ("dry_run", Json::boolean(self.dry_run)),
  ])
  if self.framework is Some(fw) {
    obj["framework"] = fw.to_json()
  }
  if self.source_workspace is Some(sw) {
    obj["source_workspace"] = sw.to_json()
  }
  if self.intent_id is Some(id) {
    obj["intent_id"] = Json::string(id)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for AdoptIntentRequest with fn from_json(json, path) {
  {
    workspace: required_field(json, path, "workspace"),
    framework_path: required_field(json, path, "framework_path"),
    bundle: required_field(json, path, "bundle"),
    framework: optional_field(json, path, "framework"),
    source_workspace: optional_field(json, path, "source_workspace"),
    intent_id: optional_field(json, path, "intent_id"),
    dry_run: required_field(json, path, "dry_run"),
  }
}

///|
/// Reply for `adopt_intent`.
#derive(Eq, Debug)
pub(all) enum AdoptIntentReply {
  Planned(
    link~ : WireSyncLink,
    writes~ : ReadOnlyArray[WirePlannedFileWrite],
    expected_tokens~ : ReadOnlyArray[WireExpectedFileToken],
  )
  Adopted(link~ : WireSyncLink, written_files~ : ReadOnlyArray[String])
  UnauthorizedWorkspace(
    workspace~ : String,
    permission~ : String,
    reason~ : String,
  )
  PeerWorkspaceUnavailable(uri~ : String, reason~ : String)
  AlreadyLinked(existing~ : String, reason~ : String)
  TargetAlreadyExists(path~ : String, reason~ : String)
  PathEscapesWorkspace(path~ : String, reason~ : String)
  StaleInput(path~ : String, reason~ : String)
  PartialSyncFailure(WirePartialSyncFailure)
  Failed(reason~ : String)
}

///|
pub impl ToJson for AdoptIntentReply with fn to_json(self) {
  match self {
    Planned(link~, writes~, expected_tokens~) =>
      union_variant(
        "Planned",
        Json::object({
          "link": link.to_json(),
          "writes": Json::array(writes.iter().map(w => w.to_json()).collect()),
          "expected_tokens": Json::array(
            expected_tokens.iter().map(t => t.to_json()).collect(),
          ),
        }),
      )
    Adopted(link~, written_files~) =>
      union_variant(
        "Adopted",
        Json::object({
          "link": link.to_json(),
          "written_files": Json::array(
            written_files.iter().map(Json::string).collect(),
          ),
        }),
      )
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      union_variant(
        "UnauthorizedWorkspace",
        Json::object({
          "workspace": Json::string(workspace),
          "permission": Json::string(permission),
          "reason": Json::string(reason),
        }),
      )
    PeerWorkspaceUnavailable(uri~, reason~) =>
      union_variant(
        "PeerWorkspaceUnavailable",
        Json::object({
          "uri": Json::string(uri),
          "reason": Json::string(reason),
        }),
      )
    AlreadyLinked(existing~, reason~) =>
      union_variant(
        "AlreadyLinked",
        Json::object({
          "existing": Json::string(existing),
          "reason": Json::string(reason),
        }),
      )
    TargetAlreadyExists(path~, reason~) =>
      union_variant(
        "TargetAlreadyExists",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    PathEscapesWorkspace(path~, reason~) =>
      union_variant(
        "PathEscapesWorkspace",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    StaleInput(path~, reason~) =>
      union_variant(
        "StaleInput",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    PartialSyncFailure(report) =>
      union_variant("PartialSyncFailure", report.to_json())
    Failed(reason~) =>
      union_variant("Failed", Json::object({ "reason": Json::string(reason) }))
  }
}

///|
pub impl @json.FromJson for AdoptIntentReply with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Planned" => {
      let writes : Array[WirePlannedFileWrite] = required_field(
        payload, inner, "writes",
      )
      let tokens : Array[WireExpectedFileToken] = required_field(
        payload, inner, "expected_tokens",
      )
      Planned(
        link=required_field(payload, inner, "link"),
        writes=ReadOnlyArray::from_array(writes),
        expected_tokens=ReadOnlyArray::from_array(tokens),
      )
    }
    "Adopted" => {
      let files : Array[String] = required_field(
        payload, inner, "written_files",
      )
      Adopted(
        link=required_field(payload, inner, "link"),
        written_files=ReadOnlyArray::from_array(files),
      )
    }
    "UnauthorizedWorkspace" =>
      UnauthorizedWorkspace(
        workspace=required_field(payload, inner, "workspace"),
        permission=required_field(payload, inner, "permission"),
        reason=required_field(payload, inner, "reason"),
      )
    "PeerWorkspaceUnavailable" =>
      PeerWorkspaceUnavailable(
        uri=required_field(payload, inner, "uri"),
        reason=required_field(payload, inner, "reason"),
      )
    "AlreadyLinked" =>
      AlreadyLinked(
        existing=required_field(payload, inner, "existing"),
        reason=required_field(payload, inner, "reason"),
      )
    "TargetAlreadyExists" =>
      TargetAlreadyExists(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "PathEscapesWorkspace" =>
      PathEscapesWorkspace(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "StaleInput" =>
      StaleInput(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "PartialSyncFailure" =>
      PartialSyncFailure(@json.from_json(payload, path=inner))
    "Failed" => Failed(reason=required_field(payload, inner, "reason"))
    other => raise inner.error("unknown AdoptIntentReply variant \"\{other}\"")
  }
}

///|
/// Request for `materialize_intent`.
#derive(Eq, Debug)
pub(all) struct MaterializeIntentRequest {
  workspace : WorkspaceRef
  product_intent : String
  framework : AdapterId
  slug : String
  target_workspace : WorkspaceRef?
  capability : String?
  date : String?
  dry_run : Bool
}

///|
pub impl ToJson for MaterializeIntentRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("workspace", self.workspace.to_json()),
    ("product_intent", Json::string(self.product_intent)),
    ("framework", self.framework.to_json()),
    ("slug", Json::string(self.slug)),
    ("dry_run", Json::boolean(self.dry_run)),
  ])
  if self.target_workspace is Some(tw) {
    obj["target_workspace"] = tw.to_json()
  }
  if self.capability is Some(cap) {
    obj["capability"] = Json::string(cap)
  }
  if self.date is Some(d) {
    obj["date"] = Json::string(d)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for MaterializeIntentRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    product_intent: required_field(json, path, "product_intent"),
    framework: required_field(json, path, "framework"),
    slug: required_field(json, path, "slug"),
    target_workspace: optional_field(json, path, "target_workspace"),
    capability: optional_field(json, path, "capability"),
    date: optional_field(json, path, "date"),
    dry_run: required_field(json, path, "dry_run"),
  }
}

///|
/// Reply for `materialize_intent`.
#derive(Eq, Debug)
pub(all) enum MaterializeIntentReply {
  Planned(
    link~ : WireSyncLink,
    writes~ : ReadOnlyArray[WirePlannedFileWrite],
    expected_tokens~ : ReadOnlyArray[WireExpectedFileToken],
  )
  Materialized(link~ : WireSyncLink, written_files~ : ReadOnlyArray[String])
  UnauthorizedWorkspace(
    workspace~ : String,
    permission~ : String,
    reason~ : String,
  )
  PeerWorkspaceUnavailable(uri~ : String, reason~ : String)
  NotReady(reason~ : String)
  AlreadyLinked(existing~ : String, reason~ : String)
  TargetAlreadyExists(path~ : String, reason~ : String)
  PathEscapesWorkspace(path~ : String, reason~ : String)
  StaleInput(path~ : String, reason~ : String)
  PartialSyncFailure(WirePartialSyncFailure)
  Failed(reason~ : String)
}

///|
pub impl ToJson for MaterializeIntentReply with fn to_json(self) {
  match self {
    Planned(link~, writes~, expected_tokens~) =>
      union_variant(
        "Planned",
        Json::object({
          "link": link.to_json(),
          "writes": Json::array(writes.iter().map(w => w.to_json()).collect()),
          "expected_tokens": Json::array(
            expected_tokens.iter().map(t => t.to_json()).collect(),
          ),
        }),
      )
    Materialized(link~, written_files~) =>
      union_variant(
        "Materialized",
        Json::object({
          "link": link.to_json(),
          "written_files": Json::array(
            written_files.iter().map(Json::string).collect(),
          ),
        }),
      )
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      union_variant(
        "UnauthorizedWorkspace",
        Json::object({
          "workspace": Json::string(workspace),
          "permission": Json::string(permission),
          "reason": Json::string(reason),
        }),
      )
    PeerWorkspaceUnavailable(uri~, reason~) =>
      union_variant(
        "PeerWorkspaceUnavailable",
        Json::object({
          "uri": Json::string(uri),
          "reason": Json::string(reason),
        }),
      )
    NotReady(reason~) =>
      union_variant(
        "NotReady",
        Json::object({ "reason": Json::string(reason) }),
      )
    AlreadyLinked(existing~, reason~) =>
      union_variant(
        "AlreadyLinked",
        Json::object({
          "existing": Json::string(existing),
          "reason": Json::string(reason),
        }),
      )
    TargetAlreadyExists(path~, reason~) =>
      union_variant(
        "TargetAlreadyExists",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    PathEscapesWorkspace(path~, reason~) =>
      union_variant(
        "PathEscapesWorkspace",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    StaleInput(path~, reason~) =>
      union_variant(
        "StaleInput",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    PartialSyncFailure(report) =>
      union_variant("PartialSyncFailure", report.to_json())
    Failed(reason~) =>
      union_variant("Failed", Json::object({ "reason": Json::string(reason) }))
  }
}

///|
pub impl @json.FromJson for MaterializeIntentReply with fn from_json(json, path) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Planned" => {
      let writes : Array[WirePlannedFileWrite] = required_field(
        payload, inner, "writes",
      )
      let tokens : Array[WireExpectedFileToken] = required_field(
        payload, inner, "expected_tokens",
      )
      Planned(
        link=required_field(payload, inner, "link"),
        writes=ReadOnlyArray::from_array(writes),
        expected_tokens=ReadOnlyArray::from_array(tokens),
      )
    }
    "Materialized" => {
      let files : Array[String] = required_field(
        payload, inner, "written_files",
      )
      Materialized(
        link=required_field(payload, inner, "link"),
        written_files=ReadOnlyArray::from_array(files),
      )
    }
    "UnauthorizedWorkspace" =>
      UnauthorizedWorkspace(
        workspace=required_field(payload, inner, "workspace"),
        permission=required_field(payload, inner, "permission"),
        reason=required_field(payload, inner, "reason"),
      )
    "PeerWorkspaceUnavailable" =>
      PeerWorkspaceUnavailable(
        uri=required_field(payload, inner, "uri"),
        reason=required_field(payload, inner, "reason"),
      )
    "NotReady" => NotReady(reason=required_field(payload, inner, "reason"))
    "AlreadyLinked" =>
      AlreadyLinked(
        existing=required_field(payload, inner, "existing"),
        reason=required_field(payload, inner, "reason"),
      )
    "TargetAlreadyExists" =>
      TargetAlreadyExists(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "PathEscapesWorkspace" =>
      PathEscapesWorkspace(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "StaleInput" =>
      StaleInput(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "PartialSyncFailure" =>
      PartialSyncFailure(@json.from_json(payload, path=inner))
    "Failed" => Failed(reason=required_field(payload, inner, "reason"))
    other =>
      raise inner.error("unknown MaterializeIntentReply variant \"\{other}\"")
  }
}

///|
/// Request for `plan_intent_reconcile`.
#derive(Eq, Debug)
pub(all) struct PlanIntentReconcileRequest {
  workspace : WorkspaceRef
  product_intent : String
  resolutions : ReadOnlyArray[WireConflictDecision]
}

///|
pub impl ToJson for PlanIntentReconcileRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "product_intent": Json::string(self.product_intent),
    "resolutions": Json::array(
      self.resolutions.iter().map(r => r.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for PlanIntentReconcileRequest with fn from_json(
  json,
  path,
) {
  let res : Array[WireConflictDecision] = match
    optional_field(json, path, "resolutions") {
    Some(arr) => arr
    None => []
  }
  {
    workspace: required_field(json, path, "workspace"),
    product_intent: required_field(json, path, "product_intent"),
    resolutions: ReadOnlyArray::from_array(res),
  }
}

///|
/// Reply for `plan_intent_reconcile`.
#derive(Eq, Debug)
pub(all) enum IntentReconcileDraftReply {
  Draft(
    link~ : WireSyncLink,
    drift~ : WireDriftState,
    draft_digest~ : String,
    current_product_fingerprint~ : String?,
    current_framework_fingerprint~ : String?,
    product_exact_digest~ : String?,
    framework_exact_digest~ : String?,
    conflicts~ : ReadOnlyArray[WireSyncConflict],
    resolutions~ : ReadOnlyArray[WireConflictDecision],
    writes~ : ReadOnlyArray[WirePlannedFileWrite],
    expected_tokens~ : ReadOnlyArray[WireExpectedFileToken],
    approval_required~ : Bool,
  )
  UnauthorizedWorkspace(
    workspace~ : String,
    permission~ : String,
    reason~ : String,
  )
  PeerWorkspaceUnavailable(uri~ : String, reason~ : String)
  PathEscapesWorkspace(path~ : String, reason~ : String)
  Failed(reason~ : String)
}

///|
pub impl ToJson for IntentReconcileDraftReply with fn to_json(self) {
  match self {
    Draft(
      link~,
      drift~,
      draft_digest~,
      current_product_fingerprint~,
      current_framework_fingerprint~,
      product_exact_digest~,
      framework_exact_digest~,
      conflicts~,
      resolutions~,
      writes~,
      expected_tokens~,
      approval_required~,
    ) => {
      let obj : Map[String, Json] = Map([
        ("link", link.to_json()),
        ("drift", drift.to_json()),
        ("draft_digest", Json::string(draft_digest)),
        (
          "conflicts",
          Json::array(conflicts.iter().map(c => c.to_json()).collect()),
        ),
        (
          "resolutions",
          Json::array(resolutions.iter().map(r => r.to_json()).collect()),
        ),
        ("writes", Json::array(writes.iter().map(w => w.to_json()).collect())),
        (
          "expected_tokens",
          Json::array(expected_tokens.iter().map(t => t.to_json()).collect()),
        ),
        ("approval_required", Json::boolean(approval_required)),
      ])
      if current_product_fingerprint is Some(v) {
        obj["current_product_fingerprint"] = Json::string(v)
      }
      if current_framework_fingerprint is Some(v) {
        obj["current_framework_fingerprint"] = Json::string(v)
      }
      if product_exact_digest is Some(v) {
        obj["product_exact_digest"] = Json::string(v)
      }
      if framework_exact_digest is Some(v) {
        obj["framework_exact_digest"] = Json::string(v)
      }
      union_variant("Draft", Json::object(obj))
    }
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      union_variant(
        "UnauthorizedWorkspace",
        Json::object({
          "workspace": Json::string(workspace),
          "permission": Json::string(permission),
          "reason": Json::string(reason),
        }),
      )
    PeerWorkspaceUnavailable(uri~, reason~) =>
      union_variant(
        "PeerWorkspaceUnavailable",
        Json::object({
          "uri": Json::string(uri),
          "reason": Json::string(reason),
        }),
      )
    PathEscapesWorkspace(path~, reason~) =>
      union_variant(
        "PathEscapesWorkspace",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    Failed(reason~) =>
      union_variant("Failed", Json::object({ "reason": Json::string(reason) }))
  }
}

///|
pub impl @json.FromJson for IntentReconcileDraftReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Draft" => {
      let conflicts : Array[WireSyncConflict] = required_field(
        payload, inner, "conflicts",
      )
      let resolutions : Array[WireConflictDecision] = required_field(
        payload, inner, "resolutions",
      )
      let writes : Array[WirePlannedFileWrite] = required_field(
        payload, inner, "writes",
      )
      let expected_tokens : Array[WireExpectedFileToken] = required_field(
        payload, inner, "expected_tokens",
      )
      Draft(
        link=required_field(payload, inner, "link"),
        drift=required_field(payload, inner, "drift"),
        draft_digest=required_field(payload, inner, "draft_digest"),
        current_product_fingerprint=optional_field(
          payload, inner, "current_product_fingerprint",
        ),
        current_framework_fingerprint=optional_field(
          payload, inner, "current_framework_fingerprint",
        ),
        product_exact_digest=optional_field(
          payload, inner, "product_exact_digest",
        ),
        framework_exact_digest=optional_field(
          payload, inner, "framework_exact_digest",
        ),
        conflicts=ReadOnlyArray::from_array(conflicts),
        resolutions=ReadOnlyArray::from_array(resolutions),
        writes=ReadOnlyArray::from_array(writes),
        expected_tokens=ReadOnlyArray::from_array(expected_tokens),
        approval_required=required_field(payload, inner, "approval_required"),
      )
    }
    "UnauthorizedWorkspace" =>
      UnauthorizedWorkspace(
        workspace=required_field(payload, inner, "workspace"),
        permission=required_field(payload, inner, "permission"),
        reason=required_field(payload, inner, "reason"),
      )
    "PeerWorkspaceUnavailable" =>
      PeerWorkspaceUnavailable(
        uri=required_field(payload, inner, "uri"),
        reason=required_field(payload, inner, "reason"),
      )
    "PathEscapesWorkspace" =>
      PathEscapesWorkspace(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "Failed" => Failed(reason=required_field(payload, inner, "reason"))
    other =>
      raise inner.error(
        "unknown IntentReconcileDraftReply variant \"\{other}\"",
      )
  }
}

///|
/// Request for `apply_intent_reconcile`.
#derive(Eq, Debug)
pub(all) struct ApplyIntentReconcileRequest {
  workspace : WorkspaceRef
  product_intent : String
  approved : Bool
  draft_digest : String
  expected_product_digest : String?
  expected_framework_digest : String?
  expected_tokens : ReadOnlyArray[WireExpectedFileToken]
  resolutions : ReadOnlyArray[WireConflictDecision]
}

///|
pub impl ToJson for ApplyIntentReconcileRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("workspace", self.workspace.to_json()),
    ("product_intent", Json::string(self.product_intent)),
    ("approved", Json::boolean(self.approved)),
    ("draft_digest", Json::string(self.draft_digest)),
    (
      "expected_tokens",
      Json::array(self.expected_tokens.iter().map(t => t.to_json()).collect()),
    ),
    (
      "resolutions",
      Json::array(self.resolutions.iter().map(r => r.to_json()).collect()),
    ),
  ])
  if self.expected_product_digest is Some(v) {
    obj["expected_product_digest"] = Json::string(v)
  }
  if self.expected_framework_digest is Some(v) {
    obj["expected_framework_digest"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ApplyIntentReconcileRequest with fn from_json(
  json,
  path,
) {
  let tokens : Array[WireExpectedFileToken] = match
    optional_field(json, path, "expected_tokens") {
    Some(arr) => arr
    None => []
  }
  let res : Array[WireConflictDecision] = match
    optional_field(json, path, "resolutions") {
    Some(arr) => arr
    None => []
  }
  {
    workspace: required_field(json, path, "workspace"),
    product_intent: required_field(json, path, "product_intent"),
    approved: required_field(json, path, "approved"),
    draft_digest: required_field(json, path, "draft_digest"),
    expected_product_digest: optional_field(
      json, path, "expected_product_digest",
    ),
    expected_framework_digest: optional_field(
      json, path, "expected_framework_digest",
    ),
    expected_tokens: ReadOnlyArray::from_array(tokens),
    resolutions: ReadOnlyArray::from_array(res),
  }
}

///|
/// Reply for `apply_intent_reconcile`.
#derive(Eq, Debug)
pub(all) enum ApplyIntentReconcileReply {
  Applied(
    link~ : WireSyncLink,
    written_files~ : ReadOnlyArray[String],
    draft_digest~ : String,
  )
  UnauthorizedWorkspace(
    workspace~ : String,
    permission~ : String,
    reason~ : String,
  )
  PeerWorkspaceUnavailable(uri~ : String, reason~ : String)
  ApprovalRequired(reason~ : String)
  UnresolvedConflicts(
    conflicts~ : ReadOnlyArray[WireSyncConflict],
    reason~ : String,
  )
  StaleInput(
    path~ : String,
    expected_digest~ : String?,
    current_digest~ : String?,
    reason~ : String,
  )
  DraftDigestMismatch(
    expected_digest~ : String,
    actual_digest~ : String,
    reason~ : String,
  )
  PathEscapesWorkspace(path~ : String, reason~ : String)
  PartialSyncFailure(WirePartialSyncFailure)
  Failed(reason~ : String)
}

///|
pub impl ToJson for ApplyIntentReconcileReply with fn to_json(self) {
  match self {
    Applied(link~, written_files~, draft_digest~) =>
      union_variant(
        "Applied",
        Json::object({
          "link": link.to_json(),
          "written_files": Json::array(
            written_files.iter().map(Json::string).collect(),
          ),
          "draft_digest": Json::string(draft_digest),
        }),
      )
    UnauthorizedWorkspace(workspace~, permission~, reason~) =>
      union_variant(
        "UnauthorizedWorkspace",
        Json::object({
          "workspace": Json::string(workspace),
          "permission": Json::string(permission),
          "reason": Json::string(reason),
        }),
      )
    PeerWorkspaceUnavailable(uri~, reason~) =>
      union_variant(
        "PeerWorkspaceUnavailable",
        Json::object({
          "uri": Json::string(uri),
          "reason": Json::string(reason),
        }),
      )
    ApprovalRequired(reason~) =>
      union_variant(
        "ApprovalRequired",
        Json::object({ "reason": Json::string(reason) }),
      )
    UnresolvedConflicts(conflicts~, reason~) =>
      union_variant(
        "UnresolvedConflicts",
        Json::object({
          "conflicts": Json::array(
            conflicts.iter().map(c => c.to_json()).collect(),
          ),
          "reason": Json::string(reason),
        }),
      )
    StaleInput(path~, expected_digest~, current_digest~, reason~) => {
      let obj : Map[String, Json] = Map([
        ("path", Json::string(path)),
        ("reason", Json::string(reason)),
      ])
      if expected_digest is Some(v) {
        obj["expected_digest"] = Json::string(v)
      }
      if current_digest is Some(v) {
        obj["current_digest"] = Json::string(v)
      }
      union_variant("StaleInput", Json::object(obj))
    }
    DraftDigestMismatch(expected_digest~, actual_digest~, reason~) =>
      union_variant(
        "DraftDigestMismatch",
        Json::object({
          "expected_digest": Json::string(expected_digest),
          "actual_digest": Json::string(actual_digest),
          "reason": Json::string(reason),
        }),
      )
    PathEscapesWorkspace(path~, reason~) =>
      union_variant(
        "PathEscapesWorkspace",
        Json::object({
          "path": Json::string(path),
          "reason": Json::string(reason),
        }),
      )
    PartialSyncFailure(report) =>
      union_variant("PartialSyncFailure", report.to_json())
    Failed(reason~) =>
      union_variant("Failed", Json::object({ "reason": Json::string(reason) }))
  }
}

///|
pub impl @json.FromJson for ApplyIntentReconcileReply with fn from_json(
  json,
  path,
) {
  let (ctor, payload) = expect_union_object(json, path)
  let inner = path.add_key(ctor)
  match ctor {
    "Applied" => {
      let files : Array[String] = required_field(
        payload, inner, "written_files",
      )
      Applied(
        link=required_field(payload, inner, "link"),
        written_files=ReadOnlyArray::from_array(files),
        draft_digest=required_field(payload, inner, "draft_digest"),
      )
    }
    "UnauthorizedWorkspace" =>
      UnauthorizedWorkspace(
        workspace=required_field(payload, inner, "workspace"),
        permission=required_field(payload, inner, "permission"),
        reason=required_field(payload, inner, "reason"),
      )
    "PeerWorkspaceUnavailable" =>
      PeerWorkspaceUnavailable(
        uri=required_field(payload, inner, "uri"),
        reason=required_field(payload, inner, "reason"),
      )
    "ApprovalRequired" =>
      ApprovalRequired(reason=required_field(payload, inner, "reason"))
    "UnresolvedConflicts" => {
      let conflicts : Array[WireSyncConflict] = required_field(
        payload, inner, "conflicts",
      )
      UnresolvedConflicts(
        conflicts=ReadOnlyArray::from_array(conflicts),
        reason=required_field(payload, inner, "reason"),
      )
    }
    "StaleInput" =>
      StaleInput(
        path=required_field(payload, inner, "path"),
        expected_digest=optional_field(payload, inner, "expected_digest"),
        current_digest=optional_field(payload, inner, "current_digest"),
        reason=required_field(payload, inner, "reason"),
      )
    "DraftDigestMismatch" =>
      DraftDigestMismatch(
        expected_digest=required_field(payload, inner, "expected_digest"),
        actual_digest=required_field(payload, inner, "actual_digest"),
        reason=required_field(payload, inner, "reason"),
      )
    "PathEscapesWorkspace" =>
      PathEscapesWorkspace(
        path=required_field(payload, inner, "path"),
        reason=required_field(payload, inner, "reason"),
      )
    "PartialSyncFailure" =>
      PartialSyncFailure(@json.from_json(payload, path=inner))
    "Failed" => Failed(reason=required_field(payload, inner, "reason"))
    other =>
      raise inner.error(
        "unknown ApplyIntentReconcileReply variant \"\{other}\"",
      )
  }
}

///|
/// Inspects sync status and semantic drift for all linked items (or one named
/// product intent item) in a workspace. Read-only.
pub let intent_sync_status : @proton_contract.Command[
  IntentSyncStatusRequest,
  IntentSyncStatusReply,
] = @proton_contract.command("intent_sync_status")

///|
/// Adopts an unlinked framework artifact into a product knowledge bundle.
/// Writes only when `dry_run == false`.
pub let adopt_intent : @proton_contract.Command[
  AdoptIntentRequest,
  AdoptIntentReply,
] = @proton_contract.command("adopt_intent")

///|
/// Materializes a `Ready` product intent document into native framework files.
/// Writes only when `dry_run == false`.
pub let materialize_intent : @proton_contract.Command[
  MaterializeIntentRequest,
  MaterializeIntentReply,
] = @proton_contract.command("materialize_intent")

///|
/// Plans a reviewable reconcile draft with canonical `draft_digest`, expected
/// exact-byte tokens, and explicit conflicts. Always read-only.
pub let plan_intent_reconcile : @proton_contract.Command[
  PlanIntentReconcileRequest,
  IntentReconcileDraftReply,
] = @proton_contract.command("plan_intent_reconcile")

///|
/// Applies a reviewed reconcile draft only when `approved == true`, live
/// exact-byte tokens match, and the recomputed `draft_digest` matches.
pub let apply_intent_reconcile : @proton_contract.Command[
  ApplyIntentReconcileRequest,
  ApplyIntentReconcileReply,
] = @proton_contract.command("apply_intent_reconcile")

///|
pub extend WireSyncWorkspaceRole with Eq::{not_equal, equal}

///|
pub extend WireSyncWorkspaceRole with @debug.Debug::{to_repr}

///|
pub extend WireSyncWorkspaceRole with ToJson::{to_json}

///|
pub extend WireSyncWorkspaceRole with @json.FromJson::{from_json}

///|
pub extend WirePlannedWriteKind with Eq::{not_equal, equal}

///|
pub extend WirePlannedWriteKind with @debug.Debug::{to_repr}

///|
pub extend WirePlannedWriteKind with ToJson::{to_json}

///|
pub extend WirePlannedWriteKind with @json.FromJson::{from_json}

///|
pub extend WireDriftState with Eq::{not_equal, equal}

///|
pub extend WireDriftState with @debug.Debug::{to_repr}

///|
pub extend WireDriftState with ToJson::{to_json}

///|
pub extend WireDriftState with @json.FromJson::{from_json}

///|
pub extend WireSyncConflictKind with Eq::{not_equal, equal}

///|
pub extend WireSyncConflictKind with @debug.Debug::{to_repr}

///|
pub extend WireSyncConflictKind with ToJson::{to_json}

///|
pub extend WireSyncConflictKind with @json.FromJson::{from_json}

///|
pub extend WireConflictResolution with Eq::{not_equal, equal}

///|
pub extend WireConflictResolution with @debug.Debug::{to_repr}

///|
pub extend WireConflictResolution with ToJson::{to_json}

///|
pub extend WireConflictResolution with @json.FromJson::{from_json}

///|
pub extend WireConflictDecision with Eq::{not_equal, equal}

///|
pub extend WireConflictDecision with @debug.Debug::{to_repr}

///|
pub extend WireConflictDecision with ToJson::{to_json}

///|
pub extend WireConflictDecision with @json.FromJson::{from_json}

///|
pub extend WireSyncConflict with Eq::{not_equal, equal}

///|
pub extend WireSyncConflict with @debug.Debug::{to_repr}

///|
pub extend WireSyncConflict with ToJson::{to_json}

///|
pub extend WireSyncConflict with @json.FromJson::{from_json}

///|
pub extend WireSyncLink with Eq::{not_equal, equal}

///|
pub extend WireSyncLink with @debug.Debug::{to_repr}

///|
pub extend WireSyncLink with ToJson::{to_json}

///|
pub extend WireSyncLink with @json.FromJson::{from_json}

///|
pub extend WirePlannedFileWrite with Eq::{not_equal, equal}

///|
pub extend WirePlannedFileWrite with @debug.Debug::{to_repr}

///|
pub extend WirePlannedFileWrite with ToJson::{to_json}

///|
pub extend WirePlannedFileWrite with @json.FromJson::{from_json}

///|
pub extend WireExpectedFileToken with Eq::{not_equal, equal}

///|
pub extend WireExpectedFileToken with @debug.Debug::{to_repr}

///|
pub extend WireExpectedFileToken with ToJson::{to_json}

///|
pub extend WireExpectedFileToken with @json.FromJson::{from_json}

///|
pub extend WirePartialSyncFailure with Eq::{not_equal, equal}

///|
pub extend WirePartialSyncFailure with @debug.Debug::{to_repr}

///|
pub extend WirePartialSyncFailure with ToJson::{to_json}

///|
pub extend WirePartialSyncFailure with @json.FromJson::{from_json}

///|
pub extend WireSyncStatusItem with Eq::{not_equal, equal}

///|
pub extend WireSyncStatusItem with @debug.Debug::{to_repr}

///|
pub extend WireSyncStatusItem with ToJson::{to_json}

///|
pub extend WireSyncStatusItem with @json.FromJson::{from_json}

///|
pub extend IntentSyncStatusRequest with Eq::{not_equal, equal}

///|
pub extend IntentSyncStatusRequest with @debug.Debug::{to_repr}

///|
pub extend IntentSyncStatusRequest with ToJson::{to_json}

///|
pub extend IntentSyncStatusRequest with @json.FromJson::{from_json}

///|
pub extend IntentSyncStatusReply with Eq::{not_equal, equal}

///|
pub extend IntentSyncStatusReply with @debug.Debug::{to_repr}

///|
pub extend IntentSyncStatusReply with ToJson::{to_json}

///|
pub extend IntentSyncStatusReply with @json.FromJson::{from_json}

///|
pub extend AdoptIntentRequest with Eq::{not_equal, equal}

///|
pub extend AdoptIntentRequest with @debug.Debug::{to_repr}

///|
pub extend AdoptIntentRequest with ToJson::{to_json}

///|
pub extend AdoptIntentRequest with @json.FromJson::{from_json}

///|
pub extend AdoptIntentReply with Eq::{not_equal, equal}

///|
pub extend AdoptIntentReply with @debug.Debug::{to_repr}

///|
pub extend AdoptIntentReply with ToJson::{to_json}

///|
pub extend AdoptIntentReply with @json.FromJson::{from_json}

///|
pub extend MaterializeIntentRequest with Eq::{not_equal, equal}

///|
pub extend MaterializeIntentRequest with @debug.Debug::{to_repr}

///|
pub extend MaterializeIntentRequest with ToJson::{to_json}

///|
pub extend MaterializeIntentRequest with @json.FromJson::{from_json}

///|
pub extend MaterializeIntentReply with Eq::{not_equal, equal}

///|
pub extend MaterializeIntentReply with @debug.Debug::{to_repr}

///|
pub extend MaterializeIntentReply with ToJson::{to_json}

///|
pub extend MaterializeIntentReply with @json.FromJson::{from_json}

///|
pub extend PlanIntentReconcileRequest with Eq::{not_equal, equal}

///|
pub extend PlanIntentReconcileRequest with @debug.Debug::{to_repr}

///|
pub extend PlanIntentReconcileRequest with ToJson::{to_json}

///|
pub extend PlanIntentReconcileRequest with @json.FromJson::{from_json}

///|
pub extend IntentReconcileDraftReply with Eq::{not_equal, equal}

///|
pub extend IntentReconcileDraftReply with @debug.Debug::{to_repr}

///|
pub extend IntentReconcileDraftReply with ToJson::{to_json}

///|
pub extend IntentReconcileDraftReply with @json.FromJson::{from_json}

///|
pub extend ApplyIntentReconcileRequest with Eq::{not_equal, equal}

///|
pub extend ApplyIntentReconcileRequest with @debug.Debug::{to_repr}

///|
pub extend ApplyIntentReconcileRequest with ToJson::{to_json}

///|
pub extend ApplyIntentReconcileRequest with @json.FromJson::{from_json}

///|
pub extend ApplyIntentReconcileReply with Eq::{not_equal, equal}

///|
pub extend ApplyIntentReconcileReply with @debug.Debug::{to_repr}

///|
pub extend ApplyIntentReconcileReply with ToJson::{to_json}

///|
pub extend ApplyIntentReconcileReply with @json.FromJson::{from_json}
