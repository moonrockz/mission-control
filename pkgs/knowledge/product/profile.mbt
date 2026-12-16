// Built-in OKF `ProductProfile` (profile name `"product"`) and pure product
// vocabulary resolution helpers (design OKF-1).
//
// Both OKF validation and server product projection (`pkgs/server/core/products.mbt`)
// share the resolution functions in this package so containment, charter
// binding, portable `PathRef` resolution, versioning checks, and suite cycle
// detection behave identically everywhere.

///|
/// Recognized OKF concept types in the `product` profile.
#derive(Eq, Debug)
pub(all) enum ProductDocType {
  Product
  ProductSuite
  Component
  Charter
  Requirements
  Capability
}

///|
/// The built-in type that a built-in class of the vocabulary gives a document,
/// if any.
pub fn ProductDocType::of_class(iri : String) -> ProductDocType? {
  match iri {
    "urn:mc:vocab#Product" => Some(Product)
    "urn:mc:vocab#ProductSuite" => Some(ProductSuite)
    "urn:mc:vocab#Component" => Some(Component)
    "urn:mc:vocab#Charter" => Some(Charter)
    "urn:mc:vocab#RequirementsDocument" => Some(Requirements)
    "urn:mc:vocab#Capability" => Some(Capability)
    _ => None
  }
}

///|
/// The names that the `type` of a document uses for a built-in type, without
/// regard to case.
pub fn ProductDocType::names() -> ReadOnlyArray[String] {
  [
    "Product", "Product Suite", "Component", "Charter", "Requirements", "Capability",
    "Product capability",
  ]
}

