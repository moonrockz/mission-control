///|
/// Pure domain types, smart constructors, and reports for `mission-control-tools port`.
/// This package has no I/O. The sibling package `apps/tools/port/git` handles filesystem
/// and isolated Git reads.

///|
/// Why parsing or constructing a port manifest or Git capability path failed.
#derive(Eq, Debug)
pub suberror ManifestError {
  InvalidYaml(String)
  MissingField(section~ : String, field~ : String)
  UnknownKey(section~ : String, key~ : String)
  ExpectedString(field~ : String)
  ExpectedInteger(field~ : String)
  ExpectedMapping(field~ : String)
  ExpectedList(field~ : String)
  UnsupportedFormat(Int64)
  InvalidSourceRepository(String)
  InvalidSourceTag(String)
  InvalidCommitSha(String)
  InvalidCapabilityId(String)
  InvalidStatus(String)
  MissingTarget(source~ : CapabilityId, status~ : String)
  MissingNote(source~ : CapabilityId, status~ : String)
  InvalidNote(String)
  InvalidWaveLabel(String)
  InvalidModuleName(String)
  EmptyModulesList(source~ : CapabilityId)
  DuplicateCapability(CapabilityId)
  InvalidManifestPath(String)
}

///|
/// Human-readable description of a manifest error.
pub fn ManifestError::message(self : ManifestError) -> String {
  match self {
    InvalidYaml(reason) => "invalid YAML in port manifest: \{reason}"
    MissingField(section~, field~) =>
      "missing required field '\{field}' in \{section}"
    UnknownKey(section~, key~) => "unknown key '\{key}' in \{section}"
    ExpectedString(field~) =>
      "expected a string for '\{field}'; quote the value in YAML (for example, \"1.0\")"
    ExpectedInteger(field~) => "expected an integer for '\{field}'"
    ExpectedMapping(field~) => "expected a mapping for '\{field}'"
    ExpectedList(field~) => "expected a list for '\{field}'"
    UnsupportedFormat(value) =>
      "unsupported port manifest format \{value}; expected 1"
    InvalidSourceRepository(raw) =>
      "invalid source.repository '\{raw}': must be a non-empty single-line string without control characters"
    InvalidSourceTag(raw) =>
      "invalid source.tag '\{raw}': must be non-empty without whitespace or control characters"
    InvalidCommitSha(raw) =>
      "invalid commit pin '\{raw}': expected a 40- or 64-character lowercase hexadecimal SHA"
    InvalidCapabilityId(raw) =>
      "invalid capability id '\{raw}': expected a normalized relative path under openspec/specs/"
    InvalidStatus(raw) =>
      "invalid parity status '\{raw}': expected not-started, in-progress, ported, partial, or out-of-scope"
    MissingTarget(source~, status~) =>
      "capability '\{source.text()}' with status '\{status}' requires a target capability"
    MissingNote(source~, status~) =>
      "capability '\{source.text()}' with status '\{status}' requires a non-empty note"
    InvalidNote(raw) => "invalid note '\{raw}': note must not be blank"
    InvalidWaveLabel(raw) =>
      "invalid wave label '\{raw}': must be a non-empty single-line string without control characters"
    InvalidModuleName(raw) =>
      "invalid module name '\{raw}': must be a non-empty single-line string without control characters"
    EmptyModulesList(source~) =>
      "capability '\{source.text()}' has an empty modules list; omit modules or list at least one module"
    DuplicateCapability(cap) =>
      "duplicate source capability '\{cap.text()}' in port manifest"
    InvalidManifestPath(raw) =>
      "invalid manifest path '\{raw}': must be a safe repository-relative path"
  }
}

///|
pub impl Show for ManifestError with fn output(self, logger) {
  logger.write_string(self.message())
}

///|
/// True when `text` contains any ASCII control character (`< 0x20` or `0x7F`).
fn has_ascii_control(text : String) -> Bool {
  for c in text {
    let code = c.to_int()
    if code < 0x20 || code == 0x7F {
      return true
    }
  }
  false
}

