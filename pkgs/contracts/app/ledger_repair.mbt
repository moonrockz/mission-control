// Wire DTOs, JSON codecs, and server commands for previewing, confirming, and
// undoing private workflow ledger repairs (`repair-ledger-records` Task 3.6,
// CLI-1, SAFE-1, RPR-1..4).
//
// All discriminated unions use constructor-wrapper JSON encoding:
// `{"ConstructorName": payload}` for payload variants and `"ConstructorName"`
// for payload-free variants, with no `"kind"` or `"type"` discriminator field.

///|
/// Identifies one finding target for a per-item user choice in a repair plan.
#derive(Eq, Debug)
pub(all) enum WireRepairTarget {
  StreamLine(file~ : String, line~ : Int32)
  MissingPosition(file~ : String, position~ : WireStreamPosition)
  LedgerFile(file~ : String)
}

///|
pub impl ToJson for WireRepairTarget with fn to_json(self) {
  match self {
    StreamLine(file~, line~) =>
      union_variant(
        "StreamLine",
        Json::object({
          "file": Json::string(file),
          "line": ToJson::to_json(line),
        }),
      )
    MissingPosition(file~, position~) =>
      union_variant(
        "MissingPosition",
        Json::object({
          "file": Json::string(file),
          "position": position.to_json(),
        }),
      )
    LedgerFile(file~) =>
      union_variant("LedgerFile", Json::object({ "file": Json::string(file) }))
  }
}

///|
pub impl @json.FromJson for WireRepairTarget with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "StreamLine" => {
      let file : String = required_field(payload, at, "file")
      let line : Int32 = required_field(payload, at, "line")
      guard !file.is_empty() else {
        raise at.add_key("file").error("file must not be empty")
      }
      guard line >= 1 else {
        raise at.add_key("line").error("line must be at least 1")
      }
      StreamLine(file~, line~)
    }
    "MissingPosition" => {
      let file : String = required_field(payload, at, "file")
      let position : WireStreamPosition = required_field(
        payload, at, "position",
      )
      guard !file.is_empty() else {
        raise at.add_key("file").error("file must not be empty")
      }
      guard position.to_int64() >= 1L else {
        raise at.add_key("position").error("position must be at least 1")
      }
      MissingPosition(file~, position~)
    }
    "LedgerFile" => {
      let file : String = required_field(payload, at, "file")
      guard !file.is_empty() else {
        raise at.add_key("file").error("file must not be empty")
      }
      LedgerFile(file~)
    }
    other =>
      raise at.error(
        "\"\{other}\" is not StreamLine, MissingPosition, or LedgerFile",
      )
  }
}

///|
/// Concrete action selected for one finding target.
#derive(Eq, Debug)
pub(all) enum WireRepairDecision {
  Restore
  SetAside(reason~ : WireRationale)
  SetDiscoveryAside(reason~ : WireRationale)
  KeepLine(line~ : Int32)
  RemoveLine
  CorrectLine
  Rebuild
  LeaveUnchanged
}

///|
pub impl ToJson for WireRepairDecision with fn to_json(self) {
  match self {
    Restore => Json::string("Restore")
    SetAside(reason~) =>
      union_variant("SetAside", Json::object({ "reason": reason.to_json() }))
    SetDiscoveryAside(reason~) =>
      union_variant(
        "SetDiscoveryAside",
        Json::object({ "reason": reason.to_json() }),
      )
    KeepLine(line~) =>
      union_variant("KeepLine", Json::object({ "line": ToJson::to_json(line) }))
    RemoveLine => Json::string("RemoveLine")
    CorrectLine => Json::string("CorrectLine")
    Rebuild => Json::string("Rebuild")
    LeaveUnchanged => Json::string("LeaveUnchanged")
  }
}

