// Wire DTOs and constructor-wrapper JSON codecs for product authoring,
// lossless patching, Git-committed Archive, and Recycle Bin lifecycle
// operations (design CONTRACTS-1).
//
// Every discriminated union follows CODING_STANDARDS.md: a single-key JSON
// object `{"ConstructorName": {...}}` for variants with payloads, or a bare
// JSON string `"ConstructorName"` for payload-free variants.

///|
/// Reserved OKF v0.3 concept, bundle, and `ProductProfile` vocabulary keys that
/// cannot be used as open custom attributes (`x-*`).
pub let reserved_product_attribute_keys : ReadOnlyArray[String] = [
  "type", "title", "description", "resource", "tags", "sources", "usage_window",
  "generated", "verified", "status", "superseded_by", "stale_after", "runtime", "parameters",
  "computation", "executor", "attester", "okf_version", "license", "version", "versioning_strategy",
  "lifecycle", "owner", "charter", "requirements", "suite", "products", "product",
  "component", "components", "availability", "source_paths", "risk_policy", "risk_classification",
  "kind", "repository", "connections", "depends_on", "date", "archived", "archived_at",
  "archived_note",
]

///|
/// True when `key` collides case-insensitively with any built-in OKF concept,
/// bundle, or `ProductProfile` vocabulary key.
pub fn is_reserved_product_attribute_key(key : String) -> Bool {
  let lower = key.trim().to_owned().to_lower()
  if lower.is_empty() {
    return false
  }
  reserved_product_attribute_keys.iter().any(k => k == lower)
}

///|
/// Canonical default workspace-level OKF bundle directory when a repository
/// has no OKF bundles yet.
pub let canonical_workspace_bundle_dir : String = "kb"

///|
/// Canonical docs-rooted OKF bundle directory preset.
pub let canonical_docs_bundle_dir : String = "docs/kb"

///|
/// Canonical bundle directory layout presets surfaced in the Products authoring
/// studio and aligned with `mission-control product create` defaults.
#derive(Eq, Debug)
pub(all) enum CanonicalBundlePreset {
  /// Single workspace-level bundle at `kb` (default when zero bundles exist).
  WorkspaceKb
  /// Dedicated per-resource sibling bundle at `kb/<slug>`.
  PerResourceKb
  /// Single workspace-level bundle nested under `docs/kb`.
  DocsKb
}

///|
pub extend CanonicalBundlePreset with Eq::{equal, not_equal}

///|
pub extend CanonicalBundlePreset with @debug.Debug::{to_repr}

///|
/// All canonical bundle directory presets in display order.
pub fn CanonicalBundlePreset::all() -> ReadOnlyArray[CanonicalBundlePreset] {
  [WorkspaceKb, PerResourceKb, DocsKb]
}

///|
/// Short button label for a canonical bundle preset.
pub fn CanonicalBundlePreset::label(self : CanonicalBundlePreset) -> String {
  match self {
    WorkspaceKb => "kb"
    PerResourceKb => "kb/<slug>"
    DocsKb => "docs/kb"
  }
}

///|
/// Concise tooltip/helper description for a canonical bundle preset.
pub fn CanonicalBundlePreset::hint(self : CanonicalBundlePreset) -> String {
  match self {
    WorkspaceKb => "Workspace bundle (default)"
    PerResourceKb => "Per-product bundle"
    DocsKb => "Under docs/"
  }
}

///|
/// True when the preset creates a dedicated single-resource bundle whose main
/// document lives at the bundle root (`/product.md`, `/suite.md`, `/component.md`).
pub fn CanonicalBundlePreset::uses_dedicated_bundle(
  self : CanonicalBundlePreset,
) -> Bool {
  match self {
    PerResourceKb => true
    WorkspaceKb | DocsKb => false
  }
}

///|
/// Resolves the bundle directory path for `self` given the resource slug.
pub fn CanonicalBundlePreset::bundle_dir(
  self : CanonicalBundlePreset,
  slug~ : String,
) -> String {
  match self {
    WorkspaceKb => canonical_workspace_bundle_dir
    PerResourceKb => "kb/\{slug}"
    DocsKb => canonical_docs_bundle_dir
  }
}

///|
/// True when `bundle_dir` names one of the canonical shared workspace bundle
/// directories (`kb` or `docs/kb`).
pub fn is_canonical_workspace_bundle(bundle_dir : String) -> Bool {
  let trimmed = bundle_dir.trim().to_owned()
  trimmed == canonical_workspace_bundle_dir ||
  trimmed == canonical_docs_bundle_dir
}

///|
/// Converts a product, suite, or component title into a lowercase kebab-case
/// path slug, returning `fallback` when no ASCII alphanumeric characters exist.
pub fn slugify_product_title(title : String, fallback~ : String) -> String {
  let buf = StringBuilder()
  let mut prev_dash = false
  for ch in title.to_lower() {
    if (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') {
      buf.write_char(ch)
      prev_dash = false
    } else if !prev_dash && !buf.is_empty() {
      buf.write_char('-')
      prev_dash = true
    }
  }
  let mut slug = buf.to_string()
  if slug.has_suffix("-") {
    slug = slug[:slug.length() - 1].to_owned()
  }
  if slug.is_empty() {
    fallback
  } else {
    slug
  }
}

///|
fn fallback_slug_for_kind(kind : ProductResourceKind) -> String {
  match kind {
    Product => "product"
    Suite => "suite"
    Component => "component"
  }
}

///|
fn parent_folder_of_doc_path(doc_path : String) -> String {
  let normalized = if doc_path.has_prefix("/") {
    doc_path
  } else {
    "/" + doc_path
  }
  let mut last_slash = -1
  for i in 0..<normalized.length() {
    if normalized.code_unit_at(i) == 0x2f {
      last_slash = i
    }
  }
  if last_slash <= 0 {
    ""
  } else {
    normalized[:last_slash].to_owned()
  }
}

///|
/// Computes the canonical default bundle-relative Markdown path for a new
/// product, suite, or component.
///
/// Inside a shared workspace bundle (`dedicated_bundle = false`), products live
/// at `/products/<slug>/product.md` and suites at `/suites/<slug>/suite.md` so
/// each resource gets its own single-owner folder for `ProductProfile`
/// containment scoping. Inside a dedicated per-resource bundle
/// (`dedicated_bundle = true`), the resource lives at the bundle root
/// (`/product.md`, `/suite.md`, `/component.md`).
pub fn default_product_document_path(
  kind~ : ProductResourceKind,
  title~ : String,
  dedicated_bundle~ : Bool,
  parent_doc_path~ : String? = None,
) -> String {
  let slug = slugify_product_title(title, fallback=fallback_slug_for_kind(kind))
  match kind {
    Product =>
      if dedicated_bundle {
        "/product.md"
      } else {
        "/products/\{slug}/product.md"
      }
    Suite =>
      if dedicated_bundle {
        "/suite.md"
      } else {
        "/suites/\{slug}/suite.md"
      }
    Component =>
      match parent_doc_path {
        Some(parent) => {
          let dir = parent_folder_of_doc_path(parent)
          if dir.is_empty() {
            "/components/\{slug}.md"
          } else {
            "\{dir}/components/\{slug}.md"
          }
        }
        None =>
          if dedicated_bundle {
            "/component.md"
          } else {
            "/components/\{slug}.md"
          }
      }
  }
}

///|
/// Canonical bundle directory and document path placement computed for a new
/// product, suite, or component draft.
#derive(Eq, Debug)
pub(all) struct DefaultBundlePlacement {
  bundle_dir : String
  document_path : String
  bootstrap_bundle : Bool
  bundle_follows_slug : Bool
}

