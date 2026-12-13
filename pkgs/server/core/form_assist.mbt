// Pure four-target FORM-2 engine: stored product baseline extraction, server-
// derived field eligibility with spoof detection and deliberate-clear locks,
// full-answer suggestion verification, and placement-aware candidate overlay
// for Product, Suite, and Component forms. Performs no I/O.

///|
/// Stored baseline for an existing Product, Suite, or Component loaded from the
/// workspace `ProductsReport` (`FORM-2`).
#derive(Eq, Debug)
pub(all) struct StoredProductFormBaseline {
  kind : @app.ProductResourceKind
  bundle_label : String
  document_path : String
  access : @app.SourceAccess
  fingerprint : String
  title : String
  description : String?
  owner : String?
  version : String?
  versioning_strategy : @app.VersioningStrategy?
  lifecycle : @app.ProductLifecycle?
  component_kind : String?
  tags : ReadOnlyArray[String]
  repositories : ReadOnlyArray[String]
  charter : @app.ProductFormCharterState
  attributes : ReadOnlyArray[@app.ResourceAttribute]
}

///|
pub extend StoredProductFormBaseline with Eq::{equal, not_equal}

///|
pub extend StoredProductFormBaseline with @debug.Debug::{to_repr}

///|
/// Typed refusal raised while resolving a `ProductFormTarget` baseline or
/// computing server-enforced field eligibility (`FORM-2`).
#derive(Eq, Debug)
pub(all) suberror FormEligibilityError {
  TargetNotFound(bundle_label~ : String, document_path~ : String)
  ReadOnlyTarget(bundle_label~ : String, document_path~ : String)
  MissingStoredFingerprint(bundle_label~ : String, document_path~ : String)
  FingerprintMismatch(expected~ : String, current~ : String)
  ResourceKindMismatch(
    expected~ : @app.ProductResourceKind,
    actual~ : @app.ProductResourceKind,
  )
  MissingStoredBaselineForUpdate
  UnexpectedStoredBaselineForCreate
  InconsistentVisibleSnapshot(field~ : String, detail~ : String)
  UnsupportedRequestedField(field~ : @app.ProductFormFieldId, reason~ : String)
  InvalidCreatePlacement(@app.CreatePlacementError)
}

///|
pub extend FormEligibilityError with Eq::{equal, not_equal}

///|
pub extend FormEligibilityError with @debug.Debug::{to_repr}

///|
/// Human-readable message for a `FormEligibilityError`.
pub fn FormEligibilityError::message(self : FormEligibilityError) -> String {
  match self {
    TargetNotFound(bundle_label~, document_path~) =>
      "Product target '\{bundle_label}:\{document_path}' was not found in the workspace."
    ReadOnlyTarget(bundle_label~, document_path~) =>
      "Product target '\{bundle_label}:\{document_path}' is read-only and cannot be assisted for editing."
    MissingStoredFingerprint(bundle_label~, document_path~) =>
      "Product target '\{bundle_label}:\{document_path}' has no stored fingerprint."
    FingerprintMismatch(expected~, current~) =>
      "Product file changed on disk (expected fingerprint '\{expected}', current '\{current}')."
    ResourceKindMismatch(expected~, actual~) =>
      "Product target kind mismatch: form declared \{@debug.to_string(expected)}, stored resource is \{@debug.to_string(actual)}."
    MissingStoredBaselineForUpdate =>
      "Update form eligibility requires the stored product baseline."
    UnexpectedStoredBaselineForCreate =>
      "Create form eligibility must not receive a stored update baseline."
    InconsistentVisibleSnapshot(field~, detail~) =>
      "Submitted visible value for '\{field}' conflicts with the effective draft: \{detail}"
    UnsupportedRequestedField(field~, reason~) =>
      "Field '\{@debug.to_string(field)}' cannot be requested for replacement: \{reason}"
    InvalidCreatePlacement(err) =>
      match err {
        BlankBundleDir => "Create form bundle directory must not be blank."
        BlankOrInvalidDocumentPath(p) =>
          "Create form document path '\{p}' is invalid."
        BootstrapRequiredForMissingBundle(bundle_dir~) =>
          "Bundle '\{bundle_dir}' does not exist and bootstrap_bundle is disabled."
      }
  }
}

///|
/// Effective field snapshot derived strictly on the server from the baseline
/// and sparse patch (or create draft) (`FORM-2`).
#derive(Eq, Debug)
pub(all) struct EffectiveProductFormValues {
  kind : @app.ProductResourceKind
  title : String
  description : String?
  owner : String?
  version : String?
  versioning_strategy : @app.VersioningStrategy?
  lifecycle : @app.ProductLifecycle?
  component_kind : String?
  tags : ReadOnlyArray[String]
  repositories : ReadOnlyArray[String]
  charter : @app.ProductFormCharterState
  attributes : ReadOnlyArray[@app.ResourceAttribute]
}

///|
pub extend EffectiveProductFormValues with Eq::{equal, not_equal}

///|
pub extend EffectiveProductFormValues with @debug.Debug::{to_repr}

///|
/// Frozen server-computed eligibility and placement state for one `AssistForm`
/// turn (`FORM-2`).
#derive(Eq, Debug)
pub(all) struct ComputedFormEligibility {
  target : @app.ProductFormTarget
  effective : EffectiveProductFormValues
  supported_fields : ReadOnlyArray[@app.ProductFormFieldId]
  cleared_fields : ReadOnlyArray[@app.ProductFormFieldId]
  eligible_fields : ReadOnlyArray[@app.ProductFormFieldId]
  locked_fields : ReadOnlyArray[@app.ProductFormFieldId]
  original_create_placement : @app.ResolvedCreatePlacement?
  stored_fingerprint : String?
}

///|
pub extend ComputedFormEligibility with Eq::{equal, not_equal}

///|
pub extend ComputedFormEligibility with @debug.Debug::{to_repr}

///|
/// Typed refusal raised when a model's `ProductFormCandidateAnswer` violates
/// any `FORM-2` invariant. Any single violation rejects the entire answer.
#derive(Eq, Debug)
pub(all) suberror FormSuggestionError {
  DuplicateSuggestedField(@app.ProductFormFieldId)
  IneligibleField(@app.ProductFormFieldId)
  InvalidFieldValue(
    field~ : @app.ProductFormFieldId,
    value~ : @app.ProductFormFieldValue,
  )
  FabricatedSourceId(field~ : @app.ProductFormFieldId, source_id~ : String)
  DuplicateSourceId(field~ : @app.ProductFormFieldId, source_id~ : String)
  InvalidDerivedPlacement(@app.CreatePlacementError)
  LockedFieldMutated(@app.ProductFormFieldId)
}

