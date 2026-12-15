// Pure four-target consolidated state store domain model (`STORE-1`, `STORE-2`):
// disjoint stream namespaces on `__mission-control__`, canonical shard parsing,
// and reserved governance capacity quotas protecting `attest/`, `flags/`, and
// `release/` from exhaustion by `wf/` or `factory/`.
//
// Zero I/O, zero ambient clocks; runs identically on wasm, wasm-gc, js, native.

///|
/// Hard `moonrockz/eventing-git` file limit per branch (`tree.mbt:10`).
pub let eventing_git_max_files : Int32 = 1024

///|
/// Hard `moonrockz/eventing-git` blob size limit (`8 MiB`, `tree.mbt:4`).
pub let eventing_git_max_blob_bytes : Int32 = 8388608

///|
/// Hard `moonrockz/eventing-git` total tree limit (`32 MiB`, `tree.mbt:7`).
pub let eventing_git_max_total_bytes : Int32 = 33554432

///|
/// File count reserved exclusively for governance namespaces (`attest/`,
/// `flags/`, `release/`) so non-governance growth cannot starve kill switches
/// or revocations (`STORE-2`, P1-5).
pub let governance_reserved_files : Int32 = 64

///|
/// Byte budget reserved exclusively for governance namespaces (`4 MiB`).
pub let governance_reserved_bytes : Int32 = 4194304

///|
/// Maximum files permitted for non-governance namespaces (`wf/`, `factory/`,
/// plus `manifest.json` and archive blobs `a-*.json`): `1024 - 64 = 960`.
pub let non_governance_max_files : Int32 = eventing_git_max_files -
  governance_reserved_files

///|
/// Maximum bytes permitted for non-governance namespaces (`28 MiB`).
pub let non_governance_max_bytes : Int32 = eventing_git_max_total_bytes -
  governance_reserved_bytes

///|
/// Advisory capacity warning threshold percentage (`75%`).
pub let capacity_warning_percent : Int32 = 75

///|
/// Typed domain errors for the consolidated state store.
#derive(Eq, Debug)
pub(all) suberror StateStoreError {
  InvalidStreamId(input~ : String, rule~ : String)
  NamespaceViolation(
    expected~ : StateNamespace,
    actual~ : StateNamespace,
    stream~ : String,
  )
  NamespaceQuotaExceeded(
    namespace_name~ : StateNamespace,
    metric~ : CapacityMetric,
    projected~ : Int32,
    limit~ : Int32,
  )
  BranchLimitExceeded(
    metric~ : CapacityMetric,
    projected~ : Int32,
    limit~ : Int32,
  )
  InvalidUsageCount(field~ : String, value~ : Int32)
  InvalidShardPeriod(field~ : String, value~ : Int32, rule~ : String)
}

///|
/// Human-readable message for a `StateStoreError`.
pub fn StateStoreError::message(self : StateStoreError) -> String {
  match self {
    InvalidStreamId(input~, rule~) =>
      "invalid state store stream ID '\{input}': \{rule}"
    NamespaceViolation(expected~, actual~, stream~) =>
      "stream '\{stream}' belongs to namespace '\{actual.prefix()}', expected '\{expected.prefix()}'"
    NamespaceQuotaExceeded(namespace_name~, metric~, projected~, limit~) =>
      "namespace '\{namespace_name.prefix()}' exceeded non-governance \{metric.label()} quota (\{projected} > \{limit}); governance reserve protected"
    BranchLimitExceeded(metric~, projected~, limit~) =>
      "state store branch exceeded \{metric.label()} limit (\{projected} > \{limit})"
    InvalidUsageCount(field~, value~) =>
      "invalid usage count for '\{field}': \{value} must be non-negative"
    InvalidShardPeriod(field~, value~, rule~) =>
      "invalid shard period '\{field}'=\{value}: \{rule}"
  }
}

///|
/// Disjoint stream namespaces on `__mission-control__` (`STORE-2`).
#derive(Eq, Compare, Hash, Debug)
pub(all) enum StateNamespace {
  Workflow
  Attest
  Flags
  Release
  Factory
}

///|
/// Canonical slash-terminated stream prefix for a namespace.
pub fn StateNamespace::prefix(self : StateNamespace) -> String {
  match self {
    Workflow => "wf/"
    Attest => "attest/"
    Flags => "flags/"
    Release => "release/"
    Factory => "factory/"
  }
}