///|
/// Classifies a document's `type` metadata into a `ProductDocType`, if any.
/// With the declared types of a workspace, a document of a declared subtype
/// has the type of its built-in ancestor. A built-in name always is the
/// built-in type.
pub fn doc_type(
  doc : @okf.Document,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> ProductDocType? {
  guard doc.is_concept() else { return None }
  match doc.metadata().text("type") {
    Some(raw) =>
      match raw.trim().to_owned().to_lower() {
        "product" => Some(Product)
        "product suite" => Some(ProductSuite)
        "component" => Some(Component)
        "charter" => Some(Charter)
        "requirements" => Some(Requirements)
        "capability" | "product capability" => Some(Capability)
        _ =>
          types
          .resolve(raw)
          .bind(declared => ProductDocType::of_class(declared.ancestor()))
      }
    None => None
  }
}

///|
/// The declared type of a document that has the behavior of a built-in product
/// type. `None` for a document of a built-in type, and for a type that the
/// index cannot relate to one.
pub fn declared_type(
  doc : @okf.Document,
  types : @types.TypeIndex,
) -> @types.DeclaredType? {
  guard doc.is_concept() else { return None }
  guard doc.metadata().text("type") is Some(raw) else { return None }
  guard types.resolve(raw) is Some(declared) else { return None }
  if ProductDocType::of_class(declared.ancestor()) is Some(_) {
    Some(declared)
  } else {
    None
  }
}

///|
/// Declared availability state of a `type: Capability` document.
#derive(Eq, Debug)
pub(all) enum CapabilityAvailability {
  Available
  Proposed
  Custom(String)
}

///|
/// Parses a capability `availability` or `x-availability` text value.
pub fn CapabilityAvailability::of_text(
  text : String,
) -> CapabilityAvailability? {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  match trimmed.to_lower() {
    "available" | "active" => Some(Available)
    "proposed" | "planned" | "draft" => Some(Proposed)
    _ => Some(Custom(trimmed))
  }
}

///|
/// Human-readable short label for a `CapabilityAvailability`.
pub fn CapabilityAvailability::label(self : CapabilityAvailability) -> String {
  match self {
    Available => "available"
    Proposed => "proposed"
    Custom(text) => text
  }
}

///|
/// Reads a capability's availability via the trial field migration adapter:
/// canonical `availability` takes precedence over trial `x-availability`.
pub fn capability_availability(doc : @okf.Document) -> CapabilityAvailability? {
  let meta = doc.metadata()
  match meta.text("availability").bind(CapabilityAvailability::of_text) {
    Some(avail) => Some(avail)
    None => meta.text("x-availability").bind(CapabilityAvailability::of_text)
  }
}

///|
/// Reads a capability's contributing component path references via the trial
/// field migration adapter: canonical `components` takes precedence over
/// trial `x-components`.
pub fn capability_component_refs(doc : @okf.Document) -> ReadOnlyArray[String] {
  let meta = doc.metadata()
  let selected = match meta.get("components") {
    Some(val) => Some(val)
    None => meta.get("x-components")
  }
  match selected {
    Some(val) => {
      let out : Array[String] = []
      for raw in val.as_texts() {
        let trimmed = raw.trim().to_owned()
        if !trimmed.is_empty() && !out.contains(trimmed) {
          out.push(trimmed)
        }
      }
      ReadOnlyArray::from_array(out)
    }
    None => []
  }
}

///|
/// Reads declared source implementation paths via the trial field migration
/// adapter: canonical `source_paths` takes precedence over trial `x-source`.
/// Never reads OKF provenance `sources`.
pub fn declared_source_paths(doc : @okf.Document) -> ReadOnlyArray[String] {
  let meta = doc.metadata()
  let selected = match meta.get("source_paths") {
    Some(val) => Some(val)
    None => meta.get("x-source")
  }
  match selected {
    Some(val) => {
      let out : Array[String] = []
      for raw in val.as_texts() {
        let trimmed = raw.trim().to_owned()
        if !trimmed.is_empty() && !out.contains(trimmed) {
          out.push(trimmed)
        }
      }
      ReadOnlyArray::from_array(out)
    }
    None => []
  }
}

///|
/// True when `doc` declares `archived: true` in frontmatter.
pub fn is_archived(doc : @okf.Document) -> Bool {
  match doc.metadata().text("archived") {
    Some(raw) => raw.trim().to_owned().to_lower() == "true"
    None => false
  }
}

///|
/// True when `kind` is `Product` or `ProductSuite`.
pub fn ProductDocType::is_product_like(self : ProductDocType) -> Bool {
  self is (Product | ProductSuite)
}

///|
/// True when `kind` can be a connection target (`Product`, `ProductSuite`, or
/// `Component`).
pub fn ProductDocType::is_connectable(self : ProductDocType) -> Bool {
  self is (Product | ProductSuite | Component)
}

///|
/// Parsed structured connection or `depends_on` link from a document's
/// frontmatter.
#derive(Eq, Debug)
pub(all) struct ParsedConnection {
  target : String
  relation : String
  protocol : String?
  description : String?
  from_depends_on : Bool
}

///|
/// Extracts all `depends_on` and structured `connections` entries from `doc`.
pub fn parse_connections(doc : @okf.Document) -> Array[ParsedConnection] {
  let out : Array[ParsedConnection] = []
  let meta = doc.metadata()
  match meta.get("depends_on") {
    Some(val) =>
      for raw in val.as_texts() {
        let target = raw.trim().to_owned()
        if target.length() > 0 {
          out.push({
            target,
            relation: "depends_on",
            protocol: None,
            description: None,
            from_depends_on: true,
          })
        }
      }
    None => ()
  }
  match meta.get("connections") {
    Some(val) =>
      for fields in val.as_mappings() {
        let target = match fields.get("target").bind(@okf.Value::as_text) {
          Some(t) => t.trim().to_owned()
          None => ""
        }
        let relation = match fields.get("relation").bind(@okf.Value::as_text) {
          Some(r) if r.trim().length() > 0 => r.trim().to_owned()
          _ => "connects_to"
        }
        let protocol = match fields.get("protocol").bind(@okf.Value::as_text) {
          Some(p) if p.trim().length() > 0 => Some(p.trim().to_owned())
          _ => None
        }
        let description = match
          fields.get("description").bind(@okf.Value::as_text) {
          Some(d) if d.trim().length() > 0 => Some(d.trim().to_owned())
          _ => None
        }
        out.push({
          target,
          relation,
          protocol,
          description,
          from_depends_on: false,
        })
      }
    None => ()
  }
  out
}

///|
/// Extracted charter content and optional recommended sub-sections.
/// `preamble` holds only the prose outside `Why it exists`, `Who it serves`,
/// and `What it does not do`; `body` holds the full extracted section text.
#derive(Eq, Debug)
pub(all) struct ExtractedCharter {
  title : String
  preamble : String
  body : String
  why_it_exists : String?
  who_it_serves : String?
  what_it_does_not_do : String?
}

///|
/// True when the charter has non-empty prose content.
pub fn ExtractedCharter::is_non_empty(self : ExtractedCharter) -> Bool {
  self.body.trim().length() > 0
}

///|
/// Parses an ATX Markdown heading line (`# Title`), returning `(level, title)`.
fn parse_atx_heading(line : String) -> (Int32, String)? {
  let trimmed = line.trim(chars=" \t").to_owned()
  let n = trimmed.length()
  if n == 0 || trimmed[0] != '#' {
    return None
  }
  let mut level = 0
  while level < n && level < 6 && trimmed[level] == '#' {
    level += 1
  }
  if level == 0 ||
    (level < n && trimmed[level] != ' ' && trimmed[level] != '\t') {
    return None
  }
  let mut rest = trimmed[level:].to_owned().trim(chars=" \t").to_owned()
  // Strip optional closing `#` sequence preceded by whitespace.
  while rest.has_suffix("#") {
    let without = rest[:rest.length() - 1].to_owned()
    if without.length() == 0 ||
      without[without.length() - 1] == ' ' ||
      without[without.length() - 1] == '\t' ||
      without[without.length() - 1] == '#' {
      rest = without.trim(chars=" \t").to_owned()
    } else {
      break
    }
  }
  Some((level, rest))
}

///|
fn normalize_heading_key(title : String) -> String {
  let mut s = title.trim().to_owned().to_lower()
  while s.has_suffix("?") || s.has_suffix(":") {
    s = s[:s.length() - 1].to_owned().trim().to_owned()
  }
  s
}

///|
fn extract_charter_from_lines(
  title : String,
  lines : Array[String],
  min_sub_level : Int32,
  skip_top_h1 : Bool,
) -> ExtractedCharter {
  let body_lines : Array[String] = []
  let preamble_lines : Array[String] = []
  let prose_lines : Array[String] = []
  let why_lines : Array[String] = []
  let who_lines : Array[String] = []
  let not_lines : Array[String] = []
  let mut current_sub : String? = None
  let mut seen_h1 = false
  for line in lines {
    match parse_atx_heading(line) {
      Some((level, heading_title)) => {
        if skip_top_h1 && level == 1 && !seen_h1 {
          seen_h1 = true
          continue
        }
        body_lines.push(line)
        if level >= min_sub_level {
          let key = normalize_heading_key(heading_title)
          if key == "why it exists" {
            current_sub = Some("why")
          } else if key == "who it serves" {
            current_sub = Some("who")
          } else if key == "what it does not do" {
            current_sub = Some("not")
          } else {
            current_sub = None
            preamble_lines.push(line)
          }
        } else {
          current_sub = None
          preamble_lines.push(line)
        }
      }
      None => {
        body_lines.push(line)
        let trimmed = line.trim().to_owned()
        if trimmed.length() > 0 {
          prose_lines.push(trimmed)
        }
        match current_sub {
          Some("why") => why_lines.push(line)
          Some("who") => who_lines.push(line)
          Some("not") => not_lines.push(line)
          _ => preamble_lines.push(line)
        }
      }
    }
  }
  let trim_opt = (ls : Array[String]) => {
    let text = ls.join("\n").trim().to_owned()
    if text.length() > 0 {
      Some(text)
    } else {
      None
    }
  }
  let body = if prose_lines.is_empty() {
    ""
  } else {
    body_lines.join("\n").trim().to_owned()
  }
  let preamble = preamble_lines.join("\n").trim().to_owned()
  {
    title,
    preamble,
    body,
    why_it_exists: trim_opt(why_lines),
    who_it_serves: trim_opt(who_lines),
    what_it_does_not_do: trim_opt(not_lines),
  }
}

///|
/// Extracts an inline `## Charter` section from `doc`, if one is present.
pub fn extract_inline_charter(doc : @okf.Document) -> ExtractedCharter? {
  let prose = doc.prose_lines()
  let mut found = false
  let section_lines : Array[String] = []
  for pair in prose {
    let line = pair.1
    if !found {
      match parse_atx_heading(line) {
        Some((2, heading_title)) if normalize_heading_key(heading_title) ==
          "charter" => found = true
        _ => ()
      }
    } else {
      match parse_atx_heading(line) {
        Some((level, _)) if level <= 2 => break
        _ => section_lines.push(line)
      }
    }
  }
  if !found {
    return None
  }
  Some(extract_charter_from_lines(doc.display_title(), section_lines, 3, false))
}

///|
/// Extracts charter content and recommended sub-sections from a standalone
/// `type: Charter` document.
pub fn extract_charter_doc(doc : @okf.Document) -> ExtractedCharter {
  let lines = doc.prose_lines().map(pair => pair.1)
  extract_charter_from_lines(doc.display_title(), lines, 2, true)
}

///|
/// Single-owner classification of one folder within a bundle.
#derive(Eq, Debug)
pub(all) enum FolderOwner {
  SingleProduct(@okf.DocKey)
  SingleComponent(@okf.DocKey)
  Ambiguous
  NoOwner
}

///|
/// Computes the owner classification of `dir` inside `bundle`.
/// Returns `Ambiguous` whenever a folder contains more than one owner document
/// (including a mixed Product + Component folder).
pub fn folder_owner_of(
  bundle : @okf.Bundle,
  dir : Array[String],
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> FolderOwner {
  let products : Array[@okf.DocKey] = []
  let components : Array[@okf.DocKey] = []
  for doc in bundle.concepts() {
    guard doc.path().directory() == dir && !is_archived(doc) else { continue }
    match doc_type(doc, types~) {
      Some(Product | ProductSuite) =>
        products.push(@okf.DocKey::of(bundle, doc))
      Some(Component) => components.push(@okf.DocKey::of(bundle, doc))
      _ => ()
    }
  }
  let total = products.length() + components.length()
  if total == 0 {
    NoOwner
  } else if total > 1 {
    Ambiguous
  } else if products.length() == 1 {
    SingleProduct(products[0])
  } else {
    SingleComponent(components[0])
  }
}

///|
/// Walks ancestor directories of `doc` (starting at `start_dir`) to find a
/// single enclosing `Product` or `ProductSuite` document. Stops and returns
/// `None` if an `Ambiguous` folder is encountered first.
pub fn resolve_enclosing_product(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> @okf.DocKey? {
  let self_key = @okf.DocKey::of(bundle, doc)
  let mut dir = doc.path().directory()
  while true {
    match folder_owner_of(bundle, dir, types~) {
      SingleProduct(key) if key != self_key => return Some(key)
      Ambiguous => return None
      _ => ()
    }
    if dir.is_empty() {
      break
    }
    dir = dir[:dir.length() - 1].to_owned()
  }
  None
}

///|
/// Walks ancestor directories of `doc` to find a single enclosing `Component`
/// document before reaching a `Product` or `Ambiguous` folder.
pub fn resolve_enclosing_component(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> @okf.DocKey? {
  let self_key = @okf.DocKey::of(bundle, doc)
  let mut dir = doc.path().directory()
  while true {
    match folder_owner_of(bundle, dir, types~) {
      SingleComponent(key) if key != self_key => return Some(key)
      SingleProduct(_) | Ambiguous => return None
      _ => ()
    }
    if dir.is_empty() {
      break
    }
    dir = dir[:dir.length() - 1].to_owned()
  }
  None
}

///|
/// Walks strict parent directories of a `Product` or `ProductSuite` document
/// to find an enclosing `ProductSuite`. Stops if the document's own folder or
/// an ancestor is `Ambiguous` or owned by a non-suite `Product`.
pub fn resolve_enclosing_suite(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> @okf.DocKey? {
  let self_key = @okf.DocKey::of(bundle, doc)
  let own_dir = doc.path().directory()
  if folder_owner_of(bundle, own_dir, types~) is Ambiguous {
    return None
  }
  if own_dir.is_empty() {
    return None
  }
  let mut dir = own_dir[:own_dir.length() - 1].to_owned()
  while true {
    match folder_owner_of(bundle, dir, types~) {
      SingleProduct(key) if key != self_key =>
        match bundle.document(key.path) {
          Some(owner_doc) if doc_type(owner_doc, types~) == Some(ProductSuite) =>
            return Some(key)
          _ => return None
        }
      Ambiguous => return None
      _ => ()
    }
    if dir.is_empty() {
      break
    }
    dir = dir[:dir.length() - 1].to_owned()
  }
  None
}

///|
fn has_external_scheme(raw : String) -> Bool {
  let lower = raw.to_lower()
  lower.has_prefix("http://") ||
  lower.has_prefix("https://") ||
  lower.has_prefix("mailto:") ||
  lower.has_prefix("file://") ||
  lower.has_prefix("urn:") ||
  lower.has_prefix("ftp://")
}

///|
/// Resolves a portable `PathRef` link from `doc` in `bundle` across `knowledge`.
/// Supports bundle-root paths (`/path.md`), relative paths (`../other.md`),
/// cross-bundle relative paths (`../platform/product.md`), and optional
/// `label:/path.md` references.
pub fn resolve_path_ref(
  knowledge : @okf.Knowledge,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  raw : String,
) -> (@okf.Bundle, @okf.Document)? {
  let trimmed = raw.trim().to_owned()
  if trimmed.length() == 0 || has_external_scheme(trimmed) {
    return None
  }
  // Optional explicit `label:/path.md` syntax.
  match trimmed.find(":/") {
    Some(idx) if idx > 0 => {
      let label_text = trimmed[:idx].to_owned()
      let path_text = trimmed[idx + 1:].to_owned()
      let parsed_label : @okf.BundleLabel? = Some(
        @okf.BundleLabel::BundleLabel(label_text),
      ) catch {
        _ => None
      }
      let parsed_path : @okf.BundlePath? = Some(
        @okf.BundlePath::BundlePath(path_text),
      ) catch {
        _ => None
      }
      match (parsed_label, parsed_path) {
        (Some(label), Some(bpath)) =>
          match knowledge.bundle(label) {
            Found(target_bundle) =>
              match target_bundle.document(bpath) {
                Some(target_doc) => return Some((target_bundle, target_doc))
                None => ()
              }
            _ => ()
          }
        _ => ()
      }
    }
    _ => ()
  }
  match @okf.resolve_field_path(bundle, doc, trimmed) {
    StoreTarget(path~, escapes=false, ..) =>
      match bundle.bundle_path_of(path).bind(rel => bundle.document(rel)) {
        Some(target_doc) => Some((bundle, target_doc))
        None => knowledge.document_at(path)
      }
    StoreTarget(path~, escapes=true, ..) => knowledge.document_at(path)
    _ => None
  }
}

///|
/// Outcome of resolving the charter of a `Product`, `ProductSuite`, or
/// `Component` document.
#derive(Eq, Debug)
pub(all) enum ResolvedCharter {
  Inline(ExtractedCharter)
  Linked(
    bundle_label~ : @okf.BundleLabel,
    document_path~ : @okf.BundlePath,
    charter~ : ExtractedCharter,
    explicit~ : Bool,
  )
  BrokenLink(target~ : String)
  EmptyInline
  EmptyLinked(
    bundle_label~ : @okf.BundleLabel,
    document_path~ : @okf.BundlePath,
    explicit~ : Bool,
  )
  Missing
}

///|
/// Resolves the charter of a `Product`, `ProductSuite`, or `Component` using
/// the precedence: explicit `charter` link > inline `## Charter` section >
/// sole sibling `type: Charter` document in a single-owner folder.
pub fn resolve_charter(
  knowledge : @okf.Knowledge,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> ResolvedCharter {
  // 1. Explicit `charter` frontmatter link.
  match doc.metadata().text("charter") {
    Some(raw) if raw.trim().length() > 0 => {
      let target = raw.trim().to_owned()
      match resolve_path_ref(knowledge, bundle, doc, target) {
        Some((target_bundle, target_doc)) if doc_type(target_doc, types~) ==
          Some(Charter) => {
          let extracted = extract_charter_doc(target_doc)
          if extracted.is_non_empty() {
            return Linked(
              bundle_label=target_bundle.label(),
              document_path=target_doc.path(),
              charter=extracted,
              explicit=true,
            )
          } else {
            return EmptyLinked(
              bundle_label=target_bundle.label(),
              document_path=target_doc.path(),
              explicit=true,
            )
          }
        }
        _ => return BrokenLink(target~)
      }
    }
    _ => ()
  }
  // 2. Inline `## Charter` heading section.
  match extract_inline_charter(doc) {
    Some(extracted) =>
      if extracted.is_non_empty() {
        return Inline(extracted)
      } else {
        return EmptyInline
      }
    None => ()
  }
  // 3. Sole sibling `type: Charter` document in a single-owner folder.
  let self_key = @okf.DocKey::of(bundle, doc)
  let dir = doc.path().directory()
  let is_sole_owner = match folder_owner_of(bundle, dir, types~) {
    SingleProduct(k) | SingleComponent(k) => k == self_key
    Ambiguous | NoOwner => false
  }
  if is_sole_owner {
    let siblings = bundle
      .concepts()
      .iter()
      .filter(d => {
        d.path().directory() == dir && doc_type(d, types~) == Some(Charter)
      })
      .collect()
    if siblings.length() == 1 {
      let charter_doc = siblings[0]
      let extracted = extract_charter_doc(charter_doc)
      if extracted.is_non_empty() {
        return Linked(
          bundle_label=bundle.label(),
          document_path=charter_doc.path(),
          charter=extracted,
          explicit=false,
        )
      } else {
        return EmptyLinked(
          bundle_label=bundle.label(),
          document_path=charter_doc.path(),
          explicit=false,
        )
      }
    }
  }
  Missing
}

///|
/// Resolves the owning product or suite of a `Component` document: explicit
/// `product` link first, else single enclosing product folder scope.
/// Returns `Ok(Some(key))` when resolved, `Ok(None)` when missing, or
/// `Err(target)` when an explicit `product` link is broken or wrong type.
pub fn resolve_component_product(
  knowledge : @okf.Knowledge,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> Result[@okf.DocKey?, String] {
  match doc.metadata().text("product") {
    Some(raw) if raw.trim().length() > 0 => {
      let target = raw.trim().to_owned()
      match resolve_path_ref(knowledge, bundle, doc, target) {
        Some((tb, td)) if !is_archived(td) &&
          doc_type(td, types~) is Some(Product | ProductSuite) =>
          Ok(Some(@okf.DocKey::of(tb, td)))
        _ => Err(target)
      }
    }
    _ => Ok(resolve_enclosing_product(bundle, doc, types~))
  }
}

///|
fn parse_ascii_digits(text : String, start : Int32, len : Int32) -> Int32? {
  if start < 0 || len <= 0 || start + len > text.length() {
    return None
  }
  let mut acc = 0
  for i in start..<(start + len) {
    let c = text[i]
    if c < '0' || c > '9' {
      return None
    }
    acc = acc * 10 + (c.to_int() - '0'.to_int())
  }
  Some(acc)
}

///|
fn is_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
fn days_in_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// True when `text` is a valid ISO date (`YYYY-MM-DD` or `YYYY-MM`).
pub fn is_valid_iso_date(text : String) -> Bool {
  let s = text.trim().to_owned()
  if s.length() == 7 {
    guard s[4] == '-' else { return false }
    match (parse_ascii_digits(s, 0, 4), parse_ascii_digits(s, 5, 2)) {
      (Some(_), Some(month)) => month >= 1 && month <= 12
      _ => false
    }
  } else if s.length() == 10 {
    guard s[4] == '-' && s[7] == '-' else { return false }
    match
      (
        parse_ascii_digits(s, 0, 4),
        parse_ascii_digits(s, 5, 2),
        parse_ascii_digits(s, 8, 2),
      ) {
      (Some(year), Some(month), Some(day)) =>
        month >= 1 &&
        month <= 12 &&
        day >= 1 &&
        day <= days_in_month(year, month)
      _ => false
    }
  } else {
    false
  }
}

///|
fn is_nonneg_int_no_leading_zero(part : String) -> Bool {
  if part.length() == 0 {
    return false
  }
  if part.length() > 1 && part[0] == '0' {
    return false
  }
  for i in 0..<part.length() {
    let c = part[i]
    if c < '0' || c > '9' {
      return false
    }
  }
  true
}

///|
fn is_ident_chars(part : String) -> Bool {
  if part.length() == 0 {
    return false
  }
  for i in 0..<part.length() {
    let c = part[i]
    let ok = (c >= '0' && c <= '9') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= 'a' && c <= 'z') ||
      c == '-'
    if !ok {
      return false
    }
  }
  true
}

///|
fn is_all_digits(part : String) -> Bool {
  if part.length() == 0 {
    return false
  }
  for i in 0..<part.length() {
    let c = part[i]
    if c < '0' || c > '9' {
      return false
    }
  }
  true
}

///|
/// True when `text` is a valid Semantic Versioning 2.0.0 string
/// (`MAJOR.MINOR.PATCH[-prerelease][+build]`).
pub fn is_valid_semver(text : String) -> Bool {
  let s = text.trim().to_owned()
  if s.length() == 0 {
    return false
  }
  let (without_build, build_opt) = match s.find("+") {
    Some(idx) => (s[:idx].to_owned(), Some(s[idx + 1:].to_owned()))
    None => (s, None)
  }
  match build_opt {
    Some(build) => {
      if build.length() == 0 {
        return false
      }
      for seg in build.split(".") {
        if !is_ident_chars(seg.to_owned()) {
          return false
        }
      }
    }
    None => ()
  }
  let (core, pre_opt) = match without_build.find("-") {
    Some(idx) =>
      (without_build[:idx].to_owned(), Some(without_build[idx + 1:].to_owned()))
    None => (without_build, None)
  }
  match pre_opt {
    Some(pre) => {
      if pre.length() == 0 {
        return false
      }
      for seg in pre.split(".") {
        let part = seg.to_owned()
        if !is_ident_chars(part) {
          return false
        }
        if is_all_digits(part) && part.length() > 1 && part[0] == '0' {
          return false
        }
      }
    }
    None => ()
  }
  let parts : Array[String] = core.split(".").map(p => p.to_owned()).collect()
  if parts.length() != 3 {
    return false
  }
  is_nonneg_int_no_leading_zero(parts[0]) &&
  is_nonneg_int_no_leading_zero(parts[1]) &&
  is_nonneg_int_no_leading_zero(parts[2])
}

///|
/// True when `text` is a valid Calendar Versioning string
/// (`YYYY.MM`, `YYYY.0M`, `YYYY.MM.PATCH`, with optional `-pre`/`+build`).
pub fn is_valid_calver(text : String) -> Bool {
  let s = text.trim().to_owned()
  if s.length() == 0 {
    return false
  }
  let without_build = match s.find("+") {
    Some(idx) => {
      let build = s[idx + 1:].to_owned()
      if build.length() == 0 {
        return false
      }
      for seg in build.split(".") {
        let part = seg.to_owned()
        if !is_ident_chars(part) {
          return false
        }
      }
      s[:idx].to_owned()
    }
    None => s
  }
  let core = match without_build.find("-") {
    Some(idx) => {
      let pre = without_build[idx + 1:].to_owned()
      if pre.length() == 0 {
        return false
      }
      for seg in pre.split(".") {
        let part = seg.to_owned()
        if !is_ident_chars(part) {
          return false
        }
      }
      without_build[:idx].to_owned()
    }
    None => without_build
  }
  let parts : Array[String] = core.split(".").map(p => p.to_owned()).collect()
  if parts.length() != 2 && parts.length() != 3 {
    return false
  }
  guard parts[0].length() == 4 &&
    parse_ascii_digits(parts[0], 0, 4) is Some(year) &&
    year >= 1900 else {
    return false
  }
  guard (parts[1].length() == 1 || parts[1].length() == 2) &&
    parse_ascii_digits(parts[1], 0, parts[1].length()) is Some(month) &&
    month >= 1 &&
    month <= 12 else {
    return false
  }
  if parts.length() == 3 {
    is_all_digits(parts[2])
  } else {
    true
  }
}

///|
/// True when `version` matches `strategy` (`semver`, `calver`, `date` /
/// `date-based`, or any custom strategy which accepts all non-empty versions).
pub fn version_matches_strategy(version : String, strategy : String) -> Bool {
  let v = version.trim().to_owned()
  if v.length() == 0 {
    return false
  }
  match strategy.trim().to_owned().to_lower() {
    "semver" => is_valid_semver(v)
    "calver" => is_valid_calver(v)
    "date" | "date-based" | "datebased" => is_valid_iso_date(v)
    _ => true
  }
}

///|
/// Detects all product/suite documents that participate in a suite membership
/// cycle (via `suite` upward links or `products` downward links).
pub fn detect_suite_cycles(
  knowledge : @okf.Knowledge,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> Map[@okf.DocKey, Bool] {
  // Build directed edge map `member -> suites` (following `suite` links and
  // reverse of `products` links). A cycle in membership exists iff there is a
  // directed cycle in this graph.
  let adj : Map[@okf.DocKey, Array[@okf.DocKey]] = Map([])
  let add_edge = (from : @okf.DocKey, to : @okf.DocKey) => {
    match adj.get(from) {
      Some(list) => if !list.contains(to) { list.push(to) }
      None => adj[from] = [to]
    }
  }
  for pair in knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) &&
      doc_type(doc, types~) is Some(Product | ProductSuite) else {
      continue
    }
    let key = @okf.DocKey::of(bundle, doc)
    match doc.metadata().text("suite") {
      Some(raw) if raw.trim().length() > 0 =>
        match resolve_path_ref(knowledge, bundle, doc, raw) {
          Some((tb, td)) if !is_archived(td) &&
            doc_type(td, types~) is Some(Product | ProductSuite) =>
            add_edge(key, @okf.DocKey::of(tb, td))
          _ => ()
        }
      _ => ()
    }
    match doc.metadata().get("products") {
      Some(val) =>
        for raw in val.as_texts() {
          match resolve_path_ref(knowledge, bundle, doc, raw) {
            Some((tb, td)) if !is_archived(td) &&
              doc_type(td, types~) is Some(Product | ProductSuite) =>
              add_edge(@okf.DocKey::of(tb, td), key)
            _ => ()
          }
        }
      None => ()
    }
  }
  // Check reachability from each node back to itself via BFS (bounded by node
  // count; guaranteed to terminate on any graph).
  let in_cycle : Map[@okf.DocKey, Bool] = Map([])
  for entry in adj {
    let start = entry.0
    let visited : Map[@okf.DocKey, Bool] = Map([])
    let queue : Array[@okf.DocKey] = []
    for next in entry.1 {
      queue.push(next)
    }
    let mut head = 0
    while head < queue.length() {
      let cur = queue[head]
      head += 1
      if cur == start {
        in_cycle[start] = true
        break
      }
      if visited.get(cur) is Some(true) {
        continue
      }
      visited[cur] = true
      match adj.get(cur) {
        Some(nexts) =>
          for n in nexts {
            if visited.get(n) is None {
              queue.push(n)
            }
          }
        None => ()
      }
    }
  }
  in_cycle
}

///|
/// Built-in OKF profile for products, product suites, components, charters,
/// versioned requirements, and product/component connections.
#derive(Eq, Debug)
pub struct ProductProfile {
  priv types : @types.TypeIndex
}

///|
/// Makes the profile. With the declared types of a workspace, the profile
/// applies its links and its rules also to the documents of declared subtypes.
pub fn ProductProfile::ProductProfile(
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> ProductProfile {
  { types, }
}

///|
pub impl @knowledge.Profile for ProductProfile with fn name(_) {
  "product"
}

///|
pub impl @knowledge.Profile for ProductProfile with fn vocabulary(_) {
  [
    @okf.KeyDefinition(
      @okf.FieldKey("lifecycle"),
      description="Lifecycle stage of a product, suite, or component.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("owner"),
      description="Owning team or person of a product, suite, or component.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("version"),
      description="Version label of a product, suite, component, or requirements document.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("versioning_strategy"),
      description="Versioning scheme such as semver, calver, date, or a custom label.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("charter"),
      description="Path link to a standalone Charter document.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("product"),
      description="Path link to the owning Product or Product Suite.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("products"),
      description="Path links to member Product or Product Suite documents.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("suite"),
      description="Path link to the parent Product Suite.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("component"),
      description="Path link to the owning Component.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("components"),
      description="Path links to contributing Component documents of a Capability.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("availability"),
      description="Availability state of a Capability such as available or proposed.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("source_paths"),
      description="Declared workspace source paths owned by a product or component.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("risk_policy"),
      description="Risk policy mapping categories to minimum assurance tiers and mandatory obligations.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("risk_classification"),
      description="Declared risk classification under a named risk policy scheme.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("kind"),
      description="Component kind such as service, library, cli, or ui.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("depends_on"),
      description="Path links to products or components that this resource depends on.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("connections"),
      description="Structured connections to other products or components.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("requirements"),
      description="Path links to Requirements documents.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("date"),
      description="ISO date (YYYY-MM-DD or YYYY-MM) of a Requirements document.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("repository"),
      description="Source repository URL or list of repository URLs.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("archived"),
      description="Boolean flag marking a product, suite, or component as an archived historical record.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("archived_at"),
      description="ISO date (YYYY-MM-DD or YYYY-MM) when the resource was archived.",
    ),
    @okf.KeyDefinition(
      @okf.FieldKey("archived_note"),
      description="Short note recording why the resource was archived.",
    ),
  ]
}

///|
/// The link of the graph for a path in a field of `doc`. A path in the bundle
/// gives a link only when the document exists, so a broken path gets the report
/// of the rule of its profile and not also `link-broken`. A path out of the
/// bundle always gives a link, and the graph connects it to a bundle beside
/// this one.
pub fn field_link(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  label : String,
  target : String,
) -> @okf.Link? {
  if target.is_empty() || has_external_scheme(target) {
    return None
  }
  match @okf.resolve_field_path(bundle, doc, target) {
    StoreTarget(path~, escapes=false, ..) =>
      if bundle.bundle_path_of(path).bind(rel => bundle.document(rel))
        is Some(_) {
        Some(@okf.Link(label, target))
      } else {
        None
      }
    StoreTarget(escapes=true, ..) => Some(@okf.Link(label, target))
    _ => None
  }
}

///|
pub impl @knowledge.Profile for ProductProfile with fn relations(
  self,
  bundle,
  doc,
) {
  let types = self.types
  guard doc_type(doc, types~) is Some(_) else { return [] }
  let out : Array[@okf.Link] = []
  let seen : Array[(String, String)] = []
  let push_ref = (label : String, raw : String) => {
    let target = raw.trim().to_owned()
    let pair = (label, target)
    if !seen.contains(pair) &&
      field_link(bundle, doc, label, target) is Some(link) {
      seen.push(pair)
      out.push(link)
    }
  }
  let meta = doc.metadata()
  for
    key in [
      "charter", "product", "products", "suite", "component", "depends_on", "requirements",
    ] {
    match meta.get(key) {
      Some(val) =>
        for raw in val.as_texts() {
          push_ref(key, raw)
        }
      None => ()
    }
  }
  for conn in parse_connections(doc) {
    if !conn.from_depends_on {
      push_ref(conn.relation, conn.target)
    }
  }
  if doc_type(doc, types~) == Some(Capability) && !is_archived(doc) {
    for raw in capability_component_refs(doc) {
      push_ref("capability_component", raw)
    }
  }
  out
}

///|
fn check_product_missing_charter(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) &&
      doc_type(doc, types~) is Some(Product | ProductSuite) else {
      continue
    }
    match resolve_charter(ctx.knowledge, bundle, doc, types~) {
      Inline(_) | Linked(..) => ()
      BrokenLink(target~) =>
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "product charter link `\{target}` does not resolve to a `type: Charter` document",
            line?=doc.metadata().line_of("charter"),
          ),
        )
      EmptyInline =>
        out.push(
          @knowledge.Issue::at(
            bundle, doc, "product inline `## Charter` section is empty",
          ),
        )
      EmptyLinked(document_path~, ..) =>
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "product charter `\{document_path}` has no content",
          ),
        )
      Missing =>
        out.push(
          @knowledge.Issue::at(
            bundle, doc, "product is missing a charter (add a `## Charter` section, a `charter` link, or a sole sibling `type: Charter` document)",
          ),
        )
    }
  }
  out
}

