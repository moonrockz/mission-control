// Pure server-core support for product-to-framework intent synchronization:
// durable outside-Git JSONL link index codec, per-workspace read/write access
// policy, active `refine -> deliver` `ready` workflow exit gate evaluation,
// canonical sorted workspace lock key ordering, sync adapter registry, and
// domain <-> wire DTO mapping (SYNC-2, SYNC-3, SRV-1). Zero-I/O, four-target.

///|
/// Permission checked on a workspace before acquiring locks or accessing disk.
#derive(Eq, Debug)
pub(all) enum WorkspacePermission {
  Read
  Write
}

///|
pub extend WorkspacePermission with Eq::{equal, not_equal}

///|
pub extend WorkspacePermission with @debug.Debug::{to_repr}

///|
pub fn WorkspacePermission::as_str(self : WorkspacePermission) -> String {
  match self {
    Read => "read"
    Write => "write"
  }
}

///|
/// Result of checking a workspace against `WorkspaceAccessPolicy`.
#derive(Eq, Debug)
pub(all) enum WorkspaceAccessDecision {
  Allowed
  Denied(
    workspace~ : String,
    permission~ : WorkspacePermission,
    reason~ : String,
  )
}

///|
pub extend WorkspaceAccessDecision with Eq::{equal, not_equal}

///|
pub extend WorkspaceAccessDecision with @debug.Debug::{to_repr}

///|
/// Pure per-workspace read/write authorization policy evaluated before locking
/// or touching disk during intent sync operations.
#derive(Eq, Debug)
pub struct WorkspaceAccessPolicy {
  priv denied_reads : ReadOnlyArray[String]
  priv denied_writes : ReadOnlyArray[String]
}

///|
pub extend WorkspaceAccessPolicy with Eq::{equal, not_equal}

///|
pub extend WorkspaceAccessPolicy with @debug.Debug::{to_repr}

///|
/// Default policy permitting registered workspaces for read and write.
pub fn WorkspaceAccessPolicy::allow_all() -> WorkspaceAccessPolicy {
  { denied_reads: [], denied_writes: [], }
}

///|
/// Constructs a `WorkspaceAccessPolicy` with explicit workspace read/write
/// denials (matching workspace URN, display name, or canonical path key).
pub fn WorkspaceAccessPolicy::WorkspaceAccessPolicy(
  denied_reads~ : Array[String] = [],
  denied_writes~ : Array[String] = [],
) -> WorkspaceAccessPolicy {
  {
    denied_reads: ReadOnlyArray::from_array(denied_reads),
    denied_writes: ReadOnlyArray::from_array(denied_writes),
  }
}

///|
/// Checks whether `permission` is allowed for any identifier in `identifiers`
/// (workspace URN, display name, or canonical path).
pub fn WorkspaceAccessPolicy::check(
  self : WorkspaceAccessPolicy,
  display_workspace : String,
  identifiers : ArrayView[String],
  permission : WorkspacePermission,
) -> WorkspaceAccessDecision {
  let denied = match permission {
    Read => self.denied_reads
    Write => self.denied_writes
  }
  for id in identifiers {
    if denied.contains(id) {
      return Denied(
        workspace=display_workspace,
        permission~,
        reason="Caller lacks \{permission.as_str()} permission on workspace '\{display_workspace}'.",
      )
    }
  }
  Allowed
}

///|
/// Raised when reading or parsing the durable outside-Git sync link index fails.
/// Only a genuinely absent (`ENOENT`) index file may be treated as empty; an
/// unreadable or corrupt index MUST fail closed without overwriting.
#derive(Eq, Debug)
pub(all) suberror SyncLinkIndexError {
  LinkIndexUnreadable(path~ : String, reason~ : String)
  LinkIndexCorrupt(path~ : String, line~ : Int32, reason~ : String)
}

///|
pub extend SyncLinkIndexError with Eq::{equal, not_equal}

///|
pub extend SyncLinkIndexError with @debug.Debug::{to_repr}

///|
pub fn SyncLinkIndexError::message(self : SyncLinkIndexError) -> String {
  match self {
    LinkIndexUnreadable(path~, reason~) =>
      "Intent sync link index '\{path}' is unreadable: \{reason}"
    LinkIndexCorrupt(path~, line~, reason~) =>
      "Intent sync link index '\{path}' is corrupt at line \{line}: \{reason}"
  }
}

