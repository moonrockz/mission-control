///|
/// Maximum number of rule packs and standalone `.rego` policies admitted into
/// one rule plan (`ADMIT-1`).
pub let admission_max_sources : Int32 = 256

///|
/// Maximum UTF-8 byte length of one rule pack or standalone `.rego` policy
/// (`ADMIT-1`).
pub let admission_max_source_bytes : Int64 = 262144L

///|
/// Maximum number of Rego classifiers admitted from rule packs and standalone
/// `.rego` policies in one rule plan (`ADMIT-1`).
pub let admission_max_rego_classifiers : Int32 = 128

///|
/// Raised when constructing a `SourceByteSize` with a negative byte count.
#derive(Eq, Debug)
pub(all) suberror SourceByteSizeError {
  NegativeByteSize(Int64)
}

///|
/// Non-negative byte size reported for a candidate rule source before reading
/// its text.
#derive(Eq, Compare, Hash, Debug)
struct SourceByteSize {
  bytes : Int64
}

///|
/// Creates a non-negative `SourceByteSize`. Raises `NegativeByteSize` when
/// `bytes < 0L`.
pub fn SourceByteSize::SourceByteSize(
  bytes : Int64,
) -> SourceByteSize raise SourceByteSizeError {
  guard bytes >= 0L else { raise NegativeByteSize(bytes) }
  { bytes, }
}

///|
/// Returns the non-negative byte count.
pub fn SourceByteSize::bytes(self : SourceByteSize) -> Int64 {
  self.bytes
}

///|
/// The kind of rule source offered to the admission-limited plan loader.
#derive(Eq, Debug)
pub(all) enum CandidateSourceKind {
  /// A YAML rule pack file.
  YamlPack
  /// A standalone `.rego` policy file.
  StandaloneRego
}

///|
/// A candidate rule pack or standalone `.rego` policy offered to the plan
/// loader before reading or compiling its text. Its layer is determined by
/// its position in `PlanSourceCandidates`, making out-of-order layers
/// unrepresentable.
struct CandidateSource {
  /// Non-blank display path of the source, as named by configuration, a
  /// bundle, or the command line.
  origin : PackOrigin
  /// Whether this source is a YAML rule pack or a standalone `.rego` policy.
  kind : CandidateSourceKind
  /// Non-negative byte size reported by the file system before reading.
  size : SourceByteSize
  /// Lazy reader that returns the UTF-8 source text when opened.
  read_text : () -> Result[String, String]
}

///|
/// Creates a candidate rule source for admission-limited plan loading.
pub fn CandidateSource::CandidateSource(
  origin~ : PackOrigin,
  kind~ : CandidateSourceKind,
  size~ : SourceByteSize,
  read_text~ : () -> Result[String, String],
) -> CandidateSource {
  { origin, kind, size, read_text, }
}

///|
/// Returns the display origin of this candidate source.
pub fn CandidateSource::origin(self : CandidateSource) -> PackOrigin {
  self.origin
}

///|
/// Returns whether this candidate source is a YAML rule pack or standalone
/// `.rego` policy.
pub fn CandidateSource::kind(self : CandidateSource) -> CandidateSourceKind {
  self.kind
}

///|
/// Returns the pre-read byte size reported for this candidate source.
pub fn CandidateSource::size(self : CandidateSource) -> SourceByteSize {
  self.size
}

///|
pub impl @debug.Debug for CandidateSource with fn to_repr(self) {
  @debug.Repr::ctor("CandidateSource", [
    (Some("origin"), @debug.Repr(self.origin)),
    (Some("kind"), @debug.Repr(self.kind)),
    (Some("size"), @debug.Repr(self.size)),
  ])
}

///|
/// Candidate rule sources grouped strictly by layer so `load_plan_sources`
/// always evaluates the policy root, then each bundle layer in order, then the
/// command line (`ADMIT-1`).
#derive(Debug)
pub struct PlanSourceCandidates {
  priv root : ReadOnlyArray[CandidateSource]
  priv bundles : ReadOnlyArray[
    (@okf.BundleLabel, ReadOnlyArray[CandidateSource]),
  ]
  priv command_line : ReadOnlyArray[CandidateSource]
}