///|
pub impl @json.FromJson for WireRepairDecision with fn from_json(json, path) {
  match json {
    String("Restore") => Restore
    String("RemoveLine") => RemoveLine
    String("CorrectLine") => CorrectLine
    String("Rebuild") => Rebuild
    String("LeaveUnchanged") => LeaveUnchanged
    String(other) =>
      raise path.error("\"\{other}\" is not a valid repair decision")
    _ => {
      let (name, payload) = expect_union_object(json, path)
      let at = path.add_key(name)
      match name {
        "SetAside" => SetAside(reason=required_field(payload, at, "reason"))
        "SetDiscoveryAside" =>
          SetDiscoveryAside(reason=required_field(payload, at, "reason"))
        "KeepLine" => {
          let line : Int32 = required_field(payload, at, "line")
          guard line >= 1 else {
            raise at.add_key("line").error("line must be at least 1")
          }
          KeepLine(line~)
        }
        other => raise at.error("\"\{other}\" is not a valid repair decision")
      }
    }
  }
}

///|
/// User override for one finding target passed to preview and confirm.
#derive(Eq, Debug)
pub(all) struct WireRepairSelection {
  target : WireRepairTarget
  decision : WireRepairDecision
  /// Must be `true` when explicitly treating a `PossiblyNewer` finding as
  /// damaged (`RPR-1`).
  treat_newer_as_damaged : Bool
}