///|
pub extend DefaultBundlePlacement with Eq::{equal, not_equal}

///|
pub extend DefaultBundlePlacement with @debug.Debug::{to_repr}

///|
/// Resolves the canonical default bundle directory and document path for a new
/// product, suite, or component given the workspace's existing writable bundles.
pub fn default_product_placement(
  kind~ : ProductResourceKind,
  title~ : String,
  writable_bundles~ : ReadOnlyArray[String],
  explicit_bundle~ : String? = None,
  parent_doc_path~ : String? = None,
) -> DefaultBundlePlacement {
  match explicit_bundle {
    Some(raw) => {
      let dir = raw.trim().to_owned()
      let is_existing = writable_bundles.iter().any(w => w == dir)
      let dedicated = !is_existing && !is_canonical_workspace_bundle(dir)
      {
        bundle_dir: dir,
        document_path: default_product_document_path(
          kind~,
          title~,
          dedicated_bundle=dedicated,
          parent_doc_path~,
        ),
        bootstrap_bundle: !is_existing,
        bundle_follows_slug: false,
      }
    }
    None =>
      if writable_bundles.iter().any(w => w == canonical_workspace_bundle_dir) {
        {
          bundle_dir: canonical_workspace_bundle_dir,
          document_path: default_product_document_path(
            kind~,
            title~,
            dedicated_bundle=false,
            parent_doc_path~,
          ),
          bootstrap_bundle: false,
          bundle_follows_slug: false,
        }
      } else if writable_bundles.iter().any(w => w == canonical_docs_bundle_dir) {
        {
          bundle_dir: canonical_docs_bundle_dir,
          document_path: default_product_document_path(
            kind~,
            title~,
            dedicated_bundle=false,
            parent_doc_path~,
          ),
          bootstrap_bundle: false,
          bundle_follows_slug: false,
        }
      } else if writable_bundles.is_empty() {
        {
          bundle_dir: canonical_workspace_bundle_dir,
          document_path: default_product_document_path(
            kind~,
            title~,
            dedicated_bundle=false,
            parent_doc_path~,
          ),
          bootstrap_bundle: true,
          bundle_follows_slug: false,
        }
      } else if writable_bundles.iter().any(w => w.has_prefix("kb/")) &&
        (kind is Product || kind is Suite) &&
        parent_doc_path is None {
        let slug = slugify_product_title(
          title,
          fallback=fallback_slug_for_kind(kind),
        )
        let dir = "kb/\{slug}"
        let is_existing = writable_bundles.iter().any(w => w == dir)
        {
          bundle_dir: dir,
          document_path: default_product_document_path(
            kind~,
            title~,
            dedicated_bundle=true,
            parent_doc_path=None,
          ),
          bootstrap_bundle: !is_existing,
          bundle_follows_slug: true,
        }
      } else {
        {
          bundle_dir: writable_bundles[0],
          document_path: default_product_document_path(
            kind~,
            title~,
            dedicated_bundle=false,
            parent_doc_path~,
          ),
          bootstrap_bundle: false,
          bundle_follows_slug: false,
        }
      }
  }
}

///|
/// Resource kind for product authoring, archived records, and trash entries.
#derive(Eq, Debug)
pub(all) enum ProductResourceKind {
  Product
  Suite
  Component
}

///|
/// Constructor wire name of a `ProductResourceKind`.
pub fn ProductResourceKind::wire_name(self : ProductResourceKind) -> String {
  match self {
    Product => "Product"
    Suite => "Suite"
    Component => "Component"
  }
}

///|
pub impl ToJson for ProductResourceKind with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ProductResourceKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Product, Suite, Component],
    ProductResourceKind::wire_name,
  )
}

///|
/// Snapshot of an active child resource used for TOCTOU-safe `Cascade` and
/// `Detach` archive/bin confirmation.
#derive(Eq, Debug)
pub(all) struct ChildTargetSnapshot {
  bundle_label : String
  document_path : String
  title : String
  document_fingerprint : String
}