///|
/// Creates a per-layer candidate set for admission-limited plan loading.
pub fn PlanSourceCandidates::PlanSourceCandidates(
  root~ : ReadOnlyArray[CandidateSource] = [],
  bundles~ : ReadOnlyArray[(@okf.BundleLabel, ReadOnlyArray[CandidateSource])] = [],
  command_line~ : ReadOnlyArray[CandidateSource] = [],
) -> PlanSourceCandidates {
  { root, bundles, command_line, }
}

///|
/// Candidate sources from the policy root.
pub fn PlanSourceCandidates::root(
  self : PlanSourceCandidates,
) -> ReadOnlyArray[CandidateSource] {
  self.root
}

///|
/// Candidate sources from each bundle layer, in plan order.
pub fn PlanSourceCandidates::bundles(
  self : PlanSourceCandidates,
) -> ReadOnlyArray[(@okf.BundleLabel, ReadOnlyArray[CandidateSource])] {
  self.bundles
}

///|
/// Candidate sources from the command line.
pub fn PlanSourceCandidates::command_line(
  self : PlanSourceCandidates,
) -> ReadOnlyArray[CandidateSource] {
  self.command_line
}

///|
/// Raised when constructing a `ClassifierCount` with a negative count.
#derive(Eq, Debug)
pub(all) suberror ClassifierCountError {
  NegativeClassifierCount(Int32)
}

///|
/// Non-negative number of Rego classifiers compiled from one rule source.
#derive(Eq, Compare, Hash, Debug)
struct ClassifierCount {
  count : Int32
}

///|
/// Creates a non-negative `ClassifierCount`. Raises `NegativeClassifierCount`
/// when `count < 0`.
pub fn ClassifierCount::ClassifierCount(
  count : Int32,
) -> ClassifierCount raise ClassifierCountError {
  guard count >= 0 else { raise NegativeClassifierCount(count) }
  { count, }
}

///|
/// Returns a zero `ClassifierCount`.
pub fn ClassifierCount::zero() -> ClassifierCount {
  { count: 0, }
}

///|
/// Returns the non-negative classifier count.
pub fn ClassifierCount::count(self : ClassifierCount) -> Int32 {
  self.count
}

///|
/// The typed reason why the plan loader refused a candidate source.
#derive(Eq, Debug)
pub enum AdmissionRefusal {
  /// The candidate exceeded the maximum number of sources in one rule plan.
  TooManySources(limit~ : Int32)
  /// The candidate text exceeded the maximum byte length for one source.
  SourceTooLarge(size~ : SourceByteSize, limit_bytes~ : Int64)
  /// Admitting the candidate would exceed the maximum number of Rego
  /// classifiers in one rule plan.
  TooManyRegoClassifiers(count~ : Int32, limit~ : Int32)
  /// Admitting the candidate would exceed the maximum number of extension
  /// classifiers in one rule plan.
  TooManyExtensionClassifiers(count~ : Int32, limit~ : Int32)
  /// Admitting the candidate would exceed the maximum number of rules with an
  /// extension check in one rule plan.
  TooManyExtensionChecks(count~ : Int32, limit~ : Int32)
  /// Reading the candidate text failed. Free text states the cause.
  ReadFailed(String)
  /// Parsing or compiling the candidate text failed. Free text states the
  /// cause.
  ParseOrCompileFailed(String)
  /// Parsing or compiling a YAML rule pack or standalone `.rego` policy failed
  /// with a structured `PackError` (preserving its exact line and problem).
  PackOrRegoError(PackError)
}