///|
/// One entry in the durable outside-Git sync link index, explicitly bound to
/// its owning `product_workspace` alongside `SyncLink`.
#derive(Eq, Debug)
pub struct IndexedSyncLink {
  priv product_workspace : @intent.WorkspaceKey
  priv link : @intent.SyncLink
}

///|
pub extend IndexedSyncLink with Eq::{equal, not_equal}

///|
pub extend IndexedSyncLink with @debug.Debug::{to_repr}

///|
pub fn IndexedSyncLink::IndexedSyncLink(
  product_workspace~ : @intent.WorkspaceKey,
  link~ : @intent.SyncLink,
) -> IndexedSyncLink {
  { product_workspace, link, }
}

///|
pub fn IndexedSyncLink::product_workspace(
  self : IndexedSyncLink,
) -> @intent.WorkspaceKey {
  self.product_workspace
}

///|
pub fn IndexedSyncLink::link(self : IndexedSyncLink) -> @intent.SyncLink {
  self.link
}

///|
/// Durable outside-Git sync link index stored as JSONL in local instance state.
#derive(Eq, Debug)
pub struct SyncLinkIndex {
  priv entries : ReadOnlyArray[IndexedSyncLink]
}

///|
pub extend SyncLinkIndex with Eq::{equal, not_equal}

///|
pub extend SyncLinkIndex with @debug.Debug::{to_repr}

///|
pub fn SyncLinkIndex::empty() -> SyncLinkIndex {
  { entries: [], }
}

///|
pub fn SyncLinkIndex::entries(
  self : SyncLinkIndex,
) -> ReadOnlyArray[IndexedSyncLink] {
  self.entries
}

///|
/// Returns only the index entries belonging to `product_workspace`.
pub fn SyncLinkIndex::entries_for_product_workspace(
  self : SyncLinkIndex,
  product_workspace : @intent.WorkspaceKey,
) -> Array[IndexedSyncLink] {
  self.entries
  .iter()
  .filter(e => e.product_workspace == product_workspace)
  .collect()
}

///|
fn indexed_sync_link_to_json(entry : IndexedSyncLink) -> Json {
  let link = entry.link
  Json::object({
    "product_workspace": Json::string(entry.product_workspace.as_str()),
    "product_urn": Json::string(link.product_urn().as_str()),
    "intent_id": Json::string(link.intent_id().as_str()),
    "product_path": Json::string(link.product_path().as_str()),
    "framework": Json::string(link.framework().as_str()),
    "target_workspace": Json::string(link.target_workspace().as_str()),
    "origin_path": Json::string(link.origin_path().as_str()),
    "product_fingerprint": Json::string(link.product_fingerprint().as_str()),
    "framework_fingerprint": Json::string(link.framework_fingerprint().as_str()),
  })
}

///|
fn indexed_sync_link_from_json(
  json : Json,
  path : String,
  line : Int32,
) -> IndexedSyncLink raise SyncLinkIndexError {
  guard json is Object(obj) else {
    raise LinkIndexCorrupt(path~, line~, reason="expected a JSON object")
  }
  fn req(k : String) -> String raise SyncLinkIndexError {
    match obj.get(k) {
      Some(String(s)) => s
      Some(_) =>
        raise LinkIndexCorrupt(
          path~,
          line~,
          reason="field '\{k}' must be a string",
        )
      None =>
        raise LinkIndexCorrupt(
          path~,
          line~,
          reason="missing required field '\{k}'",
        )
    }
  }
  let pw_raw = req("product_workspace")
  let u = req("product_urn")
  let id = req("intent_id")
  let pp = req("product_path")
  let fw = req("framework")
  let tw = req("target_workspace")
  let op = req("origin_path")
  let pfp = req("product_fingerprint")
  let ffp = req("framework_fingerprint")
  let product_workspace = @intent.WorkspaceKey(pw_raw) catch {
    err => raise LinkIndexCorrupt(path~, line~, reason=@debug.to_string(err))
  }
  let product_urn = @intent.ProductUrn(u) catch {
    err => raise LinkIndexCorrupt(path~, line~, reason=@debug.to_string(err))
  }
  let intent_id = @intent.IntentKey(id) catch {
    err => raise LinkIndexCorrupt(path~, line~, reason=@debug.to_string(err))
  }
  let product_path = @intent.DocumentPath(pp) catch {
    err =>
      raise LinkIndexCorrupt(
        path~,
        line~,
        reason="invalid product_path: \{@debug.to_string(err)}",
      )
  }
  let framework = @intent.AdapterId(fw) catch {
    err =>
      raise LinkIndexCorrupt(
        path~,
        line~,
        reason="invalid framework: \{@debug.to_string(err)}",
      )
  }
  let target_workspace = @intent.WorkspaceKey(tw) catch {
    err => raise LinkIndexCorrupt(path~, line~, reason=@debug.to_string(err))
  }
  let origin_path = @intent.DocumentPath(op) catch {
    err =>
      raise LinkIndexCorrupt(
        path~,
        line~,
        reason="invalid origin_path: \{@debug.to_string(err)}",
      )
  }
  let product_fingerprint = @intent.SemanticFingerprint(pfp) catch {
    err => raise LinkIndexCorrupt(path~, line~, reason=@debug.to_string(err))
  }
  let framework_fingerprint = @intent.SemanticFingerprint(ffp) catch {
    err => raise LinkIndexCorrupt(path~, line~, reason=@debug.to_string(err))
  }
  {
    product_workspace,
    link: @intent.SyncLink(
      product_urn~,
      intent_id~,
      product_path~,
      framework~,
      target_workspace~,
      origin_path~,
      product_fingerprint~,
      framework_fingerprint~,
    ),
  }
}

