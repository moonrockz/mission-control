// Core pure domain types for product-to-framework intent synchronization:
// sync links, drift classification, conflicts, resolutions, planned writes,
// expected exact-byte tokens, canonical draft digest computation, and
// operation plans. Zero-I/O, four-target.

///|
/// Durable synchronization link recorded in product intent `x-intent-sync`
/// frontmatter and Mission Control's local sync link index.
#derive(Eq, Debug)
pub struct SyncLink {
  priv product_urn : ProductUrn
  priv intent_id : IntentKey
  priv product_path : DocumentPath
  priv framework : AdapterId
  priv target_workspace : WorkspaceKey
  priv origin_path : DocumentPath
  priv product_fingerprint : SemanticFingerprint
  priv framework_fingerprint : SemanticFingerprint
}

///|
pub extend SyncLink with Eq::{equal, not_equal}

///|
pub extend SyncLink with @debug.Debug::{to_repr}

///|
/// Constructs an immutable `SyncLink`.
pub fn SyncLink::SyncLink(
  product_urn~ : ProductUrn,
  intent_id~ : IntentKey,
  product_path~ : DocumentPath,
  framework~ : AdapterId,
  target_workspace~ : WorkspaceKey,
  origin_path~ : DocumentPath,
  product_fingerprint~ : SemanticFingerprint,
  framework_fingerprint~ : SemanticFingerprint,
) -> SyncLink {
  {
    product_urn,
    intent_id,
    product_path,
    framework,
    target_workspace,
    origin_path,
    product_fingerprint,
    framework_fingerprint,
  }
}

///|
pub fn SyncLink::product_urn(self : SyncLink) -> ProductUrn {
  self.product_urn
}

///|
pub fn SyncLink::intent_id(self : SyncLink) -> IntentKey {
  self.intent_id
}

///|
pub fn SyncLink::product_path(self : SyncLink) -> DocumentPath {
  self.product_path
}

///|
pub fn SyncLink::framework(self : SyncLink) -> AdapterId {
  self.framework
}

///|
pub fn SyncLink::target_workspace(self : SyncLink) -> WorkspaceKey {
  self.target_workspace
}

///|
pub fn SyncLink::origin_path(self : SyncLink) -> DocumentPath {
  self.origin_path
}

///|
pub fn SyncLink::product_fingerprint(self : SyncLink) -> SemanticFingerprint {
  self.product_fingerprint
}

///|
pub fn SyncLink::framework_fingerprint(self : SyncLink) -> SemanticFingerprint {
  self.framework_fingerprint
}

///|
/// Returns the canonical portable cross-workspace URI for this sync link.
pub fn SyncLink::portable_uri(self : SyncLink) -> PortableIntentUri {
  PortableIntentUri::build(
    product_urn=self.product_urn,
    intent_id=self.intent_id,
    path=self.product_path,
  )
}

///|
/// Returns a copy of this link with updated semantic fingerprints.
pub fn SyncLink::with_fingerprints(
  self : SyncLink,
  product_fingerprint~ : SemanticFingerprint,
  framework_fingerprint~ : SemanticFingerprint,
) -> SyncLink {
  { ..self, product_fingerprint, framework_fingerprint, }
}

///|
/// Returns a copy of this link with a relocated `product_path`.
pub fn SyncLink::with_product_path(
  self : SyncLink,
  product_path : DocumentPath,
) -> SyncLink {
  { ..self, product_path, }
}

///|
/// Drift classification comparing current semantic fingerprints against a
/// recorded `SyncLink`, plus degraded peer workspace availability.
#derive(Eq, Debug)
pub(all) enum DriftState {
  InSync
  ProductChanged
  FrameworkChanged
  BothChanged
  MissingProduct
  MissingFramework
  PeerWorkspaceUnavailable(uri~ : PortableIntentUri, reason~ : String)
}

///|
pub extend DriftState with Eq::{equal, not_equal}

///|
pub extend DriftState with @debug.Debug::{to_repr}