///|
/// Total order on `ChildTargetSnapshot`: by title, `bundle_label`, then
/// `document_path`.
pub fn ChildTargetSnapshot::compare(
  self : ChildTargetSnapshot,
  other : ChildTargetSnapshot,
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
pub impl ToJson for ChildTargetSnapshot with fn to_json(self) {
  Json::object({
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "title": Json::string(self.title),
    "document_fingerprint": Json::string(self.document_fingerprint),
  })
}

///|
pub impl @json.FromJson for ChildTargetSnapshot with fn from_json(json, path) {
  {
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    title: required_field(json, path, "title"),
    document_fingerprint: required_field(json, path, "document_fingerprint"),
  }
}

///|
/// Policy controlling how archiving or binning handles active child products
/// or components.
#derive(Eq, Debug)
pub(all) enum ChildLifecyclePolicy {
  RefuseIfActiveChildren
  Cascade(expected_children~ : ReadOnlyArray[ChildTargetSnapshot])
  Detach(expected_children~ : ReadOnlyArray[ChildTargetSnapshot])
}

///|
pub impl ToJson for ChildLifecyclePolicy with fn to_json(self) {
  match self {
    RefuseIfActiveChildren => Json::string("RefuseIfActiveChildren")
    Cascade(expected_children~) =>
      Json::object({
        "Cascade": Json::object({
          "expected_children": Json::array(
            expected_children.iter().map(c => c.to_json()).collect(),
          ),
        }),
      })
    Detach(expected_children~) =>
      Json::object({
        "Detach": Json::object({
          "expected_children": Json::array(
            expected_children.iter().map(c => c.to_json()).collect(),
          ),
        }),
      })
  }
}

///|
pub impl @json.FromJson for ChildLifecyclePolicy with fn from_json(json, path) {
  match json {
    String("RefuseIfActiveChildren") => RefuseIfActiveChildren
    String(other) =>
      raise path.error("unknown ChildLifecyclePolicy variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "ChildLifecyclePolicy")
      match name {
        "Cascade" => {
          let children : Array[ChildTargetSnapshot] = required_field(
            payload, at, "expected_children",
          )
          Cascade(expected_children=ReadOnlyArray::from_array(children))
        }
        "Detach" => {
          let children : Array[ChildTargetSnapshot] = required_field(
            payload, at, "expected_children",
          )
          Detach(expected_children=ReadOnlyArray::from_array(children))
        }
        _ => raise at.error("unknown ChildLifecyclePolicy variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for ChildLifecyclePolicy",
      )
  }
}

///|
/// Three-state sparse field patch DTO (`Keep`, `Set(T)`, or `Clear`).
#derive(Eq, Debug)
pub(all) enum FieldPatchDto[T] {
  Keep
  Set(T)
  Clear
}

///|
pub impl[T : ToJson] ToJson for FieldPatchDto[T] with fn to_json(self) {
  match self {
    Keep => Json::string("Keep")
    Clear => Json::string("Clear")
    Set(v) => Json::object({ "Set": v.to_json() })
  }
}

///|
pub impl[T : @json.FromJson] @json.FromJson for FieldPatchDto[T] with fn from_json(
  json,
  path,
) {
  match json {
    String("Keep") => Keep
    String("Clear") => Clear
    String(other) =>
      raise path.error("unknown FieldPatchDto variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "FieldPatchDto")
      match name {
        "Set" => Set(@json.from_json(payload, path=at))
        _ => raise at.error("unknown FieldPatchDto variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for FieldPatchDto",
      )
  }
}

///|
/// Charter content draft for product authoring.
#derive(Eq, Debug)
pub(all) enum CharterDraft {
  Inline(
    preamble~ : String,
    why_it_exists~ : String?,
    who_it_serves~ : String?,
    what_it_does_not_do~ : String?,
  )
  Linked(path~ : String, create_if_missing~ : Bool)
}

///|
pub impl ToJson for CharterDraft with fn to_json(self) {
  match self {
    Inline(preamble~, why_it_exists~, who_it_serves~, what_it_does_not_do~) => {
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
      Json::object({ "Inline": Json::object(obj) })
    }
    Linked(path~, create_if_missing~) =>
      Json::object({
        "Linked": Json::object({
          "path": Json::string(path),
          "create_if_missing": Json::boolean(create_if_missing),
        }),
      })
  }
}

///|
pub impl @json.FromJson for CharterDraft with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for CharterDraft")
  }
  let (name, payload, at) = single_case(cases, path, "CharterDraft")
  match name {
    "Inline" =>
      Inline(
        preamble=required_field(payload, at, "preamble"),
        why_it_exists=optional_field(payload, at, "why_it_exists"),
        who_it_serves=optional_field(payload, at, "who_it_serves"),
        what_it_does_not_do=optional_field(payload, at, "what_it_does_not_do"),
      )
    "Linked" =>
      Linked(
        path=required_field(payload, at, "path"),
        create_if_missing=optional_field(payload, at, "create_if_missing").unwrap_or(
          false,
        ),
      )
    _ => raise at.error("unknown CharterDraft variant \"\{name}\"")
  }
}

///|
/// Requirements document link or scaffold entry in a product draft.
#derive(Eq, Debug)
pub(all) enum RequirementDraft {
  LinkExisting(bundle_label~ : String?, path~ : String)
  ScaffoldNew(
    title~ : String,
    path~ : String,
    version~ : String?,
    date~ : String?,
    status~ : String?,
  )
}

///|
pub impl ToJson for RequirementDraft with fn to_json(self) {
  match self {
    LinkExisting(bundle_label~, path~) => {
      let obj : Map[String, Json] = { "path": Json::string(path) }
      if bundle_label is Some(b) {
        obj["bundle_label"] = Json::string(b)
      }
      Json::object({ "LinkExisting": Json::object(obj) })
    }
    ScaffoldNew(title~, path~, version~, date~, status~) => {
      let obj : Map[String, Json] = {
        "title": Json::string(title),
        "path": Json::string(path),
      }
      if version is Some(v) {
        obj["version"] = Json::string(v)
      }
      if date is Some(d) {
        obj["date"] = Json::string(d)
      }
      if status is Some(s) {
        obj["status"] = Json::string(s)
      }
      Json::object({ "ScaffoldNew": Json::object(obj) })
    }
  }
}

///|
pub impl @json.FromJson for RequirementDraft with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for RequirementDraft")
  }
  let (name, payload, at) = single_case(cases, path, "RequirementDraft")
  match name {
    "LinkExisting" =>
      LinkExisting(
        bundle_label=optional_field(payload, at, "bundle_label"),
        path=required_field(payload, at, "path"),
      )
    "ScaffoldNew" =>
      ScaffoldNew(
        title=required_field(payload, at, "title"),
        path=required_field(payload, at, "path"),
        version=optional_field(payload, at, "version"),
        date=optional_field(payload, at, "date"),
        status=optional_field(payload, at, "status"),
      )
    _ => raise at.error("unknown RequirementDraft variant \"\{name}\"")
  }
}

///|
/// Target reference of an authored connection entry: either a resolved
/// workspace resource or an explicit raw `PathRef` preserved verbatim.
#derive(Eq, Debug)
pub(all) enum ConnectionDraftTarget {
  Resolved(bundle_label~ : String, document_path~ : String)
  RawPath(raw~ : String)
}

///|
pub impl ToJson for ConnectionDraftTarget with fn to_json(self) {
  match self {
    Resolved(bundle_label~, document_path~) =>
      Json::object({
        "Resolved": Json::object({
          "bundle_label": Json::string(bundle_label),
          "document_path": Json::string(document_path),
        }),
      })
    RawPath(raw~) =>
      Json::object({ "RawPath": Json::object({ "raw": Json::string(raw) }) })
  }
}

///|
pub impl @json.FromJson for ConnectionDraftTarget with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for ConnectionDraftTarget")
  }
  let (name, payload, at) = single_case(cases, path, "ConnectionDraftTarget")
  match name {
    "Resolved" =>
      Resolved(
        bundle_label=required_field(payload, at, "bundle_label"),
        document_path=required_field(payload, at, "document_path"),
      )
    "RawPath" => RawPath(raw=required_field(payload, at, "raw"))
    _ => raise at.error("unknown ConnectionDraftTarget variant \"\{name}\"")
  }
}

///|
/// Outgoing connection entry in a product authoring draft.
#derive(Eq, Debug)
pub(all) struct ConnectionDraft {
  target : ConnectionDraftTarget
  relation : String
  protocol : String?
  description : String?
}

