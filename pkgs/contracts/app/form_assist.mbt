// Versioned wire DTOs, closed field/value unions, shared create placement
// rules, workspace binding stamps, destination preconditions, and verified
// outcomes for Products Studio Form Assist (`FORM-1`, `FORM-2`, `CHECK-1`).
//
// Every discriminated union uses constructor-wrapper JSON encoding across all
// four targets (`wasm`, `wasm-gc`, `js`, `native`).

///|
/// Supported schema version of `ProductFormTarget`.
pub let product_form_target_version : Int32 = 1

///|
/// Supported schema version of `ProductFormAssistOutcome`.
pub let product_form_outcome_version : Int32 = 1

///|
/// Maximum serialized UTF-8 bytes accepted for a model form-assist answer
/// (`32 KiB`, `TURN-1`).
pub let max_product_form_answer_bytes : Int32 = 32_768

///|
/// Reports whether `key` is a valid editable scalar custom attribute key for
/// form assistance (`x-<name>` with ASCII letters, digits, hyphens, or
/// underscores, and not reserved by OKF or `ProductProfile`).
pub fn is_valid_form_custom_attribute_key(key : String) -> Bool {
  let trimmed = key.trim().to_owned()
  if trimmed != key ||
    trimmed.length() <= 2 ||
    !trimmed.has_prefix("x-") ||
    is_reserved_product_attribute_key(trimmed) {
    return false
  }
  for i in 0..<trimmed.length() {
    let cu = trimmed.code_unit_at(i)
    let ok = (cu >= 'a' && cu <= 'z') ||
      (cu >= 'A' && cu <= 'Z') ||
      (cu >= '0' && cu <= '9') ||
      cu == '-' ||
      cu == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Closed union of product form fields that `AssistForm` may ever address.
/// Placement, paths, bootstrap, kind, fingerprint, linked charter,
/// relationships, requirements, connections, dependencies, complex attributes,
/// and hidden fields are intentionally excluded (`FORM-2`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum ProductFormFieldId {
  Title
  Description
  Owner
  Version
  VersioningStrategy
  Lifecycle
  ComponentKind
  Tags
  Repositories
  CharterPreamble
  CharterWhy
  CharterWho
  CharterNot
  CustomAttribute(key~ : String)
}

///|
pub extend ProductFormFieldId with Eq::{equal, not_equal}

///|
pub extend ProductFormFieldId with Compare::{compare}

///|
pub extend ProductFormFieldId with Hash::{hash_combine}

///|
pub extend ProductFormFieldId with @debug.Debug::{to_repr}

///|
/// Canonical wire identifier of a `ProductFormFieldId`.
pub fn ProductFormFieldId::wire_id(self : ProductFormFieldId) -> String {
  match self {
    Title => "Title"
    Description => "Description"
    Owner => "Owner"
    Version => "Version"
    VersioningStrategy => "VersioningStrategy"
    Lifecycle => "Lifecycle"
    ComponentKind => "ComponentKind"
    Tags => "Tags"
    Repositories => "Repositories"
    CharterPreamble => "CharterPreamble"
    CharterWhy => "CharterWhy"
    CharterWho => "CharterWho"
    CharterNot => "CharterNot"
    CustomAttribute(key~) => "CustomAttribute:\{key}"
  }
}

///|
/// Human-readable label for a `ProductFormFieldId`.
pub fn ProductFormFieldId::display_label(self : ProductFormFieldId) -> String {
  match self {
    Title => "Title"
    Description => "Description"
    Owner => "Owner"
    Version => "Version"
    VersioningStrategy => "Versioning strategy"
    Lifecycle => "Lifecycle"
    ComponentKind => "Component kind"
    Tags => "Tags"
    Repositories => "Repositories"
    CharterPreamble => "Charter overview"
    CharterWhy => "Why it exists"
    CharterWho => "Who it serves"
    CharterNot => "What it does not do"
    CustomAttribute(key~) => key
  }
}

///|
pub impl ToJson for ProductFormFieldId with fn to_json(self) {
  match self {
    Title => Json::string("Title")
    Description => Json::string("Description")
    Owner => Json::string("Owner")
    Version => Json::string("Version")
    VersioningStrategy => Json::string("VersioningStrategy")
    Lifecycle => Json::string("Lifecycle")
    ComponentKind => Json::string("ComponentKind")
    Tags => Json::string("Tags")
    Repositories => Json::string("Repositories")
    CharterPreamble => Json::string("CharterPreamble")
    CharterWhy => Json::string("CharterWhy")
    CharterWho => Json::string("CharterWho")
    CharterNot => Json::string("CharterNot")
    CustomAttribute(key~) =>
      Json::object({
        "CustomAttribute": Json::object({ "key": Json::string(key) }),
      })
  }
}

///|
pub impl @json.FromJson for ProductFormFieldId with fn from_json(json, path) {
  match json {
    String("Title") => Title
    String("Description") => Description
    String("Owner") => Owner
    String("Version") => Version
    String("VersioningStrategy") => VersioningStrategy
    String("Lifecycle") => Lifecycle
    String("ComponentKind") => ComponentKind
    String("Tags") => Tags
    String("Repositories") => Repositories
    String("CharterPreamble") => CharterPreamble
    String("CharterWhy") => CharterWhy
    String("CharterWho") => CharterWho
    String("CharterNot") => CharterNot
    String(other) =>
      raise path.error("unknown ProductFormFieldId variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "ProductFormFieldId")
      match name {
        "CustomAttribute" => {
          guard payload is Object(obj) else {
            raise at.error("expected object for CustomAttribute")
          }
          if obj.length() != 1 {
            raise at.error("CustomAttribute must contain only \"key\"")
          }
          let key : String = required_field(payload, at, "key")
          if !is_valid_form_custom_attribute_key(key) {
            raise at
              .add_key("key")
              .error(
                "invalid custom attribute key \"\{key}\" (must be a non-reserved x-* identifier)",
              )
          }
          CustomAttribute(key~)
        }
        _ => raise at.error("unknown ProductFormFieldId variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected string or single-key object for ProductFormFieldId",
      )
  }
}

///|
/// Closed typed value union carried by `ProductFormSuggestion` and model form
/// answers (`FORM-2`).
#derive(Eq, Debug)
pub(all) enum ProductFormFieldValue {
  TextValue(String)
  VersioningStrategyValue(VersioningStrategy)
  LifecycleValue(ProductLifecycle)
  StringListValue(ReadOnlyArray[String])
}

///|
pub extend ProductFormFieldValue with Eq::{equal, not_equal}

///|
pub extend ProductFormFieldValue with @debug.Debug::{to_repr}

///|
/// True when `value` matches the exact value type required by `self` and is
/// non-empty (no blank text replacements, no empty list replacements, and no
/// blank list items).
pub fn ProductFormFieldId::accepts_value(
  self : ProductFormFieldId,
  value : ProductFormFieldValue,
) -> Bool {
  match (self, value) {
    (
      Title
      | Description
      | Owner
      | Version
      | ComponentKind
      | CharterPreamble
      | CharterWhy
      | CharterWho
      | CharterNot
      | CustomAttribute(..),
      TextValue(text),
    ) => !text.trim().is_empty()
    (VersioningStrategy, VersioningStrategyValue(_)) => true
    (Lifecycle, LifecycleValue(_)) => true
    (Tags | Repositories, StringListValue(items)) =>
      // Studio trims every item and uses comma-separated tags and one
      // repository per line. Only accept lists that survive that conversion.
      !items.is_empty() &&
      items
      .iter()
      .all(item => {
        !item.is_empty() &&
        item.trim().to_owned() == item &&
        !item.contains("\n") &&
        !item.contains("\r") &&
        (!(self is Tags) || !item.contains(","))
      })
    _ => false
  }
}

///|
pub impl ToJson for ProductFormFieldValue with fn to_json(self) {
  match self {
    TextValue(v) => Json::object({ "TextValue": Json::string(v) })
    VersioningStrategyValue(v) =>
      Json::object({ "VersioningStrategyValue": v.to_json() })
    LifecycleValue(v) => Json::object({ "LifecycleValue": v.to_json() })
    StringListValue(items) =>
      Json::object({
        "StringListValue": Json::array(
          items.iter().map(s => Json::string(s)).collect(),
        ),
      })
  }
}

///|
pub impl @json.FromJson for ProductFormFieldValue with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected single-key object for ProductFormFieldValue")
  }
  let (name, payload, at) = single_case(cases, path, "ProductFormFieldValue")
  match name {
    "TextValue" => TextValue(@json.from_json(payload, path=at))
    "VersioningStrategyValue" =>
      VersioningStrategyValue(@json.from_json(payload, path=at))
    "LifecycleValue" => LifecycleValue(@json.from_json(payload, path=at))
    "StringListValue" => {
      let items : Array[String] = @json.from_json(payload, path=at)
      StringListValue(ReadOnlyArray::from_array(items))
    }
    _ => raise at.error("unknown ProductFormFieldValue variant \"\{name}\"")
  }
}

///|
/// Bundle preset selection shared between Products Studio and the server for
/// create-form placement (`FORM-1`, `FORM-2`).
#derive(Eq, Debug)
pub(all) enum ProductFormBundleChoice {
  Preset(CanonicalBundlePreset)
  ExistingBundle(String)
  CustomBundlePath
}

///|
pub extend ProductFormBundleChoice with Eq::{equal, not_equal}

///|
pub extend ProductFormBundleChoice with @debug.Debug::{to_repr}

///|
pub impl ToJson for CanonicalBundlePreset with fn to_json(self) {
  match self {
    WorkspaceKb => Json::string("WorkspaceKb")
    PerResourceKb => Json::string("PerResourceKb")
    DocsKb => Json::string("DocsKb")
  }
}

///|
pub impl @json.FromJson for CanonicalBundlePreset with fn from_json(json, path) {
  match json {
    String("WorkspaceKb") => WorkspaceKb
    String("PerResourceKb") => PerResourceKb
    String("DocsKb") => DocsKb
    _ => raise path.error("expected CanonicalBundlePreset")
  }
}

///|
pub impl ToJson for ProductFormBundleChoice with fn to_json(self) {
  match self {
    Preset(p) => Json::object({ "Preset": p.to_json() })
    ExistingBundle(label) =>
      Json::object({ "ExistingBundle": Json::string(label) })
    CustomBundlePath => Json::string("CustomBundlePath")
  }
}

///|
pub impl @json.FromJson for ProductFormBundleChoice with fn from_json(
  json,
  path,
) {
  match json {
    String("CustomBundlePath") => CustomBundlePath
    String(other) =>
      raise path.error("unknown ProductFormBundleChoice variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(
        cases, path, "ProductFormBundleChoice",
      )
      match name {
        "Preset" => Preset(@json.from_json(payload, path=at))
        "ExistingBundle" => ExistingBundle(@json.from_json(payload, path=at))
        _ =>
          raise at.error("unknown ProductFormBundleChoice variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected string or single-key object for ProductFormBundleChoice",
      )
  }
}

///|
/// Independent bundle preset and touch flags captured from a create form so
/// Studio and the server compute identical destination placement (`FORM-2`).
#derive(Eq, Debug)
pub(all) struct ProductFormPlacementState {
  bundle_preset : ProductFormBundleChoice
  bundle_dir : String
  document_path : String
  bootstrap_bundle : Bool
  bundle_dir_touched : Bool
  doc_path_touched : Bool
  bootstrap_bundle_touched : Bool
  parent_doc_path : String?
}

///|
pub extend ProductFormPlacementState with Eq::{equal, not_equal}

///|
pub extend ProductFormPlacementState with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormPlacementState with fn to_json(self) {
  let obj : Map[String, Json] = {
    "bundle_preset": self.bundle_preset.to_json(),
    "bundle_dir": Json::string(self.bundle_dir),
    "document_path": Json::string(self.document_path),
    "bootstrap_bundle": Json::boolean(self.bootstrap_bundle),
    "bundle_dir_touched": Json::boolean(self.bundle_dir_touched),
    "doc_path_touched": Json::boolean(self.doc_path_touched),
    "bootstrap_bundle_touched": Json::boolean(self.bootstrap_bundle_touched),
  }
  if self.parent_doc_path is Some(p) {
    obj["parent_doc_path"] = Json::string(p)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ProductFormPlacementState with fn from_json(
  json,
  path,
) {
  {
    bundle_preset: required_field(json, path, "bundle_preset"),
    bundle_dir: required_field(json, path, "bundle_dir"),
    document_path: required_field(json, path, "document_path"),
    bootstrap_bundle: required_field(json, path, "bootstrap_bundle"),
    bundle_dir_touched: required_field(json, path, "bundle_dir_touched"),
    doc_path_touched: required_field(json, path, "doc_path_touched"),
    bootstrap_bundle_touched: required_field(
      json, path, "bootstrap_bundle_touched",
    ),
    parent_doc_path: optional_field(json, path, "parent_doc_path"),
  }
}

///|
/// Typed error returned when resolving a create form's placement with a given
/// title produces an invalid destination (`FORM-2`).
#derive(Eq, Debug)
pub(all) enum CreatePlacementError {
  BlankBundleDir
  BlankOrInvalidDocumentPath(String)
  BootstrapRequiredForMissingBundle(bundle_dir~ : String)
}

///|
pub extend CreatePlacementError with Eq::{equal, not_equal}

///|
pub extend CreatePlacementError with @debug.Debug::{to_repr}

///|
/// Resolved create-form destination shared between Products Studio and the
/// server (`FORM-2`, task 1.3).
#derive(Eq, Debug)
pub(all) struct ResolvedCreatePlacement {
  bundle_dir : String
  document_path : String
  bootstrap_bundle : Bool
  bundle_exists : Bool
  derived_bundle : Bool
  derived_bootstrap : Bool
  derived_path : Bool
}

///|
pub extend ResolvedCreatePlacement with Eq::{equal, not_equal}

///|
pub extend ResolvedCreatePlacement with @debug.Debug::{to_repr}

///|
/// Pure shared create-form placement rule (`FORM-2`).
///
/// Preserves explicit user choices independently (`bundle_dir_touched`,
/// `bootstrap_bundle_touched`, `doc_path_touched`). With `Preset(PerResourceKb)`
/// and automatic bundle placement (`!bundle_dir_touched`), derives `kb/<slug>`
/// from `title`, derives `bootstrap_bundle` from `writable_bundles` membership
/// (unless `bootstrap_bundle_touched`), and derives `document_path` from the
/// effective bundle and title (unless `doc_path_touched`). Rejects candidates
/// whose retained explicit choices make placement invalid (for example,
/// `bootstrap_bundle = false` for a bundle absent from `writable_bundles`).
pub fn resolve_product_create_placement(
  kind~ : ProductResourceKind,
  title~ : String,
  placement~ : ProductFormPlacementState,
  writable_bundles~ : ReadOnlyArray[String],
) -> Result[ResolvedCreatePlacement, CreatePlacementError] {
  let slug = slugify_product_title(title, fallback=fallback_slug_for_kind(kind))
  let derived_bundle = placement.bundle_preset is Preset(PerResourceKb) &&
    !placement.bundle_dir_touched
  let bundle_dir = if derived_bundle {
    "kb/\{slug}"
  } else {
    placement.bundle_dir.trim().to_owned()
  }
  if bundle_dir.is_empty() {
    return Err(BlankBundleDir)
  }
  let bundle_exists = writable_bundles.iter().any(b => b == bundle_dir)
  let (bootstrap_bundle, derived_bootstrap) = if placement.bootstrap_bundle_touched {
    (placement.bootstrap_bundle, false)
  } else if derived_bundle {
    (!bundle_exists, true)
  } else {
    (placement.bootstrap_bundle, false)
  }
  if !bundle_exists && !bootstrap_bundle {
    return Err(BootstrapRequiredForMissingBundle(bundle_dir~))
  }
  let (document_path, derived_path) = if placement.doc_path_touched {
    let trimmed = placement.document_path.trim().to_owned()
    if trimmed.is_empty() ||
      !trimmed.has_prefix("/") ||
      !trimmed.has_suffix(".md") {
      return Err(BlankOrInvalidDocumentPath(trimmed))
    }
    (trimmed, false)
  } else {
    let dedicated_bundle = bootstrap_bundle &&
      !is_canonical_workspace_bundle(bundle_dir)
    (
      default_product_document_path(
        kind~,
        title~,
        dedicated_bundle~,
        parent_doc_path=placement.parent_doc_path,
      ),
      true,
    )
  }
  Ok({
    bundle_dir,
    document_path,
    bootstrap_bundle,
    bundle_exists,
    derived_bundle,
    derived_bootstrap,
    derived_path,
  })
}

///|
/// Active charter editor state captured from an open Products Studio form.
#derive(Eq, Debug)
pub(all) enum ProductFormCharterState {
  NoCharter
  InlineCharter(
    preamble~ : String,
    why_it_exists~ : String?,
    who_it_serves~ : String?,
    what_it_does_not_do~ : String?,
  )
  LinkedCharter(path~ : String, create_if_missing~ : Bool)
}

///|
pub extend ProductFormCharterState with Eq::{equal, not_equal}

///|
pub extend ProductFormCharterState with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormCharterState with fn to_json(self) {
  match self {
    NoCharter => Json::string("NoCharter")
    InlineCharter(
      preamble~,
      why_it_exists~,
      who_it_serves~,
      what_it_does_not_do~,
    ) => {
      let obj : Map[String, Json] = { "preamble": Json::string(preamble) }
      if why_it_exists is Some(v) {
        obj["why_it_exists"] = Json::string(v)
      }
      if who_it_serves is Some(v) {
        obj["who_it_serves"] = Json::string(v)
      }
      if what_it_does_not_do is Some(v) {
        obj["what_it_does_not_do"] = Json::string(v)
      }
      Json::object({ "InlineCharter": Json::object(obj) })
    }
    LinkedCharter(path~, create_if_missing~) =>
      Json::object({
        "LinkedCharter": Json::object({
          "path": Json::string(path),
          "create_if_missing": Json::boolean(create_if_missing),
        }),
      })
  }
}

///|
pub impl @json.FromJson for ProductFormCharterState with fn from_json(
  json,
  path,
) {
  match json {
    String("NoCharter") => NoCharter
    String(other) =>
      raise path.error("unknown ProductFormCharterState variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(
        cases, path, "ProductFormCharterState",
      )
      match name {
        "InlineCharter" =>
          InlineCharter(
            preamble=required_field(payload, at, "preamble"),
            why_it_exists=optional_field(payload, at, "why_it_exists"),
            who_it_serves=optional_field(payload, at, "who_it_serves"),
            what_it_does_not_do=optional_field(
              payload, at, "what_it_does_not_do",
            ),
          )
        "LinkedCharter" =>
          LinkedCharter(
            path=required_field(payload, at, "path"),
            create_if_missing=optional_field(payload, at, "create_if_missing").unwrap_or(
              false,
            ),
          )
        _ =>
          raise at.error("unknown ProductFormCharterState variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected string or single-key object for ProductFormCharterState",
      )
  }
}

///|
/// One custom attribute row visible in an open Studio form (including complex
/// non-scalar rows so the server preserves them and detects duplicate keys).
#derive(Eq, Debug)
pub(all) struct ProductFormCustomAttributeRow {
  key : String
  value : String
  is_scalar : Bool
}

///|
pub extend ProductFormCustomAttributeRow with Eq::{equal, not_equal}

///|
pub extend ProductFormCustomAttributeRow with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormCustomAttributeRow with fn to_json(self) {
  Json::object({
    "key": Json::string(self.key),
    "value": Json::string(self.value),
    "is_scalar": Json::boolean(self.is_scalar),
  })
}

///|
pub impl @json.FromJson for ProductFormCustomAttributeRow with fn from_json(
  json,
  path,
) {
  {
    key: required_field(json, path, "key"),
    value: required_field(json, path, "value"),
    is_scalar: required_field(json, path, "is_scalar"),
  }
}

///|
/// Visible field values and explicit clears captured from the open form.
#derive(Eq, Debug)
pub(all) struct ProductFormVisibleValues {
  title : String
  description : String?
  owner : String?
  version : String?
  versioning_strategy : VersioningStrategy?
  lifecycle : ProductLifecycle?
  component_kind : String?
  tags : ReadOnlyArray[String]
  repositories : ReadOnlyArray[String]
  charter : ProductFormCharterState
  attributes : ReadOnlyArray[ProductFormCustomAttributeRow]
  cleared_fields : ReadOnlyArray[ProductFormFieldId]
}

///|
pub extend ProductFormVisibleValues with Eq::{equal, not_equal}

///|
pub extend ProductFormVisibleValues with @debug.Debug::{to_repr}

///|
fn has_duplicate_field_ids(ids : Array[ProductFormFieldId]) -> Bool {
  for i in 0..<ids.length() {
    for j in (i + 1)..<ids.length() {
      if ids[i] == ids[j] {
        return true
      }
    }
  }
  false
}

///|
pub impl ToJson for ProductFormVisibleValues with fn to_json(self) {
  let obj : Map[String, Json] = {
    "title": Json::string(self.title),
    "tags": Json::array(self.tags.iter().map(s => Json::string(s)).collect()),
    "repositories": Json::array(
      self.repositories.iter().map(s => Json::string(s)).collect(),
    ),
    "charter": self.charter.to_json(),
    "attributes": Json::array(
      self.attributes.iter().map(a => a.to_json()).collect(),
    ),
    "cleared_fields": Json::array(
      self.cleared_fields.iter().map(f => f.to_json()).collect(),
    ),
  }
  if self.description is Some(v) {
    obj["description"] = Json::string(v)
  }
  if self.owner is Some(v) {
    obj["owner"] = Json::string(v)
  }
  if self.version is Some(v) {
    obj["version"] = Json::string(v)
  }
  if self.versioning_strategy is Some(v) {
    obj["versioning_strategy"] = v.to_json()
  }
  if self.lifecycle is Some(v) {
    obj["lifecycle"] = v.to_json()
  }
  if self.component_kind is Some(v) {
    obj["component_kind"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ProductFormVisibleValues with fn from_json(
  json,
  path,
) {
  let tags : Array[String] = optional_field(json, path, "tags").unwrap_or([])
  let repositories : Array[String] = optional_field(json, path, "repositories").unwrap_or([],
  )
  let attributes : Array[ProductFormCustomAttributeRow] = optional_field(
    json, path, "attributes",
  ).unwrap_or([])
  let cleared_fields : Array[ProductFormFieldId] = optional_field(
    json, path, "cleared_fields",
  ).unwrap_or([])
  if has_duplicate_field_ids(cleared_fields) {
    raise path
      .add_key("cleared_fields")
      .error("cleared_fields must not contain duplicate field IDs")
  }
  {
    title: required_field(json, path, "title"),
    description: optional_field(json, path, "description"),
    owner: optional_field(json, path, "owner"),
    version: optional_field(json, path, "version"),
    versioning_strategy: optional_field(json, path, "versioning_strategy"),
    lifecycle: optional_field(json, path, "lifecycle"),
    component_kind: optional_field(json, path, "component_kind"),
    tags: ReadOnlyArray::from_array(tags),
    repositories: ReadOnlyArray::from_array(repositories),
    charter: optional_field(json, path, "charter").unwrap_or(NoCharter),
    attributes: ReadOnlyArray::from_array(attributes),
    cleared_fields: ReadOnlyArray::from_array(cleared_fields),
  }
}

///|
/// Whether the captured form is creating a new resource or updating an
/// existing one.
#derive(Eq, Debug)
pub(all) enum ProductFormMode {
  CreateForm(
    draft~ : CreateProductDraft,
    placement~ : ProductFormPlacementState,
  )
  UpdateForm(kind~ : ProductResourceKind, patch~ : UpdateProductPatch)
}

///|
pub extend ProductFormMode with Eq::{equal, not_equal}

///|
pub extend ProductFormMode with @debug.Debug::{to_repr}

///|
/// Returns the resource kind of this form mode.
pub fn ProductFormMode::resource_kind(
  self : ProductFormMode,
) -> ProductResourceKind {
  match self {
    CreateForm(draft~, ..) => draft.kind
    UpdateForm(kind~, ..) => kind
  }
}

///|
pub impl ToJson for ProductFormMode with fn to_json(self) {
  match self {
    CreateForm(draft~, placement~) =>
      Json::object({
        "CreateForm": Json::object({
          "draft": draft.to_json(),
          "placement": placement.to_json(),
        }),
      })
    UpdateForm(kind~, patch~) =>
      Json::object({
        "UpdateForm": Json::object({
          "kind": kind.to_json(),
          "patch": patch.to_json(),
        }),
      })
  }
}

///|
pub impl @json.FromJson for ProductFormMode with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected single-key object for ProductFormMode")
  }
  let (name, payload, at) = single_case(cases, path, "ProductFormMode")
  match name {
    "CreateForm" =>
      CreateForm(
        draft=required_field(payload, at, "draft"),
        placement=required_field(payload, at, "placement"),
      )
    "UpdateForm" => {
      let kind : ProductResourceKind = required_field(payload, at, "kind")
      let patch : UpdateProductPatch = required_field(payload, at, "patch")
      if patch.expected_fingerprint.trim().is_empty() {
        raise at
          .add_key("patch")
          .add_key("expected_fingerprint")
          .error("UpdateForm patch expected_fingerprint must not be blank")
      }
      UpdateForm(kind~, patch~)
    }
    _ => raise at.error("unknown ProductFormMode variant \"\{name}\"")
  }
}

///|
/// Versioned product form target passed inside `AgentActionTargetDto::ProductForm`
/// on `start_agent_session` (`FORM-1`).
#derive(Eq, Debug)
pub(all) struct ProductFormTarget {
  version : Int32
  workspace : WorkspaceRef
  form_id : String
  revision : Int64
  mode : ProductFormMode
  visible : ProductFormVisibleValues
  requested_fields : ReadOnlyArray[ProductFormFieldId]
}

///|
pub extend ProductFormTarget with Eq::{equal, not_equal}

///|
pub extend ProductFormTarget with @debug.Debug::{to_repr}

///|
fn validate_product_form_consistency(
  mode : ProductFormMode,
  visible : ProductFormVisibleValues,
  path : @json.JsonPath,
) -> Unit raise @json.JsonDecodeError {
  match mode {
    CreateForm(draft~, placement~) => {
      if draft.bundle_dir.trim().to_owned() !=
        placement.bundle_dir.trim().to_owned() {
        raise path.error(
          "inconsistent CreateForm bundle_dir between draft and placement",
        )
      }
      if draft.document_path.trim().to_owned() !=
        placement.document_path.trim().to_owned() {
        raise path.error(
          "inconsistent CreateForm document_path between draft and placement",
        )
      }
      if draft.bootstrap_bundle != placement.bootstrap_bundle {
        raise path.error(
          "inconsistent CreateForm bootstrap_bundle between draft and placement",
        )
      }
      if draft.title.trim().to_owned() != visible.title.trim().to_owned() {
        raise path.error(
          "inconsistent CreateForm title between draft and visible values",
        )
      }
      if draft.description != visible.description {
        raise path.error(
          "inconsistent CreateForm description between draft and visible values",
        )
      }
      if draft.owner != visible.owner {
        raise path.error(
          "inconsistent CreateForm owner between draft and visible values",
        )
      }
      if draft.version != visible.version {
        raise path.error(
          "inconsistent CreateForm version between draft and visible values",
        )
      }
      if draft.versioning_strategy != visible.versioning_strategy {
        raise path.error(
          "inconsistent CreateForm versioning_strategy between draft and visible values",
        )
      }
      if draft.lifecycle != visible.lifecycle {
        raise path.error(
          "inconsistent CreateForm lifecycle between draft and visible values",
        )
      }
      if draft.component_kind != visible.component_kind {
        raise path.error(
          "inconsistent CreateForm component_kind between draft and visible values",
        )
      }
      if draft.tags != visible.tags {
        raise path.error(
          "inconsistent CreateForm tags between draft and visible values",
        )
      }
      if draft.repositories != visible.repositories {
        raise path.error(
          "inconsistent CreateForm repositories between draft and visible values",
        )
      }
    }
    UpdateForm(patch~, ..) => {
      match patch.title {
        Set(v) if v.trim().to_owned() != visible.title.trim().to_owned() =>
          raise path.error(
            "inconsistent UpdateForm title between patch and visible values",
          )
        _ => ()
      }
      match patch.description {
        Set(v) if visible.description != Some(v) =>
          raise path.error(
            "inconsistent UpdateForm description between patch and visible values",
          )
        Clear if visible.description is Some(_) =>
          raise path.error(
            "inconsistent UpdateForm description: Clear patch has visible value",
          )
        _ => ()
      }
      match patch.owner {
        Set(v) if visible.owner != Some(v) =>
          raise path.error(
            "inconsistent UpdateForm owner between patch and visible values",
          )
        Clear if visible.owner is Some(_) =>
          raise path.error(
            "inconsistent UpdateForm owner: Clear patch has visible value",
          )
        _ => ()
      }
      match patch.version {
        Set(v) if visible.version != Some(v) =>
          raise path.error(
            "inconsistent UpdateForm version between patch and visible values",
          )
        Clear if visible.version is Some(_) =>
          raise path.error(
            "inconsistent UpdateForm version: Clear patch has visible value",
          )
        _ => ()
      }
      match patch.versioning_strategy {
        Set(v) if visible.versioning_strategy != Some(v) =>
          raise path.error(
            "inconsistent UpdateForm versioning_strategy between patch and visible values",
          )
        Clear if visible.versioning_strategy is Some(_) =>
          raise path.error(
            "inconsistent UpdateForm versioning_strategy: Clear patch has visible value",
          )
        _ => ()
      }
      match patch.lifecycle {
        Set(v) if visible.lifecycle != Some(v) =>
          raise path.error(
            "inconsistent UpdateForm lifecycle between patch and visible values",
          )
        Clear if visible.lifecycle is Some(_) =>
          raise path.error(
            "inconsistent UpdateForm lifecycle: Clear patch has visible value",
          )
        _ => ()
      }
      match patch.component_kind {
        Set(v) if visible.component_kind != Some(v) =>
          raise path.error(
            "inconsistent UpdateForm component_kind between patch and visible values",
          )
        Clear if visible.component_kind is Some(_) =>
          raise path.error(
            "inconsistent UpdateForm component_kind: Clear patch has visible value",
          )
        _ => ()
      }
      match patch.tags {
        Set(v) if visible.tags != v =>
          raise path.error(
            "inconsistent UpdateForm tags between patch and visible values",
          )
        Clear if !visible.tags.is_empty() =>
          raise path.error(
            "inconsistent UpdateForm tags: Clear patch has visible values",
          )
        _ => ()
      }
      match patch.repositories {
        Set(v) if visible.repositories != v =>
          raise path.error(
            "inconsistent UpdateForm repositories between patch and visible values",
          )
        Clear if !visible.repositories.is_empty() =>
          raise path.error(
            "inconsistent UpdateForm repositories: Clear patch has visible values",
          )
        _ => ()
      }
    }
  }
}

///|
pub impl ToJson for ProductFormTarget with fn to_json(self) {
  Json::object({
    "version": Json::number(self.version.to_double()),
    "workspace": self.workspace.to_json(),
    "form_id": Json::string(self.form_id),
    "revision": Json::string(self.revision.to_string()),
    "mode": self.mode.to_json(),
    "visible": self.visible.to_json(),
    "requested_fields": Json::array(
      self.requested_fields.iter().map(f => f.to_json()).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for ProductFormTarget with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected ProductFormTarget object")
  }
  let version = agent_req_int32(obj, path, "version")
  if version != product_form_target_version {
    raise path
      .add_key("version")
      .error("unsupported ProductFormTarget version \{version}")
  }
  let workspace : WorkspaceRef = required_field(json, path, "workspace")
  let form_id = agent_req_str(obj, path, "form_id")
  if !is_valid_policy_key_text(form_id) {
    raise path
      .add_key("form_id")
      .error("form_id must be a trimmed non-empty single-line string")
  }
  let revision = agent_req_int64(obj, path, "revision")
  if revision < 0L {
    raise path.add_key("revision").error("revision must be non-negative")
  }
  let mode : ProductFormMode = required_field(json, path, "mode")
  let visible : ProductFormVisibleValues = required_field(json, path, "visible")
  let requested_fields : Array[ProductFormFieldId] = optional_field(
    json, path, "requested_fields",
  ).unwrap_or([])
  if has_duplicate_field_ids(requested_fields) {
    raise path
      .add_key("requested_fields")
      .error("requested_fields must not contain duplicate field IDs")
  }
  validate_product_form_consistency(mode, visible, path)
  {
    version,
    workspace,
    form_id,
    revision,
    mode,
    visible,
    requested_fields: ReadOnlyArray::from_array(requested_fields),
  }
}

///|
/// Server-captured workspace binding stamp proving the project, registered
/// checkout, physical root, repository identity, branch/tip, and server
/// workspace generation have not changed (`FORM-2`, `CHECK-1`).
#derive(Eq, Debug)
pub(all) struct WorkspaceBindingStamp {
  project : ProjectId
  workspace : WorkspaceId
  registered_root : String
  physical_root : String
  repo_identity : String
  branch : String?
  head_tip : String?
  workspace_generation : Int64
}

///|
pub extend WorkspaceBindingStamp with Eq::{equal, not_equal}

///|
pub extend WorkspaceBindingStamp with @debug.Debug::{to_repr}

///|
pub impl ToJson for WorkspaceBindingStamp with fn to_json(self) {
  let obj : Map[String, Json] = {
    "project": self.project.to_json(),
    "workspace": self.workspace.to_json(),
    "registered_root": Json::string(self.registered_root),
    "physical_root": Json::string(self.physical_root),
    "repo_identity": Json::string(self.repo_identity),
    "workspace_generation": Json::string(self.workspace_generation.to_string()),
  }
  if self.branch is Some(b) {
    obj["branch"] = Json::string(b)
  }
  if self.head_tip is Some(t) {
    obj["head_tip"] = Json::string(t)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WorkspaceBindingStamp with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected WorkspaceBindingStamp object")
  }
  let registered_root = agent_req_str(obj, path, "registered_root")
  let physical_root = agent_req_str(obj, path, "physical_root")
  let repo_identity = agent_req_str(obj, path, "repo_identity")
  if registered_root.trim().is_empty() ||
    physical_root.trim().is_empty() ||
    repo_identity.trim().is_empty() {
    raise path.error(
      "WorkspaceBindingStamp roots and repo_identity must not be blank",
    )
  }
  let workspace_generation = agent_req_int64(obj, path, "workspace_generation")
  if workspace_generation < 0L {
    raise path
      .add_key("workspace_generation")
      .error("workspace_generation must be non-negative")
  }
  {
    project: required_field(json, path, "project"),
    workspace: required_field(json, path, "workspace"),
    registered_root,
    physical_root,
    repo_identity,
    branch: agent_opt_str(obj, path, "branch"),
    head_tip: agent_opt_str(obj, path, "head_tip"),
    workspace_generation,
  }
}

///|
/// Expected destination state captured at first preview and enforced on
/// conditional subset previews (`FORM-2`, `CHECK-1`).
#derive(Eq, Debug)
pub(all) enum ProductDestinationExpectation {
  CreateDestination(
    bundle_dir~ : String,
    document_path~ : String,
    bootstrap_bundle~ : Bool,
    bundle_exists~ : Bool,
    document_exists~ : Bool,
  )
  UpdateDestination(
    bundle_label~ : String,
    document_path~ : String,
    expected_fingerprint~ : String,
  )
}

///|
pub extend ProductDestinationExpectation with Eq::{equal, not_equal}

///|
pub extend ProductDestinationExpectation with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductDestinationExpectation with fn to_json(self) {
  match self {
    CreateDestination(
      bundle_dir~,
      document_path~,
      bootstrap_bundle~,
      bundle_exists~,
      document_exists~,
    ) =>
      Json::object({
        "CreateDestination": Json::object({
          "bundle_dir": Json::string(bundle_dir),
          "document_path": Json::string(document_path),
          "bootstrap_bundle": Json::boolean(bootstrap_bundle),
          "bundle_exists": Json::boolean(bundle_exists),
          "document_exists": Json::boolean(document_exists),
        }),
      })
    UpdateDestination(bundle_label~, document_path~, expected_fingerprint~) =>
      Json::object({
        "UpdateDestination": Json::object({
          "bundle_label": Json::string(bundle_label),
          "document_path": Json::string(document_path),
          "expected_fingerprint": Json::string(expected_fingerprint),
        }),
      })
  }
}

///|
pub impl @json.FromJson for ProductDestinationExpectation with fn from_json(
  json,
  path,
) {
  guard json is Object(cases) else {
    raise path.error(
      "expected single-key object for ProductDestinationExpectation",
    )
  }
  let (name, payload, at) = single_case(
    cases, path, "ProductDestinationExpectation",
  )
  match name {
    "CreateDestination" =>
      CreateDestination(
        bundle_dir=required_field(payload, at, "bundle_dir"),
        document_path=required_field(payload, at, "document_path"),
        bootstrap_bundle=required_field(payload, at, "bootstrap_bundle"),
        bundle_exists=required_field(payload, at, "bundle_exists"),
        document_exists=required_field(payload, at, "document_exists"),
      )
    "UpdateDestination" => {
      let fp : String = required_field(payload, at, "expected_fingerprint")
      if fp.trim().is_empty() {
        raise at
          .add_key("expected_fingerprint")
          .error("expected_fingerprint must not be blank")
      }
      UpdateDestination(
        bundle_label=required_field(payload, at, "bundle_label"),
        document_path=required_field(payload, at, "document_path"),
        expected_fingerprint=fp,
      )
    }
    _ =>
      raise at.error(
        "unknown ProductDestinationExpectation variant \"\{name}\"",
      )
  }
}

///|
/// Optional assist precondition sent on `preview_product_draft` to verify the
/// workspace binding and selected destination before accepting a subset
/// (`CHECK-1`).
#derive(Eq, Debug)
pub(all) struct ProductPreviewPrecondition {
  binding : WorkspaceBindingStamp
  destination : ProductDestinationExpectation
}

///|
pub extend ProductPreviewPrecondition with Eq::{equal, not_equal}

///|
pub extend ProductPreviewPrecondition with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductPreviewPrecondition with fn to_json(self) {
  Json::object({
    "binding": self.binding.to_json(),
    "destination": self.destination.to_json(),
  })
}

///|
pub impl @json.FromJson for ProductPreviewPrecondition with fn from_json(
  json,
  path,
) {
  {
    binding: required_field(json, path, "binding"),
    destination: required_field(json, path, "destination"),
  }
}

///|
/// Attributed evidence source included in the frozen assist context packet.
#derive(Eq, Debug)
pub(all) struct ProductFormEvidenceSource {
  id : String
  label : String
  category : String
  excerpt_truncated : Bool
}

///|
pub extend ProductFormEvidenceSource with Eq::{equal, not_equal}

///|
pub extend ProductFormEvidenceSource with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormEvidenceSource with fn to_json(self) {
  Json::object({
    "id": Json::string(self.id),
    "label": Json::string(self.label),
    "category": Json::string(self.category),
    "excerpt_truncated": Json::boolean(self.excerpt_truncated),
  })
}

///|
pub impl @json.FromJson for ProductFormEvidenceSource with fn from_json(
  json,
  path,
) {
  let id : String = required_field(json, path, "id")
  let label : String = required_field(json, path, "label")
  let category : String = required_field(json, path, "category")
  if id.trim().is_empty() ||
    label.trim().is_empty() ||
    category.trim().is_empty() {
    raise path.error(
      "ProductFormEvidenceSource id, label, and category must not be blank",
    )
  }
  {
    id,
    label,
    category,
    excerpt_truncated: optional_field(json, path, "excerpt_truncated").unwrap_or(
      false,
    ),
  }
}

///|
/// Summary of evidence skipped, unreadable, or truncated during `CTX-1`
/// collection without exposing forbidden paths.
#derive(Eq, Debug)
pub(all) struct ProductFormOmission {
  category : String
  omitted_count : Int32
  reason : String
}

///|
pub extend ProductFormOmission with Eq::{equal, not_equal}

///|
pub extend ProductFormOmission with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormOmission with fn to_json(self) {
  Json::object({
    "category": Json::string(self.category),
    "omitted_count": Json::number(self.omitted_count.to_double()),
    "reason": Json::string(self.reason),
  })
}

///|
pub impl @json.FromJson for ProductFormOmission with fn from_json(json, path) {
  guard json is Object(obj) else {
    raise path.error("expected ProductFormOmission object")
  }
  let category = agent_req_str(obj, path, "category")
  let reason = agent_req_str(obj, path, "reason")
  let omitted_count = agent_req_int32(obj, path, "omitted_count")
  if category.trim().is_empty() || reason.trim().is_empty() {
    raise path.error(
      "ProductFormOmission category and reason must not be blank",
    )
  }
  if omitted_count < 0 {
    raise path
      .add_key("omitted_count")
      .error("omitted_count must be non-negative")
  }
  { category, omitted_count, reason, }
}

///|
/// One server-verified field suggestion returned inside a `SuggestionsReady`
/// outcome.
#derive(Eq, Debug)
pub(all) struct ProductFormSuggestion {
  field : ProductFormFieldId
  value : ProductFormFieldValue
  rationale : String
  source_ids : ReadOnlyArray[String]
  grounded : Bool
}

///|
pub extend ProductFormSuggestion with Eq::{equal, not_equal}

///|
pub extend ProductFormSuggestion with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormSuggestion with fn to_json(self) {
  Json::object({
    "field": self.field.to_json(),
    "value": self.value.to_json(),
    "rationale": Json::string(self.rationale),
    "source_ids": Json::array(
      self.source_ids.iter().map(s => Json::string(s)).collect(),
    ),
    "grounded": Json::boolean(self.grounded),
  })
}

///|
pub impl @json.FromJson for ProductFormSuggestion with fn from_json(json, path) {
  let field : ProductFormFieldId = required_field(json, path, "field")
  let value : ProductFormFieldValue = required_field(json, path, "value")
  if !field.accepts_value(value) {
    raise path
      .add_key("value")
      .error("suggestion value does not match field type or is empty")
  }
  let rationale : String = required_field(json, path, "rationale")
  let source_ids : Array[String] = optional_field(json, path, "source_ids").unwrap_or([],
  )
  let grounded : Bool = required_field(json, path, "grounded")
  if grounded && source_ids.is_empty() {
    raise path
      .add_key("grounded")
      .error("grounded suggestion must cite at least one source_id")
  }
  {
    field,
    value,
    rationale,
    source_ids: ReadOnlyArray::from_array(source_ids),
    grounded,
  }
}

///|
/// Derived destination impact when a create-form `Title` suggestion changes
/// automatic bundle, bootstrap, or document path placement (`FORM-2`).
#derive(Eq, Debug)
pub(all) struct ProductFormPlacementImpact {
  original_bundle_dir : String
  original_document_path : String
  original_bootstrap_bundle : Bool
  proposed_bundle_dir : String
  proposed_document_path : String
  proposed_bootstrap_bundle : Bool
  changes_destination : Bool
  original_precondition : ProductDestinationExpectation
  proposed_precondition : ProductDestinationExpectation
}

///|
pub extend ProductFormPlacementImpact with Eq::{equal, not_equal}

///|
pub extend ProductFormPlacementImpact with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormPlacementImpact with fn to_json(self) {
  Json::object({
    "original_bundle_dir": Json::string(self.original_bundle_dir),
    "original_document_path": Json::string(self.original_document_path),
    "original_bootstrap_bundle": Json::boolean(self.original_bootstrap_bundle),
    "proposed_bundle_dir": Json::string(self.proposed_bundle_dir),
    "proposed_document_path": Json::string(self.proposed_document_path),
    "proposed_bootstrap_bundle": Json::boolean(self.proposed_bootstrap_bundle),
    "changes_destination": Json::boolean(self.changes_destination),
    "original_precondition": self.original_precondition.to_json(),
    "proposed_precondition": self.proposed_precondition.to_json(),
  })
}

///|
pub impl @json.FromJson for ProductFormPlacementImpact with fn from_json(
  json,
  path,
) {
  {
    original_bundle_dir: required_field(json, path, "original_bundle_dir"),
    original_document_path: required_field(json, path, "original_document_path"),
    original_bootstrap_bundle: required_field(
      json, path, "original_bootstrap_bundle",
    ),
    proposed_bundle_dir: required_field(json, path, "proposed_bundle_dir"),
    proposed_document_path: required_field(json, path, "proposed_document_path"),
    proposed_bootstrap_bundle: required_field(
      json, path, "proposed_bootstrap_bundle",
    ),
    changes_destination: required_field(json, path, "changes_destination"),
    original_precondition: required_field(json, path, "original_precondition"),
    proposed_precondition: required_field(json, path, "proposed_precondition"),
  }
}

///|
/// Discriminated outcome status of a completed `AssistForm` turn (`CHECK-1`).
#derive(Eq, Debug)
pub(all) enum ProductFormOutcomeStatus {
  SuggestionsReady(
    suggestions~ : ReadOnlyArray[ProductFormSuggestion],
    findings~ : ReadOnlyArray[ProductFinding],
    placement_impact~ : ProductFormPlacementImpact?,
  )
  NoSuggestions(message~ : String)
  MissingInput(
    missing_fields~ : ReadOnlyArray[ProductFormFieldId],
    findings~ : ReadOnlyArray[ProductFinding],
    message~ : String,
  )
  Refused(
    code~ : String,
    message~ : String,
    findings~ : ReadOnlyArray[ProductFinding],
  )
}

///|
pub extend ProductFormOutcomeStatus with Eq::{equal, not_equal}

///|
pub extend ProductFormOutcomeStatus with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormOutcomeStatus with fn to_json(self) {
  match self {
    SuggestionsReady(suggestions~, findings~, placement_impact~) => {
      let obj : Map[String, Json] = {
        "suggestions": Json::array(
          suggestions.iter().map(s => s.to_json()).collect(),
        ),
        "findings": Json::array(findings.iter().map(f => f.to_json()).collect()),
      }
      if placement_impact is Some(pi) {
        obj["placement_impact"] = pi.to_json()
      }
      Json::object({ "SuggestionsReady": Json::object(obj) })
    }
    NoSuggestions(message~) =>
      Json::object({
        "NoSuggestions": Json::object({ "message": Json::string(message) }),
      })
    MissingInput(missing_fields~, findings~, message~) =>
      Json::object({
        "MissingInput": Json::object({
          "missing_fields": Json::array(
            missing_fields.iter().map(f => f.to_json()).collect(),
          ),
          "findings": Json::array(
            findings.iter().map(f => f.to_json()).collect(),
          ),
          "message": Json::string(message),
        }),
      })
    Refused(code~, message~, findings~) =>
      Json::object({
        "Refused": Json::object({
          "code": Json::string(code),
          "message": Json::string(message),
          "findings": Json::array(
            findings.iter().map(f => f.to_json()).collect(),
          ),
        }),
      })
  }
}

///|
pub impl @json.FromJson for ProductFormOutcomeStatus with fn from_json(
  json,
  path,
) {
  guard json is Object(cases) else {
    raise path.error("expected single-key object for ProductFormOutcomeStatus")
  }
  let (name, payload, at) = single_case(cases, path, "ProductFormOutcomeStatus")
  match name {
    "SuggestionsReady" => {
      let suggestions : Array[ProductFormSuggestion] = required_field(
        payload, at, "suggestions",
      )
      if suggestions.is_empty() {
        raise at
          .add_key("suggestions")
          .error("SuggestionsReady must contain at least one suggestion")
      }
      let fields = suggestions.map(s => s.field)
      if has_duplicate_field_ids(fields) {
        raise at
          .add_key("suggestions")
          .error("SuggestionsReady must not contain duplicate field IDs")
      }
      let findings : Array[ProductFinding] = optional_field(
        payload, at, "findings",
      ).unwrap_or([])
      SuggestionsReady(
        suggestions=ReadOnlyArray::from_array(suggestions),
        findings=ReadOnlyArray::from_array(findings),
        placement_impact=optional_field(payload, at, "placement_impact"),
      )
    }
    "NoSuggestions" => {
      let message : String = required_field(payload, at, "message")
      if message.trim().is_empty() {
        raise at
          .add_key("message")
          .error("NoSuggestions message must not be blank")
      }
      NoSuggestions(message~)
    }
    "MissingInput" => {
      let missing_fields : Array[ProductFormFieldId] = required_field(
        payload, at, "missing_fields",
      )
      if has_duplicate_field_ids(missing_fields) {
        raise at
          .add_key("missing_fields")
          .error("missing_fields must not contain duplicates")
      }
      let findings : Array[ProductFinding] = optional_field(
        payload, at, "findings",
      ).unwrap_or([])
      let message : String = required_field(payload, at, "message")
      if message.trim().is_empty() {
        raise at
          .add_key("message")
          .error("MissingInput message must not be blank")
      }
      MissingInput(
        missing_fields=ReadOnlyArray::from_array(missing_fields),
        findings=ReadOnlyArray::from_array(findings),
        message~,
      )
    }
    "Refused" => {
      let code : String = required_field(payload, at, "code")
      let message : String = required_field(payload, at, "message")
      if code.trim().is_empty() || message.trim().is_empty() {
        raise at.error("Refused code and message must not be blank")
      }
      let findings : Array[ProductFinding] = optional_field(
        payload, at, "findings",
      ).unwrap_or([])
      Refused(code~, message~, findings=ReadOnlyArray::from_array(findings))
    }
    _ => raise at.error("unknown ProductFormOutcomeStatus variant \"\{name}\"")
  }
}

///|
/// Authoritative, server-verified outcome persisted inside a completed
/// `AssistForm` turn's `structured_output` (`CHECK-1`).
#derive(Eq, Debug)
pub(all) struct ProductFormAssistOutcome {
  version : Int32
  workspace : WorkspaceRef
  form_id : String
  revision : Int64
  binding : WorkspaceBindingStamp
  expected_fingerprint : String?
  default_destination : ProductDestinationExpectation
  sources : ReadOnlyArray[ProductFormEvidenceSource]
  omissions : ReadOnlyArray[ProductFormOmission]
  status : ProductFormOutcomeStatus
}

///|
pub extend ProductFormAssistOutcome with Eq::{equal, not_equal}

///|
pub extend ProductFormAssistOutcome with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormAssistOutcome with fn to_json(self) {
  let obj : Map[String, Json] = {
    "version": Json::number(self.version.to_double()),
    "workspace": self.workspace.to_json(),
    "form_id": Json::string(self.form_id),
    "revision": Json::string(self.revision.to_string()),
    "binding": self.binding.to_json(),
    "default_destination": self.default_destination.to_json(),
    "sources": Json::array(self.sources.iter().map(s => s.to_json()).collect()),
    "omissions": Json::array(
      self.omissions.iter().map(o => o.to_json()).collect(),
    ),
    "status": self.status.to_json(),
  }
  if self.expected_fingerprint is Some(fp) {
    obj["expected_fingerprint"] = Json::string(fp)
  }
  Json::object({ "ProductFormAssistOutcome": Json::object(obj) })
}

///|
pub impl @json.FromJson for ProductFormAssistOutcome with fn from_json(
  json,
  path,
) {
  guard json is Object(cases) else {
    raise path.error("expected single-key object for ProductFormAssistOutcome")
  }
  let (name, payload, at) = single_case(cases, path, "ProductFormAssistOutcome")
  guard name == "ProductFormAssistOutcome" && payload is Object(obj) else {
    raise at.error("expected ProductFormAssistOutcome wrapper object")
  }
  let version = agent_req_int32(obj, at, "version")
  if version != product_form_outcome_version {
    raise at
      .add_key("version")
      .error("unsupported ProductFormAssistOutcome version \{version}")
  }
  let form_id = agent_req_str(obj, at, "form_id")
  if !is_valid_policy_key_text(form_id) {
    raise at
      .add_key("form_id")
      .error("form_id must be a trimmed non-empty single-line string")
  }
  let revision = agent_req_int64(obj, at, "revision")
  if revision < 0L {
    raise at.add_key("revision").error("revision must be non-negative")
  }
  let sources : Array[ProductFormEvidenceSource] = optional_field(
    payload, at, "sources",
  ).unwrap_or([])
  let omissions : Array[ProductFormOmission] = optional_field(
    payload, at, "omissions",
  ).unwrap_or([])
  {
    version,
    workspace: required_field(payload, at, "workspace"),
    form_id,
    revision,
    binding: required_field(payload, at, "binding"),
    expected_fingerprint: agent_opt_str(obj, at, "expected_fingerprint"),
    default_destination: required_field(payload, at, "default_destination"),
    sources: ReadOnlyArray::from_array(sources),
    omissions: ReadOnlyArray::from_array(omissions),
    status: required_field(payload, at, "status"),
  }
}

///|
/// One raw model suggestion decoded from a provider's structured form answer
/// before server eligibility and preview verification (`FORM-2`, `TURN-1`).
#derive(Eq, Debug)
pub(all) struct ProductFormModelSuggestion {
  field : ProductFormFieldId
  value : ProductFormFieldValue
  rationale : String
  source_ids : ReadOnlyArray[String]
}

///|
pub extend ProductFormModelSuggestion with Eq::{equal, not_equal}

///|
pub extend ProductFormModelSuggestion with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormModelSuggestion with fn to_json(self) {
  Json::object({
    "field": self.field.to_json(),
    "value": self.value.to_json(),
    "rationale": Json::string(self.rationale),
    "source_ids": Json::array(
      self.source_ids.iter().map(s => Json::string(s)).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for ProductFormModelSuggestion with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected ProductFormModelSuggestion object")
  }
  for key, _ in obj {
    if key != "field" &&
      key != "value" &&
      key != "rationale" &&
      key != "source_ids" {
      raise path
        .add_key(key)
        .error("unexpected property \"\{key}\" in ProductFormModelSuggestion")
    }
  }
  let field : ProductFormFieldId = required_field(json, path, "field")
  let value : ProductFormFieldValue = required_field(json, path, "value")
  if !field.accepts_value(value) {
    raise path
      .add_key("value")
      .error("model suggestion value does not match field type or is empty")
  }
  let rationale : String = required_field(json, path, "rationale")
  let source_ids : Array[String] = required_field(json, path, "source_ids")
  {
    field,
    value,
    rationale,
    source_ids: ReadOnlyArray::from_array(source_ids),
  }
}

///|
/// Bounded, strict structured answer returned by a hosted provider for an
/// `AssistForm` turn (`TURN-1`). Rejects extra properties, duplicate field IDs,
/// empty replacements, and wrong value types.
#derive(Eq, Debug)
pub(all) struct ProductFormCandidateAnswer {
  suggestions : ReadOnlyArray[ProductFormModelSuggestion]
  note : String?
}

///|
pub extend ProductFormCandidateAnswer with Eq::{equal, not_equal}

///|
pub extend ProductFormCandidateAnswer with @debug.Debug::{to_repr}

///|
pub impl ToJson for ProductFormCandidateAnswer with fn to_json(self) {
  let obj : Map[String, Json] = {
    "suggestions": Json::array(
      self.suggestions.iter().map(s => s.to_json()).collect(),
    ),
  }
  if self.note is Some(n) {
    obj["note"] = Json::string(n)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ProductFormCandidateAnswer with fn from_json(
  json,
  path,
) {
  guard json is Object(obj) else {
    raise path.error("expected ProductFormCandidateAnswer object")
  }
  for key, _ in obj {
    if key != "suggestions" && key != "note" {
      raise path
        .add_key(key)
        .error("unexpected property \"\{key}\" in ProductFormCandidateAnswer")
    }
  }
  let suggestions : Array[ProductFormModelSuggestion] = required_field(
    json, path, "suggestions",
  )
  let fields = suggestions.map(s => s.field)
  if has_duplicate_field_ids(fields) {
    raise path
      .add_key("suggestions")
      .error("ProductFormCandidateAnswer must not contain duplicate field IDs")
  }
  let note : String? = match obj.get("note") {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    Some(_) => raise path.add_key("note").error("expected string or null")
  }
  { suggestions: ReadOnlyArray::from_array(suggestions), note, }
}

///|
pub extend ProductFormFieldId with ToJson::{to_json}

///|
pub extend ProductFormFieldId with @json.FromJson::{from_json}

///|
pub extend ProductFormFieldValue with ToJson::{to_json}

///|
pub extend ProductFormFieldValue with @json.FromJson::{from_json}

///|
pub extend CanonicalBundlePreset with ToJson::{to_json}

///|
pub extend CanonicalBundlePreset with @json.FromJson::{from_json}

///|
pub extend ProductFormBundleChoice with ToJson::{to_json}

///|
pub extend ProductFormBundleChoice with @json.FromJson::{from_json}

///|
pub extend ProductFormPlacementState with ToJson::{to_json}

///|
pub extend ProductFormPlacementState with @json.FromJson::{from_json}

///|
pub extend ProductFormCharterState with ToJson::{to_json}

///|
pub extend ProductFormCharterState with @json.FromJson::{from_json}

///|
pub extend ProductFormCustomAttributeRow with ToJson::{to_json}

///|
pub extend ProductFormCustomAttributeRow with @json.FromJson::{from_json}

///|
pub extend ProductFormVisibleValues with ToJson::{to_json}

///|
pub extend ProductFormVisibleValues with @json.FromJson::{from_json}

///|
pub extend ProductFormMode with ToJson::{to_json}

///|
pub extend ProductFormMode with @json.FromJson::{from_json}

///|
pub extend ProductFormTarget with ToJson::{to_json}

///|
pub extend ProductFormTarget with @json.FromJson::{from_json}

///|
pub extend WorkspaceBindingStamp with ToJson::{to_json}

///|
pub extend WorkspaceBindingStamp with @json.FromJson::{from_json}

///|
pub extend ProductDestinationExpectation with ToJson::{to_json}

///|
pub extend ProductDestinationExpectation with @json.FromJson::{from_json}

///|
pub extend ProductPreviewPrecondition with ToJson::{to_json}

///|
pub extend ProductPreviewPrecondition with @json.FromJson::{from_json}

///|
pub extend ProductFormEvidenceSource with ToJson::{to_json}

///|
pub extend ProductFormEvidenceSource with @json.FromJson::{from_json}

///|
pub extend ProductFormOmission with ToJson::{to_json}

///|
pub extend ProductFormOmission with @json.FromJson::{from_json}

///|
pub extend ProductFormSuggestion with ToJson::{to_json}

///|
pub extend ProductFormSuggestion with @json.FromJson::{from_json}

///|
pub extend ProductFormPlacementImpact with ToJson::{to_json}

///|
pub extend ProductFormPlacementImpact with @json.FromJson::{from_json}

///|
pub extend ProductFormOutcomeStatus with ToJson::{to_json}

///|
pub extend ProductFormOutcomeStatus with @json.FromJson::{from_json}

///|
pub extend ProductFormAssistOutcome with ToJson::{to_json}

///|
pub extend ProductFormAssistOutcome with @json.FromJson::{from_json}

///|
pub extend ProductFormModelSuggestion with ToJson::{to_json}

///|
pub extend ProductFormModelSuggestion with @json.FromJson::{from_json}

///|
pub extend ProductFormCandidateAnswer with ToJson::{to_json}

///|
pub extend ProductFormCandidateAnswer with @json.FromJson::{from_json}
