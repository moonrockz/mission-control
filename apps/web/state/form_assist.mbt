// Pure state, on-demand lossless form capture, read-only provider filtering,
// and `UI-1` request/cancel/reconnect/subset-preview state machine for
// Products Studio `Assist form` (`FORM-1`, `FORM-2`, `CHECK-1`, `UI-1`,
// Tasks 4.1–4.3). Pure — zero `extern "js"`, zero DOM, zero transport.

///|
/// Element ID of the Products Studio `Assist form` toggle button.
pub let studio_assist_toggle_id : String = "mc-studio-assist-btn"

///|
/// Element ID of the Assist form guidance input inside the Studio Assist panel.
pub let studio_assist_prompt_id : String = "mc-assist-prompt"

///|
/// Element ID of the Assist form submit button.
pub let studio_assist_submit_id : String = "mc-assist-submit"

///|
/// Element ID of the Assist form live status/alert region.
pub let studio_assist_status_id : String = "mc-assist-status"

///|
/// Element ID of the Assist form capture-issues alert banner in composing state.
pub let studio_assist_issues_id : String = "mc-assist-issues"

///|
/// Element ID of the Assist form subset-preview failure alert in reviewing state.
pub let studio_assist_preview_error_id : String = "mc-assist-preview-error"

///|
/// Element ID of the Assist form apply-selected button.
pub let studio_assist_apply_id : String = "mc-assist-apply-selected"

///|
/// Element ID of the placement-change confirmation checkbox.
pub let studio_assist_confirm_placement_id : String = "mc-assist-confirm-placement"

///|
/// Default user-visible prompt sent when the user runs Assist form without
/// typing custom guidance.
pub let default_form_assist_prompt : String = "Suggest grounded values for the eligible fields of this product form."

///|
/// Identity tuple binding an in-flight or reviewing Assist form request to
/// one exact workspace generation, workspace, open form instance, draft
/// revision, and idempotent `client_request_id` (`UI-1`).
#derive(Eq, Debug)
pub(all) struct FormAssistRequestKey {
  workspace_generation : Int32
  workspace_id : @app.WorkspaceId
  form_id : String
  draft_revision : Int64
  client_request_id : String
}

///|
pub extend FormAssistRequestKey with Eq::{equal, not_equal}

///|
pub extend FormAssistRequestKey with @debug.Debug::{to_repr}

///|
/// Lazy-loaded read-only provider catalog for the Studio Assist panel.
/// Never populated on ordinary navigation or workspace switches (`Task 4.1`).
#derive(Eq, Debug)
pub(all) enum FormAssistProvidersLoad {
  AssistProvidersIdle
  AssistProvidersLoading(Int32)
  AssistProvidersReady(ReadOnlyArray[@app.AgentProviderStatus])
  AssistProvidersFailed(String)
}

///|
pub extend FormAssistProvidersLoad with Eq::{equal, not_equal}

///|
pub extend FormAssistProvidersLoad with @debug.Debug::{to_repr}

///|
/// Subset preview state while confirming selected suggestions before merging
/// into the unsaved Studio draft (`CHECK-1`, `UI-1`).
#derive(Eq, Debug)
pub(all) enum FormAssistSubsetPreviewState {
  SubsetPreviewIdle
  SubsetPreviewPending(
    preview_seq~ : Int32,
    draft_revision~ : Int64,
    selected_fields~ : ReadOnlyArray[@app.ProductFormFieldId],
    candidate_mode~ : @app.ProductSaveMode,
  )
  SubsetPreviewFailed(
    message~ : String,
    findings~ : ReadOnlyArray[@app.ProductFinding],
  )
}

///|
pub extend FormAssistSubsetPreviewState with Eq::{equal, not_equal}

///|
pub extend FormAssistSubsetPreviewState with @debug.Debug::{to_repr}

///|
/// Terminal outcome category surfaced in the Studio Assist live region.
#derive(Eq, Debug)
pub(all) enum FormAssistNoticeKind {
  NoticeNoSuggestions
  NoticeMissingInput
  NoticeRefused
  NoticeCancelled
  NoticeFailed
  NoticeSuperseded
  NoticeMerged
}

///|
pub extend FormAssistNoticeKind with Eq::{equal, not_equal}

///|
pub extend FormAssistNoticeKind with @debug.Debug::{to_repr}

///|
/// Lifecycle phase of the Products Studio `Assist form` workflow (`UI-1`).
#derive(Eq, Debug)
pub(all) enum ProductFormAssistPhase {
  AssistClosed
  AssistComposing
  AssistStarting(
    req_key~ : FormAssistRequestKey,
    request~ : @app.StartAgentSessionRequest,
  )
  AssistReconcilingStart(
    req_key~ : FormAssistRequestKey,
    request~ : @app.StartAgentSessionRequest,
  )
  AssistRunning(
    req_key~ : FormAssistRequestKey,
    session_id~ : String,
    turn_id~ : String,
    read_generation~ : Int32,
    last_sequence~ : Int64,
  )
  AssistCancelling(
    req_key~ : FormAssistRequestKey,
    session_id~ : String,
    turn_id~ : String,
    read_generation~ : Int32,
  )
  AssistReviewing(
    req_key~ : FormAssistRequestKey,
    session_id~ : String,
    outcome~ : @app.ProductFormAssistOutcome,
    suggestions~ : ReadOnlyArray[@app.ProductFormSuggestion],
    findings~ : ReadOnlyArray[@app.ProductFinding],
    placement_impact~ : @app.ProductFormPlacementImpact?,
    selected_fields~ : ReadOnlyArray[@app.ProductFormFieldId],
    dismissed_fields~ : ReadOnlyArray[@app.ProductFormFieldId],
    placement_confirmed~ : Bool,
    sources_expanded~ : Bool,
    preview_state~ : FormAssistSubsetPreviewState,
  )
  AssistTerminalNotice(
    kind~ : FormAssistNoticeKind,
    message~ : String,
    findings~ : ReadOnlyArray[@app.ProductFinding],
    missing_fields~ : ReadOnlyArray[@app.ProductFormFieldId],
    session_id~ : String?,
  )
}

///|
pub extend ProductFormAssistPhase with Eq::{equal, not_equal}

///|
pub extend ProductFormAssistPhase with @debug.Debug::{to_repr}

///|
/// Pure sub-state for Products Studio `Assist form` (isolated from the
/// Agent Sessions drawer and from the OKF Markdown preview tab).
#derive(Eq, Debug)
pub(all) struct ProductFormAssistState {
  phase : ProductFormAssistPhase
  providers : FormAssistProvidersLoad
  providers_gen : Int32
  selected_provider_id : String?
  selected_model : String
  custom_model : Bool
  selected_effort : @app.AgentEffortDto?
  prompt : String
  requested_fields : ReadOnlyArray[@app.ProductFormFieldId]
  capture_issues : ReadOnlyArray[ProductDraftIssue]
  reconciled_terminal_sessions : ReadOnlyArray[String]
}

///|
pub extend ProductFormAssistState with Eq::{equal, not_equal}

///|
pub extend ProductFormAssistState with @debug.Debug::{to_repr}

///|
/// Returns the clean initial `ProductFormAssistState` (zero network reads).
pub fn ProductFormAssistState::initial() -> ProductFormAssistState {
  {
    phase: AssistClosed,
    providers: AssistProvidersIdle,
    providers_gen: 0,
    selected_provider_id: None,
    selected_model: "",
    custom_model: false,
    selected_effort: None,
    prompt: "",
    requested_fields: [],
    capture_issues: [],
    reconciled_terminal_sessions: [],
  }
}

///|
/// Returns true if the Assist panel is open (composing, running, reviewing, or
/// showing a terminal notice).
pub fn ProductFormAssistState::is_open(self : ProductFormAssistState) -> Bool {
  !(self.phase is AssistClosed)
}

///|
/// Returns true if the Assist panel can be dismissed via `Close` or `Escape`
/// (never while actively starting, reconciling, running, or cancelling).
pub fn ProductFormAssistState::is_dismissible(
  self : ProductFormAssistState,
) -> Bool {
  self.phase
  is (AssistComposing | AssistReviewing(..) | AssistTerminalNotice(..))
}

///|
/// Advertised effort levels for the effective provider and selected model
/// (`F7`). Mirrors `AgentsState::efforts`: provider defaults apply ONLY when
/// no explicit model is selected; exact model matches use their advertised
/// effort list; unknown custom model IDs offer no effort overrides.
pub fn ProductFormAssistState::efforts(
  self : ProductFormAssistState,
) -> Array[@app.AgentEffortDto] {
  guard self.effective_provider() is Some(provider) else { return [] }
  let id = self.selected_model.trim().to_owned()
  if !self.custom_model && id.is_empty() {
    return provider.default_efforts
  }
  for option in provider.models {
    if option.id == id {
      return option.efforts
    }
  }
  []
}

///|
/// Returns `selected_effort` only if it is valid for the current effective
/// provider and model; otherwise returns `None` (`F7`).
pub fn ProductFormAssistState::valid_effort(
  self : ProductFormAssistState,
) -> @app.AgentEffortDto? {
  if self.selected_effort is Some(level) && self.efforts().contains(level) {
    self.selected_effort
  } else {
    None
  }
}

///|
/// Shared readiness predicate enforced by both the Assist form UI controls and
/// the `SubmitAssistForm` reducer (`F8`).
pub fn ProductFormAssistState::can_submit(
  self : ProductFormAssistState,
  model : Model,
  draft : ProductStudioDraft,
) -> Bool {
  guard self.phase is AssistComposing else { return false }
  guard model.connection is Connected else { return false }
  guard model.active_workspace_ref() is Some(_) else { return false }
  guard self.effective_provider() is Some(_) else { return false }
  if self.custom_model && self.selected_model.trim().is_empty() {
    return false
  }
  let blanks = draft_blank_eligible_fields(draft)
  !blanks.is_empty() || !self.requested_fields.is_empty()
}

