// The check of the private ledger files of a project on the wire
// (`repair-ledger-records` FND-1).

///|
/// What is wrong in a ledger file.
#derive(Eq, Debug)
pub(all) enum LedgerProblem {
  /// A complete line that is not a good record.
  DamagedRecord
  /// Positions that no line has.
  MissingRecords
  /// The same line again.
  RepeatedLine
  /// Two readable and different records with one position.
  TwoRecords
  /// A good record that is not between its neighbors.
  MisplacedRecord
  /// Records of one change, and a part of that change is not there.
  IncompleteGroup
  /// Two records have the same technical identifier.
  RepeatedIdentifier
  /// A newer version of Mission Control possibly wrote the record.
  PossiblyNewer
  /// The end of a write that never succeeded.
  UnfinishedWrite
  /// A good last record without its line ending.
  MissingLineEnding
  /// The file that connects the records with the shared ones is not readable.
  DamagedReceipts
  NewerReceipts
  /// The file that says how the records are stored is not readable.
  DamagedDescription
  NewerDescription
  MissingDescription
}

///|
/// The name of the problem in the data.
pub fn LedgerProblem::label(self : LedgerProblem) -> String {
  match self {
    DamagedRecord => "DamagedRecord"
    MissingRecords => "MissingRecords"
    RepeatedLine => "RepeatedLine"
    TwoRecords => "TwoRecords"
    MisplacedRecord => "MisplacedRecord"
    IncompleteGroup => "IncompleteGroup"
    RepeatedIdentifier => "RepeatedIdentifier"
    PossiblyNewer => "PossiblyNewer"
    UnfinishedWrite => "UnfinishedWrite"
    MissingLineEnding => "MissingLineEnding"
    DamagedReceipts => "DamagedReceipts"
    NewerReceipts => "NewerReceipts"
    DamagedDescription => "DamagedDescription"
    NewerDescription => "NewerDescription"
    MissingDescription => "MissingDescription"
  }
}

///|
/// Each problem.
pub fn LedgerProblem::all() -> ReadOnlyArray[LedgerProblem] {
  [
    DamagedRecord,
    MissingRecords,
    RepeatedLine,
    TwoRecords,
    MisplacedRecord,
    IncompleteGroup,
    RepeatedIdentifier,
    PossiblyNewer,
    UnfinishedWrite,
    MissingLineEnding,
    DamagedReceipts,
    NewerReceipts,
    DamagedDescription,
    NewerDescription,
    MissingDescription,
  ]
}

///|
pub impl ToJson for LedgerProblem with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for LedgerProblem with fn from_json(json, path) {
  case_of_name(json, path, LedgerProblem::all()[:], LedgerProblem::label)
}

///|
/// What can correct a problem. The order in a list goes from the smallest loss
/// to the largest one.
#derive(Eq, Debug)
pub(all) enum LedgerRepairChoice {
  /// The record comes back from the shared records. This is possible only when
  /// the project published it.
  Restore
  /// The record stays and its line gets correct storage values. Nothing is lost.
  CorrectLine
  /// The second one of two equal lines goes away. Nothing is lost.
  RemoveLine
  /// The file is built again from the records. Nothing is lost.
  Rebuild
  /// A person selects one of two records with the same position.
  KeepOne
  /// A marker takes the position of the record. The record is lost.
  SetAside
  /// The full discovery is lost, because its first record has the title.
  SetDiscoveryAside
  /// A newer version of Mission Control can read it.
  Update
}

///|
/// The name of the choice in the data.
pub fn LedgerRepairChoice::label(self : LedgerRepairChoice) -> String {
  match self {
    Restore => "Restore"
    CorrectLine => "CorrectLine"
    RemoveLine => "RemoveLine"
    Rebuild => "Rebuild"
    KeepOne => "KeepOne"
    SetAside => "SetAside"
    SetDiscoveryAside => "SetDiscoveryAside"
    Update => "Update"
  }
}

