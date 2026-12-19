// Pure four-target domain <-> wire converters for private workflow ledger
// repairs (`repair-ledger-records` Task 3.6, CLI-1, SAFE-1).

///|
/// Converts an on-disk `RepairArchiveRecord` and `RepairUndoState` into a
/// contract `WireLedgerRepairSummary`.
pub fn repair_archive_to_wire_summary(
  archive : RepairArchiveRecord,
  undo_state : RepairUndoState,
) -> @app.WireLedgerRepairSummary {
  let mut set_aside_discoveries : Int32 = 0
  for f in archive.files {
    if f.set_aside_discovery is Some(_) {
      set_aside_discoveries += 1
    }
  }
  let repair_id = @app.WireRepairId(archive.repair_id.as_str()) catch {
    _ => abort("RepairId invariant matches WireRepairId")
  }
  let producer = wire_producer_ref(archive.producer) catch {
    _ => abort("ProducerRef invariant matches WireProducerRef")
  }
  let (undone_at, undone_by) : (@app.UnixMillis?, @app.WireProducerRef?) = match
    undo_state {
    NotUndone => (None, None)
    Undone(u) => {
      let who = wire_producer_ref(u.producer) catch {
        _ => abort("ProducerRef invariant matches WireProducerRef")
      }
      (Some(u.undone_at), Some(who))
    }
    UndoneUnreadable => (Some(archive.recorded_at), None)
  }
  {
    repair_id,
    producer,
    recorded_at: archive.recorded_at,
    automatic: archive.automatic,
    records_restored: archive.records_restored,
    records_set_aside: archive.records_set_aside,
    set_aside_discoveries,
    copy_folder: "repairs/\{archive.repair_id.as_str()}",
    undone_at,
    undone_by,
  }
}

///|
/// Typed error raised when converting a `WireRepairSelection` into a domain
/// `RepairSelection` violates domain bounds.
#derive(Eq, Debug)
pub(all) suberror RepairSelectionWireError {
  InvalidTarget(reason~ : String)
  InvalidDecision(reason~ : String)
}

///|
pub fn RepairSelectionWireError::message(
  self : RepairSelectionWireError,
) -> String {
  match self {
    InvalidTarget(reason~) | InvalidDecision(reason~) => reason
  }
}

///|
/// Converts a wire `WireRepairTarget` to the domain `RepairTarget`.
fn repair_target_from_wire(
  target : @app.WireRepairTarget,
) -> RepairTarget raise RepairSelectionWireError {
  match target {
    StreamLine(file~, line~) =>
      if file.is_empty() || line < 1 {
        raise InvalidTarget(
          reason="repair target StreamLine requires a file name and line >= 1",
        )
      } else {
        StreamLine(file~, line~)
      }
    MissingPosition(file~, position~) =>
      if file.is_empty() || position.to_int64() < 1L {
        raise InvalidTarget(
          reason="repair target MissingPosition requires a file name and position >= 1",
        )
      } else {
        MissingPosition(file~, position=position.to_int64())
      }
    LedgerFile(file~) =>
      if file.is_empty() {
        raise InvalidTarget(
          reason="repair target LedgerFile requires a file name",
        )
      } else {
        LedgerFile(file~)
      }
  }
}

///|
fn repair_target_to_wire(
  target : RepairTarget,
) -> @app.WireRepairTarget raise @app.WorkflowLedgerWireError {
  match target {
    StreamLine(file~, line~) => StreamLine(file~, line~)
    MissingPosition(file~, position~) =>
      MissingPosition(file~, position=@app.WireStreamPosition(position))
    LedgerFile(file~) => LedgerFile(file~)
  }
}

///|
/// Converts a wire `WireRepairDecision` to the domain `RepairDecision`.
fn repair_decision_from_wire(
  decision : @app.WireRepairDecision,
) -> RepairDecision raise RepairSelectionWireError {
  match decision {
    Restore => Restore
    SetAside(reason~) => {
      let r = Rationale(reason.to_string()) catch {
        err => raise InvalidDecision(reason=err.message())
      }
      SetAside(reason=r)
    }
    SetDiscoveryAside(reason~) => {
      let r = Rationale(reason.to_string()) catch {
        err => raise InvalidDecision(reason=err.message())
      }
      SetDiscoveryAside(reason=r)
    }
    KeepLine(line~) =>
      if line < 1 {
        raise InvalidDecision(reason="KeepLine requires a line number >= 1")
      } else {
        KeepLine(line~)
      }
    RemoveLine => RemoveLine
    CorrectLine => CorrectLine
    Rebuild => Rebuild
    LeaveUnchanged => LeaveUnchanged
  }
}

///|
fn repair_decision_to_wire(
  decision : RepairDecision,
) -> @app.WireRepairDecision raise @app.WorkflowLedgerWireError {
  match decision {
    Restore => Restore
    SetAside(reason~) => SetAside(reason=wire_rationale(reason))
    SetDiscoveryAside(reason~) =>
      SetDiscoveryAside(reason=wire_rationale(reason))
    KeepLine(line~) => KeepLine(line~)
    RemoveLine => RemoveLine
    CorrectLine => CorrectLine
    Rebuild => Rebuild
    LeaveUnchanged => LeaveUnchanged
  }
}

///|
/// Converts a wire `WireRepairSelection` into a domain `RepairSelection`.
pub fn repair_selection_from_wire(
  selection : @app.WireRepairSelection,
) -> RepairSelection raise RepairSelectionWireError {
  {
    target: repair_target_from_wire(selection.target),
    decision: repair_decision_from_wire(selection.decision),
    treat_newer_as_damaged: selection.treat_newer_as_damaged,
  }
}