///|
/// Returns the pending `client_request_id` when Studio Assist is waiting on
/// `StartAgentSession` (or reconciling a lost start ack).
pub fn ProductFormAssistState::pending_start_request_id(
  self : ProductFormAssistState,
) -> String? {
  match self.phase {
    AssistStarting(req_key~, ..) | AssistReconcilingStart(req_key~, ..) =>
      Some(req_key.client_request_id)
    _ => None
  }
}

///|
/// Returns the active session ID if Studio Assist is tracking a live or
/// cancelling turn.
pub fn ProductFormAssistState::active_session_id(
  self : ProductFormAssistState,
) -> String? {
  match self.phase {
    AssistRunning(session_id~, ..) | AssistCancelling(session_id~, ..) =>
      Some(session_id)
    _ => None
  }
}

///|
/// Returns the session ID currently being reviewed or tracked.
pub fn ProductFormAssistState::tracked_session_id(
  self : ProductFormAssistState,
) -> String? {
  match self.phase {
    AssistRunning(session_id~, ..)
    | AssistCancelling(session_id~, ..)
    | AssistReviewing(session_id~, ..) => Some(session_id)
    _ => None
  }
}

///|
/// Filters probed providers to those that are `Available(..)` AND permit
/// `ReadOnly` execution (`Task 4.1`).
pub fn read_only_capable_providers(
  providers : ReadOnlyArray[@app.AgentProviderStatus],
) -> ReadOnlyArray[@app.AgentProviderStatus] {
  let out : Array[@app.AgentProviderStatus] = []
  for p in providers {
    if p.availability is Available(..) &&
      p.effective_allowed_mutations.iter().any(m => m is ReadOnly) {
      out.push(p)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Picks the default read-only provider (preferring `is_preferred`, then
/// `is_default`, then the first read-only capable provider).
pub fn pick_default_read_only_provider(
  providers : ReadOnlyArray[@app.AgentProviderStatus],
) -> @app.AgentProviderStatus? {
  let capable = read_only_capable_providers(providers)
  for p in capable {
    if p.is_preferred {
      return Some(p)
    }
  }
  for p in capable {
    if p.is_default {
      return Some(p)
    }
  }
  if capable.length() > 0 {
    Some(capable[0])
  } else {
    None
  }
}

///|
/// Returns the currently selected read-only capable provider, falling back to
/// the default read-only provider when the selection is empty or unavailable.
pub fn ProductFormAssistState::effective_provider(
  self : ProductFormAssistState,
) -> @app.AgentProviderStatus? {
  guard self.providers is AssistProvidersReady(list) else { return None }
  let capable = read_only_capable_providers(list)
  if self.selected_provider_id is Some(sel) {
    for p in capable {
      if p.id == sel {
        return Some(p)
      }
    }
  }
  pick_default_read_only_provider(list)
}

///|
/// Human-readable label for a supported `ProductFormFieldId`.
pub fn form_assist_field_label(field : @app.ProductFormFieldId) -> String {
  match field {
    Title => "Title"
    Description => "Description"
    Owner => "Owner"
    Version => "Version"
    VersioningStrategy => "Versioning strategy"
    Lifecycle => "Lifecycle"
    ComponentKind => "Component kind"
    Tags => "Tags"
    Repositories => "Repositories"
    CharterPreamble => "Charter summary"
    CharterWhy => "Charter: Why it exists"
    CharterWho => "Charter: Who it serves"
    CharterNot => "Charter: What it does not do"
    CustomAttribute(key~) => "Attribute `\{key}`"
  }
}

///|
/// Formats a `ProductFormFieldValue` for inline before/after review display.
pub fn format_form_assist_field_value(
  value : @app.ProductFormFieldValue,
) -> String {
  match value {
    TextValue(s) => s
    VersioningStrategyValue(vs) => vs.label()
    LifecycleValue(lc) => lc.label()
    StringListValue(items) => items.iter().collect().join(", ")
  }
}

///|
/// Reads the current visible text representation of `field` in `draft` for
/// inline current-vs-proposed comparison.
pub fn draft_current_field_display(
  draft : ProductStudioDraft,
  field : @app.ProductFormFieldId,
) -> String? {
  match field {
    Title => non_empty_opt(draft.title)
    Description => non_empty_opt(draft.description)
    Owner => non_empty_opt(draft.owner)
    Version => non_empty_opt(draft.version)
    VersioningStrategy => non_empty_opt(draft.versioning_strategy_text)
    Lifecycle => non_empty_opt(draft.lifecycle_text)
    ComponentKind => non_empty_opt(draft.component_kind)
    Tags => {
      let tags = parse_csv(draft.tags_text)
      if tags.is_empty() {
        None
      } else {
        Some(tags.iter().collect().join(", "))
      }
    }
    Repositories => {
      let repos = parse_lines(draft.repositories_text)
      if repos.is_empty() {
        None
      } else {
        Some(repos.iter().collect().join(", "))
      }
    }
    CharterPreamble => non_empty_opt(draft.charter_preamble)
    CharterWhy => non_empty_opt(draft.charter_why)
    CharterWho => non_empty_opt(draft.charter_who)
    CharterNot => non_empty_opt(draft.charter_not)
    CustomAttribute(key~) => {
      let target_lower = key.trim().to_owned().to_lower()
      for row in draft.attributes {
        if row.is_scalar && row.key.trim().to_owned().to_lower() == target_lower {
          return non_empty_opt(row.value)
        }
      }
      None
    }
  }
}

///|
fn same_assist_field_ci(
  a : @app.ProductFormFieldId,
  b : @app.ProductFormFieldId,
) -> Bool {
  match (a, b) {
    (CustomAttribute(key=ka), CustomAttribute(key=kb)) =>
      ka.trim().to_owned().to_lower() == kb.trim().to_owned().to_lower()
    _ => a == b
  }
}

///|
/// Returns the supported fields of `draft` that are currently blank (and not
/// deliberately cleared on an edit form), eligible automatically by default.
pub fn draft_blank_eligible_fields(
  draft : ProductStudioDraft,
) -> ReadOnlyArray[@app.ProductFormFieldId] {
  let cleared = draft_explicitly_cleared_fields(draft)
  let is_cleared = (f : @app.ProductFormFieldId) => {
    cleared.iter().any(c => same_assist_field_ci(c, f))
  }
  let out : Array[@app.ProductFormFieldId] = []
  let check = (f : @app.ProductFormFieldId, is_blank : Bool) => {
    if is_blank && !is_cleared(f) {
      out.push(f)
    }
  }
  check(Title, draft.title.trim().is_empty())
  check(Description, draft.description.trim().is_empty())
  check(Owner, draft.owner.trim().is_empty())
  check(Version, draft.version.trim().is_empty())
  check(VersioningStrategy, draft.versioning_strategy_text.trim().is_empty())
  check(Lifecycle, draft.lifecycle_text.trim().is_empty())
  if draft.kind is Component {
    check(ComponentKind, draft.component_kind.trim().is_empty())
  } else {
    check(Tags, parse_csv(draft.tags_text).is_empty())
  }
  check(Repositories, parse_lines(draft.repositories_text).is_empty())
  if draft.charter_mode is Inline {
    check(CharterPreamble, draft.charter_preamble.trim().is_empty())
    check(CharterWhy, draft.charter_why.trim().is_empty())
    check(CharterWho, draft.charter_who.trim().is_empty())
    check(CharterNot, draft.charter_not.trim().is_empty())
  }
  for row in draft.attributes {
    let key = row.key.trim().to_owned()
    if row.is_scalar &&
      @app.is_valid_form_custom_attribute_key(key) &&
      row.value.trim().is_empty() {
      check(CustomAttribute(key~), true)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Returns the supported populated (or explicitly cleared) fields of `draft`
/// that stay locked by default unless the user explicitly checks them for
/// replacement (`Task 4.1`). Complex attributes (`is_scalar == false`) are
/// NEVER returned here.
pub fn draft_replaceable_locked_fields(
  draft : ProductStudioDraft,
) -> ReadOnlyArray[@app.ProductFormFieldId] {
  let cleared = draft_explicitly_cleared_fields(draft)
  let is_cleared = (f : @app.ProductFormFieldId) => {
    cleared.iter().any(c => same_assist_field_ci(c, f))
  }
  let out : Array[@app.ProductFormFieldId] = []
  let check = (f : @app.ProductFormFieldId, is_populated : Bool) => {
    if is_populated || is_cleared(f) {
      out.push(f)
    }
  }
  check(Title, !draft.title.trim().is_empty())
  check(Description, !draft.description.trim().is_empty())
  check(Owner, !draft.owner.trim().is_empty())
  check(Version, !draft.version.trim().is_empty())
  check(VersioningStrategy, !draft.versioning_strategy_text.trim().is_empty())
  check(Lifecycle, !draft.lifecycle_text.trim().is_empty())
  if draft.kind is Component {
    check(ComponentKind, !draft.component_kind.trim().is_empty())
  } else {
    check(Tags, !parse_csv(draft.tags_text).is_empty())
  }
  check(Repositories, !parse_lines(draft.repositories_text).is_empty())
  if draft.charter_mode is Inline {
    check(CharterPreamble, !draft.charter_preamble.trim().is_empty())
    check(CharterWhy, !draft.charter_why.trim().is_empty())
    check(CharterWho, !draft.charter_who.trim().is_empty())
    check(CharterNot, !draft.charter_not.trim().is_empty())
  }
  for row in draft.attributes {
    let key = row.key.trim().to_owned()
    if row.is_scalar && @app.is_valid_form_custom_attribute_key(key) {
      check(CustomAttribute(key~), !row.value.trim().is_empty())
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Computes fields that were populated on the stored resource (`original`) and
/// deliberately cleared to blank in an edit draft (`FORM-2`).
pub fn draft_explicitly_cleared_fields(
  draft : ProductStudioDraft,
) -> ReadOnlyArray[@app.ProductFormFieldId] {
  if draft.is_create {
    return []
  }
  guard draft.original is Some(orig) else { return [] }
  let out : Array[@app.ProductFormFieldId] = []
  if !orig.description.trim().is_empty() && draft.description.trim().is_empty() {
    out.push(Description)
  }
  if !orig.owner.trim().is_empty() && draft.owner.trim().is_empty() {
    out.push(Owner)
  }
  if !orig.version.trim().is_empty() && draft.version.trim().is_empty() {
    out.push(Version)
  }
  if !orig.versioning_strategy_text.trim().is_empty() &&
    draft.versioning_strategy_text.trim().is_empty() {
    out.push(VersioningStrategy)
  }
  if !orig.lifecycle_text.trim().is_empty() &&
    draft.lifecycle_text.trim().is_empty() {
    out.push(Lifecycle)
  }
  if draft.kind is Component &&
    !orig.component_kind.trim().is_empty() &&
    draft.component_kind.trim().is_empty() {
    out.push(ComponentKind)
  }
  if !(draft.kind is Component) &&
    !parse_csv(orig.tags_text).is_empty() &&
    parse_csv(draft.tags_text).is_empty() {
    out.push(Tags)
  }
  if !parse_lines(orig.repositories_text).is_empty() &&
    parse_lines(draft.repositories_text).is_empty() {
    out.push(Repositories)
  }
  if orig.charter_mode is Inline && draft.charter_mode is Inline {
    if !orig.charter_preamble.trim().is_empty() &&
      draft.charter_preamble.trim().is_empty() {
      out.push(CharterPreamble)
    }
    if !orig.charter_why.trim().is_empty() &&
      draft.charter_why.trim().is_empty() {
      out.push(CharterWhy)
    }
    if !orig.charter_who.trim().is_empty() &&
      draft.charter_who.trim().is_empty() {
      out.push(CharterWho)
    }
    if !orig.charter_not.trim().is_empty() &&
      draft.charter_not.trim().is_empty() {
      out.push(CharterNot)
    }
  }
  for orig_row in orig.attributes {
    if !orig_row.is_scalar || orig_row.value.trim().is_empty() {
      continue
    }
    let key = orig_row.key.trim().to_owned()
    if !@app.is_valid_form_custom_attribute_key(key) {
      continue
    }
    let cur_opt = draft.attributes
      .iter()
      .find_first(r => r.key.trim().to_owned().to_lower() == key.to_lower())
    match cur_opt {
      None => out.push(CustomAttribute(key~))
      Some(r) if r.is_scalar && r.value.trim().is_empty() =>
        out.push(CustomAttribute(key~))
      _ => ()
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
/// On-demand lossless capture of an open Products Studio draft into a wire
/// `@app.ProductFormTarget` (`FORM-1`, `FORM-2`, Task 4.1).
///
/// Never coerces invalid raw user input to blank: rejects duplicate or invalid
/// scalar custom attribute keys, missing stored fingerprints on edit forms, or
/// invalid create placement with typed `ProductDraftIssue` entries.
pub fn ProductStudioDraft::capture_form_target(
  self : ProductStudioDraft,
  workspace~ : @app.WorkspaceRef,
  form_id~ : String,
  revision~ : Int64,
  requested_fields~ : ReadOnlyArray[@app.ProductFormFieldId],
  writable_bundles~ : ReadOnlyArray[String],
) -> Result[@app.ProductFormTarget, ReadOnlyArray[ProductDraftIssue]] {
  let issues : Array[ProductDraftIssue] = []
  let seen_attr_keys : Map[String, Bool] = Map([])
  let visible_attrs : Array[@app.ProductFormCustomAttributeRow] = []
  for idx, row in self.attributes {
    let key = row.key.trim().to_owned()
    if row.is_scalar {
      if key.is_empty() && row.value.trim().is_empty() {
        // Ignore untouched empty placeholder row added by "+ Add attribute".
        continue
      }
      if !@app.is_valid_form_custom_attribute_key(key) {
        issues.push({
          field: "attribute:\{idx}",
          message: "Custom attribute key '\{key}' must be a valid non-reserved `x-*` key.",
        })
        continue
      }
      let key_lower = key.to_lower()
      if seen_attr_keys.contains(key_lower) {
        issues.push({
          field: "attribute:\{idx}",
          message: "Duplicate custom attribute key '\{key}'.",
        })
        continue
      }
      seen_attr_keys[key_lower] = true
      visible_attrs.push({
        key,
        value: row.value.trim().to_owned(),
        is_scalar: true,
      })
    } else if !key.is_empty() {
      let key_lower = key.to_lower()
      if seen_attr_keys.contains(key_lower) {
        issues.push({
          field: "attribute:\{idx}",
          message: "Duplicate custom attribute key '\{key}'.",
        })
        continue
      }
      seen_attr_keys[key_lower] = true
      visible_attrs.push({
        key,
        value: row.value.trim().to_owned(),
        is_scalar: false,
      })
    }
  }
  if self.charter_mode is Linked && self.charter_path.trim().is_empty() {
    issues.push({
      field: "charter",
      message: "Enter a linked charter path or switch Charter mode to Inline or None before running Assist form.",
    })
  }
  let raw_vs = self.versioning_strategy_text.trim().to_owned()
  let parsed_vs = @app.VersioningStrategy::of_text(raw_vs)
  if !raw_vs.is_empty() && parsed_vs is None {
    issues.push({
      field: "versioning_strategy",
      message: "Versioning strategy '\{raw_vs}' is invalid.",
    })
  }
  let raw_lc = self.lifecycle_text.trim().to_owned()
  let parsed_lc = @app.ProductLifecycle::of_text(raw_lc)
  if !raw_lc.is_empty() && parsed_lc is None {
    issues.push({
      field: "lifecycle",
      message: "Lifecycle '\{raw_lc}' is invalid.",
    })
  }
  let mode : @app.ProductFormMode? = if self.is_create {
    let placement = self.to_placement_state()
    match
      @app.resolve_product_create_placement(
        kind=self.kind,
        title=self.title,
        placement~,
        writable_bundles~,
      ) {
      Err(BlankBundleDir) => {
        issues.push({
          field: "bundle_dir",
          message: "Bundle directory is required before running Assist form.",
        })
        None
      }
      Err(BlankOrInvalidDocumentPath(p)) => {
        issues.push({
          field: "document_path",
          message: "Document path '\{p}' must start with '/' and end with '.md'.",
        })
        None
      }
      Err(BootstrapRequiredForMissingBundle(bundle_dir~)) => {
        issues.push({
          field: "bootstrap_bundle",
          message: "Bundle '\{bundle_dir}' does not exist; enable bundle bootstrap or choose an existing bundle.",
        })
        None
      }
      Ok(_) =>
        match self.to_save_mode() {
          Create(draft) => Some(CreateForm(draft~, placement~))
          Update(_) => None
        }
    }
  } else {
    let fp = self.expected_fingerprint.unwrap_or("").trim().to_owned()
    if fp.is_empty() {
      issues.push({
        field: "document",
        message: "Reload this resource before running Assist form (missing stored fingerprint).",
      })
      None
    } else {
      match self.to_save_mode() {
        Update(patch) => Some(UpdateForm(kind=self.kind, patch~))
        Create(_) => None
      }
    }
  }
  // Keep only deduplicated, currently-valid requested_fields (never allow complex attrs).
  let filtered_requested : Array[@app.ProductFormFieldId] = []
  for f in requested_fields {
    let allowed = match f {
      CustomAttribute(key~) =>
        visible_attrs.iter().any(a => a.key == key && a.is_scalar)
      ComponentKind => self.kind is Component
      Tags => !(self.kind is Component)
      CharterPreamble | CharterWhy | CharterWho | CharterNot =>
        self.charter_mode is Inline
      _ => true
    }
    if allowed && !filtered_requested.iter().any(x => x == f) {
      filtered_requested.push(f)
    }
  }
  if !issues.is_empty() {
    return Err(ReadOnlyArray::from_array(issues))
  }
  guard mode is Some(valid_mode) else {
    return Err([
      {
        field: "form",
        message: "Could not capture the open product form for Assist form.",
      },
    ])
  }
  let visible_charter : @app.ProductFormCharterState = match self.charter_mode {
    NoCharter => NoCharter
    Inline =>
      InlineCharter(
        preamble=self.charter_preamble.trim().to_owned(),
        why_it_exists=non_empty_opt(self.charter_why),
        who_it_serves=non_empty_opt(self.charter_who),
        what_it_does_not_do=non_empty_opt(self.charter_not),
      )
    Linked =>
      LinkedCharter(
        path=self.charter_path.trim().to_owned(),
        create_if_missing=self.charter_create_if_missing,
      )
  }
  Ok({
    version: @app.product_form_target_version,
    workspace,
    form_id,
    revision,
    mode: valid_mode,
    visible: {
      title: self.title.trim().to_owned(),
      description: non_empty_opt(self.description),
      owner: non_empty_opt(self.owner),
      version: non_empty_opt(self.version),
      versioning_strategy: parsed_vs,
      lifecycle: parsed_lc,
      component_kind: if self.kind is Component {
        non_empty_opt(self.component_kind)
      } else {
        None
      },
      tags: if self.kind is Component {
        []
      } else {
        parse_csv(self.tags_text)
      },
      repositories: parse_lines(self.repositories_text),
      charter: visible_charter,
      attributes: ReadOnlyArray::from_array(visible_attrs),
      cleared_fields: draft_explicitly_cleared_fields(self),
    },
    requested_fields: ReadOnlyArray::from_array(filtered_requested),
  })
}

///|
/// Applies a selected subset of verified suggestions onto a `ProductStudioDraft`
/// (in memory, WITHOUT saving to disk), updating create placement cleanly via
/// shared `@app.resolve_product_create_placement` when `Title` is included and
/// leaving every unselected or dismissed field untouched (`FORM-2`, `UI-1`).
pub fn apply_selected_form_suggestions_to_draft(
  draft : ProductStudioDraft,
  suggestions : ReadOnlyArray[@app.ProductFormSuggestion],
  selected_fields : ReadOnlyArray[@app.ProductFormFieldId],
  writable_bundles : ReadOnlyArray[String],
) -> ProductStudioDraft {
  let mut next = draft
  for s in suggestions {
    if !selected_fields.iter().any(f => f == s.field) {
      continue
    }
    match (s.field, s.value) {
      (Title, TextValue(v)) => {
        let trimmed = v.trim().to_owned()
        if next.is_create {
          let placement = next.to_placement_state()
          match
            @app.resolve_product_create_placement(
              kind=next.kind,
              title=trimmed,
              placement~,
              writable_bundles~,
            ) {
            Ok(resolved) =>
              next = {
                ..next,
                title: trimmed,
                bundle_dir: resolved.bundle_dir,
                document_path: resolved.document_path,
                bootstrap_bundle: resolved.bootstrap_bundle,
              }
            Err(_) => next = { ..next, title: trimmed, }
          }
        } else {
          next = { ..next, title: trimmed, }
        }
      }
      (Description, TextValue(v)) =>
        next = { ..next, description: v.trim().to_owned(), }
      (Owner, TextValue(v)) => next = { ..next, owner: v.trim().to_owned(), }
      (Version, TextValue(v)) =>
        next = { ..next, version: v.trim().to_owned(), }
      (VersioningStrategy, VersioningStrategyValue(vs)) =>
        next = { ..next, versioning_strategy_text: vs.label(), }
      (Lifecycle, LifecycleValue(lc)) =>
        next = { ..next, lifecycle_text: lc.label(), }
      (ComponentKind, TextValue(v)) =>
        next = { ..next, component_kind: v.trim().to_owned(), }
      (Tags, StringListValue(items)) =>
        next = { ..next, tags_text: items.iter().collect().join(", "), }
      (Repositories, StringListValue(items)) =>
        next = { ..next, repositories_text: items.iter().collect().join("\n"), }
      (CharterPreamble, TextValue(v)) =>
        if next.charter_mode is Inline {
          next = { ..next, charter_preamble: v.trim().to_owned(), }
        }
      (CharterWhy, TextValue(v)) =>
        if next.charter_mode is Inline {
          next = { ..next, charter_why: v.trim().to_owned(), }
        }
      (CharterWho, TextValue(v)) =>
        if next.charter_mode is Inline {
          next = { ..next, charter_who: v.trim().to_owned(), }
        }
      (CharterNot, TextValue(v)) =>
        if next.charter_mode is Inline {
          next = { ..next, charter_not: v.trim().to_owned(), }
        }
      (CustomAttribute(key~), TextValue(v)) => {
        let target_lower = key.trim().to_owned().to_lower()
        let updated : Array[DraftAttributeRow] = []
        let mut replaced = false
        for row in next.attributes {
          if row.is_scalar &&
            row.key.trim().to_owned().to_lower() == target_lower {
            updated.push({ ..row, value: v.trim().to_owned(), })
            replaced = true
          } else {
            updated.push(row)
          }
        }
        if !replaced {
          updated.push({
            key,
            value: v.trim().to_owned(),
            is_scalar: true,
            original_key: None,
          })
        }
        next = { ..next, attributes: ReadOnlyArray::from_array(updated), }
      }
      _ => ()
    }
  }
  next
}

///|
/// Builds the conditional `PreviewProductDraftRequest` for the currently
/// selected subset of suggestions (`CHECK-1`, `UI-1`).
pub fn build_subset_preview_request(
  workspace : @app.WorkspaceRef,
  draft : ProductStudioDraft,
  outcome : @app.ProductFormAssistOutcome,
  suggestions : ReadOnlyArray[@app.ProductFormSuggestion],
  selected_fields : ReadOnlyArray[@app.ProductFormFieldId],
  placement_impact : @app.ProductFormPlacementImpact?,
  writable_bundles : ReadOnlyArray[String],
) -> @app.PreviewProductDraftRequest {
  let merged_draft = apply_selected_form_suggestions_to_draft(
    draft, suggestions, selected_fields, writable_bundles,
  )
  let title_selected = selected_fields.iter().any(f => f == Title)
  let destination : @app.ProductDestinationExpectation = match
    placement_impact {
    Some(pi) if title_selected => pi.proposed_precondition
    Some(pi) => pi.original_precondition
    None => outcome.default_destination
  }
  {
    workspace,
    mode: merged_draft.to_save_mode(),
    precondition: Some({ binding: outcome.binding, destination, }),
  }
}

///|
/// Returns true if accepting the currently selected fields requires explicit
/// confirmation of a create destination placement change (`FORM-2`, `UI-1`).
pub fn subset_requires_placement_confirmation(
  selected_fields : ReadOnlyArray[@app.ProductFormFieldId],
  placement_impact : @app.ProductFormPlacementImpact?,
) -> Bool {
  match placement_impact {
    Some(pi) if pi.changes_destination =>
      selected_fields.iter().any(f => f == Title)
    _ => false
  }
}

///|
/// Messages dispatched by the Products Studio `Assist form` panel and inline
/// field review controls (`UI-1`).
#derive(Eq, Debug)
pub(all) enum FormAssistMsg {
  ToggleAssistPanel
  CloseAssistPanel
  RetryLoadAssistProviders
  SetAssistPrompt(String)
  SelectAssistProvider(String)
  ChooseAssistModel(String, Bool)
  SetAssistModel(String)
  SelectAssistEffort(@app.AgentEffortDto?)
  ToggleRequestedField(@app.ProductFormFieldId)
  SubmitAssistForm
  CancelAssistForm
  ResetAssistToCompose
  ToggleSuggestionSelected(@app.ProductFormFieldId)
  DismissSuggestion(@app.ProductFormFieldId)
  SelectAllSuggestions
  ClearSelectedSuggestions
  TogglePlacementConfirmed
  ToggleAssistSources
  ApplySelectedSuggestions
}

///|
pub extend FormAssistMsg with Eq::{equal, not_equal}

///|
pub extend FormAssistMsg with @debug.Debug::{to_repr}

///|
/// Returns true if `req_key` still matches the currently open workspace
/// generation, workspace ID, form ID, and draft revision (`UI-1`).
fn Model::form_assist_key_is_current(
  self : Model,
  req_key : FormAssistRequestKey,
) -> Bool {
  let pa = self.products_authoring
  guard pa.draft is Some(_) else { return false }
  guard self.active_workspace_id() == Some(req_key.workspace_id) else {
    return false
  }
  pa.workspace_generation == req_key.workspace_generation &&
  pa.active_form_id == req_key.form_id &&
  pa.draft_revision == req_key.draft_revision
}

///|
/// Invalidates any in-flight or reviewing Assist state when the user types into
/// or edits the open draft (`UI-1`: typing while waiting or confirming a
/// selection must prevent delayed replies from overwriting live edits).
fn invalidate_assist_on_draft_edit(
  assist : ProductFormAssistState,
) -> ProductFormAssistState {
  match assist.phase {
    AssistClosed => assist
    AssistComposing => { ..assist, capture_issues: [], }
    AssistStarting(..)
    | AssistReconcilingStart(..)
    | AssistRunning(..)
    | AssistCancelling(..) =>
      {
        ..assist,
        phase: AssistTerminalNotice(
          kind=NoticeSuperseded,
          message="Draft edited while Assist form was running. Previous results will not modify your draft; run Assist form again when ready.",
          findings=[],
          missing_fields=[],
          session_id=assist.active_session_id(),
        ),
      }
    AssistReviewing(session_id~, ..) =>
      {
        ..assist,
        phase: AssistTerminalNotice(
          kind=NoticeSuperseded,
          message="Draft edited during review. Previous suggestions were cleared so your edits stay intact; run Assist form again when ready.",
          findings=[],
          missing_fields=[],
          session_id=Some(session_id),
        ),
      }
    AssistTerminalNotice(..) => assist
  }
}

///|
/// Marks an in-flight `AssistStarting` or `SubsetPreviewPending` state when
/// the SignalR transport drops so reconnect reconciles cleanly ONCE (`UI-1`).
fn ProductsAuthoringState::on_transport_disconnected(
  self : ProductsAuthoringState,
) -> ProductsAuthoringState {
  let next_phase = match self.assist.phase {
    AssistStarting(req_key~, request~) =>
      AssistReconcilingStart(req_key~, request~)
    AssistReviewing(
      req_key~,
      session_id~,
      outcome~,
      suggestions~,
      findings~,
      placement_impact~,
      selected_fields~,
      dismissed_fields~,
      placement_confirmed~,
      sources_expanded~,
      preview_state=SubsetPreviewPending(..),
    ) =>
      AssistReviewing(
        req_key~,
        session_id~,
        outcome~,
        suggestions~,
        findings~,
        placement_impact~,
        selected_fields~,
        dismissed_fields~,
        placement_confirmed~,
        sources_expanded~,
        preview_state=SubsetPreviewFailed(
          message="Disconnected while verifying the selected fields. Reconnect and confirm again.",
          findings=[],
        ),
      )
    other => other
  }
  { ..self, assist: { ..self.assist, phase: next_phase, }, }
}

///|
/// Reconciles an open form's pending Assist request ONCE on reconnect (`UI-1`).
/// Emits ZERO RPCs when no Assist request is active for the open form.
fn Model::reconcile_form_assist_on_connect(
  self : Model,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let a = pa.assist
  match a.phase {
    AssistReconcilingStart(req_key~, request~) =>
      if self.form_assist_key_is_current(req_key) {
        let next_assist = { ..a, phase: AssistStarting(req_key~, request~), }
        (
          { ..self, products_authoring: { ..pa, assist: next_assist, }, },
          [Call(StartAgentSession(req_key.client_request_id, request))],
        )
      } else {
        (
          {
            ..self,
            products_authoring: {
              ..pa,
              assist: ProductFormAssistState::initial(),
            },
          },
          [],
        )
      }
    AssistRunning(
      req_key~,
      session_id~,
      turn_id~,
      read_generation~,
      last_sequence~,
    ) =>
      if self.form_assist_key_is_current(req_key) {
        let next_gen = read_generation + 1
        let next_assist = {
          ..a,
          phase: AssistRunning(
            req_key~,
            session_id~,
            turn_id~,
            read_generation=next_gen,
            last_sequence~,
          ),
        }
        (
          { ..self, products_authoring: { ..pa, assist: next_assist, }, },
          [
            Call(
              ReadAgentSession(session_id, next_gen, {
                session_id,
                after_sequence: None,
              }),
            ),
          ],
        )
      } else {
        (self, [])
      }
    AssistCancelling(req_key~, session_id~, turn_id~, read_generation~) =>
      if self.form_assist_key_is_current(req_key) {
        let next_gen = read_generation + 1
        let next_assist = {
          ..a,
          phase: AssistCancelling(
            req_key~,
            session_id~,
            turn_id~,
            read_generation=next_gen,
          ),
        }
        (
          { ..self, products_authoring: { ..pa, assist: next_assist, }, },
          [
            Call(
              ReadAgentSession(session_id, next_gen, {
                session_id,
                after_sequence: None,
              }),
            ),
          ],
        )
      } else {
        (self, [])
      }
    _ => (self, [])
  }
}

///|
/// Decodes an authoritative `ProductFormAssistOutcome` from a completed turn's
/// `structured_output` and transitions `AssistRunning` into `AssistReviewing`
/// or `AssistTerminalNotice` once (deduplicating duplicate terminal events).
fn Model::reconcile_form_assist_terminal_outcome(
  self : Model,
  req_key : FormAssistRequestKey,
  session_id : String,
  status : @app.AgentProjectedTurnStatusDto,
  structured_output : Json?,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let a = pa.assist
  if !self.form_assist_key_is_current(req_key) {
    return (self, [])
  }
  if a.reconciled_terminal_sessions.iter().any(s => s == session_id) {
    return (self, [])
  }
  let next_reconciled : Array[String] = a.reconciled_terminal_sessions
    .iter()
    .collect()
  next_reconciled.push(session_id)
  let reconciled_ro = ReadOnlyArray::from_array(next_reconciled)
  let next_phase : ProductFormAssistPhase = match status {
    Cancelled =>
      AssistTerminalNotice(
        kind=NoticeCancelled,
        message="Assist form was cancelled. Your draft was not modified.",
        findings=[],
        missing_fields=[],
        session_id=Some(session_id),
      )
    Failed(reason~) | Interrupted(reason~) =>
      AssistTerminalNotice(
        kind=NoticeFailed,
        message="Assist form did not complete: \{reason}",
        findings=[],
        missing_fields=[],
        session_id=Some(session_id),
      )
    Completed =>
      match structured_output {
        None =>
          AssistTerminalNotice(
            kind=NoticeFailed,
            message="Assist form completed without a verified suggestion payload.",
            findings=[],
            missing_fields=[],
            session_id=Some(session_id),
          )
        Some(raw_json) => {
          let parsed : Result[@app.ProductFormAssistOutcome, String] = Ok(
            @json.from_json(raw_json),
          ) catch {
            err => Err("\{err}")
          }
          match parsed {
            Err(err) =>
              AssistTerminalNotice(
                kind=NoticeFailed,
                message="Could not decode verified Assist form outcome: \{err}",
                findings=[],
                missing_fields=[],
                session_id=Some(session_id),
              )
            Ok(outcome) =>
              if outcome.workspace.workspace != req_key.workspace_id ||
                outcome.form_id != req_key.form_id ||
                outcome.revision != req_key.draft_revision {
                AssistTerminalNotice(
                  kind=NoticeSuperseded,
                  message="Received an Assist form result for an older draft revision; ignored to protect your edits.",
                  findings=[],
                  missing_fields=[],
                  session_id=Some(session_id),
                )
              } else {
                match outcome.status {
                  SuggestionsReady(suggestions~, findings~, placement_impact~) => {
                    let initial_selected : Array[@app.ProductFormFieldId] = []
                    for s in suggestions {
                      initial_selected.push(s.field)
                    }
                    AssistReviewing(
                      req_key~,
                      session_id~,
                      outcome~,
                      suggestions~,
                      findings~,
                      placement_impact~,
                      selected_fields=ReadOnlyArray::from_array(
                        initial_selected,
                      ),
                      dismissed_fields=[],
                      placement_confirmed=false,
                      sources_expanded=false,
                      preview_state=SubsetPreviewIdle,
                    )
                  }
                  NoSuggestions(message~) =>
                    AssistTerminalNotice(
                      kind=NoticeNoSuggestions,
                      message~,
                      findings=[],
                      missing_fields=[],
                      session_id=Some(session_id),
                    )
                  MissingInput(missing_fields~, findings~, message~) =>
                    AssistTerminalNotice(
                      kind=NoticeMissingInput,
                      message~,
                      findings~,
                      missing_fields~,
                      session_id=Some(session_id),
                    )
                  Refused(message~, findings~, ..) =>
                    AssistTerminalNotice(
                      kind=NoticeRefused,
                      message~,
                      findings~,
                      missing_fields=[],
                      session_id=Some(session_id),
                    )
                }
              }
          }
        }
      }
    Active | Cancelling => return (self, [])
  }
  (
    {
      ..self,
      products_authoring: {
        ..pa,
        assist: {
          ..a,
          phase: next_phase,
          reconciled_terminal_sessions: reconciled_ro,
        },
      },
    },
    [FocusElementId(studio_assist_status_id)],
  )
}

///|
/// Pure transition handler for Studio `FormAssistAction(msg)` (`Tasks 4.1–4.3`).
fn step_form_assist_msg(
  model : Model,
  action : FormAssistMsg,
) -> (Model, Array[Effect]) {
  let pa = model.products_authoring
  let a = pa.assist
  match action {
    ToggleAssistPanel =>
      if a.is_open() {
        step_form_assist_msg(model, CloseAssistPanel)
      } else {
        guard pa.draft is Some(_) else { return (model, []) }
        let mut next_a = { ..a, phase: AssistComposing, capture_issues: [], }
        let effects : Array[Effect] = [FocusElementId(studio_assist_prompt_id)]
        if a.providers is (AssistProvidersIdle | AssistProvidersFailed(_)) &&
          model.connection is Connected {
          let next_gen = a.providers_gen + 1
          next_a = {
            ..next_a,
            providers: AssistProvidersLoading(next_gen),
            providers_gen: next_gen,
          }
          effects.push(
            Call(
              ListFormAssistProviders(next_gen, {
                workspace_id: model
                .active_workspace_id()
                .map(id => id.to_string()),
              }),
            ),
          )
        }
        ({ ..model, products_authoring: { ..pa, assist: next_a, }, }, effects)
      }
    CloseAssistPanel => {
      if !a.is_dismissible() {
        return (model, [])
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            assist: { ..a, phase: AssistClosed, capture_issues: [], },
          },
        },
        [FocusElementId(studio_assist_toggle_id)],
      )
    }
    RetryLoadAssistProviders => {
      guard model.connection is Connected else { return (model, []) }
      let next_gen = a.providers_gen + 1
      let next_a = {
        ..a,
        providers: AssistProvidersLoading(next_gen),
        providers_gen: next_gen,
      }
      (
        { ..model, products_authoring: { ..pa, assist: next_a, }, },
        [
          Call(
            ListFormAssistProviders(next_gen, {
              workspace_id: model
              .active_workspace_id()
              .map(id => id.to_string()),
            }),
          ),
        ],
      )
    }
    SetAssistPrompt(prompt) =>
      (
        { ..model, products_authoring: { ..pa, assist: { ..a, prompt, }, }, },
        [],
      )
    SelectAssistProvider(pid) => {
      let same_provider = a.selected_provider_id == Some(pid)
      let next_model = if same_provider {
        a.selected_model
      } else {
        match a.providers {
          AssistProvidersReady(list) =>
            match
              read_only_capable_providers(list)
              .iter()
              .find_first(p => p.id == pid) {
              Some(p) => if p.models.length() > 0 { p.models[0].id } else { "" }
              None => ""
            }
          _ => ""
        }
      }
      let candidate : ProductFormAssistState = {
        ..a,
        selected_provider_id: Some(pid),
        selected_model: next_model,
        custom_model: same_provider && a.custom_model,
      }
      let next_a = { ..candidate, selected_effort: candidate.valid_effort(), }
      ({ ..model, products_authoring: { ..pa, assist: next_a, }, }, [])
    }
    ChooseAssistModel(selected_model, custom_model) => {
      let candidate : ProductFormAssistState = {
        ..a,
        selected_model,
        custom_model,
      }
      let next_a = { ..candidate, selected_effort: candidate.valid_effort(), }
      ({ ..model, products_authoring: { ..pa, assist: next_a, }, }, [])
    }
    SetAssistModel(selected_model) => {
      let candidate : ProductFormAssistState = { ..a, selected_model, }
      let next_a = { ..candidate, selected_effort: candidate.valid_effort(), }
      ({ ..model, products_authoring: { ..pa, assist: next_a, }, }, [])
    }
    SelectAssistEffort(selected_effort) =>
      (
        {
          ..model,
          products_authoring: { ..pa, assist: { ..a, selected_effort, }, },
        },
        [],
      )
    ToggleRequestedField(field) => {
      let exists = a.requested_fields.iter().any(f => f == field)
      let next_fields : Array[@app.ProductFormFieldId] = []
      for f in a.requested_fields {
        if f != field {
          next_fields.push(f)
        }
      }
      if !exists {
        next_fields.push(field)
      }
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            assist: {
              ..a,
              requested_fields: ReadOnlyArray::from_array(next_fields),
            },
          },
        },
        [],
      )
    }
    ResetAssistToCompose =>
      (
        {
          ..model,
          products_authoring: {
            ..pa,
            assist: { ..a, phase: AssistComposing, capture_issues: [], },
          },
        },
        [FocusElementId(studio_assist_prompt_id)],
      )
    SubmitAssistForm => {
      guard a.phase is AssistComposing else { return (model, []) }
      guard pa.draft is Some(draft) else { return (model, []) }
      if a.custom_model && a.selected_model.trim().is_empty() {
        return (model, [])
      }
      guard model.connection is Connected else {
        return (
          {
            ..model,
            products_authoring: {
              ..pa,
              assist: {
                ..a,
                phase: AssistTerminalNotice(
                  kind=NoticeFailed,
                  message="Not connected to Mission Control. Manual editing remains available; reconnect to run Assist form.",
                  findings=[],
                  missing_fields=[],
                  session_id=None,
                ),
              },
            },
          },
          [FocusElementId(studio_assist_status_id)],
        )
      }
      guard model.active_workspace_ref() is Some(ws_ref) else {
        return (
          {
            ..model,
            products_authoring: {
              ..pa,
              assist: {
                ..a,
                phase: AssistTerminalNotice(
                  kind=NoticeFailed,
                  message="Assist form requires a registered workspace. Manual editing remains available.",
                  findings=[],
                  missing_fields=[],
                  session_id=None,
                ),
              },
            },
          },
          [FocusElementId(studio_assist_status_id)],
        )
      }
      guard a.effective_provider() is Some(provider) else {
        return (
          {
            ..model,
            products_authoring: {
              ..pa,
              assist: {
                ..a,
                phase: AssistTerminalNotice(
                  kind=NoticeFailed,
                  message="No available agent provider supports ReadOnly Assist form turns. Manual editing remains available.",
                  findings=[],
                  missing_fields=[],
                  session_id=None,
                ),
              },
            },
          },
          [FocusElementId(studio_assist_status_id)],
        )
      }
      // Enforce the shared UI/reducer readiness predicate (`F8`): blocks blank
      // custom models and forms with zero eligible blank or opted-in fields.
      guard a.can_submit(model, draft) else { return (model, []) }
      let writable_bundles : ReadOnlyArray[String] = match
        model.active_products_report() {
        Some(r) => r.writable_bundles
        None => []
      }
      match
        draft.capture_form_target(
          workspace=ws_ref,
          form_id=pa.active_form_id,
          revision=pa.draft_revision,
          requested_fields=a.requested_fields,
          writable_bundles~,
        ) {
        Err(issues) =>
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: { ..a, capture_issues: issues, },
              },
            },
            [FocusElementId(studio_assist_issues_id)],
          )
        Ok(form_target) => {
          let (agents, cid) = model.agents.allocate_client_request_id()
          let req_key : FormAssistRequestKey = {
            workspace_generation: pa.workspace_generation,
            workspace_id: ws_ref.workspace,
            form_id: pa.active_form_id,
            draft_revision: pa.draft_revision,
            client_request_id: cid,
          }
          let prompt_text = {
            let trimmed = a.prompt.trim().to_owned()
            if trimmed.is_empty() {
              default_form_assist_prompt
            } else {
              trimmed
            }
          }
          let start_req : @app.StartAgentSessionRequest = {
            provider_id: Some(provider.id),
            workspace_id: ws_ref.workspace.to_string(),
            prompt: prompt_text,
            mutation_policy: Some(ReadOnly),
            model: non_empty_opt(a.selected_model),
            action: Some("assist-form"),
            view_context: Some(model.strip.label()),
            target: Some(ProductForm(form_target)),
            effort: a.valid_effort(),
            client_request_id: Some(cid),
          }
          (
            {
              ..model,
              agents,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistStarting(req_key~, request=start_req),
                  capture_issues: [],
                },
              },
            },
            [Call(StartAgentSession(cid, start_req))],
          )
        }
      }
    }
    CancelAssistForm =>
      match a.phase {
        AssistRunning(req_key~, session_id~, turn_id~, read_generation~, ..) =>
          if model.connection is Connected {
            (
              {
                ..model,
                products_authoring: {
                  ..pa,
                  assist: {
                    ..a,
                    phase: AssistCancelling(
                      req_key~,
                      session_id~,
                      turn_id~,
                      read_generation~,
                    ),
                  },
                },
              },
              [Call(CancelAgentSession({ session_id, }))],
            )
          } else {
            (
              {
                ..model,
                products_authoring: {
                  ..pa,
                  assist: {
                    ..a,
                    phase: AssistTerminalNotice(
                      kind=NoticeCancelled,
                      message="Assist form cancelled locally while disconnected. Your draft was not modified.",
                      findings=[],
                      missing_fields=[],
                      session_id=Some(session_id),
                    ),
                  },
                },
              },
              [FocusElementId(studio_assist_status_id)],
            )
          }
        AssistStarting(..) | AssistReconcilingStart(..) =>
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistTerminalNotice(
                    kind=NoticeCancelled,
                    message="Assist form request cancelled before start acknowledged. Your draft was not modified.",
                    findings=[],
                    missing_fields=[],
                    session_id=None,
                  ),
                },
              },
            },
            [FocusElementId(studio_assist_status_id)],
          )
        _ => (model, [])
      }
    ToggleSuggestionSelected(field) =>
      match a.phase {
        AssistReviewing(
          req_key~,
          session_id~,
          outcome~,
          suggestions~,
          findings~,
          placement_impact~,
          selected_fields~,
          dismissed_fields~,
          placement_confirmed~,
          sources_expanded~,
          ..
        ) => {
          let was_selected = selected_fields.iter().any(f => f == field)
          let next_sel : Array[@app.ProductFormFieldId] = []
          for f in selected_fields {
            if f != field {
              next_sel.push(f)
            }
          }
          let next_dismissed : Array[@app.ProductFormFieldId] = []
          for f in dismissed_fields {
            if was_selected || f != field {
              next_dismissed.push(f)
            }
          }
          if !was_selected {
            next_sel.push(field)
          }
          let next_sel_ro = ReadOnlyArray::from_array(next_sel)
          let next_placement_confirmed = if field == Title && was_selected {
            false
          } else {
            placement_confirmed
          }
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistReviewing(
                    req_key~,
                    session_id~,
                    outcome~,
                    suggestions~,
                    findings~,
                    placement_impact~,
                    selected_fields=next_sel_ro,
                    dismissed_fields=ReadOnlyArray::from_array(next_dismissed),
                    placement_confirmed=next_placement_confirmed,
                    sources_expanded~,
                    preview_state=SubsetPreviewIdle,
                  ),
                },
              },
            },
            [],
          )
        }
        _ => (model, [])
      }
    DismissSuggestion(field) =>
      match a.phase {
        AssistReviewing(
          req_key~,
          session_id~,
          outcome~,
          suggestions~,
          findings~,
          placement_impact~,
          selected_fields~,
          dismissed_fields~,
          placement_confirmed~,
          sources_expanded~,
          ..
        ) => {
          let next_sel : Array[@app.ProductFormFieldId] = selected_fields
            .iter()
            .filter(f => f != field)
            .collect()
          let next_dismissed : Array[@app.ProductFormFieldId] = dismissed_fields
            .iter()
            .collect()
          if !next_dismissed.iter().any(f => f == field) {
            next_dismissed.push(field)
          }
          let next_placement_confirmed = if field == Title {
            false
          } else {
            placement_confirmed
          }
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistReviewing(
                    req_key~,
                    session_id~,
                    outcome~,
                    suggestions~,
                    findings~,
                    placement_impact~,
                    selected_fields=ReadOnlyArray::from_array(next_sel),
                    dismissed_fields=ReadOnlyArray::from_array(next_dismissed),
                    placement_confirmed=next_placement_confirmed,
                    sources_expanded~,
                    preview_state=SubsetPreviewIdle,
                  ),
                },
              },
            },
            [],
          )
        }
        _ => (model, [])
      }
    SelectAllSuggestions =>
      match a.phase {
        AssistReviewing(
          req_key~,
          session_id~,
          outcome~,
          suggestions~,
          findings~,
          placement_impact~,
          placement_confirmed~,
          sources_expanded~,
          ..
        ) => {
          let all_fields : Array[@app.ProductFormFieldId] = suggestions
            .iter()
            .map(s => s.field)
            .collect()
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistReviewing(
                    req_key~,
                    session_id~,
                    outcome~,
                    suggestions~,
                    findings~,
                    placement_impact~,
                    selected_fields=ReadOnlyArray::from_array(all_fields),
                    dismissed_fields=[],
                    placement_confirmed~,
                    sources_expanded~,
                    preview_state=SubsetPreviewIdle,
                  ),
                },
              },
            },
            [],
          )
        }
        _ => (model, [])
      }
    ClearSelectedSuggestions =>
      match a.phase {
        AssistReviewing(
          req_key~,
          session_id~,
          outcome~,
          suggestions~,
          findings~,
          placement_impact~,
          dismissed_fields~,
          sources_expanded~,
          ..
        ) =>
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistReviewing(
                    req_key~,
                    session_id~,
                    outcome~,
                    suggestions~,
                    findings~,
                    placement_impact~,
                    selected_fields=[],
                    dismissed_fields~,
                    placement_confirmed=false,
                    sources_expanded~,
                    preview_state=SubsetPreviewIdle,
                  ),
                },
              },
            },
            [],
          )
        _ => (model, [])
      }
    TogglePlacementConfirmed =>
      match a.phase {
        AssistReviewing(
          req_key~,
          session_id~,
          outcome~,
          suggestions~,
          findings~,
          placement_impact~,
          selected_fields~,
          dismissed_fields~,
          placement_confirmed~,
          sources_expanded~,
          ..
        ) =>
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistReviewing(
                    req_key~,
                    session_id~,
                    outcome~,
                    suggestions~,
                    findings~,
                    placement_impact~,
                    selected_fields~,
                    dismissed_fields~,
                    placement_confirmed=!placement_confirmed,
                    sources_expanded~,
                    preview_state=SubsetPreviewIdle,
                  ),
                },
              },
            },
            [],
          )
        _ => (model, [])
      }
    ToggleAssistSources =>
      match a.phase {
        AssistReviewing(
          req_key~,
          session_id~,
          outcome~,
          suggestions~,
          findings~,
          placement_impact~,
          selected_fields~,
          dismissed_fields~,
          placement_confirmed~,
          sources_expanded~,
          preview_state~,
        ) =>
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist: {
                  ..a,
                  phase: AssistReviewing(
                    req_key~,
                    session_id~,
                    outcome~,
                    suggestions~,
                    findings~,
                    placement_impact~,
                    selected_fields~,
                    dismissed_fields~,
                    placement_confirmed~,
                    sources_expanded=!sources_expanded,
                    preview_state~,
                  ),
                },
              },
            },
            [],
          )
        _ => (model, [])
      }
    ApplySelectedSuggestions =>
      match a.phase {
        AssistReviewing(
          req_key~,
          session_id~,
          outcome~,
          suggestions~,
          findings~,
          placement_impact~,
          selected_fields~,
          dismissed_fields~,
          placement_confirmed~,
          sources_expanded~,
          ..
        ) => {
          guard self_is_current(model, req_key) else { return (model, []) }
          guard pa.draft is Some(draft) else { return (model, []) }
          guard !selected_fields.is_empty() else { return (model, []) }
          if subset_requires_placement_confirmation(
              selected_fields, placement_impact,
            ) &&
            !placement_confirmed {
            return (
              {
                ..model,
                products_authoring: {
                  ..pa,
                  assist: {
                    ..a,
                    phase: AssistReviewing(
                      req_key~,
                      session_id~,
                      outcome~,
                      suggestions~,
                      findings~,
                      placement_impact~,
                      selected_fields~,
                      dismissed_fields~,
                      placement_confirmed~,
                      sources_expanded~,
                      preview_state=SubsetPreviewFailed(
                        message="Confirm the destination placement change before applying the suggested title.",
                        findings=[],
                      ),
                    ),
                  },
                },
              },
              [FocusElementId(studio_assist_confirm_placement_id)],
            )
          }
          guard model.connection is Connected else {
            return (
              {
                ..model,
                products_authoring: {
                  ..pa,
                  assist: {
                    ..a,
                    phase: AssistReviewing(
                      req_key~,
                      session_id~,
                      outcome~,
                      suggestions~,
                      findings~,
                      placement_impact~,
                      selected_fields~,
                      dismissed_fields~,
                      placement_confirmed~,
                      sources_expanded~,
                      preview_state=SubsetPreviewFailed(
                        message="Cannot verify selected fields while disconnected. Reconnect and try again.",
                        findings=[],
                      ),
                    ),
                  },
                },
              },
              [FocusElementId(studio_assist_status_id)],
            )
          }
          guard model.active_workspace_ref() is Some(ws_ref) else {
            return (model, [])
          }
          let writable_bundles : ReadOnlyArray[String] = match
            model.active_products_report() {
            Some(r) => r.writable_bundles
            None => []
          }
          let req = build_subset_preview_request(
            ws_ref, draft, outcome, suggestions, selected_fields, placement_impact,
            writable_bundles,
          )
          let next_seq = pa.assist_preview_seq + 1
          (
            {
              ..model,
              products_authoring: {
                ..pa,
                assist_preview_seq: next_seq,
                assist: {
                  ..a,
                  phase: AssistReviewing(
                    req_key~,
                    session_id~,
                    outcome~,
                    suggestions~,
                    findings~,
                    placement_impact~,
                    selected_fields~,
                    dismissed_fields~,
                    placement_confirmed~,
                    sources_expanded~,
                    preview_state=SubsetPreviewPending(
                      preview_seq=next_seq,
                      draft_revision=pa.draft_revision,
                      selected_fields~,
                      candidate_mode=req.mode,
                    ),
                  ),
                },
              },
            },
            [Call(PreviewProductAssistSubset(next_seq, req))],
          )
        }
        _ => (model, [])
      }
  }
}

