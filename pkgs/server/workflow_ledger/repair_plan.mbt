// Pure four-target repair planning types, RPR-2 shared-record identity
// matching, readable-field scanning, and deterministic confirmation digests
// (`repair-ledger-records` Task 3.2: RPR-1, RPR-2, RPR-3, RPR-4, AUTO-1, SAFE-1).
//
// Zero I/O, zero ambient clocks — runs identically on wasm, wasm-gc, js, and
// native.

///|
/// Local snapshot of the project's shared Git journal available on this machine
/// without starting any network request (`AUTO-1`, `RPR-2`).
pub(all) struct SharedRecordsSnapshot {
  branch : JournalBranchName
  published_commit_id : @app.WireGitCommitId?
  published_history : @journal.History
  pending_batches : ReadOnlyArray[@journal.Batch]
  conflicts : ReadOnlyArray[@journal.Conflict]
}

///|
/// Availability of shared records for restoring damaged private lines or
/// rebuilding receipts (`RPR-2`, `RPR-4`).
pub(all) enum SharedRecordsStatus {
  /// The project does not configure a shared workflow-ledger Git branch.
  NotConfigured
  /// Shared records are configured but unavailable on this host right now.
  Unavailable(reason~ : String)
  /// Local shared journal snapshot is readable on this host.
  Available(SharedRecordsSnapshot)
}

///|
/// Planning mode: `Interactive` prepares a full user-reviewable plan;
/// `Automatic` selects only zero-loss, zero-choice repairs (`AUTO-1`).
#derive(Eq, Debug)
pub(all) enum RepairPlanMode {
  Interactive
  Automatic
}

///|
/// Identifies one finding target for a per-item user choice.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum RepairTarget {
  StreamLine(file~ : String, line~ : Int32)
  MissingPosition(file~ : String, position~ : Int64)
  LedgerFile(file~ : String)
}

///|
/// Concrete action selected for one finding target.
#derive(Eq, Debug)
pub(all) enum RepairDecision {
  Restore
  SetAside(reason~ : Rationale)
  SetDiscoveryAside(reason~ : Rationale)
  KeepLine(line~ : Int32)
  RemoveLine
  CorrectLine
  Rebuild
  LeaveUnchanged
}

///|
/// User override for one finding target passed into `plan_ledger_repair`.
#derive(Eq, Debug)
pub(all) struct RepairSelection {
  target : RepairTarget
  decision : RepairDecision
  /// Must be `true` when overriding a `PossiblyNewer` finding (`RPR-1`).
  treat_newer_as_damaged : Bool
}

///|
/// One option offered for a finding in the repair preview.
#derive(Eq, Debug)
pub(all) enum RepairOption {
  RestoreOption(
    fact_id~ : FactId,
    missing_values~ : ReadOnlyArray[String],
    lossless~ : Bool,
  )
  SetAsideOption
  SetDiscoveryAsideOption(good_records_lost~ : Int32)
  KeepLineOption(line~ : Int32, summary~ : String)
  RemoveLineOption
  CorrectLineOption
  RebuildOption
  LeaveUnchangedOption
}

///|
/// Which file inside a project's private ledger directory is changed.
#derive(Eq, Compare, Hash, Debug)
pub(all) enum RepairFileSlot {
  DescriptionFile
  ReceiptsFile
  StreamFileSlot(name~ : String)
}

///|
/// File-name relative to the project's ledger directory (`manifest.json`,
/// `publication_receipts.json`, or `streams/<name>`).
pub fn RepairFileSlot::relative_path(self : RepairFileSlot) -> String {
  match self {
    DescriptionFile => description_file
    ReceiptsFile => receipts_file
    StreamFileSlot(name~) => "streams/\{name}"
  }
}

///|
/// Display file name matching `LedgerFinding` (`manifest.json`,
/// `publication_receipts.json`, or `<name>`).
pub fn RepairFileSlot::file_name(self : RepairFileSlot) -> String {
  match self {
    DescriptionFile => description_file
    ReceiptsFile => receipts_file
    StreamFileSlot(name~) => name
  }
}

///|
/// One atomic file write or removal planned by `plan_ledger_repair`.
#derive(Eq, Debug)
pub(all) enum PlannedFileAction {
  WriteFile(
    slot~ : RepairFileSlot,
    before_bytes~ : Bytes?,
    after_bytes~ : Bytes,
    before_digest~ : String?,
    after_digest~ : String,
  )
  RemoveFile(
    slot~ : RepairFileSlot,
    before_bytes~ : Bytes,
    before_digest~ : String,
    set_aside_discovery~ : DiscoveryId?,
  )
}

///|
/// Returns the target file slot of a `PlannedFileAction`.
pub fn PlannedFileAction::slot(self : PlannedFileAction) -> RepairFileSlot {
  match self {
    WriteFile(slot~, ..) | RemoveFile(slot~, ..) => slot
  }
}

///|
/// Returns the pre-repair SHA-256 digest of a `PlannedFileAction` (`None` if
/// the file did not previously exist).
pub fn PlannedFileAction::before_digest(self : PlannedFileAction) -> String? {
  match self {
    WriteFile(before_digest~, ..) => before_digest
    RemoveFile(before_digest~, ..) => Some(before_digest)
  }
}

///|
/// One finding paired with its available options, selected decision, and
/// human-readable explanation in a repair preview.
#derive(Eq, Debug)
pub(all) struct PlannedRepairItem {
  target : RepairTarget
  finding : LedgerFinding
  available_options : ReadOnlyArray[RepairOption]
  selected : RepairDecision
  /// True when the item requires an explicit user choice (e.g. `TwoRecords`).
  needs_explicit_choice : Bool
  /// Explanation when a restore or rebuild is unavailable or has caveats.
  notes : ReadOnlyArray[String]
}

///|
/// Compact post-repair state of one discovery shown in the repair preview.
#derive(Eq, Debug)
pub(all) struct DiscoveryRepairStatePreview {
  discovery_id : DiscoveryId
  title : DiscoveryTitle
  lifecycle : DiscoveryLifecycle
  revision_count : Int32
  latest_revision : RevisionNumber?
  handoff_count : Int32
  set_aside_marker_count : Int32
}

///|
/// Projected state of the project after applying a planned repair (`RPR-3`).
#derive(Eq, Debug)
pub(all) struct RepairResultPreview {
  active_links : ReadOnlyArray[LinkRecord]
  links_may_count_again : Bool
  outcomes : ReadOnlyArray[(LedgerEntityRef, RecordedOutcome)]
  discoveries : ReadOnlyArray[DiscoveryRepairStatePreview]
  set_aside_discoveries : ReadOnlyArray[(DiscoveryId, Int32)]
  records_restored : Int32
  records_set_aside : Int32
  writes_markers : Bool
  warnings : ReadOnlyArray[String]
}

///|
/// Complete input to the pure `plan_ledger_repair` function.
pub(all) struct RepairPlanInput {
  folder : LedgerFolder
  shared : SharedRecordsStatus
  choices : ReadOnlyArray[RepairSelection]
  repair_id : RepairId
  producer : ProducerRef
  recorded_at : @app.UnixMillis
  default_reason : Rationale
  mode : RepairPlanMode
}

///|
/// Complete pure plan produced by `plan_ledger_repair`.
#derive(Eq, Debug)
pub(all) struct LedgerRepairPlan {
  project : @app.ProjectId
  repair_id : RepairId
  producer : ProducerRef
  recorded_at : @app.UnixMillis
  mode : RepairPlanMode
  preview_digest : PreviewDigest
  /// Original check result before the planned repair.
  check_before : LedgerCheck
  /// Check result on the proposed files after the planned repair.
  check_after : LedgerCheck
  /// Planned decision for each finding.
  items : ReadOnlyArray[PlannedRepairItem]
  /// Atomic file mutations in execution order (`publication_receipts.json` last).
  file_changes : ReadOnlyArray[PlannedFileAction]
  /// Post-repair links, outcomes, discovery states, and caveats.
  result : RepairResultPreview
  /// Non-empty when confirmation cannot proceed (e.g. unchosen `TwoRecords`,
  /// invalid choice, or blocked description rebuild).
  blockers : ReadOnlyArray[String]
}