///|
/// Human-readable kebab-case label for `DriftState`.
pub fn DriftState::label(self : DriftState) -> String {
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
/// True when `--check` treats this drift state as a failure (anything other
/// than `InSync`).
pub fn DriftState::is_drifted_or_degraded(self : DriftState) -> Bool {
  !(self is InSync)
}

///|
/// Deterministically classifies drift from recorded vs live semantic
/// fingerprints across all six local/peer inspectable states.
pub fn classify_drift(
  recorded_product~ : SemanticFingerprint,
  recorded_framework~ : SemanticFingerprint,
  current_product~ : SemanticFingerprint?,
  current_framework~ : SemanticFingerprint?,
) -> DriftState {
  match (current_product, current_framework) {
    (None, _) => MissingProduct
    (_, None) => MissingFramework
    (Some(prod), Some(fw)) => {
      let prod_changed = prod != recorded_product
      let fw_changed = fw != recorded_framework
      match (prod_changed, fw_changed) {
        (false, false) => InSync
        (true, false) => ProductChanged
        (false, true) => FrameworkChanged
        (true, true) => BothChanged
      }
    }
  }
}

///|
/// Named document section affected by a `BothChanged` sync conflict.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum ConflictSection {
  Purpose
  Scope
  Requirements
}

///|
pub extend ConflictSection with Eq::{equal, not_equal}

///|
pub extend ConflictSection with Compare::{compare}

///|
pub extend ConflictSection with Hash::{hash_combine}

///|
pub extend ConflictSection with @debug.Debug::{to_repr}

///|
pub fn ConflictSection::as_str(self : ConflictSection) -> String {
  match self {
    Purpose => "Purpose"
    Scope => "Scope"
    Requirements => "Requirements"
  }
}

///|
/// Explicit conflict emitted when both product intent and framework artifacts
/// changed semantically after the recorded sync link.
#derive(Eq, Debug)
pub struct SyncConflict {
  priv section : ConflictSection
  priv summary : String
  priv product_excerpt : String
  priv framework_excerpt : String
}

///|
pub extend SyncConflict with Eq::{equal, not_equal}

///|
pub extend SyncConflict with @debug.Debug::{to_repr}

///|
/// Constructs an immutable `SyncConflict`. `summary`, `product_excerpt`, and
/// `framework_excerpt` hold free prose excerpts without character restrictions.
pub fn SyncConflict::SyncConflict(
  section~ : ConflictSection,
  summary~ : String,
  product_excerpt~ : String,
  framework_excerpt~ : String,
) -> SyncConflict {
  { section, summary, product_excerpt, framework_excerpt, }
}

///|
pub fn SyncConflict::section(self : SyncConflict) -> ConflictSection {
  self.section
}

///|
pub fn SyncConflict::summary(self : SyncConflict) -> String {
  self.summary
}

///|
pub fn SyncConflict::product_excerpt(self : SyncConflict) -> String {
  self.product_excerpt
}

///|
pub fn SyncConflict::framework_excerpt(self : SyncConflict) -> String {
  self.framework_excerpt
}

///|
/// Explicit human conflict resolution choice for a `SyncConflict`.
#derive(Eq, Debug)
pub(all) enum ConflictResolution {
  KeepProductScope
  KeepFramework
  ManualMergedDraft(String)
}

///|
pub extend ConflictResolution with Eq::{equal, not_equal}

///|
pub extend ConflictResolution with @debug.Debug::{to_repr}

///|
/// Pairs a `ConflictSection` with its explicit human `ConflictResolution`.
#derive(Eq, Debug)
pub struct ConflictDecision {
  priv section : ConflictSection
  priv resolution : ConflictResolution
}

///|
pub extend ConflictDecision with Eq::{equal, not_equal}

///|
pub extend ConflictDecision with @debug.Debug::{to_repr}

///|
pub fn ConflictDecision::ConflictDecision(
  section~ : ConflictSection,
  resolution~ : ConflictResolution,
) -> ConflictDecision {
  { section, resolution, }
}

///|
pub fn ConflictDecision::section(self : ConflictDecision) -> ConflictSection {
  self.section
}

///|
pub fn ConflictDecision::resolution(
  self : ConflictDecision,
) -> ConflictResolution {
  self.resolution
}

///|
/// Workspace side targeted by a planned file write or concurrency token.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum SyncWorkspaceRole {
  ProductWorkspace
  FrameworkWorkspace
}

///|
pub extend SyncWorkspaceRole with Eq::{equal, not_equal}

