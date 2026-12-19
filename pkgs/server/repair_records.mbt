// Server-side orchestration for the read-only `repair-records` agent action
// (`repair-ledger-records`, design AGT-1, Tasks 5.1 & 5.2):
// - `prepare_repair_records_prompt`: gathers damaged/set-aside text, neighbors,
//   and known project work for the editable composer BEFORE `Send`.
// - `prepare_repair_records_turn`: enforces ReadOnly + presence of damage/markers/
//   set-aside discoveries, and supplies read-only system context WITHOUT
//   re-injecting raw unredacted damaged or disputed record text from disk.
// - `apply_repair_suggestion`: resolves a server-validated suggestion from a
//   persisted `repair-records` turn, verifies the ledger is clean under the
//   project lock, and appends a new record at the end of `g_links` with the
//   current user's name, current timestamp, and a rationale naming both the
//   damaged record and the server-owned agent name.

///|
/// Snapshot frozen at the start of each `repair-records` turn so post-turn
/// suggestion validation checks against the exact known entities, active links,
/// workspace RDF effort kinds, and writable milestones of that turn.
priv struct RepairRecordsSnapshot {
  project : @app.ProjectId
  title : String
  ledger_damaged : Bool
  known_entities : ReadOnlyArray[@core.RepairKnownEntity]
  active_links : ReadOnlyArray[@core.RepairActiveLink]
  declared_effort_kinds : ReadOnlyArray[String]
  writable_milestones : ReadOnlyArray[String]
}

///|
priv struct InspectedRepairAgentState {
  project_title : String
  resolved_workspace : @app.WorkspaceRef?
  eligible : Bool
  ledger_damaged : Bool
  snippets : ReadOnlyArray[@core.RepairDamagedSnippet]
  known_entities : ReadOnlyArray[@core.RepairKnownEntity]
  active_links : ReadOnlyArray[@core.RepairActiveLink]
  declared_effort_kinds : ReadOnlyArray[String]
  writable_milestones : ReadOnlyArray[String]
}

///|
fn split_stream_lines(bytes : Bytes) -> Array[String] {
  let text = @utf8.decode_lossy(bytes[:])
  let lines : Array[String] = []
  for raw in text.split("\n") {
    let clean = raw
      .to_owned()
      .strip_suffix("\r")
      .map(s => s.to_owned())
      .unwrap_or(raw.to_owned())
    lines.push(clean)
  }
  while !lines.is_empty() && lines[lines.length() - 1].is_empty() {
    ignore(lines.pop())
  }
  lines
}

///|
fn truncate_line_preview(line : String, limit~ : Int32 = 280) -> String {
  let chars = line.trim().to_owned().to_array()
  if chars.length() <= limit {
    String::from_array(chars)
  } else {
    String::from_array(chars[:limit - 1]) + "…"
  }
}

///|
/// Summarizes a readable JSONL ledger line into a concise human-readable
/// neighbor line for agent context.
fn summarize_neighbor_line(line_num : Int32, raw : String) -> String? {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  let decoded = @jsonl_core.decode_event_line(trimmed) catch {
    _ => return None
  }
  let stored = decoded.event()
  let seq = stored.stream_version().to_int64()
  let etype = stored.event_type().as_string()
  let payload = match stored.data() {
    @eventing.Payload::Json(j) =>
      truncate_line_preview(j.stringify(), limit=220)
    other => truncate_line_preview(@debug.to_string(other), limit=220)
  }
  Some("line \{line_num}, record \{seq} (\{etype}): \{payload}")
}

///|
/// Collects up to `count` readable neighbor lines before and after `target_line`
/// (1-based) in `lines`.
fn surrounding_neighbor_lines(
  lines : Array[String],
  target_line : Int32,
  count~ : Int32 = 2,
) -> (ReadOnlyArray[String], ReadOnlyArray[String]) {
  let before : Array[String] = []
  let mut idx = target_line - 2
  while idx >= 0 && before.length() < count {
    if summarize_neighbor_line(idx + 1, lines[idx]) is Some(summary) {
      before.push(summary)
    }
    idx -= 1
  }
  before.rev_in_place()
  let after : Array[String] = []
  let mut next_idx = target_line
  while next_idx < lines.length() && after.length() < count {
    if summarize_neighbor_line(next_idx + 1, lines[next_idx]) is Some(summary) {
      after.push(summary)
    }
    next_idx += 1
  }
  (ReadOnlyArray::from_array(before), ReadOnlyArray::from_array(after))
}