///|
fn check_component_missing_charter(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) && doc_type(doc, types~) == Some(Component) else {
      continue
    }
    match resolve_charter(ctx.knowledge, bundle, doc, types~) {
      Inline(_) | Linked(..) => ()
      BrokenLink(target~) =>
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "component charter link `\{target}` does not resolve to a `type: Charter` document",
            line?=doc.metadata().line_of("charter"),
          ),
        )
      EmptyInline =>
        out.push(
          @knowledge.Issue::at(
            bundle, doc, "component inline `## Charter` section is empty",
          ),
        )
      EmptyLinked(document_path~, ..) =>
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "component charter `\{document_path}` has no content",
          ),
        )
      Missing =>
        out.push(
          @knowledge.Issue::at(
            bundle, doc, "component is missing a charter (add a `## Charter` section, a `charter` link, or a sole sibling `type: Charter` document)",
          ),
        )
    }
  }
  out
}

///|
fn check_charter_empty(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard doc_type(doc, types~) == Some(Charter) else { continue }
    if !extract_charter_doc(doc).is_non_empty() {
      out.push(
        @knowledge.Issue::at(bundle, doc, "charter document has no content"),
      )
    }
  }
  out
}

///|
fn check_component_missing_product(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) && doc_type(doc, types~) == Some(Component) else {
      continue
    }
    match resolve_component_product(ctx.knowledge, bundle, doc, types~) {
      Ok(Some(_)) => ()
      Ok(None) =>
        out.push(
          @knowledge.Issue::at(
            bundle, doc, "component has no owning product (set `product` or place it inside a single-product folder)",
          ),
        )
      Err(target) =>
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "component `product` link `\{target}` does not resolve to a `type: Product` or `type: Product Suite` document",
            line?=doc.metadata().line_of("product"),
          ),
        )
    }
  }
  out
}