///|
/// Parses a `SyncLinkIndex` strictly from UTF-8 JSONL lines. Fails closed with
/// `LinkIndexCorrupt` on any malformed line or invalid field.
pub fn SyncLinkIndex::parse_jsonl(
  text : String,
  path~ : String = "intent-sync-links.jsonl",
) -> SyncLinkIndex raise SyncLinkIndexError {
  let out : Array[IndexedSyncLink] = []
  let mut line_no = 0
  for raw_line in @intent.normalize_lf(text).split("\n") {
    line_no += 1
    let line = raw_line.trim().to_owned()
    if line.is_empty() {
      continue
    }
    let parsed = @json.parse(line) catch {
      err =>
        raise LinkIndexCorrupt(
          path~,
          line=line_no,
          reason="invalid JSON: \{@debug.to_string(err)}",
        )
    }
    out.push(indexed_sync_link_from_json(parsed, path, line_no))
  }
  { entries: ReadOnlyArray::from_array(out), }
}

///|
/// Serializes a `SyncLinkIndex` to deterministic sorted LF-terminated JSONL.
pub fn SyncLinkIndex::to_jsonl(self : SyncLinkIndex) -> String {
  let sorted = self.entries.iter().collect()
  sorted.sort_by((a, b) => {
    let pw = a.product_workspace.compare(b.product_workspace)
    if pw != 0 {
      return pw
    }
    let u = a.link.product_urn().compare(b.link.product_urn())
    if u != 0 {
      return u
    }
    let i = a.link.intent_id().compare(b.link.intent_id())
    if i != 0 {
      return i
    }
    a.link.framework().compare(b.link.framework())
  })
  let lines = sorted.map(e => indexed_sync_link_to_json(e).stringify())
  if lines.is_empty() {
    ""
  } else {
    lines.join("\n") + "\n"
  }
}

///|
/// Inserts or updates a link in the index scoped by `product_workspace`,
/// matching by `(product_workspace, product_urn, intent_id, framework)` or
/// framework target `(target_workspace, framework, origin_path)` so renames
/// heal cleanly without leaking across product workspaces.
pub fn SyncLinkIndex::upsert(
  self : SyncLinkIndex,
  product_workspace~ : @intent.WorkspaceKey,
  link : @intent.SyncLink,
) -> SyncLinkIndex {
  let entry : IndexedSyncLink = { product_workspace, link, }
  let next : Array[IndexedSyncLink] = []
  let mut replaced = false
  for existing in self.entries {
    let same_identity = existing.product_workspace == product_workspace &&
      existing.link.product_urn() == link.product_urn() &&
      existing.link.intent_id() == link.intent_id() &&
      existing.link.framework() == link.framework()
    let same_origin = existing.link.target_workspace() ==
      link.target_workspace() &&
      existing.link.framework() == link.framework() &&
      existing.link.origin_path() == link.origin_path()
    if same_identity || same_origin {
      if !replaced {
        next.push(entry)
        replaced = true
      }
    } else {
      next.push(existing)
    }
  }
  if !replaced {
    next.push(entry)
  }
  { entries: ReadOnlyArray::from_array(next), }
}