///|
/// Decodes a genuine typed `RecordSetAside(marker~)` line from any of the three
/// ledger stream kinds. Never uses substring matching on raw event names.
fn decode_set_aside_marker_line(
  file_name : String,
  raw : String,
) -> (Int64, @workflow_ledger.SetAsideMarker)? {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return None
  }
  let decoded = @jsonl_core.decode_event_line(trimmed) catch {
    _ => return None
  }
  let stored = decoded.event()
  if file_name.has_prefix("g_links") {
    let ev = @workflow_ledger.read_stored_link_event(stored) catch {
      _ => return None
    }
    match ev.event() {
      RecordSetAside(marker~) => Some((ev.sequence(), marker))
      _ => None
    }
  } else if file_name.has_prefix("g_retention") {
    let ev = @workflow_ledger.read_stored_retention_event(stored) catch {
      _ => return None
    }
    match ev.event() {
      RecordSetAside(marker~) => Some((ev.sequence(), marker))
      _ => None
    }
  } else if file_name.has_prefix("d_") {
    let ev = @workflow_ledger.read_stored_ledger_event(stored) catch {
      _ => return None
    }
    match ev.event() {
      RecordSetAside(marker~) => Some((ev.sequence(), marker))
      _ => None
    }
  } else {
    None
  }
}

///|
/// Finds the pre-repair raw line in `orig_lines` corresponding to stream
/// position `target_seq` (avoiding raw array index drift when `RemoveLine` or
/// `MissingPosition` changed line indices, and skipping lines that were already
/// set-aside markers before this repair).
fn find_pre_repair_line_for_position(
  file_name : String,
  orig_lines : Array[String],
  target_seq : Int64,
) -> String? {
  // 1. Prefer an original line whose decoded stream_version equals target_seq
  //    (when not already a marker).
  for raw in orig_lines {
    if decode_set_aside_marker_line(file_name, raw) is Some(_) {
      continue
    }
    let decoded = @jsonl_core.decode_event_line(raw.trim().to_owned()) catch {
      _ => continue
    }
    if decoded.event().stream_version().to_int64() == target_seq {
      return Some(raw)
    }
  }
  // 2. Otherwise locate a non-decodable damaged line occupying slot `target_seq`
  //    (by 1-based position when no earlier shift moved it, or immediately after
  //    position `target_seq - 1`).
  let mut after_prev : String? = None
  let mut saw_prev = target_seq == 1L
  for raw in orig_lines {
    let trimmed = raw.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    let decoded : Result[@jsonl_core.DecodedEventLine, Error] = Ok(
      @jsonl_core.decode_event_line(trimmed),
    ) catch {
      err => Err(err)
    }
    match decoded {
      Ok(ev) => {
        let seq = ev.event().stream_version().to_int64()
        saw_prev = seq == target_seq - 1L
      }
      Err(_) =>
        if saw_prev {
          after_prev = Some(raw)
          break
        }
    }
  }
  if after_prev is Some(found) {
    return Some(found)
  }
  let idx = target_seq.to_int() - 1
  if idx >= 0 && idx < orig_lines.length() {
    let candidate = orig_lines[idx]
    if decode_set_aside_marker_line(file_name, candidate) is None {
      return Some(candidate)
    }
  }
  None
}

///|
fn stream_label_of_file(file_name : String) -> String {
  if file_name.has_prefix("g_links") {
    "Links"
  } else if file_name.has_prefix("g_retention") {
    "Retention"
  } else if file_name.has_prefix("d_") {
    let base = file_name
      .strip_suffix(".jsonl")
      .map(s => s.to_owned())
      .unwrap_or(file_name)
    match base.find("--") {
      Some(idx) => "Discovery \{base[2:idx]}"
      None => "Discovery \{base[2:]}"
    }
  } else {
    file_name
  }
}

///|
fn finding_label(finding : @app.WireLedgerFinding) -> String {
  let stream = match finding.stream {
    Some(Links) => "Links"
    Some(ArchivedRuns) => "Archived runs"
    Some(Discovery(discovery_id~)) => "Discovery \{discovery_id.to_string()}"
    None => finding.file
  }
  match finding.positions {
    Some({ first, last, }) if first == last => "\{stream}, record \{first}"
    Some({ first, last, }) => "\{stream}, records \{first} to \{last}"
    None =>
      match finding.line {
        Some(line) => "\{stream}, line \{line}"
        None => stream
      }
  }
}