///|
/// Each choice.
pub fn LedgerRepairChoice::all() -> ReadOnlyArray[LedgerRepairChoice] {
  [
    Restore,
    CorrectLine,
    RemoveLine,
    Rebuild,
    KeepOne,
    SetAside,
    SetDiscoveryAside,
    Update,
  ]
}

///|
pub impl ToJson for LedgerRepairChoice with fn to_json(self) {
  Json::string(self.label())
}

///|
pub impl @json.FromJson for LedgerRepairChoice with fn from_json(json, path) {
  case_of_name(
    json,
    path,
    LedgerRepairChoice::all()[:],
    LedgerRepairChoice::label,
  )
}

///|
/// The records that a ledger file has.
#derive(Eq, Debug)
pub(all) enum WireLedgerStream {
  Links
  ArchivedRuns
  Discovery(discovery_id~ : WireDiscoveryId)
}

///|
pub impl ToJson for WireLedgerStream with fn to_json(self) {
  match self {
    Links => Json::string("Links")
    ArchivedRuns => Json::string("ArchivedRuns")
    Discovery(discovery_id~) =>
      union_variant(
        "Discovery",
        Json::object({ "discovery_id": discovery_id.to_json() }),
      )
  }
}

///|
pub impl @json.FromJson for WireLedgerStream with fn from_json(json, path) {
  match json {
    String("Links") => Links
    String("ArchivedRuns") => ArchivedRuns
    String(other) =>
      raise path.error("\"\{other}\" is not Links or ArchivedRuns")
    _ => {
      let (name, payload) = expect_union_object(json, path)
      let at = path.add_key(name)
      guard name == "Discovery" else {
        raise at.error("\"\{name}\" is not Discovery")
      }
      Discovery(discovery_id=required_field(payload, at, "discovery_id"))
    }
  }
}

///|
/// The positions that a finding is about. One record has equal values.
#derive(Eq, Debug)
pub(all) struct WireLedgerPositions {
  first : WireStreamPosition
  last : WireStreamPosition
}

///|
pub impl ToJson for WireLedgerPositions with fn to_json(self) {
  Json::object({ "first": self.first.to_json(), "last": self.last.to_json() })
}

///|
pub impl @json.FromJson for WireLedgerPositions with fn from_json(json, path) {
  let first : WireStreamPosition = required_field(json, path, "first")
  let last : WireStreamPosition = required_field(json, path, "last")
  guard first.to_int64() >= 1L else {
    raise path.add_key("first").error("first position must be at least 1")
  }
  guard last.to_int64() >= first.to_int64() else {
    raise path
      .add_key("last")
      .error("last position must not be less than first position")
  }
  { first, last, }
}

///|
/// One problem in the private ledger files.
#derive(Eq, Debug)
pub(all) struct WireLedgerFinding {
  problem : LedgerProblem
  /// `None` when the next read corrects the problem and loses no record.
  fault : LedgerFault?
  /// The name of the file, without its folder.
  file : String
  /// `None` for a file that has no records, or when no line says it.
  stream : WireLedgerStream?
  /// The number of the line in the file. The first line is 1.
  line : Int32?
  positions : WireLedgerPositions?
  /// The cause, for a person.
  reason : String
  /// The part of the line that is still readable.
  text : String?
  choices : ReadOnlyArray[LedgerRepairChoice]
}