///|
fn self_is_current(model : Model, req_key : FormAssistRequestKey) -> Bool {
  model.form_assist_key_is_current(req_key)
}

///|
/// Handles a `FormAssistProvidersLoaded` reply when Studio Assist initiated the
/// lazy read (`providers_gen == gen`), without mutating the Agent drawer.
fn Model::handle_form_assist_providers_loaded(
  self : Model,
  gen : Int32,
  providers : ReadOnlyArray[@app.AgentProviderStatus],
) -> Model {
  let pa = self.products_authoring
  let a = pa.assist
  guard a.providers is AssistProvidersLoading(expected) && expected == gen else {
    return self
  }
  let default_p = pick_default_read_only_provider(providers)
  let sel_id = match a.selected_provider_id {
    Some(existing) if read_only_capable_providers(providers)
      .iter()
      .any(p => p.id == existing) => Some(existing)
    _ => default_p.map(p => p.id)
  }
  let same_provider = a.selected_provider_id is Some(_) &&
    sel_id == a.selected_provider_id
  let next_custom = same_provider && a.custom_model
  let sel_model = if same_provider {
    a.selected_model
  } else {
    match default_p {
      Some(p) if p.models.length() > 0 => p.models[0].id
      _ => ""
    }
  }
  let candidate : ProductFormAssistState = {
    ..a,
    providers: AssistProvidersReady(providers),
    selected_provider_id: sel_id,
    selected_model: sel_model,
    custom_model: next_custom,
  }
  {
    ..self,
    products_authoring: {
      ..pa,
      assist: { ..candidate, selected_effort: candidate.valid_effort(), },
    },
  }
}