///|
/// Whether the plan has concrete file changes and zero blockers.
pub fn LedgerRepairPlan::can_confirm(self : LedgerRepairPlan) -> Bool {
  self.blockers.is_empty() && !self.file_changes.is_empty()
}

///|
/// Pure helper applying `file_changes` to `folder` in memory so cooperative
/// callers can step `LedgerCheckStepper` over the post-repair folder without a
/// synchronous `check_ledger` pass (`P2-3`).
pub fn apply_planned_file_changes(
  folder : LedgerFolder,
  file_changes : ArrayView[PlannedFileAction],
) -> LedgerFolder {
  let mut description = folder.description
  let mut receipts = folder.receipts
  let stream_map : Map[String, Bytes] = Map([])
  for sf in folder.streams {
    stream_map[sf.name] = sf.bytes
  }
  for change in file_changes {
    match change {
      WriteFile(slot=DescriptionFile, after_bytes~, ..) =>
        description = Some(after_bytes)
      RemoveFile(slot=DescriptionFile, ..) => description = None
      WriteFile(slot=ReceiptsFile, after_bytes~, ..) =>
        receipts = Some(after_bytes)
      RemoveFile(slot=ReceiptsFile, ..) => receipts = None
      WriteFile(slot=StreamFileSlot(name~), after_bytes~, ..) =>
        stream_map[name] = after_bytes
      RemoveFile(slot=StreamFileSlot(name~), ..) =>
        ignore(stream_map.remove(name))
    }
  }
  let names = stream_map.keys().collect()
  names.sort()
  let streams : Array[StreamFile] = []
  for name in names {
    if stream_map.get(name) is Some(bytes) {
      streams.push({ name, bytes, })
    }
  }
  {
    project: folder.project,
    description,
    receipts,
    streams: ReadOnlyArray::from_array(streams),
  }
}

///|
/// SHA-256 hex digest formatted as `sha256:<64-hex>`.
pub fn bytes_sha256_digest(bytes : Bytes) -> String {
  "sha256:\{@digest.sha256_hex(bytes)}"
}

///|
/// Decoded shared fact ready for RPR-2 candidate matching.
priv struct SharedFactCandidate {
  export_event_id : String
  fact_id : FactId
  payload : ShareableFactPayload
}

///|
/// Result of checking whether a damaged/missing position can be restored from
/// shared records under all four RPR-2 limits.
priv enum RestoreCandidateResult {
  CanRestore(
    payload~ : ShareableFactPayload,
    missing_values~ : ReadOnlyArray[String],
  )
  NotRestorable(reason~ : String?)
}

///|
/// Readable fields extracted from a damaged JSON or truncated JSONL line for
/// RPR-2 identity matching and disagreement detection.
priv struct ReadableLineHints {
  fact_id : String?
  event_ctor : String?
  body : Map[String, Json]
  partial_nested : Map[String, Map[String, Json]]
  parsed_complete : Bool
}

///|
fn ReadableLineHints::empty() -> ReadableLineHints {
  {
    fact_id: None,
    event_ctor: None,
    body: Map([]),
    partial_nested: Map([]),
    parsed_complete: false,
  }
}

///|
/// Extracts a complete JSON string literal value following `"<key>":` in raw
/// text, even when the line is truncated later on. Returns `None` if the key
/// is absent, not followed by a closed JSON string, or contains invalid escapes.
fn scan_json_string_field(text : String, key : String) -> String? {
  let needle = "\"\{key}\":"
  let chars = text.to_array()
  let nchars = needle.to_array()
  let len = chars.length()
  let nlen = nchars.length()
  if nlen == 0 || len < nlen + 2 {
    return None
  }
  let mut i = 0
  while i + nlen <= len {
    let mut matched = true
    for j in 0..<nlen {
      if chars[i + j] != nchars[j] {
        matched = false
        break
      }
    }
    if matched {
      let mut k = i + nlen
      while k < len && (chars[k] == ' ' || chars[k] == '\t') {
        k += 1
      }
      if k < len && chars[k] == '"' {
        // Scan until closing unescaped quote and parse with `@json.parse`.
        let start = k
        k += 1
        let mut escaped = false
        while k < len {
          let ch = chars[k]
          if escaped {
            escaped = false
          } else if ch == '\\' {
            escaped = true
          } else if ch == '"' {
            let slice = String::from_array(chars[start:k + 1])
            let parsed : Json? = Some(@json.parse(slice)) catch { _ => None }
            if parsed is Some(String(s)) {
              return Some(s)
            }
            return None
          }
          k += 1
        }
        return None
      }
    }
    i += 1
  }
  None
}

///|
fn is_json_ws(ch : Char) -> Bool {
  ch == ' ' || ch == '\t' || ch == '\r' || ch == '\n'
}

///|
/// Scans a complete JSON string starting at `chars[start] == '"'`.
/// Returns `(decoded_string, index_after_closing_quote)` or `None` if truncated/invalid.
fn scan_json_string_at(chars : Array[Char], start : Int32) -> (String, Int32)? {
  let len = chars.length()
  if start >= len || chars[start] != '"' {
    return None
  }
  let mut k = start + 1
  let mut escaped = false
  while k < len {
    let ch = chars[k]
    if escaped {
      escaped = false
    } else if ch == '\\' {
      escaped = true
    } else if ch == '"' {
      let slice = String::from_array(chars[start:k + 1])
      let parsed : Json? = Some(@json.parse(slice)) catch { _ => None }
      match parsed {
        Some(String(s)) => return Some((s, k + 1))
        _ => return None
      }
    }
    k += 1
  }
  None
}

///|
/// Scans one complete JSON value starting at `chars[start]`.
/// For scalar numbers/literals, requires a clear JSON delimiter after the token
/// so a value cut off at EOF in a truncated line is not misread.
/// Returns `Some((parsed_json, next_index))` when complete, or `None` if cut/invalid.
fn scan_json_value_at(chars : Array[Char], start : Int32) -> (Json, Int32)? {
  let len = chars.length()
  if start >= len {
    return None
  }
  let first = chars[start]
  if first == '"' {
    let mut k = start + 1
    let mut escaped = false
    while k < len {
      let ch = chars[k]
      if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '"' {
        let slice = String::from_array(chars[start:k + 1])
        let parsed : Json? = Some(@json.parse(slice)) catch { _ => None }
        return parsed.map(v => (v, k + 1))
      }
      k += 1
    }
    return None
  }
  if first == '{' || first == '[' {
    let mut k = start
    let mut depth = 0
    let mut in_str = false
    let mut escaped = false
    while k < len {
      let ch = chars[k]
      if in_str {
        if escaped {
          escaped = false
        } else if ch == '\\' {
          escaped = true
        } else if ch == '"' {
          in_str = false
        }
      } else if ch == '"' {
        in_str = true
      } else if ch == '{' || ch == '[' {
        depth += 1
      } else if ch == '}' || ch == ']' {
        depth -= 1
        if depth == 0 {
          let slice = String::from_array(chars[start:k + 1])
          let parsed : Json? = Some(@json.parse(slice)) catch { _ => None }
          return parsed.map(v => (v, k + 1))
        }
      }
      k += 1
    }
    return None
  }
  // Scalar literal (number, true, false, null): require a terminating delimiter.
  let mut k = start
  while k < len &&
        chars[k] != ',' &&
        chars[k] != '}' &&
        chars[k] != ']' &&
        !is_json_ws(chars[k]) {
    k += 1
  }
  if k <= start || k >= len {
    return None
  }
  let slice = String::from_array(chars[start:k])
  let parsed : Json? = Some(@json.parse(slice)) catch { _ => None }
  parsed.map(v => (v, k))
}

