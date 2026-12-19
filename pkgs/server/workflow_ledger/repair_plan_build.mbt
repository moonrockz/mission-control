// Pure four-target repair planner (`plan_ledger_repair`) for
// `repair-ledger-records` Task 3.2 (RPR-1, RPR-2, RPR-3, RPR-4, AUTO-1, SAFE-1).
//
// Zero I/O, zero ambient clocks — runs identically on wasm, wasm-gc, js, and
// native.

///|
fn append_bytes_view(dst : Array[Byte], src : BytesView) -> Unit {
  for b in src {
    dst.push(b)
  }
}

///|
fn append_bytes(dst : Array[Byte], src : Bytes) -> Unit {
  for b in src {
    dst.push(b)
  }
}

///|
/// Mutable technical-identifier allocator shared across all files of one
/// repair plan so newly written or corrected lines never collide with any
/// untouched record. Scans untouched stream files lazily on first allocation.
priv struct TechIdAllocator {
  all_streams : ReadOnlyArray[StreamFile]
  parsed_cache : Map[String, PlacedStreamFile]
  mut scanned : Bool
  used_events : Map[String, Unit]
  used_globals : Map[Int64, Unit]
  used_global_counts : Map[Int64, Int32]
  mut max_global : Int64
  repair_id : RepairId
  mut seq_counter : Int32
}

///|
fn TechIdAllocator::TechIdAllocator(
  all_streams : ReadOnlyArray[StreamFile],
  parsed_cache : Map[String, PlacedStreamFile],
  repair_id : RepairId,
) -> TechIdAllocator {
  {
    all_streams,
    parsed_cache,
    scanned: false,
    used_events: Map([]),
    used_globals: Map([]),
    used_global_counts: Map([]),
    max_global: 0L,
    repair_id,
    seq_counter: 0,
  }
}

///|
fn TechIdAllocator::ensure_scanned(self : TechIdAllocator) -> Unit {
  if self.scanned {
    return
  }
  self.scanned = true
  for sf in self.all_streams {
    let pf = match self.parsed_cache.get(sf.name) {
      Some(p) => p
      None => read_stream_file(sf).place_lines()
    }
    for line in pf.kept() {
      if line.record is (Ok(_) | Err(Newer(_))) {
        let ev = line.event
        let eid = ev.event_id().as_string()
        let gp = ev.global_position().to_int64()
        self.used_events[eid] = ()
        self.used_globals[gp] = ()
        self.used_global_counts[gp] = self.used_global_counts
          .get(gp)
          .unwrap_or(0) +
          1
        if gp > self.max_global {
          self.max_global = gp
        }
      }
    }
  }
}

///|
fn TechIdAllocator::global_position_count(
  self : TechIdAllocator,
  gp : Int64,
) -> Int32 {
  self.ensure_scanned()
  self.used_global_counts.get(gp).unwrap_or(0)
}

///|
fn TechIdAllocator::alloc_event_id(
  self : TechIdAllocator,
  stream_name : String,
  pos : Int64,
) -> @eventing.EventId {
  self.ensure_scanned()
  self.seq_counter += 1
  let base = "rep-\{self.repair_id.as_str()}-\{stream_name}-\{pos}-\{self.seq_counter}"
  let mut candidate = base
  let mut n = 1
  while self.used_events.contains(candidate) {
    n += 1
    candidate = "\{base}-\{n}"
  }
  self.used_events[candidate] = ()
  @eventing.EventId(candidate) catch {
    _ => {
      let fallback = "rep-\{self.seq_counter}-\{pos}-\{n}"
      self.used_events[fallback] = ()
      @eventing.EventId(fallback) catch {
        _ => abort("fallback repair event id must be valid")
      }
    }
  }
}

///|
/// Allocates a free positive `GlobalPosition`, preferring one strictly between
/// `prev_gp` and `next_gp` when available (`RPR-2`), otherwise advancing past
/// `max_global`.
fn TechIdAllocator::alloc_global_position(
  self : TechIdAllocator,
  prev_gp : Int64?,
  next_gp : Int64?,
) -> Int64 {
  self.ensure_scanned()
  match (prev_gp, next_gp) {
    (Some(p), Some(n)) if p + 1L < n => {
      let limit = (p + 64L).min(n - 1L)
      let mut cand = p + 1L
      while cand <= limit {
        if !self.used_globals.contains(cand) {
          self.used_globals[cand] = ()
          if cand > self.max_global {
            self.max_global = cand
          }
          return cand
        }
        cand += 1L
      }
    }
    _ => ()
  }
  self.max_global += 1L
  while self.used_globals.contains(self.max_global) {
    self.max_global += 1L
  }
  self.used_globals[self.max_global] = ()
  self.max_global
}

///|
/// Canonical stream identifier string for a `LedgerStream` + file name.
fn stream_name_of_placed(pf : PlacedStreamFile) -> String {
  match pf.stream {
    Links => project_links_stream_name
    ArchivedRuns => project_retention_stream_name
    Discovery(id) => discovery_stream_name(id)
    Unknown => {
      for entry in pf.lines {
        if entry.0.content is Stored(decoded, _) {
          return decoded.event().stream_id().as_string()
        }
      }
      pf.name
    }
  }
}

///|
/// Extracts the `FactId` from a readable kept line, if it is a normal fact.
fn kept_line_fact_id(line : KeptLine) -> FactId? {
  match line.record {
    Ok(DiscoveryRecord(stored)) => discovery_event_fact_id(stored.event())
    Ok(OtherRecord) =>
      if LedgerStream::of_name(line.event.stream_id().as_string()) is Links {
        let ev : StoredLinkEvent? = Some(read_stored_link_event(line.event)) catch {
          _ => None
        }
        ev.bind(s => link_event_fact_id(s.event()))
      } else {
        None
      }
    _ => None
  }
}

///|
/// Short human summary for one readable line in a `TwoRecords` choice.
fn line_summary_for_choice(line : LedgerLine) -> String {
  match line.content {
    Stored(decoded, Ok(DiscoveryRecord(stored))) => {
      let (_, _, summary, _, _) = discovery_event_timeline_info(
        stored.event(),
        stored.sequence(),
      )
      ignore(decoded)
      summary
    }
    Stored(decoded, Ok(OtherRecord)) => {
      let ev = decoded.event()
      if LedgerStream::of_name(ev.stream_id().as_string()) is Links {
        let link_ev : StoredLinkEvent? = Some(read_stored_link_event(ev)) catch {
          _ => None
        }
        match link_ev {
          Some(s) => {
            let (_, _, summary, _, _) = link_event_timeline_info(
              s.event(),
              s.sequence(),
            )
            summary
          }
          None => ev.event_type().as_string()
        }
      } else {
        ev.event_type().as_string()
      }
    }
    Stored(decoded, Ok(RetentionRecord(stored))) =>
      "retention event at position \{stored.sequence()} (\{decoded.event().event_type().as_string()})"
    _ => "line \{line.number}"
  }
}

///|
/// Encodes a restored `ShareableFactPayload` as one canonical `eventing-jsonl`
/// line preserving its original producer, timestamps, fact_id, and optional
/// multi-record group framing (`RPR-2`).
fn encode_restored_line(
  project : @app.ProjectId,
  stream : LedgerStream,
  stream_id : @eventing.StreamId,
  pos : Int64,
  global_position : Int64,
  event_id : @eventing.EventId,
  payload : ShareableFactPayload,
  batch : @jsonl.BatchPosition?,
) -> String? {
  let stream_version = @eventing.StreamVersion(pos) catch { _ => return None }
  let gpos = @eventing.GlobalPosition(global_position) catch {
    _ => return None
  }
  let sv = @eventing.SchemaVersion(workflow_ledger_event_schema_version) catch {
    _ => return None
  }
  let (event_type_str, data_json, ts) : (String, Json, @app.UnixMillis) = match
    stream {
    Discovery(_) =>
      match local_discovery_event_of_payload(project, payload) {
        Some((ev, recorded_at)) =>
          (event_type_name(ev), encode_event_json(ev), recorded_at)
        None => return None
      }
    Links =>
      match local_link_event_of_payload(project, payload) {
        Some((ev, recorded_at)) =>
          (link_event_type_name(ev), encode_link_event_json(ev), recorded_at)
        None => return None
      }
    ArchivedRuns | Unknown => return None
  }
  let event_type = @eventing.EventType(event_type_str) catch {
    _ => return None
  }
  let recorded_at = @eventing.Timestamp(ts.to_int64()) catch {
    _ => return None
  }
  let stored = @eventing.StoredEvent(
    event_id~,
    stream_id~,
    stream_version~,
    global_position=gpos,
    event_type~,
    schema_version=sv,
    data=@eventing.Payload::Json(data_json),
    metadata=@eventing.EventMetadata::empty(),
    recorded_at~,
  )
  Some(
    match batch {
      Some(b) => @jsonl.encode_event_line(stored, batch=b)
      None => @jsonl.encode_event_line(stored)
    },
  )
}