///|
pub extend SyncWorkspaceRole with Compare::{compare}

///|
pub extend SyncWorkspaceRole with Hash::{hash_combine}

///|
pub extend SyncWorkspaceRole with @debug.Debug::{to_repr}

///|
fn SyncWorkspaceRole::canonical_tag(self : SyncWorkspaceRole) -> String {
  match self {
    ProductWorkspace => "ProductWorkspace"
    FrameworkWorkspace => "FrameworkWorkspace"
  }
}

///|
/// Whether a planned file write must create a new file exclusively
/// (`CreateNew`) or replace an existing file atomically.
#derive(Eq, Compare, Debug)
pub(all) enum PlannedWriteKind {
  CreateFile
  UpdateFile
}

///|
pub extend PlannedWriteKind with Eq::{equal, not_equal}

///|
pub extend PlannedWriteKind with Compare::{compare}

///|
pub extend PlannedWriteKind with @debug.Debug::{to_repr}

///|
fn PlannedWriteKind::canonical_tag(self : PlannedWriteKind) -> String {
  match self {
    CreateFile => "CreateFile"
    UpdateFile => "UpdateFile"
  }
}

///|
/// Pure planned file mutation returned by an `IntentSyncAdapter`. Always carries
/// LF-normalized UTF-8 content.
#derive(Eq, Debug)
pub struct PlannedFileWrite {
  priv workspace_role : SyncWorkspaceRole
  priv path : DocumentPath
  priv kind : PlannedWriteKind
  priv content : String
}

///|
pub extend PlannedFileWrite with Eq::{equal, not_equal}

///|
pub extend PlannedFileWrite with @debug.Debug::{to_repr}

///|
/// Constructs an immutable `PlannedFileWrite`, normalizing `content` to LF.
pub fn PlannedFileWrite::PlannedFileWrite(
  workspace_role~ : SyncWorkspaceRole,
  path~ : DocumentPath,
  kind~ : PlannedWriteKind,
  content~ : String,
) -> PlannedFileWrite {
  { workspace_role, path, kind, content: normalize_lf(content), }
}

///|
pub fn PlannedFileWrite::workspace_role(
  self : PlannedFileWrite,
) -> SyncWorkspaceRole {
  self.workspace_role
}

///|
pub fn PlannedFileWrite::path(self : PlannedFileWrite) -> DocumentPath {
  self.path
}

///|
pub fn PlannedFileWrite::kind(self : PlannedFileWrite) -> PlannedWriteKind {
  self.kind
}

///|
pub fn PlannedFileWrite::content(self : PlannedFileWrite) -> String {
  self.content
}

///|
/// Expected raw-byte concurrency token for one file read or targeted by a sync
/// plan (`None` means the file must not exist yet).
#derive(Eq, Debug)
pub struct ExpectedFileToken {
  priv workspace_role : SyncWorkspaceRole
  priv path : DocumentPath
  priv expected_digest : ExactByteDigest?
}

///|
pub extend ExpectedFileToken with Eq::{equal, not_equal}

///|
pub extend ExpectedFileToken with @debug.Debug::{to_repr}

///|
pub fn ExpectedFileToken::ExpectedFileToken(
  workspace_role~ : SyncWorkspaceRole,
  path~ : DocumentPath,
  expected_digest~ : ExactByteDigest?,
) -> ExpectedFileToken {
  { workspace_role, path, expected_digest, }
}

///|
pub fn ExpectedFileToken::workspace_role(
  self : ExpectedFileToken,
) -> SyncWorkspaceRole {
  self.workspace_role
}

///|
pub fn ExpectedFileToken::path(self : ExpectedFileToken) -> DocumentPath {
  self.path
}

///|
pub fn ExpectedFileToken::expected_digest(
  self : ExpectedFileToken,
) -> ExactByteDigest? {
  self.expected_digest
}

