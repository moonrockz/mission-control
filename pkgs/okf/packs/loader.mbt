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
/// loader before reading or compiling its text.
pub(all) struct CandidateSource {
  /// Display path of the source, as named by the configuration, bundle, or
  /// command line. Free display text for diagnostics.
  path : String
  /// The rule layer that owns this source.
  layer : LayerOrigin
  /// Whether this source is a YAML rule pack or a standalone `.rego` policy.
  kind : CandidateSourceKind
  /// Byte size reported by the file system before reading the text.
  size_bytes : Int64
  /// Lazy reader that returns the UTF-8 source text when opened.
  read_text : () -> Result[String, String]
}

///|
/// Creates a candidate rule source for admission-limited plan loading.
pub fn CandidateSource::CandidateSource(
  path~ : String,
  layer~ : LayerOrigin,
  kind~ : CandidateSourceKind,
  size_bytes~ : Int64,
  read_text~ : () -> Result[String, String],
) -> CandidateSource {
  { path, layer, kind, size_bytes, read_text, }
}

///|
pub impl @debug.Debug for CandidateSource with fn to_repr(self) {
  @debug.Repr::ctor("CandidateSource", [
    (Some("path"), @debug.Repr(self.path)),
    (Some("layer"), @debug.Repr(self.layer)),
    (Some("kind"), @debug.Repr(self.kind)),
    (Some("size_bytes"), @debug.Repr(self.size_bytes)),
  ])
}

///|
/// The typed reason why the plan loader refused a candidate source.
#derive(Eq, Debug)
pub(all) enum AdmissionRefusal {
  /// The candidate exceeded the maximum number of sources in one rule plan.
  TooManySources(limit~ : Int32)
  /// The candidate text exceeded the maximum byte length for one source.
  SourceTooLarge(size_bytes~ : Int64, limit_bytes~ : Int64)
  /// Admitting the candidate would exceed the maximum number of Rego
  /// classifiers in one rule plan.
  TooManyRegoClassifiers(count~ : Int32, limit~ : Int32)
  /// Reading the candidate text failed. Free text states the cause.
  ReadFailed(String)
  /// Parsing or compiling the candidate text failed. Free text states the
  /// cause.
  ParseOrCompileFailed(String)
}

///|
/// Formats a human-readable refusal message that names the source path and
/// the exact limit or failure cause.
pub fn AdmissionRefusal::message(
  self : AdmissionRefusal,
  path : String,
) -> String {
  match self {
    TooManySources(limit~) =>
      "\{path}: rule plan exceeds the limit of \{limit} sources"
    SourceTooLarge(size_bytes~, limit_bytes~) =>
      "\{path}: source is \{size_bytes} bytes, which exceeds the limit of \{limit_bytes} bytes"
    TooManyRegoClassifiers(count~, limit~) =>
      "\{path}: rule plan would have \{count} Rego classifiers, which exceeds the limit of \{limit} Rego classifiers"
    ReadFailed(reason) => "\{path}: source cannot be read: \{reason}"
    ParseOrCompileFailed(reason) => "\{path}: \{reason}"
  }
}

///|
/// A candidate source that the plan loader refused at admission, read, or
/// compilation time.
#derive(Eq, Debug)
pub struct RefusedSource {
  /// Display path of the refused source.
  path : String
  /// The rule layer that owned the refused source.
  layer : LayerOrigin
  /// Whether the refused source was a YAML rule pack or standalone `.rego`
  /// policy.
  kind : CandidateSourceKind
  /// The typed reason why the loader refused this source.
  refusal : AdmissionRefusal
}

///|
/// Returns the human-readable refusal message for this source, naming its path
/// and exact limit or cause.
pub fn RefusedSource::message(self : RefusedSource) -> String {
  self.refusal.message(self.path)
}

///|
/// Converts this refused source into an OKF pack issue for reporting under
/// `rule-pack-invalid`.
pub fn RefusedSource::to_issue(self : RefusedSource) -> @okf.Issue {
  @okf.Issue::pack(self.path, self.message())
}