///|
/// Re-encodes a valid `StoredEvent` with an optional new `event_id`,
/// `global_position`, and `batch` framing (used by `CorrectLine`).
fn reencode_stored_line(
  orig : @eventing.StoredEvent[@eventing.Payload],
  event_id~ : @eventing.EventId,
  global_position~ : @eventing.GlobalPosition,
  batch~ : @jsonl.BatchPosition?,
) -> String {
  let rebuilt = @eventing.StoredEvent(
    event_id~,
    stream_id=orig.stream_id(),
    stream_version=orig.stream_version(),
    global_position~,
    event_type=orig.event_type(),
    schema_version=orig.schema_version(),
    data=orig.data(),
    metadata=orig.metadata(),
    recorded_at=orig.recorded_at(),
  )
  match batch {
    Some(b) => @jsonl.encode_event_line(rebuilt, batch=b)
    None => @jsonl.encode_event_line(rebuilt)
  }
}

///|
/// Finds the group `(first, size)` and `BatchPosition` that `pos` belongs to
/// based on readable neighbor lines in `groups`, if at least one neighbor in
/// that group is readable (`RPR-1`, Finding 1).
fn infer_group_batch_for_pos(
  groups : ArrayView[RecordGroup],
  pos : Int64,
) -> (RecordGroup, @jsonl.BatchPosition)? {
  for g in groups {
    if g.first >= 1L && pos >= g.first && pos < g.first + g.size.to_int64() {
      let has_readable_neighbor = g.lines
        .iter()
        .any(k => k.position != pos && k.record is Ok(_))
      if has_readable_neighbor {
        let idx = (pos - g.first).to_int()
        let bp : @jsonl.BatchPosition? = Some(
          @jsonl.BatchPosition(index=idx, size=g.size),
        ) catch {
          _ => None
        }
        if bp is Some(b) {
          return Some((g, b))
        }
      }
    }
  }
  None
}

///|
/// Finds nearest kept neighbor `GlobalPosition` values before and after `pos`
/// in `kept`.
fn neighbor_global_positions(
  kept : ArrayView[KeptLine],
  pos : Int64,
) -> (Int64?, Int64?) {
  let mut prev : Int64? = None
  let mut next : Int64? = None
  for k in kept {
    let gp = k.event.global_position().to_int64()
    if k.position < pos {
      prev = Some(gp)
    } else if k.position > pos && next is None {
      next = Some(gp)
    }
  }
  (prev, next)
}

///|
/// Decodes `folder.receipts` if present and valid JSON; returns `None` if
/// absent or damaged.
fn parse_valid_receipts(
  bytes_opt : Bytes?,
) -> ReadOnlyArray[ExportReceiptRecord]? {
  guard bytes_opt is Some(bytes) else { return None }
  let text = @utf8.decode(bytes) catch { _ => return None }
  let json = @json.parse(text) catch { _ => return None }
  let recs = decode_export_receipts_json(json) catch { _ => return None }
  Some(recs)
}

///|
/// Returns the canonical `manifest.json` bytes for a `PerStream` store.
fn canonical_description_bytes() -> Bytes {
  let manifest = @jsonl.StoreManifest(layout=PerStream) catch {
    _ => abort("PerStream StoreManifest must be valid")
  }
  @utf8.encode("\{@jsonl.encode_manifest(manifest)}\n")
}

///|
/// Canonical line representation inside a rewritten stream file, carrying both
/// actual bytes to write and a timestamp-independent token for `preview_digest`.
priv struct OutLine {
  position : Int64?
  bytes : Bytes
  digest_token : String
  unended_orig : Bool
  has_cr : Bool
}

///|
fn raw_out_line(
  position : Int64?,
  raw : BytesView,
  unended_orig~ : Bool = false,
  has_cr~ : Bool = false,
) -> OutLine {
  let arr : Array[Byte] = []
  append_bytes_view(arr, raw)
  let b = Bytes::from_array(arr)
  {
    position,
    bytes: b,
    digest_token: "raw:\{bytes_sha256_digest(b)}",
    unended_orig,
    has_cr,
  }
}

///|
fn encoded_out_line(
  position : Int64?,
  text : String,
  digest_token : String,
) -> OutLine {
  {
    position,
    bytes: @utf8.encode(text),
    digest_token,
    unended_orig: false,
    has_cr: false,
  }
}

///|
/// Parses all readable discoveries and links from a `LedgerFolder` for
/// rebuilding receipts and computing the post-repair preview.
fn read_repaired_streams_for_preview(
  folder : LedgerFolder,
) -> (
  Array[(DiscoveryId, ReadOnlyArray[StoredLedgerEvent])],
  Array[StoredLinkEvent],
) {
  let discoveries : Array[(DiscoveryId, ReadOnlyArray[StoredLedgerEvent])] = []
  let links : Array[StoredLinkEvent] = []
  let files = folder.streams.iter().collect()
  files.sort_by((a, b) => a.name.compare(b.name))
  for file in files {
    let rf = read_stream_file(file)
    let pf = rf.place_lines()
    let kept = pf.kept()
    match pf.stream {
      Discovery(disc_id) => {
        let evs : Array[StoredLedgerEvent] = []
        for k in kept {
          if k.record is Ok(DiscoveryRecord(s)) {
            evs.push(s)
          }
        }
        if !evs.is_empty() {
          discoveries.push((disc_id, ReadOnlyArray::from_array(evs)))
        }
      }
      Links =>
        for k in kept {
          if k.record is Ok(OtherRecord) {
            let s : StoredLinkEvent? = Some(read_stored_link_event(k.event)) catch {
              _ => None
            }
            if s is Some(ev) {
              links.push(ev)
            }
          }
        }
      ArchivedRuns | Unknown => ()
    }
  }
  discoveries.sort_by((a, b) => a.0.as_str().compare(b.0.as_str()))
  (discoveries, links)
}

///|
/// Builds the `RepairResultPreview` from the post-repair folder.
fn build_repair_result_preview(
  project : @app.ProjectId,
  new_folder : LedgerFolder,
  set_aside_discoveries : Array[(DiscoveryId, Int32)],
  records_restored : Int32,
  records_set_aside : Int32,
  links_may_count_again : Bool,
  warnings : Array[String],
) -> RepairResultPreview {
  let (disc_list, link_list) = read_repaired_streams_for_preview(new_folder)
  let mut link_state = LedgerLinkState::initial(project)
  for ev in link_list {
    link_state = link_state.apply_event(ev.sequence(), ev.event())
  }
  // Collect distinct assessed outcome subjects in deterministic display order.
  let subject_map : Map[String, LedgerEntityRef] = Map([])
  for obs in link_state.observations() {
    if obs.observation() is OutcomeAssessed(subject~, ..) {
      subject_map[subject.display()] = subject
    }
  }
  let subject_keys = subject_map.keys().collect()
  subject_keys.sort()
  let outcomes : Array[(LedgerEntityRef, RecordedOutcome)] = []
  for key in subject_keys {
    if subject_map.get(key) is Some(subj) &&
      link_state.latest_outcome(subj) is Some(out) {
      outcomes.push((subj, out))
    }
  }
  let disc_previews : Array[DiscoveryRepairStatePreview] = []
  for pair in disc_list {
    let (_, evs) = pair
    let st = WorkflowLedgerState::fold(evs[:])
    if st is Recorded(rec) {
      disc_previews.push({
        discovery_id: rec.discovery_id(),
        title: rec.title(),
        lifecycle: rec.lifecycle(),
        revision_count: rec.revisions().length(),
        latest_revision: rec.current_revision().map(r => r.revision()),
        handoff_count: rec.handoffs().length(),
        set_aside_marker_count: rec.set_aside_markers().length(),
      })
    }
  }
  let final_warnings = warnings.copy()
  if links_may_count_again {
    final_warnings.push(
      "A record in the project links stream was set aside. Links or outcomes it may have withdrawn or corrected can count again; review the active links and outcomes below.",
    )
  }
  let writes_markers = records_set_aside > 0
  if writes_markers {
    final_warnings.push(
      "This repair writes a version-2 set-aside marker. Earlier versions of Mission Control cannot read a ledger with a marker until you undo the repair.",
    )
  }
  {
    active_links: link_state.active_links(),
    links_may_count_again,
    outcomes: ReadOnlyArray::from_array(outcomes),
    discoveries: ReadOnlyArray::from_array(disc_previews),
    set_aside_discoveries: ReadOnlyArray::from_array(set_aside_discoveries),
    records_restored,
    records_set_aside,
    writes_markers,
    warnings: ReadOnlyArray::from_array(final_warnings),
  }
}