///|
/// Computes the canonical `DraftDigest` over the deterministic serialization of:
/// 1. Link identity `(product_urn, intent_id, framework, target_workspace, origin_path)`
/// 2. Sorted planned file writes `(workspace_role, path, kind, exact_output_bytes)`
/// 3. Sorted expected `ExactByteDigest` tokens
/// 4. Normalized conflict resolutions sorted by `ConflictSection`
pub fn DraftDigest::compute(
  link~ : SyncLink,
  writes~ : ArrayView[PlannedFileWrite],
  expected_tokens~ : ArrayView[ExpectedFileToken],
  resolutions~ : ArrayView[ConflictDecision],
) -> DraftDigest {
  let sb = StringBuilder()
  let push_field = (tag : String, val : String) => {
    let bytes = @utf8.encode(val)
    sb.write_string(tag)
    sb.write_char('=')
    sb.write_string(bytes.length().to_string())
    sb.write_char(':')
    sb.write_string(val)
    sb.write_char('\n')
  }
  push_field("product_urn", link.product_urn.as_str())
  push_field("intent_id", link.intent_id.as_str())
  push_field("product_path", link.product_path.as_str())
  push_field("framework", link.framework.as_str())
  push_field("target_workspace", link.target_workspace.as_str())
  push_field("origin_path", link.origin_path.as_str())
  let sorted_writes : Array[PlannedFileWrite] = writes.iter().collect()
  sorted_writes.sort_by((a, b) => {
    let r = a.workspace_role.compare(b.workspace_role)
    if r != 0 {
      return r
    }
    let p = a.path.compare(b.path)
    if p != 0 {
      return p
    }
    a.kind.compare(b.kind)
  })
  for w in sorted_writes {
    push_field("write_role", w.workspace_role.canonical_tag())
    push_field("write_path", w.path.as_str())
    push_field("write_kind", w.kind.canonical_tag())
    push_field("write_content", w.content)
  }
  let sorted_tokens : Array[ExpectedFileToken] = expected_tokens
    .iter()
    .collect()
  sorted_tokens.sort_by((a, b) => {
    let r = a.workspace_role.compare(b.workspace_role)
    if r != 0 {
      return r
    }
    a.path.compare(b.path)
  })
  for t in sorted_tokens {
    push_field("token_role", t.workspace_role.canonical_tag())
    push_field("token_path", t.path.as_str())
    push_field(
      "token_digest",
      match t.expected_digest {
        Some(d) => d.as_str()
        None => "<absent>"
      },
    )
  }
  let sorted_res : Array[ConflictDecision] = resolutions.iter().collect()
  sorted_res.sort_by((a, b) => a.section.compare(b.section))
  for dec in sorted_res {
    push_field("res_section", dec.section.as_str())
    match dec.resolution {
      KeepProductScope => push_field("res_choice", "KeepProductScope")
      KeepFramework => push_field("res_choice", "KeepFramework")
      ManualMergedDraft(text) => {
        push_field("res_choice", "ManualMergedDraft")
        push_field("res_text", normalize_lf(text))
      }
    }
  }
  let raw_bytes = @utf8.encode(sb.to_string())
  let hex = fnv1a64_hex_bytes(raw_bytes)
  { value: "fnv1a64:\{hex}:\{raw_bytes.length()}", }
}

///|
/// Readiness status of a product intent document.
#derive(Eq, Debug)
pub(all) enum ProductIntentStatus {
  Draft
  Ready
  Other(String)
}

///|
pub extend ProductIntentStatus with Eq::{equal, not_equal}

///|
pub extend ProductIntentStatus with @debug.Debug::{to_repr}

///|
pub fn ProductIntentStatus::parse(raw : String) -> ProductIntentStatus {
  let trimmed = raw.trim().to_owned()
  match trimmed.to_lower() {
    "draft" => Draft
    "ready" => Ready
    _ => Other(trimmed)
  }
}

///|
pub fn ProductIntentStatus::as_str(self : ProductIntentStatus) -> String {
  match self {
    Draft => "Draft"
    Ready => "Ready"
    Other(text) => text
  }
}

///|
/// Parsed product intent document snapshot used as input to materialize and
/// reconcile planning.
#derive(Eq, Debug)
pub struct ProductIntentDoc {
  priv path : DocumentPath
  priv product_urn : ProductUrn
  priv intent_id : IntentKey
  priv title : IntentTitle
  priv status : ProductIntentStatus
  priv purpose : String
  priv scope : String
  priv raw_text : String
  priv semantic_fingerprint : SemanticFingerprint
  priv exact_digest : ExactByteDigest
  priv existing_link : SyncLink?
}

