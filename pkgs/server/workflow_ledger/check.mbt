// The check of all private ledger files of a project (`repair-ledger-records`
// FND-1). It is a pure function over the bytes of the files.
//
// The library stops at the first damaged line. The check reads each line alone
// and continues after a fault. It then applies the rules of the library across
// all files.

///|
/// The records that one file has.
#derive(Eq, Hash, Debug)
pub(all) enum LedgerStream {
  Links
  ArchivedRuns
  Discovery(DiscoveryId)
  /// A file that no readable line connects with a stream of this version.
  Unknown
}

///|
fn LedgerStream::of_name(name : String) -> LedgerStream {
  if name == project_links_stream_name {
    Links
  } else if name == project_retention_stream_name {
    ArchivedRuns
  } else {
    match decode_discovery_stream_name(name) {
      Some(id) => Discovery(id)
      None => Unknown
    }
  }
}

///|
/// Where a line is. `position` is the number of its record in the stream. It is
/// `None` when the line takes no position, because all positions have a record.
#derive(Eq, Debug)
pub struct RecordPlace {
  priv file : String
  priv stream : LedgerStream
  priv line : Int32
  priv position : Int64?
}

///|
/// The name of the file, without its folder.
pub fn RecordPlace::file(self : RecordPlace) -> String {
  self.file
}

///|
pub fn RecordPlace::stream(self : RecordPlace) -> LedgerStream {
  self.stream
}

///|
/// The number of the line in the file. The first line is 1.
pub fn RecordPlace::line(self : RecordPlace) -> Int32 {
  self.line
}

///|
pub fn RecordPlace::position(self : RecordPlace) -> Int64? {
  self.position
}

///|
/// A value that only the storage uses. It is unique across all files.
#derive(Eq, Debug)
pub(all) enum TechnicalIdentifier {
  EventIdentifier
  GlobalPosition
}

///|
/// One fault of the private ledger files.
#derive(Eq, Debug)
pub(all) enum LedgerFinding {
  /// A complete line that is not a good record of its position.
  DamagedRecord(place~ : RecordPlace, reason~ : String, text~ : String)
  /// Positions that no line has.
  MissingRecords(
    file~ : String,
    stream~ : LedgerStream,
    first~ : Int64,
    last~ : Int64,
  )
  /// The same bytes again as in the line `first_line`.
  RepeatedLine(place~ : RecordPlace, first_line~ : Int32)
  /// Two readable and different records with one position.
  TwoRecords(place~ : RecordPlace, other~ : RecordPlace)
  /// A good record that is not between its neighbors.
  MisplacedRecord(place~ : RecordPlace)
  /// Records that one change wrote, and a part of that change is not there.
  IncompleteGroup(place~ : RecordPlace, found~ : Int32, size~ : Int32)
  /// Two records have the same technical identifier.
  RepeatedIdentifier(
    place~ : RecordPlace,
    other~ : RecordPlace,
    identifier~ : TechnicalIdentifier,
  )
  /// A record that a newer version possibly wrote.
  PossiblyNewer(place~ : RecordPlace, reason~ : String, text~ : String)
  /// The end of a write that never succeeded. The next read removes it and
  /// keeps a copy (KEEP-1).
  UnfinishedWrite(place~ : RecordPlace)
  /// A good last record without its line ending. The next read adds it.
  MissingLineEnding(place~ : RecordPlace)
  DamagedReceipts(reason~ : String)
  NewerReceipts(found~ : Int32, supported~ : Int32)
  DamagedDescription(reason~ : String)
  NewerDescription(found~ : Int32, supported~ : Int32)
  /// The folder has records and no description, so it looks like an empty
  /// project.
  MissingDescription
}

///|
/// What a person must know about a finding. `None` when the next read corrects
/// it without a loss of a record.
pub fn LedgerFinding::fault(self : LedgerFinding) -> @app.LedgerFault? {
  match self {
    PossiblyNewer(..) | NewerReceipts(..) | NewerDescription(..) =>
      Some(NewerVersion)
    UnfinishedWrite(..) | MissingLineEnding(..) => None
    DamagedRecord(..)
    | MissingRecords(..)
    | RepeatedLine(..)
    | TwoRecords(..)
    | MisplacedRecord(..)
    | IncompleteGroup(..)
    | RepeatedIdentifier(..)
    | DamagedReceipts(..)
    | DamagedDescription(..)
    | MissingDescription => Some(Damaged)
  }
}

///|
/// One file with records.
pub(all) struct StreamFile {
  /// The name of the file, without its folder.
  name : String
  bytes : Bytes
}

///|
/// The private ledger files of a project. A file that does not exist is `None`.
pub(all) struct LedgerFolder {
  project : @app.ProjectId
  description : Bytes?
  receipts : Bytes?
  streams : ReadOnlyArray[StreamFile]
}

///|
/// The result of a check.
#derive(Eq, Debug)
pub struct LedgerCheck {
  priv records : Int32
  priv findings : ReadOnlyArray[LedgerFinding]
}

///|
/// The number of the readable records in all files.
pub fn LedgerCheck::records(self : LedgerCheck) -> Int32 {
  self.records
}

///|
/// The faults in the order of the files and of their lines.
pub fn LedgerCheck::findings(
  self : LedgerCheck,
) -> ReadOnlyArray[LedgerFinding] {
  self.findings
}