///|
/// Scans complete `"key": value` pairs from a JSON object starting at
/// `chars[open_brace] == '{'`, even if the object is truncated mid-way.
/// If a nested object value is truncated before its closing `}`, records any
/// complete fields from that nested object prefix under `partial_nested[key]`.
fn scan_json_object_fields(
  chars : Array[Char],
  open_brace : Int32,
  depth~ : Int32 = 0,
) -> (Map[String, Json], Map[String, Map[String, Json]]) {
  let fields : Map[String, Json] = Map([])
  let partial_nested : Map[String, Map[String, Json]] = Map([])
  let len = chars.length()
  if open_brace >= len || chars[open_brace] != '{' || depth > 2 {
    return (fields, partial_nested)
  }
  let mut k = open_brace + 1
  while k < len {
    while k < len && is_json_ws(chars[k]) {
      k += 1
    }
    if k >= len || chars[k] == '}' {
      break
    }
    guard scan_json_string_at(chars, k) is Some((key, after_key)) else { break }
    k = after_key
    while k < len && is_json_ws(chars[k]) {
      k += 1
    }
    if k >= len || chars[k] != ':' {
      break
    }
    k += 1
    while k < len && is_json_ws(chars[k]) {
      k += 1
    }
    if k >= len {
      break
    }
    match scan_json_value_at(chars, k) {
      Some((val, after_val)) => {
        fields[key] = val
        k = after_val
        while k < len && is_json_ws(chars[k]) {
          k += 1
        }
        if k < len && chars[k] == ',' {
          k += 1
        } else {
          break
        }
      }
      None =>
        if chars[k] == '{' {
          let (sub_fields, _) = scan_json_object_fields(
            chars,
            k,
            depth=depth + 1,
          )
          if !sub_fields.is_empty() {
            partial_nested[key] = sub_fields
          }
          break
        } else if chars[k] == '"' || chars[k] == '[' {
          break
        } else {
          // Skip a malformed scalar token up to the next comma so later intact
          // fields in the same object are still checked for disagreements.
          while k < len && chars[k] != ',' && chars[k] != '}' {
            k += 1
          }
          if k < len && chars[k] == ',' {
            k += 1
          } else {
            break
          }
        }
    }
  }
  (fields, partial_nested)
}

///|
/// Locates `"event":{"<CtorName>":{` in raw text when full JSON parsing fails.
/// Returns `(Some(ctor), Some(body_open_brace_index))` when the event body
/// object opens, `(Some(ctor), None)` when only the constructor name is intact,
/// or `(None, None)` otherwise.
fn find_event_ctor_and_body_start(chars : Array[Char]) -> (String?, Int32?) {
  let needle = "\"event\":{"
  let nchars = needle.to_array()
  let len = chars.length()
  let nlen = nchars.length()
  let mut i = 0
  while i + nlen <= len {
    let mut matched = true
    for j in 0..<nlen {
      if chars[i + j] != nchars[j] {
        matched = false
        break
      }
    }
    if matched {
      let mut k = i + nlen
      while k < len && is_json_ws(chars[k]) {
        k += 1
      }
      if scan_json_string_at(chars, k) is Some((ctor, after_ctor)) {
        let mut c = after_ctor
        while c < len && is_json_ws(chars[c]) {
          c += 1
        }
        if c < len && chars[c] == ':' {
          c += 1
          while c < len && is_json_ws(chars[c]) {
            c += 1
          }
          if c < len && chars[c] == '{' {
            return (Some(ctor), Some(c))
          }
          return (Some(ctor), None)
        }
      }
    }
    i += 1
  }
  (None, None)
}

///|
fn is_outer_envelope_key(key : String) -> Bool {
  match key {
    "v"
    | "event_id"
    | "stream_id"
    | "stream_version"
    | "global_position"
    | "event_type"
    | "schema_version"
    | "recorded_at"
    | "metadata"
    | "payload"
    | "batch" => true
    _ => false
  }
}

///|
fn filter_non_envelope_fields(src : Map[String, Json]) -> Map[String, Json] {
  let out : Map[String, Json] = Map([])
  for k, v in src {
    if !is_outer_envelope_key(k) {
      out[k] = v
    }
  }
  out
}

///|
/// Extracts readable fields from a damaged line (either from parsed JSON or
/// from the intact prefix of a truncated JSON line).
fn extract_readable_line_hints(raw_text : String?) -> ReadableLineHints {
  guard raw_text is Some(text) else { return ReadableLineHints::empty() }
  let parsed : Json? = Some(@json.parse(text)) catch { _ => None }
  match parsed {
    Some(Object(root)) => {
      // Unwrap eventing-jsonl `{"payload":{"json":{"event":{"Ctor":{...}}}}}` when present.
      let event_wrapper : Map[String, Json]? = match root.get("payload") {
        Some(Object({ "json": Object({ "event": Object(ev_map), .. }), .. })) =>
          Some(ev_map)
        _ =>
          match root.get("event") {
            Some(Object(ev_map)) => Some(ev_map)
            _ => None
          }
      }
      match event_wrapper {
        Some(ev_map) if ev_map.length() == 1 => {
          let mut ctor = ""
          let mut body_json : Json = Json::null()
          for k, v in ev_map {
            ctor = k
            body_json = v
          }
          match body_json {
            Object(body) => {
              let fact_id = match body.get("fact_id") {
                Some(String(s)) => Some(s)
                _ => None
              }
              return {
                fact_id,
                event_ctor: Some(ctor),
                body,
                partial_nested: Map([]),
                parsed_complete: true,
              }
            }
            _ =>
              return {
                ..ReadableLineHints::empty(),
                event_ctor: Some(ctor),
                parsed_complete: true,
              }
          }
        }
        _ => {
          let body = filter_non_envelope_fields(root)
          let fact_id = match body.get("fact_id") {
            Some(String(s)) => Some(s)
            _ => None
          }
          return {
            fact_id,
            event_ctor: None,
            body,
            partial_nested: Map([]),
            parsed_complete: false,
          }
        }
      }
    }
    _ => ()
  }
  let chars = text.to_array()
  let (event_ctor, body_start) = find_event_ctor_and_body_start(chars)
  let (body, partial_nested) = match body_start {
    Some(idx) => scan_json_object_fields(chars, idx)
    None => {
      let mut first = 0
      while first < chars.length() && is_json_ws(chars[first]) {
        first += 1
      }
      if first < chars.length() && chars[first] == '{' {
        let (root_fields, root_partial) = scan_json_object_fields(chars, first)
        (filter_non_envelope_fields(root_fields), root_partial)
      } else {
        (Map([]), Map([]))
      }
    }
  }
  let fact_id : String? = match body.get("fact_id") {
    Some(String(s)) => Some(s)
    _ => scan_json_string_field(text, "fact_id")
  }
  { fact_id, event_ctor, body, partial_nested, parsed_complete: false, }
}

///|
/// Local event constructor name corresponding to a `ShareableFactPayload`.
fn local_event_ctor_for_payload(payload : ShareableFactPayload) -> String {
  match payload {
    DiscoveryPublished(..) => "DiscoveryRecorded"
    ReadyRevisionPublished(..) => "RevisionRecorded"
    DiscoveryDeferredPublished(..) => "DiscoveryDeferred"
    DiscoveryWithdrawnPublished(..) => "DiscoveryWithdrawn"
    IntentHandoffPublished(..) => "IntentHandoffRecorded"
    EffortPublished(..) => "EffortRegistered"
    LinkAddedPublished(..) => "LinkAdded"
    LinkRemovedPublished(..) => "LinkRemoved"
    ObservationPublished(..) => "ObservationRecorded"
    FactCorrectedPublished(..) => "FactCorrected"
  }
}

///|
fn check_valid_str_field(
  obj : Map[String, Json],
  key : String,
  is_valid : (String) -> Bool,
  expected : String,
  label : String,
) -> String? {
  match obj.get(key) {
    Some(String(raw)) if is_valid(raw) && raw != expected =>
      Some(
        "The damaged line has \{label} '\{raw}', which disagrees with the shared record '\{expected}'.",
      )
    _ => None
  }
}

///|
fn check_valid_unix_millis_field(
  obj : Map[String, Json],
  key : String,
  expected : @app.UnixMillis,
  label : String,
) -> String? {
  match obj.get(key) {
    Some(val) => {
      let decoded : @app.UnixMillis? = Some(@json.from_json(val)) catch {
        _ => None
      }
      if decoded is Some(actual) && actual != expected {
        return Some(
          "The damaged line has \{label} \{actual.to_int64()}, which disagrees with the shared record \{expected.to_int64()}.",
        )
      }
      None
    }
    None => None
  }
}