///|
pub impl ToJson for WireRepairSelection with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("target", self.target.to_json()),
    ("decision", self.decision.to_json()),
  ])
  if self.treat_newer_as_damaged {
    obj["treat_newer_as_damaged"] = Json::boolean(true)
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireRepairSelection with fn from_json(json, path) {
  let treat : Bool? = optional_field(json, path, "treat_newer_as_damaged")
  {
    target: required_field(json, path, "target"),
    decision: required_field(json, path, "decision"),
    treat_newer_as_damaged: treat.unwrap_or(false),
  }
}

///|
/// One option offered for a finding in a repair preview.
#derive(Eq, Debug)
pub(all) enum WireRepairOption {
  RestoreOption(
    fact_id~ : WireFactId,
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
pub impl ToJson for WireRepairOption with fn to_json(self) {
  match self {
    RestoreOption(fact_id~, missing_values~, lossless~) =>
      union_variant(
        "RestoreOption",
        Json::object({
          "fact_id": fact_id.to_json(),
          "missing_values": ToJson::to_json(missing_values),
          "lossless": Json::boolean(lossless),
        }),
      )
    SetAsideOption => Json::string("SetAsideOption")
    SetDiscoveryAsideOption(good_records_lost~) =>
      union_variant(
        "SetDiscoveryAsideOption",
        Json::object({ "good_records_lost": ToJson::to_json(good_records_lost) }),
      )
    KeepLineOption(line~, summary~) =>
      union_variant(
        "KeepLineOption",
        Json::object({
          "line": ToJson::to_json(line),
          "summary": Json::string(summary),
        }),
      )
    RemoveLineOption => Json::string("RemoveLineOption")
    CorrectLineOption => Json::string("CorrectLineOption")
    RebuildOption => Json::string("RebuildOption")
    LeaveUnchangedOption => Json::string("LeaveUnchangedOption")
  }
}

///|
pub impl @json.FromJson for WireRepairOption with fn from_json(json, path) {
  match json {
    String("SetAsideOption") => SetAsideOption
    String("RemoveLineOption") => RemoveLineOption
    String("CorrectLineOption") => CorrectLineOption
    String("RebuildOption") => RebuildOption
    String("LeaveUnchangedOption") => LeaveUnchangedOption
    String(other) =>
      raise path.error("\"\{other}\" is not a valid repair option")
    _ => {
      let (name, payload) = expect_union_object(json, path)
      let at = path.add_key(name)
      match name {
        "RestoreOption" =>
          RestoreOption(
            fact_id=required_field(payload, at, "fact_id"),
            missing_values=required_list(payload, at, "missing_values"),
            lossless=required_field(payload, at, "lossless"),
          )
        "SetDiscoveryAsideOption" => {
          let good_records_lost : Int32 = required_field(
            payload, at, "good_records_lost",
          )
          guard good_records_lost >= 0 else {
            raise at
              .add_key("good_records_lost")
              .error("good_records_lost must not be negative")
          }
          SetDiscoveryAsideOption(good_records_lost~)
        }
        "KeepLineOption" => {
          let line : Int32 = required_field(payload, at, "line")
          guard line >= 1 else {
            raise at.add_key("line").error("line must be at least 1")
          }
          KeepLineOption(line~, summary=required_field(payload, at, "summary"))
        }
        other => raise at.error("\"\{other}\" is not a valid repair option")
      }
    }
  }
}

///|
/// One finding paired with its available options, selected decision, and
/// caveats in a repair preview.
#derive(Eq, Debug)
pub(all) struct WirePlannedRepairItem {
  target : WireRepairTarget
  finding : WireLedgerFinding
  available_options : ReadOnlyArray[WireRepairOption]
  selected : WireRepairDecision
  needs_explicit_choice : Bool
  notes : ReadOnlyArray[String]
}

///|
pub impl ToJson for WirePlannedRepairItem with fn to_json(self) {
  Json::object({
    "target": self.target.to_json(),
    "finding": self.finding.to_json(),
    "available_options": ToJson::to_json(self.available_options),
    "selected": self.selected.to_json(),
    "needs_explicit_choice": Json::boolean(self.needs_explicit_choice),
    "notes": ToJson::to_json(self.notes),
  })
}

///|
pub impl @json.FromJson for WirePlannedRepairItem with fn from_json(json, path) {
  {
    target: required_field(json, path, "target"),
    finding: required_field(json, path, "finding"),
    available_options: required_list(json, path, "available_options"),
    selected: required_field(json, path, "selected"),
    needs_explicit_choice: required_field(json, path, "needs_explicit_choice"),
    notes: required_list(json, path, "notes"),
  }
}

///|
/// Post-repair state of one discovery shown in a repair preview.
#derive(Eq, Debug)
pub(all) struct WireDiscoveryRepairState {
  discovery_id : WireDiscoveryId
  title : WireDiscoveryTitle
  lifecycle : WireDiscoveryLifecycle
  revision_count : Int32
  latest_revision : WireRevisionNumber?
  handoff_count : Int32
  set_aside_marker_count : Int32
}

///|
pub impl ToJson for WireDiscoveryRepairState with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("discovery_id", self.discovery_id.to_json()),
    ("title", self.title.to_json()),
    ("lifecycle", self.lifecycle.to_json()),
    ("revision_count", ToJson::to_json(self.revision_count)),
    ("handoff_count", ToJson::to_json(self.handoff_count)),
    ("set_aside_marker_count", ToJson::to_json(self.set_aside_marker_count)),
  ])
  if self.latest_revision is Some(rev) {
    obj["latest_revision"] = rev.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireDiscoveryRepairState with fn from_json(
  json,
  path,
) {
  let revision_count : Int32 = required_field(json, path, "revision_count")
  let handoff_count : Int32 = required_field(json, path, "handoff_count")
  let set_aside_marker_count : Int32 = required_field(
    json, path, "set_aside_marker_count",
  )
  guard revision_count >= 0 && handoff_count >= 0 && set_aside_marker_count >= 0 else {
    raise path.error("discovery repair state counts must not be negative")
  }
  {
    discovery_id: required_field(json, path, "discovery_id"),
    title: required_field(json, path, "title"),
    lifecycle: required_field(json, path, "lifecycle"),
    revision_count,
    latest_revision: optional_field(json, path, "latest_revision"),
    handoff_count,
    set_aside_marker_count,
  }
}

///|
/// Post-repair recorded outcome shown in a repair preview (`RPR-3`).
#derive(Eq, Debug)
pub(all) struct WireRepairOutcomePreview {
  subject : WireLedgerEntityRef
  status : WireGoalOutcomeStatus
  recorded_at : UnixMillis
}

///|
pub impl ToJson for WireRepairOutcomePreview with fn to_json(self) {
  Json::object({
    "subject": self.subject.to_json(),
    "status": self.status.to_json(),
    "recorded_at": self.recorded_at.to_json(),
  })
}

///|
pub impl @json.FromJson for WireRepairOutcomePreview with fn from_json(
  json,
  path,
) {
  {
    subject: required_field(json, path, "subject"),
    status: required_field(json, path, "status"),
    recorded_at: required_field(json, path, "recorded_at"),
  }
}

///|
/// One discovery that will be set aside as a whole unit because its first
/// record (containing its title) is lost (`RPR-3`).
#derive(Eq, Debug)
pub(all) struct WireSetAsideDiscoveryPreview {
  discovery_id : WireDiscoveryId
  good_records_lost : Int32
}

///|
pub impl ToJson for WireSetAsideDiscoveryPreview with fn to_json(self) {
  Json::object({
    "discovery_id": self.discovery_id.to_json(),
    "good_records_lost": ToJson::to_json(self.good_records_lost),
  })
}

///|
pub impl @json.FromJson for WireSetAsideDiscoveryPreview with fn from_json(
  json,
  path,
) {
  let good_records_lost : Int32 = required_field(
    json, path, "good_records_lost",
  )
  guard good_records_lost >= 0 else {
    raise path
      .add_key("good_records_lost")
      .error("good_records_lost must not be negative")
  }
  {
    discovery_id: required_field(json, path, "discovery_id"),
    good_records_lost,
  }
}

///|
/// Projected state of the project after applying a planned repair (`RPR-3`).
#derive(Eq, Debug)
pub(all) struct WireRepairResultPreview {
  active_links : ReadOnlyArray[WireLedgerLinkRecord]
  links_may_count_again : Bool
  outcomes : ReadOnlyArray[WireRepairOutcomePreview]
  discoveries : ReadOnlyArray[WireDiscoveryRepairState]
  set_aside_discoveries : ReadOnlyArray[WireSetAsideDiscoveryPreview]
  records_restored : Int32
  records_set_aside : Int32
  writes_markers : Bool
  warnings : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireRepairResultPreview with fn to_json(self) {
  Json::object({
    "active_links": ToJson::to_json(self.active_links),
    "links_may_count_again": Json::boolean(self.links_may_count_again),
    "outcomes": ToJson::to_json(self.outcomes),
    "discoveries": ToJson::to_json(self.discoveries),
    "set_aside_discoveries": ToJson::to_json(self.set_aside_discoveries),
    "records_restored": ToJson::to_json(self.records_restored),
    "records_set_aside": ToJson::to_json(self.records_set_aside),
    "writes_markers": Json::boolean(self.writes_markers),
    "warnings": ToJson::to_json(self.warnings),
  })
}

///|
pub impl @json.FromJson for WireRepairResultPreview with fn from_json(
  json,
  path,
) {
  let records_restored : Int32 = required_field(json, path, "records_restored")
  let records_set_aside : Int32 = required_field(
    json, path, "records_set_aside",
  )
  guard records_restored >= 0 && records_set_aside >= 0 else {
    raise path.error("repair result counts must not be negative")
  }
  {
    active_links: required_list(json, path, "active_links"),
    links_may_count_again: required_field(json, path, "links_may_count_again"),
    outcomes: required_list(json, path, "outcomes"),
    discoveries: required_list(json, path, "discoveries"),
    set_aside_discoveries: required_list(json, path, "set_aside_discoveries"),
    records_restored,
    records_set_aside,
    writes_markers: required_field(json, path, "writes_markers"),
    warnings: required_list(json, path, "warnings"),
  }
}

///|
/// Complete preview returned by `preview_ledger_repair` (`SAFE-1`, `CLI-1`).
#derive(Eq, Debug)
pub(all) struct WireLedgerRepairPreview {
  project : ProjectId
  recorded_as : WireProducerRef
  preview_digest : WirePreviewDigest
  can_confirm : Bool
  check_before : WireLedgerCheck
  check_after : WireLedgerCheck
  items : ReadOnlyArray[WirePlannedRepairItem]
  files_changed : ReadOnlyArray[String]
  result : WireRepairResultPreview
  blockers : ReadOnlyArray[String]
}

///|
pub impl ToJson for WireLedgerRepairPreview with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "recorded_as": self.recorded_as.to_json(),
    "preview_digest": self.preview_digest.to_json(),
    "can_confirm": Json::boolean(self.can_confirm),
    "check_before": self.check_before.to_json(),
    "check_after": self.check_after.to_json(),
    "items": ToJson::to_json(self.items),
    "files_changed": ToJson::to_json(self.files_changed),
    "result": self.result.to_json(),
    "blockers": ToJson::to_json(self.blockers),
  })
}

