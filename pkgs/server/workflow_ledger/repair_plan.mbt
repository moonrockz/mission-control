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
/// Readable scalar hints extracted from a damaged JSON or truncated JSONL line
/// for RPR-2 identity matching and disagreement detection.
priv struct ReadableLineHints {
  fact_id : String?
  event_ctor : String?
  link_id : String?
  effort_id : String?
  discovery_id : String?
  producer : String?
  revision : Int32?
  title : String?
  rationale : String?
  source_ref : String?
  source_digest : String?
  status : String?
  relation : String?
  corrects_fact : String?
}

///|
fn ReadableLineHints::empty() -> ReadableLineHints {
  {
    fact_id: None,
    event_ctor: None,
    link_id: None,
    effort_id: None,
    discovery_id: None,
    producer: None,
    revision: None,
    title: None,
    rationale: None,
    source_ref: None,
    source_digest: None,
    status: None,
    relation: None,
    corrects_fact: None,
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
/// Extracts a complete non-negative integer following `"<key>":` in raw text,
/// requiring a clear JSON delimiter (`,`, `}`, or whitespace) after the digits
/// so a truncated number at the end of a cut line is not misread.
fn scan_json_int32_field(text : String, key : String) -> Int32? {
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
      let start = k
      while k < len && chars[k] >= '0' && chars[k] <= '9' {
        k += 1
      }
      if k > start &&
        k < len &&
        (
          chars[k] == ',' ||
          chars[k] == '}' ||
          chars[k] == ' ' ||
          chars[k] == '\t'
        ) {
        let digits = String::from_array(chars[start:k])
        let parsed : Json? = Some(@json.parse(digits)) catch { _ => None }
        if parsed is Some(Number(n, ..)) {
          let v = n.to_int()
          if v.to_double() == n {
            return Some(v)
          }
        }
      }
    }
    i += 1
  }
  None
}