///|
fn check_valid_opt_unix_millis_field(
  obj : Map[String, Json],
  key : String,
  expected : @app.UnixMillis?,
  parsed_complete : Bool,
  label : String,
) -> String? {
  match obj.get(key) {
    Some(Null) =>
      if expected is Some(exp) {
        Some(
          "The damaged line omits \{label}, which disagrees with the shared record \{exp.to_int64()}.",
        )
      } else {
        None
      }
    Some(val) => {
      let decoded : @app.UnixMillis? = Some(@json.from_json(val)) catch {
        _ => None
      }
      match (decoded, expected) {
        (Some(actual), Some(exp)) if actual != exp =>
          Some(
            "The damaged line has \{label} \{actual.to_int64()}, which disagrees with the shared record \{exp.to_int64()}.",
          )
        (Some(actual), None) =>
          Some(
            "The damaged line has \{label} \{actual.to_int64()}, which is absent from the shared record.",
          )
        _ => None
      }
    }
    None =>
      if parsed_complete && expected is Some(exp) {
        Some(
          "The damaged line omits \{label}, which disagrees with the shared record \{exp.to_int64()}.",
        )
      } else {
        None
      }
  }
}

///|
fn decode_valid_revision_json(val : Json) -> RevisionNumber? {
  match val {
    Number(n, ..) => {
      let v = n.to_int()
      if v.to_double() == n {
        Some(RevisionNumber(v)) catch {
          _ => None
        }
      } else {
        None
      }
    }
    _ => None
  }
}

///|
fn check_valid_revision_field(
  obj : Map[String, Json],
  key : String,
  expected : RevisionNumber,
  label : String,
) -> String? {
  match obj.get(key) {
    Some(val) =>
      match decode_valid_revision_json(val) {
        Some(actual) if actual != expected =>
          Some(
            "The damaged line has \{label} \{actual.to_int()}, which disagrees with the shared record \{expected.to_int()}.",
          )
        _ => None
      }
    None => None
  }
}

///|
fn check_valid_opt_revision_field(
  obj : Map[String, Json],
  key : String,
  expected : RevisionNumber?,
  parsed_complete : Bool,
  label : String,
) -> String? {
  match obj.get(key) {
    Some(Null) =>
      if expected is Some(exp) {
        Some(
          "The damaged line omits \{label}, which disagrees with the shared record \{exp.to_int()}.",
        )
      } else {
        None
      }
    Some(val) =>
      match (decode_valid_revision_json(val), expected) {
        (Some(actual), Some(exp)) if actual != exp =>
          Some(
            "The damaged line has \{label} \{actual.to_int()}, which disagrees with the shared record \{exp.to_int()}.",
          )
        (Some(actual), None) =>
          Some(
            "The damaged line has \{label} \{actual.to_int()}, which is absent from the shared record.",
          )
        _ => None
      }
    None =>
      if parsed_complete && expected is Some(exp) {
        Some(
          "The damaged line omits \{label}, which disagrees with the shared record \{exp.to_int()}.",
        )
      } else {
        None
      }
  }
}