///|
pub impl @json.FromJson for WireLedgerRepairPreview with fn from_json(
  json,
  path,
) {
  let fallback_producer = WireProducerRef("human:local") catch {
    _ => abort("human:local is a valid WireProducerRef")
  }
  {
    project: required_field(json, path, "project"),
    recorded_as: optional_field(json, path, "recorded_as").unwrap_or(
      fallback_producer,
    ),
    preview_digest: required_field(json, path, "preview_digest"),
    can_confirm: required_field(json, path, "can_confirm"),
    check_before: required_field(json, path, "check_before"),
    check_after: required_field(json, path, "check_after"),
    items: required_list(json, path, "items"),
    files_changed: required_list(json, path, "files_changed"),
    result: required_field(json, path, "result"),
    blockers: required_list(json, path, "blockers"),
  }
}

///|
/// Result of a confirmed ledger repair (`SAFE-1`, `CLI-1`).
#derive(Eq, Debug)
pub(all) struct WireLedgerRepairConfirmed {
  project : ProjectId
  repair : WireLedgerRepairSummary
  preview_digest : WirePreviewDigest
  check_after : WireLedgerCheck
}

///|
pub impl ToJson for WireLedgerRepairConfirmed with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "repair": self.repair.to_json(),
    "preview_digest": self.preview_digest.to_json(),
    "check_after": self.check_after.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLedgerRepairConfirmed with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    repair: required_field(json, path, "repair"),
    preview_digest: required_field(json, path, "preview_digest"),
    check_after: required_field(json, path, "check_after"),
  }
}