///|
/// Constructor-name label for JSON encoding.
pub fn StateNamespace::label(self : StateNamespace) -> String {
  match self {
    Workflow => "Workflow"
    Attest => "Attest"
    Flags => "Flags"
    Release => "Release"
    Factory => "Factory"
  }
}

///|
/// Quota class distinguishing security-critical governance streams from
/// non-governance streams (`STORE-2`).
#derive(Eq, Debug)
pub(all) enum QuotaClass {
  GovernanceReserve
  NonGovernance
}

///|
/// Returns the quota class of a namespace.
pub fn StateNamespace::quota_class(self : StateNamespace) -> QuotaClass {
  match self {
    Attest | Flags | Release => GovernanceReserve
    Workflow | Factory => NonGovernance
  }
}

///|
pub impl ToJson for StateNamespace with fn to_json(self) {
  Json::string(self.label())
}

///|
pub extend StateNamespace with ToJson::{to_json}

///|
pub impl @json.FromJson for StateNamespace with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  match text {
    "Workflow" => Workflow
    "Attest" => Attest
    "Flags" => Flags
    "Release" => Release
    "Factory" => Factory
    _ =>
      raise path.error(
        "\"\{text}\" is not one of: Workflow, Attest, Flags, Release, Factory",
      )
  }
}

///|
/// Capacity metric tracked against `eventing-git` limits and quotas.
#derive(Eq, Debug)
pub(all) enum CapacityMetric {
  Files
  BlobBytes
  TotalBytes
}

///|
/// Human-readable metric label.
pub fn CapacityMetric::label(self : CapacityMetric) -> String {
  match self {
    Files => "Files"
    BlobBytes => "BlobBytes"
    TotalBytes => "TotalBytes"
  }
}

///|
pub impl ToJson for CapacityMetric with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for CapacityMetric with fn from_json(json, path) {
  let text : String = @json.from_json(json, path~)
  match text {
    "Files" => Files
    "BlobBytes" => BlobBytes
    "TotalBytes" => TotalBytes
    _ =>
      raise path.error(
        "\"\{text}\" is not one of: Files, BlobBytes, TotalBytes",
      )
  }
}

