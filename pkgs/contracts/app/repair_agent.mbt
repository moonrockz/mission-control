// Wire contracts for the read-only `repair-records` agent action
// (`repair-ledger-records`, design AGT-1, Tasks 5.1 & 5.2).
//
// The composer fetches the editable damaged-record text through
// `prepare_repair_records_prompt` so the user can inspect and redact any local
// machine path before selecting `Send`. Every suggestion is validated by the
// server against ledger rules, and accepting one appends a new record at the
// end of the links stream with the user's name, current timestamp, and a
// rationale naming both the damaged record and the agent.

///|
/// Request for `prepare_repair_records_prompt`.
#derive(Eq, Debug)
pub(all) struct PrepareRepairRecordsPromptRequest {
  project : ProjectId
  workspace : WorkspaceRef?
}

///|
pub impl ToJson for PrepareRepairRecordsPromptRequest with fn to_json(self) {
  let fields : Map[String, Json] = Map([("project", self.project.to_json())])
  if self.workspace is Some(ws) {
    fields["workspace"] = ws.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for PrepareRepairRecordsPromptRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
  }
}

///|
/// Editable draft shown in the Agent composer before `Send`.
#derive(Eq, Debug)
pub(all) struct RepairRecordsPromptDraft {
  project : ProjectId
  /// Resolved project workspace supplied by the server so the composer can
  /// bind even when opened from `Today` before client workspaces have loaded.
  workspace : WorkspaceRef?
  target_label : String
  /// Visible, editable prompt containing the readable damaged/set-aside text,
  /// surrounding records, and project work summary.
  prompt : String
  /// True when the private ledger currently still has unrepaired damage.
  ledger_damaged : Bool
}

///|
pub impl ToJson for RepairRecordsPromptDraft with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("target_label", Json::string(self.target_label)),
    ("prompt", Json::string(self.prompt)),
    ("ledger_damaged", Json::boolean(self.ledger_damaged)),
  ])
  if self.workspace is Some(ws) {
    fields["workspace"] = ws.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for RepairRecordsPromptDraft with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    target_label: required_field(json, path, "target_label"),
    prompt: required_field(json, path, "prompt"),
    ledger_damaged: required_field(json, path, "ledger_damaged"),
  }
}

///|
/// Reply from `prepare_repair_records_prompt`.
#derive(Eq, Debug)
pub(all) enum PrepareRepairRecordsPromptReply {
  Ready(draft~ : RepairRecordsPromptDraft)
  Refused(reason~ : String)
}

///|
pub impl ToJson for PrepareRepairRecordsPromptReply with fn to_json(self) {
  match self {
    Ready(draft~) =>
      union_variant("Ready", Json::object({ "draft": draft.to_json() }))
    Refused(reason~) =>
      union_variant("Refused", Json::object({ "reason": Json::string(reason) }))
  }
}

///|
pub impl @json.FromJson for PrepareRepairRecordsPromptReply with fn from_json(
  json,
  path,
) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Ready" => Ready(draft=required_field(payload, at, "draft"))
    "Refused" => Refused(reason=required_field(payload, at, "reason"))
    other => raise at.error("\"\{other}\" is not Ready or Refused")
  }
}

///|
/// One validated ledger record suggestion from the `repair-records` agent.
/// Never includes milestone outcomes/results (`LED-3`).
#derive(Eq, Debug)
pub(all) enum RepairLedgerSuggestion {
  RegisterEffort(
    effort_kind~ : WireEffortKind,
    title~ : WireDiscoveryTitle,
    damaged_record~ : String,
    reason~ : String,
  )
  AddLink(
    from_ref~ : WireLedgerEntityRef,
    to_ref~ : WireLedgerEntityRef,
    relation~ : WireLinkRelation,
    from_label~ : String,
    to_label~ : String,
    damaged_record~ : String,
    reason~ : String,
  )
  WithdrawLink(
    link_id~ : WireLinkId,
    link_summary~ : String,
    damaged_record~ : String,
    reason~ : String,
  )
}

