// Wire DTOs, deterministic comparators, and JSON codecs for `list_products`
// (design PRD-1).
//
// Each discriminated union uses the coding-standards union encoding: an object
// with the constructor name as its single key for a variant with a payload, or
// the constructor name as a bare JSON string for a payload-free variant.

///|
/// Whether a declared top-level product resource is an individual product or a
/// product suite grouping member products.
#derive(Eq, Debug)
pub(all) enum ProductKind {
  Product
  Suite
}

///|
/// Constructor wire name of a `ProductKind`.
pub fn ProductKind::wire_name(self : ProductKind) -> String {
  match self {
    Product => "Product"
    Suite => "Suite"
  }
}

///|
pub impl ToJson for ProductKind with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ProductKind with fn from_json(json, path) {
  case_of_name(json, path, [Product, Suite], ProductKind::wire_name)
}

///|
/// Versioning strategy declared on a product, suite, component, or requirements
/// document (`versioning_strategy`).
#derive(Eq, Debug)
pub(all) enum VersioningStrategy {
  /// Semantic Versioning 2.0.0 (`MAJOR.MINOR.PATCH[-pre][+build]`).
  SemVer
  /// Calendar Versioning (`YYYY.MM` or `YYYY.0M.PATCH`).
  CalVer
  /// ISO date versioning (`YYYY-MM-DD` or `YYYY-MM`).
  DateBased
  /// Team-defined custom versioning strategy label.
  Custom(String)
}

///|
/// Parses a frontmatter `versioning_strategy` value into a `VersioningStrategy`.
/// Returns `None` when `text` is blank.
pub fn VersioningStrategy::of_text(text : String) -> VersioningStrategy? {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  match trimmed.to_lower() {
    "semver" => Some(SemVer)
    "calver" => Some(CalVer)
    "date" | "date-based" | "datebased" => Some(DateBased)
    _ => Some(Custom(trimmed))
  }
}

///|
/// Human-readable short label for display in tables and badges.
pub fn VersioningStrategy::label(self : VersioningStrategy) -> String {
  match self {
    SemVer => "semver"
    CalVer => "calver"
    DateBased => "date"
    Custom(text) => text
  }
}

///|
pub impl ToJson for VersioningStrategy with fn to_json(self) {
  match self {
    SemVer => Json::string("SemVer")
    CalVer => Json::string("CalVer")
    DateBased => Json::string("DateBased")
    Custom(name) => Json::object({ "Custom": Json::string(name) })
  }
}