///|
/// Formats a human-readable refusal message that names the source origin and
/// the exact limit or failure cause.
pub fn AdmissionRefusal::message(
  self : AdmissionRefusal,
  origin : PackOrigin,
) -> String {
  let path = origin.to_string()
  match self {
    TooManySources(limit~) =>
      "\{path}: rule plan exceeds the limit of \{limit} sources"
    SourceTooLarge(size~, limit_bytes~) =>
      "\{path}: source is \{size.bytes()} bytes, which exceeds the limit of \{limit_bytes} bytes"
    TooManyRegoClassifiers(count~, limit~) =>
      "\{path}: rule plan would have \{count} Rego classifiers, which exceeds the limit of \{limit} Rego classifiers"
    TooManyExtensionClassifiers(count~, limit~) =>
      "\{path}: rule plan would have \{count} extension classifiers, which exceeds the limit of \{limit} extension classifiers"
    TooManyExtensionChecks(count~, limit~) =>
      "\{path}: rule plan would have \{count} extension checks, which exceeds the limit of \{limit} extension checks"
    ReadFailed(reason) => "\{path}: source cannot be read: \{reason}"
    ParseOrCompileFailed(reason) => "\{path}: \{reason}"
    PackOrRegoError(PackError(line~, problem~)) =>
      "\{path}:\{line}: \{problem.message()}"
  }
}

///|
/// A candidate source that the plan loader refused at admission, read, or
/// compilation time.
#derive(Eq, Debug)
pub struct RefusedSource {
  /// Display origin of the refused source.
  origin : PackOrigin
  /// The rule layer that owned the refused source.
  layer : LayerOrigin
  /// Whether the refused source was a YAML rule pack or standalone `.rego`
  /// policy.
  kind : CandidateSourceKind
  /// The typed reason why the loader refused this source.
  refusal : AdmissionRefusal
}

///|
/// Returns the human-readable refusal message for this source, naming its
/// origin and exact limit or cause.
pub fn RefusedSource::message(self : RefusedSource) -> String {
  self.refusal.message(self.origin)
}

///|
/// Converts this refused source into an OKF pack issue for reporting under
/// `rule-pack-invalid`.
pub fn RefusedSource::to_issue(self : RefusedSource) -> @knowledge.Issue {
  @knowledge.Issue::pack(self.origin.to_string(), self.message())
}

///|
/// Converts this refused source into an invalid `RuleSource` carrying a typed
/// `AdmissionRefused` `PackError`, so merging it into a `RulePlan` reports
/// `rule-pack-invalid` and records policy-root refusals in
/// `RulePlan::failed_root_sources()`.
pub fn RefusedSource::to_rule_source(self : RefusedSource) -> RuleSource {
  let err = match self.refusal {
    PackOrRegoError(pe) => pe
    _ => PackError(line=1, problem=AdmissionRefused(self.message()))
  }
  match self.kind {
    YamlPack => PackSource(Invalid(self.origin, err))
    StandaloneRego => RegoSource(Invalid(self.origin, err))
  }
}

///|
/// A candidate source that passed every admission limit and compiled.
#derive(Eq, Debug)
pub struct AdmittedSource[T] {
  /// Display origin of the admitted source.
  origin : PackOrigin
  /// The rule layer that owns this source.
  layer : LayerOrigin
  /// Whether this source is a YAML rule pack or standalone `.rego` policy.
  kind : CandidateSourceKind
  /// The compiled representation returned by the caller's compiler callback.
  compiled : T
  /// Number of Rego classifiers counted in this source.
  classifier_count : ClassifierCount
}

///|
/// One per-slot outcome in exact rule-plan order (`Admitted` or `Refused`).
#derive(Eq, Debug)
pub(all) enum LoadedCandidate[T] {
  Admitted(AdmittedSource[T])
  Refused(RefusedSource)
}