///|
/// Short human-readable title for displaying this suggestion card.
pub fn RepairLedgerSuggestion::title_text(
  self : RepairLedgerSuggestion,
) -> String {
  match self {
    RegisterEffort(effort_kind~, title~, ..) =>
      "Register \{effort_kind.label()}: \{title.to_string()}"
    AddLink(from_label~, to_label~, relation~, ..) =>
      "Link \{from_label} (\{relation.label()}) → \{to_label}"
    WithdrawLink(link_id~, link_summary~, ..) =>
      if link_summary.is_empty() {
        "Withdraw link \{link_id.to_string()}"
      } else {
        "Withdraw link \{link_id.to_string()}: \{link_summary}"
      }
  }
}

///|
/// Damaged record label referenced by this suggestion.
pub fn RepairLedgerSuggestion::damaged_record_text(
  self : RepairLedgerSuggestion,
) -> String {
  match self {
    RegisterEffort(damaged_record~, ..)
    | AddLink(damaged_record~, ..)
    | WithdrawLink(damaged_record~, ..) => damaged_record
  }
}

///|
/// Agent's explanation for this suggestion.
pub fn RepairLedgerSuggestion::reason_text(
  self : RepairLedgerSuggestion,
) -> String {
  match self {
    RegisterEffort(reason~, ..)
    | AddLink(reason~, ..)
    | WithdrawLink(reason~, ..) => reason
  }
}

///|
pub impl ToJson for RepairLedgerSuggestion with fn to_json(self) {
  match self {
    RegisterEffort(effort_kind~, title~, damaged_record~, reason~) =>
      union_variant(
        "RegisterEffort",
        Json::object({
          "effort_kind": effort_kind.to_json(),
          "title": title.to_json(),
          "damaged_record": Json::string(damaged_record),
          "reason": Json::string(reason),
        }),
      )
    AddLink(
      from_ref~,
      to_ref~,
      relation~,
      from_label~,
      to_label~,
      damaged_record~,
      reason~,
    ) =>
      union_variant(
        "AddLink",
        Json::object({
          "from_ref": from_ref.to_json(),
          "to_ref": to_ref.to_json(),
          "relation": relation.to_json(),
          "from_label": Json::string(from_label),
          "to_label": Json::string(to_label),
          "damaged_record": Json::string(damaged_record),
          "reason": Json::string(reason),
        }),
      )
    WithdrawLink(link_id~, link_summary~, damaged_record~, reason~) =>
      union_variant(
        "WithdrawLink",
        Json::object({
          "link_id": link_id.to_json(),
          "link_summary": Json::string(link_summary),
          "damaged_record": Json::string(damaged_record),
          "reason": Json::string(reason),
        }),
      )
  }
}

///|
pub impl @json.FromJson for RepairLedgerSuggestion with fn from_json(json, path) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "RegisterEffort" =>
      RegisterEffort(
        effort_kind=required_field(payload, at, "effort_kind"),
        title=required_field(payload, at, "title"),
        damaged_record=required_field(payload, at, "damaged_record"),
        reason=required_field(payload, at, "reason"),
      )
    "AddLink" =>
      AddLink(
        from_ref=required_field(payload, at, "from_ref"),
        to_ref=required_field(payload, at, "to_ref"),
        relation=required_field(payload, at, "relation"),
        from_label=required_field(payload, at, "from_label"),
        to_label=required_field(payload, at, "to_label"),
        damaged_record=required_field(payload, at, "damaged_record"),
        reason=required_field(payload, at, "reason"),
      )
    "WithdrawLink" =>
      WithdrawLink(
        link_id=required_field(payload, at, "link_id"),
        link_summary=required_field(payload, at, "link_summary"),
        damaged_record=required_field(payload, at, "damaged_record"),
        reason=required_field(payload, at, "reason"),
      )
    other =>
      raise at.error(
        "\"\{other}\" is not RegisterEffort, AddLink, or WithdrawLink",
      )
  }
}