///|
pub impl ToJson for WireLedgerFinding with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("problem", self.problem.to_json()),
    ("file", Json::string(self.file)),
    ("reason", Json::string(self.reason)),
    ("choices", ToJson::to_json(self.choices)),
  ])
  if self.fault is Some(fault) {
    fields["fault"] = fault.to_json()
  }
  if self.stream is Some(stream) {
    fields["stream"] = stream.to_json()
  }
  if self.line is Some(line) {
    fields["line"] = ToJson::to_json(line)
  }
  if self.positions is Some(positions) {
    fields["positions"] = positions.to_json()
  }
  if self.text is Some(text) {
    fields["text"] = Json::string(text)
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireLedgerFinding with fn from_json(json, path) {
  let fault : LedgerFault? = optional_field(json, path, "fault")
  if fault is Some(NotAvailable) {
    raise path
      .add_key("fault")
      .error("finding fault must be Damaged or NewerVersion")
  }
  let line : Int32? = optional_field(json, path, "line")
  if line is Some(n) && n < 1 {
    raise path.add_key("line").error("line number must be at least 1")
  }
  {
    problem: required_field(json, path, "problem"),
    fault,
    file: required_field(json, path, "file"),
    stream: optional_field(json, path, "stream"),
    line,
    positions: optional_field(json, path, "positions"),
    reason: required_field(json, path, "reason"),
    text: optional_field(json, path, "text"),
    choices: required_list(json, path, "choices"),
  }
}

///|
/// A copy of what Mission Control removed from a ledger file.
#derive(Eq, Debug)
pub(all) enum WireLedgerCopy {
  /// The end of a write that never succeeded. `copy` is the name of the copy
  /// and `file` is the name of the ledger file.
  UnfinishedWrite(copy~ : String, file~ : String, saved_at~ : UnixMillis)
}

///|
pub impl ToJson for WireLedgerCopy with fn to_json(self) {
  match self {
    UnfinishedWrite(copy~, file~, saved_at~) =>
      union_variant(
        "UnfinishedWrite",
        Json::object({
          "copy": Json::string(copy),
          "file": Json::string(file),
          "saved_at": saved_at.to_json(),
        }),
      )
  }
}

///|
pub impl @json.FromJson for WireLedgerCopy with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "UnfinishedWrite" =>
      UnfinishedWrite(
        copy=required_field(payload, at, "copy"),
        file=required_field(payload, at, "file"),
        saved_at=required_field(payload, at, "saved_at"),
      )
    other => raise at.error("\"\{other}\" is not UnfinishedWrite")
  }
}

///|
/// Summary of one confirmed ledger repair recorded in `repairs/<id>/plan.json`
/// (`repair-ledger-records` CLI-1, SAFE-1).
#derive(Eq, Debug)
pub(all) struct WireLedgerRepairSummary {
  repair_id : WireRepairId
  producer : WireProducerRef
  recorded_at : UnixMillis
  automatic : Bool
  records_restored : Int32
  records_set_aside : Int32
  set_aside_discoveries : Int32
  /// Folder of saved copies relative to the project's private ledger folder,
  /// e.g. `repairs/<repair_id>`.
  copy_folder : String
  undone_at : UnixMillis?
  undone_by : WireProducerRef?
}