///|
/// Result of undoing a confirmed ledger repair (`SAFE-1`, `CLI-1`).
#derive(Eq, Debug)
pub(all) struct WireLedgerRepairUndone {
  project : ProjectId
  repair_id : WireRepairId
  producer : WireProducerRef
  undone_at : UnixMillis
  check_after : WireLedgerCheck
}

///|
pub impl ToJson for WireLedgerRepairUndone with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "repair_id": self.repair_id.to_json(),
    "producer": self.producer.to_json(),
    "undone_at": self.undone_at.to_json(),
    "check_after": self.check_after.to_json(),
  })
}

///|
pub impl @json.FromJson for WireLedgerRepairUndone with fn from_json(json, path) {
  {
    project: required_field(json, path, "project"),
    repair_id: required_field(json, path, "repair_id"),
    producer: required_field(json, path, "producer"),
    undone_at: required_field(json, path, "undone_at"),
    check_after: required_field(json, path, "check_after"),
  }
}

///|
/// Request for `preview_ledger_repair`.
#derive(Eq, Debug)
pub(all) struct PreviewLedgerRepairRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  choices : ReadOnlyArray[WireRepairSelection]
  /// When absent, the server resolves the person of the machine (`ledger_person`).
  producer : WireProducerRef?
  default_reason : WireRationale?
}

///|
pub impl ToJson for PreviewLedgerRepairRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("choices", ToJson::to_json(self.choices)),
  ])
  if self.producer is Some(p) {
    obj["producer"] = p.to_json()
  }
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.default_reason is Some(r) {
    obj["default_reason"] = r.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for PreviewLedgerRepairRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    choices: optional_list(json, path, "choices"),
    producer: optional_field(json, path, "producer"),
    default_reason: optional_field(json, path, "default_reason"),
  }
}