///|
pub impl ToJson for ConnectionDraft with fn to_json(self) {
  let obj : Map[String, Json] = {
    "target": self.target.to_json(),
    "relation": Json::string(self.relation),
  }
  if self.protocol is Some(p) {
    obj["protocol"] = Json::string(p)
  }
  if self.description is Some(d) {
    obj["description"] = Json::string(d)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ConnectionDraft with fn from_json(json, path) {
  {
    target: required_field(json, path, "target"),
    relation: required_field(json, path, "relation"),
    protocol: optional_field(json, path, "protocol"),
    description: optional_field(json, path, "description"),
  }
}

///|
/// Full payload for creating a new product, product suite, or component.
#derive(Eq, Debug)
pub(all) struct CreateProductDraft {
  kind : ProductResourceKind
  bundle_dir : String
  document_path : String
  bootstrap_bundle : Bool
  title : String
  description : String?
  component_kind : String?
  version : String?
  versioning_strategy : VersioningStrategy?
  lifecycle : ProductLifecycle?
  owner : String?
  suite : ProductRef?
  member_products : ReadOnlyArray[ProductRef]
  parent_product : ProductRef?
  repositories : ReadOnlyArray[String]
  tags : ReadOnlyArray[String]
  charter : CharterDraft?
  requirements : ReadOnlyArray[RequirementDraft]
  connections : ReadOnlyArray[ConnectionDraft]
  depends_on : ReadOnlyArray[String]
  attributes : ReadOnlyArray[ResourceAttribute]
}

///|
pub impl ToJson for CreateProductDraft with fn to_json(self) {
  let obj : Map[String, Json] = {
    "kind": self.kind.to_json(),
    "bundle_dir": Json::string(self.bundle_dir),
    "document_path": Json::string(self.document_path),
    "bootstrap_bundle": Json::boolean(self.bootstrap_bundle),
    "title": Json::string(self.title),
    "member_products": Json::array(
      self.member_products.iter().map(p => p.to_json()).collect(),
    ),
    "repositories": Json::array(
      self.repositories.iter().map(s => Json::string(s)).collect(),
    ),
    "tags": Json::array(self.tags.iter().map(s => Json::string(s)).collect()),
    "requirements": Json::array(
      self.requirements.iter().map(r => r.to_json()).collect(),
    ),
    "connections": Json::array(
      self.connections.iter().map(c => c.to_json()).collect(),
    ),
    "depends_on": Json::array(
      self.depends_on.iter().map(s => Json::string(s)).collect(),
    ),
    "attributes": Json::array(
      self.attributes.iter().map(a => a.to_json()).collect(),
    ),
  }
  if self.description is Some(v) {
    obj["description"] = Json::string(v)
  }
  if self.component_kind is Some(v) {
    obj["component_kind"] = Json::string(v)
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
  if self.owner is Some(v) {
    obj["owner"] = Json::string(v)
  }
  if self.suite is Some(v) {
    obj["suite"] = v.to_json()
  }
  if self.parent_product is Some(v) {
    obj["parent_product"] = v.to_json()
  }
  if self.charter is Some(v) {
    obj["charter"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for CreateProductDraft with fn from_json(json, path) {
  let member_products : Array[ProductRef] = optional_field(
    json, path, "member_products",
  ).unwrap_or([])
  let repositories : Array[String] = optional_field(json, path, "repositories").unwrap_or([],
  )
  let tags : Array[String] = optional_field(json, path, "tags").unwrap_or([])
  let requirements : Array[RequirementDraft] = optional_field(
    json, path, "requirements",
  ).unwrap_or([])
  let connections : Array[ConnectionDraft] = optional_field(
    json, path, "connections",
  ).unwrap_or([])
  let depends_on : Array[String] = optional_field(json, path, "depends_on").unwrap_or([],
  )
  let attributes : Array[ResourceAttribute] = optional_field(
    json, path, "attributes",
  ).unwrap_or([])
  {
    kind: required_field(json, path, "kind"),
    bundle_dir: required_field(json, path, "bundle_dir"),
    document_path: required_field(json, path, "document_path"),
    bootstrap_bundle: optional_field(json, path, "bootstrap_bundle").unwrap_or(
      true,
    ),
    title: required_field(json, path, "title"),
    description: optional_field(json, path, "description"),
    component_kind: optional_field(json, path, "component_kind"),
    version: optional_field(json, path, "version"),
    versioning_strategy: optional_field(json, path, "versioning_strategy"),
    lifecycle: optional_field(json, path, "lifecycle"),
    owner: optional_field(json, path, "owner"),
    suite: optional_field(json, path, "suite"),
    member_products: ReadOnlyArray::from_array(member_products),
    parent_product: optional_field(json, path, "parent_product"),
    repositories: ReadOnlyArray::from_array(repositories),
    tags: ReadOnlyArray::from_array(tags),
    charter: optional_field(json, path, "charter"),
    requirements: ReadOnlyArray::from_array(requirements),
    connections: ReadOnlyArray::from_array(connections),
    depends_on: ReadOnlyArray::from_array(depends_on),
    attributes: ReadOnlyArray::from_array(attributes),
  }
}

///|
/// Sparse lossless update payload for an existing product, suite, or component.
/// Fields set to `Keep` remain untouched on disk.
#derive(Eq, Debug)
pub(all) struct UpdateProductPatch {
  bundle_label : String
  document_path : String
  expected_fingerprint : String
  title : FieldPatchDto[String]
  description : FieldPatchDto[String]
  component_kind : FieldPatchDto[String]
  version : FieldPatchDto[String]
  versioning_strategy : FieldPatchDto[VersioningStrategy]
  lifecycle : FieldPatchDto[ProductLifecycle]
  owner : FieldPatchDto[String]
  suite : FieldPatchDto[ProductRef]
  member_products : FieldPatchDto[ReadOnlyArray[ProductRef]]
  parent_product : FieldPatchDto[ProductRef]
  repositories : FieldPatchDto[ReadOnlyArray[String]]
  tags : FieldPatchDto[ReadOnlyArray[String]]
  charter : FieldPatchDto[CharterDraft]
  requirements : FieldPatchDto[ReadOnlyArray[RequirementDraft]]
  connections : FieldPatchDto[ReadOnlyArray[ConnectionDraft]]
  depends_on : FieldPatchDto[ReadOnlyArray[String]]
  attributes_upsert : ReadOnlyArray[ResourceAttribute]
  attributes_remove : ReadOnlyArray[String]
}

///|
/// Returns a no-op `UpdateProductPatch` targeting `(bundle_label, document_path)`.
pub fn UpdateProductPatch::empty(
  bundle_label~ : String,
  document_path~ : String,
  expected_fingerprint~ : String,
) -> UpdateProductPatch {
  {
    bundle_label,
    document_path,
    expected_fingerprint,
    title: Keep,
    description: Keep,
    component_kind: Keep,
    version: Keep,
    versioning_strategy: Keep,
    lifecycle: Keep,
    owner: Keep,
    suite: Keep,
    member_products: Keep,
    parent_product: Keep,
    repositories: Keep,
    tags: Keep,
    charter: Keep,
    requirements: Keep,
    connections: Keep,
    depends_on: Keep,
    attributes_upsert: [],
    attributes_remove: [],
  }
}

///|
fn[T : ToJson] array_patch_to_json(
  patch : FieldPatchDto[ReadOnlyArray[T]],
) -> Json {
  match patch {
    Keep => Json::string("Keep")
    Clear => Json::string("Clear")
    Set(items) =>
      Json::object({
        "Set": Json::array(items.iter().map(x => x.to_json()).collect()),
      })
  }
}

///|
fn[T : @json.FromJson] array_patch_from_json(
  json : Json,
  path : @json.JsonPath,
) -> FieldPatchDto[ReadOnlyArray[T]] raise @json.JsonDecodeError {
  let decoded : FieldPatchDto[Array[T]] = @json.from_json(json, path~)
  match decoded {
    Keep => Keep
    Clear => Clear
    Set(items) => Set(ReadOnlyArray::from_array(items))
  }
}

///|
fn[T : @json.FromJson] optional_array_patch_field(
  json : Json,
  path : @json.JsonPath,
  key : String,
) -> FieldPatchDto[ReadOnlyArray[T]] raise @json.JsonDecodeError {
  guard json is Object(obj) else {
    raise path.error("expected an object for UpdateProductPatch")
  }
  match obj.get(key) {
    Some(v) => array_patch_from_json(v, path.add_key(key))
    None => Keep
  }
}

///|
pub impl ToJson for UpdateProductPatch with fn to_json(self) {
  Json::object({
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "expected_fingerprint": Json::string(self.expected_fingerprint),
    "title": @json.to_json(self.title),
    "description": @json.to_json(self.description),
    "component_kind": @json.to_json(self.component_kind),
    "version": @json.to_json(self.version),
    "versioning_strategy": @json.to_json(self.versioning_strategy),
    "lifecycle": @json.to_json(self.lifecycle),
    "owner": @json.to_json(self.owner),
    "suite": @json.to_json(self.suite),
    "member_products": array_patch_to_json(self.member_products),
    "parent_product": @json.to_json(self.parent_product),
    "repositories": array_patch_to_json(self.repositories),
    "tags": array_patch_to_json(self.tags),
    "charter": @json.to_json(self.charter),
    "requirements": array_patch_to_json(self.requirements),
    "connections": array_patch_to_json(self.connections),
    "depends_on": array_patch_to_json(self.depends_on),
    "attributes_upsert": Json::array(
      self.attributes_upsert.iter().map(a => a.to_json()).collect(),
    ),
    "attributes_remove": Json::array(
      self.attributes_remove.iter().map(s => Json::string(s)).collect(),
    ),
  })
}

///|
pub impl @json.FromJson for UpdateProductPatch with fn from_json(json, path) {
  let attributes_upsert : Array[ResourceAttribute] = optional_field(
    json, path, "attributes_upsert",
  ).unwrap_or([])
  let attributes_remove : Array[String] = optional_field(
    json, path, "attributes_remove",
  ).unwrap_or([])
  {
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    expected_fingerprint: required_field(json, path, "expected_fingerprint"),
    title: optional_field(json, path, "title").unwrap_or(Keep),
    description: optional_field(json, path, "description").unwrap_or(Keep),
    component_kind: optional_field(json, path, "component_kind").unwrap_or(Keep),
    version: optional_field(json, path, "version").unwrap_or(Keep),
    versioning_strategy: optional_field(json, path, "versioning_strategy").unwrap_or(
      Keep,
    ),
    lifecycle: optional_field(json, path, "lifecycle").unwrap_or(Keep),
    owner: optional_field(json, path, "owner").unwrap_or(Keep),
    suite: optional_field(json, path, "suite").unwrap_or(Keep),
    member_products: optional_array_patch_field(json, path, "member_products"),
    parent_product: optional_field(json, path, "parent_product").unwrap_or(Keep),
    repositories: optional_array_patch_field(json, path, "repositories"),
    tags: optional_array_patch_field(json, path, "tags"),
    charter: optional_field(json, path, "charter").unwrap_or(Keep),
    requirements: optional_array_patch_field(json, path, "requirements"),
    connections: optional_array_patch_field(json, path, "connections"),
    depends_on: optional_array_patch_field(json, path, "depends_on"),
    attributes_upsert: ReadOnlyArray::from_array(attributes_upsert),
    attributes_remove: ReadOnlyArray::from_array(attributes_remove),
  }
}

///|
/// Whether a preview or save operation creates a new resource or patches an
/// existing one.
#derive(Eq, Debug)
pub(all) enum ProductSaveMode {
  Create(CreateProductDraft)
  Update(UpdateProductPatch)
}

///|
pub impl ToJson for ProductSaveMode with fn to_json(self) {
  match self {
    Create(draft) => Json::object({ "Create": draft.to_json() })
    Update(patch) => Json::object({ "Update": patch.to_json() })
  }
}

///|
pub impl @json.FromJson for ProductSaveMode with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for ProductSaveMode")
  }
  let (name, payload, at) = single_case(cases, path, "ProductSaveMode")
  match name {
    "Create" => Create(@json.from_json(payload, path=at))
    "Update" => Update(@json.from_json(payload, path=at))
    _ => raise at.error("unknown ProductSaveMode variant \"\{name}\"")
  }
}

///|
/// Request for `preview_product_draft`.
#derive(Eq, Debug)
pub(all) struct PreviewProductDraftRequest {
  workspace : WorkspaceRef
  mode : ProductSaveMode
  precondition : ProductPreviewPrecondition?
}

///|
pub impl ToJson for PreviewProductDraftRequest with fn to_json(self) {
  let obj : Map[String, Json] = {
    "workspace": self.workspace.to_json(),
    "mode": self.mode.to_json(),
  }
  if self.precondition is Some(p) {
    obj["precondition"] = p.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for PreviewProductDraftRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    mode: required_field(json, path, "mode"),
    precondition: optional_field(json, path, "precondition"),
  }
}

///|
/// Reply to `preview_product_draft`.
#derive(Eq, Debug)
pub(all) enum ProductDraftPreview {
  Available(
    markdown~ : String,
    target_bundle~ : String,
    target_path~ : String,
    findings~ : ReadOnlyArray[ProductFinding],
    additional_files~ : ReadOnlyArray[String],
  )
  Unavailable(String)
}

///|
pub impl ToJson for ProductDraftPreview with fn to_json(self) {
  match self {
    Available(
      markdown~,
      target_bundle~,
      target_path~,
      findings~,
      additional_files~,
    ) =>
      Json::object({
        "Available": Json::object({
          "markdown": Json::string(markdown),
          "target_bundle": Json::string(target_bundle),
          "target_path": Json::string(target_path),
          "findings": Json::array(
            findings.iter().map(f => f.to_json()).collect(),
          ),
          "additional_files": Json::array(
            additional_files.iter().map(s => Json::string(s)).collect(),
          ),
        }),
      })
    Unavailable(reason) => Json::object({ "Unavailable": Json::string(reason) })
  }
}

///|
pub impl @json.FromJson for ProductDraftPreview with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for ProductDraftPreview")
  }
  let (name, payload, at) = single_case(cases, path, "ProductDraftPreview")
  match name {
    "Available" => {
      let findings : Array[ProductFinding] = required_field(
        payload, at, "findings",
      )
      let additional_files : Array[String] = optional_field(
        payload, at, "additional_files",
      ).unwrap_or([])
      Available(
        markdown=required_field(payload, at, "markdown"),
        target_bundle=required_field(payload, at, "target_bundle"),
        target_path=required_field(payload, at, "target_path"),
        findings=ReadOnlyArray::from_array(findings),
        additional_files=ReadOnlyArray::from_array(additional_files),
      )
    }
    "Unavailable" => Unavailable(@json.from_json(payload, path=at))
    _ => raise at.error("unknown ProductDraftPreview variant \"\{name}\"")
  }
}

///|
/// Request for `save_product_resource`.
#derive(Eq, Debug)
pub(all) struct SaveProductResourceRequest {
  workspace : WorkspaceRef
  mode : ProductSaveMode
}

///|
pub impl ToJson for SaveProductResourceRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "mode": self.mode.to_json(),
  })
}