///|
/// Computes a deterministic `PreviewDigest` over before-file bytes, choices,
/// and normalized post-repair lines (invariant to marker `repair_id` and
/// `recorded_at`, sensitive to every file byte, choice, reason, and restored
/// shared record — `SAFE-1`).
fn compute_repair_preview_digest(
  project : @app.ProjectId,
  mode : RepairPlanMode,
  producer : ProducerRef,
  before_folder : LedgerFolder,
  items : ArrayView[PlannedRepairItem],
  slot_after_tokens : ArrayView[(RepairFileSlot, String)],
) -> PreviewDigest {
  let sb = StringBuilder()
  sb.write_string("ledger-repair-preview-v1\n")
  sb.write_string(project.to_string())
  sb.write_string("\nmode=")
  sb.write_string(
    match mode {
      Interactive => "interactive"
      Automatic => "automatic"
    },
  )
  if mode is Interactive {
    sb.write_string("\nproducer=")
    sb.write_string(producer.as_str())
  }
  sb.write_string("\nbefore_description=")
  sb.write_string(
    match before_folder.description {
      Some(b) => bytes_sha256_digest(b)
      None => "absent"
    },
  )
  sb.write_string("\nbefore_receipts=")
  sb.write_string(
    match before_folder.receipts {
      Some(b) => bytes_sha256_digest(b)
      None => "absent"
    },
  )
  let sorted_before = before_folder.streams.iter().collect()
  sorted_before.sort_by((a, b) => a.name.compare(b.name))
  for sf in sorted_before {
    sb.write_string("\nbefore_stream:")
    sb.write_string(sf.name)
    sb.write_string("=")
    sb.write_string(bytes_sha256_digest(sf.bytes))
  }
  for item in items {
    sb.write_string("\nitem:")
    match item.target {
      StreamLine(file~, line~) => sb.write_string("line:\{file}:\{line}")
      MissingPosition(file~, position~) =>
        sb.write_string("gap:\{file}:\{position}")
      LedgerFile(file~) => sb.write_string("file:\{file}")
    }
    sb.write_string("=")
    match item.selected {
      Restore => sb.write_string("restore")
      SetAside(reason~) => sb.write_string("set_aside:\{reason.as_str()}")
      SetDiscoveryAside(reason~) =>
        sb.write_string("set_discovery_aside:\{reason.as_str()}")
      KeepLine(line~) => sb.write_string("keep_line:\{line}")
      RemoveLine => sb.write_string("remove_line")
      CorrectLine => sb.write_string("correct_line")
      Rebuild => sb.write_string("rebuild")
      LeaveUnchanged => sb.write_string("leave")
    }
  }
  for pair in slot_after_tokens {
    sb.write_string("\nafter:")
    sb.write_string(pair.0.relative_path())
    sb.write_string("=")
    sb.write_string(pair.1)
  }
  let hex = @digest.sha256_hex(@utf8.encode(sb.to_string()))
  PreviewDigest("sha256:\{hex}") catch {
    _ => abort("sha256 preview digest must be valid")
  }
}