///|
fn check_version_strategy_mismatch(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) && doc_type(doc, types~) is Some(_) else {
      continue
    }
    let meta = doc.metadata()
    match (meta.text("version"), meta.text("versioning_strategy")) {
      (Some(ver), Some(strategy)) if ver.trim().length() > 0 &&
        strategy.trim().length() > 0 =>
        if !version_matches_strategy(ver, strategy) {
          out.push(
            @knowledge.Issue::at(
              bundle,
              doc,
              "version `\{ver.trim()}` does not match versioning strategy `\{strategy.trim()}`",
              line?=meta.line_of("version"),
            ),
          )
        }
      _ => ()
    }
  }
  out
}

///|
fn check_requirements_invalid_date(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) && doc_type(doc, types~) == Some(Requirements) else {
      continue
    }
    match doc.metadata().text("date") {
      Some(raw) if raw.trim().length() > 0 =>
        if !is_valid_iso_date(raw) {
          out.push(
            @knowledge.Issue::at(
              bundle,
              doc,
              "requirements date `\{raw.trim()}` is not a valid ISO date (`YYYY-MM-DD` or `YYYY-MM`)",
              line?=doc.metadata().line_of("date"),
            ),
          )
        }
      _ => ()
    }
  }
  out
}

///|
fn check_product_invalid_requirement(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) &&
      doc_type(doc, types~) is Some(Product | ProductSuite | Component) else {
      continue
    }
    let meta = doc.metadata()
    let seen : Array[String] = []
    match meta.get("requirements") {
      Some(val) =>
        for raw in val.as_texts() {
          let target = raw.trim().to_owned()
          if target.length() == 0 || seen.contains(target) {
            continue
          }
          if resolve_path_ref(ctx.knowledge, bundle, doc, target) is None {
            seen.push(target)
            out.push(
              @knowledge.Issue::at(
                bundle,
                doc,
                "requirements link `\{target}` does not resolve to a document",
                line?=meta.line_of("requirements"),
              ),
            )
          }
        }
      None => ()
    }
  }
  out
}