///|
/// Port manifest format version (`format: 1`).
#derive(Eq, Debug)
pub struct PortFormat {
  priv value : Int32
}

///|
/// Parse a YAML integer format version; accepts only `1`.
pub fn PortFormat::PortFormat(value : Int64) -> PortFormat raise ManifestError {
  guard value == 1L else { raise UnsupportedFormat(value) }
  { value: 1, }
}

///|
/// Format version 1.
pub fn PortFormat::v1() -> PortFormat {
  { value: 1, }
}

///|
/// The integer version number (`1`).
pub fn PortFormat::value(self : PortFormat) -> Int32 {
  self.value
}

///|
/// Upstream source repository URL or identifier.
#derive(Eq, Debug)
pub struct SourceRepository {
  priv text : String
}

///|
/// Parse a non-empty trimmed source repository string without ASCII control characters.
pub fn SourceRepository::SourceRepository(
  raw : String,
) -> SourceRepository raise ManifestError {
  guard !has_ascii_control(raw) else { raise InvalidSourceRepository(raw) }
  let trimmed = raw.trim(chars=" ").to_owned()
  guard !trimmed.is_empty() else { raise InvalidSourceRepository(raw) }
  { text: trimmed, }
}

///|
/// The canonical trimmed source repository text.
pub fn SourceRepository::text(self : SourceRepository) -> String {
  self.text
}

///|
/// Optional upstream tag recorded alongside the commit pin.
#derive(Eq, Debug)
pub struct SourceTag {
  priv text : String
}

///|
/// Parse a non-empty tag with no whitespace or control characters.
pub fn SourceTag::SourceTag(raw : String) -> SourceTag raise ManifestError {
  guard !raw.is_empty() else { raise InvalidSourceTag(raw) }
  for c in raw {
    let code = c.to_int()
    if code <= 0x20 || code == 0x7F || code == 0xA0 {
      raise InvalidSourceTag(raw)
    }
  }
  { text: raw, }
}

///|
/// The tag text.
pub fn SourceTag::text(self : SourceTag) -> String {
  self.text
}

///|
/// Immutable 40-character (SHA-1) or 64-character (SHA-256) lowercase hex commit SHA.
#derive(Eq, Debug)
pub struct CommitSha {
  priv text : String
}