///|
pub impl @json.FromJson for SaveProductResourceRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    mode: required_field(json, path, "mode"),
  }
}

///|
/// Request for `archive_product_resource`.
#derive(Eq, Debug)
pub(all) struct ArchiveProductResourceRequest {
  workspace : WorkspaceRef
  bundle_label : String
  document_path : String
  expected_fingerprint : String
  note : String?
  children : ChildLifecyclePolicy
}

///|
pub impl ToJson for ArchiveProductResourceRequest with fn to_json(self) {
  let obj : Map[String, Json] = {
    "workspace": self.workspace.to_json(),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "expected_fingerprint": Json::string(self.expected_fingerprint),
    "children": self.children.to_json(),
  }
  if self.note is Some(n) {
    obj["note"] = Json::string(n)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ArchiveProductResourceRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    expected_fingerprint: required_field(json, path, "expected_fingerprint"),
    note: optional_field(json, path, "note"),
    children: optional_field(json, path, "children").unwrap_or(
      RefuseIfActiveChildren,
    ),
  }
}

///|
/// Target of `restore_product_resource`: either an in-place archived document
/// or a Recycle Bin manifest entry ID.
#derive(Eq, Debug)
pub(all) enum RestoreTarget {
  FromArchive(
    bundle_label~ : String,
    document_path~ : String,
    expected_fingerprint~ : String,
  )
  FromTrash(entry_id~ : String)
}

///|
pub impl ToJson for RestoreTarget with fn to_json(self) {
  match self {
    FromArchive(bundle_label~, document_path~, expected_fingerprint~) =>
      Json::object({
        "FromArchive": Json::object({
          "bundle_label": Json::string(bundle_label),
          "document_path": Json::string(document_path),
          "expected_fingerprint": Json::string(expected_fingerprint),
        }),
      })
    FromTrash(entry_id~) =>
      Json::object({
        "FromTrash": Json::object({ "entry_id": Json::string(entry_id) }),
      })
  }
}