///|
/// Finds an entry targeting `(target_workspace, framework, origin_path)`.
pub fn SyncLinkIndex::find_by_framework_origin(
  self : SyncLinkIndex,
  target_workspace~ : @intent.WorkspaceKey,
  framework~ : @intent.AdapterId,
  origin_path~ : @intent.DocumentPath,
) -> IndexedSyncLink? {
  for entry in self.entries {
    if entry.link.target_workspace() == target_workspace &&
      entry.link.framework() == framework &&
      entry.link.origin_path() == origin_path {
      return Some(entry)
    }
  }
  None
}

///|
/// Finds an entry within `product_workspace` by portable identity
/// `(product_urn, intent_id)`.
pub fn SyncLinkIndex::find_by_portable_identity(
  self : SyncLinkIndex,
  product_workspace~ : @intent.WorkspaceKey,
  product_urn~ : @intent.ProductUrn,
  intent_id~ : @intent.IntentKey,
) -> IndexedSyncLink? {
  for entry in self.entries {
    if entry.product_workspace == product_workspace &&
      entry.link.product_urn() == product_urn &&
      entry.link.intent_id() == intent_id {
      return Some(entry)
    }
  }
  None
}

///|
/// Finds an entry within `product_workspace` by its recorded `product_path`.
pub fn SyncLinkIndex::find_by_product_path(
  self : SyncLinkIndex,
  product_workspace~ : @intent.WorkspaceKey,
  product_path : @intent.DocumentPath,
) -> IndexedSyncLink? {
  for entry in self.entries {
    if entry.product_workspace == product_workspace &&
      entry.link.product_path() == product_path {
      return Some(entry)
    }
  }
  None
}

///|
/// Deduplicates and canonically sorts workspace lock keys so multi-workspace
/// sync operations always acquire locks in one deterministic global order.
pub fn sorted_workspace_lock_keys(keys : ArrayView[String]) -> Array[String] {
  let unique : Array[String] = []
  for k in keys {
    if !unique.contains(k) {
      unique.push(k)
    }
  }
  unique.sort_by((a, b) => a.lexical_compare(b))
  unique
}

///|
/// Outcome of evaluating Change 1's active `refine -> deliver` `ready` exit
/// gate when materializing a product intent document.
#derive(Eq, Debug)
pub(all) enum ReadyGateCheck {
  /// No active workflow pack declares a `refine -> deliver` `ready` exit gate.
  GateNotActive
  /// An active `refine -> deliver` `ready` exit gate is satisfied.
  GateSatisfied
  /// An active `refine -> deliver` `ready` exit gate has missing required
  /// artifacts.
  GateUnsatisfied(missing_kinds~ : ReadOnlyArray[String], reason~ : String)
}

///|
pub extend ReadyGateCheck with Eq::{equal, not_equal}

///|
pub extend ReadyGateCheck with @debug.Debug::{to_repr}

///|
/// True when `workflow` declares an active `refine -> deliver` transition
/// guarded by the `ready` exit gate with an enabled `refine` stage.
pub fn has_active_ready_exit_gate(workflow : WorkspaceWorkflow) -> Bool {
  let effective = workflow.effective
  let mut has_ready_gate = false
  for tr in effective.transitions {
    if tr.from.to_string() == "refine" && tr.to.to_string() == "deliver" {
      if tr.gate is Some(g) && g.to_string() == "ready" {
        has_ready_gate = true
        break
      }
    }
  }
  if !has_ready_gate {
    return false
  }
  let refine_stage_id = @workflows.StageId::StageId("refine") catch {
    _ => return false
  }
  match effective.stage(refine_stage_id) {
    Some(stage) => stage.enabled
    None => false
  }
}

///|
/// Returns the non-waived artifact kinds produced by `refine` for a workflow
/// with an active `refine -> deliver` `ready` exit gate.
pub fn ready_gate_required_kinds(
  workflow : WorkspaceWorkflow,
) -> Array[@workflows.ArtifactKind] {
  let refine_stage_id = @workflows.StageId::StageId("refine") catch {
    _ => return []
  }
  guard workflow.effective.stage(refine_stage_id) is Some(refine_stage) &&
    refine_stage.enabled else {
    return []
  }
  let out : Array[@workflows.ArtifactKind] = []
  for entry in refine_stage.produces {
    if !entry.waived {
      out.push(entry.kind)
    }
  }
  out
}