///|
pub extend ProductIntentDoc with Eq::{equal, not_equal}

///|
pub extend ProductIntentDoc with @debug.Debug::{to_repr}

///|
/// Constructs an immutable `ProductIntentDoc`. `purpose`, `scope`, and
/// `raw_text` hold free prose/document content.
pub fn ProductIntentDoc::ProductIntentDoc(
  path~ : DocumentPath,
  product_urn~ : ProductUrn,
  intent_id~ : IntentKey,
  title~ : IntentTitle,
  status~ : ProductIntentStatus,
  purpose~ : String,
  scope~ : String,
  raw_text~ : String,
  exact_digest~ : ExactByteDigest = ExactByteDigest::of_utf8(raw_text),
  existing_link~ : SyncLink? = None,
) -> ProductIntentDoc {
  {
    path,
    product_urn,
    intent_id,
    title,
    status,
    purpose,
    scope,
    raw_text,
    semantic_fingerprint: SemanticFingerprint::of_product_document(raw_text),
    exact_digest,
    existing_link,
  }
}

///|
pub fn ProductIntentDoc::path(self : ProductIntentDoc) -> DocumentPath {
  self.path
}

///|
pub fn ProductIntentDoc::product_urn(self : ProductIntentDoc) -> ProductUrn {
  self.product_urn
}

///|
pub fn ProductIntentDoc::intent_id(self : ProductIntentDoc) -> IntentKey {
  self.intent_id
}

///|
pub fn ProductIntentDoc::title(self : ProductIntentDoc) -> IntentTitle {
  self.title
}

///|
pub fn ProductIntentDoc::status(self : ProductIntentDoc) -> ProductIntentStatus {
  self.status
}

///|
pub fn ProductIntentDoc::purpose(self : ProductIntentDoc) -> String {
  self.purpose
}

///|
pub fn ProductIntentDoc::scope(self : ProductIntentDoc) -> String {
  self.scope
}

///|
pub fn ProductIntentDoc::raw_text(self : ProductIntentDoc) -> String {
  self.raw_text
}

///|
pub fn ProductIntentDoc::semantic_fingerprint(
  self : ProductIntentDoc,
) -> SemanticFingerprint {
  self.semantic_fingerprint
}

///|
pub fn ProductIntentDoc::exact_digest(
  self : ProductIntentDoc,
) -> ExactByteDigest {
  self.exact_digest
}

///|
pub fn ProductIntentDoc::existing_link(self : ProductIntentDoc) -> SyncLink? {
  self.existing_link
}

///|
/// Input for `IntentSyncAdapter::plan_adopt`.
#derive(Eq, Debug)
pub struct AdoptInput {
  priv product_urn : ProductUrn
  priv bundle_path : DocumentPath
  priv intent_id : IntentKey?
  priv target_workspace : WorkspaceKey
  priv origin_path : DocumentPath
  priv framework_files : ReadOnlyArray[(DocumentPath, String)]
  priv framework_digests : ReadOnlyArray[(DocumentPath, ExactByteDigest)]
}

///|
pub extend AdoptInput with Eq::{equal, not_equal}

///|
pub extend AdoptInput with @debug.Debug::{to_repr}

///|
pub fn AdoptInput::AdoptInput(
  product_urn~ : ProductUrn,
  bundle_path~ : DocumentPath,
  intent_id~ : IntentKey? = None,
  target_workspace~ : WorkspaceKey,
  origin_path~ : DocumentPath,
  framework_files~ : Array[(DocumentPath, String)],
  framework_digests~ : Array[(DocumentPath, ExactByteDigest)] = [],
) -> AdoptInput {
  let digests : Array[(DocumentPath, ExactByteDigest)] = if framework_digests.is_empty() {
    framework_files.map(p => (p.0, ExactByteDigest::of_utf8(p.1)))
  } else {
    framework_digests
  }
  {
    product_urn,
    bundle_path,
    intent_id,
    target_workspace,
    origin_path,
    framework_files: ReadOnlyArray::from_array(framework_files),
    framework_digests: ReadOnlyArray::from_array(digests),
  }
}

///|
pub fn AdoptInput::product_urn(self : AdoptInput) -> ProductUrn {
  self.product_urn
}