///|
/// Structured output of one completed turn of the `repair-records` action.
#derive(Eq, Debug)
pub(all) struct RepairRecordsSuggestions {
  project : ProjectId
  /// True when the ledger still had unrepaired damage at the time of the turn.
  ledger_damaged : Bool
  /// Display name or provider id of the agent that produced the suggestions.
  agent_name : String
  suggestions : ReadOnlyArray[RepairLedgerSuggestion]
  /// Number of suggestions removed by server-side ledger rule checks.
  removed : Int32
  /// True when a fenced suggestion block could not be parsed as JSON.
  unreadable : Bool
}

///|
pub impl ToJson for RepairRecordsSuggestions with fn to_json(self) {
  Json::object({
    "project": self.project.to_json(),
    "ledger_damaged": Json::boolean(self.ledger_damaged),
    "agent_name": Json::string(self.agent_name),
    "suggestions": ToJson::to_json(self.suggestions),
    "removed": ToJson::to_json(self.removed),
    "unreadable": Json::boolean(self.unreadable),
  })
}

///|
pub impl @json.FromJson for RepairRecordsSuggestions with fn from_json(
  json,
  path,
) {
  let suggestions : Array[RepairLedgerSuggestion] = required_field(
    json, path, "suggestions",
  )
  {
    project: required_field(json, path, "project"),
    ledger_damaged: required_field(json, path, "ledger_damaged"),
    agent_name: required_field(json, path, "agent_name"),
    suggestions: ReadOnlyArray::from_array(suggestions),
    removed: required_non_negative_int32(json, path, "removed"),
    unreadable: required_field(json, path, "unreadable"),
  }
}

///|
/// Request for `apply_repair_suggestion`. References one server-validated
/// suggestion produced in a `repair-records` agent turn so the server derives
/// the suggestion and agent name from its own persisted turn state rather than
/// trusting caller-supplied fields.
#derive(Eq, Debug)
pub(all) struct ApplyRepairSuggestionRequest {
  project : ProjectId
  workspace : WorkspaceRef?
  session_id : String
  turn_id : String
  suggestion_index : Int32
}

///|
pub impl ToJson for ApplyRepairSuggestionRequest with fn to_json(self) {
  let fields : Map[String, Json] = Map([
    ("project", self.project.to_json()),
    ("session_id", Json::string(self.session_id)),
    ("turn_id", Json::string(self.turn_id)),
    ("suggestion_index", ToJson::to_json(self.suggestion_index)),
  ])
  if self.workspace is Some(ws) {
    fields["workspace"] = ws.to_json()
  }
  Json::object(fields)
}

///|
pub impl @json.FromJson for ApplyRepairSuggestionRequest with fn from_json(
  json,
  path,
) {
  {
    project: required_field(json, path, "project"),
    workspace: optional_field(json, path, "workspace"),
    session_id: required_field(json, path, "session_id"),
    turn_id: required_field(json, path, "turn_id"),
    suggestion_index: required_non_negative_int32(
      json, path, "suggestion_index",
    ),
  }
}

///|
/// Reply from `apply_repair_suggestion`.
#derive(Eq, Debug)
pub(all) enum ApplyRepairSuggestionReply {
  Applied(summary~ : String)
  Refused(reason~ : String)
}

///|
pub impl ToJson for ApplyRepairSuggestionReply with fn to_json(self) {
  match self {
    Applied(summary~) =>
      union_variant(
        "Applied",
        Json::object({ "summary": Json::string(summary) }),
      )
    Refused(reason~) =>
      union_variant("Refused", Json::object({ "reason": Json::string(reason) }))
  }
}

///|
pub impl @json.FromJson for ApplyRepairSuggestionReply with fn from_json(
  json,
  path,
) {
  let (name, payload) = expect_union_object(json, path)
  let at = path.add_key(name)
  match name {
    "Applied" => Applied(summary=required_field(payload, at, "summary"))
    "Refused" => Refused(reason=required_field(payload, at, "reason"))
    other => raise at.error("\"\{other}\" is not Applied or Refused")
  }
}