///|
/// Maps a real OKF document frontmatter `type:` label to its canonical
/// workflow `ArtifactKind`, if any.
pub fn artifact_kind_of_document_type(
  doc_type : String,
) -> @workflows.ArtifactKind? {
  let normalized = doc_type.trim().to_owned().to_lower()
  let kind_name : String? = match normalized {
    "proposal" | "product proposal" | "change proposal" => Some("proposal")
    "design" | "architecture design" | "technical design" | "hld" | "lld" =>
      Some("design")
    "requirements specification"
    | "requirements-specification"
    | "specification"
    | "spec"
    | "requirements" => Some("requirements-specification")
    "task list" | "task-list" | "tasks" | "implementation plan" | "plan" =>
      Some("task-list")
    "review verdict"
    | "review-verdict"
    | "review"
    | "adversarial review"
    | "edge audit" => Some("review-verdict")
    "security sign-off" | "security-sign-off" => Some("security-sign-off")
    "approval" => Some("approval")
    "owner approval" | "owner-approval" => Some("owner-approval")
    "documentation" | "docs" => Some("documentation")
    "issue" => Some("issue")
    "test" => Some("test")
    "check result" | "check-result" => Some("check-result")
    _ => None
  }
  match kind_name {
    Some(name) =>
      Some(@workflows.ArtifactKind::ArtifactKind(name)) catch {
        _ => None
      }
    None => None
  }
}

///|
fn resolve_bundle_relative_target(
  from_bundle_path : String,
  raw_target : String,
) -> String? {
  let clean_target = raw_target.trim().to_owned()
  if clean_target.is_empty() ||
    clean_target.contains("://") ||
    clean_target.has_prefix("mailto:") ||
    clean_target.has_prefix("#") {
    return None
  }
  let base_parts : Array[String] = if clean_target.has_prefix("/") {
    []
  } else {
    let segs = from_bundle_path
      .split("/")
      .map(s => s.to_owned())
      .filter(s => !s.is_empty())
      .collect()
    if !segs.is_empty() {
      ignore(segs.pop())
    }
    segs
  }
  for part in clean_target.split("/") {
    let seg = part.to_owned()
    if seg.is_empty() || seg == "." {
      continue
    } else if seg == ".." {
      if base_parts.is_empty() {
        return None
      }
      ignore(base_parts.pop())
    } else {
      base_parts.push(seg)
    }
  }
  if base_parts.is_empty() {
    None
  } else {
    Some("/" + base_parts.join("/"))
  }
}

///|
/// Builds real `@workflows.ArtifactFact`s from an OKF `Bundle` for one product
/// intent work item. Only real documents present in `bundle` that are linked
/// with `product_doc_path` (either linked from the product intent document,
/// linking to it, or declaring `work_item`/`for`/`intent_id` matching
/// `intent_id`) produce facts. Self-declared `x-ready-artifacts` frontmatter
/// strings are intentionally ignored.
pub fn bundle_document_artifact_facts(
  bundle : @okf.Bundle,
  product_doc_path : String,
  work_item~ : @rdf.Iri,
  intent_id~ : String,
  subject_iri~ : (String) -> @rdf.Iri,
  observed~ : @okf.Instant,
) -> Array[@workflows.ArtifactFact] {
  let facts : Array[@workflows.ArtifactFact] = []
  let product_bundle_path = if product_doc_path.has_prefix("/") {
    product_doc_path
  } else {
    "/" + product_doc_path
  }
  // Collect outgoing link targets from the product intent document itself.
  let linked_from_product : Map[String, Bool] = Map([])
  for doc in bundle.documents() {
    if doc.path().to_string() == product_bundle_path ||
      doc.store_path().to_string() == product_doc_path {
      for link in doc.links() {
        if resolve_bundle_relative_target(
            doc.path().to_string(),
            link.path_part(),
          )
          is Some(resolved) {
          linked_from_product[resolved] = true
        }
      }
      break
    }
  }
  for doc in bundle.documents() {
    let doc_bp = doc.path().to_string()
    let doc_sp = doc.store_path().to_string()
    if doc_bp == product_bundle_path || doc_sp == product_doc_path {
      continue
    }
    let meta = doc.metadata()
    let explicit_match = match meta.text("work_item") {
      Some(v) => v == intent_id || v == work_item.as_str()
      None =>
        match meta.text("for") {
          Some(v) => v == intent_id || v == work_item.as_str()
          None =>
            match meta.text("intent_id") {
              Some(v) => v == intent_id
              None => false
            }
        }
    }
    let mut links_to_product = false
    for link in doc.links() {
      if resolve_bundle_relative_target(doc_bp, link.path_part())
        is Some(resolved) &&
        resolved == product_bundle_path {
        links_to_product = true
        break
      }
    }
    let associated = linked_from_product.contains(doc_bp) ||
      links_to_product ||
      explicit_match
    if !associated {
      continue
    }
    guard doc.concept_type() is Some(ct) else { continue }
    guard artifact_kind_of_document_type(ct.to_string()) is Some(kind) else {
      continue
    }
    let producer : @workflows.Producer? = match meta.text("producer") {
      Some(raw) => Some(@workflows.Producer::Producer(raw)) catch { _ => None }
      None =>
        match meta.text("by") {
          Some(raw) =>
            Some(@workflows.Producer::Producer(raw)) catch {
              _ => None
            }
          None => None
        }
    }
    let fact : @workflows.ArtifactFact? = match producer {
      Some(p) =>
        Some(
          @workflows.ArtifactFact::ArtifactFact(
            artifact=subject_iri(doc_sp),
            kind~,
            work_item~,
            producer=p,
            origin=BuiltIn,
            observed~,
          ),
        ) catch {
          _ => None
        }
      None =>
        Some(
          @workflows.ArtifactFact::ArtifactFact(
            artifact=subject_iri(doc_sp),
            kind~,
            work_item~,
            origin=BuiltIn,
            observed~,
          ),
        ) catch {
          _ => None
        }
    }
    if fact is Some(f) {
      facts.push(f)
    }
  }
  facts
}