///|
pub impl ToJson for WireLedgerRepairSummary with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("repair_id", self.repair_id.to_json()),
    ("producer", self.producer.to_json()),
    ("recorded_at", self.recorded_at.to_json()),
    ("automatic", Json::boolean(self.automatic)),
    ("records_restored", ToJson::to_json(self.records_restored)),
    ("records_set_aside", ToJson::to_json(self.records_set_aside)),
    ("set_aside_discoveries", ToJson::to_json(self.set_aside_discoveries)),
    ("copy_folder", Json::string(self.copy_folder)),
  ])
  if self.undone_at is Some(ts) {
    fields["undone_at"] = ts.to_json()
  }
  if self.undone_by is Some(who) {
    fields["undone_by"] = who.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireLedgerRepairSummary with fn from_json(
  json,
  path,
) {
  let records_restored : Int32 = required_field(json, path, "records_restored")
  let records_set_aside : Int32 = required_field(
    json, path, "records_set_aside",
  )
  let set_aside_discoveries : Int32 = required_field(
    json, path, "set_aside_discoveries",
  )
  guard records_restored >= 0 &&
    records_set_aside >= 0 &&
    set_aside_discoveries >= 0 else {
    raise path.error("repair summary counts must not be negative")
  }
  {
    repair_id: required_field(json, path, "repair_id"),
    producer: required_field(json, path, "producer"),
    recorded_at: required_field(json, path, "recorded_at"),
    automatic: required_field(json, path, "automatic"),
    records_restored,
    records_set_aside,
    set_aside_discoveries,
    copy_folder: required_field(json, path, "copy_folder"),
    undone_at: optional_field(json, path, "undone_at"),
    undone_by: optional_field(json, path, "undone_by"),
  }
}

///|
/// The result of a check of all private ledger files of a project.
#derive(Eq, Debug)
pub(all) struct WireLedgerCheck {
  project : ProjectId
  /// The number of the records that this version can read.
  records : Int32
  /// `None` when each record is good. Damage comes before a newer version.
  fault : LedgerFault?
  findings : ReadOnlyArray[WireLedgerFinding]
  copies : ReadOnlyArray[WireLedgerCopy]
  /// Previous confirmed repairs and their saved copy folders, newest first.
  repairs : ReadOnlyArray[WireLedgerRepairSummary]
  /// Automatic zero-loss repair applied in the current server run, when not
  /// yet undone or superseded by a manual repair.
  last_auto_repair : WireLedgerRepairSummary?
}

///|
pub impl ToJson for WireLedgerCheck with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("records", ToJson::to_json(self.records)),
    ("findings", ToJson::to_json(self.findings)),
    ("copies", ToJson::to_json(self.copies)),
    ("repairs", ToJson::to_json(self.repairs)),
  ])
  if self.fault is Some(fault) {
    fields["fault"] = fault.to_json()
  }
  if self.last_auto_repair is Some(repair) {
    fields["last_auto_repair"] = repair.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for WireLedgerCheck with fn from_json(json, path) {
  let records : Int32 = required_field(json, path, "records")
  guard records >= 0 else {
    raise path.add_key("records").error("records count must not be negative")
  }
  let fault : LedgerFault? = optional_field(json, path, "fault")
  if fault is Some(NotAvailable) {
    raise path
      .add_key("fault")
      .error("check fault must be Damaged or NewerVersion")
  }
  {
    project: required_field(json, path, "project"),
    records,
    fault,
    findings: required_list(json, path, "findings"),
    copies: required_list(json, path, "copies"),
    repairs: optional_list(json, path, "repairs"),
    last_auto_repair: optional_field(json, path, "last_auto_repair"),
  }
}

///|
/// Reply from `check_ledger_records`.
#derive(Eq, Debug)
pub(all) enum LedgerCheckReply {
  Ready(check~ : WireLedgerCheck)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerCheckReply with fn to_json(self) {
  match self {
    Ready(check~) =>
      union_variant("Ready", Json::object({ "check": check.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerCheckReply with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Ready" => Ready(check=required_field(payload, at, "check"))
    "Refused" =>
      Refused(
        code=required_field(payload, at, "code"),
        reason=required_field(payload, at, "reason"),
      )
    other => raise at.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Reads all private ledger files of a project and gives each problem. It
/// changes no file.
pub let check_ledger_records : @proton_contract.Command[
  ProjectId,
  LedgerCheckReply,
] = @proton_contract.command("check_ledger_records")

///|
/// Emitted when a project's private ledger check result changes after an
/// automatic check or repair, a confirmed repair, or an undo.
pub let ledger_check_changed : @proton_contract.Event[WireLedgerCheck] = @proton_contract.event(
  "ledger_check_changed",
)

///|
pub extend LedgerProblem with Eq::{equal, not_equal}

///|
pub extend LedgerProblem with ToJson::{to_json}

///|
pub extend LedgerRepairChoice with Eq::{equal, not_equal}

///|
pub extend LedgerRepairChoice with ToJson::{to_json}

///|
pub extend WireLedgerStream with ToJson::{to_json}

///|
pub extend WireLedgerPositions with ToJson::{to_json}

///|
pub extend WireLedgerFinding with ToJson::{to_json}

///|
pub extend WireLedgerCopy with ToJson::{to_json}

///|
pub extend WireLedgerRepairSummary with ToJson::{to_json}

///|
pub extend WireLedgerCheck with ToJson::{to_json}

///|
pub extend LedgerCheckReply with ToJson::{to_json}