///|
/// Handles a `FormAssistProvidersFailed` reply cleanly.
fn Model::handle_form_assist_providers_failed(
  self : Model,
  gen : Int32,
  reason : String,
) -> Model {
  let pa = self.products_authoring
  let a = pa.assist
  guard a.providers is AssistProvidersLoading(expected) && expected == gen else {
    return self
  }
  {
    ..self,
    products_authoring: {
      ..pa,
      assist: { ..a, providers: AssistProvidersFailed(reason), },
    },
  }
}

///|
/// Handles `AgentStartSucceeded` when `req_id` belongs to Studio Assist.
/// Returns `Some((next_model, effects))` if consumed, `None` to let the normal
/// Agent drawer handle it.
fn Model::try_handle_form_assist_start_succeeded(
  self : Model,
  req_id : String,
  reply : @app.StartAgentSessionReply,
) -> (Model, Array[Effect])? {
  let pa = self.products_authoring
  let a = pa.assist
  match a.phase {
    AssistStarting(req_key~, ..) | AssistReconcilingStart(req_key~, ..) if req_key.client_request_id ==
      req_id => {
      if !self.form_assist_key_is_current(req_key) {
        return Some((self, []))
      }
      let read_gen = 1
      let next_assist = {
        ..a,
        phase: AssistRunning(
          req_key~,
          session_id=reply.session_id,
          turn_id=reply.turn_id,
          read_generation=read_gen,
          last_sequence=reply.start_sequence,
        ),
      }
      let effects : Array[Effect] = if self.connection is Connected {
        [
          Call(
            ReadAgentSession(reply.session_id, read_gen, {
              session_id: reply.session_id,
              after_sequence: None,
            }),
          ),
        ]
      } else {
        []
      }
      Some(
        (
          { ..self, products_authoring: { ..pa, assist: next_assist, }, },
          effects,
        ),
      )
    }
    _ => None
  }
}