///|
pub extend FormSuggestionError with Eq::{equal, not_equal}

///|
pub extend FormSuggestionError with @debug.Debug::{to_repr}

///|
/// Human-readable message for a `FormSuggestionError`.
pub fn FormSuggestionError::message(self : FormSuggestionError) -> String {
  match self {
    DuplicateSuggestedField(f) =>
      "Answer contained duplicate suggestions for field '\{@debug.to_string(f)}'."
    IneligibleField(f) =>
      "Answer proposed a value for locked or unsupported field '\{@debug.to_string(f)}'."
    InvalidFieldValue(field~, ..) =>
      "Answer proposed an empty or mistyped value for field '\{@debug.to_string(field)}'."
    FabricatedSourceId(field~, source_id~) =>
      "Suggestion for '\{@debug.to_string(field)}' cited unknown evidence source '\{source_id}'."
    DuplicateSourceId(field~, source_id~) =>
      "Suggestion for '\{@debug.to_string(field)}' cited duplicate source '\{source_id}'."
    InvalidDerivedPlacement(err) =>
      match err {
        BlankBundleDir =>
          "Derived create placement produced a blank bundle directory."
        BlankOrInvalidDocumentPath(p) =>
          "Derived create placement produced an invalid document path '\{p}'."
        BootstrapRequiredForMissingBundle(bundle_dir~) =>
          "Derived title placement targets missing bundle '\{bundle_dir}' while bootstrap_bundle is disabled."
      }
    LockedFieldMutated(f) =>
      "Internal guard: locked field '\{@debug.to_string(f)}' changed during overlay."
  }
}

///|
/// Result of verifying a candidate answer against `FORM-2` and overlaying it
/// onto the form baseline for `ProductProfile` preview (`CHECK-1`).
#derive(Eq, Debug)
pub(all) struct VerifiedCandidateOverlay {
  suggestions : ReadOnlyArray[@app.ProductFormSuggestion]
  candidate_save_mode : @app.ProductSaveMode
  candidate_effective : EffectiveProductFormValues
  placement_impact : @app.ProductFormPlacementImpact?
}

///|
pub extend VerifiedCandidateOverlay with Eq::{equal, not_equal}

///|
pub extend VerifiedCandidateOverlay with @debug.Debug::{to_repr}

///|
fn trim_non_empty(s : String?) -> String? {
  match s {
    None => None
    Some(raw) => {
      let t = raw.trim().to_owned()
      if t.is_empty() {
        None
      } else {
        Some(t)
      }
    }
  }
}

///|
fn trim_string_to_opt(raw : String) -> String? {
  let t = raw.trim().to_owned()
  if t.is_empty() {
    None
  } else {
    Some(t)
  }
}

///|
fn charter_state_from_status(
  status : @app.CharterStatus,
) -> @app.ProductFormCharterState {
  match status {
    Missing => NoCharter
    Present(summary) =>
      match summary.source {
        InlineSection =>
          InlineCharter(
            preamble=summary.preamble,
            why_it_exists=trim_non_empty(summary.why_it_exists),
            who_it_serves=trim_non_empty(summary.who_it_serves),
            what_it_does_not_do=trim_non_empty(summary.what_it_does_not_do),
          )
        LinkedDocument(document_path~, ..) =>
          LinkedCharter(path=document_path, create_if_missing=false)
      }
  }
}

///|
fn charter_state_from_draft(
  draft : @app.CharterDraft?,
) -> @app.ProductFormCharterState {
  match draft {
    None => NoCharter
    Some(
      Inline(preamble~, why_it_exists~, who_it_serves~, what_it_does_not_do~),
    ) =>
      InlineCharter(
        preamble~,
        why_it_exists=trim_non_empty(why_it_exists),
        who_it_serves=trim_non_empty(who_it_serves),
        what_it_does_not_do=trim_non_empty(what_it_does_not_do),
      )
    Some(Linked(path~, create_if_missing~)) =>
      LinkedCharter(path~, create_if_missing~)
  }
}

///|
fn product_resource_kind_of(
  kind : @app.ProductKind,
) -> @app.ProductResourceKind {
  match kind {
    Product => Product
    Suite => Suite
  }
}

///|
/// Extracts the stored baseline of an existing Product, Suite, or Component
/// from a loaded workspace `ProductsReport` (`FORM-2`).
pub fn find_stored_product_baseline(
  report : @app.ProductsReport,
  kind~ : @app.ProductResourceKind,
  bundle_label~ : String,
  document_path~ : String,
) -> StoredProductFormBaseline raise FormEligibilityError {
  let norm_doc = match normalize_product_bundle_doc_path(document_path) {
    Ok(p) => p
    Err(_) => document_path.trim().to_owned()
  }
  for prod in report.products {
    if prod.bundle_label == bundle_label && prod.document_path == norm_doc {
      let actual_kind = product_resource_kind_of(prod.kind)
      if actual_kind != kind {
        raise ResourceKindMismatch(expected=kind, actual=actual_kind)
      }
      if prod.access is ReadOnly {
        raise ReadOnlyTarget(bundle_label~, document_path=norm_doc)
      }
      let fp = match prod.document_fingerprint {
        Some(f) if !f.trim().is_empty() => f
        _ =>
          raise MissingStoredFingerprint(bundle_label~, document_path=norm_doc)
      }
      return {
        kind: actual_kind,
        bundle_label: prod.bundle_label,
        document_path: prod.document_path,
        access: prod.access,
        fingerprint: fp,
        title: prod.title,
        description: trim_string_to_opt(prod.description),
        owner: trim_non_empty(prod.owner),
        version: trim_non_empty(prod.version),
        versioning_strategy: prod.versioning_strategy,
        lifecycle: prod.lifecycle,
        component_kind: None,
        tags: prod.tags,
        repositories: prod.repositories,
        charter: charter_state_from_status(prod.charter),
        attributes: prod.attributes,
      }
    }
    for comp in prod.components {
      if comp.bundle_label == bundle_label && comp.document_path == norm_doc {
        if kind != Component {
          raise ResourceKindMismatch(expected=kind, actual=Component)
        }
        if comp.access is ReadOnly {
          raise ReadOnlyTarget(bundle_label~, document_path=norm_doc)
        }
        let fp = match comp.document_fingerprint {
          Some(f) if !f.trim().is_empty() => f
          _ =>
            raise MissingStoredFingerprint(
              bundle_label~,
              document_path=norm_doc,
            )
        }
        return {
          kind: Component,
          bundle_label: comp.bundle_label,
          document_path: comp.document_path,
          access: comp.access,
          fingerprint: fp,
          title: comp.title,
          description: trim_string_to_opt(comp.description),
          owner: trim_non_empty(comp.owner),
          version: trim_non_empty(comp.version),
          versioning_strategy: comp.versioning_strategy,
          lifecycle: comp.lifecycle,
          component_kind: trim_non_empty(comp.kind),
          tags: [],
          repositories: comp.repositories,
          charter: charter_state_from_status(comp.charter),
          attributes: comp.attributes,
        }
      }
    }
  }
  for comp in report.standalone_components {
    if comp.bundle_label == bundle_label && comp.document_path == norm_doc {
      if kind != Component {
        raise ResourceKindMismatch(expected=kind, actual=Component)
      }
      if comp.access is ReadOnly {
        raise ReadOnlyTarget(bundle_label~, document_path=norm_doc)
      }
      let fp = match comp.document_fingerprint {
        Some(f) if !f.trim().is_empty() => f
        _ =>
          raise MissingStoredFingerprint(bundle_label~, document_path=norm_doc)
      }
      return {
        kind: Component,
        bundle_label: comp.bundle_label,
        document_path: comp.document_path,
        access: comp.access,
        fingerprint: fp,
        title: comp.title,
        description: trim_string_to_opt(comp.description),
        owner: trim_non_empty(comp.owner),
        version: trim_non_empty(comp.version),
        versioning_strategy: comp.versioning_strategy,
        lifecycle: comp.lifecycle,
        component_kind: trim_non_empty(comp.kind),
        tags: [],
        repositories: comp.repositories,
        charter: charter_state_from_status(comp.charter),
        attributes: comp.attributes,
      }
    }
  }
  raise TargetNotFound(bundle_label~, document_path=norm_doc)
}