///|
pub impl @json.FromJson for RestoreTarget with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for RestoreTarget")
  }
  let (name, payload, at) = single_case(cases, path, "RestoreTarget")
  match name {
    "FromArchive" =>
      FromArchive(
        bundle_label=required_field(payload, at, "bundle_label"),
        document_path=required_field(payload, at, "document_path"),
        expected_fingerprint=required_field(payload, at, "expected_fingerprint"),
      )
    "FromTrash" => FromTrash(entry_id=required_field(payload, at, "entry_id"))
    _ => raise at.error("unknown RestoreTarget variant \"\{name}\"")
  }
}

///|
/// Request for `restore_product_resource`.
#derive(Eq, Debug)
pub(all) struct RestoreProductResourceRequest {
  workspace : WorkspaceRef
  target : RestoreTarget
}

///|
pub impl ToJson for RestoreProductResourceRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "target": self.target.to_json(),
  })
}

///|
pub impl @json.FromJson for RestoreProductResourceRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    target: required_field(json, path, "target"),
  }
}

///|
/// Request for `bin_product_resource`.
#derive(Eq, Debug)
pub(all) struct BinProductResourceRequest {
  workspace : WorkspaceRef
  bundle_label : String
  document_path : String
  expected_fingerprint : String
  children : ChildLifecyclePolicy
}

///|
pub impl ToJson for BinProductResourceRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "expected_fingerprint": Json::string(self.expected_fingerprint),
    "children": self.children.to_json(),
  })
}

///|
pub impl @json.FromJson for BinProductResourceRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    expected_fingerprint: required_field(json, path, "expected_fingerprint"),
    children: optional_field(json, path, "children").unwrap_or(
      RefuseIfActiveChildren,
    ),
  }
}

///|
/// Target of `purge_product_trash`: a single trash entry ID or the exact set
/// of entry IDs currently in the Recycle Bin.
#derive(Eq, Debug)
pub(all) enum PurgeTarget {
  Single(entry_id~ : String)
  All(expected_entry_ids~ : ReadOnlyArray[String])
}

///|
pub impl ToJson for PurgeTarget with fn to_json(self) {
  match self {
    Single(entry_id~) =>
      Json::object({
        "Single": Json::object({ "entry_id": Json::string(entry_id) }),
      })
    All(expected_entry_ids~) =>
      Json::object({
        "All": Json::object({
          "expected_entry_ids": Json::array(
            expected_entry_ids.iter().map(s => Json::string(s)).collect(),
          ),
        }),
      })
  }
}

///|
pub impl @json.FromJson for PurgeTarget with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for PurgeTarget")
  }
  let (name, payload, at) = single_case(cases, path, "PurgeTarget")
  match name {
    "Single" => Single(entry_id=required_field(payload, at, "entry_id"))
    "All" => {
      let ids : Array[String] = required_field(
        payload, at, "expected_entry_ids",
      )
      All(expected_entry_ids=ReadOnlyArray::from_array(ids))
    }
    _ => raise at.error("unknown PurgeTarget variant \"\{name}\"")
  }
}

///|
/// Request for `purge_product_trash`.
#derive(Eq, Debug)
pub(all) struct PurgeProductTrashRequest {
  workspace : WorkspaceRef
  target : PurgeTarget
}

///|
pub impl ToJson for PurgeProductTrashRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "target": self.target.to_json(),
  })
}

///|
pub impl @json.FromJson for PurgeProductTrashRequest with fn from_json(
  json,
  path,
) {
  {
    workspace: required_field(json, path, "workspace"),
    target: required_field(json, path, "target"),
  }
}

///|
/// Read-only archived `Product`, `Product Suite`, or `Component` record
/// preserved in Git via `archived: true`.
#derive(Eq, Debug)
pub(all) struct ArchivedProductResource {
  kind : ProductResourceKind
  title : String
  description : String
  bundle_label : String
  document_path : String
  access : SourceAccess
  document_fingerprint : String
  version : String?
  versioning_strategy : VersioningStrategy?
  lifecycle : ProductLifecycle?
  owner : String?
  component_kind : String?
  archived_at : String?
  archived_note : String?
  suite : ProductRef?
  member_products : ReadOnlyArray[ProductRef]
  attributes : ReadOnlyArray[ResourceAttribute]
  charter : CharterStatus
  requirements : ReadOnlyArray[ProductRequirementDoc]
  connections : ReadOnlyArray[ResourceConnection]
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : DeclaredType?
}