///|
fn artifact_kind_short_name(kind : @workflows.ArtifactKind) -> String {
  let iri = kind.to_string()
  match iri.rev_find("#") {
    Some(idx) => iri[idx + 1:].to_owned()
    None =>
      match iri.rev_find("/") {
        Some(idx) => iri[idx + 1:].to_owned()
        None => iri
      }
  }
}

///|
/// Evaluates Change 1's active `refine -> deliver` `ready` exit gate using
/// `@workflows.EffectiveWorkflow::evaluate` over real workspace/bundle
/// `@workflows.ArtifactFact`s. Fails closed if the workflow configuration has
/// validation problems or if any non-waived `refine.produces` artifact is
/// `Missing`, `Stale`, or `NotTracked`.
pub fn evaluate_ready_exit_gate(
  workflow : WorkspaceWorkflow,
  work_item~ : @rdf.Iri,
  facts~ : ArrayView[@workflows.ArtifactFact],
  time~ : @okf.Instant,
) -> ReadyGateCheck {
  if !has_active_ready_exit_gate(workflow) {
    return GateNotActive
  }
  if !workflow.file_problems.is_empty() {
    return GateUnsatisfied(
      missing_kinds=[],
      reason="Active workflow '\{workflow.effective.name.to_string()}' refine -> deliver ready exit gate cannot be evaluated because the workflow configuration has validation problems.",
    )
  }
  let refine_stage_id = @workflows.StageId::StageId("refine") catch {
    _ => return GateNotActive
  }
  let tracked = ready_gate_required_kinds(workflow)
  let evaluation = workflow.effective.evaluate(
    refine_stage_id,
    work_item~,
    facts~,
    tracked=tracked[:],
    time~,
  )
  match evaluation {
    StageNotInWorkflow => GateNotActive
    Evaluated(statuses) => {
      let missing : Array[String] = []
      for entry in statuses.produces {
        match entry.status {
          Present => ()
          Missing | Stale | NotTracked => {
            let base = artifact_kind_short_name(entry.kind)
            match entry.detail {
              Some(ProducerExpected(p)) =>
                missing.push("\{base} (expected producer \{p.to_string()})")
              None => missing.push(base)
            }
          }
        }
      }
      if missing.is_empty() {
        GateSatisfied
      } else {
        let joined = missing.join(", ")
        GateUnsatisfied(
          missing_kinds=ReadOnlyArray::from_array(missing),
          reason="Active workflow '\{workflow.effective.name.to_string()}' refine -> deliver ready exit gate is unsatisfied; missing required artifact(s): \{joined}.",
        )
      }
    }
  }
}

///|
fn fallback_artifact_iri(path : String) -> @rdf.Iri {
  let clean = path.replace_all(old=" ", new="%20")
  @rdf.Iri::Iri("urn:mc:file:\{clean}") catch {
    _ => @rdf.Iri::rdf_type()
  }
}

