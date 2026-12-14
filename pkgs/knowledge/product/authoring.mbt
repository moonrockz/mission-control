// Pure lossless product document builders, portable PathRef computation,
// reserved custom-attribute validation, and sparse patchers (design OKF-PROD-1).

///|
/// Raised when a product authoring or patching input violates OKF/ProductProfile
/// invariants.
#derive(Eq, Debug)
pub(all) suberror ProductAuthoringError {
  BlankTitle
  ReservedAttributeKey(String)
  InvalidAttributeKey(String)
  DuplicateAttributeKey(String)
  InvalidArchiveDate(String)
  InvalidRequirementDate(String)
  EditFailed(@edit.EditError)
}

///|
/// Declared product resource kind for authoring.
#derive(Eq, Debug)
pub(all) enum ProductAuthoringKind {
  Product
  ProductSuite
  Component
}

///|
/// Canonical OKF `type:` scalar for a `ProductAuthoringKind`.
pub fn ProductAuthoringKind::okf_type(self : ProductAuthoringKind) -> String {
  match self {
    Product => "Product"
    ProductSuite => "Product Suite"
    Component => "Component"
  }
}

///|
/// Charter content specification for product authoring and patching.
#derive(Eq, Debug)
pub(all) enum CharterSpec {
  Inline(
    preamble~ : String,
    why_it_exists~ : String?,
    who_it_serves~ : String?,
    what_it_does_not_do~ : String?,
  )
  Linked(path~ : String)
}

///|
/// Structured outgoing connection entry written under `connections:`.
#derive(Eq, Debug)
pub(all) struct ConnectionSpec {
  target : String
  relation : String
  protocol : String?
  description : String?
}

///|
/// Custom open frontmatter attribute key/value pair.
#derive(Eq, Debug)
pub(all) struct AttributeSpec {
  key : String
  value : String
}

///|
/// Three-state sparse field patch: leave untouched, replace, or remove.
#derive(Eq, Debug)
pub(all) enum FieldPatch[T] {
  Keep
  Set(T)
  Clear
}

///|
/// Full specification for creating a new `Product`, `Product Suite`, or
/// `Component` OKF Markdown document.
#derive(Eq, Debug)
pub(all) struct CreateProductDocSpec {
  kind : ProductAuthoringKind
  title : String
  description : String?
  component_kind : String?
  version : String?
  versioning_strategy : String?
  lifecycle : String?
  owner : String?
  suite : String?
  member_products : ReadOnlyArray[String]
  parent_product : String?
  repositories : ReadOnlyArray[String]
  tags : ReadOnlyArray[String]
  charter : CharterSpec?
  requirements : ReadOnlyArray[String]
  connections : ReadOnlyArray[ConnectionSpec]
  depends_on : ReadOnlyArray[String]
  attributes : ReadOnlyArray[AttributeSpec]
}

///|
/// Sparse lossless patch applied to an existing `Product`, `Product Suite`, or
/// `Component` document. Fields left `Keep` and untouched custom attributes
/// stay byte-for-byte unchanged.
#derive(Eq, Debug)
pub(all) struct ProductDocPatch {
  title : FieldPatch[String]
  description : FieldPatch[String]
  component_kind : FieldPatch[String]
  version : FieldPatch[String]
  versioning_strategy : FieldPatch[String]
  lifecycle : FieldPatch[String]
  owner : FieldPatch[String]
  suite : FieldPatch[String]
  member_products : FieldPatch[ReadOnlyArray[String]]
  parent_product : FieldPatch[String]
  repositories : FieldPatch[ReadOnlyArray[String]]
  tags : FieldPatch[ReadOnlyArray[String]]
  charter : FieldPatch[CharterSpec]
  requirements : FieldPatch[ReadOnlyArray[String]]
  connections : FieldPatch[ReadOnlyArray[ConnectionSpec]]
  depends_on : FieldPatch[ReadOnlyArray[String]]
  attributes_upsert : ReadOnlyArray[AttributeSpec]
  attributes_remove : ReadOnlyArray[String]
}

