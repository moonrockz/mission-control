// State and pure transitions for the `Products` strip view, in-place authoring
// studio, Git-committed Archive, and local Recycle Bin (design UI-2 / UI-AUTH).
//
// Products, suites, components, and archived items are keyed by stable
// `(bundle_label, document_path)` so selection survives bundle order changes
// across refreshes.

///|
/// Loading state of `list_products` for one workspace.
#derive(Eq, Debug)
pub(all) enum ProductsLoad {
  Idle
  Loading
  Ready(@app.WorkspaceProducts)
  Failed(String)
}

///|
pub extend ProductsLoad with Eq::{equal, not_equal}

///|
pub extend ProductsLoad with @debug.Debug::{to_repr}

///|
/// Top-level browse mode inside the `Products` strip view (`Catalog | Capabilities | Roadmap`).
#derive(Eq, Debug)
pub(all) enum ProductsMode {
  Catalog
  Capabilities
  Roadmap
}

///|
pub extend ProductsMode with Eq::{equal, not_equal}

///|
pub extend ProductsMode with @debug.Debug::{to_repr}

///|
pub fn ProductsMode::all() -> ReadOnlyArray[ProductsMode] {
  [Catalog, Capabilities, Roadmap]
}

///|
pub fn ProductsMode::label(self : ProductsMode) -> String {
  match self {
    Catalog => "Catalog"
    Capabilities => "Capabilities"
    Roadmap => "Roadmap"
  }
}

///|
pub fn ProductsMode::key(self : ProductsMode) -> String {
  match self {
    Catalog => "catalog"
    Capabilities => "capabilities"
    Roadmap => "roadmap"
  }
}

///|
/// The mode that shows a product or the studio. The roadmap shows neither.
fn ProductsMode::for_catalog(self : ProductsMode) -> ProductsMode {
  match self {
    Roadmap => Catalog
    Catalog | Capabilities => self
  }
}

///|
pub fn ProductsMode::tab_id(self : ProductsMode) -> String {
  "mc-prod-mode-\{self.key()}"
}

///|
/// Active selection in the `Products` strip view.
#derive(Eq, Debug)
pub(all) enum ProductsSelection {
  /// Workspace-wide Landscape Graph showing suites, products, components, and connections.
  LandscapeGraph
  /// One declared active product or product suite, keyed by `(bundle_label, document_path)`.
  SelectedProduct(String, String)
  /// One active standalone component (no parent product), keyed by `(bundle_label, document_path)`.
  SelectedStandaloneComponent(String, String)
  /// One active read-only declared capability, keyed by `(bundle_label, document_path)`.
  SelectedCapability(String, String)
  /// In-place authoring studio creating a new product, suite, or component.
  CreateDraft
  /// In-place authoring studio editing an existing resource `(bundle_label, document_path)`.
  EditDraft(String, String)
  /// Read-only list of Git-archived suites, products, and components.
  ArchiveList
  /// Read-only detail view for one archived resource `(bundle_label, document_path)`.
  ArchivedDetail(String, String)
  /// Local gitignored Recycle Bin list view.
  RecycleBin
}

///|
pub extend ProductsSelection with Eq::{equal, not_equal}

///|
pub extend ProductsSelection with @debug.Debug::{to_repr}

///|
/// Active detail tab for a selected product, suite, or standalone component.
#derive(Eq, Debug)
pub(all) enum ProductDetailTab {
  Overview
  Graph
}

///|
pub extend ProductDetailTab with Eq::{equal, not_equal}

///|
pub extend ProductDetailTab with @debug.Debug::{to_repr}

///|
/// Returns the user-facing label of a product detail tab.
pub fn ProductDetailTab::label(self : ProductDetailTab) -> String {
  match self {
    Overview => "Overview"
    Graph => "Graph"
  }
}

///|
/// Kind filter chip in the `Products` sidebar catalog.
#derive(Eq, Debug)
pub(all) enum ProductsKindFilter {
  All
  Suites
  Products
  Components
}

///|
pub extend ProductsKindFilter with Eq::{equal, not_equal}

///|
pub extend ProductsKindFilter with @debug.Debug::{to_repr}

///|
/// Returns the display label of a catalog kind filter chip.
pub fn ProductsKindFilter::label(self : ProductsKindFilter) -> String {
  match self {
    All => "All"
    Suites => "Suites"
    Products => "Products"
    Components => "Components"
  }
}

///|
/// Active tab in the in-place authoring studio (`Form | OKF Markdown`).
#derive(Eq, Debug)
pub(all) enum ProductStudioTab {
  Form
  OkfMarkdown
}

///|
pub extend ProductStudioTab with Eq::{equal, not_equal}

///|
pub extend ProductStudioTab with @debug.Debug::{to_repr}

///|
/// Server preview loading state for the studio `OKF Markdown` tab.
#derive(Eq, Debug)
pub(all) enum ProductPreviewLoad {
  PreviewIdle
  PreviewLoading(Int32)
  PreviewReady(Int32, @app.ProductDraftPreview)
  PreviewFailed(Int32, String)
}

///|
pub extend ProductPreviewLoad with Eq::{equal, not_equal}

///|
pub extend ProductPreviewLoad with @debug.Debug::{to_repr}

///|
/// Charter editing mode in the in-place authoring studio.
#derive(Eq, Debug)
pub(all) enum DraftCharterMode {
  NoCharter
  Inline
  Linked
}

///|
pub extend DraftCharterMode with Eq::{equal, not_equal}

///|
pub extend DraftCharterMode with @debug.Debug::{to_repr}

///|
/// One requirements document row in the authoring studio (link existing or scaffold new).
#derive(Eq, Debug)
pub(all) struct DraftRequirementRow {
  is_scaffold : Bool
  bundle_label : String?
  path : String
  title : String
  version : String
  date : String
  status : String
}

///|
pub extend DraftRequirementRow with Eq::{equal, not_equal}

///|
pub extend DraftRequirementRow with @debug.Debug::{to_repr}

///|
/// One outgoing connection row in the authoring studio.
#derive(Eq, Debug)
pub(all) struct DraftConnectionRow {
  target : @app.ConnectionDraftTarget
  relation : String
  protocol : String
  description : String
  from_depends_on : Bool
}

///|
pub extend DraftConnectionRow with Eq::{equal, not_equal}

///|
pub extend DraftConnectionRow with @debug.Debug::{to_repr}

///|
/// One custom frontmatter attribute row in the authoring studio. Non-scalar
/// entries (`is_scalar == false`) render read-only with a remove control so
/// untouched structured YAML attributes stay byte-identical on disk.
#derive(Eq, Debug)
pub(all) struct DraftAttributeRow {
  key : String
  value : String
  is_scalar : Bool
  original_key : String?
}

///|
pub extend DraftAttributeRow with Eq::{equal, not_equal}

///|
pub extend DraftAttributeRow with @debug.Debug::{to_repr}

///|
/// Baseline snapshot captured when entering `EditDraft` so saving emits a
/// sparse `UpdateProductPatch` (`Keep` for untouched fields).
#derive(Eq, Debug)
pub(all) struct ProductDraftSnapshot {
  title : String
  description : String
  component_kind : String
  version : String
  versioning_strategy_text : String
  lifecycle_text : String
  owner : String
  suite_ref : @app.ProductRef?
  member_products : ReadOnlyArray[@app.ProductRef]
  parent_product_ref : @app.ProductRef?
  repositories_text : String
  tags_text : String
  charter_mode : DraftCharterMode
  charter_preamble : String
  charter_why : String
  charter_who : String
  charter_not : String
  charter_path : String
  requirements : ReadOnlyArray[DraftRequirementRow]
  connections : ReadOnlyArray[DraftConnectionRow]
  attributes : ReadOnlyArray[DraftAttributeRow]
}

///|
pub extend ProductDraftSnapshot with Eq::{equal, not_equal}

///|
pub extend ProductDraftSnapshot with @debug.Debug::{to_repr}

///|
/// Local validation issue displayed in the studio footer.
#derive(Eq, Debug)
pub(all) struct ProductDraftIssue {
  field : String
  message : String
}

///|
pub extend ProductDraftIssue with Eq::{equal, not_equal}

///|
pub extend ProductDraftIssue with @debug.Debug::{to_repr}

///|
/// How the bundle directory is chosen while creating a new product, suite, or
/// component in the in-place authoring studio.
#derive(Eq, Debug)
pub(all) enum DraftBundleChoice {
  Preset(@app.CanonicalBundlePreset)
  ExistingBundle(String)
  CustomBundlePath
}

///|
pub extend DraftBundleChoice with Eq::{equal, not_equal}

///|
pub extend DraftBundleChoice with @debug.Debug::{to_repr}

///|
/// Pure editing state for creating or updating one product, suite, or component.
#derive(Eq, Debug)
pub(all) struct ProductStudioDraft {
  is_create : Bool
  kind : @app.ProductResourceKind
  bundle_dir : String
  document_path : String
  bootstrap_bundle : Bool
  bundle_choice : DraftBundleChoice
  bundle_dir_touched : Bool
  doc_path_touched : Bool
  bootstrap_bundle_touched : Bool
  expected_fingerprint : String?
  title : String
  description : String
  component_kind : String
  version : String
  versioning_strategy_text : String
  lifecycle_text : String
  owner : String
  suite_ref : @app.ProductRef?
  member_products : ReadOnlyArray[@app.ProductRef]
  parent_product_ref : @app.ProductRef?
  repositories_text : String
  tags_text : String
  charter_mode : DraftCharterMode
  charter_preamble : String
  charter_why : String
  charter_who : String
  charter_not : String
  charter_path : String
  charter_create_if_missing : Bool
  requirements : ReadOnlyArray[DraftRequirementRow]
  connections : ReadOnlyArray[DraftConnectionRow]
  attributes : ReadOnlyArray[DraftAttributeRow]
  original : ProductDraftSnapshot?
  return_to : ProductsSelection
}

///|
pub extend ProductStudioDraft with Eq::{equal, not_equal}

///|
pub extend ProductStudioDraft with @debug.Debug::{to_repr}

///|
/// Which lifecycle operation triggered an active-children confirmation prompt.
#derive(Eq, Debug)
pub(all) enum ProductChildrenAction {
  ArchiveAction
  BinAction
}

///|
pub extend ProductChildrenAction with Eq::{equal, not_equal}

///|
pub extend ProductChildrenAction with @debug.Debug::{to_repr}

///|
/// Confirmation prompt shown when archiving or binning a Suite or Product that
/// has active child resources (`BlockedByActiveChildren` or `ChildSetChanged`).
#derive(Eq, Debug)
pub(all) struct ProductChildrenPrompt {
  action : ProductChildrenAction
  bundle_label : String
  document_path : String
  title : String
  expected_fingerprint : String
  note : String?
  children : ReadOnlyArray[@app.ChildTargetSnapshot]
  stale_notice : Bool
}

///|
pub extend ProductChildrenPrompt with Eq::{equal, not_equal}

///|
pub extend ProductChildrenPrompt with @debug.Debug::{to_repr}

///|
/// Two-step permanent delete confirmation state inside the Recycle Bin.
#derive(Eq, Debug)
pub(all) enum ProductPurgeConfirm {
  ConfirmNone
  ConfirmSingle(String)
  ConfirmEmptyAll
}

///|
pub extend ProductPurgeConfirm with Eq::{equal, not_equal}

///|
pub extend ProductPurgeConfirm with @debug.Debug::{to_repr}