///|
/// Handles `AgentStartFailed` when `req_id` belongs to Studio Assist.
fn Model::try_handle_form_assist_start_failed(
  self : Model,
  req_id : String,
  failure : AgentRpcFailure,
) -> (Model, Array[Effect])? {
  let pa = self.products_authoring
  let a = pa.assist
  match a.phase {
    AssistStarting(req_key~, request~)
    | AssistReconcilingStart(req_key~, request~) if req_key.client_request_id ==
      req_id => {
      if !self.form_assist_key_is_current(req_key) {
        return Some((self, []))
      }
      match failure {
        Transport(_) if !(self.connection is Connected) =>
          Some(
            (
              {
                ..self,
                products_authoring: {
                  ..pa,
                  assist: {
                    ..a,
                    phase: AssistReconcilingStart(req_key~, request~),
                  },
                },
              },
              [],
            ),
          )
        Transport(reason) | RemoteRefusal(reason) =>
          Some(
            (
              {
                ..self,
                products_authoring: {
                  ..pa,
                  assist: {
                    ..a,
                    phase: AssistTerminalNotice(
                      kind=NoticeFailed,
                      message="Could not start Assist form: \{reason}",
                      findings=[],
                      missing_fields=[],
                      session_id=None,
                    ),
                  },
                },
              },
              [FocusElementId(studio_assist_status_id)],
            ),
          )
      }
    }
    _ => None
  }
}