///|
pub fn AdoptInput::bundle_path(self : AdoptInput) -> DocumentPath {
  self.bundle_path
}

///|
pub fn AdoptInput::intent_id(self : AdoptInput) -> IntentKey? {
  self.intent_id
}

///|
pub fn AdoptInput::target_workspace(self : AdoptInput) -> WorkspaceKey {
  self.target_workspace
}

///|
pub fn AdoptInput::origin_path(self : AdoptInput) -> DocumentPath {
  self.origin_path
}

///|
pub fn AdoptInput::framework_files(
  self : AdoptInput,
) -> ReadOnlyArray[(DocumentPath, String)] {
  self.framework_files
}

///|
pub fn AdoptInput::framework_digests(
  self : AdoptInput,
) -> ReadOnlyArray[(DocumentPath, ExactByteDigest)] {
  self.framework_digests
}

///|
/// Pure plan returned by `IntentSyncAdapter::plan_adopt`.
#derive(Eq, Debug)
pub struct AdoptPlan {
  priv link : SyncLink
  priv writes : ReadOnlyArray[PlannedFileWrite]
  priv expected_tokens : ReadOnlyArray[ExpectedFileToken]
}

///|
pub extend AdoptPlan with Eq::{equal, not_equal}

///|
pub extend AdoptPlan with @debug.Debug::{to_repr}

///|
pub fn AdoptPlan::AdoptPlan(
  link~ : SyncLink,
  writes~ : Array[PlannedFileWrite],
  expected_tokens~ : Array[ExpectedFileToken],
) -> AdoptPlan {
  {
    link,
    writes: ReadOnlyArray::from_array(writes),
    expected_tokens: ReadOnlyArray::from_array(expected_tokens),
  }
}

///|
pub fn AdoptPlan::link(self : AdoptPlan) -> SyncLink {
  self.link
}

///|
pub fn AdoptPlan::writes(self : AdoptPlan) -> ReadOnlyArray[PlannedFileWrite] {
  self.writes
}

///|
pub fn AdoptPlan::expected_tokens(
  self : AdoptPlan,
) -> ReadOnlyArray[ExpectedFileToken] {
  self.expected_tokens
}

///|
/// Input for `IntentSyncAdapter::plan_materialize`.
#derive(Eq, Debug)
pub struct MaterializeInput {
  priv product_doc : ProductIntentDoc
  priv slug : String
  priv target_workspace : WorkspaceKey
  priv capability : String?
  priv date : String?
}

///|
pub extend MaterializeInput with Eq::{equal, not_equal}

///|
pub extend MaterializeInput with @debug.Debug::{to_repr}

///|
pub fn MaterializeInput::MaterializeInput(
  product_doc~ : ProductIntentDoc,
  slug~ : String,
  target_workspace~ : WorkspaceKey,
  capability~ : String? = None,
  date~ : String? = None,
) -> MaterializeInput {
  { product_doc, slug, target_workspace, capability, date, }
}

///|
pub fn MaterializeInput::product_doc(
  self : MaterializeInput,
) -> ProductIntentDoc {
  self.product_doc
}

///|
pub fn MaterializeInput::slug(self : MaterializeInput) -> String {
  self.slug
}

///|
pub fn MaterializeInput::target_workspace(
  self : MaterializeInput,
) -> WorkspaceKey {
  self.target_workspace
}

///|
pub fn MaterializeInput::capability(self : MaterializeInput) -> String? {
  self.capability
}

///|
pub fn MaterializeInput::date(self : MaterializeInput) -> String? {
  self.date
}

///|
/// Pure plan returned by `IntentSyncAdapter::plan_materialize`.
#derive(Eq, Debug)
pub struct MaterializePlan {
  priv link : SyncLink
  priv writes : ReadOnlyArray[PlannedFileWrite]
  priv expected_tokens : ReadOnlyArray[ExpectedFileToken]
}

///|
pub extend MaterializePlan with Eq::{equal, not_equal}

///|
pub extend MaterializePlan with @debug.Debug::{to_repr}

///|
pub fn MaterializePlan::MaterializePlan(
  link~ : SyncLink,
  writes~ : Array[PlannedFileWrite],
  expected_tokens~ : Array[ExpectedFileToken],
) -> MaterializePlan {
  {
    link,
    writes: ReadOnlyArray::from_array(writes),
    expected_tokens: ReadOnlyArray::from_array(expected_tokens),
  }
}

