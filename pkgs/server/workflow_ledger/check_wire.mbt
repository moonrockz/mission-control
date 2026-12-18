// The check of the ledger files for the contract, with the cause of each
// finding in words and what can correct it.

///|
/// The file that says how the records are stored.
pub let description_file : String = "manifest.json"

///|
/// The file that connects the records with the shared ones.
pub let receipts_file : String = "publication_receipts.json"

///|
fn LedgerStream::to_wire(self : LedgerStream) -> @app.WireLedgerStream? {
  match self {
    Links => Some(Links)
    ArchivedRuns => Some(ArchivedRuns)
    Discovery(id) =>
      Some(Discovery(discovery_id=@app.WireDiscoveryId(id.as_str()))) catch {
        _ => None
      }
    Unknown => None
  }
}

///|
fn wire_positions(first : Int64, last : Int64) -> @app.WireLedgerPositions? {
  Some({
    first: @app.WireStreamPosition(first),
    last: @app.WireStreamPosition(last),
  }) catch {
    _ => None
  }
}

///|
/// The choices for a record that is lost at this position. The first record of a
/// discovery has its title, so no other record is useful without it.
fn lost_record_choices(
  stream : LedgerStream,
  first : Int64?,
) -> ReadOnlyArray[@app.LedgerRepairChoice] {
  if stream is Discovery(_) && first is Some(1L) {
    [Restore, SetDiscoveryAside]
  } else {
    [Restore, SetAside]
  }
}

///|
/// A finding about one line.
fn RecordPlace::to_wire(
  self : RecordPlace,
  finding : LedgerFinding,
  problem : @app.LedgerProblem,
  reason : String,
  choices : ReadOnlyArray[@app.LedgerRepairChoice],
  text? : String,
) -> @app.WireLedgerFinding {
  {
    problem,
    fault: finding.fault(),
    file: self.file,
    stream: self.stream.to_wire(),
    line: Some(self.line),
    positions: self.position.bind(at => wire_positions(at, at)),
    reason,
    text,
    choices,
  }
}

///|
/// A finding about a full file.
fn file_to_wire(
  file : String,
  finding : LedgerFinding,
  problem : @app.LedgerProblem,
  reason : String,
  choice : @app.LedgerRepairChoice,
) -> @app.WireLedgerFinding {
  {
    problem,
    fault: finding.fault(),
    file,
    stream: None,
    line: None,
    positions: None,
    reason,
    text: None,
    choices: [choice],
  }
}

///|
/// The finding for the contract.
pub fn LedgerFinding::to_wire(self : LedgerFinding) -> @app.WireLedgerFinding {
  match self {
    DamagedRecord(place~, reason~, text~) =>
      place.to_wire(
        self,
        DamagedRecord,
        reason,
        lost_record_choices(place.stream, place.position),
        text~,
      )
    MissingRecords(file~, stream~, first~, last~) =>
      {
        problem: MissingRecords,
        fault: self.fault(),
        file,
        stream: stream.to_wire(),
        line: None,
        positions: wire_positions(first, last),
        reason: if first == last {
          "no line has this position"
        } else {
          "no line has these positions"
        },
        text: None,
        choices: lost_record_choices(stream, Some(first)),
      }
    RepeatedLine(place~, first_line~) =>
      place.to_wire(self, RepeatedLine, "it is equal to line \{first_line}", [
        RemoveLine,
      ])
    TwoRecords(place~, other~) =>
      place.to_wire(
        self,
        TwoRecords,
        "line \{other.line} has a different record with the same position",
        [KeepOne],
      )
    MisplacedRecord(place~) =>
      place.to_wire(
        self,
        MisplacedRecord,
        "the record is good, but its line is not between its neighbors",
        [CorrectLine],
      )
    IncompleteGroup(place~, found~, size~) =>
      place.to_wire(
        self,
        IncompleteGroup,
        "one change wrote \{size} records together, and only \{found} of them still say so",
        [CorrectLine],
      )
    RepeatedIdentifier(place~, other~, identifier~) => {
      let label = match identifier {
        EventIdentifier => "event identifier"
        GlobalPosition => "global position"
      }
      place.to_wire(
        self,
        RepeatedIdentifier,
        "line \{other.line} of \{other.file} has the same \{label}",
        [CorrectLine],
      )
    }
    PossiblyNewer(place~, reason~, text~) =>
      place.to_wire(self, PossiblyNewer, reason, [Update], text~)
    UnfinishedWrite(place~) =>
      place.to_wire(
        self,
        UnfinishedWrite,
        "a write stopped before its end, so nobody got a success. The next read removes this part and keeps a copy",
        [],
      )
    MissingLineEnding(place~) =>
      place.to_wire(
        self,
        MissingLineEnding,
        "the last record is good and has no line ending. The next read adds it",
        [],
      )
    DamagedReceipts(reason~) =>
      file_to_wire(receipts_file, self, DamagedReceipts, reason, Rebuild)
    NewerReceipts(found~, supported~) =>
      file_to_wire(
        receipts_file,
        self,
        NewerReceipts,
        "it has the version \{found}, and this version knows \{supported}",
        Update,
      )
    DamagedDescription(reason~) =>
      file_to_wire(description_file, self, DamagedDescription, reason, Rebuild)
    NewerDescription(found~, supported~) =>
      file_to_wire(
        description_file,
        self,
        NewerDescription,
        "it has the version \{found}, and this version knows \{supported}",
        Update,
      )
    MissingDescription =>
      file_to_wire(
        description_file,
        self,
        MissingDescription,
        "the file is missing, so the project looks empty",
        Rebuild,
      )
  }
}

///|
/// The check for the contract. `copies` has the names of the files in the folder
/// of the copies. The newest copy is the first one. `repairs` lists confirmed
/// repairs and their optional undo records, newest first.
pub fn LedgerCheck::to_wire(
  self : LedgerCheck,
  project : @app.ProjectId,
  copies : ArrayView[String],
  repairs~ : ArrayView[(RepairArchiveRecord, RepairUndoState)] = [],
  last_auto_repair~ : @app.WireLedgerRepairSummary? = None,
) -> @app.WireLedgerCheck {
  let known = copies.iter().filter_map(read_copy_name).collect()
  known.sort_by((a, b) => {
    let UnfinishedWrite(saved_at=a_time, copy=a_name, ..) = a
    let UnfinishedWrite(saved_at=b_time, copy=b_name, ..) = b
    let order = b_time.to_int64().compare(a_time.to_int64())
    if order == 0 {
      a_name.compare(b_name)
    } else {
      order
    }
  })
  let wire_repairs : Array[@app.WireLedgerRepairSummary] = []
  for pair in repairs {
    let (archive, undo_state) = pair
    wire_repairs.push(repair_archive_to_wire_summary(archive, undo_state))
  }
  wire_repairs.sort_by((a, b) => {
    let order = b.recorded_at.to_int64().compare(a.recorded_at.to_int64())
    if order == 0 {
      b.repair_id.to_string().compare(a.repair_id.to_string())
    } else {
      order
    }
  })
  {
    project,
    records: self.records,
    fault: self.fault(),
    findings: self.findings.map(LedgerFinding::to_wire),
    copies: ReadOnlyArray::from_array(known),
    repairs: ReadOnlyArray::from_array(wire_repairs),
    last_auto_repair,
  }
}