///|
/// Reconciles an `AgentSessionRead` reply against an active Studio Assist turn.
fn Model::handle_form_assist_session_read(
  self : Model,
  sid : String,
  detail : @app.AgentSessionDetailDto,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let a = pa.assist
  let (req_key, turn_id) = match a.phase {
    AssistRunning(req_key~, session_id~, turn_id~, ..)
    | AssistCancelling(req_key~, session_id~, turn_id~, ..) if session_id == sid =>
      (req_key, turn_id)
    _ => return (self, [])
  }
  for t in detail.turns {
    if t.turn_id == turn_id {
      match t.status {
        Completed | Failed(_) | Cancelled | Interrupted(_) =>
          return self.reconcile_form_assist_terminal_outcome(
            req_key,
            sid,
            t.status,
            t.structured_output,
          )
        Active | Cancelling => ()
      }
    }
  }
  (self, [])
}

///|
/// Reconciles a live `AgentSessionEvent` against an active Studio Assist turn
/// (including cancellation initiated from the Sessions view!).
fn Model::handle_form_assist_session_event(
  self : Model,
  ev : @app.AgentSessionEvent,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let a = pa.assist
  let (req_key, turn_id, read_generation, last_seq) = match a.phase {
    AssistRunning(
      req_key~,
      session_id~,
      turn_id~,
      read_generation~,
      last_sequence~,
    ) if session_id == ev.session_id =>
      (req_key, turn_id, read_generation, last_sequence)
    AssistCancelling(req_key~, session_id~, turn_id~, read_generation~) if session_id ==
      ev.session_id => (req_key, turn_id, read_generation, 0L)
    _ => return (self, [])
  }
  if ev.sequence <= last_seq {
    return (self, [])
  }
  match ev.payload {
    TurnCompleted(turn_id=tid, structured_output~, ..) if tid == turn_id =>
      self.reconcile_form_assist_terminal_outcome(
        req_key,
        ev.session_id,
        Completed,
        structured_output,
      )
    TurnFailed(turn_id=tid, reason~, ..) if tid == turn_id =>
      self.reconcile_form_assist_terminal_outcome(
        req_key,
        ev.session_id,
        Failed(reason~),
        None,
      )
    TurnInterrupted(turn_id=tid, reason~, ..) if tid == turn_id =>
      self.reconcile_form_assist_terminal_outcome(
        req_key,
        ev.session_id,
        Interrupted(reason~),
        None,
      )
    TurnCancelled(turn_id=tid, ..) if tid == turn_id =>
      self.reconcile_form_assist_terminal_outcome(
        req_key,
        ev.session_id,
        Cancelled,
        None,
      )
    CancelRequested(turn_id=tid) if tid == turn_id =>
      (
        {
          ..self,
          products_authoring: {
            ..pa,
            assist: {
              ..a,
              phase: AssistCancelling(
                req_key~,
                session_id=ev.session_id,
                turn_id~,
                read_generation~,
              ),
            },
          },
        },
        [],
      )
    _ => {
      let next_phase = match a.phase {
        AssistRunning(..) =>
          AssistRunning(
            req_key~,
            session_id=ev.session_id,
            turn_id~,
            read_generation~,
            last_sequence=ev.sequence,
          )
        other => other
      }
      (
        {
          ..self,
          products_authoring: { ..pa, assist: { ..a, phase: next_phase, }, },
        },
        [],
      )
    }
  }
}