///|
/// Reconstructs a best-effort `LedgerLinkState` from readable, NON-DISPUTED
/// lines in the raw `g_links` stream file when the store cannot be opened due
/// to damage. Explicitly excludes every line or stream position referenced by
/// `findings` (including `TwoRecords` conflicts) so redacted text from a
/// damaged or disputed record NEVER leaks back through provider system context.
fn best_effort_links_state_from_files(
  project : @app.ProjectId,
  folder : @workflow_ledger.LedgerFolder,
  findings : ArrayView[@app.WireLedgerFinding],
) -> @workflow_ledger.LedgerLinkState {
  let excluded_lines : Map[String, Map[Int32, Unit]] = Map([])
  let excluded_positions : Map[String, Array[(Int64, Int64)]] = Map([])
  for finding in findings {
    if finding.line is Some(ln) {
      let by_line = match excluded_lines.get(finding.file) {
        Some(m) => m
        None => {
          let m : Map[Int32, Unit] = Map([])
          excluded_lines[finding.file] = m
          m
        }
      }
      by_line[ln] = ()
    }
    if finding.positions is Some({ first, last, }) {
      let ranges = match excluded_positions.get(finding.file) {
        Some(r) => r
        None => {
          let r : Array[(Int64, Int64)] = []
          excluded_positions[finding.file] = r
          r
        }
      }
      ranges.push((first.to_int64(), last.to_int64()))
    }
  }
  let mut state = @workflow_ledger.LedgerLinkState::initial(project)
  for sf in folder.streams {
    if !sf.name.has_prefix("g_links") {
      continue
    }
    let bad_lines = excluded_lines.get(sf.name)
    let bad_ranges = excluded_positions.get(sf.name)
    let lines = split_stream_lines(sf.bytes)
    for idx = 0; idx < lines.length(); idx = idx + 1 {
      let line_num = idx + 1
      if bad_lines is Some(m) && m.contains(line_num) {
        continue
      }
      let decoded = @jsonl_core.decode_event_line(lines[idx].trim().to_owned()) catch {
        _ => continue
      }
      let seq = decoded.event().stream_version().to_int64()
      let disputed_pos = match bad_ranges {
        Some(ranges) => ranges.iter().any(r => seq >= r.0 && seq <= r.1)
        None => false
      }
      if disputed_pos {
        continue
      }
      let link_ev = @workflow_ledger.read_stored_link_event(decoded.event()) catch {
        _ => continue
      }
      state = state.apply_event(link_ev.sequence(), link_ev.event())
    }
  }
  state
}

///|
fn wire_link_relation_of(
  rel : @workflow_ledger.LinkRelation,
) -> @app.WireLinkRelation {
  match rel {
    ContributesTo => ContributesTo
    DeliversRevision => DeliversRevision
    ExecutesFor => ExecutesFor
    ProducesArtifact => ProducesArtifact
    FeedbackFrom => FeedbackFrom
    Corrects => Corrects
  }
}