///|
fn check_product_invalid_suite(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  let cycles = detect_suite_cycles(ctx.knowledge, types~)
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) &&
      doc_type(doc, types~) is Some(Product | ProductSuite) else {
      continue
    }
    let self_key = @okf.DocKey::of(bundle, doc)
    let meta = doc.metadata()
    let seen_msgs : Array[String] = []
    let push_unique = (msg : String, line : Int32?) => {
      if !seen_msgs.contains(msg) {
        seen_msgs.push(msg)
        out.push(@knowledge.Issue::at(bundle, doc, msg, line?))
      }
    }
    match meta.text("suite") {
      Some(raw) if raw.trim().length() > 0 => {
        let target = raw.trim().to_owned()
        match resolve_path_ref(ctx.knowledge, bundle, doc, target) {
          Some((tb, td)) if !is_archived(td) &&
            doc_type(td, types~) is Some(Product | ProductSuite) =>
            if @okf.DocKey::of(tb, td) == self_key {
              push_unique(
                "suite link `\{target}` creates a self-cycle",
                meta.line_of("suite"),
              )
            }
          _ =>
            push_unique(
              "suite link `\{target}` does not resolve to an active `type: Product` or `type: Product Suite` document",
              meta.line_of("suite"),
            )
        }
      }
      _ => ()
    }
    match meta.get("products") {
      Some(val) =>
        for raw in val.as_texts() {
          let target = raw.trim().to_owned()
          if target.length() == 0 {
            continue
          }
          match resolve_path_ref(ctx.knowledge, bundle, doc, target) {
            Some((tb, td)) if !is_archived(td) &&
              doc_type(td, types~) is Some(Product | ProductSuite) =>
              if @okf.DocKey::of(tb, td) == self_key {
                push_unique(
                  "products link `\{target}` creates a self-cycle",
                  meta.line_of("products"),
                )
              }
            _ =>
              push_unique(
                "products link `\{target}` does not resolve to an active `type: Product` or `type: Product Suite` document",
                meta.line_of("products"),
              )
          }
        }
      None => ()
    }
    if cycles.get(self_key) is Some(true) {
      push_unique(
        "suite membership contains a cycle involving `\{doc.display_title()}`",
        meta.line_of("suite"),
      )
    }
  }
  out
}