///|
fn is_valid_project_id(raw : String) -> Bool {
  try {
    ignore(@app.ProjectId(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_fact_id(raw : String) -> Bool {
  try {
    ignore(FactId(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_discovery_id(raw : String) -> Bool {
  try {
    ignore(DiscoveryId(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_title(raw : String) -> Bool {
  try {
    ignore(DiscoveryTitle(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_producer(raw : String) -> Bool {
  try {
    ignore(ProducerRef(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_source_ref(raw : String) -> Bool {
  try {
    ignore(SourceRef(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_source_digest(raw : String) -> Bool {
  try {
    ignore(SourceDigest(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_rationale(raw : String) -> Bool {
  try {
    ignore(Rationale(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_intent_uri(raw : String) -> Bool {
  try {
    ignore(@intent.PortableIntentUri(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_workflow_name(raw : String) -> Bool {
  try {
    ignore(@app.WireWorkflowName(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_workflow_digest(raw : String) -> Bool {
  try {
    ignore(@app.WorkflowDigest(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_gate_name(raw : String) -> Bool {
  try {
    ignore(GateName(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_link_id(raw : String) -> Bool {
  try {
    ignore(LinkId(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_effort_id(raw : String) -> Bool {
  try {
    ignore(EffortId(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_source_authority(raw : String) -> Bool {
  try {
    ignore(SourceAuthorityId(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn is_valid_source_revision(raw : String) -> Bool {
  try {
    ignore(SourceRevision(raw))
    true
  } catch {
    _ => false
  }
}

///|
fn check_provenance_disagreement(
  hints : ReadableLineHints,
  expected : ObservationProvenance,
) -> String? {
  let (prov_opt, prov_complete) : (Map[String, Json]?, Bool) = match
    hints.body.get("provenance") {
    Some(Object(m)) => (Some(m), true)
    _ =>
      match hints.partial_nested.get("provenance") {
        Some(m) => (Some(m), false)
        None => (None, false)
      }
  }
  guard prov_opt is Some(prov) else { return None }
  if check_valid_str_field(
      prov,
      "producer",
      is_valid_producer,
      expected.producer().as_str(),
      "producer",
    )
    is Some(msg) {
    return Some(msg)
  }
  if check_valid_str_field(
      prov,
      "source",
      is_valid_source_authority,
      expected.source().as_str(),
      "provenance source",
    )
    is Some(msg) {
    return Some(msg)
  }
  if check_valid_str_field(
      prov,
      "source_revision",
      is_valid_source_revision,
      expected.source_revision().as_str(),
      "provenance source_revision",
    )
    is Some(msg) {
    return Some(msg)
  }
  if check_valid_unix_millis_field(
      prov,
      "observed_at",
      expected.observed_at(),
      "observed_at timestamp",
    )
    is Some(msg) {
    return Some(msg)
  }
  if check_valid_opt_unix_millis_field(
      prov,
      "effective_at",
      expected.effective_at(),
      prov_complete,
      "effective_at timestamp",
    )
    is Some(msg) {
    return Some(msg)
  }
  check_valid_str_field(
    prov,
    "rationale",
    is_valid_rationale,
    expected.rationale().as_str(),
    "rationale",
  )
}

///|
fn check_effort_kind_disagreement(
  obj : Map[String, Json],
  expected : EffortKind,
) -> String? {
  guard obj.contains("effort_kind") else { return None }
  let decoded : EffortKind? = Some(req_effort_kind(obj)) catch { _ => None }
  if decoded is Some(actual) && actual != expected {
    return Some(
      "The damaged line has effort kind that disagrees with the shared record.",
    )
  }
  None
}

///|
fn check_entity_ref_disagreement(
  project : @app.ProjectId,
  hints : ReadableLineHints,
  key : String,
  expected_raw : LedgerEntityRef,
  label : String,
) -> String? {
  let expected = normalize_entity_project(expected_raw, project)
  let raw_json : Json? = match hints.body.get(key) {
    Some(v) => Some(v)
    None => hints.partial_nested.get(key).map(m => Json::object(m))
  }
  guard raw_json is Some(val) else { return None }
  let decoded : LedgerEntityRef? = Some(decode_entity_ref_json(val)) catch {
    _ => None
  }
  if decoded is Some(actual) {
    if actual != expected {
      return Some(
        "The damaged line has \{label} that disagrees with the shared record.",
      )
    }
    return None
  }
  // Partially damaged entity ref: inspect readable wrapper constructor and fields.
  guard val is Object(wrapper) && wrapper.length() == 1 else { return None }
  let mut ctor = ""
  let mut inner : Json = Json::null()
  for k, v in wrapper {
    ctor = k
    inner = v
  }
  let known_ctors : ReadOnlyArray[String] = [
    "Effort", "DiscoveryRevision", "WorkItem", "LiveRun", "PullRequest", "Release",
    "Artifact", "Milestone",
  ]
  if !known_ctors.contains(ctor) {
    return None
  }
  let expected_ctor = match expected {
    Effort(..) => "Effort"
    DiscoveryRevision(..) => "DiscoveryRevision"
    WorkItem(..) => "WorkItem"
    LiveRun(..) => "LiveRun"
    PullRequest(..) => "PullRequest"
    Release(..) => "Release"
    Artifact(..) => "Artifact"
    Milestone(..) => "Milestone"
  }
  if ctor != expected_ctor {
    return Some(
      "The damaged line has \{label} kind '\{ctor}', which disagrees with the shared record '\{expected_ctor}'.",
    )
  }
  guard inner is Object(fields) else { return None }
  match expected {
    Effort(project=exp_proj, effort_id=exp_eid, kind=exp_kind) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "effort_id",
          is_valid_effort_id,
          exp_eid.as_str(),
          "\{label} effort_id",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_effort_kind_disagreement(fields, exp_kind)
    }
    DiscoveryRevision(project=exp_proj, discovery_id=exp_did, revision=exp_rev) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "discovery_id",
          is_valid_discovery_id,
          exp_did.as_str(),
          "\{label} discovery_id",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_revision_field(
        fields,
        "revision",
        exp_rev,
        "\{label} revision",
      )
    }
    WorkItem(project=exp_proj, work_item_id=exp_wid) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_str_field(
        fields,
        "work_item_id",
        s => {
          try {
            ignore(WorkItemKey(s))
            true
          } catch {
            _ => false
          }
        },
        exp_wid.as_str(),
        "\{label} work_item_id",
      )
    }
    Milestone(project=exp_proj, milestone_id=exp_mid) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_str_field(
        fields,
        "milestone_id",
        s => {
          try {
            ignore(MilestoneId(s))
            true
          } catch {
            _ => false
          }
        },
        exp_mid.as_str(),
        "\{label} milestone_id",
      )
    }
    PullRequest(
      project=exp_proj,
      forge=exp_forge,
      repository=exp_repo,
      number=exp_num,
    ) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "forge",
          s => {
            try {
              ignore(ForgeHost(s))
              true
            } catch {
              _ => false
            }
          },
          exp_forge.as_str(),
          "\{label} forge",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "repository",
          s => {
            try {
              ignore(RepositorySlug(s))
              true
            } catch {
              _ => false
            }
          },
          exp_repo.as_str(),
          "\{label} repository",
        )
        is Some(msg) {
        return Some(msg)
      }
      match fields.get("number") {
        Some(Number(n, ..)) if n.to_int().to_double() == n => {
          let pr_num : PullRequestNumber? = Some(PullRequestNumber(n.to_int())) catch {
            _ => None
          }
          if pr_num is Some(actual) && actual != exp_num {
            return Some(
              "The damaged line has \{label} pull request number \{actual.to_int()}, which disagrees with the shared record \{exp_num.to_int()}.",
            )
          }
          None
        }
        _ => None
      }
    }
    Release(project=exp_proj, forge=exp_forge, repository=exp_repo, tag=exp_tag) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "forge",
          s => {
            try {
              ignore(ForgeHost(s))
              true
            } catch {
              _ => false
            }
          },
          exp_forge.as_str(),
          "\{label} forge",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "repository",
          s => {
            try {
              ignore(RepositorySlug(s))
              true
            } catch {
              _ => false
            }
          },
          exp_repo.as_str(),
          "\{label} repository",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_str_field(
        fields,
        "tag",
        s => {
          try {
            ignore(ReleaseTag(s))
            true
          } catch {
            _ => false
          }
        },
        exp_tag.as_str(),
        "\{label} release tag",
      )
    }
    Artifact(project=exp_proj, source=exp_src, source_ref=exp_ref) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "source",
          is_valid_source_authority,
          exp_src.as_str(),
          "\{label} source",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_str_field(
        fields,
        "source_ref",
        is_valid_source_ref,
        exp_ref.as_str(),
        "\{label} source_ref",
      )
    }
    LiveRun(project=exp_proj, run_id=exp_run) => {
      if check_valid_str_field(
          fields,
          "project",
          is_valid_project_id,
          exp_proj.to_string(),
          "\{label} project",
        )
        is Some(msg) {
        return Some(msg)
      }
      let actual_run : @app.LiveRunId? = Some(req_live_run_id(fields, "run_id")) catch {
        _ => None
      }
      if actual_run is Some(r) && r != exp_run {
        return Some(
          "The damaged line has \{label} run_id that disagrees with the shared record.",
        )
      }
      None
    }
  }
}

///|
fn check_observation_disagreement(
  project : @app.ProjectId,
  hints : ReadableLineHints,
  expected_raw : LedgerObservationPayload,
) -> String? {
  let expected = normalize_observation_project(expected_raw, project)
  let raw_json : Json? = match hints.body.get("observation") {
    Some(v) => Some(v)
    None => hints.partial_nested.get("observation").map(m => Json::object(m))
  }
  guard raw_json is Some(val) else { return None }
  let decoded : LedgerObservationPayload? = Some(decode_observation_json(val)) catch {
    _ => None
  }
  if decoded is Some(actual) {
    if actual != expected {
      return Some(
        "The damaged line has an observation that disagrees with the shared record.",
      )
    }
    return None
  }
  // Partially damaged observation: check known wrapper constructor and intact subfields.
  guard val is Object(wrapper) && wrapper.length() == 1 else { return None }
  let mut ctor = ""
  let mut inner : Json = Json::null()
  for k, v in wrapper {
    ctor = k
    inner = v
  }
  let known_ctors : ReadOnlyArray[String] = [
    "PullRequestStateObserved", "RunOutcomeObserved", "ReleasePublished", "OutcomeAssessed",
    "ReleaseFeedbackRecorded",
  ]
  if !known_ctors.contains(ctor) {
    return None
  }
  let expected_ctor = match expected {
    PullRequestStateObserved(..) => "PullRequestStateObserved"
    RunOutcomeObserved(..) => "RunOutcomeObserved"
    ReleasePublished(..) => "ReleasePublished"
    OutcomeAssessed(..) => "OutcomeAssessed"
    ReleaseFeedbackRecorded(..) => "ReleaseFeedbackRecorded"
  }
  if ctor != expected_ctor {
    return Some(
      "The damaged line has observation kind '\{ctor}', which disagrees with the shared record '\{expected_ctor}'.",
    )
  }
  guard inner is Object(fields) else { return None }
  match expected {
    PullRequestStateObserved(pr=exp_pr, state=exp_state, authoritative=exp_auth) => {
      if fields.get("pr") is Some(pr_j) {
        let pr_dec : PullRequestRef? = Some(decode_pr_ref_json(pr_j)) catch {
          _ => None
        }
        if pr_dec is Some(actual_pr) && actual_pr != exp_pr {
          return Some(
            "The damaged line has observation pull request that disagrees with the shared record.",
          )
        }
      }
      if fields.get("state") is Some(String(s)) {
        let st : PullRequestObservedState? = Some(parse_pr_state_label(s)) catch {
          _ => None
        }
        if st is Some(actual_st) && actual_st != exp_state {
          return Some(
            "The damaged line has pull request state '\{s}', which disagrees with the shared record.",
          )
        }
      }
      match fields.get("authoritative") {
        Some(True) if !exp_auth =>
          Some(
            "The damaged line has authoritative=true, which disagrees with the shared record.",
          )
        Some(False) if exp_auth =>
          Some(
            "The damaged line has authoritative=false, which disagrees with the shared record.",
          )
        _ => None
      }
    }
    RunOutcomeObserved(run=exp_run, outcome=exp_outcome) => {
      if fields.get("run") is Some(run_j) {
        let run_dec : LiveRunRef? = Some(decode_live_run_ref_json(run_j)) catch {
          _ => None
        }
        if run_dec is Some(actual_run) && actual_run != exp_run {
          return Some(
            "The damaged line has observation run that disagrees with the shared record.",
          )
        }
      }
      if fields.get("outcome") is Some(String(s)) {
        let oc : RunObservedOutcome? = Some(parse_run_outcome_label(s)) catch {
          _ => None
        }
        if oc is Some(actual_oc) && actual_oc != exp_outcome {
          return Some(
            "The damaged line has run outcome '\{s}', which disagrees with the shared record.",
          )
        }
      }
      None
    }
    ReleasePublished(release=exp_rel, delivered_revision=exp_rev) => {
      if fields.get("release") is Some(rel_j) {
        let rel_dec : ReleaseRef? = Some(decode_release_ref_json(rel_j)) catch {
          _ => None
        }
        if rel_dec is Some(actual_rel) && actual_rel != exp_rel {
          return Some(
            "The damaged line has observation release that disagrees with the shared record.",
          )
        }
      }
      match fields.get("delivered_revision") {
        Some(Null) if exp_rev is Some(_) =>
          return Some(
            "The damaged line omits delivered_revision, which disagrees with the shared record.",
          )
        Some(rev_j) => {
          let rev_dec : DiscoveryRevisionRef? = Some(
            decode_discovery_rev_ref_json(rev_j),
          ) catch {
            _ => None
          }
          if rev_dec is Some(actual_rev) {
            if exp_rev != Some(actual_rev) {
              return Some(
                "The damaged line has delivered_revision that disagrees with the shared record.",
              )
            }
          }
        }
        None => ()
      }
      None
    }
    OutcomeAssessed(subject=exp_sub, status=exp_status, summary=exp_summary) => {
      if fields.get("subject") is Some(sub_j) {
        let sub_hints : ReadableLineHints = {
          ..ReadableLineHints::empty(),
          body: Map([("subject", sub_j)]),
        }
        if check_entity_ref_disagreement(
            project, sub_hints, "subject", exp_sub, "outcome subject",
          )
          is Some(msg) {
          return Some(msg)
        }
      }
      if fields.get("status") is Some(String(s)) {
        let st : GoalOutcomeStatus? = Some(parse_goal_outcome_label(s)) catch {
          _ => None
        }
        if st is Some(actual_st) && actual_st != exp_status {
          return Some(
            "The damaged line has outcome status '\{s}', which disagrees with the shared record.",
          )
        }
      }
      check_valid_str_field(
        fields,
        "summary",
        is_valid_rationale,
        exp_summary.as_str(),
        "outcome summary",
      )
    }
    ReleaseFeedbackRecorded(
      release=exp_rel,
      origin_discovery=exp_orig_d,
      origin_revision=exp_orig_r,
      followup_discovery=exp_follow,
      summary=exp_summary,
    ) => {
      if fields.get("release") is Some(rel_j) {
        let rel_dec : ReleaseRef? = Some(decode_release_ref_json(rel_j)) catch {
          _ => None
        }
        if rel_dec is Some(actual_rel) && actual_rel != exp_rel {
          return Some(
            "The damaged line has feedback release that disagrees with the shared record.",
          )
        }
      }
      if check_valid_str_field(
          fields,
          "origin_discovery",
          is_valid_discovery_id,
          exp_orig_d.as_str(),
          "origin_discovery",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_revision_field(
          fields, "origin_revision", exp_orig_r, "origin_revision",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          fields,
          "followup_discovery",
          is_valid_discovery_id,
          exp_follow.as_str(),
          "followup_discovery",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_str_field(
        fields,
        "summary",
        is_valid_rationale,
        exp_summary.as_str(),
        "feedback summary",
      )
    }
  }
}

///|
fn check_resolution_disagreement(
  hints : ReadableLineHints,
  expected : CorrectionResolution,
) -> String? {
  let raw_json : Json? = match hints.body.get("resolution") {
    Some(v) => Some(v)
    None => hints.partial_nested.get("resolution").map(m => Json::object(m))
  }
  guard raw_json is Some(val) else { return None }
  let decoded : CorrectionResolution? = Some(decode_resolution_json(val)) catch {
    _ => None
  }
  if decoded is Some(actual) {
    if actual != expected {
      return Some(
        "The damaged line has a correction resolution that disagrees with the shared record.",
      )
    }
    return None
  }
  // Partially damaged resolution wrapper (e.g. Disputed with intact authoritative_fact).
  match val {
    Object({ "Disputed": Object(fields), .. }) =>
      match expected {
        Disputed(authoritative_fact=exp_af) =>
          match (fields.get("authoritative_fact"), exp_af) {
            (Some(String(raw)), Some(exp)) if is_valid_fact_id(raw) &&
              raw != exp.as_str() =>
              Some(
                "The damaged line has authoritative_fact '\{raw}', which disagrees with the shared record '\{exp.as_str()}'.",
              )
            (Some(String(raw)), None) if is_valid_fact_id(raw) =>
              Some(
                "The damaged line has authoritative_fact '\{raw}', which is absent from the shared record.",
              )
            _ => None
          }
        _ =>
          Some(
            "The damaged line has correction resolution 'Disputed', which disagrees with the shared record.",
          )
      }
    _ => None
  }
}

///|
/// Returns a disagreement reason if any readable semantic field from the
/// damaged line contradicts `payload` (`RPR-2` limit 3).
fn readable_hints_disagreement(
  project : @app.ProjectId,
  hints : ReadableLineHints,
  payload : ShareableFactPayload,
) -> String? {
  if hints.fact_id is Some(fid) &&
    is_valid_fact_id(fid) &&
    fid != payload.fact_id().as_str() {
    return Some(
      "The damaged line has fact identifier '\{fid}', which disagrees with the shared record '\{payload.fact_id().as_str()}'.",
    )
  }
  if hints.event_ctor is Some(ctor) &&
    !ctor.is_empty() &&
    ctor != local_event_ctor_for_payload(payload) {
    return Some(
      "The damaged line has event '\{ctor}', which disagrees with the shared record '\{local_event_ctor_for_payload(payload)}'.",
    )
  }
  let body = hints.body
  match payload {
    DiscoveryPublished(
      discovery_id~,
      title~,
      producer~,
      source_ref~,
      rationale~,
      recorded_at~,
      ..
    ) => {
      if check_valid_str_field(
          body,
          "project",
          is_valid_project_id,
          project.to_string(),
          "project",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "discovery_id",
          is_valid_discovery_id,
          discovery_id.as_str(),
          "discovery identifier",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "title",
          is_valid_title,
          title.as_str(),
          "title",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "producer",
          is_valid_producer,
          producer.as_str(),
          "producer",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "source_ref",
          is_valid_source_ref,
          source_ref.as_str(),
          "source_ref",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "rationale",
          is_valid_rationale,
          rationale.as_str(),
          "rationale",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_unix_millis_field(
        body, "recorded_at", recorded_at, "recorded_at timestamp",
      )
    }
    ReadyRevisionPublished(
      revision~,
      supersedes~,
      intent_uri~,
      source_ref~,
      source_digest~,
      producer~,
      rationale~,
      recorded_at~,
      ..
    ) => {
      if check_valid_revision_field(body, "revision", revision, "revision")
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_opt_revision_field(
          body,
          "supersedes",
          supersedes,
          hints.parsed_complete,
          "supersedes",
        )
        is Some(msg) {
        return Some(msg)
      }
      match (body.get("intent_uri"), intent_uri) {
        (Some(String(raw)), Some(exp)) if is_valid_intent_uri(raw) &&
          raw != exp.as_str() =>
          return Some(
            "The damaged line has intent_uri '\{raw}', which disagrees with the shared record '\{exp.as_str()}'.",
          )
        (Some(String(raw)), None) if is_valid_intent_uri(raw) =>
          return Some(
            "The damaged line has intent_uri '\{raw}', which is absent from the shared record.",
          )
        (Some(Null), Some(exp)) =>
          return Some(
            "The damaged line omits intent_uri, which disagrees with the shared record '\{exp.as_str()}'.",
          )
        (None, Some(exp)) if hints.parsed_complete =>
          return Some(
            "The damaged line omits intent_uri, which disagrees with the shared record '\{exp.as_str()}'.",
          )
        _ => ()
      }
      if check_valid_str_field(
          body,
          "source_ref",
          is_valid_source_ref,
          source_ref.as_str(),
          "source_ref",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "source_digest",
          is_valid_source_digest,
          source_digest.as_str(),
          "source_digest",
        )
        is Some(msg) {
        return Some(msg)
      }
      if body.get("status") is Some(String(st)) {
        let parsed_st : RevisionStatus? = Some(parse_status_label(st)) catch {
          _ => None
        }
        if parsed_st is Some(actual_st) && actual_st != Ready {
          return Some(
            "The damaged line has revision status '\{st}', which disagrees with the shared Ready revision.",
          )
        }
      }
      if check_valid_str_field(
          body,
          "producer",
          is_valid_producer,
          producer.as_str(),
          "producer",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "rationale",
          is_valid_rationale,
          rationale.as_str(),
          "rationale",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_unix_millis_field(
        body, "recorded_at", recorded_at, "recorded_at timestamp",
      )
    }
    DiscoveryDeferredPublished(producer~, rationale~, recorded_at~, ..)
    | DiscoveryWithdrawnPublished(producer~, rationale~, recorded_at~, ..) => {
      if check_valid_str_field(
          body,
          "producer",
          is_valid_producer,
          producer.as_str(),
          "producer",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "rationale",
          is_valid_rationale,
          rationale.as_str(),
          "rationale",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_unix_millis_field(
        body, "recorded_at", recorded_at, "recorded_at timestamp",
      )
    }
    IntentHandoffPublished(
      revision~,
      intent_uri~,
      source_digest~,
      workflow~,
      workflow_digest~,
      gate~,
      evidence_refs~,
      producer~,
      rationale~,
      recorded_at~,
      ..
    ) => {
      // `workspace` is intentionally omitted by `IntentHandoffPublished` (Limit 4).
      if check_valid_revision_field(body, "revision", revision, "revision")
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "intent_uri",
          is_valid_intent_uri,
          intent_uri.as_str(),
          "intent_uri",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "source_digest",
          is_valid_source_digest,
          source_digest.as_str(),
          "source_digest",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "workflow",
          is_valid_workflow_name,
          workflow.to_string(),
          "workflow",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "workflow_digest",
          is_valid_workflow_digest,
          workflow_digest.to_string(),
          "workflow_digest",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "gate",
          is_valid_gate_name,
          gate.as_str(),
          "gate",
        )
        is Some(msg) {
        return Some(msg)
      }
      if body.get("evidence_refs") is Some(Array(items)) {
        let parsed_refs : Array[EvidenceRef] = []
        let mut all_valid = true
        for i, item in items {
          match item {
            String(raw) => {
              let er : EvidenceRef? = Some(EvidenceRef(raw)) catch { _ => None }
              match er {
                Some(v) => {
                  if i >= evidence_refs.length() || v != evidence_refs[i] {
                    return Some(
                      "The damaged line has evidence_refs that disagree with the shared record.",
                    )
                  }
                  parsed_refs.push(v)
                }
                None => all_valid = false
              }
            }
            _ => all_valid = false
          }
        }
        if all_valid && parsed_refs.length() != evidence_refs.length() {
          return Some(
            "The damaged line has evidence_refs that disagree with the shared record.",
          )
        }
      }
      if check_valid_str_field(
          body,
          "producer",
          is_valid_producer,
          producer.as_str(),
          "producer",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "rationale",
          is_valid_rationale,
          rationale.as_str(),
          "rationale",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_valid_unix_millis_field(
        body, "recorded_at", recorded_at, "recorded_at timestamp",
      )
    }
    EffortPublished(effort_id~, kind~, title~, provenance~, ..) => {
      if check_valid_str_field(
          body,
          "project",
          is_valid_project_id,
          project.to_string(),
          "project",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "effort_id",
          is_valid_effort_id,
          effort_id.as_str(),
          "effort identifier",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_effort_kind_disagreement(body, kind) is Some(msg) {
        return Some(msg)
      }
      if check_valid_str_field(
          body,
          "title",
          is_valid_title,
          title.as_str(),
          "title",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_provenance_disagreement(hints, provenance)
    }
    LinkAddedPublished(link_id~, from_ref~, to_ref~, relation~, provenance~, ..) => {
      if check_valid_str_field(
          body,
          "link_id",
          is_valid_link_id,
          link_id.as_str(),
          "link identifier",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_entity_ref_disagreement(
          project, hints, "from_ref", from_ref, "link source 'from_ref'",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_entity_ref_disagreement(
          project, hints, "to_ref", to_ref, "link destination 'to_ref'",
        )
        is Some(msg) {
        return Some(msg)
      }
      if body.get("relation") is Some(String(rel)) {
        let parsed_rel : LinkRelation? = Some(parse_relation_label(rel)) catch {
          _ => None
        }
        if parsed_rel is Some(actual_rel) && actual_rel != relation {
          return Some(
            "The damaged line has link relation '\{rel}', which disagrees with the shared record relation '\{relation_label(relation)}'.",
          )
        }
      }
      check_provenance_disagreement(hints, provenance)
    }
    LinkRemovedPublished(link_id~, provenance~, ..) => {
      if check_valid_str_field(
          body,
          "link_id",
          is_valid_link_id,
          link_id.as_str(),
          "link identifier",
        )
        is Some(msg) {
        return Some(msg)
      }
      check_provenance_disagreement(hints, provenance)
    }
    ObservationPublished(observation~, provenance~, ..) => {
      if check_observation_disagreement(project, hints, observation)
        is Some(msg) {
        return Some(msg)
      }
      check_provenance_disagreement(hints, provenance)
    }
    FactCorrectedPublished(corrects_fact~, resolution~, provenance~, ..) => {
      if check_valid_str_field(
          body,
          "corrects_fact",
          is_valid_fact_id,
          corrects_fact.as_str(),
          "corrected fact",
        )
        is Some(msg) {
        return Some(msg)
      }
      if check_resolution_disagreement(hints, resolution) is Some(msg) {
        return Some(msg)
      }
      check_provenance_disagreement(hints, provenance)
    }
  }
}

///|
/// Decodes all published shareable facts for `stream` from `published_history`.
/// Keeps ALL candidates per `fact_id` so cross-clone `fact_id` collisions are
/// detected and refused under `RPR-2` Limit 1 (`P1-5`).
fn load_shared_facts_for_stream(
  stream : LedgerStream,
  history : @journal.History,
) -> (Map[String, SharedFactCandidate], Map[String, Array[SharedFactCandidate]]) {
  let by_export_id : Map[String, SharedFactCandidate] = Map([])
  let by_fact_id : Map[String, Array[SharedFactCandidate]] = Map([])
  let pub_sid : @eventing.StreamId = match stream {
    Discovery(disc_id) => published_discovery_stream_id(disc_id)
    Links => published_links_stream_id()
    ArchivedRuns | Unknown => return (by_export_id, by_fact_id)
  }
  for entry in history.read(pub_sid) {
    for ev in entry.batch.events {
      let payload : ShareableFactPayload? = Some(
        decode_shareable_fact_bytes(ev.payload),
      ) catch {
        _ => None
      }
      if payload is Some(p) {
        let cand : SharedFactCandidate = {
          export_event_id: ev.id.as_string(),
          fact_id: p.fact_id(),
          payload: p,
        }
        by_export_id[cand.export_event_id] = cand
        let fid_key = cand.fact_id.as_str()
        match by_fact_id.get(fid_key) {
          Some(arr) => arr.push(cand)
          None => by_fact_id[fid_key] = [cand]
        }
      }
    }
  }
  (by_export_id, by_fact_id)
}

///|
/// Evaluates whether `(stream, local_stream_name, pos)` has exactly one certain
/// shared record eligible for restore under all four RPR-2 limits (`Finding 7`).
fn find_restore_candidate(
  project : @app.ProjectId,
  stream : LedgerStream,
  local_stream_name : String,
  pos : Int64,
  raw_text : String?,
  receipts : ReadOnlyArray[ExportReceiptRecord]?,
  shared : SharedRecordsStatus,
  kept_fact_ids_in_stream : Map[String, Int64],
) -> RestoreCandidateResult {
  let snap = match shared {
    Available(s) => s
    NotConfigured => return NotRestorable(reason=None)
    Unavailable(reason~) =>
      return NotRestorable(
        reason=Some(
          "Shared records are not available on this machine (\{reason}), so this record cannot be restored.",
        ),
      )
  }
  if stream is (ArchivedRuns | Unknown) {
    return NotRestorable(reason=None)
  }
  let (by_export_id, by_fact_id) = load_shared_facts_for_stream(
    stream,
    snap.published_history,
  )
  let hints = extract_readable_line_hints(raw_text)

  // Step 1: Collect receipt claims for `(local_stream_name, pos)`. Count ALL
  // distinct receipt claims BEFORE filtering by `published_history` so Limit 1
  // still refuses when two distinct receipts claim this position even if only
  // one of them is present in the local shared branch.
  let raw_receipt_claims : Map[String, Unit] = Map([])
  let receipt_candidates : Array[SharedFactCandidate] = []
  let seen_fact_ids : Map[String, Unit] = Map([])
  let mut ambiguous_fact_id_in_receipt = false
  if receipts is Some(recs) {
    for rec in recs {
      for entry in rec.entries {
        if entry.local_stream == local_stream_name &&
          entry.local_sequence == pos {
          let claim_key = "\{entry.local_fact_id.as_str()}|\{entry.export_event_id}"
          raw_receipt_claims[claim_key] = ()
          let found : SharedFactCandidate? = match
            by_export_id.get(entry.export_event_id) {
            Some(c) => Some(c)
            None =>
              match by_fact_id.get(entry.local_fact_id.as_str()) {
                Some([single]) => Some(single)
                Some(many) if many.length() > 1 => {
                  ambiguous_fact_id_in_receipt = true
                  None
                }
                _ => None
              }
          }
          if found is Some(cand) {
            let key = "\{cand.fact_id.as_str()}|\{cand.export_event_id}"
            if !seen_fact_ids.contains(key) {
              seen_fact_ids[key] = ()
              receipt_candidates.push(cand)
            }
          }
        }
      }
    }
  }

  // Limit 1: two distinct shared records claim this position, or a receipt's
  // fact_id matches multiple distinct shared records across clones (`P1-5`).
  if ambiguous_fact_id_in_receipt {
    return NotRestorable(
      reason=Some(
        "Multiple shared records share the fact identifier recorded for position \{pos}, so restore is refused.",
      ),
    )
  }
  if raw_receipt_claims.length() > 1 {
    return NotRestorable(
      reason=Some(
        "The receipts connect \{raw_receipt_claims.length()} different shared records to position \{pos}, so restore is refused.",
      ),
    )
  }
  if receipt_candidates.length() > 1 {
    return NotRestorable(
      reason=Some(
        "The receipts connect \{receipt_candidates.length()} different shared records to position \{pos}, so restore is refused.",
      ),
    )
  }
  // If a receipt claims this position, NEVER fall through to `hints.fact_id`
  // when that receipt's shared record is absent from local history (`P1-5`).
  if raw_receipt_claims.length() == 1 && receipt_candidates.is_empty() {
    return NotRestorable(
      reason=Some(
        "The receipt for position \{pos} names a shared record that is not available in the local shared branch, so restore is refused.",
      ),
    )
  }

  // Step 2: Resolve candidate from receipt OR (when no receipt claims this
  // position) from an exact unique readable `fact_id` in the damaged line.
  // Never match by title or timestamp.
  let chosen : SharedFactCandidate = match receipt_candidates.get(0) {
    Some(c) => c
    None =>
      match hints.fact_id {
        Some(fid) =>
          match by_fact_id.get(fid) {
            Some([single]) => single
            Some(many) if many.length() > 1 =>
              return NotRestorable(
                reason=Some(
                  "Multiple shared records share fact identifier '\{fid}', so restore is refused.",
                ),
              )
            _ => return NotRestorable(reason=None)
          }
        None => return NotRestorable(reason=None)
      }
  }

  // Limit 2: the shared fact already exists at a different readable position.
  if kept_fact_ids_in_stream.get(chosen.fact_id.as_str()) is Some(other_pos) &&
    other_pos != pos {
    return NotRestorable(
      reason=Some(
        "The shared record '\{chosen.fact_id.as_str()}' is already at position \{other_pos}, so restore at position \{pos} is refused.",
      ),
    )
  }

  // Limit 3: any readable semantic field in the damaged line disagrees with the shared record.
  if readable_hints_disagreement(project, hints, chosen.payload) is Some(msg) {
    return NotRestorable(reason=Some(msg))
  }

  // Limit 4: published handoffs omit their local workspace reference.
  let missing_values : ReadOnlyArray[String] = match chosen.payload {
    IntentHandoffPublished(..) => ["workspace"]
    _ => []
  }
  CanRestore(payload=chosen.payload, missing_values~)
}

///|
/// Reconstructs a local `WorkflowLedgerEvent` from a discovery `ShareableFactPayload`.
fn local_discovery_event_of_payload(
  project : @app.ProjectId,
  payload : ShareableFactPayload,
) -> (WorkflowLedgerEvent, @app.UnixMillis)? {
  match payload {
    DiscoveryPublished(
      fact_id~,
      discovery_id~,
      title~,
      producer~,
      source_ref~,
      rationale~,
      recorded_at~,
      ..
    ) =>
      Some(
        (
          DiscoveryRecorded(
            fact_id~,
            project~,
            discovery_id~,
            title~,
            producer~,
            source_ref~,
            rationale~,
            recorded_at~,
          ),
          recorded_at,
        ),
      )
    ReadyRevisionPublished(
      fact_id~,
      revision~,
      supersedes~,
      intent_uri~,
      source_ref~,
      source_digest~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      Some(
        (
          RevisionRecorded(
            fact_id~,
            revision~,
            supersedes~,
            intent_uri~,
            source_ref~,
            source_digest~,
            status=Ready,
            producer~,
            rationale~,
            recorded_at~,
          ),
          recorded_at,
        ),
      )
    DiscoveryDeferredPublished(fact_id~, producer~, rationale~, recorded_at~) =>
      Some(
        (
          DiscoveryDeferred(fact_id~, producer~, rationale~, recorded_at~),
          recorded_at,
        ),
      )
    DiscoveryWithdrawnPublished(fact_id~, producer~, rationale~, recorded_at~) =>
      Some(
        (
          DiscoveryWithdrawn(fact_id~, producer~, rationale~, recorded_at~),
          recorded_at,
        ),
      )
    IntentHandoffPublished(
      fact_id~,
      revision~,
      intent_uri~,
      source_digest~,
      workflow~,
      workflow_digest~,
      gate~,
      evidence_refs~,
      producer~,
      rationale~,
      recorded_at~,
    ) =>
      Some(
        (
          IntentHandoffRecorded(
            workspace=None,
            fact_id~,
            revision~,
            intent_uri~,
            source_digest~,
            workflow~,
            workflow_digest~,
            gate~,
            evidence_refs~,
            producer~,
            rationale~,
            recorded_at~,
          ),
          recorded_at,
        ),
      )
    _ => None
  }
}

///|
/// Reconstructs a local `LedgerLinkEvent` from a link `ShareableFactPayload`.
fn local_link_event_of_payload(
  project : @app.ProjectId,
  payload : ShareableFactPayload,
) -> (LedgerLinkEvent, @app.UnixMillis)? {
  match payload {
    EffortPublished(fact_id~, effort_id~, kind~, title~, provenance~, ..) =>
      Some(
        (
          EffortRegistered(
            fact_id~,
            project~,
            effort_id~,
            kind~,
            title~,
            provenance~,
          ),
          provenance.observed_at(),
        ),
      )
    LinkAddedPublished(
      fact_id~,
      link_id~,
      from_ref~,
      to_ref~,
      relation~,
      provenance~,
    ) =>
      Some(
        (
          LinkAdded(
            fact_id~,
            link_id~,
            from_ref=normalize_entity_project(from_ref, project),
            to_ref=normalize_entity_project(to_ref, project),
            relation~,
            provenance~,
          ),
          provenance.observed_at(),
        ),
      )
    LinkRemovedPublished(fact_id~, link_id~, provenance~) =>
      Some(
        (LinkRemoved(fact_id~, link_id~, provenance~), provenance.observed_at()),
      )
    ObservationPublished(fact_id~, observation~, provenance~) =>
      Some(
        (
          ObservationRecorded(
            fact_id~,
            observation=normalize_observation_project(observation, project),
            provenance~,
          ),
          provenance.observed_at(),
        ),
      )
    FactCorrectedPublished(fact_id~, corrects_fact~, resolution~, provenance~) =>
      Some(
        (
          FactCorrected(fact_id~, corrects_fact~, resolution~, provenance~),
          provenance.observed_at(),
        ),
      )
    _ => None
  }
}