///|
fn collect_known_entities_and_links(
  project : @app.ProjectId,
  state : @workflow_ledger.LedgerLinkState,
  documents : @core.PlanningDocuments?,
  tracked : ArrayView[@app.WorkView],
  today : ArrayView[@app.WorkItem],
) -> (
  ReadOnlyArray[@core.RepairKnownEntity],
  ReadOnlyArray[@core.RepairActiveLink],
  ReadOnlyArray[String],
) {
  let seen : Map[String, @core.RepairKnownEntity] = Map([])
  let order : Array[String] = []
  let writable_milestones : Array[String] = []
  fn add_entity(
    entity : @app.WireLedgerEntityRef,
    label : String,
    source : String?,
  ) {
    let key = entity.display()
    match seen.get(key) {
      Some(existing) => {
        let next_label = if existing.label == key && !label.is_empty() {
          label
        } else {
          existing.label
        }
        let next_source = match existing.source {
          Some(_) => existing.source
          None => source
        }
        seen[key] = { entity, label: next_label, source: next_source, }
      }
      None => {
        seen[key] = {
          entity,
          label: if label.is_empty() {
            key
          } else {
            label
          },
          source,
        }
        order.push(key)
      }
    }
  }

  // 1. Active (non-archived) milestones from planning documents.
  if documents is Some(docs) {
    for ms in docs.milestones {
      if ms.archived {
        continue
      }
      if ms.id is Some(raw_id) {
        let id_str = raw_id.to_string()
        let mid = @app.WireMilestoneId(id_str) catch { _ => continue }
        if !writable_milestones.contains(id_str) {
          writable_milestones.push(id_str)
        }
        add_entity(
          Milestone(project~, milestone_id=mid),
          ms.document.title,
          Some("Milestone"),
        )
      }
    }
  }

  // 2. Registered efforts and linkable work from the ledger state.
  let docs_for_effort : @core.PlanningDocuments = match documents {
    Some(d) => d
    None =>
      {
        roadmaps: [],
        milestones: [],
        workstreams: [],
        subtypes: [],
        problems: [],
      }
  }
  for work in state.linkable_work() {
    let entity = @workflow_ledger.entity_to_wire(work.entity) catch {
      _ => continue
    }
    let label = match work.entity {
      Effort(effort_id~, kind~, ..) =>
        effort_title(state, docs_for_effort, effort_id, kind).unwrap_or(
          effort_id.as_str(),
        )
      _ => entity.display()
    }
    let source = match work.entity {
      Effort(kind~, ..) => Some(kind.label())
      PullRequest(..) => Some("Pull request")
      WorkItem(..) => Some("Work item")
      Milestone(..) => Some("Milestone")
      DiscoveryRevision(..) => Some("Discovery")
      LiveRun(..) => Some("Run")
      Artifact(..) => Some("Artifact")
      Release(..) => Some("Release")
    }
    add_entity(entity, label, source)
  }

  // 3. Active links (strictly via `active_links()`, excluding retracted/superseded facts).
  let active_links : Array[@core.RepairActiveLink] = []
  for link in state.active_links() {
    let wire_id = @app.WireLinkId(link.link_id().as_str()) catch {
      _ => continue
    }
    let from_ref = @workflow_ledger.entity_to_wire(link.from_ref()) catch {
      _ => continue
    }
    let to_ref = @workflow_ledger.entity_to_wire(link.to_ref()) catch {
      _ => continue
    }
    let relation = wire_link_relation_of(link.relation())
    add_entity(from_ref, from_ref.display(), None)
    add_entity(to_ref, to_ref.display(), None)
    active_links.push({
      link_id: wire_id,
      from_ref,
      to_ref,
      relation,
      summary: "\{from_ref.display()} --\{relation.label()}--> \{to_ref.display()}",
    })
  }

  // 4. Tracked work items.
  for item in tracked {
    guard item.id is Some(id) else { continue }
    let key = @app.WireWorkItemKey(id.to_string()) catch { _ => continue }
    let source = match item.source {
      Issue(_) => "GitHub issue"
      Discussion(_) => "GitHub Discussion"
      Actions(_) => "Failed attempt"
    }
    add_entity(
      WorkItem(project~, work_item_id=key),
      item.source.title(),
      Some(source),
    )
  }

  // 5. Today work items & pull requests.
  for item in today {
    let source = "\{item.source_kind.label()} \{item.kind.label()}"
    match item.kind {
      PullRequest =>
        if pull_request_of(project, item) is Some(entity) {
          add_entity(entity, item.title, Some(source))
        }
      _ =>
        if item_key(item.external_id) is Some(work_item_id) {
          add_entity(
            WorkItem(project~, work_item_id~),
            item.title,
            Some(source),
          )
        }
    }
  }

  let entities : Array[@core.RepairKnownEntity] = []
  for key in order {
    if seen.get(key) is Some(item) {
      entities.push(item)
    }
  }
  (
    ReadOnlyArray::from_array(entities),
    ReadOnlyArray::from_array(active_links),
    ReadOnlyArray::from_array(writable_milestones),
  )
}

///|
/// Reads all declared RDF `mc:Effort` subclass labels for the workspace so the
/// agent context and answer validator honor the open vocabulary.
async fn App::list_declared_effort_kind_labels(
  self : App,
  workspace : @app.WorkspaceRef?,
) -> ReadOnlyArray[String] noraise {
  guard workspace is Some(ws) else { return [] }
  let found = self
    .analysis_executor()
    .resolve_effort_kinds({ workspace: ws, names: [], }) catch {
      _ => return []
    }
  found.declared
}