///|
/// Divides an answer of `repair-records` into the prose for the person and the
/// content of its ```` ```repair-suggestions ```` blocks. An unclosed block
/// runs to the end so streaming views can hide raw JSON while chunks arrive.
pub fn split_repair_answer(answer : String) -> (String, ReadOnlyArray[String]) {
  let text : Array[String] = []
  let blocks : Array[String] = []
  let mut block : Array[String]? = None
  for line in answer.split("\n") {
    let trimmed = line.trim()
    match block {
      Some(lines) =>
        if trimmed == "```" {
          blocks.push(lines.join("\n"))
          block = None
        } else {
          lines.push(line.to_owned())
        }
      None =>
        if trimmed == "```repair-suggestions" {
          block = Some([])
        } else {
          text.push(line.to_owned())
        }
    }
  }
  if block is Some(lines) {
    blocks.push(lines.join("\n"))
  }
  (text.join("\n").trim().to_owned(), ReadOnlyArray::from_array(blocks))
}

///|
/// Prepares the editable composer prompt for the read-only `repair-records`
/// agent action so the user sees damaged text before sending it to an agent.
pub let prepare_repair_records_prompt : @proton_contract.Command[
  PrepareRepairRecordsPromptRequest,
  PrepareRepairRecordsPromptReply,
] = @proton_contract.command("prepare_repair_records_prompt")

///|
/// Appends a user-accepted `repair-records` suggestion as a new record at the
/// end of the private workflow ledger links stream.
pub let apply_repair_suggestion : @proton_contract.Command[
  ApplyRepairSuggestionRequest,
  ApplyRepairSuggestionReply,
] = @proton_contract.command("apply_repair_suggestion")

///|
pub extend PrepareRepairRecordsPromptRequest with Eq::{equal, not_equal}

///|
pub extend PrepareRepairRecordsPromptRequest with @debug.Debug::{to_repr}

///|
pub extend PrepareRepairRecordsPromptRequest with ToJson::{to_json}

///|
pub extend PrepareRepairRecordsPromptRequest with @json.FromJson::{from_json}

///|
pub extend RepairRecordsPromptDraft with Eq::{equal, not_equal}

///|
pub extend RepairRecordsPromptDraft with @debug.Debug::{to_repr}

///|
pub extend RepairRecordsPromptDraft with ToJson::{to_json}

///|
pub extend RepairRecordsPromptDraft with @json.FromJson::{from_json}

///|
pub extend PrepareRepairRecordsPromptReply with Eq::{equal, not_equal}

///|
pub extend PrepareRepairRecordsPromptReply with @debug.Debug::{to_repr}

///|
pub extend PrepareRepairRecordsPromptReply with ToJson::{to_json}

///|
pub extend PrepareRepairRecordsPromptReply with @json.FromJson::{from_json}

///|
pub extend RepairLedgerSuggestion with Eq::{equal, not_equal}

///|
pub extend RepairLedgerSuggestion with @debug.Debug::{to_repr}

///|
pub extend RepairLedgerSuggestion with ToJson::{to_json}

///|
pub extend RepairLedgerSuggestion with @json.FromJson::{from_json}

///|
pub extend RepairRecordsSuggestions with Eq::{equal, not_equal}

///|
pub extend RepairRecordsSuggestions with @debug.Debug::{to_repr}

///|
pub extend RepairRecordsSuggestions with ToJson::{to_json}

///|
pub extend RepairRecordsSuggestions with @json.FromJson::{from_json}

///|
pub extend ApplyRepairSuggestionRequest with Eq::{equal, not_equal}

///|
pub extend ApplyRepairSuggestionRequest with @debug.Debug::{to_repr}

///|
pub extend ApplyRepairSuggestionRequest with ToJson::{to_json}

///|
pub extend ApplyRepairSuggestionRequest with @json.FromJson::{from_json}

///|
pub extend ApplyRepairSuggestionReply with Eq::{equal, not_equal}

///|
pub extend ApplyRepairSuggestionReply with @debug.Debug::{to_repr}

///|
pub extend ApplyRepairSuggestionReply with ToJson::{to_json}

///|
pub extend ApplyRepairSuggestionReply with @json.FromJson::{from_json}