///|
fn check_connection_invalid_target(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) &&
      doc_type(doc, types~) is Some(Product | ProductSuite | Component) else {
      continue
    }
    let meta = doc.metadata()
    let seen : Array[String] = []
    for conn in parse_connections(doc) {
      let target = conn.target
      let label = if target.length() == 0 { "<empty>" } else { target }
      if seen.contains(label) {
        continue
      }
      let ok = if target.length() == 0 {
        false
      } else {
        match resolve_path_ref(ctx.knowledge, bundle, doc, target) {
          Some((_, td)) if !is_archived(td) =>
            match doc_type(td, types~) {
              Some(t) => t.is_connectable()
              None => false
            }
          _ => false
        }
      }
      if !ok {
        seen.push(label)
        let line = if conn.from_depends_on {
          meta.line_of("depends_on")
        } else {
          meta.line_of("connections")
        }
        out.push(
          @knowledge.Issue::at(
            bundle,
            doc,
            "connection target `\{label}` does not resolve to a `type: Product`, `type: Product Suite`, or `type: Component` document",
            line?,
          ),
        )
      }
    }
  }
  out
}

///|
fn push_missing_charter_sections(
  out : Array[@knowledge.Issue],
  bundle : @okf.Bundle,
  doc : @okf.Document,
  charter : ExtractedCharter,
) -> Unit {
  if charter.why_it_exists is None {
    out.push(
      @knowledge.Issue::at(
        bundle, doc, "charter omits recommended section `Why it exists`",
      ),
    )
  }
  if charter.who_it_serves is None {
    out.push(
      @knowledge.Issue::at(
        bundle, doc, "charter omits recommended section `Who it serves`",
      ),
    )
  }
  if charter.what_it_does_not_do is None {
    out.push(
      @knowledge.Issue::at(
        bundle, doc, "charter omits recommended section `What it does not do`",
      ),
    )
  }
}