///|
/// Inspects the private ledger files, repair history, saved copies, and project
/// work to determine eligibility and build snippets/entities for `repair-records`.
async fn App::inspect_repair_agent_state(
  self : App,
  project : @app.ProjectId,
  workspace : @app.WorkspaceRef?,
) -> InspectedRepairAgentState raise Refusal {
  match self.ensure_project_registered(project) {
    Err(reason) => raise Refusal(reason)
    Ok(_) => ()
  }
  if self.is_demo(project) {
    raise Refusal(
      "The demo project has no private workflow ledger records to repair.",
    )
  }
  let project_title = self.entry_of(project).title.to_string() catch {
    _ => project.to_string()
  }
  let files = self.workflow_ledger.store.val.read_files(project) catch {
    err => raise Refusal(err.message())
  }
  let repairs = self.workflow_ledger.store.val.read_repair_history(project) catch {
    _ => []
  }
  let check = @workflow_ledger.check_ledger(files.folder)
  let wire_check = check.to_wire(project, files.copies[:], repairs=repairs[:])
  let ledger_damaged = wire_check.fault is Some(Damaged)

  let stream_lines : Map[String, Array[String]] = Map([])
  let mut has_set_aside_marker = false
  for sf in files.folder.streams {
    let lines = split_stream_lines(sf.bytes)
    for line in lines {
      if decode_set_aside_marker_line(sf.name, line) is Some(_) {
        has_set_aside_marker = true
      }
    }
    stream_lines[sf.name] = lines
  }

  // Only count a discovery as set aside when a non-undone repair explicitly
  // recorded `set_aside_discovery` AND the discovery stream file is actually
  // absent from the live streams folder (so an aborted plan cannot spoof it).
  let mut has_set_aside_discovery = false
  for pair in repairs {
    let (record, undo_state) = pair
    if undo_state is NotUndone {
      for file_rec in record.files {
        if file_rec.set_aside_discovery is Some(_) &&
          file_rec.slot is StreamFileSlot(name=file_name) &&
          !stream_lines.contains(file_name) {
          has_set_aside_discovery = true
        }
      }
    }
  }

  let eligible = ledger_damaged ||
    has_set_aside_marker ||
    has_set_aside_discovery
  if !eligible {
    return {
      project_title,
      resolved_workspace: None,
      eligible: false,
      ledger_damaged: false,
      snippets: [],
      known_entities: [],
      active_links: [],
      declared_effort_kinds: [],
      writable_milestones: [],
    }
  }

  // Build snippets for currently damaged records and verified saved copies.
  let snippets : Array[@core.RepairDamagedSnippet] = []
  for finding in wire_check.findings {
    if !(finding.fault is Some(Damaged)) {
      continue
    }
    let label = finding_label(finding)
    let (before, after, fallback_text) = match
      (stream_lines.get(finding.file), finding.line) {
      (Some(lines), Some(line_num)) if line_num >= 1 &&
        line_num <= lines.length() => {
        let (b, a) = surrounding_neighbor_lines(lines, line_num)
        (b, a, lines[line_num - 1])
      }
      _ => (ReadOnlyArray::from_array([]), ReadOnlyArray::from_array([]), "")
    }
    let readable_text = match finding.text {
      Some(t) if !t.trim().is_empty() => t
      _ => truncate_line_preview(fallback_text, limit=400)
    }
    snippets.push({
      label,
      status: Damaged,
      readable_text,
      surrounding_before: before,
      surrounding_after: after,
    })
  }

  // Include verified saved before-copies from non-undone set-aside repairs.
  // Strictly skip non-stream slots (`manifest.json`, `publication_receipts.json`)
  // and match each live `RecordSetAside` marker ONLY to its own `repair_id`.
  for pair in repairs {
    let (record, undo_state) = pair
    if !(undo_state is NotUndone) {
      continue
    }
    for file_rec in record.files {
      guard file_rec.slot is StreamFileSlot(name=file_name) else { continue }
      guard file_rec.before_copy is Some(copy_name) else { continue }
      let stream_label = stream_label_of_file(file_name)
      match stream_lines.get(file_name) {
        None => {
          // Only treat a missing live file as a set-aside discovery when
          // `plan.json` explicitly recorded `set_aside_discovery`.
          guard file_rec.set_aside_discovery is Some(_) else { continue }
          let orig_bytes = self.workflow_ledger.store.val.read_repair_before_copy(
            project,
            record.repair_id,
            copy_name,
          ) catch {
            _ => None
          }
          guard orig_bytes is Some(bytes) else { continue }
          let orig_lines = split_stream_lines(bytes)
          let preview_lines : Array[String] = []
          for i = 0
              i < orig_lines.length() && preview_lines.length() < 8
              i = i + 1 {
            preview_lines.push(truncate_line_preview(orig_lines[i], limit=260))
          }
          snippets.push({
            label: "\{stream_label} (discovery set aside in \{record.repair_id.as_str()})",
            status: SetAside,
            readable_text: preview_lines.join("\n"),
            surrounding_before: [],
            surrounding_after: [],
          })
        }
        Some(live) => {
          let matching_markers : Array[(Int32, Int64)] = []
          for i = 0; i < live.length(); i = i + 1 {
            if decode_set_aside_marker_line(file_name, live[i])
              is Some((seq, marker)) &&
              marker.repair_id() == record.repair_id {
              matching_markers.push((i + 1, seq))
            }
          }
          if matching_markers.is_empty() {
            continue
          }
          let orig_bytes = self.workflow_ledger.store.val.read_repair_before_copy(
            project,
            record.repair_id,
            copy_name,
          ) catch {
            _ => None
          }
          guard orig_bytes is Some(bytes) else { continue }
          let orig_lines = split_stream_lines(bytes)
          for pair_m in matching_markers {
            let (line_num, seq) = pair_m
            let (before, after) = surrounding_neighbor_lines(live, line_num)
            let orig_text = match
              find_pre_repair_line_for_position(file_name, orig_lines, seq) {
              Some(raw) => truncate_line_preview(raw, limit=400)
              None => ""
            }
            snippets.push({
              label: "\{stream_label}, record \{seq} (set aside in \{record.repair_id.as_str()})",
              status: SetAside,
              readable_text: orig_text,
              surrounding_before: before,
              surrounding_after: after,
            })
          }
        }
      }
    }
  }

  // Load known project entities & active links. Whenever the ledger has any
  // damaged/disputed findings, ALWAYS reconstruct from non-disputed lines only
  // so redacted text inside a conflicting/damaged record cannot leak into
  // system context.
  let links_state = if wire_check.findings.is_empty() {
    self.workflow_ledger.load_links_state(project) catch {
      _ =>
        best_effort_links_state_from_files(
          project,
          files.folder,
          wire_check.findings[:],
        )
    }
  } else {
    best_effort_links_state_from_files(
      project,
      files.folder,
      wire_check.findings[:],
    )
  }
  let resolved_ws : @app.WorkspaceRef? = match workspace {
    Some(ws) if ws.project == project => Some(ws)
    _ => {
      let entry_root = Some(self.entry_of(project).folder()) catch { _ => None }
      entry_root.map(root => {
        project,
        workspace: @core.workspace_id_of(root),
      })
    }
  }
  let documents : @core.PlanningDocuments? = match resolved_ws {
    Some(ws) =>
      Some(self.analysis_executor().list_planning_documents(ws)) catch {
        _ => None
      }
    None => None
  }
  let declared_effort_kinds = self.list_declared_effort_kind_labels(resolved_ws)
  let tracked : Array[@app.WorkView] = match resolved_ws {
    Some(ws) =>
      match self.query_work({ target: ws, query: List, }, actions=true) {
        Items(items) => items.iter().collect()
        Refused(_) => []
      }
    None => []
  }
  let today : Array[@app.WorkItem] = []
  if resolved_ws is Some(ws) {
    try {
      let report = self.list_workspace_work(ws)
      for item in report.items {
        today.push(item)
      }
    } catch {
      _ => ()
    }
  }
  let (known_entities, active_links, writable_milestones) = collect_known_entities_and_links(
    project,
    links_state,
    documents,
    tracked[:],
    today[:],
  )
  {
    project_title,
    resolved_workspace: resolved_ws,
    eligible: true,
    ledger_damaged,
    snippets: ReadOnlyArray::from_array(snippets),
    known_entities,
    active_links,
    declared_effort_kinds,
    writable_milestones,
  }
}