///|
/// Outcome of loading all candidate sources of a rule plan under `ADMIT-1`
/// admission limits.
#derive(Eq, Debug)
pub struct PlanLoadResult[T] {
  /// Sources that passed every admission limit and compiled, in plan order.
  admitted : ReadOnlyArray[AdmittedSource[T]]
  /// Every source refused at admission, read, or compilation time, in plan
  /// order.
  refused : ReadOnlyArray[RefusedSource]
  /// Refused sources whose layer is `PolicyRoot`, for
  /// `RulePlan::failed_root_sources()`.
  failed_root_sources : ReadOnlyArray[RefusedSource]
  /// Every candidate's outcome (`Admitted` or `Refused`) in exact slot order,
  /// allowing callers to preserve layer ordering even with duplicate origins.
  entries : ReadOnlyArray[LoadedCandidate[T]]
}

///|
fn loader_utf8_byte_len(text : String) -> Int64 {
  let mut total = 0L
  for ch in text {
    let cp = ch.to_int()
    if cp <= 0x7F {
      total += 1L
    } else if cp <= 0x7FF {
      total += 2L
    } else if cp <= 0xFFFF {
      total += 3L
    } else {
      total += 4L
    }
  }
  total
}

///|
/// Counts `classify:` entries in a YAML rule pack that declare a `rego:` key,
/// without compiling any Rego module. Returns `0` when the YAML cannot be
/// parsed or does not have a valid `classify:` sequence so that normal pack
/// parsing reports the syntax or schema error.
pub fn count_yaml_pack_rego_classifiers(text : String) -> Int32 {
  let tree = parse_tree(text) catch { _ => return 0 }
  guard tree is Some(Mapping(entries, _)) else { return 0 }
  guard get(entries, "classify") is Some(Seq(items, _)) else { return 0 }
  let mut count = 0
  for item in items {
    if item is Mapping(rule_entries, _) && get(rule_entries, "rego") is Some(_) {
      count += 1
    }
  }
  count
}

///|
/// Counts rules in a standalone `.rego` policy that declare
/// `custom.okf.classifier` in rule-scope `# METADATA`, without compiling the
/// Rego module. Returns `0` when the module cannot be parsed so that normal
/// policy loading reports the syntax error.
pub fn count_rego_policy_classifiers(text : String) -> Int32 {
  if text.trim(chars=" \t\r\n").is_empty() {
    return 0
  }
  let mod = @rego.parse_module(text) catch { _ => return 0 }
  let mut count = 0
  for ast_rule in mod.rules() {
    for ann in ast_rule.annotations() {
      if ann.scope() != @ast.AnnotationScope::Rule {
        continue
      }
      let okf_meta = metadata_map_get(ann.custom(), "okf")
      if metadata_map_get(okf_meta, "classifier") is Some(_) {
        count += 1
      }
    }
  }
  count
}

///|
fn loader_count_classifiers(
  candidate : CandidateSource,
  text : String,
) -> Int32 {
  match candidate.kind {
    YamlPack => count_yaml_pack_rego_classifiers(text)
    StandaloneRego => count_rego_policy_classifiers(text)
  }
}

///|
fn[T] loader_record_refusal(
  candidate : CandidateSource,
  layer : LayerOrigin,
  refusal : AdmissionRefusal,
  refused : Array[RefusedSource],
  failed_root_sources : Array[RefusedSource],
  entries : Array[LoadedCandidate[T]],
) -> Unit {
  let entry : RefusedSource = {
    origin: candidate.origin,
    layer,
    kind: candidate.kind,
    refusal,
  }
  refused.push(entry)
  entries.push(Refused(entry))
  if layer == PolicyRoot {
    failed_root_sources.push(entry)
  }
}