///|
pub impl @json.FromJson for VersioningStrategy with fn from_json(json, path) {
  match json {
    String("SemVer") => SemVer
    String("CalVer") => CalVer
    String("DateBased") => DateBased
    String(other) =>
      raise path.error("unknown VersioningStrategy variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "VersioningStrategy")
      match name {
        "Custom" => {
          let raw : String = @json.from_json(payload, path=at)
          let trimmed = raw.trim().to_owned()
          guard !trimmed.is_empty() else {
            raise at.error("VersioningStrategy::Custom cannot be empty")
          }
          Custom(trimmed)
        }
        _ => raise at.error("unknown VersioningStrategy variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for VersioningStrategy",
      )
  }
}

///|
/// Lifecycle stage of a product, suite, or component (`lifecycle`).
#derive(Eq, Debug)
pub(all) enum ProductLifecycle {
  Experimental
  Active
  Deprecated
  Custom(String)
}

///|
/// Parses a frontmatter `lifecycle` value into a `ProductLifecycle`.
/// Returns `None` when `text` is blank.
pub fn ProductLifecycle::of_text(text : String) -> ProductLifecycle? {
  let trimmed = text.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  match trimmed.to_lower() {
    "experimental" => Some(Experimental)
    "active" | "production" => Some(Active)
    "deprecated" => Some(Deprecated)
    _ => Some(Custom(trimmed))
  }
}

///|
/// Human-readable short label for tables and badges.
pub fn ProductLifecycle::label(self : ProductLifecycle) -> String {
  match self {
    Experimental => "experimental"
    Active => "active"
    Deprecated => "deprecated"
    Custom(text) => text
  }
}

///|
pub impl ToJson for ProductLifecycle with fn to_json(self) {
  match self {
    Experimental => Json::string("Experimental")
    Active => Json::string("Active")
    Deprecated => Json::string("Deprecated")
    Custom(name) => Json::object({ "Custom": Json::string(name) })
  }
}

///|
pub impl @json.FromJson for ProductLifecycle with fn from_json(json, path) {
  match json {
    String("Experimental") => Experimental
    String("Active") => Active
    String("Deprecated") => Deprecated
    String(other) =>
      raise path.error("unknown ProductLifecycle variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "ProductLifecycle")
      match name {
        "Custom" => {
          let raw : String = @json.from_json(payload, path=at)
          let trimmed = raw.trim().to_owned()
          guard !trimmed.is_empty() else {
            raise at.error("ProductLifecycle::Custom cannot be empty")
          }
          Custom(trimmed)
        }
        _ => raise at.error("unknown ProductLifecycle variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for ProductLifecycle",
      )
  }
}

///|
/// Lightweight reference to a declared product or suite by stable bundle key
/// and document path.
#derive(Eq, Debug)
pub(all) struct ProductRef {
  title : String
  bundle_label : String
  document_path : String
}

///|
/// Total order on `ProductRef`: by title, then `bundle_label`, then
/// `document_path`.
pub fn ProductRef::compare(self : ProductRef, other : ProductRef) -> Int32 {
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
pub impl ToJson for ProductRef with fn to_json(self) {
  Json::object({
    "title": Json::string(self.title),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
  })
}

///|
pub impl @json.FromJson for ProductRef with fn from_json(json, path) {
  {
    title: required_field(json, path, "title"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
  }
}

///|
/// Open custom frontmatter attribute preserved on a product, suite, or
/// component (covering `x-*` and any custom/pack-declared keys). Non-scalar
/// YAML values are encoded canonically as compact JSON strings with
/// `is_scalar = false`.
#derive(Eq, Debug)
pub(all) struct ResourceAttribute {
  key : String
  value : String
  is_scalar : Bool
}

///|
/// Total order on `ResourceAttribute`: by `key`, then `value`.
pub fn ResourceAttribute::compare(
  self : ResourceAttribute,
  other : ResourceAttribute,
) -> Int32 {
  let c1 = compare_code_points(self.key, other.key)
  if c1 != 0 {
    return c1
  }
  compare_code_points(self.value, other.value)
}

///|
pub impl ToJson for ResourceAttribute with fn to_json(self) {
  let obj : Map[String, Json] = {
    "key": Json::string(self.key),
    "value": Json::string(self.value),
  }
  if !self.is_scalar {
    obj["is_scalar"] = Json::boolean(false)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ResourceAttribute with fn from_json(json, path) {
  {
    key: required_field(json, path, "key"),
    value: required_field(json, path, "value"),
    is_scalar: optional_field(json, path, "is_scalar").unwrap_or(true),
  }
}

///|
/// Kind of target referenced by a product or component connection.
#derive(Eq, Debug)
pub(all) enum ConnectionTargetKind {
  Product
  Component
  Unresolved
}

///|
/// Constructor wire name of a `ConnectionTargetKind`.
pub fn ConnectionTargetKind::wire_name(self : ConnectionTargetKind) -> String {
  match self {
    Product => "Product"
    Component => "Component"
    Unresolved => "Unresolved"
  }
}

///|
pub impl ToJson for ConnectionTargetKind with fn to_json(self) {
  Json::string(self.wire_name())
}

///|
pub impl @json.FromJson for ConnectionTargetKind with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    [Product, Component, Unresolved],
    ConnectionTargetKind::wire_name,
  )
}

///|
/// Directed interaction or dependency from a product, suite, or component to
/// another product or component.
#derive(Eq, Debug)
pub(all) struct ResourceConnection {
  target_title : String
  target_bundle : String
  target_path : String
  target_kind : ConnectionTargetKind
  relation : String
  protocol : String?
  description : String?
  from_depends_on : Bool
}

///|
fn compare_optional_str(a : String?, b : String?) -> Int32 {
  match (a, b) {
    (None, None) => 0
    (None, Some(_)) => -1
    (Some(_), None) => 1
    (Some(x), Some(y)) => compare_code_points(x, y)
  }
}

///|
/// Total order on `ResourceConnection`: by `target_title`, `relation`,
/// `protocol`, `target_bundle`, then `target_path`.
pub fn ResourceConnection::compare(
  self : ResourceConnection,
  other : ResourceConnection,
) -> Int32 {
  let c1 = compare_code_points(self.target_title, other.target_title)
  if c1 != 0 {
    return c1
  }
  let c2 = compare_code_points(self.relation, other.relation)
  if c2 != 0 {
    return c2
  }
  let c3 = compare_optional_str(self.protocol, other.protocol)
  if c3 != 0 {
    return c3
  }
  let c4 = compare_code_points(self.target_bundle, other.target_bundle)
  if c4 != 0 {
    return c4
  }
  compare_code_points(self.target_path, other.target_path)
}

///|
pub impl ToJson for ResourceConnection with fn to_json(self) {
  let obj : Map[String, Json] = {
    "target_title": Json::string(self.target_title),
    "target_bundle": Json::string(self.target_bundle),
    "target_path": Json::string(self.target_path),
    "target_kind": self.target_kind.to_json(),
    "relation": Json::string(self.relation),
  }
  if self.protocol is Some(p) {
    obj["protocol"] = Json::string(p)
  }
  if self.description is Some(d) {
    obj["description"] = Json::string(d)
  }
  if self.from_depends_on {
    obj["from_depends_on"] = Json::boolean(true)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ResourceConnection with fn from_json(json, path) {
  {
    target_title: required_field(json, path, "target_title"),
    target_bundle: required_field(json, path, "target_bundle"),
    target_path: required_field(json, path, "target_path"),
    target_kind: required_field(json, path, "target_kind"),
    relation: required_field(json, path, "relation"),
    protocol: optional_field(json, path, "protocol"),
    description: optional_field(json, path, "description"),
    from_depends_on: optional_field(json, path, "from_depends_on").unwrap_or(
      false,
    ),
  }
}

///|
/// Where a product or component charter was sourced from.
#derive(Eq, Debug)
pub(all) enum CharterSource {
  /// Inline `## Charter` heading section inside the product/component document.
  InlineSection
  /// Standalone `type: Charter` document linked explicitly or bound as a sole sibling.
  LinkedDocument(bundle_label~ : String, document_path~ : String)
}

///|
pub impl ToJson for CharterSource with fn to_json(self) {
  match self {
    InlineSection => Json::string("InlineSection")
    LinkedDocument(bundle_label~, document_path~) =>
      Json::object({
        "LinkedDocument": Json::object({
          "bundle_label": Json::string(bundle_label),
          "document_path": Json::string(document_path),
        }),
      })
  }
}

///|
pub impl @json.FromJson for CharterSource with fn from_json(json, path) {
  match json {
    String("InlineSection") => InlineSection
    String(other) =>
      raise path.error("unknown CharterSource variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "CharterSource")
      match name {
        "LinkedDocument" =>
          LinkedDocument(
            bundle_label=required_field(payload, at, "bundle_label"),
            document_path=required_field(payload, at, "document_path"),
          )
        _ => raise at.error("unknown CharterSource variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for CharterSource",
      )
  }
}

///|
/// Extracted summary of a product or component charter.
/// `preamble` holds only the prose outside `Why it exists`, `Who it serves`,
/// and `What it does not do`; `body` holds the full extracted section text.
#derive(Eq, Debug)
pub(all) struct CharterSummary {
  source : CharterSource
  title : String
  preamble : String
  body : String
  why_it_exists : String?
  who_it_serves : String?
  what_it_does_not_do : String?
}

///|
pub impl ToJson for CharterSummary with fn to_json(self) {
  let obj : Map[String, Json] = {
    "source": self.source.to_json(),
    "title": Json::string(self.title),
    "preamble": Json::string(self.preamble),
    "body": Json::string(self.body),
  }
  if self.why_it_exists is Some(v) {
    obj["why_it_exists"] = Json::string(v)
  }
  if self.who_it_serves is Some(v) {
    obj["who_it_serves"] = Json::string(v)
  }
  if self.what_it_does_not_do is Some(v) {
    obj["what_it_does_not_do"] = Json::string(v)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for CharterSummary with fn from_json(json, path) {
  let body : String = required_field(json, path, "body")
  let preamble : String = optional_field(json, path, "preamble").unwrap_or(body)
  {
    source: required_field(json, path, "source"),
    title: required_field(json, path, "title"),
    preamble,
    body,
    why_it_exists: optional_field(json, path, "why_it_exists"),
    who_it_serves: optional_field(json, path, "who_it_serves"),
    what_it_does_not_do: optional_field(json, path, "what_it_does_not_do"),
  }
}

///|
/// Charter availability on a declared product, suite, or component.
#derive(Eq, Debug)
pub(all) enum CharterStatus {
  Present(CharterSummary)
  Missing
}

///|
pub impl ToJson for CharterStatus with fn to_json(self) {
  match self {
    Present(summary) => Json::object({ "Present": summary.to_json() })
    Missing => Json::string("Missing")
  }
}

///|
pub impl @json.FromJson for CharterStatus with fn from_json(json, path) {
  match json {
    String("Missing") => Missing
    String(other) =>
      raise path.error("unknown CharterStatus variant \"\{other}\"")
    Object(cases) => {
      let (name, payload, at) = single_case(cases, path, "CharterStatus")
      match name {
        "Present" => Present(@json.from_json(payload, path=at))
        _ => raise at.error("unknown CharterStatus variant \"\{name}\"")
      }
    }
    _ =>
      raise path.error(
        "expected a string or single-key object for CharterStatus",
      )
  }
}

///|
/// Parsed valid ISO date (`YYYY-MM-DD` or `YYYY-MM`, with `day = 0` for
/// year-month).
priv struct IsoDateKey {
  year : Int32
  month : Int32
  day : Int32
}

///|
fn parse_ascii_digits(text : String, start : Int32, len : Int32) -> Int32? {
  guard start >= 0 && start + len <= text.length() && len > 0 else {
    return None
  }
  let mut acc = 0
  for i in 0..<len {
    let cu = text.code_unit_at(start + i).to_int()
    if cu < 0x30 || cu > 0x39 {
      return None
    }
    acc = acc * 10 + (cu - 0x30)
  }
  Some(acc)
}

///|
fn is_gregorian_leap_year(year : Int32) -> Bool {
  (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

///|
fn days_in_calendar_month(year : Int32, month : Int32) -> Int32 {
  match month {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_gregorian_leap_year(year) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Parses a strict `YYYY-MM-DD` or `YYYY-MM` ISO date string, checking
/// Gregorian month lengths and leap years.
fn parse_iso_date_key(raw : String) -> IsoDateKey? {
  let text = raw.trim().to_owned()
  let len = text.length()
  if len == 7 {
    guard text.code_unit_at(4) == 0x2d else { return None }
    match (parse_ascii_digits(text, 0, 4), parse_ascii_digits(text, 5, 2)) {
      (Some(year), Some(month)) if month >= 1 && month <= 12 =>
        Some({ year, month, day: 0, })
      _ => None
    }
  } else if len == 10 {
    guard text.code_unit_at(4) == 0x2d && text.code_unit_at(7) == 0x2d else {
      return None
    }
    match
      (
        parse_ascii_digits(text, 0, 4),
        parse_ascii_digits(text, 5, 2),
        parse_ascii_digits(text, 8, 2),
      ) {
      (Some(year), Some(month), Some(day)) if month >= 1 &&
        month <= 12 &&
        day >= 1 &&
        day <= days_in_calendar_month(year, month) =>
        Some({ year, month, day, })
      _ => None
    }
  } else {
    None
  }
}

///|
/// True when `raw` is a valid `YYYY-MM-DD` or `YYYY-MM` ISO date string.
pub fn is_valid_iso_date(raw : String) -> Bool {
  parse_iso_date_key(raw) is Some(_)
}

///|
fn compare_iso_date_desc(a : IsoDateKey, b : IsoDateKey) -> Int32 {
  if a.year != b.year {
    return b.year.compare(a.year)
  }
  if a.month != b.month {
    return b.month.compare(a.month)
  }
  b.day.compare(a.day)
}

///|
/// Parsed SemVer 2.0.0 key for deterministic version ordering.
priv struct SemVerKey {
  major : Int32
  minor : Int32
  patch : Int32
  prerelease : Array[String]
}

///|
fn parse_semver_num(text : String) -> Int32? {
  let len = text.length()
  guard len > 0 else { return None }
  if len > 1 && text.code_unit_at(0) == 0x30 {
    return None
  }
  let mut acc : Int64 = 0L
  for i in 0..<len {
    let cu = text.code_unit_at(i).to_int()
    if cu < 0x30 || cu > 0x39 {
      return None
    }
    acc = acc * 10L + (cu - 0x30).to_int64()
    if acc > 2_147_483_647L {
      return None
    }
  }
  Some(acc.to_int())
}

///|
fn is_semver_ident_char(cu : Int32) -> Bool {
  (cu >= 0x30 && cu <= 0x39) ||
  (cu >= 0x41 && cu <= 0x5a) ||
  (cu >= 0x61 && cu <= 0x7a) ||
  cu == 0x2d
}

///|
fn parse_semver_key(raw : String) -> SemVerKey? {
  let text = raw.trim().to_owned()
  guard !text.is_empty() else { return None }
  let without_build : String = match text.find("+") {
    Some(plus) => {
      let build = text[plus + 1:].to_owned()
      guard !build.is_empty() else { return None }
      for part_view in build.split(".") {
        let part = part_view.to_owned()
        guard !part.is_empty() else { return None }
        for i in 0..<part.length() {
          if !is_semver_ident_char(part.code_unit_at(i).to_int()) {
            return None
          }
        }
      }
      text[:plus].to_owned()
    }
    None => text
  }
  let (core, pre_opt) : (String, String?) = match without_build.find("-") {
    Some(dash) =>
      (
        without_build[:dash].to_owned(),
        Some(without_build[dash + 1:].to_owned()),
      )
    None => (without_build, None)
  }
  let core_parts : Array[String] = core
    .split(".")
    .map(v => v.to_owned())
    .collect()
  guard core_parts.length() == 3 else { return None }
  guard (
      parse_semver_num(core_parts[0]),
      parse_semver_num(core_parts[1]),
      parse_semver_num(core_parts[2]),
    )
    is (Some(major), Some(minor), Some(patch)) else {
    return None
  }
  let prerelease : Array[String] = []
  if pre_opt is Some(pre) {
    guard !pre.is_empty() else { return None }
    for part_view in pre.split(".") {
      let part = part_view.to_owned()
      guard !part.is_empty() else { return None }
      let mut all_digits = true
      for i in 0..<part.length() {
        let cu = part.code_unit_at(i).to_int()
        if !is_semver_ident_char(cu) {
          return None
        }
        if cu < 0x30 || cu > 0x39 {
          all_digits = false
        }
      }
      if all_digits && part.length() > 1 && part.code_unit_at(0) == 0x30 {
        return None
      }
      prerelease.push(part)
    }
  }
  Some({ major, minor, patch, prerelease, })
}

///|
/// True when `raw` conforms to Semantic Versioning 2.0.0.
pub fn is_valid_semver(raw : String) -> Bool {
  parse_semver_key(raw) is Some(_)
}

///|
/// Compares two SemVer keys in descending precedence order (higher version
/// comes first).
fn compare_semver_desc(a : SemVerKey, b : SemVerKey) -> Int32 {
  if a.major != b.major {
    return b.major.compare(a.major)
  }
  if a.minor != b.minor {
    return b.minor.compare(a.minor)
  }
  if a.patch != b.patch {
    return b.patch.compare(a.patch)
  }
  let a_rel = a.prerelease.is_empty()
  let b_rel = b.prerelease.is_empty()
  if a_rel && b_rel {
    return 0
  }
  if a_rel {
    return -1
  }
  if b_rel {
    return 1
  }
  let n = if a.prerelease.length() < b.prerelease.length() {
    a.prerelease.length()
  } else {
    b.prerelease.length()
  }
  for i in 0..<n {
    let x = a.prerelease[i]
    let y = b.prerelease[i]
    if x == y {
      continue
    }
    match (parse_semver_num(x), parse_semver_num(y)) {
      (Some(xn), Some(yn)) => return yn.compare(xn)
      (Some(_), None) => return 1
      (None, Some(_)) => return -1
      (None, None) => return compare_code_points(y, x)
    }
  }
  b.prerelease.length().compare(a.prerelease.length())
}

///|
/// Disjoint date classification for transitive ordering of requirements
/// documents (design PRD-1, P2-1 / P3-2).
priv enum DateOrderClass {
  ValidIso(IsoDateKey, String)
  InvalidDate(String)
  NoDate
}

///|
fn date_order_class(raw : String?) -> DateOrderClass {
  match raw {
    None => NoDate
    Some(text) =>
      match parse_iso_date_key(text) {
        Some(key) => ValidIso(key, text)
        None => InvalidDate(text)
      }
  }
}

///|
fn compare_date_class(a : DateOrderClass, b : DateOrderClass) -> Int32 {
  match (a, b) {
    (ValidIso(ka, sa), ValidIso(kb, sb)) => {
      let c = compare_iso_date_desc(ka, kb)
      if c != 0 {
        c
      } else {
        compare_code_points(sb, sa)
      }
    }
    (ValidIso(_, _), _) => -1
    (_, ValidIso(_, _)) => 1
    (InvalidDate(sa), InvalidDate(sb)) => compare_code_points(sb, sa)
    (InvalidDate(_), NoDate) => -1
    (NoDate, InvalidDate(_)) => 1
    (NoDate, NoDate) => 0
  }
}

///|
/// Disjoint version classification for transitive ordering of requirements
/// documents (design PRD-1, P2-1).
priv enum VersionOrderClass {
  ValidSemVer(SemVerKey, String)
  OtherVersion(String)
  NoVersion
}

///|
fn version_order_class(raw : String?) -> VersionOrderClass {
  match raw {
    None => NoVersion
    Some(text) =>
      match parse_semver_key(text) {
        Some(key) => ValidSemVer(key, text)
        None => OtherVersion(text)
      }
  }
}

///|
fn compare_version_class(a : VersionOrderClass, b : VersionOrderClass) -> Int32 {
  match (a, b) {
    (ValidSemVer(ka, sa), ValidSemVer(kb, sb)) => {
      let c = compare_semver_desc(ka, kb)
      if c != 0 {
        c
      } else {
        compare_code_points(sb, sa)
      }
    }
    (ValidSemVer(_, _), _) => -1
    (_, ValidSemVer(_, _)) => 1
    (OtherVersion(sa), OtherVersion(sb)) => compare_code_points(sb, sa)
    (OtherVersion(_), NoVersion) => -1
    (NoVersion, OtherVersion(_)) => 1
    (NoVersion, NoVersion) => 0
  }
}

///|
/// The type that the workspace declares for a document: a subtype of a built-in
/// product type. A reply has it only for a document with a declared subtype.
/// The built-in type stays in the field of the resource, so a client that does
/// not know this field shows the resource as before.
#derive(Eq, Debug)
pub(all) struct DeclaredType {
  /// The IRI of the class in the Data Dictionary.
  iri : String
  /// The preferred label of the class, such as `Enterprise Suite`.
  label : String
}

///|
/// The text that names the type of a resource: the label of its declared type,
/// or `builtin` for a resource of a built-in type.
pub fn type_label(declared : DeclaredType?, builtin : String) -> String {
  match declared {
    Some(declared) => declared.label
    None => builtin
  }
}

///|
pub impl ToJson for DeclaredType with fn to_json(self) {
  Json::object({
    "iri": Json::string(self.iri),
    "label": Json::string(self.label),
  })
}

///|
pub impl @json.FromJson for DeclaredType with fn from_json(json, path) {
  {
    iri: required_field(json, path, "iri"),
    label: required_field(json, path, "label"),
  }
}

///|
/// Versioned requirements document attached to a product, suite, or component.
#derive(Eq, Debug)
pub(all) struct ProductRequirementDoc {
  title : String
  bundle_label : String
  document_path : String
  version : String?
  date : String?
  status : String?
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : DeclaredType?
}

///|
/// Transitive total order on `ProductRequirementDoc`: valid ISO dates
/// descending before invalid or undated entries, then SemVer-parsable versions
/// descending before non-SemVer versions descending before unversioned
/// entries, then title, `bundle_label`, and `document_path`.
pub fn ProductRequirementDoc::compare(
  self : ProductRequirementDoc,
  other : ProductRequirementDoc,
) -> Int32 {
  let c1 = compare_date_class(
    date_order_class(self.date),
    date_order_class(other.date),
  )
  if c1 != 0 {
    return c1
  }
  let c2 = compare_version_class(
    version_order_class(self.version),
    version_order_class(other.version),
  )
  if c2 != 0 {
    return c2
  }
  let c3 = compare_code_points(self.title, other.title)
  if c3 != 0 {
    return c3
  }
  let c4 = compare_code_points(self.bundle_label, other.bundle_label)
  if c4 != 0 {
    return c4
  }
  compare_code_points(self.document_path, other.document_path)
}

///|
pub impl ToJson for ProductRequirementDoc with fn to_json(self) {
  let obj : Map[String, Json] = {
    "title": Json::string(self.title),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
  }
  if self.version is Some(v) {
    obj["version"] = Json::string(v)
  }
  if self.date is Some(d) {
    obj["date"] = Json::string(d)
  }
  if self.status is Some(s) {
    obj["status"] = Json::string(s)
  }
  if self.declared_type is Some(v) {
    obj["declared_type"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ProductRequirementDoc with fn from_json(json, path) {
  {
    title: required_field(json, path, "title"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    version: optional_field(json, path, "version"),
    date: optional_field(json, path, "date"),
    status: optional_field(json, path, "status"),
    declared_type: optional_field(json, path, "declared_type"),
  }
}

///|
/// Declared component resource (`type: Component`).
#derive(Eq, Debug)
pub(all) struct DeclaredComponent {
  title : String
  description : String
  bundle_label : String
  document_path : String
  access : SourceAccess
  document_fingerprint : String?
  kind : String?
  version : String?
  versioning_strategy : VersioningStrategy?
  lifecycle : ProductLifecycle?
  owner : String?
  repositories : ReadOnlyArray[String]
  source_paths : ReadOnlyArray[String]
  attributes : ReadOnlyArray[ResourceAttribute]
  charter : CharterStatus
  requirements : ReadOnlyArray[ProductRequirementDoc]
  connections : ReadOnlyArray[ResourceConnection]
  policy : PolicyApplicabilitySummary?
  problem_count : Int32
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : DeclaredType?
}

///|
/// Total order on `DeclaredComponent`: by title, `bundle_label`, then
/// `document_path`.
pub fn DeclaredComponent::compare(
  self : DeclaredComponent,
  other : DeclaredComponent,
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
pub impl ToJson for DeclaredComponent with fn to_json(self) {
  let obj : Map[String, Json] = {
    "title": Json::string(self.title),
    "description": Json::string(self.description),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "access": self.access.to_json(),
    "repositories": Json::array(
      self.repositories.iter().map(s => Json::string(s)).collect(),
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
    "problem_count": @json.to_json(self.problem_count),
  }
  if self.document_fingerprint is Some(fp) {
    obj["document_fingerprint"] = Json::string(fp)
  }
  if self.kind is Some(v) {
    obj["kind"] = Json::string(v)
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
  if !self.source_paths.is_empty() {
    obj["source_paths"] = Json::array(
      self.source_paths.iter().map(s => Json::string(s)).collect(),
    )
  }
  if self.policy is Some(p) {
    obj["policy"] = p.to_json()
  }
  if self.declared_type is Some(v) {
    obj["declared_type"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DeclaredComponent with fn from_json(json, path) {
  let repositories : Array[String] = required_field(json, path, "repositories")
  let source_paths : Array[String] = optional_field(json, path, "source_paths").unwrap_or([],
  )
  let attributes : Array[ResourceAttribute] = required_field(
    json, path, "attributes",
  )
  let requirements : Array[ProductRequirementDoc] = required_field(
    json, path, "requirements",
  )
  let connections : Array[ResourceConnection] = required_field(
    json, path, "connections",
  )
  {
    title: required_field(json, path, "title"),
    description: required_field(json, path, "description"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    access: required_field(json, path, "access"),
    document_fingerprint: optional_field(json, path, "document_fingerprint"),
    kind: optional_field(json, path, "kind"),
    version: optional_field(json, path, "version"),
    versioning_strategy: optional_field(json, path, "versioning_strategy"),
    lifecycle: optional_field(json, path, "lifecycle"),
    owner: optional_field(json, path, "owner"),
    repositories: ReadOnlyArray::from_array(repositories),
    source_paths: ReadOnlyArray::from_array(source_paths),
    attributes: ReadOnlyArray::from_array(attributes),
    charter: required_field(json, path, "charter"),
    requirements: ReadOnlyArray::from_array(requirements),
    connections: ReadOnlyArray::from_array(connections),
    policy: optional_field(json, path, "policy"),
    problem_count: required_non_negative_int32(json, path, "problem_count"),
    declared_type: optional_field(json, path, "declared_type"),
  }
}

///|
/// Declared product or product suite resource (`type: Product` or
/// `type: Product Suite`).
#derive(Eq, Debug)
pub(all) struct DeclaredProduct {
  kind : ProductKind
  title : String
  description : String
  bundle_label : String
  document_path : String
  access : SourceAccess
  document_fingerprint : String?
  version : String?
  versioning_strategy : VersioningStrategy?
  lifecycle : ProductLifecycle?
  owner : String?
  repositories : ReadOnlyArray[String]
  source_paths : ReadOnlyArray[String]
  tags : ReadOnlyArray[String]
  suite : ProductRef?
  member_products : ReadOnlyArray[ProductRef]
  attributes : ReadOnlyArray[ResourceAttribute]
  charter : CharterStatus
  requirements : ReadOnlyArray[ProductRequirementDoc]
  connections : ReadOnlyArray[ResourceConnection]
  components : ReadOnlyArray[DeclaredComponent]
  shared_components : ReadOnlyArray[ProductRef]
  policy : PolicyApplicabilitySummary?
  problem_count : Int32
  /// The declared type of the document, when its type is not a built-in type.
  declared_type : DeclaredType?
}

///|
/// Total order on `DeclaredProduct`: by title, `bundle_label`, then
/// `document_path`.
pub fn DeclaredProduct::compare(
  self : DeclaredProduct,
  other : DeclaredProduct,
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
pub impl ToJson for DeclaredProduct with fn to_json(self) {
  let obj : Map[String, Json] = {
    "kind": self.kind.to_json(),
    "title": Json::string(self.title),
    "description": Json::string(self.description),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "access": self.access.to_json(),
    "repositories": Json::array(
      self.repositories.iter().map(s => Json::string(s)).collect(),
    ),
    "tags": Json::array(self.tags.iter().map(s => Json::string(s)).collect()),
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
    "components": Json::array(
      self.components.iter().map(c => c.to_json()).collect(),
    ),
    "problem_count": @json.to_json(self.problem_count),
  }
  if self.document_fingerprint is Some(fp) {
    obj["document_fingerprint"] = Json::string(fp)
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
  if self.suite is Some(s) {
    obj["suite"] = s.to_json()
  }
  if !self.source_paths.is_empty() {
    obj["source_paths"] = Json::array(
      self.source_paths.iter().map(s => Json::string(s)).collect(),
    )
  }
  if !self.shared_components.is_empty() {
    obj["shared_components"] = Json::array(
      self.shared_components.iter().map(c => c.to_json()).collect(),
    )
  }
  if self.policy is Some(p) {
    obj["policy"] = p.to_json()
  }
  if self.declared_type is Some(v) {
    obj["declared_type"] = v.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for DeclaredProduct with fn from_json(json, path) {
  let repositories : Array[String] = required_field(json, path, "repositories")
  let source_paths : Array[String] = optional_field(json, path, "source_paths").unwrap_or([],
  )
  let tags : Array[String] = required_field(json, path, "tags")
  let member_products : Array[ProductRef] = required_field(
    json, path, "member_products",
  )
  let attributes : Array[ResourceAttribute] = required_field(
    json, path, "attributes",
  )
  let requirements : Array[ProductRequirementDoc] = required_field(
    json, path, "requirements",
  )
  let connections : Array[ResourceConnection] = required_field(
    json, path, "connections",
  )
  let components : Array[DeclaredComponent] = required_field(
    json, path, "components",
  )
  let shared_components : Array[ProductRef] = optional_field(
    json, path, "shared_components",
  ).unwrap_or([])
  {
    kind: required_field(json, path, "kind"),
    title: required_field(json, path, "title"),
    description: required_field(json, path, "description"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    access: required_field(json, path, "access"),
    document_fingerprint: optional_field(json, path, "document_fingerprint"),
    version: optional_field(json, path, "version"),
    versioning_strategy: optional_field(json, path, "versioning_strategy"),
    lifecycle: optional_field(json, path, "lifecycle"),
    owner: optional_field(json, path, "owner"),
    repositories: ReadOnlyArray::from_array(repositories),
    source_paths: ReadOnlyArray::from_array(source_paths),
    tags: ReadOnlyArray::from_array(tags),
    suite: optional_field(json, path, "suite"),
    member_products: ReadOnlyArray::from_array(member_products),
    attributes: ReadOnlyArray::from_array(attributes),
    charter: required_field(json, path, "charter"),
    requirements: ReadOnlyArray::from_array(requirements),
    connections: ReadOnlyArray::from_array(connections),
    components: ReadOnlyArray::from_array(components),
    shared_components: ReadOnlyArray::from_array(shared_components),
    policy: optional_field(json, path, "policy"),
    problem_count: required_non_negative_int32(json, path, "problem_count"),
    declared_type: optional_field(json, path, "declared_type"),
  }
}

///|
/// Severity of a `ProductProfile` validation finding.
#derive(Eq, Debug)
pub(all) enum ProductFindingSeverity {
  Error
  Warning
  Info
}

///|
/// Display label of a `ProductFindingSeverity`.
pub fn ProductFindingSeverity::label(self : ProductFindingSeverity) -> String {
  match self {
    Error => "error"
    Warning => "warning"
    Info => "info"
  }
}

///|
/// Sort rank of a `ProductFindingSeverity` (`Error` first, then `Warning`, then `Info`).
pub fn ProductFindingSeverity::rank(self : ProductFindingSeverity) -> Int32 {
  match self {
    Error => 0
    Warning => 1
    Info => 2
  }
}

///|
pub impl ToJson for ProductFindingSeverity with fn to_json(self) {
  match self {
    Error => Json::string("Error")
    Warning => Json::string("Warning")
    Info => Json::string("Info")
  }
}

///|
pub impl @json.FromJson for ProductFindingSeverity with fn from_json(json, path) {
  match json {
    String("Error") => Error
    String("Warning") => Warning
    String("Info") => Info
    String(other) =>
      raise path.error("unknown ProductFindingSeverity variant \"\{other}\"")
    _ => raise path.error("expected a string for ProductFindingSeverity")
  }
}

///|
/// One validation finding reported by `ProductProfile` on a workspace bundle.
#derive(Eq, Debug)
pub(all) struct ProductFinding {
  rule : String
  severity : ProductFindingSeverity
  bundle_label : String
  document_path : String
  message : String
}

///|
pub impl ToJson for ProductFinding with fn to_json(self) {
  Json::object({
    "rule": Json::string(self.rule),
    "severity": self.severity.to_json(),
    "bundle_label": Json::string(self.bundle_label),
    "document_path": Json::string(self.document_path),
    "message": Json::string(self.message),
  })
}

///|
pub impl @json.FromJson for ProductFinding with fn from_json(json, path) {
  {
    rule: required_field(json, path, "rule"),
    severity: required_field(json, path, "severity"),
    bundle_label: required_field(json, path, "bundle_label"),
    document_path: required_field(json, path, "document_path"),
    message: required_field(json, path, "message"),
  }
}

///|
/// Projected declared products, standalone components, archived records,
/// Recycle Bin entries, local writable bundles, and findings for one workspace.
#derive(Eq, Debug)
pub(all) struct ProductsReport {
  workspace : WorkspaceId
  products : ReadOnlyArray[DeclaredProduct]
  standalone_components : ReadOnlyArray[DeclaredComponent]
  capabilities : ReadOnlyArray[DeclaredCapability]
  archived_products : ReadOnlyArray[ArchivedProductResource]
  archived_components : ReadOnlyArray[ArchivedProductResource]
  archived_capabilities : ReadOnlyArray[ArchivedCapability]
  baseline_policy : PolicyApplicabilitySummary?
  trashed_items : ReadOnlyArray[TrashedProductEntry]
  writable_bundles : ReadOnlyArray[String]
  findings : ReadOnlyArray[ProductFinding]
  problems : ReadOnlyArray[String]
}

///|
pub impl ToJson for ProductsReport with fn to_json(self) {
  let obj : Map[String, Json] = {
    "workspace": self.workspace.to_json(),
    "products": Json::array(
      self.products.iter().map(p => p.to_json()).collect(),
    ),
    "standalone_components": Json::array(
      self.standalone_components.iter().map(c => c.to_json()).collect(),
    ),
    "archived_products": Json::array(
      self.archived_products.iter().map(a => a.to_json()).collect(),
    ),
    "archived_components": Json::array(
      self.archived_components.iter().map(a => a.to_json()).collect(),
    ),
    "trashed_items": Json::array(
      self.trashed_items.iter().map(t => t.to_json()).collect(),
    ),
    "writable_bundles": Json::array(
      self.writable_bundles.iter().map(b => Json::string(b)).collect(),
    ),
    "findings": Json::array(
      self.findings.iter().map(f => f.to_json()).collect(),
    ),
    "problems": Json::array(
      self.problems.iter().map(p => Json::string(p)).collect(),
    ),
  }
  if !self.capabilities.is_empty() {
    obj["capabilities"] = Json::array(
      self.capabilities.iter().map(c => c.to_json()).collect(),
    )
  }
  if !self.archived_capabilities.is_empty() {
    obj["archived_capabilities"] = Json::array(
      self.archived_capabilities.iter().map(c => c.to_json()).collect(),
    )
  }
  if self.baseline_policy is Some(bp) {
    obj["baseline_policy"] = bp.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ProductsReport with fn from_json(json, path) {
  let products : Array[DeclaredProduct] = required_field(json, path, "products")
  let standalone_components : Array[DeclaredComponent] = required_field(
    json, path, "standalone_components",
  )
  let capabilities : Array[DeclaredCapability] = optional_field(
    json, path, "capabilities",
  ).unwrap_or([])
  let archived_products : Array[ArchivedProductResource] = optional_field(
    json, path, "archived_products",
  ).unwrap_or([])
  let archived_components : Array[ArchivedProductResource] = optional_field(
    json, path, "archived_components",
  ).unwrap_or([])
  let archived_capabilities : Array[ArchivedCapability] = optional_field(
    json, path, "archived_capabilities",
  ).unwrap_or([])
  let trashed_items : Array[TrashedProductEntry] = optional_field(
    json, path, "trashed_items",
  ).unwrap_or([])
  let writable_bundles : Array[String] = optional_field(
    json, path, "writable_bundles",
  ).unwrap_or([])
  let findings : Array[ProductFinding] = required_field(json, path, "findings")
  let problems : Array[String] = required_field(json, path, "problems")
  {
    workspace: required_field(json, path, "workspace"),
    products: ReadOnlyArray::from_array(products),
    standalone_components: ReadOnlyArray::from_array(standalone_components),
    capabilities: ReadOnlyArray::from_array(capabilities),
    archived_products: ReadOnlyArray::from_array(archived_products),
    archived_components: ReadOnlyArray::from_array(archived_components),
    archived_capabilities: ReadOnlyArray::from_array(archived_capabilities),
    baseline_policy: optional_field(json, path, "baseline_policy"),
    trashed_items: ReadOnlyArray::from_array(trashed_items),
    writable_bundles: ReadOnlyArray::from_array(writable_bundles),
    findings: ReadOnlyArray::from_array(findings),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Reply to `list_products`.
#derive(Eq, Debug)
pub(all) enum WorkspaceProducts {
  /// The projected products and standalone components of the workspace.
  Available(ProductsReport)
  /// The server could not inspect the workspace. The text is the reason.
  Unavailable(String)
}

///|
pub impl ToJson for WorkspaceProducts with fn to_json(self) {
  match self {
    Available(report) => Json::object({ "Available": report.to_json() })
    Unavailable(reason) => Json::object({ "Unavailable": Json::string(reason) })
  }
}

///|
pub impl @json.FromJson for WorkspaceProducts with fn from_json(json, path) {
  guard json is Object(cases) else {
    raise path.error("expected an object with one key for WorkspaceProducts")
  }
  let (name, payload, at) = single_case(cases, path, "WorkspaceProducts")
  match name {
    "Available" => Available(@json.from_json(payload, path=at))
    "Unavailable" => Unavailable(@json.from_json(payload, path=at))
    _ => raise at.error("unknown WorkspaceProducts variant \"\{name}\"")
  }
}

///|
pub extend ProductKind with Eq::{not_equal, equal}

///|
pub extend ProductKind with @debug.Debug::{to_repr}

///|
pub extend ProductKind with ToJson::{to_json}

///|
pub extend ProductKind with @json.FromJson::{from_json}

///|
pub extend VersioningStrategy with Eq::{not_equal, equal}

///|
pub extend VersioningStrategy with @debug.Debug::{to_repr}

///|
pub extend VersioningStrategy with ToJson::{to_json}

///|
pub extend VersioningStrategy with @json.FromJson::{from_json}

///|
pub extend ProductLifecycle with Eq::{not_equal, equal}

///|
pub extend ProductLifecycle with @debug.Debug::{to_repr}

///|
pub extend ProductLifecycle with ToJson::{to_json}

///|
pub extend ProductLifecycle with @json.FromJson::{from_json}

///|
pub extend ProductRef with Eq::{not_equal, equal}

///|
pub extend ProductRef with @debug.Debug::{to_repr}

///|
pub extend ProductRef with ToJson::{to_json}

///|
pub extend ProductRef with @json.FromJson::{from_json}

///|
pub extend ResourceAttribute with Eq::{not_equal, equal}

///|
pub extend ResourceAttribute with @debug.Debug::{to_repr}

///|
pub extend ResourceAttribute with ToJson::{to_json}

///|
pub extend ResourceAttribute with @json.FromJson::{from_json}

///|
pub extend ConnectionTargetKind with Eq::{not_equal, equal}

///|
pub extend ConnectionTargetKind with @debug.Debug::{to_repr}

///|
pub extend ConnectionTargetKind with ToJson::{to_json}

///|
pub extend ConnectionTargetKind with @json.FromJson::{from_json}

///|
pub extend ResourceConnection with Eq::{not_equal, equal}

///|
pub extend ResourceConnection with @debug.Debug::{to_repr}

///|
pub extend ResourceConnection with ToJson::{to_json}

///|
pub extend ResourceConnection with @json.FromJson::{from_json}

///|
pub extend CharterSource with Eq::{not_equal, equal}

///|
pub extend CharterSource with @debug.Debug::{to_repr}

///|
pub extend CharterSource with ToJson::{to_json}

///|
pub extend CharterSource with @json.FromJson::{from_json}

///|
pub extend CharterSummary with Eq::{not_equal, equal}

///|
pub extend CharterSummary with @debug.Debug::{to_repr}

///|
pub extend CharterSummary with ToJson::{to_json}

///|
pub extend CharterSummary with @json.FromJson::{from_json}

///|
pub extend CharterStatus with Eq::{not_equal, equal}

///|
pub extend CharterStatus with @debug.Debug::{to_repr}

///|
pub extend CharterStatus with ToJson::{to_json}

///|
pub extend CharterStatus with @json.FromJson::{from_json}

///|
pub extend ProductRequirementDoc with Eq::{not_equal, equal}

///|
pub extend ProductRequirementDoc with @debug.Debug::{to_repr}

///|
pub extend ProductRequirementDoc with ToJson::{to_json}

///|
pub extend ProductRequirementDoc with @json.FromJson::{from_json}

///|
pub extend DeclaredComponent with Eq::{not_equal, equal}

///|
pub extend DeclaredComponent with @debug.Debug::{to_repr}

///|
pub extend DeclaredComponent with ToJson::{to_json}

///|
pub extend DeclaredComponent with @json.FromJson::{from_json}

///|
pub extend DeclaredProduct with Eq::{not_equal, equal}

///|
pub extend DeclaredProduct with @debug.Debug::{to_repr}

///|
pub extend DeclaredProduct with ToJson::{to_json}

///|
pub extend DeclaredProduct with @json.FromJson::{from_json}

///|
pub extend ProductFindingSeverity with Eq::{not_equal, equal}

///|
pub extend ProductFindingSeverity with @debug.Debug::{to_repr}

///|
pub extend ProductFindingSeverity with ToJson::{to_json}

///|
pub extend ProductFindingSeverity with @json.FromJson::{from_json}

///|
pub extend ProductFinding with Eq::{not_equal, equal}

///|
pub extend ProductFinding with @debug.Debug::{to_repr}

///|
pub extend ProductFinding with ToJson::{to_json}

///|
pub extend ProductFinding with @json.FromJson::{from_json}

///|
pub extend ProductsReport with Eq::{not_equal, equal}

///|
pub extend ProductsReport with @debug.Debug::{to_repr}

///|
pub extend ProductsReport with ToJson::{to_json}

///|
pub extend ProductsReport with @json.FromJson::{from_json}

///|
pub extend WorkspaceProducts with Eq::{not_equal, equal}

///|
pub extend WorkspaceProducts with @debug.Debug::{to_repr}

///|
pub extend WorkspaceProducts with ToJson::{to_json}

///|
pub extend WorkspaceProducts with @json.FromJson::{from_json}

///|
pub extend DeclaredType with Eq::{not_equal, equal}

///|
pub extend DeclaredType with @debug.Debug::{to_repr}

///|
pub extend DeclaredType with ToJson::{to_json}

///|
pub extend DeclaredType with @json.FromJson::{from_json}