///|
/// Reply from `preview_ledger_repair`.
#derive(Eq, Debug)
pub(all) enum LedgerRepairPreviewReply {
  Ready(preview~ : WireLedgerRepairPreview)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerRepairPreviewReply with fn to_json(self) {
  match self {
    Ready(preview~) =>
      union_variant("Ready", Json::object({ "preview": preview.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerRepairPreviewReply with fn from_json(
  json,
  path,
) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Ready" => Ready(preview=required_field(payload, at, "preview"))
    "Refused" =>
      Refused(
        code=required_field(payload, at, "code"),
        reason=required_field(payload, at, "reason"),
      )
    other => raise at.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// Request for `confirm_ledger_repair`.
#derive(Eq, Debug)
pub(all) struct ConfirmLedgerRepairRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  choices : ReadOnlyArray[WireRepairSelection]
  expected_digest : WirePreviewDigest
  /// When absent, the server resolves the person of the machine (`ledger_person`).
  producer : WireProducerRef?
  default_reason : WireRationale?
}

///|
pub impl ToJson for ConfirmLedgerRepairRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("choices", ToJson::to_json(self.choices)),
    ("expected_digest", self.expected_digest.to_json()),
  ])
  if self.producer is Some(p) {
    obj["producer"] = p.to_json()
  }
  if self.workspace is Some(ws) {
    obj["workspace"] = ws.to_json()
  }
  if self.default_reason is Some(r) {
    obj["default_reason"] = r.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for ConfirmLedgerRepairRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    choices: optional_list(json, path, "choices"),
    expected_digest: required_field(json, path, "expected_digest"),
    producer: optional_field(json, path, "producer"),
    default_reason: optional_field(json, path, "default_reason"),
  }
}

///|
/// Reply from `confirm_ledger_repair`.
#derive(Eq, Debug)
pub(all) enum LedgerRepairConfirmReply {
  Repaired(confirmed~ : WireLedgerRepairConfirmed)
  DigestMismatch(fresh_preview~ : WireLedgerRepairPreview)
  Blocked(
    reasons~ : ReadOnlyArray[String],
    fresh_preview~ : WireLedgerRepairPreview,
  )
  NothingToRepair(fresh_preview~ : WireLedgerRepairPreview)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerRepairConfirmReply with fn to_json(self) {
  match self {
    Repaired(confirmed~) =>
      union_variant(
        "Repaired",
        Json::object({ "confirmed": confirmed.to_json() }),
      )
    DigestMismatch(fresh_preview~) =>
      union_variant(
        "DigestMismatch",
        Json::object({ "fresh_preview": fresh_preview.to_json() }),
      )
    Blocked(reasons~, fresh_preview~) =>
      union_variant(
        "Blocked",
        Json::object({
          "reasons": ToJson::to_json(reasons),
          "fresh_preview": fresh_preview.to_json(),
        }),
      )
    NothingToRepair(fresh_preview~) =>
      union_variant(
        "NothingToRepair",
        Json::object({ "fresh_preview": fresh_preview.to_json() }),
      )
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerRepairConfirmReply with fn from_json(
  json,
  path,
) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Repaired" => Repaired(confirmed=required_field(payload, at, "confirmed"))
    "DigestMismatch" =>
      DigestMismatch(fresh_preview=required_field(payload, at, "fresh_preview"))
    "Blocked" =>
      Blocked(
        reasons=required_list(payload, at, "reasons"),
        fresh_preview=required_field(payload, at, "fresh_preview"),
      )
    "NothingToRepair" =>
      NothingToRepair(
        fresh_preview=required_field(payload, at, "fresh_preview"),
      )
    "Refused" =>
      Refused(
        code=required_field(payload, at, "code"),
        reason=required_field(payload, at, "reason"),
      )
    other =>
      raise at.error(
        "\"\{other}\" is not Repaired, DigestMismatch, Blocked, NothingToRepair, or Refused",
      )
  }
}

///|
/// Request for `undo_ledger_repair`.
#derive(Eq, Debug)
pub(all) struct UndoLedgerRepairRequest {
  project : ProjectId
  repair_id : WireRepairId
  /// When absent, the server resolves the person of the machine (`ledger_person`).
  producer : WireProducerRef?
}

///|
pub impl ToJson for UndoLedgerRepairRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("repair_id", self.repair_id.to_json()),
  ])
  if self.producer is Some(p) {
    obj["producer"] = p.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for UndoLedgerRepairRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    repair_id: required_field(json, path, "repair_id"),
    producer: optional_field(json, path, "producer"),
  }
}

///|
/// Reply from `undo_ledger_repair`.
#derive(Eq, Debug)
pub(all) enum LedgerRepairUndoReply {
  Undone(undone~ : WireLedgerRepairUndone)
  Refused(code~ : WireLedgerRefusalCode, reason~ : String)
}

///|
pub impl ToJson for LedgerRepairUndoReply with fn to_json(self) {
  match self {
    Undone(undone~) =>
      union_variant("Undone", Json::object({ "undone": undone.to_json() }))
    Refused(code~, reason~) =>
      union_variant(
        "Refused",
        Json::object({ "code": code.to_json(), "reason": Json::string(reason) }),
      )
  }
}