///|
fn repair_option_to_wire(
  opt : RepairOption,
) -> @app.WireRepairOption raise @app.WorkflowLedgerWireError {
  match opt {
    RestoreOption(fact_id~, missing_values~, lossless~) =>
      RestoreOption(fact_id=wire_fact_id(fact_id), missing_values~, lossless~)
    SetAsideOption => SetAsideOption
    SetDiscoveryAsideOption(good_records_lost~) =>
      SetDiscoveryAsideOption(good_records_lost~)
    KeepLineOption(line~, summary~) => KeepLineOption(line~, summary~)
    RemoveLineOption => RemoveLineOption
    CorrectLineOption => CorrectLineOption
    RebuildOption => RebuildOption
    LeaveUnchangedOption => LeaveUnchangedOption
  }
}

///|
fn link_record_to_wire(
  link : LinkRecord,
) -> @app.WireLedgerLinkRecord raise @app.WorkflowLedgerWireError {
  let lifecycle : @app.WireLinkLifecycle = match link.lifecycle() {
    Active => Active
    Removed(removed_fact_id~, removed_at~, producer~, rationale~) =>
      Removed(
        removed_fact_id=wire_fact_id(removed_fact_id),
        removed_at~,
        producer=wire_producer_ref(producer),
        rationale=wire_rationale(rationale),
      )
  }
  {
    fact_id: wire_fact_id(link.fact_id()),
    link_id: @app.WireLinkId(link.link_id().as_str()),
    from_ref: wire_entity_ref(link.from_ref()),
    to_ref: wire_entity_ref(link.to_ref()),
    relation: wire_relation(link.relation()),
    lifecycle,
    provenance: wire_provenance(link.provenance()),
  }
}

///|
/// Converts a pure `LedgerRepairPlan` into the contract
/// `WireLedgerRepairPreview`, propagating any wire conversion error cleanly.
pub fn LedgerRepairPlan::to_wire(
  self : LedgerRepairPlan,
  recorded_as~ : @app.WireProducerRef = try! @app.WireProducerRef("human:local"),
  copies~ : ArrayView[String] = [],
  repairs~ : ArrayView[(RepairArchiveRecord, RepairUndoState)] = [],
  last_auto_repair~ : @app.WireLedgerRepairSummary? = None,
) -> @app.WireLedgerRepairPreview raise @app.WorkflowLedgerWireError {
  let preview_digest = @app.WirePreviewDigest(self.preview_digest.as_str())
  let items : Array[@app.WirePlannedRepairItem] = []
  for item in self.items {
    let wire_opts : Array[@app.WireRepairOption] = []
    for o in item.available_options {
      wire_opts.push(repair_option_to_wire(o))
    }
    items.push({
      target: repair_target_to_wire(item.target),
      finding: item.finding.to_wire(),
      available_options: ReadOnlyArray::from_array(wire_opts),
      selected: repair_decision_to_wire(item.selected),
      needs_explicit_choice: item.needs_explicit_choice,
      notes: item.notes,
    })
  }
  let files_changed : Array[String] = []
  for change in self.file_changes {
    files_changed.push(change.slot().relative_path())
  }
  let active_links : Array[@app.WireLedgerLinkRecord] = []
  for l in self.result.active_links {
    active_links.push(link_record_to_wire(l))
  }
  let outcomes : Array[@app.WireRepairOutcomePreview] = []
  for pair in self.result.outcomes {
    let (entity, outcome) = pair
    outcomes.push({
      subject: wire_entity_ref(entity),
      status: wire_goal_outcome(outcome.status),
      recorded_at: outcome.provenance.observed_at(),
    })
  }
  let discoveries : Array[@app.WireDiscoveryRepairState] = []
  for d in self.result.discoveries {
    let latest_revision : @app.WireRevisionNumber? = match d.latest_revision {
      None => None
      Some(r) => Some(wire_revision_number(r))
    }
    discoveries.push({
      discovery_id: wire_discovery_id(d.discovery_id),
      title: @app.WireDiscoveryTitle(d.title.as_str()),
      lifecycle: wire_lifecycle(d.lifecycle),
      revision_count: d.revision_count,
      latest_revision,
      handoff_count: d.handoff_count,
      set_aside_marker_count: d.set_aside_marker_count,
    })
  }
  let set_aside_discoveries : Array[@app.WireSetAsideDiscoveryPreview] = []
  for pair in self.result.set_aside_discoveries {
    let (disc_id, lost) = pair
    set_aside_discoveries.push({
      discovery_id: wire_discovery_id(disc_id),
      good_records_lost: lost,
    })
  }
  {
    project: self.project,
    recorded_as,
    preview_digest,
    can_confirm: self.can_confirm(),
    check_before: self.check_before.to_wire(
      self.project,
      copies,
      repairs~,
      last_auto_repair~,
    ),
    check_after: self.check_after.to_wire(self.project, copies, repairs~),
    items: ReadOnlyArray::from_array(items),
    files_changed: ReadOnlyArray::from_array(files_changed),
    result: {
      active_links: ReadOnlyArray::from_array(active_links),
      links_may_count_again: self.result.links_may_count_again,
      outcomes: ReadOnlyArray::from_array(outcomes),
      discoveries: ReadOnlyArray::from_array(discoveries),
      set_aside_discoveries: ReadOnlyArray::from_array(set_aside_discoveries),
      records_restored: self.result.records_restored,
      records_set_aside: self.result.records_set_aside,
      writes_markers: self.result.writes_markers,
      warnings: self.result.warnings,
    },
    blockers: self.blockers,
  }
}