///|
/// What the ledger is as a whole. Damage comes before a newer version, because
/// an update does not correct damage.
pub fn LedgerCheck::fault(self : LedgerCheck) -> @app.LedgerFault? {
  let faults = self.findings.iter().filter_map(LedgerFinding::fault).collect()
  if faults.contains(Damaged) {
    Some(Damaged)
  } else {
    faults.get(0)
  }
}

///|
/// Pure incremental driver for `check_ledger` allowing cooperative servers to
/// yield between fixed-size line chunks on large ledgers (`AUTO-1`).
pub struct LedgerCheckStepper {
  priv folder : LedgerFolder
  priv files : ReadOnlyArray[StreamFile]
  priv mut file_index : Int32
  priv mut scanner : StreamFileScanner?
  priv findings : Array[LedgerFinding]
  priv mut records : Int32
  priv mut has_lines : Bool
  priv identifiers : IdentifierIndex
  priv mut done : LedgerCheck?
}

///|
/// Creates a new incremental `LedgerCheckStepper` for `folder`.
pub fn LedgerCheckStepper::LedgerCheckStepper(
  folder : LedgerFolder,
) -> LedgerCheckStepper {
  let files = folder.streams.iter().collect()
  files.sort_by((a, b) => a.name.compare(b.name))
  {
    folder,
    files: ReadOnlyArray::from_array(files),
    file_index: 0,
    scanner: None,
    findings: [],
    records: 0,
    has_lines: false,
    identifiers: IdentifierIndex::IdentifierIndex(),
    done: None,
  }
}

///|
/// Advances the check by up to `max_lines` stream lines. Returns
/// `Some(LedgerCheck)` once every stream file, description, and receipts file
/// has been checked, or `None` when more work remains.
pub fn LedgerCheckStepper::step(
  self : LedgerCheckStepper,
  max_lines : Int32,
) -> LedgerCheck? {
  if self.done is Some(res) {
    return Some(res)
  }
  if self.file_index < self.files.length() {
    let scanner = match self.scanner {
      Some(s) => s
      None => {
        let s = StreamFileScanner(self.files[self.file_index])
        self.scanner = Some(s)
        s
      }
    }
    match scanner.step(max_lines) {
      None => return None
      Some(stream_file) => {
        self.has_lines = self.has_lines ||
          !stream_file.lines.is_empty() ||
          stream_file.end is (Unended(_) | Unfinished(_, _))
        let placed = stream_file.place_lines()
        let (file_findings, file_records) = placed.check(
          self.folder.project,
          self.identifiers,
        )
        self.findings.append(file_findings[:])
        self.records += file_records
        self.scanner = None
        self.file_index += 1
        if self.file_index < self.files.length() {
          return None
        }
      }
    }
  }
  match self.folder.description {
    Some(bytes) =>
      if check_description(bytes) is Some(finding) {
        self.findings.push(finding)
      }
    None => if self.has_lines { self.findings.push(MissingDescription) }
  }
  if self.folder.receipts is Some(bytes) &&
    check_receipts(bytes) is Some(finding) {
    self.findings.push(finding)
  }
  let res : LedgerCheck = {
    records: self.records,
    findings: ReadOnlyArray::from_array(self.findings),
  }
  self.done = Some(res)
  Some(res)
}

///|
/// Checks the private ledger files of a project. It finds each record that the
/// ledger cannot read and each rule of the storage that the files do not obey.
pub fn check_ledger(folder : LedgerFolder) -> LedgerCheck {
  let stepper = LedgerCheckStepper(folder)
  while true {
    if stepper.step(1_000_000) is Some(res) {
      return res
    }
  }
  abort("unreachable")
}

///|
/// The fault of `manifest.json`, which says how the files are stored.
fn check_description(bytes : Bytes) -> LedgerFinding? {
  let description = @jsonl.decode_manifest(@utf8.decode(bytes)) catch {
    err => return Some(DamagedDescription(reason=line_reason(err)))
  }
  let found = description.format_version()
  let supported = @jsonl.current_format_version
  if found > supported {
    Some(NewerDescription(found~, supported~))
  } else if description.layout() is PerStream {
    None
  } else {
    Some(
      DamagedDescription(reason="it has a layout that the ledger never uses"),
    )
  }
}

///|
/// The fault of the receipts of the publication.
fn check_receipts(bytes : Bytes) -> LedgerFinding? {
  let content = @json.parse(@utf8.decode(bytes)) catch {
    err => return Some(DamagedReceipts(reason=line_reason(err)))
  }
  ignore(decode_export_receipts_json(content)) catch {
    UnsupportedSchemaVersion(found~, supported~) =>
      return Some(NewerReceipts(found~, supported~))
    err => return Some(DamagedReceipts(reason=err.message()))
  }
  None
}

///|
/// Why a text is not a record, for a person.
fn line_reason(err : Error) -> String {
  match err {
    @jsonl.InvalidJson(reason~) => "it is not valid JSON: \{reason}"
    @jsonl.InvalidUtf8(..) | @utf8.Malformed(_) => "it is not valid UTF-8 text"
    @jsonl.ExpectedObject(..) => "it is not a JSON object"
    @jsonl.MissingField(field~) => "the field '\{field}' is missing"
    @jsonl.InvalidField(field~, reason~) =>
      "the field '\{field}' has a wrong value: \{reason}"
    @jsonl.UnsupportedRecordVersion(found~, ..) =>
      "the format number \{found} is not a version"
    @jsonl.InvalidPayloadUnion(reason~) =>
      "its content has a wrong shape: \{reason}"
    @jsonl.InvalidBatchFraming(reason~) =>
      "its place in a group is wrong: \{reason}"
    err => "it is not valid JSON: \{err}"
  }
}