///|
fn[T] loader_admit_one(
  candidate : CandidateSource,
  layer : LayerOrigin,
  slot_index : Int32,
  total_classifiers : Int32,
  compile : (CandidateSource, LayerOrigin, String) -> Result[
    (T, ClassifierCount),
    AdmissionRefusal,
  ],
  admitted : Array[AdmittedSource[T]],
  refused : Array[RefusedSource],
  failed_root_sources : Array[RefusedSource],
  entries : Array[LoadedCandidate[T]],
) -> Int32 {
  // Rule 1: 256 source slots; every candidate consumes a slot.
  if slot_index >= admission_max_sources {
    loader_record_refusal(
      candidate,
      layer,
      TooManySources(limit=admission_max_sources),
      refused,
      failed_root_sources,
      entries,
    )
    return total_classifiers
  }
  // Rule 2: 262,144 byte limit checked before opening/reading.
  if candidate.size.bytes() > admission_max_source_bytes {
    loader_record_refusal(
      candidate,
      layer,
      SourceTooLarge(
        size=candidate.size,
        limit_bytes=admission_max_source_bytes,
      ),
      refused,
      failed_root_sources,
      entries,
    )
    return total_classifiers
  }
  // Rule 3: read text and re-check UTF-8 byte length defensively.
  let text = match (candidate.read_text)() {
    Ok(s) => s
    Err(msg) => {
      loader_record_refusal(
        candidate,
        layer,
        ReadFailed(msg),
        refused,
        failed_root_sources,
        entries,
      )
      return total_classifiers
    }
  }
  let actual_bytes = loader_utf8_byte_len(text)
  if actual_bytes > admission_max_source_bytes {
    let actual_size : SourceByteSize = { bytes: actual_bytes, }
    loader_record_refusal(
      candidate,
      layer,
      SourceTooLarge(size=actual_size, limit_bytes=admission_max_source_bytes),
      refused,
      failed_root_sources,
      entries,
    )
    return total_classifiers
  }
  // Rule 4: count Rego classifiers from real YAML/Rego metadata before compiling.
  let classifier_count = loader_count_classifiers(candidate, text)
  let projected = total_classifiers.to_int64() + classifier_count.to_int64()
  if projected > admission_max_rego_classifiers.to_int64() {
    let reported_count = if projected > 2147483647L {
      2147483647
    } else {
      projected.to_int()
    }
    loader_record_refusal(
      candidate,
      layer,
      TooManyRegoClassifiers(
        count=reported_count,
        limit=admission_max_rego_classifiers,
      ),
      refused,
      failed_root_sources,
      entries,
    )
    return total_classifiers
  }
  // Rule 5: compile, verify actual compiled classifier count against the
  // 128-classifier cap, and commit only on success.
  match compile(candidate, layer, text) {
    Ok((compiled, actual)) => {
      let actual_count = actual.count()
      let effective_count = if actual_count > classifier_count {
        actual_count
      } else {
        classifier_count
      }
      let actual_projected = total_classifiers.to_int64() +
        effective_count.to_int64()
      if actual_projected > admission_max_rego_classifiers.to_int64() {
        let reported_count = if actual_projected > 2147483647L {
          2147483647
        } else {
          actual_projected.to_int()
        }
        loader_record_refusal(
          candidate,
          layer,
          TooManyRegoClassifiers(
            count=reported_count,
            limit=admission_max_rego_classifiers,
          ),
          refused,
          failed_root_sources,
          entries,
        )
        return total_classifiers
      }
      let adm : AdmittedSource[T] = {
        origin: candidate.origin,
        layer,
        kind: candidate.kind,
        compiled,
        classifier_count: { count: effective_count, },
      }
      admitted.push(adm)
      entries.push(Admitted(adm))
      total_classifiers + effective_count
    }
    Err(refusal) => {
      loader_record_refusal(
        candidate, layer, refusal, refused, failed_root_sources, entries,
      )
      total_classifiers
    }
  }
}