///|
/// Tracks an in-flight product mutation so replies route cleanly.
#derive(Eq, Debug)
pub(all) enum ProductMutationContext {
  NoPendingMutation
  SavingDraft
  ArchivingResource(
    bundle_label~ : String,
    document_path~ : String,
    title~ : String,
    expected_fingerprint~ : String,
    note~ : String?,
  )
  BinningResource(
    bundle_label~ : String,
    document_path~ : String,
    title~ : String,
    expected_fingerprint~ : String,
  )
  RestoringResource
  PurgingTrash
}

///|
pub extend ProductMutationContext with Eq::{equal, not_equal}

///|
pub extend ProductMutationContext with @debug.Debug::{to_repr}

///|
/// Sub-state owning catalog filters, the in-place authoring studio, live
/// server preview, active-children prompts, and Recycle Bin confirmations.
#derive(Eq, Debug)
pub(all) struct ProductsAuthoringState {
  query : String
  kind_filter : ProductsKindFilter
  new_menu_open : Bool
  draft : ProductStudioDraft?
  studio_tab : ProductStudioTab
  preview_seq : Int32
  preview_load : ProductPreviewLoad
  pending_mutation : ProductMutationContext
  error : String?
  notice : String?
  fingerprint_conflict : String?
  children_prompt : ProductChildrenPrompt?
  purge_confirm : ProductPurgeConfirm
  workspace_generation : Int32
  form_counter : Int32
  active_form_id : String
  draft_revision : Int64
  assist_preview_seq : Int32
  assist : ProductFormAssistState
}

///|
pub extend ProductsAuthoringState with Eq::{equal, not_equal}

///|
pub extend ProductsAuthoringState with @debug.Debug::{to_repr}

///|
/// Returns the clean initial `ProductsAuthoringState`.
pub fn ProductsAuthoringState::initial() -> ProductsAuthoringState {
  {
    query: "",
    kind_filter: All,
    new_menu_open: false,
    draft: None,
    studio_tab: Form,
    preview_seq: 0,
    preview_load: PreviewIdle,
    pending_mutation: NoPendingMutation,
    error: None,
    notice: None,
    fingerprint_conflict: None,
    children_prompt: None,
    purge_confirm: ConfirmNone,
    workspace_generation: 0,
    form_counter: 0,
    active_form_id: "",
    draft_revision: 0L,
    assist_preview_seq: 0,
    assist: ProductFormAssistState::initial(),
  }
}

///|
/// Resets open drafts and Assist state when switching workspaces while
/// monotonically advancing `workspace_generation` and preserving monotonic
/// form/request counters so `A -> B -> A` can never match stale results (`UI-1`).
pub fn ProductsAuthoringState::reset_for_workspace_switch(
  self : ProductsAuthoringState,
) -> ProductsAuthoringState {
  {
    ..ProductsAuthoringState::initial(),
    workspace_generation: self.workspace_generation + 1,
    form_counter: self.form_counter,
    assist_preview_seq: self.assist_preview_seq,
  }
}

///|
fn open_studio_draft(
  pa : ProductsAuthoringState,
  draft : ProductStudioDraft,
) -> ProductsAuthoringState {
  let next_fc = pa.form_counter + 1
  {
    ..pa,
    new_menu_open: false,
    draft: Some(draft),
    studio_tab: Form,
    preview_load: PreviewIdle,
    error: None,
    notice: None,
    fingerprint_conflict: None,
    children_prompt: None,
    purge_confirm: ConfirmNone,
    form_counter: next_fc,
    active_form_id: "prod-form-\{next_fc}",
    draft_revision: 1L,
    assist: ProductFormAssistState::initial(),
  }
}

///|
/// Messages dispatched by the `Products` sidebar, overview, authoring studio,
/// Archive view, and Recycle Bin view.
#derive(Eq, Debug)
pub(all) enum ProductsMsg {
  SetQuery(String)
  SetKindFilter(ProductsKindFilter)
  ToggleNewMenu
  CloseNewMenu
  StartCreate(
    kind~ : @app.ProductResourceKind,
    suite~ : @app.ProductRef?,
    parent_product~ : @app.ProductRef?,
    default_bundle~ : String?,
  )
  StartEditProduct(
    bundle_label~ : String,
    document_path~ : String,
    focus_charter~ : Bool,
  )
  StartEditComponent(
    bundle_label~ : String,
    document_path~ : String,
    focus_charter~ : Bool,
  )
  CancelDraft
  SelectStudioTab(ProductStudioTab)
  RefreshPreview
  SetDraftKind(@app.ProductResourceKind)
  SetDraftBundleDir(String)
  SelectDraftBundlePreset(@app.CanonicalBundlePreset)
  SelectDraftExistingBundle(String)
  OpenCustomBundlePath
  SetDraftDocumentPath(String)
  SetDraftBootstrapBundle(Bool)
  SetDraftTitle(String)
  SetDraftDescription(String)
  SetDraftComponentKind(String)
  SetDraftVersion(String)
  SetDraftVersioningStrategy(String)
  SetDraftLifecycle(String)
  SetDraftOwner(String)
  SetDraftSuite(@app.ProductRef?)
  ToggleDraftMemberProduct(@app.ProductRef)
  SetDraftParentProduct(@app.ProductRef?)
  SetDraftRepositoriesText(String)
  SetDraftTagsText(String)
  SetDraftCharterMode(DraftCharterMode)
  SetDraftCharterPreamble(String)
  SetDraftCharterWhy(String)
  SetDraftCharterWho(String)
  SetDraftCharterNot(String)
  SetDraftCharterPath(String)
  SetDraftCharterCreateIfMissing(Bool)
  AddDraftRequirement(is_scaffold~ : Bool)
  UpdateDraftRequirement(Int32, DraftRequirementRow)
  RemoveDraftRequirement(Int32)
  AddDraftConnection
  UpdateDraftConnection(Int32, DraftConnectionRow)
  RemoveDraftConnection(Int32)
  AddDraftAttribute
  UpdateDraftAttributeKey(Int32, String)
  UpdateDraftAttributeValue(Int32, String)
  RemoveDraftAttribute(Int32)
  SaveDraft
  ReloadDraftFromReport
  RequestArchive(
    bundle_label~ : String,
    document_path~ : String,
    title~ : String,
    expected_fingerprint~ : String,
    note~ : String?,
  )
  RequestBin(
    bundle_label~ : String,
    document_path~ : String,
    title~ : String,
    expected_fingerprint~ : String,
  )
  ConfirmChildrenCascade
  ConfirmChildrenDetach
  CancelChildrenPrompt
  RequestRestoreArchive(
    bundle_label~ : String,
    document_path~ : String,
    expected_fingerprint~ : String,
  )
  RequestRestoreTrash(entry_id~ : String)
  PromptPurgeSingle(entry_id~ : String)
  PromptEmptyBin
  CancelPurgeConfirm
  ConfirmPurgeSingle(entry_id~ : String)
  ConfirmEmptyBin
  DismissProductsBanner
}

///|
pub extend ProductsMsg with Eq::{equal, not_equal}

///|
pub extend ProductsMsg with @debug.Debug::{to_repr}

///|
/// True when `key` collides case-insensitively with any reserved OKF or
/// `ProductProfile` frontmatter key (delegating to the shared contract list).
pub fn is_reserved_product_attribute_key(key : String) -> Bool {
  @app.is_reserved_product_attribute_key(key)
}

///|
fn is_valid_attribute_key_syntax(raw : String) -> Bool {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return false
  }
  let first = trimmed.code_unit_at(0).to_int()
  let first_ok = (first >= 0x41 && first <= 0x5a) ||
    (first >= 0x61 && first <= 0x7a) ||
    first == 0x5f
  if !first_ok {
    return false
  }
  for i in 1..<trimmed.length() {
    let cu = trimmed.code_unit_at(i).to_int()
    let ok = (cu >= 0x41 && cu <= 0x5a) ||
      (cu >= 0x61 && cu <= 0x7a) ||
      (cu >= 0x30 && cu <= 0x39) ||
      cu == 0x5f ||
      cu == 0x2d
    if !ok {
      return false
    }
  }
  true
}

///|
/// Converts a display name into a lowercase ASCII slug for suggested bundle
/// directories and document paths.
pub fn slugify_product_name(
  title : String,
  fallback~ : String = "product",
) -> String {
  @app.slugify_product_title(title, fallback~)
}

///|
fn non_empty_opt(raw : String) -> String? {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    None
  } else {
    Some(trimmed)
  }
}