///|
/// RPC `prepare_repair_records_prompt`: builds the visible, editable composer
/// prompt BEFORE any agent starts so the user can redact local paths or private
/// text before selecting `Send`.
async fn App::prepare_repair_records_prompt(
  self : App,
  request : @app.PrepareRepairRecordsPromptRequest,
) -> @app.PrepareRepairRecordsPromptReply noraise {
  let inspected = self.inspect_repair_agent_state(
    request.project,
    request.workspace,
  ) catch {
    Refusal(reason) => return Refused(reason~)
  }
  if !inspected.eligible {
    return Refused(
      reason="This project has no damaged record, no set-aside marker, and no discovery that was set aside.",
    )
  }
  let prompt = @core.build_repair_records_prompt(
    project_title=inspected.project_title,
    snippets=inspected.snippets[:],
    known_entities=inspected.known_entities[:],
    ledger_damaged=inspected.ledger_damaged,
  )
  Ready(draft={
    project: request.project,
    workspace: inspected.resolved_workspace,
    target_label: "Damaged private records of \{inspected.project_title}",
    prompt,
    ledger_damaged: inspected.ledger_damaged,
  })
}

///|
/// Prepares one read-only turn of the `repair-records` action (`AGT-1`).
/// Refuses if the project has no damage, no set-aside marker, and no set-aside
/// discovery. Never re-injects raw unredacted damaged or disputed text into
/// `system_context`.
async fn App::prepare_repair_records_turn(
  self : App,
  target : @agents_core.SubjectRef,
  prompt : @agents_core.PromptText,
  workspace_id : String,
) -> (@agents_core.ContextPacket, RepairRecordsSnapshot) raise Refusal {
  guard target is ResourceId(resource_id~, ..) &&
    @core.repair_project_of_resource(resource_id) is Some(project) else {
    raise Refusal(
      "The action 'repair-records' needs a project target in the form `ledger-repair:<project_id>`.",
    )
  }
  let workspace_ref = self.resolve_agent_workspace_ref(workspace_id)
  let inspected = self.inspect_repair_agent_state(project, workspace_ref)
  if !inspected.eligible {
    raise Refusal(
      "This project has no damaged record, no set-aside marker, and no discovery that was set aside.",
    )
  }
  let system_context = @core.repair_records_context(
    project_title=inspected.project_title,
    ledger_damaged=inspected.ledger_damaged,
    known_entities=inspected.known_entities[:],
    active_links=inspected.active_links[:],
    declared_effort_kinds=inspected.declared_effort_kinds[:],
  )
  let bytes = @utf8.encode(system_context).length() +
    @utf8.encode(prompt.as_string()).length()
  let limit = @agents_core.ByteBudget::default().to_int()
  if bytes > limit {
    raise Refusal("Agent prompt exceeds the \{limit}-byte context budget.")
  }
  let action_id = @agents_core.ActionId(
    @core.AuthoringAction::RepairRecords.as_id(),
  ) catch {
    _ => abort("repair-records is a valid action id")
  }
  (
    @agents_core.ContextPacket(
      action_id~,
      target~,
      prompt~,
      system_context~,
      serialized_bytes=bytes,
    ),
    {
      project,
      title: "Damaged private records of \{inspected.project_title}",
      ledger_damaged: inspected.ledger_damaged,
      known_entities: inspected.known_entities,
      active_links: inspected.active_links,
      declared_effort_kinds: inspected.declared_effort_kinds,
      writable_milestones: inspected.writable_milestones,
    },
  )
}