///|
/// Total order on `ArchivedProductResource`: by title, `bundle_label`, then
/// `document_path`.
pub fn ArchivedProductResource::compare(
  self : ArchivedProductResource,
  other : ArchivedProductResource,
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
pub impl ToJson for ArchivedProductResource with fn to_json(self) {
  let obj : Map[String, Json] = {
    "kind": self.kind.to_json(),
    "title": Json::string(self.title),
    "description": Json::string(self.description),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "access": self.access.to_json(),
    "document_fingerprint": Json::string(self.document_fingerprint),
    "member_products": Json::array(
      self.member_products.iter().map(p => p.to_json()).collect(),
    ),
    "attributes": Json::array(
      self.attributes.iter().map(a => a.to_json()).collect(),
    ),
    "charter": self.charter.to_json(),
    "requirements": Json::array(
      self.requirements.iter().map(r => r.to_json()).collect(),
    ),
    "connections": Json::array(
      self.connections.iter().map(c => c.to_json()).collect(),
    ),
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
  if self.owner is Some(v) {
    obj["owner"] = Json::string(v)
  }
  if self.component_kind is Some(v) {
    obj["component_kind"] = Json::string(v)
  }
  if self.archived_at is Some(v) {
    obj["archived_at"] = Json::string(v)
  }
  if self.archived_note is Some(v) {
    obj["archived_note"] = Json::string(v)
  }
  if self.suite is Some(s) {
    obj["suite"] = s.to_json()
  }
  if self.declared_type is Some(v) {
    obj["declared_type"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ArchivedProductResource with fn from_json(
  json,
  path,
) {
  let member_products : Array[ProductRef] = optional_field(
    json, path, "member_products",
  ).unwrap_or([])
  let attributes : Array[ResourceAttribute] = optional_field(
    json, path, "attributes",
  ).unwrap_or([])
  let requirements : Array[ProductRequirementDoc] = optional_field(
    json, path, "requirements",
  ).unwrap_or([])
  let connections : Array[ResourceConnection] = optional_field(
    json, path, "connections",
  ).unwrap_or([])
  {
    kind: required_field(json, path, "kind"),
    title: required_field(json, path, "title"),
    description: required_field(json, path, "description"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    access: required_field(json, path, "access"),
    document_fingerprint: required_field(json, path, "document_fingerprint"),
    version: optional_field(json, path, "version"),
    versioning_strategy: optional_field(json, path, "versioning_strategy"),
    lifecycle: optional_field(json, path, "lifecycle"),
    owner: optional_field(json, path, "owner"),
    component_kind: optional_field(json, path, "component_kind"),
    archived_at: optional_field(json, path, "archived_at"),
    archived_note: optional_field(json, path, "archived_note"),
    suite: optional_field(json, path, "suite"),
    member_products: ReadOnlyArray::from_array(member_products),
    attributes: ReadOnlyArray::from_array(attributes),
    charter: required_field(json, path, "charter"),
    requirements: ReadOnlyArray::from_array(requirements),
    connections: ReadOnlyArray::from_array(connections),
    declared_type: optional_field(json, path, "declared_type"),
  }
}

///|
/// One original file captured inside a Recycle Bin entry.
#derive(Eq, Debug)
pub(all) struct TrashedFileRecord {
  original_path : String
  fingerprint : String
}

///|
pub impl ToJson for TrashedFileRecord with fn to_json(self) {
  Json::object({
    "original_path": Json::string(self.original_path),
    "fingerprint": Json::string(self.fingerprint),
  })
}

///|
pub impl @json.FromJson for TrashedFileRecord with fn from_json(json, path) {
  {
    original_path: required_field(json, path, "original_path"),
    fingerprint: required_field(json, path, "fingerprint"),
  }
}

///|
/// One restorable entry staged in `.mission-control/trash/manifest.json`.
#derive(Eq, Debug)
pub(all) struct TrashedProductEntry {
  id : String
  kind : ProductResourceKind
  title : String
  bundle_label : String
  document_path : String
  was_archived : Bool
  trashed_at : String
  files : ReadOnlyArray[TrashedFileRecord]
}

///|
/// Total order on `TrashedProductEntry`: newest `trashed_at` first, then
/// `id` descending.
pub fn TrashedProductEntry::compare(
  self : TrashedProductEntry,
  other : TrashedProductEntry,
) -> Int32 {
  let c1 = compare_code_points(other.trashed_at, self.trashed_at)
  if c1 != 0 {
    return c1
  }
  compare_code_points(other.id, self.id)
}

///|
pub impl ToJson for TrashedProductEntry with fn to_json(self) {
  Json::object({
    "id": Json::string(self.id),
    "kind": self.kind.to_json(),
    "title": Json::string(self.title),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "was_archived": Json::boolean(self.was_archived),
    "trashed_at": Json::string(self.trashed_at),
    "files": Json::array(self.files.iter().map(f => f.to_json()).collect()),
  })
}

///|
pub impl @json.FromJson for TrashedProductEntry with fn from_json(json, path) {
  let files : Array[TrashedFileRecord] = required_field(json, path, "files")
  {
    id: required_field(json, path, "id"),
    kind: required_field(json, path, "kind"),
    title: required_field(json, path, "title"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    was_archived: required_field(json, path, "was_archived"),
    trashed_at: required_field(json, path, "trashed_at"),
    files: ReadOnlyArray::from_array(files),
  }
}

///|
/// Typed refusal codes returned by product authoring and lifecycle mutations.
#derive(Eq, Debug)
pub(all) enum ProductMutationRefusalCode {
  ReadOnlySource
  PathEscapesWorkspace
  InvalidPath
  AlreadyExists
  NotFound
  InvalidUtf8Encoding
  ReservedAttributeKey
  BundleIndexMissingVersion
  BundleDiscoveryDisabled
  RestorePathCollision
  TrashIntegrityError
  TrashSetChanged
  LockUnavailable
}

///|
/// Constructor wire name of a `ProductMutationRefusalCode`.
pub fn ProductMutationRefusalCode::wire_name(
  self : ProductMutationRefusalCode,
) -> String {
  match self {
    ReadOnlySource => "ReadOnlySource"
    PathEscapesWorkspace => "PathEscapesWorkspace"
    InvalidPath => "InvalidPath"
    AlreadyExists => "AlreadyExists"
    NotFound => "NotFound"
    InvalidUtf8Encoding => "InvalidUtf8Encoding"
    ReservedAttributeKey => "ReservedAttributeKey"
    BundleIndexMissingVersion => "BundleIndexMissingVersion"
    BundleDiscoveryDisabled => "BundleDiscoveryDisabled"
    RestorePathCollision => "RestorePathCollision"
    TrashIntegrityError => "TrashIntegrityError"
    TrashSetChanged => "TrashSetChanged"
    LockUnavailable => "LockUnavailable"
  }
}

///|
pub impl ToJson for ProductMutationRefusalCode with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ProductMutationRefusalCode with fn from_json(
  json,
  path,
) {
  case_of_name(
    json,
    path,
    [
      ReadOnlySource,
      PathEscapesWorkspace,
      InvalidPath,
      AlreadyExists,
      NotFound,
      InvalidUtf8Encoding,
      ReservedAttributeKey,
      BundleIndexMissingVersion,
      BundleDiscoveryDisabled,
      RestorePathCollision,
      TrashIntegrityError,
      TrashSetChanged,
      LockUnavailable,
    ],
    ProductMutationRefusalCode::wire_name,
  )
}

///|
/// Reply returned by `save_product_resource`, `archive_product_resource`,
/// `restore_product_resource`, `bin_product_resource`, and `purge_product_trash`.
#derive(Eq, Debug)
pub(all) enum ProductMutationReply {
  Applied(
    report~ : ProductsReport,
    written_files~ : ReadOnlyArray[String],
    selected_bundle~ : String?,
    selected_path~ : String?,
  )
  BlockedByActiveChildren(children~ : ReadOnlyArray[ChildTargetSnapshot])
  ChildSetChanged(current_children~ : ReadOnlyArray[ChildTargetSnapshot])
  FingerprintConflict(current_fingerprint~ : String, message~ : String)
  Refused(code~ : ProductMutationRefusalCode, message~ : String)
}

///|
pub impl ToJson for ProductMutationReply with fn to_json(self) {
  match self {
    Applied(report~, written_files~, selected_bundle~, selected_path~) => {
      let obj : Map[String, Json] = {
        "report": report.to_json(),
        "written_files": Json::array(
          written_files.iter().map(s => Json::string(s)).collect(),
        ),
      }
      if selected_bundle is Some(b) {
        obj["selected_bundle"] = Json::string(b)
      }
      if selected_path is Some(p) {
        obj["selected_path"] = Json::string(p)
      }
      Json::object({ "Applied": Json::object(obj) })
    }
    BlockedByActiveChildren(children~) =>
      Json::object({
        "BlockedByActiveChildren": Json::object({
          "children": Json::array(
            children.iter().map(c => c.to_json()).collect(),
          ),
        }),
      })
    ChildSetChanged(current_children~) =>
      Json::object({
        "ChildSetChanged": Json::object({
          "current_children": Json::array(
            current_children.iter().map(c => c.to_json()).collect(),
          ),
        }),
      })
    FingerprintConflict(current_fingerprint~, message~) =>
      Json::object({
        "FingerprintConflict": Json::object({
          "current_fingerprint": Json::string(current_fingerprint),
          "message": Json::string(message),
        }),
      })
    Refused(code~, message~) =>
      Json::object({
        "Refused": Json::object({
          "code": code.to_json(),
          "message": Json::string(message),
        }),
      })
  }
}

///|
pub impl @json.FromJson for ProductMutationReply with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected a single-key object for ProductMutationReply")
  }
  let (name, payload, at) = single_case(cases, path, "ProductMutationReply")
  match name {
    "Applied" => {
      let written_files : Array[String] = required_field(
        payload, at, "written_files",
      )
      Applied(
        report=required_field(payload, at, "report"),
        written_files=ReadOnlyArray::from_array(written_files),
        selected_bundle=optional_field(payload, at, "selected_bundle"),
        selected_path=optional_field(payload, at, "selected_path"),
      )
    }
    "BlockedByActiveChildren" => {
      let children : Array[ChildTargetSnapshot] = required_field(
        payload, at, "children",
      )
      BlockedByActiveChildren(children=ReadOnlyArray::from_array(children))
    }
    "ChildSetChanged" => {
      let children : Array[ChildTargetSnapshot] = required_field(
        payload, at, "current_children",
      )
      ChildSetChanged(current_children=ReadOnlyArray::from_array(children))
    }
    "FingerprintConflict" =>
      FingerprintConflict(
        current_fingerprint=required_field(payload, at, "current_fingerprint"),
        message=required_field(payload, at, "message"),
      )
    "Refused" =>
      Refused(
        code=required_field(payload, at, "code"),
        message=required_field(payload, at, "message"),
      )
    _ => raise at.error("unknown ProductMutationReply variant \"\{name}\"")
  }
}

///|
pub extend ProductResourceKind with Eq::{not_equal, equal}

///|
pub extend ProductResourceKind with @debug.Debug::{to_repr}

///|
pub extend ProductResourceKind with ToJson::{to_json}

///|
pub extend ProductResourceKind with @json.FromJson::{from_json}

///|
pub extend ChildTargetSnapshot with Eq::{not_equal, equal}

///|
pub extend ChildTargetSnapshot with @debug.Debug::{to_repr}

///|
pub extend ChildTargetSnapshot with ToJson::{to_json}

///|
pub extend ChildTargetSnapshot with @json.FromJson::{from_json}

///|
pub extend ChildLifecyclePolicy with Eq::{not_equal, equal}

///|
pub extend ChildLifecyclePolicy with @debug.Debug::{to_repr}

///|
pub extend ChildLifecyclePolicy with ToJson::{to_json}

///|
pub extend ChildLifecyclePolicy with @json.FromJson::{from_json}

///|
pub extend CharterDraft with Eq::{not_equal, equal}

///|
pub extend CharterDraft with @debug.Debug::{to_repr}

///|
pub extend CharterDraft with ToJson::{to_json}

///|
pub extend CharterDraft with @json.FromJson::{from_json}

///|
pub extend RequirementDraft with Eq::{not_equal, equal}

///|
pub extend RequirementDraft with @debug.Debug::{to_repr}

///|
pub extend RequirementDraft with ToJson::{to_json}

///|
pub extend RequirementDraft with @json.FromJson::{from_json}

///|
pub extend ConnectionDraftTarget with Eq::{not_equal, equal}

///|
pub extend ConnectionDraftTarget with @debug.Debug::{to_repr}

///|
pub extend ConnectionDraftTarget with ToJson::{to_json}

///|
pub extend ConnectionDraftTarget with @json.FromJson::{from_json}

///|
pub extend ConnectionDraft with Eq::{not_equal, equal}

///|
pub extend ConnectionDraft with @debug.Debug::{to_repr}

///|
pub extend ConnectionDraft with ToJson::{to_json}

///|
pub extend ConnectionDraft with @json.FromJson::{from_json}

///|
pub extend CreateProductDraft with Eq::{not_equal, equal}

///|
pub extend CreateProductDraft with @debug.Debug::{to_repr}

///|
pub extend CreateProductDraft with ToJson::{to_json}

///|
pub extend CreateProductDraft with @json.FromJson::{from_json}

///|
pub extend UpdateProductPatch with Eq::{not_equal, equal}

///|
pub extend UpdateProductPatch with @debug.Debug::{to_repr}

///|
pub extend UpdateProductPatch with ToJson::{to_json}

///|
pub extend UpdateProductPatch with @json.FromJson::{from_json}

///|
pub extend ProductSaveMode with Eq::{not_equal, equal}

///|
pub extend ProductSaveMode with @debug.Debug::{to_repr}

///|
pub extend ProductSaveMode with ToJson::{to_json}

///|
pub extend ProductSaveMode with @json.FromJson::{from_json}

///|
pub extend PreviewProductDraftRequest with Eq::{not_equal, equal}

///|
pub extend PreviewProductDraftRequest with @debug.Debug::{to_repr}

///|
pub extend PreviewProductDraftRequest with ToJson::{to_json}

///|
pub extend PreviewProductDraftRequest with @json.FromJson::{from_json}

///|
pub extend ProductDraftPreview with Eq::{not_equal, equal}

///|
pub extend ProductDraftPreview with @debug.Debug::{to_repr}

///|
pub extend ProductDraftPreview with ToJson::{to_json}

///|
pub extend ProductDraftPreview with @json.FromJson::{from_json}

///|
pub extend SaveProductResourceRequest with Eq::{not_equal, equal}

///|
pub extend SaveProductResourceRequest with @debug.Debug::{to_repr}

///|
pub extend SaveProductResourceRequest with ToJson::{to_json}

///|
pub extend SaveProductResourceRequest with @json.FromJson::{from_json}

///|
pub extend ArchiveProductResourceRequest with Eq::{not_equal, equal}

///|
pub extend ArchiveProductResourceRequest with @debug.Debug::{to_repr}

///|
pub extend ArchiveProductResourceRequest with ToJson::{to_json}

///|
pub extend ArchiveProductResourceRequest with @json.FromJson::{from_json}

///|
pub extend RestoreTarget with Eq::{not_equal, equal}

///|
pub extend RestoreTarget with @debug.Debug::{to_repr}

///|
pub extend RestoreTarget with ToJson::{to_json}

///|
pub extend RestoreTarget with @json.FromJson::{from_json}

///|
pub extend RestoreProductResourceRequest with Eq::{not_equal, equal}

///|
pub extend RestoreProductResourceRequest with @debug.Debug::{to_repr}

///|
pub extend RestoreProductResourceRequest with ToJson::{to_json}

///|
pub extend RestoreProductResourceRequest with @json.FromJson::{from_json}

///|
pub extend BinProductResourceRequest with Eq::{not_equal, equal}

///|
pub extend BinProductResourceRequest with @debug.Debug::{to_repr}

///|
pub extend BinProductResourceRequest with ToJson::{to_json}

///|
pub extend BinProductResourceRequest with @json.FromJson::{from_json}

///|
pub extend PurgeTarget with Eq::{not_equal, equal}

///|
pub extend PurgeTarget with @debug.Debug::{to_repr}

///|
pub extend PurgeTarget with ToJson::{to_json}

///|
pub extend PurgeTarget with @json.FromJson::{from_json}

///|
pub extend PurgeProductTrashRequest with Eq::{not_equal, equal}

///|
pub extend PurgeProductTrashRequest with @debug.Debug::{to_repr}

///|
pub extend PurgeProductTrashRequest with ToJson::{to_json}

///|
pub extend PurgeProductTrashRequest with @json.FromJson::{from_json}

///|
pub extend ArchivedProductResource with Eq::{not_equal, equal}

///|
pub extend ArchivedProductResource with @debug.Debug::{to_repr}

///|
pub extend ArchivedProductResource with ToJson::{to_json}

///|
pub extend ArchivedProductResource with @json.FromJson::{from_json}

///|
pub extend TrashedFileRecord with Eq::{not_equal, equal}

///|
pub extend TrashedFileRecord with @debug.Debug::{to_repr}

///|
pub extend TrashedFileRecord with ToJson::{to_json}

///|
pub extend TrashedFileRecord with @json.FromJson::{from_json}

///|
pub extend TrashedProductEntry with Eq::{not_equal, equal}

///|
pub extend TrashedProductEntry with @debug.Debug::{to_repr}

///|
pub extend TrashedProductEntry with ToJson::{to_json}

///|
pub extend TrashedProductEntry with @json.FromJson::{from_json}

///|
pub extend ProductMutationRefusalCode with Eq::{not_equal, equal}

///|
pub extend ProductMutationRefusalCode with @debug.Debug::{to_repr}

///|
pub extend ProductMutationRefusalCode with ToJson::{to_json}

///|
pub extend ProductMutationRefusalCode with @json.FromJson::{from_json}

///|
pub extend ProductMutationReply with Eq::{not_equal, equal}

///|
pub extend ProductMutationReply with @debug.Debug::{to_repr}

///|
pub extend ProductMutationReply with ToJson::{to_json}

///|
pub extend ProductMutationReply with @json.FromJson::{from_json}