///|
fn overlay_opt_string(
  base : String?,
  patch : @app.FieldPatchDto[String],
) -> String? {
  match patch {
    Keep => base
    Clear => None
    Set(v) => trim_string_to_opt(v)
  }
}

///|
fn overlay_opt_vs(
  base : @app.VersioningStrategy?,
  patch : @app.FieldPatchDto[@app.VersioningStrategy],
) -> @app.VersioningStrategy? {
  match patch {
    Keep => base
    Clear => None
    Set(v) => Some(v)
  }
}

///|
fn overlay_opt_lc(
  base : @app.ProductLifecycle?,
  patch : @app.FieldPatchDto[@app.ProductLifecycle],
) -> @app.ProductLifecycle? {
  match patch {
    Keep => base
    Clear => None
    Set(v) => Some(v)
  }
}

///|
fn overlay_list(
  base : ReadOnlyArray[String],
  patch : @app.FieldPatchDto[ReadOnlyArray[String]],
) -> ReadOnlyArray[String] {
  match patch {
    Keep => base
    Clear => []
    Set(v) => v
  }
}

///|
fn overlay_attributes(
  base : ReadOnlyArray[@app.ResourceAttribute],
  upserts : ReadOnlyArray[@app.ResourceAttribute],
  removes : ReadOnlyArray[String],
) -> ReadOnlyArray[@app.ResourceAttribute] {
  let remove_lower : Array[String] = removes
    .iter()
    .map(k => k.trim().to_owned().to_lower())
    .collect()
  let out : Array[@app.ResourceAttribute] = []
  for attr in base {
    let lower = attr.key.trim().to_owned().to_lower()
    if !remove_lower.contains(lower) {
      out.push(attr)
    }
  }
  for up in upserts {
    let lower = up.key.trim().to_owned().to_lower()
    let mut replaced = false
    for i in 0..<out.length() {
      if out[i].key.trim().to_owned().to_lower() == lower {
        out[i] = up
        replaced = true
        break
      }
    }
    if !replaced {
      out.push(up)
    }
  }
  ReadOnlyArray::from_array(out)
}

///|
fn push_unique_field(
  arr : Array[@app.ProductFormFieldId],
  field : @app.ProductFormFieldId,
) -> Unit {
  if !arr.contains(field) {
    arr.push(field)
  }
}

///|
fn normalize_list_for_compare(xs : ReadOnlyArray[String]) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    let t = x.trim().to_owned()
    if !t.is_empty() {
      out.push(t)
    }
  }
  out
}

///|
fn is_blank_inline_charter(c : @app.ProductFormCharterState) -> Bool {
  match c {
    InlineCharter(
      preamble~,
      why_it_exists~,
      who_it_serves~,
      what_it_does_not_do~,
    ) =>
      preamble.trim().is_empty() &&
      trim_non_empty(why_it_exists) is None &&
      trim_non_empty(who_it_serves) is None &&
      trim_non_empty(what_it_does_not_do) is None
    _ => false
  }
}

///|
fn same_charter_state(
  a : @app.ProductFormCharterState,
  b : @app.ProductFormCharterState,
) -> Bool {
  match (a, b) {
    (NoCharter, NoCharter) => true
    (
      InlineCharter(
        preamble=p1,
        why_it_exists=w1,
        who_it_serves=h1,
        what_it_does_not_do=n1,
      ),
      InlineCharter(
        preamble=p2,
        why_it_exists=w2,
        who_it_serves=h2,
        what_it_does_not_do=n2,
      ),
    ) =>
      p1.trim().to_owned() == p2.trim().to_owned() &&
      trim_non_empty(w1) == trim_non_empty(w2) &&
      trim_non_empty(h1) == trim_non_empty(h2) &&
      trim_non_empty(n1) == trim_non_empty(n2)
    (
      LinkedCharter(path=p1, create_if_missing=c1),
      LinkedCharter(path=p2, create_if_missing=c2),
    ) => p1.trim().to_owned() == p2.trim().to_owned() && c1 == c2
    _ => false
  }
}