///|
/// Resolves a server-validated suggestion and agent name from a persisted
/// `repair-records` session turn so callers cannot fabricate suggestions,
/// invented references, or provenance labels.
async fn App::resolve_persisted_repair_suggestion(
  self : App,
  request : @app.ApplyRepairSuggestionRequest,
) -> (@app.RepairLedgerSuggestion, String) raise Refusal {
  let detail = self.read_agent_session({
    session_id: request.session_id,
    after_sequence: None,
  })
  if detail.summary.action_id != @core.AuthoringAction::RepairRecords.as_id() {
    raise Refusal(
      "Session '\{request.session_id}' is not a repair-records session.",
    )
  }
  guard detail.turns.iter().find_first(t => t.turn_id == request.turn_id)
    is Some(turn) else {
    raise Refusal(
      "Turn '\{request.turn_id}' was not found in session '\{request.session_id}'.",
    )
  }
  guard turn.structured_output is Some(json) else {
    raise Refusal("That agent turn produced no repair suggestions.")
  }
  let parsed : @app.RepairRecordsSuggestions = @json.from_json(json) catch {
    _ => raise Refusal("Stored repair suggestions could not be decoded.")
  }
  if parsed.project != request.project {
    raise Refusal("Those suggestions belong to a different project.")
  }
  if request.suggestion_index < 0 ||
    request.suggestion_index >= parsed.suggestions.length() {
    raise Refusal("That suggestion index does not exist in the turn.")
  }
  let suggestion = parsed.suggestions[request.suggestion_index]
  if suggestion.damaged_record_text().trim().is_empty() {
    raise Refusal("Suggestion is missing a damaged-record reference.")
  }
  (suggestion, parsed.agent_name)
}