///|
pub impl @json.FromJson for LedgerRepairUndoReply with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Undone" => Undone(undone=required_field(payload, at, "undone"))
    "Refused" =>
      Refused(
        code=required_field(payload, at, "code"),
        reason=required_field(payload, at, "reason"),
      )
    other => raise at.error("\"\{other}\" is not Undone or Refused")
  }
}

///|
/// Previews a private workflow ledger repair and returns its confirmation
/// digest without modifying any file.
pub let preview_ledger_repair : @proton_contract.Command[
  PreviewLedgerRepairRequest,
  LedgerRepairPreviewReply,
] = @proton_contract.command("preview_ledger_repair")

///|
/// Executes a digest-bound private workflow ledger repair under project and
/// exclusive store locks, saving immutable copies before editing any file.
pub let confirm_ledger_repair : @proton_contract.Command[
  ConfirmLedgerRepairRequest,
  LedgerRepairConfirmReply,
] = @proton_contract.command("confirm_ledger_repair")

///|
/// Undoes a previously confirmed private workflow ledger repair when every
/// affected file still matches its recorded pre- or post-repair digest.
pub let undo_ledger_repair : @proton_contract.Command[
  UndoLedgerRepairRequest,
  LedgerRepairUndoReply,
] = @proton_contract.command("undo_ledger_repair")

///|
pub extend WireRepairTarget with Eq::{equal, not_equal}

///|
pub extend WireRepairTarget with ToJson::{to_json}

///|
pub extend WireRepairDecision with Eq::{equal, not_equal}

///|
pub extend WireRepairDecision with ToJson::{to_json}

///|
pub extend WireRepairSelection with Eq::{equal, not_equal}

///|
pub extend WireRepairSelection with ToJson::{to_json}

///|
pub extend WireRepairOption with Eq::{equal, not_equal}

///|
pub extend WireRepairOption with ToJson::{to_json}

///|
pub extend WirePlannedRepairItem with Eq::{equal, not_equal}

///|
pub extend WirePlannedRepairItem with ToJson::{to_json}

///|
pub extend WireDiscoveryRepairState with Eq::{equal, not_equal}

///|
pub extend WireDiscoveryRepairState with ToJson::{to_json}

///|
pub extend WireRepairOutcomePreview with Eq::{equal, not_equal}

///|
pub extend WireRepairOutcomePreview with ToJson::{to_json}

///|
pub extend WireSetAsideDiscoveryPreview with Eq::{equal, not_equal}

///|
pub extend WireSetAsideDiscoveryPreview with ToJson::{to_json}

///|
pub extend WireRepairResultPreview with Eq::{equal, not_equal}

///|
pub extend WireRepairResultPreview with ToJson::{to_json}

///|
pub extend WireLedgerRepairPreview with Eq::{equal, not_equal}

///|
pub extend WireLedgerRepairPreview with ToJson::{to_json}

///|
pub extend WireLedgerRepairConfirmed with Eq::{equal, not_equal}

///|
pub extend WireLedgerRepairConfirmed with ToJson::{to_json}

///|
pub extend WireLedgerRepairUndone with Eq::{equal, not_equal}

///|
pub extend WireLedgerRepairUndone with ToJson::{to_json}

///|
pub extend PreviewLedgerRepairRequest with Eq::{equal, not_equal}

///|
pub extend PreviewLedgerRepairRequest with ToJson::{to_json}

///|
pub extend LedgerRepairPreviewReply with Eq::{equal, not_equal}

///|
pub extend LedgerRepairPreviewReply with ToJson::{to_json}

///|
pub extend ConfirmLedgerRepairRequest with Eq::{equal, not_equal}

///|
pub extend ConfirmLedgerRepairRequest with ToJson::{to_json}

///|
pub extend LedgerRepairConfirmReply with Eq::{equal, not_equal}

///|
pub extend LedgerRepairConfirmReply with ToJson::{to_json}

///|
pub extend UndoLedgerRepairRequest with Eq::{equal, not_equal}

///|
pub extend UndoLedgerRepairRequest with ToJson::{to_json}

///|
pub extend LedgerRepairUndoReply with Eq::{equal, not_equal}

///|
pub extend LedgerRepairUndoReply with ToJson::{to_json}