///|
/// Plans a repair of a project's private ledger as a pure function over the
/// current files and local shared records (`repair-ledger-records` Task 3.2).
///
/// Never performs I/O and never mutates input files. Untouched lines keep their
/// exact bytes. File changes are ordered with `publication_receipts.json` last.
pub fn plan_ledger_repair(
  input : RepairPlanInput,
  precomputed_check~ : LedgerCheck? = None,
  include_preview~ : Bool = true,
  compute_check_after~ : Bool = true,
) -> LedgerRepairPlan {
  let folder = input.folder
  let check_before = match precomputed_check {
    Some(c) => c
    None => check_ledger(folder)
  }
  let valid_receipts = parse_valid_receipts(folder.receipts)

  // Index explicit user choices by target and track which targets match a
  // real finding so unknown/stale targets always block confirmation.
  let selection_map : Map[RepairTarget, RepairSelection] = Map([])
  for sel in input.choices {
    selection_map[sel.target] = sel
  }
  let matched_targets : Map[RepairTarget, Unit] = Map([])
  fn take_selection(target : RepairTarget) -> RepairSelection? {
    match selection_map.get(target) {
      Some(sel) => {
        matched_targets[target] = ()
        Some(sel)
      }
      None => None
    }
  }

  // Group findings per file name first so clean stream files need not be
  // parsed unless the technical-ID allocator needs them.
  let findings_by_file : Map[String, Array[LedgerFinding]] = Map([])
  let mut description_finding : LedgerFinding? = None
  let mut receipts_finding : LedgerFinding? = None
  for f in check_before.findings() {
    match f {
      DamagedDescription(..) | NewerDescription(..) | MissingDescription =>
        description_finding = Some(f)
      DamagedReceipts(..) | NewerReceipts(..) => receipts_finding = Some(f)
      DamagedRecord(place~, ..)
      | RepeatedLine(place~, ..)
      | TwoRecords(place~, ..)
      | MisplacedRecord(place~)
      | IncompleteGroup(place~, ..)
      | RepeatedIdentifier(place~, ..)
      | PossiblyNewer(place~, ..)
      | UnfinishedWrite(place~)
      | MissingLineEnding(place~) => {
        let fname = place.file()
        match findings_by_file.get(fname) {
          Some(arr) => arr.push(f)
          None => findings_by_file[fname] = [f]
        }
      }
      MissingRecords(file~, ..) =>
        match findings_by_file.get(file) {
          Some(arr) => arr.push(f)
          None => findings_by_file[file] = [f]
        }
    }
  }

  // Sort stream files in deterministic name order; parse only files that have
  // non-trivial findings (single `MissingLineEnding` files and clean files skip
  // full JSONL parsing unless `TechIdAllocator` needs them — `P2-3`).
  let sorted_streams = folder.streams.iter().collect()
  sorted_streams.sort_by((a, b) => a.name.compare(b.name))
  let sorted_streams_ro = ReadOnlyArray::from_array(sorted_streams)
  let parsed_cache : Map[String, PlacedStreamFile] = Map([])
  for sf in sorted_streams {
    match findings_by_file.get(sf.name) {
      Some([MissingLineEnding(_)]) | None => ()
      Some(_) => {
        let rf = read_stream_file(sf)
        let pf = rf.place_lines()
        parsed_cache[sf.name] = pf
      }
    }
  }
  let allocator = TechIdAllocator(
    sorted_streams_ro,
    parsed_cache,
    input.repair_id,
  )

  let items : Array[PlannedRepairItem] = []
  let blockers : Array[String] = []
  let warnings : Array[String] = []
  let set_aside_discoveries : Array[(DiscoveryId, Int32)] = []
  let mut records_restored : Int32 = 0
  let mut records_set_aside : Int32 = 0
  let mut links_may_count_again = false
  let mut has_unoverridden_newer_line = false

  if input.shared is Unavailable(reason~) {
    warnings.push(
      "Shared records are not available on this machine (\{reason}). Damaged records can only be set aside until shared records are available.",
    )
  }

  // Track resulting stream files for `new_folder`, plus file changes and
  // normalized digest tokens.
  let new_streams : Array[StreamFile] = []
  let stream_changes : Array[PlannedFileAction] = []
  let slot_after_tokens : Array[(RepairFileSlot, String)] = []

  for sf in sorted_streams {
    let file_findings = findings_by_file.get(sf.name).unwrap_or([])
    if file_findings.is_empty() {
      new_streams.push(sf)
      continue
    }
    // Fast path (`P2-3`): when a file's ONLY finding is `MissingLineEnding`,
    // appending `'\n'` requires zero JSONL re-parsing of all preceding lines.
    if file_findings is [MissingLineEnding(place~) as finding] {
      let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
      let selected : RepairDecision = match take_selection(target) {
        Some(sel) if input.mode is Interactive => sel.decision
        _ => CorrectLine
      }
      match selected {
        CorrectLine => {
          let arr : Array[Byte] = []
          append_bytes(arr, sf.bytes)
          arr.push(b'\n')
          let after_bytes = Bytes::from_array(arr)
          let slot = RepairFileSlot::StreamFileSlot(name=sf.name)
          stream_changes.push(
            WriteFile(
              slot~,
              before_bytes=Some(sf.bytes),
              after_bytes~,
              before_digest=Some(bytes_sha256_digest(sf.bytes)),
              after_digest=bytes_sha256_digest(after_bytes),
            ),
          )
          slot_after_tokens.push(
            (slot, "append_nl:\{bytes_sha256_digest(after_bytes)}"),
          )
          new_streams.push({ name: sf.name, bytes: after_bytes, })
        }
        LeaveUnchanged => new_streams.push(sf)
        _ => {
          blockers.push(
            "Only CorrectLine or LeaveUnchanged is valid for missing line ending at line \{place.line()} in \{sf.name}.",
          )
          new_streams.push(sf)
        }
      }
      items.push({
        target,
        finding,
        available_options: [CorrectLineOption],
        selected,
        needs_explicit_choice: false,
        notes: [],
      })
      continue
    }
    let pf = match parsed_cache.get(sf.name) {
      Some(p) => p
      None => read_stream_file(sf).place_lines()
    }

    let kept = pf.kept()
    let groups = record_groups(kept[:])
    let local_stream_name = stream_name_of_placed(pf)
    let stream_id_opt : @eventing.StreamId? = Some(
      @eventing.StreamId(local_stream_name),
    ) catch {
      _ => None
    }
    let kept_fact_ids : Map[String, Int64] = Map([])
    for k in kept {
      if kept_line_fact_id(k) is Some(fid) {
        kept_fact_ids[fid.as_str()] = k.position
      }
    }
    let good_record_count : Int32 = kept
      .iter()
      .filter(k => k.record is Ok(_))
      .count()

    // Map line_number -> LedgerLine for quick lookup.
    let line_by_num : Map[Int32, LedgerLine] = Map([])
    for entry in pf.lines {
      line_by_num[entry.0.number] = entry.0
    }

    // Per-file edit plan tables.
    let mut set_whole_discovery_aside : DiscoveryId? = None
    let file_unoverridden_newer_lines : Array[Int32] = []
    let replace_line : Map[Int32, OutLine] = Map([])
    let replaced_by_lost_pos : Map[Int32, Unit] = Map([])
    let ungroup_lines : Map[Int32, Unit] = Map([])
    let reid_lines : Map[Int32, (@eventing.EventId, @eventing.GlobalPosition)] = Map([],
    )
    let drop_line : Map[Int32, Unit] = Map([])
    let relocate_line : Map[Int32, (Int64, OutLine)] = Map([])
    let insert_before_gap : Map[Int32, Array[OutLine]] = Map([])
    let mut fix_line_ending = false
    let mut file_modified = false

    // Map gap first position -> following line number in `pf.gaps`.
    let gap_line_map : Map[Int64, Int32] = Map([])
    for g in pf.gaps {
      gap_line_map[g.0] = g.2
    }

    // Pre-collect unoverridden `PossiblyNewer` lines so no overlapping finding
    // (`RepeatedIdentifier`, `IncompleteGroup`, `MisplacedRecord`, etc.) can
    // rewrite or remove a newer-format record without explicit override.
    let protected_newer_lines : Map[Int32, Unit] = Map([])
    for finding in file_findings {
      if finding is PossiblyNewer(place~, ..) {
        let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
        let overridden = match selection_map.get(target) {
          Some(sel) =>
            input.mode is Interactive &&
            sel.treat_newer_as_damaged &&
            !(sel.decision is LeaveUnchanged)
          None => false
        }
        if !overridden {
          protected_newer_lines[place.line()] = ()
        }
      }
    }

    // Pre-collect groups whose `IncompleteGroup` finding will be ungrouped by
    // `CorrectLine` so any `MissingRecords` / `DamagedRecord` inside that same
    // group does not emit an orphaned `batch_position` (`P1-3`).
    let ungrouped_ranges : Array[(Int64, Int32)] = []
    if input.mode is Interactive {
      for finding in file_findings {
        if finding is IncompleteGroup(place~, ..) &&
          !protected_newer_lines.contains(place.line()) {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let will_ungroup = match selection_map.get(target) {
            Some(sel) => sel.decision is CorrectLine
            None => true
          }
          if will_ungroup {
            for g in groups {
              if g.lines.iter().any(k => k.line.number == place.line()) {
                ungrouped_ranges.push((g.first, g.size))
              }
            }
          }
        }
      }
    }

    // Helper to apply Restore / SetAside / SetDiscoveryAside to a damaged line or missing pos.
    let handle_lost_position = (
      target : RepairTarget,
      finding : LedgerFinding,
      pos : Int64?,
      raw_text : String?,
      line_num : Int32?,
      is_possibly_newer : Bool,
    ) => {
      let sel_opt = take_selection(target)
      let notes : Array[String] = []
      if is_possibly_newer {
        match sel_opt {
          Some(sel) if sel.treat_newer_as_damaged &&
            input.mode is Interactive &&
            !(sel.decision is LeaveUnchanged) => {
            let warn = "Warning: a newer version of Mission Control possibly wrote this record in \{sf.name}; updating Mission Control could read it."
            notes.push(warn)
            warnings.push(warn)
          }
          Some(sel) if input.mode is Interactive &&
            !(sel.decision is LeaveUnchanged) => {
            has_unoverridden_newer_line = true
            if line_num is Some(ln) {
              file_unoverridden_newer_lines.push(ln)
            }
            blockers.push(
              "A newer version of Mission Control possibly wrote \{sf.name}; set treat_newer_as_damaged=true to override.",
            )
            items.push({
              target,
              finding,
              available_options: [LeaveUnchangedOption],
              selected: sel.decision,
              needs_explicit_choice: false,
              notes: [
                "A newer version of Mission Control possibly wrote this record. Update Mission Control to read it.",
              ],
            })
            return
          }
          _ => {
            has_unoverridden_newer_line = true
            if line_num is Some(ln) {
              file_unoverridden_newer_lines.push(ln)
            }
            items.push({
              target,
              finding,
              available_options: [LeaveUnchangedOption],
              selected: LeaveUnchanged,
              needs_explicit_choice: false,
              notes: [
                "A newer version of Mission Control possibly wrote this record. Update Mission Control to read it.",
              ],
            })
            return
          }
        }
      }

      // Stray damaged line with no stream position (e.g. garbage extra line).
      guard pos is Some(p) else {
        let options : ReadOnlyArray[RepairOption] = [
          RemoveLineOption,
          LeaveUnchangedOption,
        ]
        let selected : RepairDecision = match input.mode {
          Automatic => LeaveUnchanged
          Interactive =>
            match sel_opt {
              Some(sel) => sel.decision
              None => RemoveLine
            }
        }
        match selected {
          RemoveLine =>
            if line_num is Some(ln) {
              drop_line[ln] = ()
              file_modified = true
            }
          LeaveUnchanged => ()
          _ =>
            blockers.push(
              "Only RemoveLine or LeaveUnchanged is valid for non-positioned damaged line in \{sf.name}.",
            )
        }
        items.push({
          target,
          finding,
          available_options: options,
          selected,
          needs_explicit_choice: false,
          notes: ReadOnlyArray::from_array(notes),
        })
        return
      }

      let is_first_of_discovery : DiscoveryId? = match pf.stream {
        Discovery(did) if p == 1L => Some(did)
        _ => None
      }

      // Check RPR-2 restore eligibility.
      let restore_check = find_restore_candidate(
        folder.project,
        pf.stream,
        local_stream_name,
        p,
        raw_text,
        valid_receipts,
        input.shared,
        kept_fact_ids,
      )
      let restore_info : (ShareableFactPayload, ReadOnlyArray[String])? = match
        restore_check {
        CanRestore(payload~, missing_values~) => Some((payload, missing_values))
        NotRestorable(reason~) => {
          if reason is Some(r) {
            notes.push(r)
          }
          None
        }
      }

      // Check group membership for Finding 1, suppressing batch framing if the
      // surviving group is being ungrouped by `IncompleteGroup` -> `CorrectLine`.
      let in_ungrouped = ungrouped_ranges
        .iter()
        .any(r => p >= r.0 && p < r.0 + r.1.to_int64())
      let group_info = if in_ungrouped {
        None
      } else {
        infer_group_batch_for_pos(groups[:], p)
      }
      if group_info is Some((g, bp)) {
        notes.push(
          "One change wrote \{g.size} records together (part \{bp.index() + 1} of \{g.size}).",
        )
      }

      // Build available options.
      let opts : Array[RepairOption] = []
      if restore_info is Some((payload, missing_values)) {
        opts.push(
          RestoreOption(
            fact_id=payload.fact_id(),
            missing_values~,
            lossless=missing_values.is_empty(),
          ),
        )
      }
      match is_first_of_discovery {
        Some(did) => {
          opts.push(
            SetDiscoveryAsideOption(good_records_lost=good_record_count),
          )
          if restore_info is None {
            notes.push(
              "The first record of discovery '\{did.as_str()}' is damaged and cannot be restored. Its other \{good_record_count} readable record(s) have no start, so the discovery must be set aside as one unit.",
            )
          }
        }
        None => opts.push(SetAsideOption)
      }

      // Determine selected decision.
      let selected : RepairDecision = match input.mode {
        Automatic =>
          match restore_info {
            Some((_, missing_values)) if missing_values.is_empty() => Restore
            _ => LeaveUnchanged
          }
        Interactive =>
          match sel_opt {
            Some(sel) => sel.decision
            None =>
              match restore_info {
                Some(_) => Restore
                None =>
                  match is_first_of_discovery {
                    Some(_) => SetDiscoveryAside(reason=input.default_reason)
                    None => SetAside(reason=input.default_reason)
                  }
              }
          }
      }

      // Apply selected decision.
      match selected {
        Restore =>
          match (restore_info, stream_id_opt) {
            (Some((payload, missing_values)), Some(sid)) => {
              if !missing_values.is_empty() {
                let mv = missing_values.iter().join(", ")
                let msg = "Restored record at \{sf.name} position \{p} does not have: \{mv}."
                notes.push(msg)
                warnings.push(msg)
              }
              let (prev_gp, next_gp) = neighbor_global_positions(kept[:], p)
              let gp = allocator.alloc_global_position(prev_gp, next_gp)
              let eid = allocator.alloc_event_id(local_stream_name, p)
              let bp = group_info.map(pair => pair.1)
              match
                encode_restored_line(
                  folder.project,
                  pf.stream,
                  sid,
                  p,
                  gp,
                  eid,
                  payload,
                  bp,
                ) {
                Some(line_text) => {
                  // Normalize technical event_id/global_position out of preview_digest
                  // while keeping exact payload bytes & batch position inside digest.
                  let batch_tok = match bp {
                    Some(b) => "\{b.index()}/\{b.size()}"
                    None => "single"
                  }
                  let pbytes = encode_shareable_fact_bytes(payload)
                  let tok = "restore:\{p}:\{batch_tok}:\{bytes_sha256_digest(pbytes)}"
                  let out_line = encoded_out_line(Some(p), line_text, tok)
                  match line_num {
                    Some(ln) => {
                      replace_line[ln] = out_line
                      replaced_by_lost_pos[ln] = ()
                    }
                    None => {
                      let anchor = gap_line_map.get(p).unwrap_or(-1)
                      // For multi-position gaps, anchor is keyed by gap.first.
                      let gap_anchor = pf.gaps
                        .iter()
                        .find_first(g => p >= g.0 && p <= g.1)
                        .map(g => g.2)
                        .unwrap_or(anchor)
                      match insert_before_gap.get(gap_anchor) {
                        Some(arr) => arr.push(out_line)
                        None => insert_before_gap[gap_anchor] = [out_line]
                      }
                    }
                  }
                  kept_fact_ids[payload.fact_id().as_str()] = p
                  records_restored += 1
                  file_modified = true
                }
                None =>
                  blockers.push(
                    "Could not encode restored record for \{sf.name} position \{p}.",
                  )
              }
            }
            _ =>
              blockers.push(
                "Restore is not available for \{sf.name} position \{p}.",
              )
          }
        SetDiscoveryAside(reason~) =>
          match is_first_of_discovery {
            Some(did) => {
              ignore(reason)
              set_whole_discovery_aside = Some(did)
              file_modified = true
            }
            None =>
              blockers.push(
                "SetDiscoveryAside is only valid for the first record of a discovery (\{sf.name} position \{p}).",
              )
          }
        SetAside(reason~) =>
          if is_first_of_discovery is Some(did) {
            blockers.push(
              "The first record of discovery '\{did.as_str()}' cannot be replaced by a marker; set the discovery aside as one unit.",
            )
          } else {
            match stream_id_opt {
              Some(sid) => {
                let (prev_gp, next_gp) = neighbor_global_positions(kept[:], p)
                let gp = allocator.alloc_global_position(prev_gp, next_gp)
                let eid = allocator.alloc_event_id(local_stream_name, p)
                let bp = group_info.map(pair => pair.1)
                let marker = SetAsideMarker(
                  repair_id=input.repair_id,
                  producer=input.producer,
                  reason~,
                  recorded_at=input.recorded_at,
                )
                let line_res : Result[String, WorkflowLedgerError] = Ok(
                  match bp {
                    Some(b) =>
                      encode_set_aside_line(
                        stream_id=sid,
                        sequence=p,
                        global_position=gp,
                        event_id=eid,
                        marker~,
                        batch=b,
                      )
                    None =>
                      encode_set_aside_line(
                        stream_id=sid,
                        sequence=p,
                        global_position=gp,
                        event_id=eid,
                        marker~,
                      )
                  },
                ) catch {
                  err => Err(err)
                }
                match line_res {
                  Ok(line_text) => {
                    let batch_tok = match bp {
                      Some(b) => "\{b.index()}/\{b.size()}"
                      None => "single"
                    }
                    let tok = "marker:\{p}:\{batch_tok}:\{input.producer.as_str()}:\{reason.as_str()}"
                    let out_line = encoded_out_line(Some(p), line_text, tok)
                    match line_num {
                      Some(ln) => {
                        replace_line[ln] = out_line
                        replaced_by_lost_pos[ln] = ()
                      }
                      None => {
                        let gap_anchor = pf.gaps
                          .iter()
                          .find_first(g => p >= g.0 && p <= g.1)
                          .map(g => g.2)
                          .unwrap_or(-1)
                        match insert_before_gap.get(gap_anchor) {
                          Some(arr) => arr.push(out_line)
                          None => insert_before_gap[gap_anchor] = [out_line]
                        }
                      }
                    }
                    records_set_aside += 1
                    if pf.stream is Links {
                      links_may_count_again = true
                    }
                    if group_info is Some((g, _)) {
                      warnings.push(
                        "One part of a group of \{g.size} records in \{sf.name} was set aside.",
                      )
                    }
                    file_modified = true
                  }
                  Err(err) =>
                    blockers.push(
                      "Could not encode set-aside marker for \{sf.name} position \{p}: \{err.message()}",
                    )
                }
              }
              None =>
                blockers.push(
                  "Unknown stream identifier for \{sf.name}; cannot place set-aside marker.",
                )
            }
          }
        LeaveUnchanged => ()
        _ =>
          blockers.push(
            "Selected decision is not valid for \{sf.name} position \{p}.",
          )
      }

      items.push({
        target,
        finding,
        available_options: ReadOnlyArray::from_array(opts),
        selected,
        needs_explicit_choice: false,
        notes: ReadOnlyArray::from_array(notes),
      })
    }

    // Pre-collect positions that will be filled by relocating a `MisplacedRecord`
    // in this file so `MissingRecords` gaps do not insert a duplicate marker at
    // the same position.
    let relocated_positions : Map[Int64, Unit] = Map([])
    if input.mode is Interactive {
      for finding in file_findings {
        if finding is MisplacedRecord(place~) && place.position() is Some(p) {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let will_relocate = match selection_map.get(target) {
            Some(sel) => sel.decision is CorrectLine
            None => true
          }
          if will_relocate {
            relocated_positions[p] = ()
          }
        }
      }
    }

    // Pass 1: Process all findings of this stream file.
    for finding in file_findings {
      if set_whole_discovery_aside is Some(_) {
        // Still guard against deleting an unoverridden `PossiblyNewer` record
        // in the same discovery and mark any explicit choices for findings in
        // this file as matched (`P2-2`).
        match finding {
          PossiblyNewer(place~, ..) => {
            let target = RepairTarget::StreamLine(
              file=sf.name,
              line=place.line(),
            )
            let sel_opt = take_selection(target)
            let overridden = match sel_opt {
              Some(sel) if sel.treat_newer_as_damaged &&
                input.mode is Interactive => true
              _ => false
            }
            if !overridden {
              has_unoverridden_newer_line = true
              blockers.push(
                "Cannot set discovery aside because line \{place.line()} in \{sf.name} was possibly written by a newer version of Mission Control; update Mission Control or override with treat_newer_as_damaged.",
              )
            }
          }
          DamagedRecord(place~, ..)
          | RepeatedLine(place~, ..)
          | TwoRecords(place~, ..)
          | MisplacedRecord(place~)
          | IncompleteGroup(place~, ..)
          | RepeatedIdentifier(place~, ..)
          | UnfinishedWrite(place~)
          | MissingLineEnding(place~) =>
            ignore(take_selection(StreamLine(file=sf.name, line=place.line())))
          MissingRecords(first~, last~, ..) => {
            let mut mp = first
            let limit = if last - first > 1000L { first } else { last }
            while mp <= limit {
              ignore(take_selection(MissingPosition(file=sf.name, position=mp)))
              mp += 1L
            }
          }
          _ => ()
        }
        continue
      }
      match finding {
        DamagedRecord(place~, text~, ..) =>
          handle_lost_position(
            StreamLine(file=sf.name, line=place.line()),
            finding,
            place.position(),
            Some(text),
            Some(place.line()),
            false,
          )
        PossiblyNewer(place~, text~, ..) =>
          handle_lost_position(
            StreamLine(file=sf.name, line=place.line()),
            finding,
            place.position(),
            Some(text),
            Some(place.line()),
            true,
          )
        MissingRecords(first~, last~, ..) =>
          if last - first > 1000L {
            let target = RepairTarget::MissingPosition(
              file=sf.name,
              position=first,
            )
            ignore(take_selection(target))
            blockers.push(
              "Gap of \{last - first + 1L} missing records in \{sf.name} exceeds the safe single-repair limit (1000).",
            )
            items.push({
              target,
              finding,
              available_options: [LeaveUnchangedOption],
              selected: LeaveUnchanged,
              needs_explicit_choice: false,
              notes: [
                "Gap is too large for automatic line insertion; inspect the file copy first.",
              ],
            })
          } else {
            let mut p = first
            while p <= last {
              if set_whole_discovery_aside is Some(_) {
                ignore(
                  take_selection(MissingPosition(file=sf.name, position=p)),
                )
                p += 1L
                continue
              }
              if !relocated_positions.contains(p) {
                handle_lost_position(
                  MissingPosition(file=sf.name, position=p),
                  finding,
                  Some(p),
                  None,
                  None,
                  false,
                )
              }
              p += 1L
            }
          }
        RepeatedLine(place~, ..) => {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let selected : RepairDecision = match take_selection(target) {
            Some(sel) if input.mode is Interactive => sel.decision
            _ => RemoveLine
          }
          match selected {
            RemoveLine => {
              drop_line[place.line()] = ()
              file_modified = true
            }
            LeaveUnchanged => ()
            _ =>
              blockers.push(
                "Only RemoveLine or LeaveUnchanged is valid for repeated line \{place.line()} in \{sf.name}.",
              )
          }
          items.push({
            target,
            finding,
            available_options: [RemoveLineOption],
            selected,
            needs_explicit_choice: false,
            notes: [],
          })
        }
        TwoRecords(place~, other~) => {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let line_a = other.line()
          let line_b = place.line()
          let sum_a = line_by_num
            .get(line_a)
            .map(line_summary_for_choice)
            .unwrap_or("line \{line_a}")
          let sum_b = line_by_num
            .get(line_b)
            .map(line_summary_for_choice)
            .unwrap_or("line \{line_b}")
          let opts : ReadOnlyArray[RepairOption] = [
            KeepLineOption(line=line_a, summary=sum_a),
            KeepLineOption(line=line_b, summary=sum_b),
          ]
          let mut needs_choice = false
          let selected : RepairDecision = match input.mode {
            Automatic => LeaveUnchanged
            Interactive =>
              match take_selection(target) {
                Some(sel) => sel.decision
                None => {
                  needs_choice = true
                  LeaveUnchanged
                }
              }
          }
          match selected {
            KeepLine(line=chosen) =>
              if chosen == line_a {
                drop_line[line_b] = ()
                file_modified = true
              } else if chosen == line_b {
                drop_line[line_a] = ()
                file_modified = true
              } else {
                blockers.push(
                  "KeepLine(\{chosen}) does not match conflicting lines \{line_a} or \{line_b} in \{sf.name}.",
                )
              }
            LeaveUnchanged =>
              if input.mode is Interactive && needs_choice {
                let pos_str = match place.position() {
                  Some(p) => "position \{p}"
                  None => "same position"
                }
                blockers.push(
                  "Choose which record to keep at \{pos_str} in \{sf.name} (line \{line_a} or line \{line_b}).",
                )
              }
            _ =>
              blockers.push(
                "Choose KeepLine(\{line_a}) or KeepLine(\{line_b}) for duplicate position in \{sf.name}.",
              )
          }
          items.push({
            target,
            finding,
            available_options: opts,
            selected,
            needs_explicit_choice: needs_choice,
            notes: [],
          })
        }
        MisplacedRecord(place~) => {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let is_protected = protected_newer_lines.contains(place.line())
          let selected : RepairDecision = if is_protected {
            match take_selection(target) {
              Some(sel) if !(sel.decision is LeaveUnchanged) => {
                blockers.push(
                  "A newer version of Mission Control possibly wrote line \{place.line()} in \{sf.name}; override PossiblyNewer before changing it.",
                )
                sel.decision
              }
              _ => LeaveUnchanged
            }
          } else {
            match input.mode {
              Automatic => LeaveUnchanged
              Interactive =>
                match take_selection(target) {
                  Some(sel) => sel.decision
                  None => CorrectLine
                }
            }
          }
          match selected {
            CorrectLine if !is_protected =>
              if line_by_num.get(place.line()) is Some(orig_line) &&
                place.position() is Some(p) {
                relocate_line[place.line()] = (
                  p,
                  raw_out_line(
                    Some(p),
                    orig_line.bytes,
                    has_cr=orig_line.has_cr,
                  ),
                )
                file_modified = true
              }
            LeaveUnchanged => ()
            _ if is_protected => ()
            _ =>
              blockers.push(
                "Only CorrectLine or LeaveUnchanged is valid for misplaced line \{place.line()} in \{sf.name}.",
              )
          }
          items.push({
            target,
            finding,
            available_options: if is_protected {
              [LeaveUnchangedOption]
            } else {
              [CorrectLineOption, LeaveUnchangedOption]
            },
            selected,
            needs_explicit_choice: false,
            notes: [],
          })
        }
        IncompleteGroup(place~, ..) => {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let is_protected = protected_newer_lines.contains(place.line())
          let selected : RepairDecision = if is_protected {
            match take_selection(target) {
              Some(sel) if !(sel.decision is LeaveUnchanged) => {
                blockers.push(
                  "A newer version of Mission Control possibly wrote line \{place.line()} in \{sf.name}; override PossiblyNewer before changing it.",
                )
                sel.decision
              }
              _ => LeaveUnchanged
            }
          } else {
            match input.mode {
              Automatic => LeaveUnchanged
              Interactive =>
                match take_selection(target) {
                  Some(sel) => sel.decision
                  None => CorrectLine
                }
            }
          }
          match selected {
            CorrectLine if !is_protected =>
              // Mark readable lines in the matching group for ungrouping;
              // composed with `RepeatedIdentifier` in a single pass after Pass 1
              // so neither overwrites the other (`P1-3`, `P1-4`).
              for g in groups {
                if g.lines.iter().any(k => k.line.number == place.line()) {
                  for k in g.lines {
                    if !replaced_by_lost_pos.contains(k.line.number) &&
                      !protected_newer_lines.contains(k.line.number) {
                      ungroup_lines[k.line.number] = ()
                    }
                  }
                }
              }
            LeaveUnchanged => ()
            _ if is_protected => ()
            _ =>
              blockers.push(
                "Only CorrectLine or LeaveUnchanged is valid for incomplete group line \{place.line()} in \{sf.name}.",
              )
          }
          items.push({
            target,
            finding,
            available_options: if is_protected {
              [LeaveUnchangedOption]
            } else {
              [CorrectLineOption, LeaveUnchangedOption]
            },
            selected,
            needs_explicit_choice: false,
            notes: [],
          })
        }
        RepeatedIdentifier(place~, identifier~, ..) => {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let is_protected = protected_newer_lines.contains(place.line())
          let selected : RepairDecision = if is_protected {
            match take_selection(target) {
              Some(sel) if !(sel.decision is LeaveUnchanged) => {
                blockers.push(
                  "A newer version of Mission Control possibly wrote line \{place.line()} in \{sf.name}; override PossiblyNewer before changing it.",
                )
                sel.decision
              }
              _ => LeaveUnchanged
            }
          } else {
            match input.mode {
              Automatic => LeaveUnchanged
              Interactive =>
                match take_selection(target) {
                  Some(sel) => sel.decision
                  None => CorrectLine
                }
            }
          }
          match selected {
            CorrectLine if !is_protected =>
              if !replaced_by_lost_pos.contains(place.line()) {
                for k in kept {
                  if k.line.number == place.line() {
                    let prev_pair = reid_lines.get(k.line.number)
                    let base_eid = match prev_pair {
                      Some((e, _)) => e
                      None => k.event.event_id()
                    }
                    let base_gpos = match prev_pair {
                      Some((_, g)) => g
                      None => k.event.global_position()
                    }
                    let new_eid = match identifier {
                      EventIdentifier =>
                        allocator.alloc_event_id(local_stream_name, k.position)
                      GlobalPosition => base_eid
                    }
                    // When fixing a repeated EventIdentifier, also allocate a
                    // fresh GlobalPosition if this line collides on BOTH
                    // identifiers (`P2-2`).
                    let needs_new_gpos = match identifier {
                      GlobalPosition => true
                      EventIdentifier =>
                        allocator.global_position_count(
                          k.event.global_position().to_int64(),
                        ) >
                        1
                    }
                    let new_gpos = if needs_new_gpos {
                      let (prev_gp, next_gp) = neighbor_global_positions(
                        kept[:],
                        k.position,
                      )
                      let gp = allocator.alloc_global_position(prev_gp, next_gp)
                      @eventing.GlobalPosition(gp) catch {
                        _ => base_gpos
                      }
                    } else {
                      base_gpos
                    }
                    reid_lines[k.line.number] = (new_eid, new_gpos)
                    break
                  }
                }
              }
            LeaveUnchanged => ()
            _ if is_protected => ()
            _ =>
              blockers.push(
                "Only CorrectLine or LeaveUnchanged is valid for repeated identifier at line \{place.line()} in \{sf.name}.",
              )
          }
          items.push({
            target,
            finding,
            available_options: if is_protected {
              [LeaveUnchangedOption]
            } else {
              [CorrectLineOption, LeaveUnchangedOption]
            },
            selected,
            needs_explicit_choice: false,
            notes: [],
          })
        }
        MissingLineEnding(place~) => {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let selected : RepairDecision = match take_selection(target) {
            Some(sel) if input.mode is Interactive => sel.decision
            _ => CorrectLine
          }
          match selected {
            CorrectLine => {
              fix_line_ending = true
              file_modified = true
            }
            LeaveUnchanged => ()
            _ =>
              blockers.push(
                "Only CorrectLine or LeaveUnchanged is valid for missing line ending at line \{place.line()} in \{sf.name}.",
              )
          }
          items.push({
            target,
            finding,
            available_options: [CorrectLineOption],
            selected,
            needs_explicit_choice: false,
            notes: [],
          })
        }
        UnfinishedWrite(place~) => {
          let target = RepairTarget::StreamLine(file=sf.name, line=place.line())
          let selected : RepairDecision = match take_selection(target) {
            Some(sel) if input.mode is Interactive => sel.decision
            _ => LeaveUnchanged
          }
          if !(selected is LeaveUnchanged) {
            blockers.push(
              "Only LeaveUnchanged is valid for unfinished write at line \{place.line()} in \{sf.name}.",
            )
          }
          items.push({
            target,
            finding,
            available_options: [LeaveUnchangedOption],
            selected,
            needs_explicit_choice: false,
            notes: [
              "Unfinished write is cleaned up safely with a copy on the next ledger read.",
            ],
          })
        }
        _ => ()
      }
    }

    // Compose `IncompleteGroup` ungrouping and `RepeatedIdentifier` re-encoding
    // in a single pass, never clobbering `DamagedRecord` / `PossiblyNewer`
    // replacements (`P1-3`, `P1-4`).
    if set_whole_discovery_aside is None &&
      (!ungroup_lines.is_empty() || !reid_lines.is_empty()) {
      for k in kept {
        let ln = k.line.number
        if replaced_by_lost_pos.contains(ln) ||
          protected_newer_lines.contains(ln) {
          continue
        }
        let is_ungrouped = ungroup_lines.contains(ln)
        let reid_opt = reid_lines.get(ln)
        if !is_ungrouped && reid_opt is None {
          continue
        }
        let (eid, gpos) = match reid_opt {
          Some(pair) => pair
          None => (k.event.event_id(), k.event.global_position())
        }
        let batch_to_write = if is_ungrouped { None } else { k.batch }
        let text = reencode_stored_line(
          k.event,
          event_id=eid,
          global_position=gpos,
          batch=batch_to_write,
        )
        let tok = match reid_opt {
          Some(_) => {
            let raw_orig = raw_out_line(Some(k.position), k.line.bytes).bytes
            let ug_flag = if is_ungrouped { "ug:" } else { "" }
            "reid:\{ug_flag}\{k.position}:\{bytes_sha256_digest(raw_orig)}"
          }
          None =>
            "ungroup:\{k.position}:\{bytes_sha256_digest(@utf8.encode(text))}"
        }
        replace_line[ln] = encoded_out_line(Some(k.position), text, tok)
        file_modified = true
      }
    }

    // Also guard `SetDiscoveryAside` against any unoverridden `PossiblyNewer`
    // line that appeared BEFORE the damaged position-1 record (`P2-1`).
    if set_whole_discovery_aside is Some(_) &&
      !file_unoverridden_newer_lines.is_empty() {
      for newer_ln in file_unoverridden_newer_lines {
        blockers.push(
          "Cannot set discovery aside because line \{newer_ln} in \{sf.name} was possibly written by a newer version of Mission Control; update Mission Control or override with treat_newer_as_damaged.",
        )
      }
    }

    // Emit file action for this stream file.
    match set_whole_discovery_aside {
      Some(did) => {
        let slot = RepairFileSlot::StreamFileSlot(name=sf.name)
        let before_digest = bytes_sha256_digest(sf.bytes)
        stream_changes.push(
          RemoveFile(
            slot~,
            before_bytes=sf.bytes,
            before_digest~,
            set_aside_discovery=Some(did),
          ),
        )
        slot_after_tokens.push((slot, "removed:discovery:\{did.as_str()}"))
        set_aside_discoveries.push((did, good_record_count))
      }
      None =>
        if !file_modified {
          new_streams.push(sf)
        } else {
          // Assemble output lines preserving exact bytes of every untouched line.
          let assembled : Array[OutLine] = []
          for entry in pf.lines {
            let (line, place) = entry
            if insert_before_gap.get(line.number) is Some(gap_lines) {
              for gl in gap_lines {
                assembled.push(gl)
              }
            }
            if drop_line.contains(line.number) ||
              relocate_line.contains(line.number) {
              continue
            }
            match replace_line.get(line.number) {
              Some(rep) => assembled.push(rep)
              None => {
                let p_opt : Int64? = match place {
                  Kept(p)
                  | Wrong(Some(p), _)
                  | Repeated(p, ..)
                  | Second(p, ..)
                  | Misplaced(p) => Some(p)
                  Wrong(None, _) => None
                }
                let is_unended_orig = !fix_line_ending &&
                  pf.end is Unended(u) &&
                  u.number == line.number
                assembled.push(
                  raw_out_line(
                    p_opt,
                    line.bytes,
                    unended_orig=is_unended_orig,
                    has_cr=line.has_cr,
                  ),
                )
              }
            }
          }
          // Trailing gap insertions (anchor == -1).
          if insert_before_gap.get(-1) is Some(tail_lines) {
            for tl in tail_lines {
              assembled.push(tl)
            }
          }
          // Insert any relocated MisplacedRecord lines in sorted position order.
          if !relocate_line.is_empty() {
            let to_insert = relocate_line.values().collect()
            to_insert.sort_by((a, b) => a.0.compare(b.0))
            for pair in to_insert {
              let (target_pos, out_line) = pair
              let mut insert_at = assembled.length()
              for idx, existing in assembled {
                if existing.position is Some(ep) && ep > target_pos {
                  insert_at = idx
                  break
                }
              }
              assembled.insert(insert_at, out_line)
            }
          }

          // Serialize bytes; preserve exact trailing unended line only if it
          // remained the untouched final line (`P1-2`), and preserve any
          // trailing `Unfinished` bytes verbatim (`M2`).
          let out_bytes_arr : Array[Byte] = []
          let tok_sb = StringBuilder()
          for idx, ol in assembled {
            append_bytes(out_bytes_arr, ol.bytes)
            // Always terminate complete lines with their original terminator
            // (`\r\n` or `\n` — `P2-4`), except an untouched original unended
            // final line when `fix_line_ending` is false.
            let is_last = idx == assembled.length() - 1
            if !(is_last && ol.unended_orig) {
              if ol.has_cr {
                out_bytes_arr.push(b'\r')
              }
              out_bytes_arr.push(b'\n')
            }
            tok_sb.write_string(ol.digest_token)
            tok_sb.write_string("\n")
          }
          if pf.end is Unfinished(_, raw_tail) {
            append_bytes_view(out_bytes_arr, raw_tail)
            let tail_arr : Array[Byte] = []
            append_bytes_view(tail_arr, raw_tail)
            tok_sb.write_string(
              "tail:\{bytes_sha256_digest(Bytes::from_array(tail_arr))}\n",
            )
          }
          let after_bytes = Bytes::from_array(out_bytes_arr)
          let slot = RepairFileSlot::StreamFileSlot(name=sf.name)
          if after_bytes != sf.bytes {
            stream_changes.push(
              WriteFile(
                slot~,
                before_bytes=Some(sf.bytes),
                after_bytes~,
                before_digest=Some(bytes_sha256_digest(sf.bytes)),
                after_digest=bytes_sha256_digest(after_bytes),
              ),
            )
            slot_after_tokens.push((slot, tok_sb.to_string()))
          }
          new_streams.push({ name: sf.name, bytes: after_bytes, })
        }
    }
  }

  // Handle `manifest.json` (`DamagedDescription` / `MissingDescription` / `NewerDescription`).
  let mut new_description = folder.description
  let desc_changes : Array[PlannedFileAction] = []
  if description_finding is Some(df) {
    let target = RepairTarget::LedgerFile(file=description_file)
    let desc_sel = take_selection(target)
    match df {
      NewerDescription(..) => {
        if input.mode is Interactive &&
          desc_sel is Some(sel) &&
          !(sel.decision is LeaveUnchanged) {
          blockers.push(
            "A newer version of Mission Control wrote manifest.json; only LeaveUnchanged is valid.",
          )
        }
        items.push({
          target,
          finding: df,
          available_options: [LeaveUnchangedOption],
          selected: LeaveUnchanged,
          needs_explicit_choice: false,
          notes: [
            "A newer version of Mission Control wrote manifest.json. Update Mission Control to read it.",
          ],
        })
      }
      DamagedDescription(..) | MissingDescription =>
        if has_unoverridden_newer_line {
          let msg = "Cannot rebuild manifest.json because a record has a newer format number or unknown version. Update Mission Control instead."
          warnings.push(msg)
          if input.mode is Interactive &&
            desc_sel is Some(sel) &&
            !(sel.decision is LeaveUnchanged) {
            blockers.push(msg)
          }
          items.push({
            target,
            finding: df,
            available_options: [LeaveUnchangedOption],
            selected: LeaveUnchanged,
            needs_explicit_choice: false,
            notes: [msg],
          })
        } else {
          let selected : RepairDecision = match desc_sel {
            Some(sel) if input.mode is Interactive => sel.decision
            _ => Rebuild
          }
          match selected {
            Rebuild => {
              let after_bytes = canonical_description_bytes()
              let after_digest = bytes_sha256_digest(after_bytes)
              let slot = RepairFileSlot::DescriptionFile
              desc_changes.push(
                WriteFile(
                  slot~,
                  before_bytes=folder.description,
                  after_bytes~,
                  before_digest=folder.description.map(bytes_sha256_digest),
                  after_digest~,
                ),
              )
              slot_after_tokens.push((slot, "manifest:\{after_digest}"))
              new_description = Some(after_bytes)
            }
            LeaveUnchanged => ()
            _ =>
              blockers.push(
                "Only Rebuild or LeaveUnchanged is valid for manifest.json.",
              )
          }
          items.push({
            target,
            finding: df,
            available_options: [RebuildOption],
            selected,
            needs_explicit_choice: false,
            notes: [],
          })
        }
      _ => ()
    }
  }

  // Handle `publication_receipts.json` LAST (`SAFE-1` & `RPR-4`) using the
  // repaired streams so rebuilt receipts match the post-repair positions.
  let pre_receipts_folder : LedgerFolder = {
    project: folder.project,
    description: new_description,
    receipts: folder.receipts,
    streams: ReadOnlyArray::from_array(new_streams),
  }
  let mut new_receipts = folder.receipts
  let receipts_changes : Array[PlannedFileAction] = []
  if receipts_finding is Some(rf) {
    let target = RepairTarget::LedgerFile(file=receipts_file)
    let rec_sel = take_selection(target)
    match rf {
      NewerReceipts(..) => {
        if input.mode is Interactive &&
          rec_sel is Some(sel) &&
          !(sel.decision is LeaveUnchanged) {
          blockers.push(
            "A newer version of Mission Control wrote publication_receipts.json; only LeaveUnchanged is valid.",
          )
        }
        items.push({
          target,
          finding: rf,
          available_options: [LeaveUnchangedOption],
          selected: LeaveUnchanged,
          needs_explicit_choice: false,
          notes: [
            "A newer version of Mission Control wrote publication_receipts.json. Update Mission Control to read it.",
          ],
        })
      }
      DamagedReceipts(..) =>
        match input.shared {
          Unavailable(reason~) => {
            let msg = "Cannot rebuild publication_receipts.json while shared records are unavailable (\{reason})."
            if input.mode is Interactive &&
              rec_sel is Some(sel) &&
              !(sel.decision is LeaveUnchanged) {
              blockers.push(msg)
            }
            items.push({
              target,
              finding: rf,
              available_options: [LeaveUnchangedOption],
              selected: LeaveUnchanged,
              needs_explicit_choice: false,
              notes: [msg],
            })
          }
          NotConfigured => {
            let selected : RepairDecision = match rec_sel {
              Some(sel) if input.mode is Interactive => sel.decision
              _ => Rebuild
            }
            match selected {
              Rebuild => {
                let after_bytes = @utf8.encode(
                  "\{encode_export_receipts_json([]).stringify()}\n",
                )
                let after_digest = bytes_sha256_digest(after_bytes)
                let slot = RepairFileSlot::ReceiptsFile
                receipts_changes.push(
                  WriteFile(
                    slot~,
                    before_bytes=folder.receipts,
                    after_bytes~,
                    before_digest=folder.receipts.map(bytes_sha256_digest),
                    after_digest~,
                  ),
                )
                slot_after_tokens.push((slot, "receipts:\{after_digest}"))
                new_receipts = Some(after_bytes)
              }
              LeaveUnchanged => ()
              _ =>
                blockers.push(
                  "Only Rebuild or LeaveUnchanged is valid for publication_receipts.json.",
                )
            }
            items.push({
              target,
              finding: rf,
              available_options: [RebuildOption],
              selected,
              needs_explicit_choice: false,
              notes: [],
            })
          }
          Available(snap) => {
            let selected : RepairDecision = match rec_sel {
              Some(sel) if input.mode is Interactive => sel.decision
              _ => Rebuild
            }
            match selected {
              Rebuild => {
                let (repaired_discs, repaired_links) = read_repaired_streams_for_preview(
                  pre_receipts_folder,
                )
                let local_fact_index = build_local_export_mapping_index(
                  discoveries=repaired_discs[:],
                  links=repaired_links[:],
                )
                let rebuilt = reconcile_export_receipts(
                  [],
                  branch=snap.branch,
                  published_commit_id=snap.published_commit_id,
                  published_history=snap.published_history,
                  pending_batches=snap.pending_batches[:],
                  conflicts=snap.conflicts[:],
                  local_fact_index~,
                )
                let after_bytes = @utf8.encode(
                  "\{encode_export_receipts_json(rebuilt[:]).stringify()}\n",
                )
                let after_digest = bytes_sha256_digest(after_bytes)
                let slot = RepairFileSlot::ReceiptsFile
                receipts_changes.push(
                  WriteFile(
                    slot~,
                    before_bytes=folder.receipts,
                    after_bytes~,
                    before_digest=folder.receipts.map(bytes_sha256_digest),
                    after_digest~,
                  ),
                )
                slot_after_tokens.push((slot, "receipts:\{after_digest}"))
                new_receipts = Some(after_bytes)
              }
              LeaveUnchanged => ()
              _ =>
                blockers.push(
                  "Only Rebuild or LeaveUnchanged is valid for publication_receipts.json.",
                )
            }
            items.push({
              target,
              finding: rf,
              available_options: [RebuildOption],
              selected,
              needs_explicit_choice: false,
              notes: [],
            })
          }
        }
      _ => ()
    }
  }

  // Block any explicit choice whose target did not match a real finding (`P1-6`).
  if input.mode is Interactive {
    for sel in input.choices {
      if !matched_targets.contains(sel.target) {
        let target_label = match sel.target {
          StreamLine(file~, line~) => "\{file} line \{line}"
          MissingPosition(file~, position~) => "\{file} position \{position}"
          LedgerFile(file~) => file
        }
        blockers.push(
          "Repair choice for \{target_label} does not match any current finding.",
        )
      }
    }
  }

  // Combine file changes in canonical execution order: description, streams, receipts LAST.
  let all_changes : Array[PlannedFileAction] = []
  all_changes.append(desc_changes[:])
  all_changes.append(stream_changes[:])
  all_changes.append(receipts_changes[:])

  let new_folder : LedgerFolder = {
    project: folder.project,
    description: new_description,
    receipts: new_receipts,
    streams: ReadOnlyArray::from_array(new_streams),
  }
  let check_after = if all_changes.is_empty() || !compute_check_after {
    check_before
  } else {
    check_ledger(new_folder)
  }
  let result : RepairResultPreview = if !include_preview {
    {
      active_links: [],
      links_may_count_again,
      outcomes: [],
      discoveries: [],
      set_aside_discoveries: ReadOnlyArray::from_array(set_aside_discoveries),
      records_restored,
      records_set_aside,
      writes_markers: records_set_aside > 0,
      warnings: ReadOnlyArray::from_array(warnings),
    }
  } else {
    build_repair_result_preview(
      folder.project,
      new_folder,
      set_aside_discoveries,
      records_restored,
      records_set_aside,
      links_may_count_again,
      warnings,
    )
  }
  let preview_digest = compute_repair_preview_digest(
    folder.project,
    input.mode,
    input.producer,
    folder,
    items[:],
    slot_after_tokens[:],
  )
  {
    project: folder.project,
    repair_id: input.repair_id,
    producer: input.producer,
    recorded_at: input.recorded_at,
    mode: input.mode,
    preview_digest,
    check_before,
    check_after,
    items: ReadOnlyArray::from_array(items),
    file_changes: ReadOnlyArray::from_array(all_changes),
    result,
    blockers: ReadOnlyArray::from_array(blockers),
  }
}