///|
fn verify_visible_matches_effective(
  effective : EffectiveProductFormValues,
  visible : @app.ProductFormVisibleValues,
) -> Unit raise FormEligibilityError {
  if visible.title.trim().to_owned() != effective.title.trim().to_owned() {
    raise InconsistentVisibleSnapshot(
      field="title",
      detail="visible title does not match effective title",
    )
  }
  if trim_non_empty(visible.description) != effective.description {
    raise InconsistentVisibleSnapshot(
      field="description",
      detail="visible description does not match effective description",
    )
  }
  if trim_non_empty(visible.owner) != effective.owner {
    raise InconsistentVisibleSnapshot(
      field="owner",
      detail="visible owner does not match effective owner",
    )
  }
  if trim_non_empty(visible.version) != effective.version {
    raise InconsistentVisibleSnapshot(
      field="version",
      detail="visible version does not match effective version",
    )
  }
  if visible.versioning_strategy != effective.versioning_strategy {
    raise InconsistentVisibleSnapshot(
      field="versioning_strategy",
      detail="visible versioning_strategy does not match effective value",
    )
  }
  if visible.lifecycle != effective.lifecycle {
    raise InconsistentVisibleSnapshot(
      field="lifecycle",
      detail="visible lifecycle does not match effective value",
    )
  }
  if effective.kind == Component &&
    trim_non_empty(visible.component_kind) != effective.component_kind {
    raise InconsistentVisibleSnapshot(
      field="component_kind",
      detail="visible component_kind does not match effective value",
    )
  }
  if effective.kind != Component &&
    normalize_list_for_compare(visible.tags) !=
    normalize_list_for_compare(effective.tags) {
    raise InconsistentVisibleSnapshot(
      field="tags",
      detail="visible tags do not match effective tags",
    )
  }
  if normalize_list_for_compare(visible.repositories) !=
    normalize_list_for_compare(effective.repositories) {
    raise InconsistentVisibleSnapshot(
      field="repositories",
      detail="visible repositories do not match effective repositories",
    )
  }
  if !same_charter_state(visible.charter, effective.charter) {
    raise InconsistentVisibleSnapshot(
      field="charter",
      detail="visible charter does not match effective charter",
    )
  }
  // Check that every effective scalar attribute present on the server has a
  // matching visible row (so clients cannot hide a stored custom attribute value
  // or spoof an empty scalar attribute as blank).
  for eff_attr in effective.attributes {
    let eff_key = eff_attr.key.trim().to_owned()
    if !@app.is_valid_form_custom_attribute_key(eff_key) {
      continue
    }
    let matching_vis : Array[@app.ProductFormCustomAttributeRow] = []
    for row in visible.attributes {
      if row.key.trim().to_owned().to_lower() == eff_key.to_lower() {
        matching_vis.push(row)
      }
    }
    if matching_vis.length() == 1 && eff_attr.is_scalar {
      let row = matching_vis[0]
      if !row.is_scalar ||
        row.value.trim().to_owned() != eff_attr.value.trim().to_owned() {
        raise InconsistentVisibleSnapshot(
          field="attributes.\{eff_key}",
          detail="visible attribute value does not match effective value",
        )
      }
    }
  }
}