///|
/// Returns a no-op `ProductDocPatch` with every field set to `Keep`.
pub fn ProductDocPatch::empty() -> ProductDocPatch {
  {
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
fn field_key_const(name : String) -> @okf.FieldKey {
  @okf.FieldKey(name) catch {
    _ => abort("\{name} is a valid OKF field key")
  }
}

///|
/// True when `key` collides case-insensitively with any built-in OKF concept,
/// bundle, or `ProductProfile` vocabulary key.
pub fn is_reserved_product_attribute_key(key : String) -> Bool {
  let lower = key.trim().to_owned().to_lower()
  if lower.is_empty() {
    return true
  }
  for k in @okf.okf_concept_keys {
    if k.to_lower() == lower {
      return true
    }
  }
  for k in @okf.okf_bundle_keys {
    if k.to_lower() == lower {
      return true
    }
  }
  let profile : &@knowledge.Profile = ProductProfile()
  let vocab = profile.vocabulary() catch { _ => [] }
  for entry in vocab {
    if entry.key.to_string().to_lower() == lower {
      return true
    }
  }
  false
}

///|
/// Parses and validates a custom attribute key, rejecting invalid OKF field
/// keys and case-insensitive collisions with reserved OKF / `ProductProfile`
/// vocabulary keys.
pub fn validate_custom_attribute_key(
  raw : String,
) -> @okf.FieldKey raise ProductAuthoringError {
  let trimmed = raw.trim().to_owned()
  let fk = @okf.FieldKey(trimmed) catch { _ => raise InvalidAttributeKey(raw) }
  if is_reserved_product_attribute_key(trimmed) {
    raise ReservedAttributeKey(trimmed)
  }
  fk
}

///|
fn clean_bundle_dir_segments(bundle_label : String) -> Array[String] {
  let trimmed = bundle_label.trim().to_owned().replace_all(old="\\", new="/")
  if trimmed.is_empty() || trimmed == "." {
    return []
  }
  let out : Array[String] = []
  for seg in trimmed.split("/") {
    let s = seg.to_owned()
    if !s.is_empty() && s != "." {
      out.push(s)
    }
  }
  out
}

///|
fn clean_doc_segments(doc_path : String) -> Array[String] {
  let trimmed = doc_path.trim().to_owned().replace_all(old="\\", new="/")
  let out : Array[String] = []
  for seg in trimmed.split("/") {
    let s = seg.to_owned()
    if !s.is_empty() && s != "." {
      out.push(s)
    }
  }
  out
}

///|
/// Computes a portable `PathRef` link from `(source_bundle, source_doc_path)`
/// to `(target_bundle, target_doc_path)` within the same workspace.
///
/// - Normalizes root-level bundles (`"."`) to an empty directory prefix.
/// - Same bundle: emits a canonical bundle-root path (`/components/api.md`).
/// - Different workspace bundles: emits a normalized relative POSIX path
///   (`../../okf/product.md`), never synthetic bundle labels.
pub fn compute_portable_ref(
  source_bundle~ : String,
  source_doc_path~ : String,
  target_bundle~ : String,
  target_doc_path~ : String,
) -> String {
  let src_bundle = clean_bundle_dir_segments(source_bundle)
  let tgt_bundle = clean_bundle_dir_segments(target_bundle)
  let src_doc = clean_doc_segments(source_doc_path)
  let tgt_doc = clean_doc_segments(target_doc_path)
  if src_bundle == tgt_bundle {
    return "/" + tgt_doc.join("/")
  }
  let src_full = src_bundle + src_doc
  let src_dir = if src_full.length() > 0 {
    src_full[:src_full.length() - 1].to_owned()
  } else {
    []
  }
  let tgt_full = tgt_bundle + tgt_doc
  let mut common = 0
  let limit = if src_dir.length() < tgt_full.length() {
    src_dir.length()
  } else {
    tgt_full.length()
  }
  while common < limit && src_dir[common] == tgt_full[common] {
    common += 1
  }
  let parts : Array[String] = []
  for _ in common..<src_dir.length() {
    parts.push("..")
  }
  for i in common..<tgt_full.length() {
    parts.push(tgt_full[i])
  }
  if parts.is_empty() {
    "/" + tgt_doc.join("/")
  } else {
    parts.join("/")
  }
}

///|
/// Renders the Markdown body of an inline `## Charter` section from a clean
/// preamble plus optional recommended subsections (`### Why it exists`,
/// `### Who it serves`, `### What it does not do`).
pub fn render_inline_charter_body(
  preamble~ : String,
  why_it_exists~ : String?,
  who_it_serves~ : String?,
  what_it_does_not_do~ : String?,
) -> String {
  let blocks : Array[String] = []
  let p = preamble.trim().to_owned()
  if !p.is_empty() {
    blocks.push(p)
  }
  let push_sub = (heading : String, content : String?) => {
    match content {
      Some(raw) => {
        let t = raw.trim().to_owned()
        if !t.is_empty() {
          blocks.push("### \{heading}\n\n\{t}")
        }
      }
      None => ()
    }
  }
  push_sub("Why it exists", why_it_exists)
  push_sub("Who it serves", who_it_serves)
  push_sub("What it does not do", what_it_does_not_do)
  blocks.join("\n\n")
}

///|
fn connections_to_raw_yaml(
  conns : ReadOnlyArray[ConnectionSpec],
) -> @edit.RawYaml? raise ProductAuthoringError {
  if conns.is_empty() {
    return None
  }
  let entries : Array[ArrayView[(@okf.FieldKey, String)]] = []
  for c in conns {
    let target = c.target.trim().to_owned()
    if target.is_empty() {
      continue
    }
    let rel = c.relation.trim().to_owned()
    let rel_clean = if rel.is_empty() { "connects_to" } else { rel }
    let fields : Array[(@okf.FieldKey, String)] = [
      (field_key_const("target"), target),
      (field_key_const("relation"), rel_clean),
    ]
    if c.protocol is Some(raw_p) {
      let p = raw_p.trim().to_owned()
      if !p.is_empty() {
        fields.push((field_key_const("protocol"), p))
      }
    }
    if c.description is Some(raw_d) {
      let d = raw_d.trim().to_owned()
      if !d.is_empty() {
        fields.push((field_key_const("description"), d))
      }
    }
    entries.push(fields[:])
  }
  if entries.is_empty() {
    return None
  }
  let raw = @edit.RawYaml::mapping_list(entries[:]) catch {
    err => raise EditFailed(err)
  }
  Some(raw)
}

///|
fn non_empty_list(items : ReadOnlyArray[String]) -> Array[String] {
  let out : Array[String] = []
  for item in items {
    let t = item.trim().to_owned()
    if !t.is_empty() && !out.contains(t) {
      out.push(t)
    }
  }
  out
}

///|
fn push_scalar_opt(
  updates : Array[(@okf.FieldKey, @edit.RawYaml?)],
  key : String,
  value : String?,
) -> Unit {
  match value {
    Some(raw) => {
      let t = raw.trim().to_owned()
      if !t.is_empty() {
        updates.push((field_key_const(key), Some(@edit.RawYaml::scalar(t))))
      }
    }
    None => ()
  }
}

///|
fn push_scalar_patch(
  updates : Array[(@okf.FieldKey, @edit.RawYaml?)],
  key : String,
  patch : FieldPatch[String],
) -> Unit {
  match patch {
    Keep => ()
    Clear => updates.push((field_key_const(key), None))
    Set(raw) => {
      let t = raw.trim().to_owned()
      if t.is_empty() {
        updates.push((field_key_const(key), None))
      } else {
        updates.push((field_key_const(key), Some(@edit.RawYaml::scalar(t))))
      }
    }
  }
}

///|
fn push_list_patch(
  updates : Array[(@okf.FieldKey, @edit.RawYaml?)],
  key : String,
  patch : FieldPatch[ReadOnlyArray[String]],
) -> Unit {
  match patch {
    Keep => ()
    Clear => updates.push((field_key_const(key), None))
    Set(items) => {
      let clean = non_empty_list(items)
      if clean.is_empty() {
        updates.push((field_key_const(key), None))
      } else {
        updates.push(
          (field_key_const(key), Some(@edit.RawYaml::list(clean[:]))),
        )
      }
    }
  }
}

///|
fn validate_and_push_attributes(
  updates : Array[(@okf.FieldKey, @edit.RawYaml?)],
  attrs : ReadOnlyArray[AttributeSpec],
) -> Unit raise ProductAuthoringError {
  let seen : Array[String] = []
  for attr in attrs {
    let fk = validate_custom_attribute_key(attr.key)
    let lower = fk.to_string().to_lower()
    if seen.contains(lower) {
      raise DuplicateAttributeKey(fk.to_string())
    }
    seen.push(lower)
    updates.push((fk, Some(@edit.RawYaml::scalar(attr.value))))
  }
}

///|
/// Builds a new `Product`, `Product Suite`, or `Component` OKF Markdown
/// document with canonical frontmatter and optional inline `## Charter`.
pub fn new_product_document_text(
  spec : CreateProductDocSpec,
) -> String raise ProductAuthoringError {
  let title = spec.title.trim().to_owned()
  if title.is_empty() {
    raise BlankTitle
  }
  let updates : Array[(@okf.FieldKey, @edit.RawYaml?)] = [
    (field_key_const("type"), Some(@edit.RawYaml::scalar(spec.kind.okf_type()))),
    (field_key_const("title"), Some(@edit.RawYaml::scalar(title))),
  ]
  push_scalar_opt(updates, "description", spec.description)
  if spec.kind == Component {
    push_scalar_opt(updates, "kind", spec.component_kind)
  }
  push_scalar_opt(updates, "version", spec.version)
  push_scalar_opt(updates, "versioning_strategy", spec.versioning_strategy)
  push_scalar_opt(updates, "lifecycle", spec.lifecycle)
  push_scalar_opt(updates, "owner", spec.owner)
  if spec.kind == Product || spec.kind == ProductSuite {
    push_scalar_opt(updates, "suite", spec.suite)
  }
  if spec.kind == ProductSuite {
    let members = non_empty_list(spec.member_products)
    if !members.is_empty() {
      updates.push(
        (field_key_const("products"), Some(@edit.RawYaml::list(members[:]))),
      )
    }
  }
  if spec.kind == Component {
    push_scalar_opt(updates, "product", spec.parent_product)
  }
  let repos = non_empty_list(spec.repositories)
  if !repos.is_empty() {
    let raw = if repos.length() == 1 {
      @edit.RawYaml::scalar(repos[0])
    } else {
      @edit.RawYaml::list(repos[:])
    }
    updates.push((field_key_const("repository"), Some(raw)))
  }
  let tags = non_empty_list(spec.tags)
  if !tags.is_empty() {
    updates.push((field_key_const("tags"), Some(@edit.RawYaml::list(tags[:]))))
  }
  match spec.charter {
    Some(Linked(path~)) => push_scalar_opt(updates, "charter", Some(path))
    _ => ()
  }
  let reqs = non_empty_list(spec.requirements)
  if !reqs.is_empty() {
    updates.push(
      (field_key_const("requirements"), Some(@edit.RawYaml::list(reqs[:]))),
    )
  }
  let deps = non_empty_list(spec.depends_on)
  if !deps.is_empty() {
    updates.push(
      (field_key_const("depends_on"), Some(@edit.RawYaml::list(deps[:]))),
    )
  }
  match connections_to_raw_yaml(spec.connections) {
    Some(raw) => updates.push((field_key_const("connections"), Some(raw)))
    None => ()
  }
  validate_and_push_attributes(updates, spec.attributes)
  let body_buf = StringBuilder()
  body_buf.write_string("\n# \{title}\n")
  match spec.description {
    Some(raw_desc) => {
      let desc = raw_desc.trim().to_owned()
      if !desc.is_empty() {
        body_buf.write_string("\n\{desc}\n")
      }
    }
    None => ()
  }
  let base = body_buf.to_string()
  let with_fm = @edit.set_raw_keys(base, updates[:]) catch {
    err => raise EditFailed(err)
  }
  match spec.charter {
    Some(
      Inline(preamble~, why_it_exists~, who_it_serves~, what_it_does_not_do~),
    ) => {
      let ch_body = render_inline_charter_body(
        preamble~,
        why_it_exists~,
        who_it_serves~,
        what_it_does_not_do~,
      )
      let section = @edit.SectionName("Charter") catch {
        err => raise EditFailed(err)
      }
      let level = @edit.HeadingLevel(2) catch { err => raise EditFailed(err) }
      let res = @edit.upsert_section(with_fm.text, section, level, ch_body) catch {
        err => raise EditFailed(err)
      }
      res.text
    }
    _ => with_fm.text
  }
}

///|
/// Applies a sparse lossless `ProductDocPatch` to an existing OKF Markdown
/// document, preserving untouched frontmatter keys, YAML comments, line
/// endings, and custom Markdown sections outside `## Charter`.
pub fn patch_product_document(
  text : String,
  patch : ProductDocPatch,
) -> @edit.EditResult raise ProductAuthoringError {
  if patch.title is Set(raw_t) && raw_t.trim().is_empty() {
    raise BlankTitle
  }
  let updates : Array[(@okf.FieldKey, @edit.RawYaml?)] = []
  push_scalar_patch(updates, "title", patch.title)
  push_scalar_patch(updates, "description", patch.description)
  push_scalar_patch(updates, "kind", patch.component_kind)
  push_scalar_patch(updates, "version", patch.version)
  push_scalar_patch(updates, "versioning_strategy", patch.versioning_strategy)
  push_scalar_patch(updates, "lifecycle", patch.lifecycle)
  push_scalar_patch(updates, "owner", patch.owner)
  push_scalar_patch(updates, "suite", patch.suite)
  push_list_patch(updates, "products", patch.member_products)
  push_scalar_patch(updates, "product", patch.parent_product)
  match patch.repositories {
    Keep => ()
    Clear => updates.push((field_key_const("repository"), None))
    Set(items) => {
      let repos = non_empty_list(items)
      if repos.is_empty() {
        updates.push((field_key_const("repository"), None))
      } else if repos.length() == 1 {
        updates.push(
          (field_key_const("repository"), Some(@edit.RawYaml::scalar(repos[0]))),
        )
      } else {
        updates.push(
          (field_key_const("repository"), Some(@edit.RawYaml::list(repos[:]))),
        )
      }
    }
  }
  push_list_patch(updates, "tags", patch.tags)
  match patch.charter {
    Keep => ()
    Clear => updates.push((field_key_const("charter"), None))
    Set(Linked(path~)) => push_scalar_patch(updates, "charter", Set(path))
    Set(Inline(..)) => updates.push((field_key_const("charter"), None))
  }
  push_list_patch(updates, "requirements", patch.requirements)
  push_list_patch(updates, "depends_on", patch.depends_on)
  match patch.connections {
    Keep => ()
    Clear => updates.push((field_key_const("connections"), None))
    Set(conns) =>
      match connections_to_raw_yaml(conns) {
        Some(raw) => updates.push((field_key_const("connections"), Some(raw)))
        None => updates.push((field_key_const("connections"), None))
      }
  }
  for raw_key in patch.attributes_remove {
    let fk = validate_custom_attribute_key(raw_key)
    updates.push((fk, None))
  }
  validate_and_push_attributes(updates, patch.attributes_upsert)
  let after_fm = @edit.set_raw_keys(text, updates[:]) catch {
    err => raise EditFailed(err)
  }
  let final_text = match patch.charter {
    Set(Inline(preamble~, why_it_exists~, who_it_serves~, what_it_does_not_do~)) => {
      let ch_body = render_inline_charter_body(
        preamble~,
        why_it_exists~,
        who_it_serves~,
        what_it_does_not_do~,
      )
      let section = @edit.SectionName("Charter") catch {
        err => raise EditFailed(err)
      }
      let level = @edit.HeadingLevel(2) catch { err => raise EditFailed(err) }
      let res = @edit.upsert_section(after_fm.text, section, level, ch_body) catch {
        err => raise EditFailed(err)
      }
      res.text
    }
    Clear => {
      let section = @edit.SectionName("Charter") catch {
        err => raise EditFailed(err)
      }
      let level = @edit.HeadingLevel(2) catch { err => raise EditFailed(err) }
      let res = @edit.remove_section(after_fm.text, section, level) catch {
        err => raise EditFailed(err)
      }
      res.text
    }
    _ => after_fm.text
  }
  { text: final_text, changed: final_text != text, }
}

///|
/// Discriminated archive state transition for `patch_archive_state`, preventing
/// invalid combinations such as `archived=false` with `archived_at` metadata.
#derive(Eq, Debug)
pub(all) enum ArchiveTransition {
  Archive(archived_at~ : String?, archived_note~ : String?)
  Restore
}

///|
/// Losslessly archives (`Archive`) or restores (`Restore`, removing all three
/// archive keys) a product, suite, or component document in place.
pub fn patch_archive_state(
  text : String,
  transition : ArchiveTransition,
) -> @edit.EditResult raise ProductAuthoringError {
  let updates : Array[(@okf.FieldKey, @edit.RawYaml?)] = []
  match transition {
    Archive(archived_at~, archived_note~) => {
      updates.push(
        (field_key_const("archived"), Some(@edit.RawYaml::scalar("true"))),
      )
      match archived_at {
        Some(raw_date) => {
          let d = raw_date.trim().to_owned()
          if !d.is_empty() {
            if !is_valid_iso_date(d) {
              raise InvalidArchiveDate(d)
            }
            updates.push(
              (field_key_const("archived_at"), Some(@edit.RawYaml::scalar(d))),
            )
          }
        }
        None => ()
      }
      match archived_note {
        Some(raw_note) => {
          let n = raw_note.trim().to_owned()
          if !n.is_empty() {
            updates.push(
              (field_key_const("archived_note"), Some(@edit.RawYaml::scalar(n))),
            )
          } else {
            updates.push((field_key_const("archived_note"), None))
          }
        }
        None => ()
      }
    }
    Restore => {
      updates.push((field_key_const("archived"), None))
      updates.push((field_key_const("archived_at"), None))
      updates.push((field_key_const("archived_note"), None))
    }
  }
  @edit.set_raw_keys(text, updates[:]) catch {
    err => raise EditFailed(err)
  }
}

///|
/// Builds a minimal valid OKF v0.3 bundle root `index.md` for zero-bundle
/// bootstrapping.
pub fn new_bundle_index_text(
  title : String,
) -> String raise ProductAuthoringError {
  let clean = title.trim().to_owned()
  if clean.is_empty() {
    raise BlankTitle
  }
  let ver_raw = @edit.RawYaml("\"0.3\"") catch { err => raise EditFailed(err) }
  let res = @edit.set_raw_keys("\n# \{clean}\n", [
    (field_key_const("okf_version"), Some(ver_raw)),
    (field_key_const("title"), Some(@edit.RawYaml::scalar(clean))),
  ]) catch {
    err => raise EditFailed(err)
  }
  res.text
}

///|
/// Builds a standalone `type: Charter` OKF Markdown document.
pub fn new_charter_document_text(
  title : String,
  preamble~ : String,
  why_it_exists? : String,
  who_it_serves? : String,
  what_it_does_not_do? : String,
) -> String raise ProductAuthoringError {
  let clean = title.trim().to_owned()
  if clean.is_empty() {
    raise BlankTitle
  }
  let body = StringBuilder()
  body.write_string("\n# \{clean}\n")
  let p = preamble.trim().to_owned()
  if !p.is_empty() {
    body.write_string("\n\{p}\n")
  }
  let add_h2 = (h : String, content : String?) => {
    match content {
      Some(raw) => {
        let t = raw.trim().to_owned()
        if !t.is_empty() {
          body.write_string("\n## \{h}\n\n\{t}\n")
        }
      }
      None => ()
    }
  }
  add_h2("Why it exists", why_it_exists)
  add_h2("Who it serves", who_it_serves)
  add_h2("What it does not do", what_it_does_not_do)
  let res = @edit.set_raw_keys(body.to_string(), [
    (field_key_const("type"), Some(@edit.RawYaml::scalar("Charter"))),
    (field_key_const("title"), Some(@edit.RawYaml::scalar(clean))),
  ]) catch {
    err => raise EditFailed(err)
  }
  res.text
}

///|
/// Closed owner link for a scaffolded `type: Requirements` document.
#derive(Eq, Debug)
pub(all) enum RequirementOwner {
  ProductOwner(String)
  ComponentOwner(String)
}

///|
/// Builds a standalone `type: Requirements` OKF Markdown document.
pub fn new_requirements_document_text(
  title : String,
  version? : String,
  date? : String,
  status? : String,
  owner? : RequirementOwner,
) -> String raise ProductAuthoringError {
  let clean = title.trim().to_owned()
  if clean.is_empty() {
    raise BlankTitle
  }
  let updates : Array[(@okf.FieldKey, @edit.RawYaml?)] = [
    (field_key_const("type"), Some(@edit.RawYaml::scalar("Requirements"))),
    (field_key_const("title"), Some(@edit.RawYaml::scalar(clean))),
  ]
  push_scalar_opt(updates, "version", version)
  match date {
    Some(raw_d) => {
      let d = raw_d.trim().to_owned()
      if !d.is_empty() {
        if !is_valid_iso_date(d) {
          raise InvalidRequirementDate(d)
        }
        updates.push((field_key_const("date"), Some(@edit.RawYaml::scalar(d))))
      }
    }
    None => ()
  }
  push_scalar_opt(updates, "status", status)
  match owner {
    Some(ProductOwner(r)) if !r.trim().is_empty() =>
      updates.push(
        (
          field_key_const("product"),
          Some(@edit.RawYaml::scalar(r.trim().to_owned())),
        ),
      )
    Some(ComponentOwner(r)) if !r.trim().is_empty() =>
      updates.push(
        (
          field_key_const("component"),
          Some(@edit.RawYaml::scalar(r.trim().to_owned())),
        ),
      )
    _ => ()
  }
  let res = @edit.set_raw_keys("\n# \{clean}\n", updates[:]) catch {
    err => raise EditFailed(err)
  }
  res.text
}

///|
pub extend ArchiveTransition with Eq::{not_equal, equal}

///|
pub extend ArchiveTransition with @debug.Debug::{to_repr}

///|
pub extend RequirementOwner with Eq::{not_equal, equal}

///|
pub extend RequirementOwner with @debug.Debug::{to_repr}

///|
pub extend ProductAuthoringError with Eq::{not_equal, equal}

///|
pub extend ProductAuthoringError with @debug.Debug::{to_repr}

///|
pub extend ProductAuthoringKind with Eq::{not_equal, equal}

///|
pub extend ProductAuthoringKind with @debug.Debug::{to_repr}

///|
pub extend CharterSpec with Eq::{not_equal, equal}

///|
pub extend CharterSpec with @debug.Debug::{to_repr}

///|
pub extend ConnectionSpec with Eq::{not_equal, equal}

///|
pub extend ConnectionSpec with @debug.Debug::{to_repr}

///|
pub extend AttributeSpec with Eq::{not_equal, equal}

///|
pub extend AttributeSpec with @debug.Debug::{to_repr}

///|
pub extend CreateProductDocSpec with Eq::{not_equal, equal}

///|
pub extend CreateProductDocSpec with @debug.Debug::{to_repr}

///|
pub extend ProductDocPatch with Eq::{not_equal, equal}

///|
pub extend ProductDocPatch with @debug.Debug::{to_repr}