///|
/// Parse a 40- or 64-character lowercase hexadecimal commit SHA.
pub fn CommitSha::CommitSha(raw : String) -> CommitSha raise ManifestError {
  let len = raw.length()
  guard len == 40 || len == 64 else { raise InvalidCommitSha(raw) }
  for c in raw {
    let is_hex = (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f')
    guard is_hex else { raise InvalidCommitSha(raw) }
  }
  { text: raw, }
}

///|
/// The lowercase hexadecimal commit SHA string.
pub fn CommitSha::text(self : CommitSha) -> String {
  self.text
}

///|
/// Normalized repository-relative OpenSpec capability path under `openspec/specs/`
/// (for example `event-primitives` or `storage/jsonl`).
#derive(Eq, Debug)
pub struct CapabilityId {
  priv text : String
}

///|
/// Parse a normalized OpenSpec capability identifier.
pub fn CapabilityId::CapabilityId(
  raw : String,
) -> CapabilityId raise ManifestError {
  guard !raw.is_empty() && !raw.has_prefix("/") && !raw.has_suffix("/") else {
    raise InvalidCapabilityId(raw)
  }
  for c in raw {
    let code = c.to_int()
    if c == '\\' || c == ':' || code < 0x20 || code == 0x7F {
      raise InvalidCapabilityId(raw)
    }
  }
  for segment in raw.split("/") {
    let seg = segment.to_owned()
    if seg.is_empty() || seg == "." || seg == ".." {
      raise InvalidCapabilityId(raw)
    }
  }
  { text: raw, }
}

///|
/// The normalized capability path text.
pub fn CapabilityId::text(self : CapabilityId) -> String {
  self.text
}

///|
/// The path segments of this capability.
pub fn CapabilityId::segments(self : CapabilityId) -> Array[String] {
  self.text.split("/").map(s => s.to_owned()).collect()
}

///|
/// Repository-relative path to this capability's `spec.md`.
pub fn CapabilityId::spec_relative_path(self : CapabilityId) -> String {
  "openspec/specs/\{self.text}/spec.md"
}

///|
/// Lexical code-unit comparison of two capability identifiers.
pub fn CapabilityId::lexical_compare(
  self : CapabilityId,
  other : CapabilityId,
) -> Int32 {
  self.text.lexical_compare(other.text)
}

///|
/// Non-empty trimmed note required for `partial` and `out-of-scope` capabilities.
#derive(Eq, Debug)
pub struct NonEmptyNote {
  priv text : String
}

///|
/// Parse a non-empty note string. Trims surrounding whitespace and rejects blank text or NUL.
pub fn NonEmptyNote::NonEmptyNote(
  raw : String,
) -> NonEmptyNote raise ManifestError {
  guard !raw.contains("\u{0}") else { raise InvalidNote(raw) }
  let trimmed = raw.trim(chars=" \t\r\n").to_owned()
  guard !trimmed.is_empty() else { raise InvalidNote(raw) }
  { text: trimmed, }
}

///|
/// The trimmed note text.
pub fn NonEmptyNote::text(self : NonEmptyNote) -> String {
  self.text
}

///|
/// Optional wave label on a capability entry (for example `A` or `Wave 1`).
#derive(Eq, Debug)
pub struct WaveLabel {
  priv text : String
}

///|
/// Parse a non-empty single-line wave label without control characters.
pub fn WaveLabel::WaveLabel(raw : String) -> WaveLabel raise ManifestError {
  guard !has_ascii_control(raw) else { raise InvalidWaveLabel(raw) }
  let trimmed = raw.trim(chars=" ").to_owned()
  guard !trimmed.is_empty() else { raise InvalidWaveLabel(raw) }
  { text: trimmed, }
}

///|
/// The trimmed wave label text.
pub fn WaveLabel::text(self : WaveLabel) -> String {
  self.text
}

///|
/// Optional target module name on a capability entry (for example `eventing-core`).
#derive(Eq, Debug)
pub struct ModuleName {
  priv text : String
}

///|
/// Parse a non-empty single-line module name without control characters.
pub fn ModuleName::ModuleName(raw : String) -> ModuleName raise ManifestError {
  guard !has_ascii_control(raw) else { raise InvalidModuleName(raw) }
  let trimmed = raw.trim(chars=" ").to_owned()
  guard !trimmed.is_empty() else { raise InvalidModuleName(raw) }
  { text: trimmed, }
}

///|
/// The trimmed module name text.
pub fn ModuleName::text(self : ModuleName) -> String {
  self.text
}

///|
/// Safe repository-relative path to the port manifest (default `openspec/port.yaml`).
/// Rejects absolute paths, drive prefixes, `\`, `:`, `.` / `..`, control characters,
/// and `.git` metadata segments.
#derive(Eq, Debug)
pub struct ManifestPath {
  priv text : String
}

///|
/// Parse a safe repository-relative manifest path.
pub fn ManifestPath::ManifestPath(
  raw : String,
) -> ManifestPath raise ManifestError {
  guard !raw.is_empty() && !raw.has_prefix("/") && !raw.has_suffix("/") else {
    raise InvalidManifestPath(raw)
  }
  for c in raw {
    let code = c.to_int()
    if c == '\\' || c == ':' || code < 0x20 || code == 0x7F {
      raise InvalidManifestPath(raw)
    }
  }
  for segment in raw.split("/") {
    let seg = segment.to_owned()
    if seg.is_empty() || seg == "." || seg == ".." || seg.to_lower() == ".git" {
      raise InvalidManifestPath(raw)
    }
  }
  { text: raw, }
}

///|
/// Default port manifest path (`openspec/port.yaml`).
pub fn ManifestPath::default() -> ManifestPath {
  { text: "openspec/port.yaml", }
}

///|
/// The normalized repository-relative manifest path.
pub fn ManifestPath::text(self : ManifestPath) -> String {
  self.text
}

///|
/// Path segments of this manifest path.
pub fn ManifestPath::segments(self : ManifestPath) -> Array[String] {
  self.text.split("/").map(s => s.to_owned()).collect()
}

///|
/// Upstream source repository pin recorded in `openspec/port.yaml`.
#derive(Eq, Debug)
pub struct SourcePin {
  priv repository : SourceRepository
  priv tag : SourceTag?
  priv commit : CommitSha
}

///|
/// Construct a validated `SourcePin`.
pub fn SourcePin::SourcePin(
  repository~ : SourceRepository,
  tag~ : SourceTag?,
  commit~ : CommitSha,
) -> SourcePin {
  { repository, tag, commit, }
}

///|
/// Upstream source repository.
pub fn SourcePin::repository(self : SourcePin) -> SourceRepository {
  self.repository
}

///|
/// Optional upstream tag.
pub fn SourcePin::tag(self : SourcePin) -> SourceTag? {
  self.tag
}

///|
/// Immutable pinned commit SHA.
pub fn SourcePin::commit(self : SourcePin) -> CommitSha {
  self.commit
}

///|
/// Discriminated union encoding the exact target and note invariants of each parity status.
/// Optional free-text notes on `NotStarted`, `InProgress`, and `Ported` carry no structural rules.
#derive(Eq, Debug)
pub(all) enum ParityStatus {
  NotStarted(target~ : CapabilityId?, note~ : String?)
  InProgress(target~ : CapabilityId?, note~ : String?)
  Ported(target~ : CapabilityId, note~ : String?)
  Partial(target~ : CapabilityId, note~ : NonEmptyNote)
  OutOfScope(target~ : CapabilityId?, note~ : NonEmptyNote)
}

///|
/// Canonical kebab-case status string in `openspec/port.yaml` and JSON output.
pub fn ParityStatus::name(self : ParityStatus) -> String {
  match self {
    NotStarted(..) => "not-started"
    InProgress(..) => "in-progress"
    Ported(..) => "ported"
    Partial(..) => "partial"
    OutOfScope(..) => "out-of-scope"
  }
}

///|
/// Mapped target capability, if any.
pub fn ParityStatus::target(self : ParityStatus) -> CapabilityId? {
  match self {
    NotStarted(target~, ..)
    | InProgress(target~, ..)
    | OutOfScope(target~, ..) => target
    Ported(target~, ..) | Partial(target~, ..) => Some(target)
  }
}

///|
/// Target capability whose `openspec/specs/<target>/spec.md` must exist on disk
/// (`Some` for `Ported` and `Partial`, `None` otherwise).
pub fn ParityStatus::required_target(self : ParityStatus) -> CapabilityId? {
  match self {
    Ported(target~, ..) | Partial(target~, ..) => Some(target)
    NotStarted(..) | InProgress(..) | OutOfScope(..) => None
  }
}

///|
/// Note text, if present.
pub fn ParityStatus::note_text(self : ParityStatus) -> String? {
  match self {
    NotStarted(note~, ..) | InProgress(note~, ..) | Ported(note~, ..) => note
    Partial(note~, ..) | OutOfScope(note~, ..) => Some(note.text())
  }
}

///|
/// One capability mapping entry in `openspec/port.yaml`.
#derive(Eq, Debug)
pub struct ParityEntry {
  priv source : CapabilityId
  priv status : ParityStatus
  priv wave : WaveLabel?
  priv modules : ReadOnlyArray[ModuleName]
}

///|
/// Construct a validated `ParityEntry`.
pub fn ParityEntry::ParityEntry(
  source~ : CapabilityId,
  status~ : ParityStatus,
  wave~ : WaveLabel? = None,
  modules~ : ReadOnlyArray[ModuleName] = ReadOnlyArray::from_array([]),
) -> ParityEntry {
  { source, status, wave, modules, }
}

///|
/// Source OpenSpec capability identifier.
pub fn ParityEntry::source(self : ParityEntry) -> CapabilityId {
  self.source
}

///|
/// Parity status with its target and note invariants.
pub fn ParityEntry::status(self : ParityEntry) -> ParityStatus {
  self.status
}

///|
/// Optional wave label.
pub fn ParityEntry::wave(self : ParityEntry) -> WaveLabel? {
  self.wave
}

///|
/// Optional target module names (empty when omitted).
pub fn ParityEntry::modules(self : ParityEntry) -> ReadOnlyArray[ModuleName] {
  self.modules
}

///|
/// Parsed and validated `openspec/port.yaml` manifest.
#derive(Eq, Debug)
pub struct PortManifest {
  priv format : PortFormat
  priv source : SourcePin
  priv capabilities : ReadOnlyArray[ParityEntry]
}

///|
/// Construct a `PortManifest`, rejecting duplicate `source` capability entries.
pub fn PortManifest::PortManifest(
  format~ : PortFormat,
  source~ : SourcePin,
  capabilities~ : ReadOnlyArray[ParityEntry],
) -> PortManifest raise ManifestError {
  let seen : Map[String, Bool] = Map([])
  for entry in capabilities {
    let key = entry.source.text()
    if seen.contains(key) {
      raise DuplicateCapability(entry.source)
    }
    seen[key] = true
  }
  { format, source, capabilities, }
}

///|
/// Manifest format version.
pub fn PortManifest::format(self : PortManifest) -> PortFormat {
  self.format
}

///|
/// Upstream source pin.
pub fn PortManifest::source(self : PortManifest) -> SourcePin {
  self.source
}

///|
/// Capability entries as recorded in the manifest.
pub fn PortManifest::capabilities(
  self : PortManifest,
) -> ReadOnlyArray[ParityEntry] {
  self.capabilities
}

///|
/// Sorted unique target capabilities whose `openspec/specs/<target>/spec.md` must exist.
pub fn PortManifest::required_targets(
  self : PortManifest,
) -> ReadOnlyArray[CapabilityId] {
  let seen : Map[String, CapabilityId] = Map([])
  for entry in self.capabilities {
    if entry.status.required_target() is Some(target) {
      seen[target.text()] = target
    }
  }
  let out : Array[CapabilityId] = seen.values().collect()
  out.sort_by((a, b) => a.lexical_compare(b))
  ReadOnlyArray::from_array(out)
}

///|
/// Classification of one drifted source capability between the pinned commit and `--compare`.
#derive(Eq, Debug)
pub(all) enum DriftKind {
  Added
  Modified
  Deleted
}

///|
/// Canonical lowercase JSON/text label of a `DriftKind`.
pub fn DriftKind::as_str(self : DriftKind) -> String {
  match self {
    Added => "added"
    Modified => "modified"
    Deleted => "deleted"
  }
}

///|
/// One source capability whose spec files changed between the source pin and `--compare`.
#derive(Eq, Debug)
pub struct DriftEntry {
  priv capability : CapabilityId
  priv change : DriftKind
}

///|
/// Construct a `DriftEntry`.
pub fn DriftEntry::DriftEntry(
  capability~ : CapabilityId,
  change~ : DriftKind,
) -> DriftEntry {
  { capability, change, }
}

///|
/// Drifted source capability.
pub fn DriftEntry::capability(self : DriftEntry) -> CapabilityId {
  self.capability
}

///|
/// Kind of drift (`Added`, `Modified`, or `Deleted`).
pub fn DriftEntry::change(self : DriftEntry) -> DriftKind {
  self.change
}

///|
/// Resolved `--compare` revision metadata. `equals_pin` is derived from comparing `commit`
/// with the manifest's pinned commit so it cannot contradict the commit SHAs.
#derive(Eq, Debug)
pub struct CompareInfo {
  priv rev : CompareRef
  priv commit : CommitSha
  priv equals_pin : Bool
}

///|
/// Construct a `CompareInfo` against `pinned`.
pub fn CompareInfo::CompareInfo(
  rev~ : CompareRef,
  commit~ : CommitSha,
  pinned~ : CommitSha,
) -> CompareInfo {
  { rev, commit, equals_pin: commit == pinned, }
}

///|
/// User-supplied revision string.
pub fn CompareInfo::rev(self : CompareInfo) -> CompareRef {
  self.rev
}

///|
/// Resolved commit SHA of the compared revision.
pub fn CompareInfo::commit(self : CompareInfo) -> CommitSha {
  self.commit
}

///|
/// True when the compared revision resolves to the exact same commit as `source.commit`.
pub fn CompareInfo::equals_pin(self : CompareInfo) -> Bool {
  self.equals_pin
}

///|
/// One validation or drift problem reported by `port status` or `port check`.
#derive(Eq, Debug)
pub(all) enum PortProblem {
  MissingTargetSpec(source~ : CapabilityId, target~ : CapabilityId)
  SourceDrift(capability~ : CapabilityId, change~ : DriftKind)
  UnknownSourceCapability(capability~ : CapabilityId)
  UnmappedSourceCapability(capability~ : CapabilityId)
}

///|
/// Exact machine-readable problem code for `--json` output.
pub fn PortProblem::code(self : PortProblem) -> String {
  match self {
    MissingTargetSpec(..) => "missing-target-spec"
    SourceDrift(..) => "source-drift"
    UnknownSourceCapability(..) => "unknown-source-capability"
    UnmappedSourceCapability(..) => "unmapped-source-capability"
  }
}

///|
/// Primary capability identifier associated with this problem.
pub fn PortProblem::capability(self : PortProblem) -> CapabilityId {
  match self {
    MissingTargetSpec(source~, ..) => source
    SourceDrift(capability~, ..)
    | UnknownSourceCapability(capability~)
    | UnmappedSourceCapability(capability~) => capability
  }
}

///|
/// Human-readable message describing this problem.
pub fn PortProblem::message(self : PortProblem) -> String {
  match self {
    MissingTargetSpec(source~, target~) =>
      if source == target {
        "missing target spec \{target.spec_relative_path()} for capability '\{source.text()}'"
      } else {
        "missing target spec \{target.spec_relative_path()} for source capability '\{source.text()}'"
      }
    SourceDrift(capability~, change~) =>
      "source drift: capability '\{capability.text()}' \{change.as_str()} after pinned commit"
    UnknownSourceCapability(capability~) =>
      "unknown source capability '\{capability.text()}' not found at pinned commit"
    UnmappedSourceCapability(capability~) =>
      "unmapped source capability '\{capability.text()}' at pinned commit"
  }
}

///|
/// Canonical sort order for problems: `(code, capability)` ascending lexically.
pub fn PortProblem::compare_canonical(
  self : PortProblem,
  other : PortProblem,
) -> Int32 {
  let c = self.code().lexical_compare(other.code())
  if c != 0 {
    return c
  }
  self.capability().lexical_compare(other.capability())
}

///|
/// Parity counts derived from a `PortManifest`. By construction,
/// `total == ported + partial + in_progress + not_started + out_of_scope`.
#derive(Eq, Debug)
pub struct ParityCounts {
  priv total : Int32
  priv ported : Int32
  priv partial : Int32
  priv in_progress : Int32
  priv not_started : Int32
  priv out_of_scope : Int32
}

///|
/// Compute parity counts for `manifest`.
pub fn ParityCounts::of(manifest : PortManifest) -> ParityCounts {
  let mut ported = 0
  let mut partial = 0
  let mut in_progress = 0
  let mut not_started = 0
  let mut out_of_scope = 0
  for entry in manifest.capabilities {
    match entry.status {
      Ported(..) => ported += 1
      Partial(..) => partial += 1
      InProgress(..) => in_progress += 1
      NotStarted(..) => not_started += 1
      OutOfScope(..) => out_of_scope += 1
    }
  }
  let total = ported + partial + in_progress + not_started + out_of_scope
  { total, ported, partial, in_progress, not_started, out_of_scope, }
}

///|
/// Total number of capability entries.
pub fn ParityCounts::total(self : ParityCounts) -> Int32 {
  self.total
}

///|
/// Number of `ported` capabilities.
pub fn ParityCounts::ported(self : ParityCounts) -> Int32 {
  self.ported
}

///|
/// Number of `partial` capabilities.
pub fn ParityCounts::partial(self : ParityCounts) -> Int32 {
  self.partial
}

///|
/// Number of `in-progress` capabilities.
pub fn ParityCounts::in_progress(self : ParityCounts) -> Int32 {
  self.in_progress
}

///|
/// Number of `not-started` capabilities.
pub fn ParityCounts::not_started(self : ParityCounts) -> Int32 {
  self.not_started
}

///|
/// Number of `out-of-scope` capabilities.
pub fn ParityCounts::out_of_scope(self : ParityCounts) -> Int32 {
  self.out_of_scope
}

///|
/// Which `port` subcommand produced a report.
#derive(Eq, Debug)
pub(all) enum PortCommandKind {
  Status
  Check
}

///|
/// Canonical command string in `--json` and text output.
pub fn PortCommandKind::as_str(self : PortCommandKind) -> String {
  match self {
    Status => "port status"
    Check => "port check"
  }
}

///|
/// Immutable parity evaluation report ready for text or JSON rendering.
#derive(Eq, Debug)
pub struct PortReport {
  priv command : PortCommandKind
  priv repository : String
  priv manifest_path : ManifestPath
  priv source : SourcePin
  priv compare : CompareInfo?
  priv counts : ParityCounts
  priv capabilities : ReadOnlyArray[ParityEntry]
  priv drift : ReadOnlyArray[DriftEntry]
  priv problems : ReadOnlyArray[PortProblem]
}

///|
/// Which command produced this report.
pub fn PortReport::command(self : PortReport) -> PortCommandKind {
  self.command
}

///|
/// Repository path string recorded in the report.
pub fn PortReport::repository(self : PortReport) -> String {
  self.repository
}

///|
/// Manifest path recorded in the report.
pub fn PortReport::manifest_path(self : PortReport) -> ManifestPath {
  self.manifest_path
}

///|
/// Upstream source pin.
pub fn PortReport::source(self : PortReport) -> SourcePin {
  self.source
}

///|
/// Compare metadata, if `--compare` was supplied.
pub fn PortReport::compare(self : PortReport) -> CompareInfo? {
  self.compare
}

///|
/// Parity counts.
pub fn PortReport::counts(self : PortReport) -> ParityCounts {
  self.counts
}

///|
/// Capabilities sorted lexically by `source`.
pub fn PortReport::capabilities(
  self : PortReport,
) -> ReadOnlyArray[ParityEntry] {
  self.capabilities
}

///|
/// Drifted source capabilities sorted lexically by `capability`.
pub fn PortReport::drift(self : PortReport) -> ReadOnlyArray[DriftEntry] {
  self.drift
}

///|
/// Problems sorted canonically by `(code, capability)`.
pub fn PortReport::problems(self : PortReport) -> ReadOnlyArray[PortProblem] {
  self.problems
}

///|
/// True when no problems were reported.
pub fn PortReport::ok(self : PortReport) -> Bool {
  self.problems.is_empty()
}