///|
fn same_form_field_ci(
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
fn field_list_contains_ci(
  list : ReadOnlyArray[@app.ProductFormFieldId],
  target : @app.ProductFormFieldId,
) -> Bool {
  for f in list {
    if same_form_field_ci(f, target) {
      return true
    }
  }
  false
}

///|
fn field_array_contains_ci(
  list : Array[@app.ProductFormFieldId],
  target : @app.ProductFormFieldId,
) -> Bool {
  for f in list {
    if same_form_field_ci(f, target) {
      return true
    }
  }
  false
}

///|
/// Returns the exact list of custom attribute rows that are eligible to be
/// supported by form assistance: valid `x-*` key, `is_scalar == true`, and
/// case-insensitively unique across ALL rows (stored baseline, effective, and
/// visible rows — including complex and invalid rows).
fn supported_custom_attribute_keys(
  stored_attrs : ReadOnlyArray[@app.ResourceAttribute],
  effective_attrs : ReadOnlyArray[@app.ResourceAttribute],
  visible_attrs : ReadOnlyArray[@app.ProductFormCustomAttributeRow],
) -> Array[String] {
  // Count case-insensitive occurrences in visible rows (the Studio rows the
  // user is editing) and in effective stored rows.
  let vis_counts : Map[String, Int32] = Map([])
  for row in visible_attrs {
    let lower = row.key.trim().to_owned().to_lower()
    if !lower.is_empty() {
      vis_counts[lower] = vis_counts.get(lower).unwrap_or(0) + 1
    }
  }
  let eff_counts : Map[String, Int32] = Map([])
  for attr in effective_attrs {
    let lower = attr.key.trim().to_owned().to_lower()
    if !lower.is_empty() {
      eff_counts[lower] = eff_counts.get(lower).unwrap_or(0) + 1
    }
  }
  let keys : Array[String] = []
  for row in visible_attrs {
    let k = row.key.trim().to_owned()
    let lower = k.to_lower()
    if !@app.is_valid_form_custom_attribute_key(k) {
      continue
    }
    if !row.is_scalar {
      continue
    }
    if vis_counts.get(lower).unwrap_or(0) != 1 {
      continue
    }
    if eff_counts.get(lower).unwrap_or(0) > 1 {
      continue
    }
    // If the key exists in the stored baseline OR effective attrs, it MUST be
    // scalar — a client patch cannot convert/remove a stored complex attribute
    // into an eligible scalar field (`FORM-2`).
    let mut stored_complex = false
    for s in stored_attrs {
      if s.key.trim().to_owned().to_lower() == lower && !s.is_scalar {
        stored_complex = true
      }
    }
    for eff in effective_attrs {
      if eff.key.trim().to_owned().to_lower() == lower && !eff.is_scalar {
        stored_complex = true
      }
    }
    if stored_complex {
      continue
    }
    keys.push(k)
  }
  keys
}

///|
fn effective_field_is_blank(
  effective : EffectiveProductFormValues,
  visible : @app.ProductFormVisibleValues,
  field : @app.ProductFormFieldId,
) -> Bool {
  match field {
    Title => effective.title.trim().is_empty()
    Description => effective.description is None
    Owner => effective.owner is None
    Version => effective.version is None
    VersioningStrategy => effective.versioning_strategy is None
    Lifecycle => effective.lifecycle is None
    ComponentKind => effective.component_kind is None
    Tags => normalize_list_for_compare(effective.tags).is_empty()
    Repositories =>
      normalize_list_for_compare(effective.repositories).is_empty()
    CharterPreamble =>
      match effective.charter {
        InlineCharter(preamble~, ..) => preamble.trim().is_empty()
        _ => false
      }
    CharterWhy =>
      match effective.charter {
        InlineCharter(why_it_exists~, ..) =>
          trim_non_empty(why_it_exists) is None
        _ => false
      }
    CharterWho =>
      match effective.charter {
        InlineCharter(who_it_serves~, ..) =>
          trim_non_empty(who_it_serves) is None
        _ => false
      }
    CharterNot =>
      match effective.charter {
        InlineCharter(what_it_does_not_do~, ..) =>
          trim_non_empty(what_it_does_not_do) is None
        _ => false
      }
    CustomAttribute(key~) => {
      let lower = key.trim().to_owned().to_lower()
      for attr in effective.attributes {
        if attr.key.trim().to_owned().to_lower() == lower {
          return attr.value.trim().is_empty()
        }
      }
      // Blank new scalar row present in Studio visible rows (not yet in
      // effective draft attributes because empty rows are omitted from save).
      for row in visible.attributes {
        if row.key.trim().to_owned().to_lower() == lower {
          return row.value.trim().is_empty()
        }
      }
      false
    }
  }
}

///|
/// Computes the frozen server-enforced field eligibility for a `ProductFormTarget`
/// (`FORM-2`).
///
/// - For `CreateForm`, `stored` must be `None`; validates initial placement
///   through `@app.resolve_product_create_placement`.
/// - For `UpdateForm`, `stored` must be `Some(baseline)` extracted from the
///   loaded workspace; verifies fingerprint, overlays the sparse patch onto
///   stored values, detects spoofed visible values, and preserves deliberate
///   clears and populated defaults as locked unless explicitly requested.
pub fn compute_product_form_eligibility(
  target : @app.ProductFormTarget,
  stored~ : StoredProductFormBaseline?,
  writable_bundles~ : ReadOnlyArray[String],
) -> ComputedFormEligibility raise FormEligibilityError {
  let cleared : Array[@app.ProductFormFieldId] = []
  for f in target.visible.cleared_fields {
    push_unique_field(cleared, f)
  }
  let (effective, original_create_placement, stored_fingerprint) = match
    target.mode {
    CreateForm(draft~, placement~) => {
      if stored is Some(_) {
        raise UnexpectedStoredBaselineForCreate
      }
      let resolved = match
        @app.resolve_product_create_placement(
          kind=draft.kind,
          title=draft.title,
          placement~,
          writable_bundles~,
        ) {
        Ok(r) => r
        Err(err) => raise InvalidCreatePlacement(err)
      }
      let eff : EffectiveProductFormValues = {
        kind: draft.kind,
        title: draft.title,
        description: trim_non_empty(draft.description),
        owner: trim_non_empty(draft.owner),
        version: trim_non_empty(draft.version),
        versioning_strategy: draft.versioning_strategy,
        lifecycle: draft.lifecycle,
        component_kind: if draft.kind == Component {
          trim_non_empty(draft.component_kind)
        } else {
          None
        },
        tags: if draft.kind == Component {
          []
        } else {
          draft.tags
        },
        repositories: draft.repositories,
        charter: match
          (draft.charter, is_blank_inline_charter(target.visible.charter)) {
          (None, true) => target.visible.charter
          _ => charter_state_from_draft(draft.charter)
        },
        attributes: draft.attributes,
      }
      verify_visible_matches_effective(eff, target.visible)
      (eff, Some(resolved), None)
    }
    UpdateForm(kind~, patch~) => {
      let base = match stored {
        Some(b) => b
        None => raise MissingStoredBaselineForUpdate
      }
      if base.access is ReadOnly {
        raise ReadOnlyTarget(
          bundle_label=base.bundle_label,
          document_path=base.document_path,
        )
      }
      if base.kind != kind {
        raise ResourceKindMismatch(expected=kind, actual=base.kind)
      }
      if base.fingerprint != patch.expected_fingerprint {
        raise FingerprintMismatch(
          expected=patch.expected_fingerprint,
          current=base.fingerprint,
        )
      }
      let eff_title = match patch.title {
        Keep => base.title
        Clear => ""
        Set(t) => t
      }
      if patch.title is Clear ||
        (
          patch.title is Set(t) &&
          t.trim().is_empty() &&
          !base.title.trim().is_empty()
        ) {
        push_unique_field(cleared, Title)
      }
      let eff_desc = overlay_opt_string(base.description, patch.description)
      if patch.description is Clear ||
        (eff_desc is None && base.description is Some(_)) {
        push_unique_field(cleared, Description)
      }
      let eff_owner = overlay_opt_string(base.owner, patch.owner)
      if patch.owner is Clear || (eff_owner is None && base.owner is Some(_)) {
        push_unique_field(cleared, Owner)
      }
      let eff_version = overlay_opt_string(base.version, patch.version)
      if patch.version is Clear ||
        (eff_version is None && base.version is Some(_)) {
        push_unique_field(cleared, Version)
      }
      let eff_vs = overlay_opt_vs(
        base.versioning_strategy,
        patch.versioning_strategy,
      )
      if patch.versioning_strategy is Clear ||
        (eff_vs is None && base.versioning_strategy is Some(_)) {
        push_unique_field(cleared, VersioningStrategy)
      }
      let eff_lc = overlay_opt_lc(base.lifecycle, patch.lifecycle)
      if patch.lifecycle is Clear ||
        (eff_lc is None && base.lifecycle is Some(_)) {
        push_unique_field(cleared, Lifecycle)
      }
      let eff_ck = if kind == Component {
        let v = overlay_opt_string(base.component_kind, patch.component_kind)
        if patch.component_kind is Clear ||
          (v is None && base.component_kind is Some(_)) {
          push_unique_field(cleared, ComponentKind)
        }
        v
      } else {
        None
      }
      let eff_tags : ReadOnlyArray[String] = if kind == Component {
        []
      } else {
        let v = overlay_list(base.tags, patch.tags)
        if patch.tags is Clear ||
          (
            normalize_list_for_compare(v).is_empty() &&
            !normalize_list_for_compare(base.tags).is_empty()
          ) {
          push_unique_field(cleared, Tags)
        }
        v
      }
      let eff_repos = overlay_list(base.repositories, patch.repositories)
      if patch.repositories is Clear ||
        (
          normalize_list_for_compare(eff_repos).is_empty() &&
          !normalize_list_for_compare(base.repositories).is_empty()
        ) {
        push_unique_field(cleared, Repositories)
      }
      let eff_charter = match patch.charter {
        Keep =>
          match
            (base.charter, is_blank_inline_charter(target.visible.charter)) {
            (NoCharter, true) => target.visible.charter
            _ => base.charter
          }
        Clear =>
          if is_blank_inline_charter(target.visible.charter) {
            target.visible.charter
          } else {
            NoCharter
          }
        Set(ch) => charter_state_from_draft(Some(ch))
      }
      // Track deliberate clears of inline charter subfields when the user
      // cleared a stored inline subfield.
      match (base.charter, eff_charter) {
        (
          InlineCharter(
            preamble=bp,
            why_it_exists=bw,
            who_it_serves=bh,
            what_it_does_not_do=bn,
          ),
          InlineCharter(
            preamble=ep,
            why_it_exists=ew,
            who_it_serves=eh,
            what_it_does_not_do=en,
          ),
        ) => {
          if !bp.trim().is_empty() && ep.trim().is_empty() {
            push_unique_field(cleared, CharterPreamble)
          }
          if trim_non_empty(bw) is Some(_) && trim_non_empty(ew) is None {
            push_unique_field(cleared, CharterWhy)
          }
          if trim_non_empty(bh) is Some(_) && trim_non_empty(eh) is None {
            push_unique_field(cleared, CharterWho)
          }
          if trim_non_empty(bn) is Some(_) && trim_non_empty(en) is None {
            push_unique_field(cleared, CharterNot)
          }
        }
        _ => ()
      }
      let eff_attrs = overlay_attributes(
        base.attributes,
        patch.attributes_upsert,
        patch.attributes_remove,
      )
      // Track deliberate clears of stored scalar custom attributes.
      for rem in patch.attributes_remove {
        let lower = rem.trim().to_owned().to_lower()
        for row in target.visible.attributes {
          if row.key.trim().to_owned().to_lower() == lower {
            push_unique_field(
              cleared,
              CustomAttribute(key=row.key.trim().to_owned()),
            )
          }
        }
      }
      for base_attr in base.attributes {
        if base_attr.is_scalar && !base_attr.value.trim().is_empty() {
          let lower = base_attr.key.trim().to_owned().to_lower()
          for row in target.visible.attributes {
            if row.key.trim().to_owned().to_lower() == lower &&
              row.value.trim().is_empty() {
              push_unique_field(
                cleared,
                CustomAttribute(key=row.key.trim().to_owned()),
              )
            }
          }
        }
      }
      let eff : EffectiveProductFormValues = {
        kind,
        title: eff_title,
        description: eff_desc,
        owner: eff_owner,
        version: eff_version,
        versioning_strategy: eff_vs,
        lifecycle: eff_lc,
        component_kind: eff_ck,
        tags: eff_tags,
        repositories: eff_repos,
        charter: eff_charter,
        attributes: eff_attrs,
      }
      verify_visible_matches_effective(eff, target.visible)
      (eff, None, Some(base.fingerprint))
    }
  }
  // Build the exact ordered set of supported fields for this resource kind,
  // active charter editor, and unique scalar `x-*` custom attributes.
  let supported : Array[@app.ProductFormFieldId] = [
    Title,
    Description,
    Owner,
    Version,
    VersioningStrategy,
    Lifecycle,
  ]
  if effective.kind == Component {
    supported.push(ComponentKind)
  } else {
    supported.push(Tags)
  }
  supported.push(Repositories)
  if effective.charter is InlineCharter(..) {
    supported.push(CharterPreamble)
    supported.push(CharterWhy)
    supported.push(CharterWho)
    supported.push(CharterNot)
  }
  let stored_attrs : ReadOnlyArray[@app.ResourceAttribute] = match stored {
    Some(base) => base.attributes
    None => []
  }
  for
    key in supported_custom_attribute_keys(
      stored_attrs,
      effective.attributes,
      target.visible.attributes,
    ) {
    supported.push(CustomAttribute(key~))
  }
  // Every explicitly requested replacement MUST be in `supported`.
  for req_field in target.requested_fields {
    if !field_array_contains_ci(supported, req_field) {
      let reason = match req_field {
        Tags => "Components do not support tags."
        ComponentKind => "Only Components support component_kind."
        CharterPreamble | CharterWhy | CharterWho | CharterNot =>
          "Inline charter fields are only supported when the inline charter editor is active."
        CustomAttribute(key~) =>
          "Custom attribute '\{key}' must be an existing, uniquely named, valid scalar x-* row."
        _ => "Field is not supported for this resource kind."
      }
      raise UnsupportedRequestedField(field=req_field, reason~)
    }
  }
  let eligible : Array[@app.ProductFormFieldId] = []
  let locked : Array[@app.ProductFormFieldId] = []
  for field in supported {
    let is_requested = field_list_contains_ci(target.requested_fields, field)
    let is_blank = effective_field_is_blank(effective, target.visible, field)
    let is_cleared = field_array_contains_ci(cleared, field)
    if is_requested || (is_blank && !is_cleared) {
      eligible.push(field)
    } else {
      locked.push(field)
    }
  }
  {
    target,
    effective,
    supported_fields: ReadOnlyArray::from_array(supported),
    cleared_fields: ReadOnlyArray::from_array(cleared),
    eligible_fields: ReadOnlyArray::from_array(eligible),
    locked_fields: ReadOnlyArray::from_array(locked),
    original_create_placement,
    stored_fingerprint,
  }
}

///|
fn same_effective_field_value(
  a : EffectiveProductFormValues,
  b : EffectiveProductFormValues,
  field : @app.ProductFormFieldId,
) -> Bool {
  match field {
    Title => a.title == b.title
    Description => a.description == b.description
    Owner => a.owner == b.owner
    Version => a.version == b.version
    VersioningStrategy => a.versioning_strategy == b.versioning_strategy
    Lifecycle => a.lifecycle == b.lifecycle
    ComponentKind => a.component_kind == b.component_kind
    Tags => a.tags == b.tags
    Repositories => a.repositories == b.repositories
    CharterPreamble =>
      match (a.charter, b.charter) {
        (InlineCharter(preamble=p1, ..), InlineCharter(preamble=p2, ..)) =>
          p1 == p2
        (c1, c2) => c1 == c2
      }
    CharterWhy =>
      match (a.charter, b.charter) {
        (
          InlineCharter(why_it_exists=w1, ..),
          InlineCharter(why_it_exists=w2, ..),
        ) => w1 == w2
        (c1, c2) => c1 == c2
      }
    CharterWho =>
      match (a.charter, b.charter) {
        (
          InlineCharter(who_it_serves=h1, ..),
          InlineCharter(who_it_serves=h2, ..),
        ) => h1 == h2
        (c1, c2) => c1 == c2
      }
    CharterNot =>
      match (a.charter, b.charter) {
        (
          InlineCharter(what_it_does_not_do=n1, ..),
          InlineCharter(what_it_does_not_do=n2, ..),
        ) => n1 == n2
        (c1, c2) => c1 == c2
      }
    CustomAttribute(key~) => {
      let lower = key.trim().to_owned().to_lower()
      let mut va : String? = None
      let mut vb : String? = None
      for attr in a.attributes {
        if attr.key.trim().to_owned().to_lower() == lower {
          va = Some(attr.value)
        }
      }
      for attr in b.attributes {
        if attr.key.trim().to_owned().to_lower() == lower {
          vb = Some(attr.value)
        }
      }
      va == vb
    }
  }
}

///|
fn upsert_scalar_attr_in_list(
  attrs : ReadOnlyArray[@app.ResourceAttribute],
  key : String,
  value : String,
) -> ReadOnlyArray[@app.ResourceAttribute] {
  let lower = key.trim().to_owned().to_lower()
  let out : Array[@app.ResourceAttribute] = []
  let mut updated = false
  for attr in attrs {
    if attr.key.trim().to_owned().to_lower() == lower {
      out.push({ key: attr.key, value, is_scalar: true, })
      updated = true
    } else {
      out.push(attr)
    }
  }
  if !updated {
    out.push({ key, value, is_scalar: true, })
  }
  ReadOnlyArray::from_array(out)
}

///|
/// Verifies every entry in `answer` against `eligibility` (`FORM-2`) and
/// constructs the overlaid `ProductSaveMode` for `ProductProfile` preview
/// (`CHECK-1`). Any violation rejects the entire answer.
///
/// `document_exists_at` checks whether a `(bundle_dir, document_path)` already
/// exists in the loaded workspace (used to build accurate
/// `ProductDestinationExpectation` preconditions for `placement_impact`).
pub fn verify_and_overlay_form_suggestions(
  eligibility : ComputedFormEligibility,
  answer : @app.ProductFormCandidateAnswer,
  allowed_source_ids~ : ReadOnlyArray[String],
  writable_bundles~ : ReadOnlyArray[String],
  document_exists_at~ : (String, String) -> Bool = (_, _) => false,
) -> VerifiedCandidateOverlay raise FormSuggestionError {
  // 1. Validate every suggestion up front before overlaying anything.
  let seen_fields : Array[@app.ProductFormFieldId] = []
  let verified : Array[@app.ProductFormSuggestion] = []
  for item in answer.suggestions {
    if seen_fields.contains(item.field) {
      raise DuplicateSuggestedField(item.field)
    }
    seen_fields.push(item.field)
    if !eligibility.eligible_fields.contains(item.field) {
      raise IneligibleField(item.field)
    }
    if !item.field.accepts_value(item.value) {
      raise InvalidFieldValue(field=item.field, value=item.value)
    }
    let seen_srcs : Array[String] = []
    for sid in item.source_ids {
      if !allowed_source_ids.contains(sid) {
        raise FabricatedSourceId(field=item.field, source_id=sid)
      }
      if seen_srcs.contains(sid) {
        raise DuplicateSourceId(field=item.field, source_id=sid)
      }
      seen_srcs.push(sid)
    }
    verified.push({
      field: item.field,
      value: item.value,
      rationale: item.rationale,
      source_ids: item.source_ids,
      grounded: !item.source_ids.is_empty(),
    })
  }
  // 2. Apply verified suggestions onto the effective snapshot and save mode.
  let mut next_title = eligibility.effective.title
  let mut next_desc = eligibility.effective.description
  let mut next_owner = eligibility.effective.owner
  let mut next_version = eligibility.effective.version
  let mut next_vs = eligibility.effective.versioning_strategy
  let mut next_lc = eligibility.effective.lifecycle
  let mut next_ck = eligibility.effective.component_kind
  let mut next_tags = eligibility.effective.tags
  let mut next_repos = eligibility.effective.repositories
  let mut next_charter = eligibility.effective.charter
  let mut next_attrs = eligibility.effective.attributes
  let mut charter_touched = false
  for s in verified {
    match (s.field, s.value) {
      (Title, TextValue(v)) => next_title = v.trim().to_owned()
      (Description, TextValue(v)) => next_desc = Some(v.trim().to_owned())
      (Owner, TextValue(v)) => next_owner = Some(v.trim().to_owned())
      (Version, TextValue(v)) => next_version = Some(v.trim().to_owned())
      (VersioningStrategy, VersioningStrategyValue(v)) => next_vs = Some(v)
      (Lifecycle, LifecycleValue(v)) => next_lc = Some(v)
      (ComponentKind, TextValue(v)) => next_ck = Some(v.trim().to_owned())
      (Tags, StringListValue(xs)) =>
        next_tags = ReadOnlyArray::from_array(
          xs.iter().map(x => x.trim().to_owned()).collect(),
        )
      (Repositories, StringListValue(xs)) =>
        next_repos = ReadOnlyArray::from_array(
          xs.iter().map(x => x.trim().to_owned()).collect(),
        )
      (CharterPreamble, TextValue(v)) =>
        match next_charter {
          InlineCharter(
            why_it_exists~,
            who_it_serves~,
            what_it_does_not_do~,
            ..
          ) => {
            next_charter = InlineCharter(
              preamble=v.trim().to_owned(),
              why_it_exists~,
              who_it_serves~,
              what_it_does_not_do~,
            )
            charter_touched = true
          }
          _ => raise IneligibleField(s.field)
        }
      (CharterWhy, TextValue(v)) =>
        match next_charter {
          InlineCharter(preamble~, who_it_serves~, what_it_does_not_do~, ..) => {
            next_charter = InlineCharter(
              preamble~,
              why_it_exists=Some(v.trim().to_owned()),
              who_it_serves~,
              what_it_does_not_do~,
            )
            charter_touched = true
          }
          _ => raise IneligibleField(s.field)
        }
      (CharterWho, TextValue(v)) =>
        match next_charter {
          InlineCharter(preamble~, why_it_exists~, what_it_does_not_do~, ..) => {
            next_charter = InlineCharter(
              preamble~,
              why_it_exists~,
              who_it_serves=Some(v.trim().to_owned()),
              what_it_does_not_do~,
            )
            charter_touched = true
          }
          _ => raise IneligibleField(s.field)
        }
      (CharterNot, TextValue(v)) =>
        match next_charter {
          InlineCharter(preamble~, why_it_exists~, who_it_serves~, ..) => {
            next_charter = InlineCharter(
              preamble~,
              why_it_exists~,
              who_it_serves~,
              what_it_does_not_do=Some(v.trim().to_owned()),
            )
            charter_touched = true
          }
          _ => raise IneligibleField(s.field)
        }
      (CustomAttribute(key~), TextValue(v)) =>
        next_attrs = upsert_scalar_attr_in_list(
          next_attrs,
          key,
          v.trim().to_owned(),
        )
      _ => raise InvalidFieldValue(field=s.field, value=s.value)
    }
  }
  let candidate_effective : EffectiveProductFormValues = {
    kind: eligibility.effective.kind,
    title: next_title,
    description: next_desc,
    owner: next_owner,
    version: next_version,
    versioning_strategy: next_vs,
    lifecycle: next_lc,
    component_kind: next_ck,
    tags: next_tags,
    repositories: next_repos,
    charter: next_charter,
    attributes: next_attrs,
  }
  // Defense-in-depth: verify no locked field changed.
  for locked_field in eligibility.locked_fields {
    if !same_effective_field_value(
        eligibility.effective,
        candidate_effective,
        locked_field,
      ) {
      raise LockedFieldMutated(locked_field)
    }
  }
  // 3. Build the overlaid `ProductSaveMode` and optional `placement_impact`.
  let (candidate_save_mode, placement_impact) = match eligibility.target.mode {
    CreateForm(draft~, placement~) => {
      let mut bundle_dir = draft.bundle_dir
      let mut document_path = draft.document_path
      let mut bootstrap_bundle = draft.bootstrap_bundle
      let mut impact : @app.ProductFormPlacementImpact? = None
      let title_suggested = verified.iter().any(s => s.field == Title)
      if title_suggested {
        let orig = match eligibility.original_create_placement {
          Some(o) => o
          None =>
            match
              @app.resolve_product_create_placement(
                kind=draft.kind,
                title=draft.title,
                placement~,
                writable_bundles~,
              ) {
              Ok(o) => o
              Err(err) => raise InvalidDerivedPlacement(err)
            }
        }
        let prop = match
          @app.resolve_product_create_placement(
            kind=draft.kind,
            title=next_title,
            placement~,
            writable_bundles~,
          ) {
          Ok(p) => p
          Err(err) => raise InvalidDerivedPlacement(err)
        }
        bundle_dir = prop.bundle_dir
        document_path = prop.document_path
        bootstrap_bundle = prop.bootstrap_bundle
        let changes_destination = orig.bundle_dir != prop.bundle_dir ||
          orig.document_path != prop.document_path ||
          orig.bootstrap_bundle != prop.bootstrap_bundle
        let orig_pre : @app.ProductDestinationExpectation = CreateDestination(
          bundle_dir=orig.bundle_dir,
          document_path=orig.document_path,
          bootstrap_bundle=orig.bootstrap_bundle,
          bundle_exists=orig.bundle_exists,
          document_exists=document_exists_at(
            orig.bundle_dir,
            orig.document_path,
          ),
        )
        let prop_pre : @app.ProductDestinationExpectation = CreateDestination(
          bundle_dir=prop.bundle_dir,
          document_path=prop.document_path,
          bootstrap_bundle=prop.bootstrap_bundle,
          bundle_exists=prop.bundle_exists,
          document_exists=document_exists_at(
            prop.bundle_dir,
            prop.document_path,
          ),
        )
        impact = Some({
          original_bundle_dir: orig.bundle_dir,
          original_document_path: orig.document_path,
          original_bootstrap_bundle: orig.bootstrap_bundle,
          proposed_bundle_dir: prop.bundle_dir,
          proposed_document_path: prop.document_path,
          proposed_bootstrap_bundle: prop.bootstrap_bundle,
          changes_destination,
          original_precondition: orig_pre,
          proposed_precondition: prop_pre,
        })
      }
      let next_charter_draft : @app.CharterDraft? = if charter_touched {
        match next_charter {
          InlineCharter(
            preamble~,
            why_it_exists~,
            who_it_serves~,
            what_it_does_not_do~,
          ) =>
            Some(
              Inline(
                preamble~,
                why_it_exists~,
                who_it_serves~,
                what_it_does_not_do~,
              ),
            )
          _ => draft.charter
        }
      } else {
        draft.charter
      }
      let next_draft : @app.CreateProductDraft = {
        ..draft,
        bundle_dir,
        document_path,
        bootstrap_bundle,
        title: next_title,
        description: next_desc,
        component_kind: next_ck,
        version: next_version,
        versioning_strategy: next_vs,
        lifecycle: next_lc,
        owner: next_owner,
        repositories: next_repos,
        tags: next_tags,
        charter: next_charter_draft,
        attributes: next_attrs,
      }
      (@app.Create(next_draft), impact)
    }
    UpdateForm(patch~, ..) => {
      let mut p_title = patch.title
      let mut p_desc = patch.description
      let mut p_owner = patch.owner
      let mut p_version = patch.version
      let mut p_vs = patch.versioning_strategy
      let mut p_lc = patch.lifecycle
      let mut p_ck = patch.component_kind
      let mut p_tags = patch.tags
      let mut p_repos = patch.repositories
      let mut p_charter = patch.charter
      let mut p_upserts = patch.attributes_upsert
      let removes : Array[String] = patch.attributes_remove.iter().collect()
      for s in verified {
        match (s.field, s.value) {
          (Title, TextValue(v)) => p_title = Set(v.trim().to_owned())
          (Description, TextValue(v)) => p_desc = Set(v.trim().to_owned())
          (Owner, TextValue(v)) => p_owner = Set(v.trim().to_owned())
          (Version, TextValue(v)) => p_version = Set(v.trim().to_owned())
          (VersioningStrategy, VersioningStrategyValue(v)) => p_vs = Set(v)
          (Lifecycle, LifecycleValue(v)) => p_lc = Set(v)
          (ComponentKind, TextValue(v)) => p_ck = Set(v.trim().to_owned())
          (Tags, StringListValue(xs)) =>
            p_tags = Set(
              ReadOnlyArray::from_array(
                xs.iter().map(x => x.trim().to_owned()).collect(),
              ),
            )
          (Repositories, StringListValue(xs)) =>
            p_repos = Set(
              ReadOnlyArray::from_array(
                xs.iter().map(x => x.trim().to_owned()).collect(),
              ),
            )
          (CustomAttribute(key~), TextValue(v)) => {
            p_upserts = upsert_scalar_attr_in_list(
              p_upserts,
              key,
              v.trim().to_owned(),
            )
            let lower = key.trim().to_owned().to_lower()
            let kept_removes : Array[String] = []
            for r in removes {
              if r.trim().to_owned().to_lower() != lower {
                kept_removes.push(r)
              }
            }
            removes.clear()
            for r in kept_removes {
              removes.push(r)
            }
          }
          _ => ()
        }
      }
      if charter_touched {
        match next_charter {
          InlineCharter(
            preamble~,
            why_it_exists~,
            who_it_serves~,
            what_it_does_not_do~,
          ) =>
            p_charter = Set(
              Inline(
                preamble~,
                why_it_exists~,
                who_it_serves~,
                what_it_does_not_do~,
              ),
            )
          _ => ()
        }
      }
      let next_patch : @app.UpdateProductPatch = {
        ..patch,
        title: p_title,
        description: p_desc,
        component_kind: p_ck,
        version: p_version,
        versioning_strategy: p_vs,
        lifecycle: p_lc,
        owner: p_owner,
        repositories: p_repos,
        tags: p_tags,
        charter: p_charter,
        attributes_upsert: p_upserts,
        attributes_remove: ReadOnlyArray::from_array(removes),
      }
      (@app.Update(next_patch), None)
    }
  }
  {
    suggestions: ReadOnlyArray::from_array(verified),
    candidate_save_mode,
    candidate_effective,
    placement_impact,
  }
}