///|
fn check_charter_recommended_section(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    if is_archived(doc) {
      continue
    }
    match doc_type(doc, types~) {
      Some(Charter) => {
        let extracted = extract_charter_doc(doc)
        if extracted.is_non_empty() {
          push_missing_charter_sections(out, bundle, doc, extracted)
        }
      }
      Some(Product | ProductSuite | Component) =>
        match resolve_charter(ctx.knowledge, bundle, doc, types~) {
          Inline(extracted) =>
            push_missing_charter_sections(out, bundle, doc, extracted)
          _ => ()
        }
      _ => ()
    }
  }
  out
}

///|
fn check_product_invalid_archive_date(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard doc_type(doc, types~) is Some(_) else { continue }
    match doc.metadata().text("archived_at") {
      Some(raw) if raw.trim().length() > 0 =>
        if !is_valid_iso_date(raw) {
          out.push(
            @knowledge.Issue::at(
              bundle,
              doc,
              "archive date `\{raw.trim()}` is not a valid ISO date (`YYYY-MM-DD` or `YYYY-MM`)",
              line?=doc.metadata().line_of("archived_at"),
            ),
          )
        }
      _ => ()
    }
  }
  out
}

///|
fn check_capability_invalid_component(
  ctx : @knowledge.ValidationContext,
  types~ : @types.TypeIndex,
) -> Array[@knowledge.Issue] {
  let out : Array[@knowledge.Issue] = []
  for pair in ctx.knowledge.concepts() {
    let (bundle, doc) = pair
    guard !is_archived(doc) && doc_type(doc, types~) == Some(Capability) else {
      continue
    }
    let line = match doc.metadata().line_of("components") {
      Some(l) => Some(l)
      None => doc.metadata().line_of("x-components")
    }
    for target in capability_component_refs(doc) {
      match resolve_path_ref(ctx.knowledge, bundle, doc, target) {
        Some((_, td)) if !is_archived(td) &&
          doc_type(td, types~) == Some(Component) => ()
        _ =>
          out.push(
            @knowledge.Issue::at(
              bundle,
              doc,
              "capability component link `\{target}` does not resolve to an active `type: Component` document",
              line?,
            ),
          )
      }
    }
  }
  out
}