///|
pub fn MaterializePlan::link(self : MaterializePlan) -> SyncLink {
  self.link
}

///|
pub fn MaterializePlan::writes(
  self : MaterializePlan,
) -> ReadOnlyArray[PlannedFileWrite] {
  self.writes
}

///|
pub fn MaterializePlan::expected_tokens(
  self : MaterializePlan,
) -> ReadOnlyArray[ExpectedFileToken] {
  self.expected_tokens
}

///|
/// Input for `IntentSyncAdapter::plan_reconcile`.
#derive(Eq, Debug)
pub struct ReconcileInput {
  priv link : SyncLink
  priv product_doc : ProductIntentDoc?
  priv framework_files : ReadOnlyArray[(DocumentPath, String)]
  priv framework_digests : ReadOnlyArray[(DocumentPath, ExactByteDigest)]
  priv resolutions : ReadOnlyArray[ConflictDecision]
}

///|
pub extend ReconcileInput with Eq::{equal, not_equal}

///|
pub extend ReconcileInput with @debug.Debug::{to_repr}

///|
pub fn ReconcileInput::ReconcileInput(
  link~ : SyncLink,
  product_doc~ : ProductIntentDoc?,
  framework_files~ : Array[(DocumentPath, String)],
  framework_digests~ : Array[(DocumentPath, ExactByteDigest)] = [],
  resolutions~ : Array[ConflictDecision] = [],
) -> ReconcileInput {
  let digests : Array[(DocumentPath, ExactByteDigest)] = if framework_digests.is_empty() {
    framework_files.map(p => (p.0, ExactByteDigest::of_utf8(p.1)))
  } else {
    framework_digests
  }
  {
    link,
    product_doc,
    framework_files: ReadOnlyArray::from_array(framework_files),
    framework_digests: ReadOnlyArray::from_array(digests),
    resolutions: ReadOnlyArray::from_array(resolutions),
  }
}

///|
pub fn ReconcileInput::link(self : ReconcileInput) -> SyncLink {
  self.link
}

///|
pub fn ReconcileInput::product_doc(self : ReconcileInput) -> ProductIntentDoc? {
  self.product_doc
}

///|
pub fn ReconcileInput::framework_files(
  self : ReconcileInput,
) -> ReadOnlyArray[(DocumentPath, String)] {
  self.framework_files
}

///|
pub fn ReconcileInput::framework_digests(
  self : ReconcileInput,
) -> ReadOnlyArray[(DocumentPath, ExactByteDigest)] {
  self.framework_digests
}

///|
pub fn ReconcileInput::resolutions(
  self : ReconcileInput,
) -> ReadOnlyArray[ConflictDecision] {
  self.resolutions
}

///|
/// Reviewable reconcile draft returned by `IntentSyncAdapter::plan_reconcile`.
/// Always carries a canonical `DraftDigest` committing to planned writes,
/// target paths, expected exact-byte tokens, and conflict resolutions.
#derive(Eq, Debug)
pub struct ReconcileDraft {
  priv link : SyncLink
  priv drift : DriftState
  priv current_product_fingerprint : SemanticFingerprint?
  priv current_framework_fingerprint : SemanticFingerprint?
  priv conflicts : ReadOnlyArray[SyncConflict]
  priv resolutions : ReadOnlyArray[ConflictDecision]
  priv writes : ReadOnlyArray[PlannedFileWrite]
  priv expected_tokens : ReadOnlyArray[ExpectedFileToken]
  priv approval_required : Bool
  priv draft_digest : DraftDigest
}

///|
pub extend ReconcileDraft with Eq::{equal, not_equal}

///|
pub extend ReconcileDraft with @debug.Debug::{to_repr}