///|
fn is_ascii_digit(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn parse_four_digit_year(view : StringView) -> Int32? {
  let mut count = 0
  let mut year = 0
  for c in view {
    if !is_ascii_digit(c) {
      return None
    }
    year = year * 10 + (c.to_int() - '0'.to_int())
    count += 1
  }
  if count != 4 || year < 1970 || year > 9999 {
    None
  } else {
    Some(year)
  }
}

///|
fn is_valid_workflow_discovery_slug(slug : StringView) -> Bool {
  let mut count = 0
  for c in slug {
    let ok = (c >= 'a' && c <= 'z') ||
      (c >= 'A' && c <= 'Z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_' ||
      c == '.' ||
      c == ':'
    if count == 0 {
      let first_ok = (c >= 'a' && c <= 'z') ||
        (c >= 'A' && c <= 'Z') ||
        (c >= '0' && c <= '9')
      if !first_ok {
        return false
      }
    } else if !ok {
      return false
    }
    count += 1
  }
  count >= 1 && count <= 96
}

///|
/// Validated canonical stream identifier on `__mission-control__`.
#derive(Eq, Compare, Hash, Debug)
pub struct StateStreamId {
  priv text : String
  priv ns : StateNamespace
}

///|
/// Parses a raw stream identifier into a validated `StateStreamId`.
pub fn StateStreamId::StateStreamId(
  text : String,
) -> StateStreamId raise StateStoreError {
  ignore(
    @eventing.StreamId(text) catch {
      err => raise InvalidStreamId(input=text, rule=@debug.to_string(err))
    },
  )
  if text == "wf/links" {
    return { text, ns: Workflow, }
  }
  if text.has_prefix("wf/d/") {
    let slug = text[5:]
    if is_valid_workflow_discovery_slug(slug) {
      return { text, ns: Workflow, }
    }
    raise InvalidStreamId(
      input=text,
      rule="workflow discovery stream must have format 'wf/d/<id>'",
    )
  }
  if text.has_prefix("attest/") {
    let rest = text[7:]
    if parse_four_digit_year(rest) is Some(_) {
      return { text, ns: Attest, }
    }
    raise InvalidStreamId(
      input=text,
      rule="attestation stream must have yearly shard format 'attest/<YYYY>' (1970..9999)",
    )
  }
  if text == "flags/ledger" {
    return { text, ns: Flags, }
  }
  if text == "release/ledger" {
    return { text, ns: Release, }
  }
  if text.has_prefix("factory/") {
    let rest = text[8:]
    if rest.length() == 7 {
      let year_part = rest[:4]
      let sep = rest[4:6]
      let q = rest[6:7]
      if parse_four_digit_year(year_part) is Some(_) &&
        sep == "-q" &&
        (q == "1" || q == "2" || q == "3" || q == "4") {
        return { text, ns: Factory, }
      }
    }
    raise InvalidStreamId(
      input=text,
      rule="factory stream must have quarterly shard format 'factory/<YYYY>-q<1..4>'",
    )
  }
  raise InvalidStreamId(
    input=text,
    rule="stream must belong to one of: wf/, attest/<YYYY>, flags/ledger, release/ledger, factory/<YYYY>-q<1..4>",
  )
}

///|
/// Constructs a yearly attestation shard stream (`attest/<YYYY>`).
pub fn StateStreamId::attest_year(
  year : Int32,
) -> StateStreamId raise StateStoreError {
  guard year >= 1970 && year <= 9999 else {
    raise InvalidShardPeriod(
      field="year",
      value=year,
      rule="must be between 1970 and 9999",
    )
  }
  { text: "attest/\{year}", ns: Attest, }
}

///|
/// Returns the singleton feature flags stream (`flags/ledger`).
pub fn StateStreamId::flags_ledger() -> StateStreamId {
  { text: "flags/ledger", ns: Flags, }
}

///|
/// Returns the singleton release channel stream (`release/ledger`).
pub fn StateStreamId::release_ledger() -> StateStreamId {
  { text: "release/ledger", ns: Release, }
}

///|
/// Constructs a quarterly factory shard stream (`factory/<YYYY>-q<1..4>`).
pub fn StateStreamId::factory_quarter(
  year : Int32,
  quarter : Int32,
) -> StateStreamId raise StateStoreError {
  guard year >= 1970 && year <= 9999 else {
    raise InvalidShardPeriod(
      field="year",
      value=year,
      rule="must be between 1970 and 9999",
    )
  }
  guard quarter >= 1 && quarter <= 4 else {
    raise InvalidShardPeriod(
      field="quarter",
      value=quarter,
      rule="must be between 1 and 4",
    )
  }
  { text: "factory/\{year}-q\{quarter}", ns: Factory, }
}

///|
/// Returns the canonical stream ID text.
pub fn StateStreamId::as_str(self : StateStreamId) -> String {
  self.text
}

///|
/// Returns the owning `StateNamespace`.
pub fn StateStreamId::namespace_of(self : StateStreamId) -> StateNamespace {
  self.ns
}

///|
/// Converts to an `@eventing.StreamId`.
pub fn StateStreamId::to_eventing_stream_id(
  self : StateStreamId,
) -> @eventing.StreamId {
  @eventing.StreamId(self.text) catch {
    _ => abort("validated StateStreamId is always a valid StreamId")
  }
}

///|
/// Verifies that `self` belongs to `expected`, raising `NamespaceViolation`
/// otherwise.
pub fn StateStreamId::require_namespace(
  self : StateStreamId,
  expected : StateNamespace,
) -> Unit raise StateStoreError {
  guard self.ns == expected else {
    raise NamespaceViolation(expected~, actual=self.ns, stream=self.text)
  }
}

///|
pub impl Show for StateStreamId with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// Snapshot of current `__mission-control__` tree usage split by quota class.
#derive(Eq, Debug)
pub struct StateStoreUsage {
  priv governance_files : Int32
  priv governance_bytes : Int32
  priv non_governance_files : Int32
  priv non_governance_bytes : Int32
  priv largest_blob_bytes : Int32
}

///|
/// Smart constructor validating non-negative usage counts.
pub fn StateStoreUsage::StateStoreUsage(
  governance_files~ : Int32,
  governance_bytes~ : Int32,
  non_governance_files~ : Int32,
  non_governance_bytes~ : Int32,
  largest_blob_bytes~ : Int32,
) -> StateStoreUsage raise StateStoreError {
  guard governance_files >= 0 else {
    raise InvalidUsageCount(field="governance_files", value=governance_files)
  }
  guard governance_bytes >= 0 else {
    raise InvalidUsageCount(field="governance_bytes", value=governance_bytes)
  }
  guard non_governance_files >= 0 else {
    raise InvalidUsageCount(
      field="non_governance_files",
      value=non_governance_files,
    )
  }
  guard non_governance_bytes >= 0 else {
    raise InvalidUsageCount(
      field="non_governance_bytes",
      value=non_governance_bytes,
    )
  }
  guard largest_blob_bytes >= 0 else {
    raise InvalidUsageCount(
      field="largest_blob_bytes",
      value=largest_blob_bytes,
    )
  }
  {
    governance_files,
    governance_bytes,
    non_governance_files,
    non_governance_bytes,
    largest_blob_bytes,
  }
}

///|
/// Empty state store usage snapshot (1 `manifest.json` counted in non-governance
/// overhead when published, or 0 for an uninitialized journal).
pub fn StateStoreUsage::empty() -> StateStoreUsage {
  {
    governance_files: 0,
    governance_bytes: 0,
    non_governance_files: 0,
    non_governance_bytes: 0,
    largest_blob_bytes: 0,
  }
}

///|
pub fn StateStoreUsage::governance_files(self : StateStoreUsage) -> Int32 {
  self.governance_files
}

///|
pub fn StateStoreUsage::governance_bytes(self : StateStoreUsage) -> Int32 {
  self.governance_bytes
}

///|
pub fn StateStoreUsage::non_governance_files(self : StateStoreUsage) -> Int32 {
  self.non_governance_files
}

///|
pub fn StateStoreUsage::non_governance_bytes(self : StateStoreUsage) -> Int32 {
  self.non_governance_bytes
}

///|
pub fn StateStoreUsage::largest_blob_bytes(self : StateStoreUsage) -> Int32 {
  self.largest_blob_bytes
}

///|
fn clamp_i64_to_i32(v : Int64) -> Int32 {
  if v > 2147483647L {
    2147483647
  } else if v < 0L {
    0
  } else {
    v.to_int()
  }
}

///|
pub fn StateStoreUsage::total_files(self : StateStoreUsage) -> Int32 {
  clamp_i64_to_i32(
    self.governance_files.to_int64() + self.non_governance_files.to_int64(),
  )
}

///|
pub fn StateStoreUsage::total_bytes(self : StateStoreUsage) -> Int32 {
  clamp_i64_to_i32(
    self.governance_bytes.to_int64() + self.non_governance_bytes.to_int64(),
  )
}

///|
/// One advisory capacity warning emitted at or above 75 percent usage.
#derive(Eq, Debug)
pub(all) struct CapacityWarning {
  metric : CapacityMetric
  used : Int32
  limit : Int32
  percent : Int32
}

///|
/// Capacity health classification for `state-store status` and `doctor`.
#derive(Eq, Debug)
pub(all) enum CapacityStatus {
  Healthy
  Warning(warnings~ : ReadOnlyArray[CapacityWarning])
}

///|
/// Complete read-only capacity evaluation for `__mission-control__`.
#derive(Eq, Debug)
pub(all) struct CapacityReport {
  usage : StateStoreUsage
  max_files : Int32
  max_blob_bytes : Int32
  max_total_bytes : Int32
  governance_reserved_files : Int32
  governance_reserved_bytes : Int32
  status : CapacityStatus
}

///|
fn percent_of(used : Int32, limit : Int32) -> Int32 {
  if limit <= 0 {
    100
  } else {
    (used.to_int64() * 100L / limit.to_int64()).to_int()
  }
}

///|
/// Evaluates capacity warnings (>= 75% of file, blob, or total tree limits).
pub fn evaluate_capacity(usage : StateStoreUsage) -> CapacityReport {
  let warnings : Array[CapacityWarning] = []
  let files_pct = percent_of(usage.total_files(), eventing_git_max_files)
  if files_pct >= capacity_warning_percent {
    warnings.push({
      metric: Files,
      used: usage.total_files(),
      limit: eventing_git_max_files,
      percent: files_pct,
    })
  }
  let blob_pct = percent_of(
    usage.largest_blob_bytes(),
    eventing_git_max_blob_bytes,
  )
  if blob_pct >= capacity_warning_percent {
    warnings.push({
      metric: BlobBytes,
      used: usage.largest_blob_bytes(),
      limit: eventing_git_max_blob_bytes,
      percent: blob_pct,
    })
  }
  let total_pct = percent_of(usage.total_bytes(), eventing_git_max_total_bytes)
  if total_pct >= capacity_warning_percent {
    warnings.push({
      metric: TotalBytes,
      used: usage.total_bytes(),
      limit: eventing_git_max_total_bytes,
      percent: total_pct,
    })
  }
  let status : CapacityStatus = if warnings.is_empty() {
    Healthy
  } else {
    Warning(warnings=ReadOnlyArray::from_array(warnings))
  }
  {
    usage,
    max_files: eventing_git_max_files,
    max_blob_bytes: eventing_git_max_blob_bytes,
    max_total_bytes: eventing_git_max_total_bytes,
    governance_reserved_files,
    governance_reserved_bytes,
    status,
  }
}

///|
/// Pure admission check enforcing both `eventing-git` branch limits and the
/// reserved governance quota (`STORE-2`, P1-5).
///
/// Non-governance writes (`wf/`, `factory/`) are capped at `960` files and
/// `28 MiB` so governance writes (`attest/`, `flags/`, `release/`) always retain
/// their reserved `64` files and `4 MiB` for kill switches and revocations.
pub fn admit_write(
  usage : StateStoreUsage,
  stream : StateStreamId,
  is_new_stream~ : Bool,
  projected_blob_bytes~ : Int32,
  delta_bytes~ : Int32,
) -> StateStoreUsage raise StateStoreError {
  guard projected_blob_bytes >= 0 else {
    raise InvalidUsageCount(
      field="projected_blob_bytes",
      value=projected_blob_bytes,
    )
  }
  guard delta_bytes >= 0 else {
    raise InvalidUsageCount(field="delta_bytes", value=delta_bytes)
  }
  guard projected_blob_bytes <= eventing_git_max_blob_bytes else {
    raise BranchLimitExceeded(
      metric=BlobBytes,
      projected=projected_blob_bytes,
      limit=eventing_git_max_blob_bytes,
    )
  }
  let file_delta = if is_new_stream { 1 } else { 0 }
  let next_total_files_i64 = usage.governance_files.to_int64() +
    usage.non_governance_files.to_int64() +
    file_delta.to_int64()
  guard next_total_files_i64 <= eventing_git_max_files.to_int64() else {
    raise BranchLimitExceeded(
      metric=Files,
      projected=clamp_i64_to_i32(next_total_files_i64),
      limit=eventing_git_max_files,
    )
  }
  let next_total_bytes_i64 = usage.governance_bytes.to_int64() +
    usage.non_governance_bytes.to_int64() +
    delta_bytes.to_int64()
  guard next_total_bytes_i64 <= eventing_git_max_total_bytes.to_int64() else {
    raise BranchLimitExceeded(
      metric=TotalBytes,
      projected=clamp_i64_to_i32(next_total_bytes_i64),
      limit=eventing_git_max_total_bytes,
    )
  }
  let next_largest_blob = if projected_blob_bytes > usage.largest_blob_bytes {
    projected_blob_bytes
  } else {
    usage.largest_blob_bytes
  }
  match stream.namespace_of().quota_class() {
    NonGovernance => {
      let next_ng_files = usage.non_governance_files + file_delta
      guard next_ng_files <= non_governance_max_files else {
        raise NamespaceQuotaExceeded(
          namespace_name=stream.namespace_of(),
          metric=Files,
          projected=next_ng_files,
          limit=non_governance_max_files,
        )
      }
      let next_ng_bytes = usage.non_governance_bytes + delta_bytes
      guard next_ng_bytes <= non_governance_max_bytes else {
        raise NamespaceQuotaExceeded(
          namespace_name=stream.namespace_of(),
          metric=TotalBytes,
          projected=next_ng_bytes,
          limit=non_governance_max_bytes,
        )
      }
      {
        ..usage,
        non_governance_files: next_ng_files,
        non_governance_bytes: next_ng_bytes,
        largest_blob_bytes: next_largest_blob,
      }
    }
    GovernanceReserve =>
      {
        ..usage,
        governance_files: usage.governance_files + file_delta,
        governance_bytes: usage.governance_bytes + delta_bytes,
        largest_blob_bytes: next_largest_blob,
      }
  }
}