///|
/// Scans `"event":{"<CtorName>":` in raw text when full JSON parsing fails.
fn scan_event_ctor(text : String) -> String? {
  let needle = "\"event\":{"
  let chars = text.to_array()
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
      while k < len && (chars[k] == ' ' || chars[k] == '\t') {
        k += 1
      }
      if k < len && chars[k] == '"' {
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
            if k + 1 < len && chars[k + 1] == ':' {
              let slice = String::from_array(chars[start:k + 1])
              let parsed : Json? = Some(@json.parse(slice)) catch { _ => None }
              if parsed is Some(String(s)) {
                return Some(s)
              }
            }
            return None
          }
          k += 1
        }
      }
    }
    i += 1
  }
  None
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
              let str_field = (obj : Map[String, Json], key : String) => {
                match obj.get(key) {
                  Some(String(s)) => Some(s)
                  _ => None
                }
              }
              let producer = match str_field(body, "producer") {
                Some(p) => Some(p)
                None =>
                  match body.get("provenance") {
                    Some(Object(prov)) => str_field(prov, "producer")
                    _ => None
                  }
              }
              let rationale = match str_field(body, "rationale") {
                Some(r) => Some(r)
                None =>
                  match body.get("provenance") {
                    Some(Object(prov)) => str_field(prov, "rationale")
                    _ => None
                  }
              }
              let single_key_ctor = (obj : Map[String, Json], key : String) => {
                match obj.get(key) {
                  Some(String(s)) => Some(s)
                  Some(Object(m)) if m.length() == 1 => {
                    let mut out : String? = None
                    for k, _ in m {
                      out = Some(k)
                    }
                    out
                  }
                  _ => None
                }
              }
              let revision = match body.get("revision") {
                Some(Number(n, ..)) => {
                  let v = n.to_int()
                  if v.to_double() == n {
                    Some(v)
                  } else {
                    None
                  }
                }
                _ => None
              }
              return {
                fact_id: str_field(body, "fact_id"),
                event_ctor: Some(ctor),
                link_id: str_field(body, "link_id"),
                effort_id: str_field(body, "effort_id"),
                discovery_id: str_field(body, "discovery_id"),
                producer,
                revision,
                title: str_field(body, "title"),
                rationale,
                source_ref: str_field(body, "source_ref"),
                source_digest: str_field(body, "source_digest"),
                status: single_key_ctor(body, "status"),
                relation: single_key_ctor(body, "relation"),
                corrects_fact: str_field(body, "corrects_fact"),
              }
            }
            _ =>
              return { ..ReadableLineHints::empty(), event_ctor: Some(ctor), }
          }
        }
        _ => ()
      }
    }
    _ => ()
  }
  {
    fact_id: scan_json_string_field(text, "fact_id"),
    event_ctor: scan_event_ctor(text),
    link_id: scan_json_string_field(text, "link_id"),
    effort_id: scan_json_string_field(text, "effort_id"),
    discovery_id: scan_json_string_field(text, "discovery_id"),
    producer: scan_json_string_field(text, "producer"),
    revision: scan_json_int32_field(text, "revision"),
    title: scan_json_string_field(text, "title"),
    rationale: scan_json_string_field(text, "rationale"),
    source_ref: scan_json_string_field(text, "source_ref"),
    source_digest: scan_json_string_field(text, "source_digest"),
    status: scan_json_string_field(text, "status"),
    relation: scan_json_string_field(text, "relation"),
    corrects_fact: scan_json_string_field(text, "corrects_fact"),
  }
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
/// Returns a disagreement reason if any readable field from the damaged line
/// contradicts `payload` (`RPR-2` limit 3).
fn readable_hints_disagreement(
  hints : ReadableLineHints,
  payload : ShareableFactPayload,
) -> String? {
  if hints.fact_id is Some(fid) && fid != payload.fact_id().as_str() {
    return Some(
      "The damaged line has fact identifier '\{fid}', which disagrees with the shared record '\{payload.fact_id().as_str()}'.",
    )
  }
  if hints.event_ctor is Some(ctor) &&
    ctor != local_event_ctor_for_payload(payload) {
    return Some(
      "The damaged line has event '\{ctor}', which disagrees with the shared record '\{local_event_ctor_for_payload(payload)}'.",
    )
  }
  let payload_producer = match payload {
    DiscoveryPublished(producer~, ..)
    | ReadyRevisionPublished(producer~, ..)
    | DiscoveryDeferredPublished(producer~, ..)
    | DiscoveryWithdrawnPublished(producer~, ..)
    | IntentHandoffPublished(producer~, ..) => producer.as_str()
    EffortPublished(provenance~, ..)
    | LinkAddedPublished(provenance~, ..)
    | LinkRemovedPublished(provenance~, ..)
    | ObservationPublished(provenance~, ..)
    | FactCorrectedPublished(provenance~, ..) => provenance.producer().as_str()
  }
  if hints.producer is Some(p) && p != payload_producer {
    return Some(
      "The damaged line has producer '\{p}', which disagrees with the shared record producer '\{payload_producer}'.",
    )
  }
  match (hints.link_id, payload) {
    (Some(lid), LinkAddedPublished(link_id~, ..))
    | (Some(lid), LinkRemovedPublished(link_id~, ..)) if lid != link_id.as_str() =>
      return Some(
        "The damaged line has link identifier '\{lid}', which disagrees with the shared record '\{link_id.as_str()}'.",
      )
    _ => ()
  }
  match (hints.effort_id, payload) {
    (Some(eid), EffortPublished(effort_id~, ..)) if eid != effort_id.as_str() =>
      return Some(
        "The damaged line has effort identifier '\{eid}', which disagrees with the shared record '\{effort_id.as_str()}'.",
      )
    _ => ()
  }
  match (hints.discovery_id, payload) {
    (Some(did), DiscoveryPublished(discovery_id~, ..)) if did !=
      discovery_id.as_str() =>
      return Some(
        "The damaged line has discovery identifier '\{did}', which disagrees with the shared record '\{discovery_id.as_str()}'.",
      )
    _ => ()
  }
  match (hints.revision, payload) {
    (Some(rev), ReadyRevisionPublished(revision~, ..))
    | (Some(rev), IntentHandoffPublished(revision~, ..)) if rev !=
      revision.to_int() =>
      return Some(
        "The damaged line has revision \{rev}, which disagrees with the shared record revision \{revision.to_int()}.",
      )
    _ => ()
  }
  match (hints.title, payload) {
    (Some(t), DiscoveryPublished(title~, ..))
    | (Some(t), EffortPublished(title~, ..)) if t != title.as_str() =>
      return Some(
        "The damaged line has title '\{t}', which disagrees with the shared record title '\{title.as_str()}'.",
      )
    _ => ()
  }
  let payload_rationale = match payload {
    DiscoveryPublished(rationale~, ..)
    | ReadyRevisionPublished(rationale~, ..)
    | DiscoveryDeferredPublished(rationale~, ..)
    | DiscoveryWithdrawnPublished(rationale~, ..)
    | IntentHandoffPublished(rationale~, ..) => rationale.as_str()
    EffortPublished(provenance~, ..)
    | LinkAddedPublished(provenance~, ..)
    | LinkRemovedPublished(provenance~, ..)
    | ObservationPublished(provenance~, ..)
    | FactCorrectedPublished(provenance~, ..) => provenance.rationale().as_str()
  }
  if hints.rationale is Some(r) && r != payload_rationale {
    return Some(
      "The damaged line has rationale '\{r}', which disagrees with the shared record rationale '\{payload_rationale}'.",
    )
  }
  match (hints.source_ref, payload) {
    (Some(sr), DiscoveryPublished(source_ref~, ..))
    | (Some(sr), ReadyRevisionPublished(source_ref~, ..)) if sr !=
      source_ref.as_str() =>
      return Some(
        "The damaged line has source_ref '\{sr}', which disagrees with the shared record source_ref '\{source_ref.as_str()}'.",
      )
    _ => ()
  }
  match (hints.source_digest, payload) {
    (Some(sd), ReadyRevisionPublished(source_digest~, ..))
    | (Some(sd), IntentHandoffPublished(source_digest~, ..)) if sd !=
      source_digest.as_str() =>
      return Some(
        "The damaged line has source_digest '\{sd}', which disagrees with the shared record source_digest '\{source_digest.as_str()}'.",
      )
    _ => ()
  }
  match (hints.status, payload) {
    (Some(st), ReadyRevisionPublished(..)) if st != "Ready" =>
      return Some(
        "The damaged line has revision status '\{st}', which disagrees with the shared Ready revision.",
      )
    _ => ()
  }
  match (hints.relation, payload) {
    (Some(rel), LinkAddedPublished(relation~, ..)) => {
      let expected_rel = match relation {
        ContributesTo => "ContributesTo"
        DeliversRevision => "DeliversRevision"
        ExecutesFor => "ExecutesFor"
        ProducesArtifact => "ProducesArtifact"
        FeedbackFrom => "FeedbackFrom"
        Corrects => "Corrects"
      }
      if rel != expected_rel {
        return Some(
          "The damaged line has link relation '\{rel}', which disagrees with the shared record relation '\{expected_rel}'.",
        )
      }
    }
    _ => ()
  }
  match (hints.corrects_fact, payload) {
    (Some(cf), FactCorrectedPublished(corrects_fact~, ..)) if cf !=
      corrects_fact.as_str() =>
      return Some(
        "The damaged line corrects fact '\{cf}', which disagrees with the shared record '\{corrects_fact.as_str()}'.",
      )
    _ => ()
  }
  None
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

  // Limit 3: any readable field in the damaged line disagrees with the shared record.
  if readable_hints_disagreement(hints, chosen.payload) is Some(msg) {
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