///|
/// A candidate source that passed every admission limit and compiled.
#derive(Eq, Debug)
pub struct AdmittedSource[T] {
  /// Display path of the admitted source.
  path : String
  /// The rule layer that owns this source.
  layer : LayerOrigin
  /// Whether this source is a YAML rule pack or standalone `.rego` policy.
  kind : CandidateSourceKind
  /// The compiled representation returned by the caller's compiler callback.
  compiled : T
  /// Number of Rego classifiers counted in this source.
  classifier_count : Int32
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
fn loader_metadata_get(
  mv : @ast.MetadataValue?,
  key : String,
) -> @ast.MetadataValue? {
  match mv {
    Some(@ast.Mapping(entries)) =>
      entries.iter().find_first(e => e.0 == key).map(e => e.1)
    _ => None
  }
}

///|
fn loader_mapping_get(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> Node? {
  entries.iter().find_first(e => e.0 == key).map(e => e.2)
}

///|
fn loader_mapping_has_key(
  entries : Array[(String, Int32, Node)],
  key : String,
) -> Bool {
  entries.iter().any(e => e.0 == key)
}

///|
/// Counts `classify:` entries in a YAML rule pack that declare a `rego:` key,
/// without compiling any Rego module. Returns `0` when the YAML cannot be
/// parsed or does not have a valid `classify:` sequence so that normal pack
/// parsing reports the syntax or schema error.
pub fn count_yaml_pack_rego_classifiers(text : String) -> Int32 {
  let tree = parse_tree(text) catch { _ => return 0 }
  guard tree is Some(Mapping(entries, _)) else { return 0 }
  guard loader_mapping_get(entries, "classify") is Some(Seq(items, _)) else {
    return 0
  }
  let mut count = 0
  for item in items {
    if item is Mapping(rule_entries, _) &&
      loader_mapping_has_key(rule_entries, "rego") {
      count += 1
    }
  }
  count
}

///|
/// Counts rules in a standalone `.rego` policy that declare
/// `custom.okf.classifier` in `# METADATA`, without compiling the Rego module.
/// Returns `0` when the module cannot be parsed so that normal policy loading
/// reports the syntax error.
pub fn count_rego_policy_classifiers(text : String) -> Int32 {
  if text.trim(chars=" \t\r\n").is_empty() {
    return 0
  }
  let mod = @rego.parse_module(text) catch { _ => return 0 }
  let mut count = 0
  for ast_rule in mod.rules() {
    for ann in ast_rule.annotations() {
      let okf_meta = loader_metadata_get(ann.custom(), "okf")
      if loader_metadata_get(okf_meta, "classifier") is Some(_) {
        count += 1
      }
    }
  }
  count
}

///|
fn loader_default_classifier_count(
  candidate : CandidateSource,
  text : String,
) -> Int32 {
  match candidate.kind {
    YamlPack => count_yaml_pack_rego_classifiers(text)
    StandaloneRego => count_rego_policy_classifiers(text)
  }
}

///|
fn loader_record_refusal(
  candidate : CandidateSource,
  refusal : AdmissionRefusal,
  refused : Array[RefusedSource],
  failed_root_sources : Array[RefusedSource],
) -> Unit {
  let entry : RefusedSource = {
    path: candidate.path,
    layer: candidate.layer,
    kind: candidate.kind,
    refusal,
  }
  refused.push(entry)
  if candidate.layer == PolicyRoot {
    failed_root_sources.push(entry)
  }
}

///|
/// Loads candidate rule sources strictly in plan order under the fixed
/// `ADMIT-1` admission limits:
///
/// 1. Every candidate consumes one of the 256 source slots, including refused
///    candidates; candidates at slot index 256 or greater are refused without
///    opening or compiling.
/// 2. Candidates with `size_bytes > 262144` are refused without reading or
///    compiling.
/// 3. After reading, the loader re-checks the UTF-8 byte length defensively
///    and refuses texts larger than 262144 bytes without compiling.
/// 4. Before compiling, the loader counts Rego classifiers in the text and
///    refuses the entire source without compiling if admitting it would exceed
///    128 Rego classifiers.
/// 5. Otherwise the loader invokes `compile(candidate, text)`, adding the
///    classifier count only on success.
pub fn[T] load_plan_sources(
  candidates : ReadOnlyArray[CandidateSource],
  compile : (CandidateSource, String) -> Result[T, String],
  count_classifiers? : (CandidateSource, String) -> Int32,
) -> PlanLoadResult[T] {
  let counter = match count_classifiers {
    Some(f) => f
    None => loader_default_classifier_count
  }
  let admitted : Array[AdmittedSource[T]] = []
  let refused : Array[RefusedSource] = []
  let failed_root_sources : Array[RefusedSource] = []
  let mut total_classifiers = 0
  for slot_index in 0..<candidates.length() {
    let candidate = candidates[slot_index]
    // Rule 1: 256 source slots; every candidate consumes a slot.
    if slot_index >= admission_max_sources {
      loader_record_refusal(
        candidate,
        TooManySources(limit=admission_max_sources),
        refused,
        failed_root_sources,
      )
      continue
    }
    // Rule 2: 262,144 byte limit checked before opening/reading.
    if candidate.size_bytes > admission_max_source_bytes {
      loader_record_refusal(
        candidate,
        SourceTooLarge(
          size_bytes=candidate.size_bytes,
          limit_bytes=admission_max_source_bytes,
        ),
        refused,
        failed_root_sources,
      )
      continue
    }
    // Rule 3: read text and re-check UTF-8 byte length defensively.
    let text = match (candidate.read_text)() {
      Ok(s) => s
      Err(msg) => {
        loader_record_refusal(
          candidate,
          ReadFailed(msg),
          refused,
          failed_root_sources,
        )
        continue
      }
    }
    let actual_bytes = loader_utf8_byte_len(text)
    if actual_bytes > admission_max_source_bytes {
      loader_record_refusal(
        candidate,
        SourceTooLarge(
          size_bytes=actual_bytes,
          limit_bytes=admission_max_source_bytes,
        ),
        refused,
        failed_root_sources,
      )
      continue
    }
    // Rule 4: count Rego classifiers before compiling.
    let raw_count = counter(candidate, text)
    let classifier_count = if raw_count < 0 { 0 } else { raw_count }
    let projected = total_classifiers.to_int64() + classifier_count.to_int64()
    if projected > admission_max_rego_classifiers.to_int64() {
      let reported_count = if projected > 2147483647L {
        2147483647
      } else {
        projected.to_int()
      }
      loader_record_refusal(
        candidate,
        TooManyRegoClassifiers(
          count=reported_count,
          limit=admission_max_rego_classifiers,
        ),
        refused,
        failed_root_sources,
      )
      continue
    }
    // Rule 5: compile and commit only on success.
    match compile(candidate, text) {
      Ok(compiled) => {
        total_classifiers += classifier_count
        admitted.push({
          path: candidate.path,
          layer: candidate.layer,
          kind: candidate.kind,
          compiled,
          classifier_count,
        })
      }
      Err(msg) =>
        loader_record_refusal(
          candidate,
          ParseOrCompileFailed(msg),
          refused,
          failed_root_sources,
        )
    }
  }
  {
    admitted: ReadOnlyArray::from_array(admitted),
    refused: ReadOnlyArray::from_array(refused),
    failed_root_sources: ReadOnlyArray::from_array(failed_root_sources),
  }
}