///|
/// The rule set of the built-in `product` profile.
pub fn product_rules(
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> @knowledge.RuleSet raise @knowledge.RuleDefinitionError {
  @knowledge.RuleSet::RuleSet("product", [
    @knowledge.Rule(@knowledge.RuleName("product-missing-charter"), Error, ctx => {
      check_product_missing_charter(ctx, types~)
    }),
    @knowledge.Rule(@knowledge.RuleName("component-missing-charter"), Error, ctx => {
      check_component_missing_charter(ctx, types~)
    }),
    @knowledge.Rule(@knowledge.RuleName("charter-empty"), Error, ctx => {
      check_charter_empty(ctx, types~)
    }),
    @knowledge.Rule(@knowledge.RuleName("component-missing-product"), Warning, ctx => {
      check_component_missing_product(ctx, types~)
    }),
    @knowledge.Rule(@knowledge.RuleName("version-strategy-mismatch"), Warning, ctx => {
      check_version_strategy_mismatch(ctx, types~)
    }),
    @knowledge.Rule(@knowledge.RuleName("requirements-invalid-date"), Warning, ctx => {
      check_requirements_invalid_date(ctx, types~)
    }),
    @knowledge.Rule(
      @knowledge.RuleName("product-invalid-requirement"),
      Warning,
      ctx => check_product_invalid_requirement(ctx, types~),
    ),
    @knowledge.Rule(@knowledge.RuleName("product-invalid-suite"), Warning, ctx => {
      check_product_invalid_suite(ctx, types~)
    }),
    @knowledge.Rule(@knowledge.RuleName("connection-invalid-target"), Warning, ctx => {
      check_connection_invalid_target(ctx, types~)
    }),
    @knowledge.Rule(
      @knowledge.RuleName("capability-invalid-component"),
      Warning,
      ctx => check_capability_invalid_component(ctx, types~),
    ),
    @knowledge.Rule(
      @knowledge.RuleName("product-invalid-archive-date"),
      Warning,
      ctx => check_product_invalid_archive_date(ctx, types~),
    ),
    @knowledge.Rule(@knowledge.RuleName("charter-recommended-section"), Info, ctx => {
      check_charter_recommended_section(ctx, types~)
    }),
  ])
}

///|
pub impl @knowledge.Profile for ProductProfile with fn rule_sets(self) {
  [product_rules(types=self.types)]
}

///|
pub extend ProductDocType with Eq::{not_equal, equal}

///|
pub extend ProductDocType with @debug.Debug::{to_repr}

///|
pub extend CapabilityAvailability with Eq::{not_equal, equal}

///|
pub extend CapabilityAvailability with @debug.Debug::{to_repr}

///|
pub extend ParsedConnection with Eq::{not_equal, equal}

///|
pub extend ParsedConnection with @debug.Debug::{to_repr}

///|
pub extend ExtractedCharter with Eq::{not_equal, equal}

///|
pub extend ExtractedCharter with @debug.Debug::{to_repr}

///|
pub extend FolderOwner with Eq::{not_equal, equal}

///|
pub extend FolderOwner with @debug.Debug::{to_repr}

///|
pub extend ResolvedCharter with Eq::{not_equal, equal}

///|
pub extend ResolvedCharter with @debug.Debug::{to_repr}

///|
pub extend ProductProfile with Eq::{not_equal, equal}

///|
pub extend ProductProfile with @debug.Debug::{to_repr}

///|
pub extend ProductProfile with @knowledge.Profile::{
  name,
  treats_as_asset,
  options,
  relations,
  registers,
  templates,
  vocabulary,
  severities,
  reference_fields,
  bundle_keys,
  derive_metadata,
  rule_sets,
  classifiers,
}