///|
fn[T] load_plan_sources_core(
  candidates : PlanSourceCandidates,
  compile : (CandidateSource, LayerOrigin, String) -> Result[
    (T, ClassifierCount),
    AdmissionRefusal,
  ],
) -> PlanLoadResult[T] {
  let admitted : Array[AdmittedSource[T]] = []
  let refused : Array[RefusedSource] = []
  let failed_root_sources : Array[RefusedSource] = []
  let entries : Array[LoadedCandidate[T]] = []
  let mut slot_index = 0
  let mut total_classifiers = 0
  for candidate in candidates.root {
    total_classifiers = loader_admit_one(
      candidate,
      LayerOrigin::PolicyRoot,
      slot_index,
      total_classifiers,
      compile,
      admitted,
      refused,
      failed_root_sources,
      entries,
    )
    slot_index += 1
  }
  for bundle_entry in candidates.bundles {
    let (label, sources) = bundle_entry
    let layer = LayerOrigin::BundleLayer(label)
    for candidate in sources {
      total_classifiers = loader_admit_one(
        candidate, layer, slot_index, total_classifiers, compile, admitted, refused,
        failed_root_sources, entries,
      )
      slot_index += 1
    }
  }
  for candidate in candidates.command_line {
    total_classifiers = loader_admit_one(
      candidate,
      LayerOrigin::CommandLine,
      slot_index,
      total_classifiers,
      compile,
      admitted,
      refused,
      failed_root_sources,
      entries,
    )
    slot_index += 1
  }
  {
    admitted: ReadOnlyArray::from_array(admitted),
    refused: ReadOnlyArray::from_array(refused),
    failed_root_sources: ReadOnlyArray::from_array(failed_root_sources),
    entries: ReadOnlyArray::from_array(entries),
  }
}

///|
/// Loads candidate rule sources strictly in rule-plan order (`PolicyRoot`, then
/// each `BundleLayer` in order, then `CommandLine`) under the fixed `ADMIT-1`
/// admission limits:
///
/// 1. Every candidate consumes one of the 256 source slots, including refused
///    candidates; candidates at slot index 256 or greater are refused without
///    opening or compiling.
/// 2. Candidates with `size.bytes() > 262144` are refused without reading or
///    compiling.
/// 3. After reading, the loader re-checks the UTF-8 byte length defensively
///    and refuses texts larger than 262144 bytes without compiling.
/// 4. Before compiling, the loader counts Rego classifiers from real YAML or
///    rule-scope Rego `# METADATA` and refuses the entire source without
///    compiling if admitting it would exceed 128 Rego classifiers.
/// 5. Otherwise the loader invokes `compile(candidate, layer, text)`, verifies
///    that the actual compiled classifier count also stays within 128, and
///    commits the classifier count only on success.
pub fn[T] load_plan_sources(
  candidates : PlanSourceCandidates,
  compile : (CandidateSource, LayerOrigin, String) -> Result[
    (T, ClassifierCount),
    String,
  ],
) -> PlanLoadResult[T] {
  load_plan_sources_core(candidates, (cand, layer, text) => {
    match compile(cand, layer, text) {
      Ok(pair) => Ok(pair)
      Err(msg) => Err(ParseOrCompileFailed(msg))
    }
  })
}

///|
/// Loads YAML rule packs and standalone `.rego` policies directly into
/// `RuleSource` values under `ADMIT-1`. Parse/compile failures return
/// `PackOrRegoError(err)` (preserving exact `PackError` line numbers) and never
/// consume the 128-classifier budget.
pub fn load_plan_rule_sources(
  candidates : PlanSourceCandidates,
) -> PlanLoadResult[RuleSource] {
  load_plan_sources_core(candidates, (cand, _layer, text) => {
    let origin = cand.origin()
    match cand.kind() {
      YamlPack =>
        match PackLoad::read(origin, text) {
          Loaded(pack) => {
            let cc = ClassifierCount(pack.rego_classifier_count()) catch {
              _ => ClassifierCount::zero()
            }
            Ok((PackSource(Loaded(pack)), cc))
          }
          Invalid(_, err) => Err(PackOrRegoError(err))
        }
      StandaloneRego =>
        match RegoPolicyLoad::read(origin, text) {
          Loaded(policy) => {
            let cc = ClassifierCount(policy.compiled_classifiers().length()) catch {
              _ => ClassifierCount::zero()
            }
            Ok((RegoSource(Loaded(policy)), cc))
          }
          Invalid(_, err) => Err(PackOrRegoError(err))
        }
    }
  })
}