///|
/// Handles a `ProductAssistSubsetPreviewReplied` message: only merges the
/// selected values into the unsaved draft when `(ws_id, seq, draft_revision)`
/// match the active pending subset preview AND preview is `Available` with zero
/// blocking errors (`CHECK-1`, `UI-1`).
fn Model::handle_form_assist_subset_preview_replied(
  self : Model,
  ws_id : @app.WorkspaceId,
  seq : Int32,
  preview : @app.ProductDraftPreview,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let a = pa.assist
  guard a.phase
    is AssistReviewing(
      req_key~,
      session_id~,
      outcome~,
      suggestions~,
      findings~,
      placement_impact~,
      selected_fields~,
      dismissed_fields~,
      placement_confirmed~,
      sources_expanded~,
      preview_state=SubsetPreviewPending(
        preview_seq=expected_seq,
        draft_revision=expected_rev,
        selected_fields=pending_sel,
        ..
      ),
    ) else {
    return (self, [])
  }
  guard expected_seq == seq &&
    self.form_assist_key_is_current(req_key) &&
    req_key.workspace_id == ws_id &&
    pa.draft_revision == expected_rev else {
    return (self, [])
  }
  if subset_requires_placement_confirmation(pending_sel, placement_impact) &&
    !placement_confirmed {
    return (self, [])
  }
  guard pa.draft is Some(draft) else { return (self, []) }
  match preview {
    Unavailable(reason) =>
      (
        {
          ..self,
          products_authoring: {
            ..pa,
            assist: {
              ..a,
              phase: AssistReviewing(
                req_key~,
                session_id~,
                outcome~,
                suggestions~,
                findings~,
                placement_impact~,
                selected_fields~,
                dismissed_fields~,
                placement_confirmed~,
                sources_expanded~,
                preview_state=SubsetPreviewFailed(
                  message="Selected subset could not be verified: \{reason}. Revise the selection or start a new Assist form request.",
                  findings=[],
                ),
              ),
            },
          },
        },
        [FocusElementId(studio_assist_preview_error_id)],
      )
    Available(findings=sub_findings, ..) => {
      let has_blocking = sub_findings.iter().any(f => f.severity is Error)
      if has_blocking {
        (
          {
            ..self,
            products_authoring: {
              ..pa,
              assist: {
                ..a,
                phase: AssistReviewing(
                  req_key~,
                  session_id~,
                  outcome~,
                  suggestions~,
                  findings~,
                  placement_impact~,
                  selected_fields~,
                  dismissed_fields~,
                  placement_confirmed~,
                  sources_expanded~,
                  preview_state=SubsetPreviewFailed(
                    message="Selected subset has blocking ProductProfile errors. Adjust your field selection or revise the draft before confirming.",
                    findings=sub_findings,
                  ),
                ),
              },
            },
          },
          [FocusElementId(studio_assist_preview_error_id)],
        )
      } else {
        let writable_bundles : ReadOnlyArray[String] = match
          self.active_products_report() {
          Some(r) => r.writable_bundles
          None => []
        }
        let merged = apply_selected_form_suggestions_to_draft(
          draft, suggestions, pending_sel, writable_bundles,
        )
        let count = pending_sel.length()
        (
          {
            ..self,
            products_authoring: {
              ..pa,
              draft: Some(merged),
              draft_revision: pa.draft_revision + 1L,
              preview_load: PreviewIdle,
              assist: {
                ..a,
                requested_fields: [],
                phase: AssistTerminalNotice(
                  kind=NoticeMerged,
                  message="Applied \{count} verified suggestion(s) to the unsaved draft. Review the form and choose Save when ready.",
                  findings=sub_findings,
                  missing_fields=[],
                  session_id=Some(session_id),
                ),
              },
            },
          },
          [FocusElementId(studio_assist_status_id)],
        )
      }
    }
  }
}