///|
/// Constructs an immutable `ReconcileDraft`, computing its canonical
/// `DraftDigest` deterministically from its link, writes, expected tokens, and
/// resolutions.
pub fn ReconcileDraft::ReconcileDraft(
  link~ : SyncLink,
  drift~ : DriftState,
  current_product_fingerprint~ : SemanticFingerprint?,
  current_framework_fingerprint~ : SemanticFingerprint?,
  conflicts~ : Array[SyncConflict] = [],
  resolutions~ : Array[ConflictDecision] = [],
  writes~ : Array[PlannedFileWrite] = [],
  expected_tokens~ : Array[ExpectedFileToken] = [],
  approval_required~ : Bool,
) -> ReconcileDraft {
  let ro_writes = ReadOnlyArray::from_array(writes)
  let ro_tokens = ReadOnlyArray::from_array(expected_tokens)
  let ro_res = ReadOnlyArray::from_array(resolutions)
  let digest = DraftDigest::compute(
    link~,
    writes=ro_writes[:],
    expected_tokens=ro_tokens[:],
    resolutions=ro_res[:],
  )
  {
    link,
    drift,
    current_product_fingerprint,
    current_framework_fingerprint,
    conflicts: ReadOnlyArray::from_array(conflicts),
    resolutions: ro_res,
    writes: ro_writes,
    expected_tokens: ro_tokens,
    approval_required,
    draft_digest: digest,
  }
}

///|
pub fn ReconcileDraft::link(self : ReconcileDraft) -> SyncLink {
  self.link
}

///|
pub fn ReconcileDraft::drift(self : ReconcileDraft) -> DriftState {
  self.drift
}

///|
pub fn ReconcileDraft::current_product_fingerprint(
  self : ReconcileDraft,
) -> SemanticFingerprint? {
  self.current_product_fingerprint
}

///|
pub fn ReconcileDraft::current_framework_fingerprint(
  self : ReconcileDraft,
) -> SemanticFingerprint? {
  self.current_framework_fingerprint
}

///|
pub fn ReconcileDraft::conflicts(
  self : ReconcileDraft,
) -> ReadOnlyArray[SyncConflict] {
  self.conflicts
}

///|
pub fn ReconcileDraft::resolutions(
  self : ReconcileDraft,
) -> ReadOnlyArray[ConflictDecision] {
  self.resolutions
}

///|
pub fn ReconcileDraft::writes(
  self : ReconcileDraft,
) -> ReadOnlyArray[PlannedFileWrite] {
  self.writes
}

///|
pub fn ReconcileDraft::expected_tokens(
  self : ReconcileDraft,
) -> ReadOnlyArray[ExpectedFileToken] {
  self.expected_tokens
}

///|
pub fn ReconcileDraft::approval_required(self : ReconcileDraft) -> Bool {
  self.approval_required
}

///|
pub fn ReconcileDraft::draft_digest(self : ReconcileDraft) -> DraftDigest {
  self.draft_digest
}

///|
/// Typed error raised by `IntentSyncAdapter` planning operations.
#derive(Eq, Debug)
pub(all) suberror IntentSyncError {
  NotReady(reason~ : String)
  AlreadyLinked(existing~ : String)
  InvalidPath(input~ : String, reason~ : String)
  InvalidDate(input~ : String, reason~ : String)
  MissingArtifact(path~ : String, reason~ : String)
  UnsupportedFramework(framework~ : String)
  MalformedDocument(path~ : String, reason~ : String)
  UnresolvedConflicts(conflicts~ : ReadOnlyArray[SyncConflict])
}

///|
pub extend IntentSyncError with Eq::{equal, not_equal}

///|
pub extend IntentSyncError with @debug.Debug::{to_repr}

///|
/// Human-readable message for an `IntentSyncError`.
pub fn IntentSyncError::message(self : IntentSyncError) -> String {
  match self {
    NotReady(reason~) => reason
    AlreadyLinked(existing~) =>
      "Artifact is already linked to product intent '\{existing}'."
    InvalidPath(input~, reason~) => "Invalid path '\{input}': \{reason}"
    InvalidDate(input~, reason~) => "Invalid date '\{input}': \{reason}"
    MissingArtifact(path~, reason~) => "Missing artifact '\{path}': \{reason}"
    UnsupportedFramework(framework~) =>
      "Unsupported intent sync framework '\{framework}'."
    MalformedDocument(path~, reason~) =>
      "Malformed document '\{path}': \{reason}"
    UnresolvedConflicts(conflicts~) =>
      "Reconcile has \{conflicts.length()} unresolved conflict(s)."
  }
}