///|
/// Evaluates Change 1's active `refine -> deliver` `ready` exit gate for a
/// product intent item using ONLY real workspace/bundle artifacts:
/// 1. Real OKF documents in `bundle` linked with `product_doc_path` or
///    declaring `work_item`/`for`/`intent_id` matching `intent_id`.
/// 2. Real live workspace intent packet documents (`live_items`) matching
///    `intent_id`.
/// Self-declared frontmatter lists such as `x-ready-artifacts` are ignored.
pub fn evaluate_ready_exit_gate_for_bundle(
  workflow : WorkspaceWorkflow,
  bundle : @okf.Bundle?,
  product_doc_path : String,
  product_urn : @intent.ProductUrn,
  intent_id : @intent.IntentKey,
  live_items : ArrayView[@app.WireIntentItem],
  observed~ : @okf.Instant,
) -> ReadyGateCheck {
  if !has_active_ready_exit_gate(workflow) {
    return GateNotActive
  }
  if !workflow.file_problems.is_empty() {
    return GateUnsatisfied(
      missing_kinds=[],
      reason="Active workflow '\{workflow.effective.name.to_string()}' refine -> deliver ready exit gate cannot be evaluated because the workflow configuration has validation problems.",
    )
  }
  let work_item_str = "\{product_urn.as_str()}/\{intent_id.as_str()}"
  let work_item = @rdf.Iri::Iri(work_item_str) catch {
    _ =>
      return GateUnsatisfied(
        missing_kinds=[],
        reason="Active workflow ready exit gate cannot be evaluated: invalid work item IRI '\{work_item_str}'.",
      )
  }
  let facts : Array[@workflows.ArtifactFact] = []
  if bundle is Some(b) {
    let bundle_facts = bundle_document_artifact_facts(
      b,
      product_doc_path,
      work_item~,
      intent_id=intent_id.as_str(),
      subject_iri=fallback_artifact_iri,
      observed~,
    )
    for f in bundle_facts {
      facts.push(f)
    }
  }
  // Also include real live workspace intent packet documents belonging to this
  // intent item (matching `intent_id` by title/id suffix).
  for item in live_items {
    let matches_item = item.id == intent_id.as_str() ||
      item.id.has_suffix(":" + intent_id.as_str()) ||
      item.id.has_suffix("/" + intent_id.as_str())
    if !matches_item {
      continue
    }
    for
      pf in packet_artifact_facts(
        item,
        subject_iri=fallback_artifact_iri,
        observed~,
      ) {
      let rebound : @workflows.ArtifactFact? = Some(
        @workflows.ArtifactFact::ArtifactFact(
          artifact=pf.fact.artifact,
          kind=pf.fact.kind,
          work_item~,
          origin=pf.fact.origin,
          observed=pf.fact.observed,
        ),
      ) catch {
        _ => None
      }
      if rebound is Some(rf) {
        facts.push(rf)
      }
    }
  }
  evaluate_ready_exit_gate(workflow, work_item~, facts=facts[:], time=observed)
}

///|
/// Resolves a built-in `IntentSyncAdapter` by `AdapterId`.
pub fn sync_adapter_for(
  framework : @intent.AdapterId,
  platform~ : Platform = Windows,
  superpowers_options~ : SuperpowersAdapterOptions = SuperpowersAdapterOptions::default(),
) -> &@intent.IntentSyncAdapter raise @intent.IntentSyncError {
  if framework == @intent.AdapterId::openspec() {
    OpenSpecSyncAdapter(platform~) as &@intent.IntentSyncAdapter
  } else if framework == @intent.AdapterId::superpowers() {
    SuperpowersSyncAdapter(options=superpowers_options, platform~)
    as &@intent.IntentSyncAdapter
  } else {
    raise @intent.IntentSyncError::UnsupportedFramework(
      framework=framework.as_str(),
    )
  }
}

///|
pub fn sync_link_to_wire(link : @intent.SyncLink) -> @app.WireSyncLink {
  let fw = @app.AdapterId(link.framework().as_str()) catch {
    _ => @app.AdapterId::openspec()
  }
  {
    product_urn: link.product_urn().as_str(),
    intent_id: link.intent_id().as_str(),
    product_path: link.product_path().as_str(),
    portable_uri: link.portable_uri().as_str(),
    framework: fw,
    target_workspace: link.target_workspace().as_str(),
    origin_path: link.origin_path().as_str(),
    product_fingerprint: link.product_fingerprint().as_str(),
    framework_fingerprint: link.framework_fingerprint().as_str(),
  }
}