///|
fn parse_lines(raw : String) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  for part in raw.split("\n") {
    let item = part.to_owned().trim().to_owned()
    if !item.is_empty() {
      out.push(item)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn parse_csv(raw : String) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  for part in raw.split(",") {
    let item = part.to_owned().trim().to_owned()
    if !item.is_empty() {
      out.push(item)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn join_lines(items : ReadOnlyArray[String]) -> String {
  let out = StringBuilder()
  for i, item in items {
    if i > 0 {
      out.write_char('\n')
    }
    out.write_string(item)
  }
  out.to_string()
}

///|
fn join_csv(items : ReadOnlyArray[String]) -> String {
  let out = StringBuilder()
  for i, item in items {
    if i > 0 {
      out.write_string(", ")
    }
    out.write_string(item)
  }
  out.to_string()
}

///|
fn default_doc_path_for(
  kind : @app.ProductResourceKind,
  title : String,
  bundle_dir : String,
  bootstrap_bundle : Bool,
  parent_product : @app.ProductRef?,
) -> String {
  let dedicated_bundle = bootstrap_bundle &&
    !@app.is_canonical_workspace_bundle(bundle_dir)
  @app.default_product_document_path(
    kind~,
    title~,
    dedicated_bundle~,
    parent_doc_path=parent_product.map(p => p.document_path),
  )
}

///|
/// Converts this Studio draft's bundle preset and independent touch flags into
/// the shared `@app.ProductFormPlacementState` used by both Studio and the
/// server (`FORM-2`).
pub fn ProductStudioDraft::to_placement_state(
  self : ProductStudioDraft,
) -> @app.ProductFormPlacementState {
  let bundle_preset : @app.ProductFormBundleChoice = match self.bundle_choice {
    Preset(p) => Preset(p)
    ExistingBundle(b) => ExistingBundle(b)
    CustomBundlePath => CustomBundlePath
  }
  {
    bundle_preset,
    bundle_dir: self.bundle_dir,
    document_path: self.document_path,
    bootstrap_bundle: self.bootstrap_bundle,
    bundle_dir_touched: self.bundle_dir_touched,
    doc_path_touched: self.doc_path_touched,
    bootstrap_bundle_touched: self.bootstrap_bundle_touched,
    parent_doc_path: self.parent_product_ref.map(p => p.document_path),
  }
}

///|
/// Builds a fresh create draft pre-populated from context (`+ New`, empty-state
/// CTA, `+ New member product`, or `+ Add component`).
pub fn ProductStudioDraft::new_create(
  kind~ : @app.ProductResourceKind,
  report~ : @app.ProductsReport?,
  suite~ : @app.ProductRef? = None,
  parent_product~ : @app.ProductRef? = None,
  default_bundle~ : String? = None,
  return_to~ : ProductsSelection = LandscapeGraph,
) -> ProductStudioDraft {
  let writable = match report {
    Some(r) => r.writable_bundles
    None => []
  }
  let placement = @app.default_product_placement(
    kind~,
    title="",
    writable_bundles=writable,
    explicit_bundle=default_bundle,
    parent_doc_path=parent_product.map(p => p.document_path),
  )
  let bundle_choice : DraftBundleChoice = if placement.bundle_follows_slug {
    Preset(PerResourceKb)
  } else if placement.bundle_dir == @app.canonical_workspace_bundle_dir {
    Preset(WorkspaceKb)
  } else if placement.bundle_dir == @app.canonical_docs_bundle_dir {
    Preset(DocsKb)
  } else if writable.iter().any(w => w == placement.bundle_dir) {
    ExistingBundle(placement.bundle_dir)
  } else {
    CustomBundlePath
  }
  {
    is_create: true,
    kind,
    bundle_dir: placement.bundle_dir,
    document_path: placement.document_path,
    bootstrap_bundle: placement.bootstrap_bundle,
    bundle_choice,
    bundle_dir_touched: default_bundle is Some(_),
    doc_path_touched: false,
    bootstrap_bundle_touched: false,
    expected_fingerprint: None,
    title: "",
    description: "",
    component_kind: if kind is Component {
      "service"
    } else {
      ""
    },
    version: "",
    versioning_strategy_text: if kind is Component {
      ""
    } else {
      "semver"
    },
    lifecycle_text: "active",
    owner: "",
    suite_ref: suite,
    member_products: [],
    parent_product_ref: parent_product,
    repositories_text: "",
    tags_text: "",
    charter_mode: Inline,
    charter_preamble: "",
    charter_why: "",
    charter_who: "",
    charter_not: "",
    charter_path: "/charter.md",
    charter_create_if_missing: true,
    requirements: [],
    connections: [],
    attributes: [],
    original: None,
    return_to,
  }
}

///|
fn charter_fields_from_status(
  status : @app.CharterStatus,
  force_inline_if_missing : Bool,
) -> (DraftCharterMode, String, String, String, String, String) {
  match status {
    Missing =>
      (
        if force_inline_if_missing {
          Inline
        } else {
          NoCharter
        },
        "",
        "",
        "",
        "",
        "/charter.md",
      )
    Present(summary) =>
      match summary.source {
        InlineSection =>
          (
            Inline,
            summary.preamble,
            summary.why_it_exists.unwrap_or(""),
            summary.who_it_serves.unwrap_or(""),
            summary.what_it_does_not_do.unwrap_or(""),
            "/charter.md",
          )
        LinkedDocument(document_path~, ..) =>
          (
            Linked,
            summary.preamble,
            summary.why_it_exists.unwrap_or(""),
            summary.who_it_serves.unwrap_or(""),
            summary.what_it_does_not_do.unwrap_or(""),
            document_path,
          )
      }
  }
}

///|
fn requirement_rows_from_docs(
  docs : ReadOnlyArray[@app.ProductRequirementDoc],
) -> ReadOnlyArray[DraftRequirementRow] {
  ReadOnlyArray::from_array(
    docs
    .iter()
    .map(doc => {
      is_scaffold: false,
      bundle_label: Some(doc.bundle_label),
      path: doc.document_path,
      title: doc.title,
      version: doc.version.unwrap_or(""),
      date: doc.date.unwrap_or(""),
      status: doc.status.unwrap_or("draft"),
    })
    .collect(),
  )
}

///|
fn connection_rows_from_report(
  conns : ReadOnlyArray[@app.ResourceConnection],
) -> ReadOnlyArray[DraftConnectionRow] {
  ReadOnlyArray::from_array(
    conns
    .iter()
    .map(c => {
      let target : @app.ConnectionDraftTarget = match c.target_kind {
        Unresolved => RawPath(raw=c.target_path)
        Product | Component =>
          Resolved(bundle_label=c.target_bundle, document_path=c.target_path)
      }
      {
        target,
        relation: c.relation,
        protocol: c.protocol.unwrap_or(""),
        description: c.description.unwrap_or(""),
        from_depends_on: c.from_depends_on,
      }
    })
    .collect(),
  )
}

///|
fn attribute_rows_from_report(
  attrs : ReadOnlyArray[@app.ResourceAttribute],
) -> ReadOnlyArray[DraftAttributeRow] {
  ReadOnlyArray::from_array(
    attrs
    .iter()
    .map(a => {
      key: a.key,
      value: a.value,
      is_scalar: a.is_scalar,
      original_key: Some(a.key),
    })
    .collect(),
  )
}

///|
fn snapshot_of_fields(
  title : String,
  description : String,
  component_kind : String,
  version : String,
  versioning_strategy_text : String,
  lifecycle_text : String,
  owner : String,
  suite_ref : @app.ProductRef?,
  member_products : ReadOnlyArray[@app.ProductRef],
  parent_product_ref : @app.ProductRef?,
  repositories_text : String,
  tags_text : String,
  charter_mode : DraftCharterMode,
  charter_preamble : String,
  charter_why : String,
  charter_who : String,
  charter_not : String,
  charter_path : String,
  requirements : ReadOnlyArray[DraftRequirementRow],
  connections : ReadOnlyArray[DraftConnectionRow],
  attributes : ReadOnlyArray[DraftAttributeRow],
) -> ProductDraftSnapshot {
  {
    title,
    description,
    component_kind,
    version,
    versioning_strategy_text,
    lifecycle_text,
    owner,
    suite_ref,
    member_products,
    parent_product_ref,
    repositories_text,
    tags_text,
    charter_mode,
    charter_preamble,
    charter_why,
    charter_who,
    charter_not,
    charter_path,
    requirements,
    connections,
    attributes,
  }
}

///|
/// Builds an edit draft from an existing `DeclaredProduct` (Product or Suite).
pub fn ProductStudioDraft::from_product(
  product : @app.DeclaredProduct,
  focus_charter~ : Bool = false,
) -> ProductStudioDraft {
  let kind : @app.ProductResourceKind = match product.kind {
    Product => Product
    Suite => Suite
  }
  let (
    orig_charter_mode,
    charter_preamble,
    charter_why,
    charter_who,
    charter_not,
    charter_path,
  ) = charter_fields_from_status(product.charter, false)
  let charter_mode = if focus_charter && orig_charter_mode is NoCharter {
    Inline
  } else {
    orig_charter_mode
  }
  let version = product.version.unwrap_or("")
  let versioning_strategy_text = match product.versioning_strategy {
    Some(v) => v.label()
    None => ""
  }
  let lifecycle_text = match product.lifecycle {
    Some(l) => l.label()
    None => ""
  }
  let owner = product.owner.unwrap_or("")
  let repositories_text = join_lines(product.repositories)
  let tags_text = join_csv(product.tags)
  let requirements = requirement_rows_from_docs(product.requirements)
  let connections = connection_rows_from_report(product.connections)
  let attributes = attribute_rows_from_report(product.attributes)
  let original = snapshot_of_fields(
    product.title,
    product.description,
    "",
    version,
    versioning_strategy_text,
    lifecycle_text,
    owner,
    product.suite,
    product.member_products,
    None,
    repositories_text,
    tags_text,
    orig_charter_mode,
    charter_preamble,
    charter_why,
    charter_who,
    charter_not,
    charter_path,
    requirements,
    connections,
    attributes,
  )
  {
    is_create: false,
    kind,
    bundle_dir: product.bundle_label,
    document_path: product.document_path,
    bootstrap_bundle: false,
    bundle_choice: ExistingBundle(product.bundle_label),
    bundle_dir_touched: true,
    doc_path_touched: true,
    bootstrap_bundle_touched: false,
    expected_fingerprint: product.document_fingerprint,
    title: product.title,
    description: product.description,
    component_kind: "",
    version,
    versioning_strategy_text,
    lifecycle_text,
    owner,
    suite_ref: product.suite,
    member_products: product.member_products,
    parent_product_ref: None,
    repositories_text,
    tags_text,
    charter_mode,
    charter_preamble,
    charter_why,
    charter_who,
    charter_not,
    charter_path,
    charter_create_if_missing: false,
    requirements,
    connections,
    attributes,
    original: Some(original),
    return_to: SelectedProduct(product.bundle_label, product.document_path),
  }
}

///|
/// Builds an edit draft from an existing `DeclaredComponent` (either child of a
/// parent product or standalone).
pub fn ProductStudioDraft::from_component(
  component : @app.DeclaredComponent,
  parent_product~ : @app.ProductRef?,
  focus_charter~ : Bool = false,
) -> ProductStudioDraft {
  let (
    orig_charter_mode,
    charter_preamble,
    charter_why,
    charter_who,
    charter_not,
    charter_path,
  ) = charter_fields_from_status(component.charter, false)
  let charter_mode = if focus_charter && orig_charter_mode is NoCharter {
    Inline
  } else {
    orig_charter_mode
  }
  let component_kind = component.kind.unwrap_or("")
  let version = component.version.unwrap_or("")
  let versioning_strategy_text = match component.versioning_strategy {
    Some(v) => v.label()
    None => ""
  }
  let lifecycle_text = match component.lifecycle {
    Some(l) => l.label()
    None => ""
  }
  let owner = component.owner.unwrap_or("")
  let repositories_text = join_lines(component.repositories)
  let requirements = requirement_rows_from_docs(component.requirements)
  let connections = connection_rows_from_report(component.connections)
  let attributes = attribute_rows_from_report(component.attributes)
  let original = snapshot_of_fields(
    component.title,
    component.description,
    component_kind,
    version,
    versioning_strategy_text,
    lifecycle_text,
    owner,
    None,
    [],
    parent_product,
    repositories_text,
    "",
    orig_charter_mode,
    charter_preamble,
    charter_why,
    charter_who,
    charter_not,
    charter_path,
    requirements,
    connections,
    attributes,
  )
  let return_to : ProductsSelection = match parent_product {
    Some(parent) => SelectedProduct(parent.bundle_label, parent.document_path)
    None =>
      SelectedStandaloneComponent(
        component.bundle_label,
        component.document_path,
      )
  }
  {
    is_create: false,
    kind: Component,
    bundle_dir: component.bundle_label,
    document_path: component.document_path,
    bootstrap_bundle: false,
    bundle_choice: ExistingBundle(component.bundle_label),
    bundle_dir_touched: true,
    doc_path_touched: true,
    bootstrap_bundle_touched: false,
    expected_fingerprint: component.document_fingerprint,
    title: component.title,
    description: component.description,
    component_kind,
    version,
    versioning_strategy_text,
    lifecycle_text,
    owner,
    suite_ref: None,
    member_products: [],
    parent_product_ref: parent_product,
    repositories_text,
    tags_text: "",
    charter_mode,
    charter_preamble,
    charter_why,
    charter_who,
    charter_not,
    charter_path,
    charter_create_if_missing: false,
    requirements,
    connections,
    attributes,
    original: Some(original),
    return_to,
  }
}

///|
/// Validates client-side authoring invariants shown live in the studio footer.
pub fn ProductStudioDraft::validation_issues(
  self : ProductStudioDraft,
) -> ReadOnlyArray[ProductDraftIssue] {
  let issues : Array[ProductDraftIssue] = []
  if self.title.trim().is_empty() {
    issues.push({ field: "title", message: "Title is required.", })
  }
  if self.is_create {
    if self.bundle_dir.trim().is_empty() {
      issues.push({
        field: "bundle_dir",
        message: "Bundle directory is required.",
      })
    }
    let trimmed_path = self.document_path.trim().to_owned()
    if trimmed_path.is_empty() || !trimmed_path.to_lower().has_suffix(".md") {
      issues.push({
        field: "document_path",
        message: "Document path must end with .md.",
      })
    }
  }
  if self.charter_mode is Linked && self.charter_path.trim().is_empty() {
    issues.push({
      field: "charter_path",
      message: "Linked charter document path is required.",
    })
  }
  for idx, row in self.requirements {
    let trimmed_path = row.path.trim().to_owned()
    if trimmed_path.is_empty() || !trimmed_path.to_lower().has_suffix(".md") {
      issues.push({
        field: "requirements[\{idx}]",
        message: "Requirements document path must end with .md.",
      })
    }
    if row.is_scaffold && row.title.trim().is_empty() {
      issues.push({
        field: "requirements[\{idx}]",
        message: "New requirements document requires a title.",
      })
    }
  }
  for idx, row in self.connections {
    if !row.from_depends_on {
      if row.relation.trim().is_empty() {
        issues.push({
          field: "connections[\{idx}]",
          message: "Connection relation is required.",
        })
      }
      if row.target is RawPath(raw~) && raw.trim().is_empty() {
        issues.push({
          field: "connections[\{idx}]",
          message: "Connection target is required.",
        })
      }
    }
  }
  let seen_keys : Array[String] = []
  for idx, row in self.attributes {
    let trimmed_key = row.key.trim().to_owned()
    if trimmed_key.is_empty() {
      issues.push({
        field: "attributes[\{idx}]",
        message: "Custom attribute key is required.",
      })
      continue
    }
    let lower = trimmed_key.to_lower()
    if seen_keys.iter().any(k => k == lower) {
      issues.push({
        field: "attributes[\{idx}]",
        message: "Duplicate custom attribute key \"\{trimmed_key}\".",
      })
    } else {
      seen_keys.push(lower)
    }
    if row.is_scalar {
      if !is_valid_attribute_key_syntax(trimmed_key) {
        issues.push({
          field: "attributes[\{idx}]",
          message: "Invalid custom attribute key \"\{trimmed_key}\". Use letters, digits, hyphens, or underscores.",
        })
      } else if is_reserved_product_attribute_key(trimmed_key) {
        issues.push({
          field: "attributes[\{idx}]",
          message: "Attribute key \"\{trimmed_key}\" is reserved by OKF or ProductProfile.",
        })
      }
    }
  }
  ReadOnlyArray::from_array(issues)
}

///|
/// True when local draft validation has zero blocking errors.
pub fn ProductStudioDraft::can_save(self : ProductStudioDraft) -> Bool {
  self.validation_issues().is_empty()
}

///|
fn draft_charter_value(
  mode : DraftCharterMode,
  preamble : String,
  why : String,
  who : String,
  not_do : String,
  path : String,
  create_if_missing : Bool,
) -> @app.CharterDraft? {
  match mode {
    NoCharter => None
    Inline => {
      let trimmed_preamble = preamble.trim().to_owned()
      let why_opt = non_empty_opt(why)
      let who_opt = non_empty_opt(who)
      let not_opt = non_empty_opt(not_do)
      if trimmed_preamble.is_empty() &&
        why_opt is None &&
        who_opt is None &&
        not_opt is None {
        None
      } else {
        Some(
          Inline(
            preamble=trimmed_preamble,
            why_it_exists=why_opt,
            who_it_serves=who_opt,
            what_it_does_not_do=not_opt,
          ),
        )
      }
    }
    Linked =>
      match non_empty_opt(path) {
        Some(p) => Some(Linked(path=p, create_if_missing~))
        None => None
      }
  }
}

///|
fn draft_requirement_list(
  rows : ReadOnlyArray[DraftRequirementRow],
) -> ReadOnlyArray[@app.RequirementDraft] {
  let out : Array[@app.RequirementDraft] = []
  for row in rows {
    let trimmed_path = row.path.trim().to_owned()
    if trimmed_path.is_empty() {
      continue
    }
    if row.is_scaffold {
      out.push(
        ScaffoldNew(
          title=row.title.trim().to_owned(),
          path=trimmed_path,
          version=non_empty_opt(row.version),
          date=non_empty_opt(row.date),
          status=non_empty_opt(row.status),
        ),
      )
    } else {
      out.push(LinkExisting(bundle_label=row.bundle_label, path=trimmed_path))
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn draft_connection_list(
  rows : ReadOnlyArray[DraftConnectionRow],
) -> ReadOnlyArray[@app.ConnectionDraft] {
  let out : Array[@app.ConnectionDraft] = []
  for row in rows {
    if row.from_depends_on {
      continue
    }
    let rel = row.relation.trim().to_owned()
    if rel.is_empty() {
      continue
    }
    if row.target is RawPath(raw~) && raw.trim().is_empty() {
      continue
    }
    out.push({
      target: row.target,
      relation: rel,
      protocol: non_empty_opt(row.protocol),
      description: non_empty_opt(row.description),
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
fn[T : Eq] diff_opt_field(orig : T?, cur : T?) -> @app.FieldPatchDto[T] {
  if orig == cur {
    Keep
  } else {
    match cur {
      Some(v) => Set(v)
      None => Clear
    }
  }
}

///|
fn[T : Eq] diff_array_field(
  orig : ReadOnlyArray[T],
  cur : ReadOnlyArray[T],
) -> @app.FieldPatchDto[ReadOnlyArray[T]] {
  if orig == cur {
    Keep
  } else if cur.is_empty() {
    Clear
  } else {
    Set(cur)
  }
}

///|
/// Translates the studio draft into a wire `@app.ProductSaveMode` (`Create` or
/// sparse lossless `Update`).
pub fn ProductStudioDraft::to_save_mode(
  self : ProductStudioDraft,
) -> @app.ProductSaveMode {
  if self.is_create {
    let attrs : Array[@app.ResourceAttribute] = []
    for row in self.attributes {
      let key = row.key.trim().to_owned()
      if row.is_scalar && !key.is_empty() {
        attrs.push({ key, value: row.value, is_scalar: true, })
      }
    }
    Create({
      kind: self.kind,
      bundle_dir: self.bundle_dir.trim().to_owned(),
      document_path: self.document_path.trim().to_owned(),
      bootstrap_bundle: self.bootstrap_bundle,
      title: self.title.trim().to_owned(),
      description: non_empty_opt(self.description),
      component_kind: if self.kind is Component {
        non_empty_opt(self.component_kind)
      } else {
        None
      },
      version: non_empty_opt(self.version),
      versioning_strategy: @app.VersioningStrategy::of_text(
        self.versioning_strategy_text,
      ),
      lifecycle: @app.ProductLifecycle::of_text(self.lifecycle_text),
      owner: non_empty_opt(self.owner),
      suite: if self.kind is Product {
        self.suite_ref
      } else {
        None
      },
      member_products: if self.kind is Suite {
        self.member_products
      } else {
        []
      },
      parent_product: if self.kind is Component {
        self.parent_product_ref
      } else {
        None
      },
      repositories: parse_lines(self.repositories_text),
      tags: if self.kind is Component {
        []
      } else {
        parse_csv(self.tags_text)
      },
      charter: draft_charter_value(
        self.charter_mode,
        self.charter_preamble,
        self.charter_why,
        self.charter_who,
        self.charter_not,
        self.charter_path,
        self.charter_create_if_missing,
      ),
      requirements: draft_requirement_list(self.requirements),
      connections: draft_connection_list(self.connections),
      depends_on: [],
      attributes: ReadOnlyArray::from_array(attrs),
    })
  } else {
    let fp = self.expected_fingerprint.unwrap_or("")
    let base = @app.UpdateProductPatch::empty(
      bundle_label=self.bundle_dir,
      document_path=self.document_path,
      expected_fingerprint=fp,
    )
    guard self.original is Some(orig) else { return Update(base) }
    let title_patch : @app.FieldPatchDto[String] = if self.title
      .trim()
      .to_owned() ==
      orig.title.trim().to_owned() {
      Keep
    } else {
      Set(self.title.trim().to_owned())
    }
    let desc_patch = diff_opt_field(
      non_empty_opt(orig.description),
      non_empty_opt(self.description),
    )
    let comp_kind_patch : @app.FieldPatchDto[String] = if self.kind is Component {
      diff_opt_field(
        non_empty_opt(orig.component_kind),
        non_empty_opt(self.component_kind),
      )
    } else {
      Keep
    }
    let version_patch = diff_opt_field(
      non_empty_opt(orig.version),
      non_empty_opt(self.version),
    )
    let strat_patch = diff_opt_field(
      @app.VersioningStrategy::of_text(orig.versioning_strategy_text),
      @app.VersioningStrategy::of_text(self.versioning_strategy_text),
    )
    let lifecycle_patch = diff_opt_field(
      @app.ProductLifecycle::of_text(orig.lifecycle_text),
      @app.ProductLifecycle::of_text(self.lifecycle_text),
    )
    let owner_patch = diff_opt_field(
      non_empty_opt(orig.owner),
      non_empty_opt(self.owner),
    )
    let suite_patch : @app.FieldPatchDto[@app.ProductRef] = if self.kind
      is Product {
      diff_opt_field(orig.suite_ref, self.suite_ref)
    } else {
      Keep
    }
    let members_patch : @app.FieldPatchDto[ReadOnlyArray[@app.ProductRef]] = if self.kind
      is Suite {
      diff_array_field(orig.member_products, self.member_products)
    } else {
      Keep
    }
    let parent_patch : @app.FieldPatchDto[@app.ProductRef] = if self.kind
      is Component {
      diff_opt_field(orig.parent_product_ref, self.parent_product_ref)
    } else {
      Keep
    }
    let repos_patch = diff_array_field(
      parse_lines(orig.repositories_text),
      parse_lines(self.repositories_text),
    )
    let tags_patch : @app.FieldPatchDto[ReadOnlyArray[String]] = if self.kind
      is Component {
      Keep
    } else {
      diff_array_field(parse_csv(orig.tags_text), parse_csv(self.tags_text))
    }
    let orig_charter = draft_charter_value(
      orig.charter_mode,
      orig.charter_preamble,
      orig.charter_why,
      orig.charter_who,
      orig.charter_not,
      orig.charter_path,
      false,
    )
    let cur_charter = draft_charter_value(
      self.charter_mode,
      self.charter_preamble,
      self.charter_why,
      self.charter_who,
      self.charter_not,
      self.charter_path,
      self.charter_create_if_missing,
    )
    let charter_patch = diff_opt_field(orig_charter, cur_charter)
    let reqs_patch = diff_array_field(
      draft_requirement_list(orig.requirements),
      draft_requirement_list(self.requirements),
    )
    let conns_patch = diff_array_field(
      draft_connection_list(orig.connections),
      draft_connection_list(self.connections),
    )
    let attrs_remove : Array[String] = []
    for orig_row in orig.attributes {
      let still_present = self.attributes
        .iter()
        .any(r => r.key.trim().to_owned() == orig_row.key)
      if !still_present {
        attrs_remove.push(orig_row.key)
      }
    }
    let attrs_upsert : Array[@app.ResourceAttribute] = []
    for row in self.attributes {
      let key = row.key.trim().to_owned()
      if !row.is_scalar || key.is_empty() {
        continue
      }
      let unchanged = orig.attributes
        .iter()
        .any(o => o.is_scalar && o.key == key && o.value == row.value)
      if !unchanged {
        attrs_upsert.push({ key, value: row.value, is_scalar: true, })
      }
    }
    Update({
      bundle_label: self.bundle_dir,
      document_path: self.document_path,
      expected_fingerprint: fp,
      title: title_patch,
      description: desc_patch,
      component_kind: comp_kind_patch,
      version: version_patch,
      versioning_strategy: strat_patch,
      lifecycle: lifecycle_patch,
      owner: owner_patch,
      suite: suite_patch,
      member_products: members_patch,
      parent_product: parent_patch,
      repositories: repos_patch,
      tags: tags_patch,
      charter: charter_patch,
      requirements: reqs_patch,
      connections: conns_patch,
      depends_on: Keep,
      attributes_upsert: ReadOnlyArray::from_array(attrs_upsert),
      attributes_remove: ReadOnlyArray::from_array(attrs_remove),
    })
  }
}

///|
/// Returns the products load state for one workspace ID.
pub fn Model::products_load(
  self : Model,
  workspace_id : @app.WorkspaceId,
) -> ProductsLoad {
  match self.products.iter().find_first(pair => pair.0 == workspace_id) {
    Some(pair) => pair.1
    None => Idle
  }
}

///|
/// Returns the products load state for the active workspace, or `Idle` when no
/// workspace is active.
pub fn Model::active_products_load(self : Model) -> ProductsLoad {
  match self.active_workspace_id() {
    Some(ws_id) => self.products_load(ws_id)
    None => Idle
  }
}

///|
/// Returns the available `ProductsReport` for the active workspace, if loaded.
pub fn Model::active_products_report(self : Model) -> @app.ProductsReport? {
  match self.active_products_load() {
    Ready(Available(report)) => Some(report)
    _ => None
  }
}

///|
/// Stores the products load state for one workspace ID.
fn Model::with_products_load(
  self : Model,
  workspace_id : @app.WorkspaceId,
  load : ProductsLoad,
) -> Model {
  let next = self.products
    .iter()
    .filter(pair => pair.0 != workspace_id)
    .collect()
  next.push((workspace_id, load))
  { ..self, products: ReadOnlyArray::from_array(next), }
}

///|
/// Ensures `list_products` is requested for `(project_id, workspace_id)` when
/// connected and either not yet loaded or `force` is `true`.
fn Model::ensure_products(
  self : Model,
  project_id : @app.ProjectId,
  workspace_id : @app.WorkspaceId,
  force~ : Bool = false,
) -> (Model, Array[Effect]) {
  guard self.connection is Connected && self.find(project_id) is Some(_) else {
    return (self, [])
  }
  let call : Effect = Call(
    ReadWorkspaceProducts({ project: project_id, workspace: workspace_id, }),
  )
  match self.products_load(workspace_id) {
    Ready(_) if !force => (self, [])
    Ready(_) => (self, [call])
    Loading if !force => (self, [])
    _ => (self.with_products_load(workspace_id, Loading), [call])
  }
}

///|
/// Reconciles `products_selection` against a freshly loaded `ProductsReport`,
/// keeping a product, standalone component, or archived record selected
/// whenever its stable `(bundle_label, document_path)` key still exists.
fn Model::reconcile_products_selection(
  self : Model,
  report : @app.ProductsReport,
) -> ProductsSelection {
  match self.products_selection {
    LandscapeGraph => LandscapeGraph
    CreateDraft => CreateDraft
    EditDraft(b, p) => EditDraft(b, p)
    ArchiveList => ArchiveList
    RecycleBin => RecycleBin
    SelectedProduct(bundle_label, document_path) =>
      if report.products
        .iter()
        .any(p => {
          p.bundle_label == bundle_label && p.document_path == document_path
        }) {
        SelectedProduct(bundle_label, document_path)
      } else {
        LandscapeGraph
      }
    SelectedStandaloneComponent(bundle_label, document_path) =>
      if report.standalone_components
        .iter()
        .any(c => {
          c.bundle_label == bundle_label && c.document_path == document_path
        }) {
        SelectedStandaloneComponent(bundle_label, document_path)
      } else {
        LandscapeGraph
      }
    SelectedCapability(bundle_label, document_path) =>
      if report.capabilities
        .iter()
        .any(c => {
          c.bundle_label == bundle_label && c.document_path == document_path
        }) {
        SelectedCapability(bundle_label, document_path)
      } else if !report.capabilities.is_empty() {
        SelectedCapability(
          report.capabilities[0].bundle_label,
          report.capabilities[0].document_path,
        )
      } else {
        LandscapeGraph
      }
    ArchivedDetail(bundle_label, document_path) =>
      if report.archived_products
        .iter()
        .any(a => {
          a.bundle_label == bundle_label && a.document_path == document_path
        }) ||
        report.archived_components
        .iter()
        .any(a => {
          a.bundle_label == bundle_label && a.document_path == document_path
        }) {
        ArchivedDetail(bundle_label, document_path)
      } else {
        ArchiveList
      }
  }
}

///|
/// Returns the currently selected declared product or suite, if any.
pub fn Model::selected_product(self : Model) -> @app.DeclaredProduct? {
  guard self.active_products_report() is Some(report) else { return None }
  match self.products_selection {
    SelectedProduct(bundle_label, document_path) =>
      report.products
      .iter()
      .find_first(p => {
        p.bundle_label == bundle_label && p.document_path == document_path
      })
    _ => None
  }
}

///|
/// Returns the currently selected declared capability, if any.
pub fn Model::selected_capability(self : Model) -> @app.DeclaredCapability? {
  guard self.active_products_report() is Some(report) else { return None }
  match self.products_selection {
    SelectedCapability(bundle_label, document_path) =>
      report.capabilities
      .iter()
      .find_first(c => {
        c.bundle_label == bundle_label && c.document_path == document_path
      })
    _ => None
  }
}

///|
fn normalize_bundle_label(raw : String) -> String {
  let norm = raw.trim().to_owned().replace_all(old="\\", new="/")
  let no_dot = norm.strip_prefix("./").unwrap_or(norm).to_owned()
  no_dot
  .strip_prefix("/")
  .unwrap_or(no_dot)
  .to_owned()
  .strip_suffix("/")
  .unwrap_or(no_dot.strip_prefix("/").unwrap_or(no_dot).to_owned())
  .to_owned()
}

///|
fn kb_doc_matches_bundle_label(
  kb : @app.WorkspaceKnowledge,
  doc : @app.WireKnowledgeDocument,
  bundle_label : String,
) -> Bool {
  let wanted = normalize_bundle_label(bundle_label)
  if wanted.is_empty() {
    return false
  }
  if normalize_bundle_label(doc.bundle_name.to_string()) == wanted ||
    normalize_bundle_label(doc.bundle_id.to_string()) == wanted {
    return true
  }
  for b in kb.bundles {
    if b.source.id == doc.bundle_id {
      let sp = normalize_bundle_label(b.source.path)
      if sp == wanted ||
        sp.has_suffix("/" + wanted) ||
        normalize_bundle_label(b.source.name.to_string()) == wanted ||
        normalize_bundle_label(b.title) == wanted ||
        normalize_bundle_label(b.source.location.key()) == wanted {
        return true
      }
    }
  }
  false
}

///|
fn kb_doc_exact_bundle_path(
  doc : @app.WireKnowledgeDocument,
  target_path : String,
) -> Bool {
  let norm_doc = doc.bundle_path
    .trim()
    .to_owned()
    .replace_all(old="\\", new="/")
  let norm_target = target_path.trim().to_owned().replace_all(old="\\", new="/")
  let stripped_doc = norm_doc.strip_prefix("/").unwrap_or(norm_doc).to_owned()
  let stripped_target = norm_target
    .strip_prefix("/")
    .unwrap_or(norm_target)
    .to_owned()
  stripped_doc == stripped_target
}

///|
/// Resolves a linked Knowledge document reference `(bundle_label, target_path)`
/// against `kb` without conflating identical paths across different bundles.
fn find_kb_document_by_ref(
  kb : @app.WorkspaceKnowledge,
  bundle_label : String?,
  target_path : String,
) -> @app.WireKnowledgeDocument? {
  // 1. Exact document ID match always wins.
  match kb.documents.iter().find_first(d => d.id == target_path) {
    Some(doc) => return Some(doc)
    None => ()
  }
  // 2. When a bundle label is provided, strictly prefer that bundle.
  match bundle_label {
    Some(bl) if !bl.trim().is_empty() => {
      let in_bundle = kb.documents
        .iter()
        .find_first(d => {
          kb_doc_matches_bundle_label(kb, d, bl) &&
          kb_doc_exact_bundle_path(d, target_path)
        })
      if in_bundle is Some(_) {
        return in_bundle
      }
      // If the bundle exists in `kb`, do not silently open another bundle's file.
      let bundle_known = kb.documents
        .iter()
        .any(d => kb_doc_matches_bundle_label(kb, d, bl))
      if bundle_known {
        return kb.documents
          .iter()
          .find_first(d => {
            kb_doc_matches_bundle_label(kb, d, bl) &&
            matches_catalog_path(target_path, d.bundle_path)
          })
      }
    }
    _ => ()
  }
  // 3. For workspace-relative paths without an explicit bundle_label (e.g.
  //    `kb/alpha/docs/prd.md`), match `<bundle_path>/<doc_path>` before
  //    falling back to bare suffix matching.
  let norm_target = normalize_bundle_label(target_path)
  for d in kb.documents {
    let doc_rel = d.bundle_path.trim().to_owned().replace_all(old="\\", new="/")
    let doc_rel = doc_rel.strip_prefix("/").unwrap_or(doc_rel).to_owned()
    for b in kb.bundles {
      if b.source.id == d.bundle_id {
        let bp = normalize_bundle_label(b.source.path)
        if !bp.is_empty() && norm_target == "\{bp}/\{doc_rel}" {
          return Some(d)
        }
        let loc_key = normalize_bundle_label(b.source.location.key())
        if !loc_key.is_empty() &&
          loc_key != "." &&
          norm_target == "\{loc_key}/\{doc_rel}" {
          return Some(d)
        }
      }
    }
  }
  // 4. Fallback for bare bundle-relative paths.
  kb.documents
  .iter()
  .find_first(d => matches_catalog_path(target_path, d.bundle_path))
}

///|
/// Matches a normalized resource path (`kb/demo/capabilities/a.md` or `/capabilities/a.md`)
/// against a bundle-relative `document_path`.
fn matches_catalog_path(target : String, document_path : String) -> Bool {
  let norm_target = target.trim().to_owned().replace_all(old="\\", new="/")
  let norm_doc = document_path.trim().to_owned().replace_all(old="\\", new="/")
  if norm_target == norm_doc {
    return true
  }
  let stripped_doc = norm_doc.strip_prefix("/").unwrap_or(norm_doc).to_owned()
  let stripped_target = norm_target
    .strip_prefix("/")
    .unwrap_or(norm_target)
    .to_owned()
  stripped_target == stripped_doc ||
  stripped_target.has_suffix("/" + stripped_doc) ||
  stripped_doc.has_suffix("/" + stripped_target)
}

///|
/// Resolves a linked product, component, or capability path from a Today work
/// item against a loaded `ProductsReport`.
fn resolve_products_selection_for_path(
  report : @app.ProductsReport,
  target_path : String,
  prefer_capability~ : Bool,
) -> (ProductsMode, ProductsSelection)? {
  if prefer_capability {
    for cap in report.capabilities {
      if matches_catalog_path(target_path, cap.document_path) {
        return Some(
          (
            Capabilities,
            SelectedCapability(cap.bundle_label, cap.document_path),
          ),
        )
      }
    }
  }
  for prod in report.products {
    if matches_catalog_path(target_path, prod.document_path) {
      return Some(
        (Catalog, SelectedProduct(prod.bundle_label, prod.document_path)),
      )
    }
    for comp in prod.components {
      if matches_catalog_path(target_path, comp.document_path) {
        return Some(
          (Catalog, SelectedProduct(prod.bundle_label, prod.document_path)),
        )
      }
    }
  }
  for comp in report.standalone_components {
    if matches_catalog_path(target_path, comp.document_path) {
      return Some(
        (
          Catalog,
          SelectedStandaloneComponent(comp.bundle_label, comp.document_path),
        ),
      )
    }
  }
  if !prefer_capability {
    for cap in report.capabilities {
      if matches_catalog_path(target_path, cap.document_path) {
        return Some(
          (
            Capabilities,
            SelectedCapability(cap.bundle_label, cap.document_path),
          ),
        )
      }
    }
  }
  None
}

///|
/// Returns the currently selected standalone component, if any.
pub fn Model::selected_standalone_component(
  self : Model,
) -> @app.DeclaredComponent? {
  guard self.active_products_report() is Some(report) else { return None }
  match self.products_selection {
    SelectedStandaloneComponent(bundle_label, document_path) =>
      report.standalone_components
      .iter()
      .find_first(c => {
        c.bundle_label == bundle_label && c.document_path == document_path
      })
    _ => None
  }
}

///|
/// Returns the currently selected archived product, suite, or component, if any.
pub fn Model::selected_archived_resource(
  self : Model,
) -> @app.ArchivedProductResource? {
  guard self.active_products_report() is Some(report) else { return None }
  match self.products_selection {
    ArchivedDetail(bundle_label, document_path) =>
      match
        report.archived_products
        .iter()
        .find_first(a => {
          a.bundle_label == bundle_label && a.document_path == document_path
        }) {
        Some(a) => Some(a)
        None =>
          report.archived_components
          .iter()
          .find_first(a => {
            a.bundle_label == bundle_label && a.document_path == document_path
          })
      }
    _ => None
  }
}

///|
/// Finds any component (owned by a product or standalone) and its optional
/// parent product reference inside `report`.
fn find_component_in_report(
  report : @app.ProductsReport,
  bundle_label : String,
  document_path : String,
) -> (@app.DeclaredComponent, @app.ProductRef?)? {
  for p in report.products {
    for c in p.components {
      if c.bundle_label == bundle_label && c.document_path == document_path {
        let parent_ref : @app.ProductRef = {
          title: p.title,
          bundle_label: p.bundle_label,
          document_path: p.document_path,
        }
        return Some((c, Some(parent_ref)))
      }
    }
  }
  for c in report.standalone_components {
    if c.bundle_label == bundle_label && c.document_path == document_path {
      return Some((c, None))
    }
  }
  None
}

///|
/// The declared type of the active product, suite or component at a path of the
/// report, or `None` for a resource of a built-in type.
pub fn declared_type_in_report(
  report : @app.ProductsReport,
  bundle_label : String,
  document_path : String,
) -> @app.DeclaredType? {
  for p in report.products {
    if p.bundle_label == bundle_label && p.document_path == document_path {
      return p.declared_type
    }
  }
  match find_component_in_report(report, bundle_label, document_path) {
    Some((component, _)) => component.declared_type
    None => None
  }
}

///|
fn Model::with_products_draft(
  self : Model,
  draft : ProductStudioDraft,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let next_pa : ProductsAuthoringState = {
    ..pa,
    draft: Some(draft),
    draft_revision: pa.draft_revision + 1L,
    assist: invalidate_assist_on_draft_edit(pa.assist),
    error: None,
    fingerprint_conflict: None,
  }
  if pa.studio_tab is OkfMarkdown {
    let model_with_draft = { ..self, products_authoring: next_pa, }
    model_with_draft.request_product_preview()
  } else {
    (
      { ..self, products_authoring: { ..next_pa, preview_load: PreviewIdle, }, },
      [],
    )
  }
}

///|
fn Model::request_product_preview(self : Model) -> (Model, Array[Effect]) {
  guard self.products_authoring.draft is Some(draft) else { return (self, []) }
  guard self.active_workspace_ref() is Some(ws_ref) else { return (self, []) }
  let next_seq = self.products_authoring.preview_seq + 1
  let next_pa : ProductsAuthoringState = {
    ..self.products_authoring,
    preview_seq: next_seq,
    preview_load: PreviewLoading(next_seq),
  }
  let req : @app.PreviewProductDraftRequest = {
    workspace: ws_ref,
    mode: draft.to_save_mode(),
    precondition: None,
  }
  (
    { ..self, products_authoring: next_pa, },
    [Call(PreviewProductDraft(next_seq, req))],
  )
}

///|
fn[T] replace_at(
  items : ReadOnlyArray[T],
  index : Int32,
  value : T,
) -> ReadOnlyArray[T] {
  let out : Array[T] = []
  for i, item in items {
    if i == index {
      out.push(value)
    } else {
      out.push(item)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn[T] remove_at(items : ReadOnlyArray[T], index : Int32) -> ReadOnlyArray[T] {
  let out : Array[T] = []
  for i, item in items {
    if i != index {
      out.push(item)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn selection_for_applied_target(
  report : @app.ProductsReport,
  selected_bundle : String?,
  selected_path : String?,
  fallback : ProductsSelection,
) -> ProductsSelection {
  match (selected_bundle, selected_path) {
    (Some(b), Some(p)) => {
      if report.products
        .iter()
        .any(item => item.bundle_label == b && item.document_path == p) {
        return SelectedProduct(b, p)
      }
      if report.standalone_components
        .iter()
        .any(c => c.bundle_label == b && c.document_path == p) {
        return SelectedStandaloneComponent(b, p)
      }
      for prod in report.products {
        if prod.components
          .iter()
          .any(c => c.bundle_label == b && c.document_path == p) {
          return SelectedProduct(prod.bundle_label, prod.document_path)
        }
      }
      if report.archived_products
        .iter()
        .any(a => a.bundle_label == b && a.document_path == p) ||
        report.archived_components
        .iter()
        .any(a => a.bundle_label == b && a.document_path == p) {
        return ArchivedDetail(b, p)
      }
      fallback
    }
    _ => fallback
  }
}

///|
/// Pure transition handler for `ProductsAction(msg)`.
fn step_products_msg(
  model : Model,
  action : ProductsMsg,
) -> (Model, Array[Effect]) {
  let pa = model.products_authoring
  match action {
    SetQuery(query) => ({ ..model, products_authoring: { ..pa, query, }, }, [])
    SetKindFilter(kind_filter) =>
      ({ ..model, products_authoring: { ..pa, kind_filter, }, }, [])
    ToggleNewMenu =>
      (
        {
          ..model,
          products_authoring: { ..pa, new_menu_open: !pa.new_menu_open, },
        },
        [],
      )
    CloseNewMenu =>
      ({ ..model, products_authoring: { ..pa, new_menu_open: false, }, }, [])
    StartCreate(kind~, suite~, parent_product~, default_bundle~) => {
      let draft = ProductStudioDraft::new_create(
        kind~,
        report=model.active_products_report(),
        suite~,
        parent_product~,
        default_bundle~,
        return_to=match model.products_selection {
          CreateDraft | EditDraft(_, _) => LandscapeGraph
          other => other
        },
      )
      (
        {
          ..model,
          products_mode: model.products_mode.for_catalog(),
          products_selection: CreateDraft,
          products_authoring: open_studio_draft(pa, draft),
        },
        [],
      )
    }
    StartEditProduct(bundle_label~, document_path~, focus_charter~) => {
      guard model.active_products_report() is Some(report) else {
        return (model, [])
      }
      guard report.products
        .iter()
        .find_first(p => {
          p.bundle_label == bundle_label && p.document_path == document_path
        })
        is Some(prod) else {
        return (model, [])
      }
      if prod.access is ReadOnly {
        return (
          {
            ..model,
            products_authoring: {
              ..pa,
              error: Some(
                "\"\{prod.title}\" comes from a read-only or mounted source and cannot be edited here.",
              ),
            },
          },
          [],
        )
      }
      let draft = ProductStudioDraft::from_product(prod, focus_charter~)
      (
        {
          ..model,
          products_mode: model.products_mode.for_catalog(),
          products_selection: EditDraft(bundle_label, document_path),
          products_authoring: open_studio_draft(pa, draft),
        },
        [],
      )
    }
    StartEditComponent(bundle_label~, document_path~, focus_charter~) => {
      guard model.active_products_report() is Some(report) else {
        return (model, [])
      }
      guard find_component_in_report(report, bundle_label, document_path)
        is Some((comp, parent_ref)) else {
        return (model, [])
      }
      if comp.access is ReadOnly {
        return (
          {
            ..model,
            products_authoring: {
              ..pa,
              error: Some(
                "\"\{comp.title}\" comes from a read-only or mounted source and cannot be edited here.",
              ),
            },
          },
          [],
        )
      }
      let draft = ProductStudioDraft::from_component(
        comp,
        parent_product=parent_ref,
        focus_charter~,
      )
      (
        {
          ..model,
          products_mode: model.products_mode.for_catalog(),
          products_selection: EditDraft(bundle_label, document_path),
          products_authoring: open_studio_draft(pa, draft),
        },
        [],
      )
    }
    CancelDraft => {
      let target = match pa.draft {
        Some(d) => d.return_to
        None => LandscapeGraph
      }
      let reconciled = match model.active_products_report() {
        Some(report) =>
          { ..model, products_selection: target, }.reconcile_products_selection(
            report,
          )
        None => target
      }
      (
        {
          ..model,
          products_selection: reconciled,
          products_authoring: {
            ..pa,
            draft: None,
            active_form_id: "",
            draft_revision: 0L,
            assist: ProductFormAssistState::initial(),
            studio_tab: Form,
            preview_load: PreviewIdle,
            error: None,
            fingerprint_conflict: None,
          },
        },
        [],
      )
    }
    SelectStudioTab(tab) => {
      let next_model = {
        ..model,
        products_authoring: { ..pa, studio_tab: tab, },
      }
      match tab {
        Form => (next_model, [])
        OkfMarkdown => next_model.request_product_preview()
      }
    }
    RefreshPreview => model.request_product_preview()
    SetDraftKind(kind) => {
      guard pa.draft is Some(draft) && draft.is_create else {
        return (model, [])
      }
      let writable = match model.active_products_report() {
        Some(r) => r.writable_bundles
        None => []
      }
      let fallback = match kind {
        Product => "product"
        Suite => "suite"
        Component => "component"
      }
      let slug = slugify_product_name(draft.title, fallback~)
      let (next_bundle, next_bootstrap) = if draft.bundle_choice
        is Preset(PerResourceKb) {
        let dir = "kb/\{slug}"
        (dir, !writable.iter().any(b => b == dir))
      } else {
        (draft.bundle_dir, draft.bootstrap_bundle)
      }
      let next_parent = if kind is Component {
        draft.parent_product_ref
      } else {
        None
      }
      let next_path = if draft.doc_path_touched {
        draft.document_path
      } else {
        default_doc_path_for(
          kind,
          draft.title,
          next_bundle,
          next_bootstrap,
          next_parent,
        )
      }
      model.with_products_draft({
        ..draft,
        kind,
        bundle_dir: next_bundle,
        bootstrap_bundle: next_bootstrap,
        document_path: next_path,
        component_kind: if kind is Component && draft.component_kind.is_empty() {
          "service"
        } else {
          draft.component_kind
        },
      })
    }
    SetDraftBundleDir(bundle_dir) => {
      guard pa.draft is Some(draft) && draft.is_create else {
        return (model, [])
      }
      let writable = match model.active_products_report() {
        Some(r) => r.writable_bundles
        None => []
      }
      let trimmed = bundle_dir.trim().to_owned()
      let is_existing = writable.iter().any(b => b == trimmed)
      let next_bootstrap = if draft.bootstrap_bundle_touched {
        draft.bootstrap_bundle
      } else {
        !is_existing
      }
      let next_path = if draft.doc_path_touched {
        draft.document_path
      } else {
        default_doc_path_for(
          draft.kind,
          draft.title,
          trimmed,
          next_bootstrap,
          draft.parent_product_ref,
        )
      }
      model.with_products_draft({
        ..draft,
        bundle_dir,
        bundle_choice: CustomBundlePath,
        bundle_dir_touched: true,
        bootstrap_bundle: next_bootstrap,
        document_path: next_path,
      })
    }
    SelectDraftBundlePreset(preset) => {
      guard pa.draft is Some(draft) && draft.is_create else {
        return (model, [])
      }
      let writable = match model.active_products_report() {
        Some(r) => r.writable_bundles
        None => []
      }
      let fallback = match draft.kind {
        Product => "product"
        Suite => "suite"
        Component => "component"
      }
      let slug = slugify_product_name(draft.title, fallback~)
      let next_bundle = preset.bundle_dir(slug~)
      let next_bootstrap = !writable.iter().any(b => b == next_bundle)
      let next_path = if draft.doc_path_touched {
        draft.document_path
      } else {
        default_doc_path_for(
          draft.kind,
          draft.title,
          next_bundle,
          next_bootstrap,
          draft.parent_product_ref,
        )
      }
      model.with_products_draft({
        ..draft,
        bundle_dir: next_bundle,
        bundle_choice: Preset(preset),
        bundle_dir_touched: !(preset is PerResourceKb),
        bootstrap_bundle_touched: false,
        bootstrap_bundle: next_bootstrap,
        document_path: next_path,
      })
    }
    SelectDraftExistingBundle(bundle_dir) => {
      guard pa.draft is Some(draft) && draft.is_create else {
        return (model, [])
      }
      let trimmed = bundle_dir.trim().to_owned()
      let choice : DraftBundleChoice = if trimmed ==
        @app.canonical_workspace_bundle_dir {
        Preset(WorkspaceKb)
      } else if trimmed == @app.canonical_docs_bundle_dir {
        Preset(DocsKb)
      } else {
        ExistingBundle(trimmed)
      }
      let next_path = if draft.doc_path_touched {
        draft.document_path
      } else {
        default_doc_path_for(
          draft.kind,
          draft.title,
          trimmed,
          false,
          draft.parent_product_ref,
        )
      }
      model.with_products_draft({
        ..draft,
        bundle_dir: trimmed,
        bundle_choice: choice,
        bundle_dir_touched: true,
        bootstrap_bundle_touched: false,
        bootstrap_bundle: false,
        document_path: next_path,
      })
    }
    OpenCustomBundlePath => {
      guard pa.draft is Some(draft) && draft.is_create else {
        return (model, [])
      }
      model.with_products_draft({
        ..draft,
        bundle_choice: CustomBundlePath,
        bundle_dir_touched: true,
      })
    }
    SetDraftDocumentPath(document_path) => {
      guard pa.draft is Some(draft) && draft.is_create else {
        return (model, [])
      }
      model.with_products_draft({
        ..draft,
        document_path,
        doc_path_touched: true,
      })
    }
    SetDraftBootstrapBundle(bootstrap_bundle) => {
      guard pa.draft is Some(draft) && draft.is_create else {
        return (model, [])
      }
      model.with_products_draft({
        ..draft,
        bootstrap_bundle,
        bootstrap_bundle_touched: true,
      })
    }
    SetDraftTitle(title) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      if !draft.is_create {
        return model.with_products_draft({ ..draft, title, })
      }
      let writable = match model.active_products_report() {
        Some(r) => r.writable_bundles
        None => []
      }
      let placement = draft.to_placement_state()
      match
        @app.resolve_product_create_placement(
          kind=draft.kind,
          title~,
          placement~,
          writable_bundles=writable,
        ) {
        Ok(resolved) =>
          model.with_products_draft({
            ..draft,
            title,
            bundle_dir: resolved.bundle_dir,
            bootstrap_bundle: resolved.bootstrap_bundle,
            document_path: resolved.document_path,
          })
        Err(_) => {
          // Preserve manual choices while still updating title-derived bundle
          // or path where untouched so validation can report the exact issue.
          let slug = slugify_product_name(
            title,
            fallback=match draft.kind {
              Product => "product"
              Suite => "suite"
              Component => "component"
            },
          )
          let derived_bundle = draft.bundle_choice is Preset(PerResourceKb) &&
            !draft.bundle_dir_touched
          let next_bundle = if derived_bundle {
            "kb/\{slug}"
          } else {
            draft.bundle_dir
          }
          let next_bootstrap = if draft.bootstrap_bundle_touched {
            draft.bootstrap_bundle
          } else if derived_bundle {
            !writable.iter().any(b => b == next_bundle)
          } else {
            draft.bootstrap_bundle
          }
          let next_path = if draft.doc_path_touched {
            draft.document_path
          } else {
            default_doc_path_for(
              draft.kind,
              title,
              next_bundle,
              next_bootstrap,
              draft.parent_product_ref,
            )
          }
          model.with_products_draft({
            ..draft,
            title,
            bundle_dir: next_bundle,
            bootstrap_bundle: next_bootstrap,
            document_path: next_path,
          })
        }
      }
    }
    SetDraftDescription(description) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, description, })
    }
    SetDraftComponentKind(component_kind) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, component_kind, })
    }
    SetDraftVersion(version) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, version, })
    }
    SetDraftVersioningStrategy(versioning_strategy_text) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, versioning_strategy_text, })
    }
    SetDraftLifecycle(lifecycle_text) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, lifecycle_text, })
    }
    SetDraftOwner(owner) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, owner, })
    }
    SetDraftSuite(suite_ref) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, suite_ref, })
    }
    ToggleDraftMemberProduct(target) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      let exists = draft.member_products
        .iter()
        .any(m => {
          m.bundle_label == target.bundle_label &&
          m.document_path == target.document_path
        })
      let next_members = if exists {
        ReadOnlyArray::from_array(
          draft.member_products
          .iter()
          .filter(m => {
            !(m.bundle_label == target.bundle_label &&
            m.document_path == target.document_path)
          })
          .collect(),
        )
      } else {
        let arr = draft.member_products.iter().collect()
        arr.push(target)
        ReadOnlyArray::from_array(arr)
      }
      model.with_products_draft({ ..draft, member_products: next_members, })
    }
    SetDraftParentProduct(parent_product_ref) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      let next_path = if draft.is_create && !draft.doc_path_touched {
        default_doc_path_for(
          draft.kind,
          draft.title,
          draft.bundle_dir,
          draft.bootstrap_bundle,
          parent_product_ref,
        )
      } else {
        draft.document_path
      }
      model.with_products_draft({
        ..draft,
        parent_product_ref,
        document_path: next_path,
      })
    }
    SetDraftRepositoriesText(repositories_text) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, repositories_text, })
    }
    SetDraftTagsText(tags_text) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, tags_text, })
    }
    SetDraftCharterMode(charter_mode) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, charter_mode, })
    }
    SetDraftCharterPreamble(charter_preamble) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, charter_preamble, })
    }
    SetDraftCharterWhy(charter_why) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, charter_why, })
    }
    SetDraftCharterWho(charter_who) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, charter_who, })
    }
    SetDraftCharterNot(charter_not) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, charter_not, })
    }
    SetDraftCharterPath(charter_path) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, charter_path, })
    }
    SetDraftCharterCreateIfMissing(charter_create_if_missing) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({ ..draft, charter_create_if_missing, })
    }
    AddDraftRequirement(is_scaffold~) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      let arr = draft.requirements.iter().collect()
      arr.push({
        is_scaffold,
        bundle_label: None,
        path: if is_scaffold {
          "/requirements/v1.md"
        } else {
          "/requirements/"
        },
        title: if is_scaffold {
          "\{draft.title} Requirements"
        } else {
          ""
        },
        version: draft.version,
        date: "",
        status: "draft",
      })
      model.with_products_draft({
        ..draft,
        requirements: ReadOnlyArray::from_array(arr),
      })
    }
    UpdateDraftRequirement(idx, row) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({
        ..draft,
        requirements: replace_at(draft.requirements, idx, row),
      })
    }
    RemoveDraftRequirement(idx) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({
        ..draft,
        requirements: remove_at(draft.requirements, idx),
      })
    }
    AddDraftConnection => {
      guard pa.draft is Some(draft) else { return (model, []) }
      let arr = draft.connections.iter().collect()
      arr.push({
        target: RawPath(raw=""),
        relation: "calls",
        protocol: "",
        description: "",
        from_depends_on: false,
      })
      model.with_products_draft({
        ..draft,
        connections: ReadOnlyArray::from_array(arr),
      })
    }
    UpdateDraftConnection(idx, row) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({
        ..draft,
        connections: replace_at(draft.connections, idx, row),
      })
    }
    RemoveDraftConnection(idx) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({
        ..draft,
        connections: remove_at(draft.connections, idx),
      })
    }
    AddDraftAttribute => {
      guard pa.draft is Some(draft) else { return (model, []) }
      let arr = draft.attributes.iter().collect()
      arr.push({ key: "x-", value: "", is_scalar: true, original_key: None, })
      model.with_products_draft({
        ..draft,
        attributes: ReadOnlyArray::from_array(arr),
      })
    }
    UpdateDraftAttributeKey(idx, key) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      guard idx >= 0 && idx < draft.attributes.length() else {
        return (model, [])
      }
      let cur = draft.attributes[idx]
      guard cur.is_scalar else { return (model, []) }
      model.with_products_draft({
        ..draft,
        attributes: replace_at(draft.attributes, idx, { ..cur, key, }),
      })
    }
    UpdateDraftAttributeValue(idx, value) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      guard idx >= 0 && idx < draft.attributes.length() else {
        return (model, [])
      }
      let cur = draft.attributes[idx]
      guard cur.is_scalar else { return (model, []) }
      model.with_products_draft({
        ..draft,
        attributes: replace_at(draft.attributes, idx, { ..cur, value, }),
      })
    }
    RemoveDraftAttribute(idx) => {
      guard pa.draft is Some(draft) else { return (model, []) }
      model.with_products_draft({
        ..draft,
        attributes: remove_at(draft.attributes, idx),
      })
    }
    SaveDraft => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard pa.draft is Some(draft) else { return (model, []) }
      guard draft.can_save() else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let req : @app.SaveProductResourceRequest = {
        workspace: ws_ref,
        mode: draft.to_save_mode(),
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: SavingDraft,
            error: None,
            notice: None,
            fingerprint_conflict: None,
          },
        },
        [Call(SaveProductResource(req))],
      )
    }
    ReloadDraftFromReport => {
      guard pa.draft is Some(draft) && !draft.is_create else {
        return (model, [])
      }
      guard model.active_products_report() is Some(report) else {
        return (model, [])
      }
      let reloaded : ProductStudioDraft? = match
        report.products
        .iter()
        .find_first(p => {
          p.bundle_label == draft.bundle_dir &&
          p.document_path == draft.document_path
        }) {
        Some(prod) => Some(ProductStudioDraft::from_product(prod))
        None =>
          match
            find_component_in_report(
              report,
              draft.bundle_dir,
              draft.document_path,
            ) {
            Some((comp, parent_ref)) =>
              Some(
                ProductStudioDraft::from_component(
                  comp,
                  parent_product=parent_ref,
                ),
              )
            None => None
          }
      }
      match reloaded {
        Some(next_draft) => {
          let next_pa = open_studio_draft(pa, next_draft)
          (
            {
              ..model,
              products_authoring: {
                ..next_pa,
                notice: Some("Reloaded latest version from disk."),
              },
            },
            [],
          )
        }
        None => (model, [])
      }
    }
    RequestArchive(
      bundle_label~,
      document_path~,
      title~,
      expected_fingerprint~,
      note~,
    ) => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let req : @app.ArchiveProductResourceRequest = {
        workspace: ws_ref,
        bundle_label,
        document_path,
        expected_fingerprint,
        note,
        children: RefuseIfActiveChildren,
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: ArchivingResource(
              bundle_label~,
              document_path~,
              title~,
              expected_fingerprint~,
              note~,
            ),
            error: None,
            notice: None,
            children_prompt: None,
          },
        },
        [Call(ArchiveProductResource(req))],
      )
    }
    RequestBin(bundle_label~, document_path~, title~, expected_fingerprint~) => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let req : @app.BinProductResourceRequest = {
        workspace: ws_ref,
        bundle_label,
        document_path,
        expected_fingerprint,
        children: RefuseIfActiveChildren,
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: BinningResource(
              bundle_label~,
              document_path~,
              title~,
              expected_fingerprint~,
            ),
            error: None,
            notice: None,
            children_prompt: None,
          },
        },
        [Call(BinProductResource(req))],
      )
    }
    ConfirmChildrenCascade => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard pa.children_prompt is Some(prompt) else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let policy : @app.ChildLifecyclePolicy = Cascade(
        expected_children=prompt.children,
      )
      match prompt.action {
        ArchiveAction => {
          let req : @app.ArchiveProductResourceRequest = {
            workspace: ws_ref,
            bundle_label: prompt.bundle_label,
            document_path: prompt.document_path,
            expected_fingerprint: prompt.expected_fingerprint,
            note: prompt.note,
            children: policy,
          }
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                pending_mutation: ArchivingResource(
                  bundle_label=prompt.bundle_label,
                  document_path=prompt.document_path,
                  title=prompt.title,
                  expected_fingerprint=prompt.expected_fingerprint,
                  note=prompt.note,
                ),
                error: None,
              },
            },
            [Call(ArchiveProductResource(req))],
          )
        }
        BinAction => {
          let req : @app.BinProductResourceRequest = {
            workspace: ws_ref,
            bundle_label: prompt.bundle_label,
            document_path: prompt.document_path,
            expected_fingerprint: prompt.expected_fingerprint,
            children: policy,
          }
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                pending_mutation: BinningResource(
                  bundle_label=prompt.bundle_label,
                  document_path=prompt.document_path,
                  title=prompt.title,
                  expected_fingerprint=prompt.expected_fingerprint,
                ),
                error: None,
              },
            },
            [Call(BinProductResource(req))],
          )
        }
      }
    }
    ConfirmChildrenDetach => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard pa.children_prompt is Some(prompt) else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let policy : @app.ChildLifecyclePolicy = Detach(
        expected_children=prompt.children,
      )
      match prompt.action {
        ArchiveAction => {
          let req : @app.ArchiveProductResourceRequest = {
            workspace: ws_ref,
            bundle_label: prompt.bundle_label,
            document_path: prompt.document_path,
            expected_fingerprint: prompt.expected_fingerprint,
            note: prompt.note,
            children: policy,
          }
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                pending_mutation: ArchivingResource(
                  bundle_label=prompt.bundle_label,
                  document_path=prompt.document_path,
                  title=prompt.title,
                  expected_fingerprint=prompt.expected_fingerprint,
                  note=prompt.note,
                ),
                error: None,
              },
            },
            [Call(ArchiveProductResource(req))],
          )
        }
        BinAction => {
          let req : @app.BinProductResourceRequest = {
            workspace: ws_ref,
            bundle_label: prompt.bundle_label,
            document_path: prompt.document_path,
            expected_fingerprint: prompt.expected_fingerprint,
            children: policy,
          }
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                pending_mutation: BinningResource(
                  bundle_label=prompt.bundle_label,
                  document_path=prompt.document_path,
                  title=prompt.title,
                  expected_fingerprint=prompt.expected_fingerprint,
                ),
                error: None,
              },
            },
            [Call(BinProductResource(req))],
          )
        }
      }
    }
    CancelChildrenPrompt =>
      (
        {
          ..model,
          products_authoring: { ..pa, children_prompt: None, error: None, },
        },
        [],
      )
    RequestRestoreArchive(bundle_label~, document_path~, expected_fingerprint~) => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let req : @app.RestoreProductResourceRequest = {
        workspace: ws_ref,
        target: FromArchive(
          bundle_label~,
          document_path~,
          expected_fingerprint~,
        ),
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: RestoringResource,
            error: None,
            notice: None,
          },
        },
        [Call(RestoreProductResource(req))],
      )
    }
    RequestRestoreTrash(entry_id~) => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let req : @app.RestoreProductResourceRequest = {
        workspace: ws_ref,
        target: FromTrash(entry_id~),
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: RestoringResource,
            error: None,
            notice: None,
            purge_confirm: ConfirmNone,
          },
        },
        [Call(RestoreProductResource(req))],
      )
    }
    PromptPurgeSingle(entry_id~) =>
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            purge_confirm: ConfirmSingle(entry_id),
            error: None,
          },
        },
        [],
      )
    PromptEmptyBin =>
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            purge_confirm: ConfirmEmptyAll,
            error: None,
          },
        },
        [],
      )
    CancelPurgeConfirm =>
      (
        { ..model, products_authoring: { ..pa, purge_confirm: ConfirmNone, }, },
        [],
      )
    ConfirmPurgeSingle(entry_id~) => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      let req : @app.PurgeProductTrashRequest = {
        workspace: ws_ref,
        target: Single(entry_id~),
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: PurgingTrash,
            purge_confirm: ConfirmNone,
            error: None,
            notice: None,
          },
        },
        [Call(PurgeProductTrash(req))],
      )
    }
    ConfirmEmptyBin => {
      guard pa.pending_mutation is NoPendingMutation else { return (model, []) }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (model, [])
      }
      guard model.active_products_report() is Some(report) else {
        return (model, [])
      }
      let ids = ReadOnlyArray::from_array(
        report.trashed_items.iter().map(item => item.id).collect(),
      )
      if ids.is_empty() {
        return (
          {
            ..model,
            products_authoring: { ..pa, purge_confirm: ConfirmNone, },
          },
          [],
        )
      }
      let req : @app.PurgeProductTrashRequest = {
        workspace: ws_ref,
        target: All(expected_entry_ids=ids),
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: PurgingTrash,
            purge_confirm: ConfirmNone,
            error: None,
            notice: None,
          },
        },
        [Call(PurgeProductTrash(req))],
      )
    }
    DismissProductsBanner =>
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            error: None,
            notice: None,
            fingerprint_conflict: None,
          },
        },
        [],
      )
  }
}