///|
/// RPC `apply_repair_suggestion`: resolves a server-validated suggestion from
/// the persisted `repair-records` turn, verifies the entire private ledger is
/// clean INSIDE the project lock, and appends a new record at the end of
/// `g_links` with the current user's name, current timestamp, and a rationale
/// naming both the damaged record and the server-owned agent name.
async fn App::apply_repair_suggestion(
  self : App,
  request : @app.ApplyRepairSuggestionRequest,
) -> @app.ApplyRepairSuggestionReply noraise {
  let project = request.project
  if self.ensure_project_registered(project) is Err(reason) {
    return Refused(reason~)
  }
  if self.is_demo(project) {
    return Refused(reason="The demo project has no private workflow ledger.")
  }
  let apply_key = "\{request.session_id}:\{request.turn_id}:\{request.suggestion_index}"
  if self.workflow_ledger.applied_repair_suggestions.contains(apply_key) {
    return Refused(reason="That suggestion was already added to the ledger.")
  }
  let (suggestion, agent_name) = self.resolve_persisted_repair_suggestion(
    request,
  ) catch {
    Refusal(reason) => return Refused(reason~)
  }
  let root = match request.workspace {
    Some(ws) if ws.project == project =>
      match self.resolve_sync_workspace(ws) {
        Ok(resolved) => resolved.root
        Err(reason) => return Refused(reason~)
      }
    _ =>
      self.entry_of(project).folder() catch {
        Refusal(reason) => return Refused(reason~)
      }
  }
  let rationale = @core.repair_suggestion_rationale(
    reason=suggestion.reason_text(),
    damaged_record=suggestion.damaged_record_text(),
    agent_name~,
  )
  let provenance = self.planning_provenance(root, rationale) catch {
    err => return Refused(reason=reason_of(err))
  }
  let names : Array[String] = []
  let summary_ref : Ref[String] = Ref("")
  let result : Result[Unit, LedgerRefusal] = match suggestion {
    RegisterEffort(effort_kind~, title~, ..) => {
      let domain_kind = @workflow_ledger.EffortKind::of_wire(effort_kind)
      if domain_kind.name_to_resolve() is Some(name) {
        names.push(name)
      }
      let domain_t = domain_title(title) catch {
        err => return Refused(reason=reason_of(err))
      }
      let kinds = self.read_effort_kinds(
        project,
        ReadOnlyArray::from_array(names),
      )
      let milestones = self.read_milestone_documents(project)
      self
      .commit_ledger_links(
        project,
        kinds~,
        milestones~,
        require_clean_ledger=true,
        state => {
          let effort_id = state.free_effort_id(domain_t) catch {
            err => return Err((InvalidInput, err.message()))
          }
          let fact_id = self.workflow_ledger.next_fact_id("effort")
          summary_ref.val = "Registered \{effort_kind.label()} '\{title.to_string()}' (\{effort_id.as_str()})."
          Ok([
            RegisterEffort(
              fact_id~,
              project=state.project(),
              effort_id~,
              kind=domain_kind,
              title=domain_t,
              provenance~,
            ),
          ])
        },
      )
      .map(_ => ())
    }
    AddLink(from_ref~, to_ref~, relation~, from_label~, to_label~, ..) => {
      let from_dom = domain_entity_ref(from_ref) catch {
        err => return Refused(reason=reason_of(err))
      }
      let to_dom = domain_entity_ref(to_ref) catch {
        err => return Refused(reason=reason_of(err))
      }
      let from_key = @core.canonical_ledger_entity_key(from_ref)
      let to_key = @core.canonical_ledger_entity_key(to_ref)
      if from_dom == to_dom || from_key == to_key {
        return Refused(reason="A record cannot link an item to itself.")
      }
      for ent in [from_dom, to_dom] {
        if ent is Effort(kind~, ..) &&
          kind.name_to_resolve() is Some(name) &&
          !names.contains(name) {
          names.push(name)
        }
      }
      let rel_dom = domain_link_relation(relation)
      let kinds = self.read_effort_kinds(
        project,
        ReadOnlyArray::from_array(names),
      )
      let milestones = self.read_milestone_documents(project)
      self
      .commit_ledger_links(
        project,
        kinds~,
        milestones~,
        require_clean_ledger=true,
        state => {
          let duplicate = state
            .active_links()
            .iter()
            .any(l => {
              let l_from = @workflow_ledger.entity_to_wire(l.from_ref()) catch {
                _ => return false
              }
              let l_to = @workflow_ledger.entity_to_wire(l.to_ref()) catch {
                _ => return false
              }
              @core.canonical_ledger_entity_key(l_from) == from_key &&
              @core.canonical_ledger_entity_key(l_to) == to_key &&
              l.relation() == rel_dom
            })
          if duplicate {
            return Err(
              (InvalidInput, "That link is already active in the ledger."),
            )
          }
          let fact_id = self.workflow_ledger.next_fact_id("link")
          let link_id = @workflow_ledger.LinkId("repair-\{fact_id.as_str()}") catch {
            err => return Err((InvalidInput, err.message()))
          }
          summary_ref.val = "Added link \{link_id.as_str()}: \{from_label} (\{relation.label()}) → \{to_label}."
          Ok([
            AddLink(
              fact_id~,
              link_id~,
              from_ref=from_dom,
              to_ref=to_dom,
              relation=rel_dom,
              provenance~,
            ),
          ])
        },
      )
      .map(_ => ())
    }
    WithdrawLink(link_id~, ..) => {
      let lid_dom = @workflow_ledger.LinkId(link_id.to_string()) catch {
        err => return Refused(reason=err.message())
      }
      let kinds = self.read_effort_kinds(project, [])
      let milestones = self.read_milestone_documents(project)
      self
      .commit_ledger_links(
        project,
        kinds~,
        milestones~,
        require_clean_ledger=true,
        state => {
          let is_active = state
            .active_links()
            .iter()
            .any(l => l.link_id() == lid_dom)
          guard is_active else {
            return Err(
              (
                LinkNotFound,
                "The link '\{link_id.to_string()}' is not active in the ledger.",
              ),
            )
          }
          let fact_id = self.workflow_ledger.next_fact_id("unlink")
          summary_ref.val = "Withdrew link \{link_id.to_string()}."
          Ok([RemoveLink(fact_id~, link_id=lid_dom, provenance~)])
        },
      )
      .map(_ => ())
    }
  }
  match result {
    Ok(_) => {
      self.workflow_ledger.applied_repair_suggestions[apply_key] = ()
      Applied(summary=summary_ref.val)
    }
    Err((StorageFailure, reason)) =>
      Refused(
        reason=match self.ledger_fault(project) {
          Some(text) => text
          None => reason
        },
      )
    Err((_, reason)) => Refused(reason~)
  }
}