///|
pub fn drift_state_to_wire(drift : @intent.DriftState) -> @app.WireDriftState {
  match drift {
    InSync => InSync
    ProductChanged => ProductChanged
    FrameworkChanged => FrameworkChanged
    BothChanged => BothChanged
    MissingProduct => MissingProduct
    MissingFramework => MissingFramework
    PeerWorkspaceUnavailable(uri~, reason~) =>
      PeerWorkspaceUnavailable(uri=uri.as_str(), reason~)
  }
}

///|
pub fn conflict_section_to_wire(
  section : @intent.ConflictSection,
) -> @app.WireSyncConflictKind {
  match section {
    Purpose => Purpose
    Scope => Scope
    Requirements => Requirements
  }
}

///|
pub fn conflict_section_from_wire(
  section : @app.WireSyncConflictKind,
) -> @intent.ConflictSection {
  match section {
    Purpose => Purpose
    Scope => Scope
    Requirements => Requirements
  }
}

///|
pub fn conflict_resolution_to_wire(
  res : @intent.ConflictResolution,
) -> @app.WireConflictResolution {
  match res {
    KeepProductScope => KeepProductScope
    KeepFramework => KeepFramework
    ManualMergedDraft(text) => ManualMergedDraft(text)
  }
}

///|
pub fn conflict_resolution_from_wire(
  res : @app.WireConflictResolution,
) -> @intent.ConflictResolution {
  match res {
    KeepProductScope => KeepProductScope
    KeepFramework => KeepFramework
    ManualMergedDraft(text) => ManualMergedDraft(text)
  }
}

///|
pub fn sync_conflict_to_wire(c : @intent.SyncConflict) -> @app.WireSyncConflict {
  {
    section: conflict_section_to_wire(c.section()),
    summary: c.summary(),
    product_excerpt: c.product_excerpt(),
    framework_excerpt: c.framework_excerpt(),
  }
}

///|
pub fn conflict_decision_to_wire(
  d : @intent.ConflictDecision,
) -> @app.WireConflictDecision {
  {
    section: conflict_section_to_wire(d.section()),
    resolution: conflict_resolution_to_wire(d.resolution()),
  }
}

///|
pub fn conflict_decision_from_wire(
  d : @app.WireConflictDecision,
) -> @intent.ConflictDecision {
  @intent.ConflictDecision(
    section=conflict_section_from_wire(d.section),
    resolution=conflict_resolution_from_wire(d.resolution),
  )
}

///|
pub fn workspace_role_to_wire(
  role : @intent.SyncWorkspaceRole,
) -> @app.WireSyncWorkspaceRole {
  match role {
    ProductWorkspace => ProductWorkspace
    FrameworkWorkspace => FrameworkWorkspace
  }
}

///|
pub fn planned_write_kind_to_wire(
  kind : @intent.PlannedWriteKind,
) -> @app.WirePlannedWriteKind {
  match kind {
    CreateFile => CreateFile
    UpdateFile => UpdateFile
  }
}

///|
pub fn planned_write_to_wire(
  w : @intent.PlannedFileWrite,
) -> @app.WirePlannedFileWrite {
  {
    workspace_role: workspace_role_to_wire(w.workspace_role()),
    path: w.path().as_str(),
    write_kind: planned_write_kind_to_wire(w.kind()),
    content: w.content(),
  }
}

///|
pub fn expected_token_to_wire(
  t : @intent.ExpectedFileToken,
) -> @app.WireExpectedFileToken {
  {
    workspace_role: workspace_role_to_wire(t.workspace_role()),
    path: t.path().as_str(),
    expected_digest: t.expected_digest().map(d => d.as_str()),
  }
}

///|
/// Computes a combined exact-byte summary digest for a set of framework files
/// so CLI callers can pass a single `--expected-framework-digest` token that
/// changes whenever ANY framework file's raw unnormalized bytes change
/// (including CRLF/LF-only edits).
pub fn combined_framework_exact_digest(
  digests : ArrayView[(@intent.DocumentPath, @intent.ExactByteDigest)],
) -> @intent.ExactByteDigest? {
  if digests.is_empty() {
    return None
  }
  let sorted = digests.iter().collect()
  sorted.sort_by((a, b) => a.0.compare(b.0))
  if sorted.length() == 1 {
    return Some(sorted[0].1)
  }
  let sb = StringBuilder()
  for pair in sorted {
    sb.write_string(pair.0.as_str())
    sb.write_char('=')
    sb.write_string(pair.1.as_str())
    sb.write_char('\n')
  }
  Some(@intent.ExactByteDigest::of_utf8(sb.to_string()))
}