///|
/// Handles async reply from `preview_product_draft`.
fn step_product_preview_replied(
  model : Model,
  ws_id : @app.WorkspaceId,
  seq : Int32,
  preview : @app.ProductDraftPreview,
) -> (Model, Array[Effect]) {
  guard model.active_workspace_id() == Some(ws_id) &&
    seq == model.products_authoring.preview_seq else {
    return (model, [])
  }
  (
    {
      ..model,
      products_authoring: {
        ..model.products_authoring,
        preview_load: PreviewReady(seq, preview),
      },
    },
    [],
  )
}

///|
/// Handles transport failure from `preview_product_draft`.
fn step_product_preview_failed(
  model : Model,
  ws_id : @app.WorkspaceId,
  seq : Int32,
  reason : String,
) -> (Model, Array[Effect]) {
  guard model.active_workspace_id() == Some(ws_id) &&
    seq == model.products_authoring.preview_seq else {
    return (model, [])
  }
  (
    {
      ..model,
      products_authoring: {
        ..model.products_authoring,
        preview_load: PreviewFailed(seq, reason),
      },
    },
    [],
  )
}

///|
/// Handles reply from any of the five product authoring/lifecycle mutations.
fn step_product_mutation_replied(
  model : Model,
  ws_id : @app.WorkspaceId,
  reply : @app.ProductMutationReply,
) -> (Model, Array[Effect]) {
  guard model.active_workspace_id() == Some(ws_id) else { return (model, []) }
  let pa = model.products_authoring
  let pending = pa.pending_mutation
  match reply {
    Applied(report~, selected_bundle~, selected_path~, ..) => {
      let base = model.with_products_load(ws_id, Ready(Available(report)))
      let fallback : ProductsSelection = match pending {
        SavingDraft => LandscapeGraph
        ArchivingResource(..) => ArchiveList
        BinningResource(..) => RecycleBin
        RestoringResource => LandscapeGraph
        PurgingTrash => RecycleBin
        NoPendingMutation => base.reconcile_products_selection(report)
      }
      let next_sel = selection_for_applied_target(
        report, selected_bundle, selected_path, fallback,
      )
      let notice : String? = match pending {
        SavingDraft => Some("Saved changes.")
        ArchivingResource(title~, ..) => Some("Archived \"\{title}\" in Git.")
        BinningResource(title~, ..) =>
          Some("Moved \"\{title}\" to the recycle bin.")
        RestoringResource => Some("Restored resource.")
        PurgingTrash => Some("Deleted permanently from the recycle bin.")
        NoPendingMutation => None
      }
      (
        {
          ..base,
          products_selection: next_sel,
          products_authoring: {
            ..pa,
            draft: None,
            studio_tab: Form,
            preview_load: PreviewIdle,
            pending_mutation: NoPendingMutation,
            error: None,
            notice,
            fingerprint_conflict: None,
            children_prompt: None,
            purge_confirm: ConfirmNone,
            assist: ProductFormAssistState::initial(),
          },
        },
        [],
      )
    }
    BlockedByActiveChildren(children~) => {
      let prompt : ProductChildrenPrompt? = match pending {
        ArchivingResource(
          bundle_label~,
          document_path~,
          title~,
          expected_fingerprint~,
          note~,
        ) =>
          Some({
            action: ArchiveAction,
            bundle_label,
            document_path,
            title,
            expected_fingerprint,
            note,
            children,
            stale_notice: false,
          })
        BinningResource(
          bundle_label~,
          document_path~,
          title~,
          expected_fingerprint~,
        ) =>
          Some({
            action: BinAction,
            bundle_label,
            document_path,
            title,
            expected_fingerprint,
            note: None,
            children,
            stale_notice: false,
          })
        _ => None
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: NoPendingMutation,
            children_prompt: prompt,
            error: None,
          },
        },
        [],
      )
    }
    ChildSetChanged(current_children~) => {
      let prompt : ProductChildrenPrompt? = match pending {
        ArchivingResource(
          bundle_label~,
          document_path~,
          title~,
          expected_fingerprint~,
          note~,
        ) =>
          Some({
            action: ArchiveAction,
            bundle_label,
            document_path,
            title,
            expected_fingerprint,
            note,
            children: current_children,
            stale_notice: true,
          })
        BinningResource(
          bundle_label~,
          document_path~,
          title~,
          expected_fingerprint~,
        ) =>
          Some({
            action: BinAction,
            bundle_label,
            document_path,
            title,
            expected_fingerprint,
            note: None,
            children: current_children,
            stale_notice: true,
          })
        _ => None
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: NoPendingMutation,
            children_prompt: prompt,
            error: Some(
              "Active children changed on disk. Review the updated list before continuing.",
            ),
          },
        },
        [],
      )
    }
    FingerprintConflict(message~, ..) => {
      let refresh_fx : Array[Effect] = match model.active_workspace_ref() {
        Some(ws_ref) => [Call(ReadWorkspaceProducts(ws_ref))]
        None => []
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: NoPendingMutation,
            error: Some(message),
            fingerprint_conflict: Some(message),
          },
        },
        refresh_fx,
      )
    }
    Refused(code~, message~) => {
      let refresh_fx : Array[Effect] = if code is TrashSetChanged {
        match model.active_workspace_ref() {
          Some(ws_ref) => [Call(ReadWorkspaceProducts(ws_ref))]
          None => []
        }
      } else {
        []
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            pending_mutation: NoPendingMutation,
            error: Some(message),
            children_prompt: None,
            purge_confirm: ConfirmNone,
          },
        },
        refresh_fx,
      )
    }
  }
}

///|
/// Handles transport failure from any product mutation RPC.
fn step_product_mutation_failed(
  model : Model,
  ws_id : @app.WorkspaceId,
  reason : String,
) -> (Model, Array[Effect]) {
  guard model.active_workspace_id() == Some(ws_id) else { return (model, []) }
  (
    {
      ..model,
      products_authoring: {
        ..model.products_authoring,
        pending_mutation: NoPendingMutation,
        error: Some(reason),
      },
    },
    [],
  )
}