///|
/// Handles `ProductAssistSubsetPreviewFailed` cleanly without mutating the draft.
fn Model::handle_form_assist_subset_preview_failed(
  self : Model,
  ws_id : @app.WorkspaceId,
  seq : Int32,
  reason : String,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let a = pa.assist
  guard a.phase
    is AssistReviewing(
      req_key~,
      session_id~,
      outcome~,
      suggestions~,
      findings~,
      placement_impact~,
      selected_fields~,
      dismissed_fields~,
      placement_confirmed~,
      sources_expanded~,
      preview_state=SubsetPreviewPending(
        preview_seq=expected_seq,
        draft_revision=expected_rev,
        ..
      ),
    ) else {
    return (self, [])
  }
  guard expected_seq == seq &&
    self.form_assist_key_is_current(req_key) &&
    req_key.workspace_id == ws_id &&
    pa.draft_revision == expected_rev else {
    return (self, [])
  }
  (
    {
      ..self,
      products_authoring: {
        ..pa,
        assist: {
          ..a,
          phase: AssistReviewing(
            req_key~,
            session_id~,
            outcome~,
            suggestions~,
            findings~,
            placement_impact~,
            selected_fields~,
            dismissed_fields~,
            placement_confirmed~,
            sources_expanded~,
            preview_state=SubsetPreviewFailed(
              message="Subset verification failed: \{reason}. Revise your selection or retry.",
              findings=[],
            ),
          ),
        },
      },
    },
    [FocusElementId(studio_assist_preview_error_id)],
  )
}

///|
/// Handles `AgentSessionReadFailed` for a tracked Studio Assist session so
/// Studio never stays stuck in `AssistRunning` or `AssistCancelling`.
fn Model::handle_form_assist_session_read_failed(
  self : Model,
  sid : String,
  reason : String,
) -> (Model, Array[Effect]) {
  let pa = self.products_authoring
  let a = pa.assist
  match a.phase {
    AssistRunning(req_key~, session_id~, ..)
    | AssistCancelling(req_key~, session_id~, ..) if session_id == sid &&
      self.form_assist_key_is_current(req_key) =>
      (
        {
          ..self,
          products_authoring: {
            ..pa,
            assist: {
              ..a,
              phase: AssistTerminalNotice(
                kind=NoticeFailed,
                message="Could not read Assist form session status: \{reason}. Your draft was not modified.",
                findings=[],
                missing_fields=[],
                session_id=Some(session_id),
              ),
            },
          },
        },
        [FocusElementId(studio_assist_status_id)],
      )
    _ => (self, [])
  }
}

///|
/// Handles `AgentCancelFailed` when Studio Assist owns the active cancellation
/// so Studio recovers cleanly without leaking notices into `model.agents.notice`.
fn Model::handle_form_assist_cancel_failed(
  self : Model,
  reason : String,
) -> (Model, Array[Effect], Bool) {
  let pa = self.products_authoring
  let a = pa.assist
  match a.phase {
    AssistCancelling(req_key~, session_id~, ..) if self.form_assist_key_is_current(
        req_key,
      ) =>
      (
        {
          ..self,
          products_authoring: {
            ..pa,
            assist: {
              ..a,
              phase: AssistTerminalNotice(
                kind=NoticeFailed,
                message="Could not cancel Assist form turn: \{reason}. Your draft was not modified.",
                findings=[],
                missing_fields=[],
                session_id=Some(session_id),
              ),
            },
          },
        },
        [FocusElementId(studio_assist_status_id)],
        true,
      )
    _ => (self, [], false)
  }
}
