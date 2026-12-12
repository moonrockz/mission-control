// Wire DTOs for the shared workflow commands: `list_workflows`,
// `show_workflow`, `validate_workflows`, and `inspect_effective_workflow`
// (design WIRE-1).

///|
/// Whether a workflow pack is a full definition or a change pack.
#derive(Eq, Debug)
pub(all) enum WirePackKind {
  Definition
  ChangePack
}

///|
/// Human-readable short label for display in tables and JSONL.
pub fn WirePackKind::label(self : WirePackKind) -> String {
  match self {
    Definition => "definition"
    ChangePack => "change-pack"
  }
}

///|
pub impl ToJson for WirePackKind with fn to_json(self) {
  match self {
    Definition => Json::string("Definition")
    ChangePack => Json::string("ChangePack")
  }
}

///|
pub impl @json.FromJson for WirePackKind with fn from_json(json, path) {
  match json {
    String("Definition") => Definition
    String("ChangePack") => ChangePack
    _ =>
      raise path.error(
        "expected \"Definition\" or \"ChangePack\" for WirePackKind",
      )
  }
}

///|
/// Layer label for a workflow pack summary or detail.
pub fn WireWorkflowLayer::label(self : WireWorkflowLayer) -> String {
  match self {
    Preset => "preset"
    PolicyRoot => "policy-root"
    Workspace => "workspace"
  }
}

///|
/// Summary of one available workflow pack returned by `list_workflows`.
#derive(Eq, Debug)
pub(all) struct WireWorkflowPackSummary {
  name : WireWorkflowName
  title : String
  description : String?
  kind : WirePackKind
  extends : WireWorkflowName?
  layer : WireWorkflowLayer
  source : WireWorkflowSource
  active : Bool
  stage_count : Int32
  nested_count : Int32
}

///|
pub impl ToJson for WireWorkflowPackSummary with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("name", self.name.to_json()),
    ("title", Json::string(self.title)),
  ])
  if self.description is Some(desc) {
    obj["description"] = Json::string(desc)
  }
  obj["kind"] = self.kind.to_json()
  if self.extends is Some(base) {
    obj["extends"] = base.to_json()
  }
  obj["layer"] = self.layer.to_json()
  obj["source"] = self.source.to_json()
  obj["active"] = Json::boolean(self.active)
  obj["stage_count"] = @json.to_json(self.stage_count)
  obj["nested_count"] = @json.to_json(self.nested_count)
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireWorkflowPackSummary with fn from_json(
  json,
  path,
) {
  {
    name: required_field(json, path, "name"),
    title: required_field(json, path, "title"),
    description: optional_field(json, path, "description"),
    kind: required_field(json, path, "kind"),
    extends: optional_field(json, path, "extends"),
    layer: required_field(json, path, "layer"),
    source: required_field(json, path, "source"),
    active: required_field(json, path, "active"),
    stage_count: required_field(json, path, "stage_count"),
    nested_count: required_field(json, path, "nested_count"),
  }
}

///|
/// Reply of `list_workflows`.
#derive(Eq, Debug)
pub(all) enum WorkspaceWorkflows {
  Ready(
    workspace~ : WorkspaceId,
    active_workflow~ : WireWorkflowName,
    packs~ : ReadOnlyArray[WireWorkflowPackSummary],
  )
  Unavailable(workspace~ : WorkspaceId, reason~ : String)
}

///|
pub impl ToJson for WorkspaceWorkflows with fn to_json(self) {
  match self {
    Ready(workspace~, active_workflow~, packs~) =>
      Json::object({
        "Ready": Json::object({
          "workspace": workspace.to_json(),
          "active_workflow": active_workflow.to_json(),
          "packs": Json::array(packs.iter().map(p => p.to_json()).collect()),
        }),
      })
    Unavailable(workspace~, reason~) =>
      Json::object({
        "Unavailable": Json::object({
          "workspace": workspace.to_json(),
          "reason": Json::string(reason),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WorkspaceWorkflows with fn from_json(json, path) {
  let (name, payload, at) = workflow_union_case(
    json, path, "WorkspaceWorkflows",
  )
  match name {
    "Ready" =>
      Ready(
        workspace=required_field(payload, at, "workspace"),
        active_workflow=required_field(payload, at, "active_workflow"),
        packs=required_list(payload, at, "packs"),
      )
    "Unavailable" =>
      Unavailable(
        workspace=required_field(payload, at, "workspace"),
        reason=required_field(payload, at, "reason"),
      )
    _ => raise at.error("unknown WorkspaceWorkflows variant \"\{name}\"")
  }
}

///|
/// Request for `show_workflow`.
#derive(Eq, Debug)
pub(all) struct ShowWorkflowRequest {
  workspace : WorkspaceRef
  name : WireWorkflowName
}

///|
pub impl ToJson for ShowWorkflowRequest with fn to_json(self) {
  Json::object({
    "workspace": self.workspace.to_json(),
    "name": self.name.to_json(),
  })
}

///|
pub impl @json.FromJson for ShowWorkflowRequest with fn from_json(json, path) {
  {
    workspace: required_field(json, path, "workspace"),
    name: required_field(json, path, "name"),
  }
}

///|
/// One contract entry declared on a workflow pack stage.
#derive(Eq, Debug)
pub(all) struct WirePackEntry {
  artifact_kind : WireArtifactKind
  producer : String?
  overridable : Bool?
  waive : Bool
}

///|
pub impl ToJson for WirePackEntry with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("artifact_kind", self.artifact_kind.to_json()),
  ])
  if self.producer is Some(p) {
    obj["producer"] = Json::string(p)
  }
  if self.overridable is Some(o) {
    obj["overridable"] = Json::boolean(o)
  }
  obj["waive"] = Json::boolean(self.waive)
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePackEntry with fn from_json(json, path) {
  {
    artifact_kind: required_field(json, path, "artifact_kind"),
    producer: optional_field(json, path, "producer"),
    overridable: optional_field(json, path, "overridable"),
    waive: required_field(json, path, "waive"),
  }
}

///|
/// One step declared on a workflow pack stage. For a change pack, `label`,
/// `enabled`, and `overridable` are `None` when omitted by the pack.
#derive(Eq, Debug)
pub(all) struct WirePackStep {
  id : WireStepId
  label : String?
  description : String?
  enabled : Bool?
  overridable : Bool?
  roles : ReadOnlyArray[WireWorkflowRole]
}

///|
pub impl ToJson for WirePackStep with fn to_json(self) {
  let obj : Map[String, Json] = Map([("id", self.id.to_json())])
  if self.label is Some(lbl) {
    obj["label"] = Json::string(lbl)
  }
  if self.description is Some(desc) {
    obj["description"] = Json::string(desc)
  }
  if self.enabled is Some(e) {
    obj["enabled"] = Json::boolean(e)
  }
  if self.overridable is Some(o) {
    obj["overridable"] = Json::boolean(o)
  }
  obj["roles"] = Json::array(self.roles.iter().map(r => r.to_json()).collect())
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePackStep with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    label: optional_field(json, path, "label"),
    description: optional_field(json, path, "description"),
    enabled: optional_field(json, path, "enabled"),
    overridable: optional_field(json, path, "overridable"),
    roles: optional_list(json, path, "roles"),
  }
}

///|
/// One stage declared inside a workflow pack (definition or change pack).
#derive(Eq, Debug)
pub(all) struct WirePackStage {
  id : WireStageId
  label : String
  enabled : Bool?
  overridable : Bool?
  requires : ReadOnlyArray[WirePackEntry]
  produces : ReadOnlyArray[WirePackEntry]
  stage_steps : ReadOnlyArray[WirePackStep]
  roles : ReadOnlyArray[WireWorkflowRole]
  remove_roles : ReadOnlyArray[WireWorkflowRole]
  nested_workflows : ReadOnlyArray[WireWorkflowName]
  remove_workflows : ReadOnlyArray[WireWorkflowName]
}

///|
pub impl ToJson for WirePackStage with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("id", self.id.to_json()),
    ("label", Json::string(self.label)),
  ])
  if self.enabled is Some(e) {
    obj["enabled"] = Json::boolean(e)
  }
  if self.overridable is Some(o) {
    obj["overridable"] = Json::boolean(o)
  }
  obj["requires"] = Json::array(
    self.requires.iter().map(e => e.to_json()).collect(),
  )
  obj["produces"] = Json::array(
    self.produces.iter().map(e => e.to_json()).collect(),
  )
  obj["stage_steps"] = Json::array(
    self.stage_steps.iter().map(s => s.to_json()).collect(),
  )
  obj["roles"] = Json::array(self.roles.iter().map(r => r.to_json()).collect())
  obj["remove_roles"] = Json::array(
    self.remove_roles.iter().map(r => r.to_json()).collect(),
  )
  obj["nested_workflows"] = Json::array(
    self.nested_workflows.iter().map(w => w.to_json()).collect(),
  )
  obj["remove_workflows"] = Json::array(
    self.remove_workflows.iter().map(w => w.to_json()).collect(),
  )
  Json::object(obj)
}

///|
pub impl @json.FromJson for WirePackStage with fn from_json(json, path) {
  {
    id: required_field(json, path, "id"),
    label: required_field(json, path, "label"),
    enabled: optional_field(json, path, "enabled"),
    overridable: optional_field(json, path, "overridable"),
    requires: optional_list(json, path, "requires"),
    produces: optional_list(json, path, "produces"),
    stage_steps: optional_list(json, path, "stage_steps"),
    roles: optional_list(json, path, "roles"),
    remove_roles: optional_list(json, path, "remove_roles"),
    nested_workflows: optional_list(json, path, "nested_workflows"),
    remove_workflows: optional_list(json, path, "remove_workflows"),
  }
}

///|
/// Detailed view of one workflow pack returned by `show_workflow`.
#derive(Eq, Debug)
pub(all) struct WireWorkflowPackDetail {
  name : WireWorkflowName
  title : String
  description : String?
  kind : WirePackKind
  extends : WireWorkflowName?
  layer : WireWorkflowLayer
  source : WireWorkflowSource
  active : Bool
  score_floor : WireScoreFloor?
  score_floor_overridable : Bool?
  initial : WireStageId?
  stages : ReadOnlyArray[WirePackStage]
  transitions : ReadOnlyArray[WireStageTransition]
}

///|
pub impl ToJson for WireWorkflowPackDetail with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("name", self.name.to_json()),
    ("title", Json::string(self.title)),
  ])
  if self.description is Some(desc) {
    obj["description"] = Json::string(desc)
  }
  obj["kind"] = self.kind.to_json()
  if self.extends is Some(base) {
    obj["extends"] = base.to_json()
  }
  obj["layer"] = self.layer.to_json()
  obj["source"] = self.source.to_json()
  obj["active"] = Json::boolean(self.active)
  if self.score_floor is Some(floor) {
    obj["score_floor"] = floor.to_json()
  }
  if self.score_floor_overridable is Some(overridable) {
    obj["score_floor_overridable"] = Json::boolean(overridable)
  }
  if self.initial is Some(init) {
    obj["initial"] = init.to_json()
  }
  obj["stages"] = Json::array(
    self.stages.iter().map(s => s.to_json()).collect(),
  )
  obj["transitions"] = Json::array(
    self.transitions.iter().map(t => t.to_json()).collect(),
  )
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireWorkflowPackDetail with fn from_json(json, path) {
  {
    name: required_field(json, path, "name"),
    title: required_field(json, path, "title"),
    description: optional_field(json, path, "description"),
    kind: required_field(json, path, "kind"),
    extends: optional_field(json, path, "extends"),
    layer: required_field(json, path, "layer"),
    source: required_field(json, path, "source"),
    active: required_field(json, path, "active"),
    score_floor: optional_field(json, path, "score_floor"),
    score_floor_overridable: optional_field(
      json, path, "score_floor_overridable",
    ),
    initial: optional_field(json, path, "initial"),
    stages: optional_list(json, path, "stages"),
    transitions: optional_list(json, path, "transitions"),
  }
}

///|
/// Reply of `show_workflow`.
#derive(Eq, Debug)
pub(all) enum WorkflowDetailReply {
  Ready(workspace~ : WorkspaceId, pack~ : WireWorkflowPackDetail)
  NotFound(workspace~ : WorkspaceId, name~ : WireWorkflowName)
  Unavailable(workspace~ : WorkspaceId, reason~ : String)
}

///|
pub impl ToJson for WorkflowDetailReply with fn to_json(self) {
  match self {
    Ready(workspace~, pack~) =>
      Json::object({
        "Ready": Json::object({
          "workspace": workspace.to_json(),
          "pack": pack.to_json(),
        }),
      })
    NotFound(workspace~, name~) =>
      Json::object({
        "NotFound": Json::object({
          "workspace": workspace.to_json(),
          "name": name.to_json(),
        }),
      })
    Unavailable(workspace~, reason~) =>
      Json::object({
        "Unavailable": Json::object({
          "workspace": workspace.to_json(),
          "reason": Json::string(reason),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WorkflowDetailReply with fn from_json(json, path) {
  let (name, payload, at) = workflow_union_case(
    json, path, "WorkflowDetailReply",
  )
  match name {
    "Ready" =>
      Ready(
        workspace=required_field(payload, at, "workspace"),
        pack=required_field(payload, at, "pack"),
      )
    "NotFound" =>
      NotFound(
        workspace=required_field(payload, at, "workspace"),
        name=required_field(payload, at, "name"),
      )
    "Unavailable" =>
      Unavailable(
        workspace=required_field(payload, at, "workspace"),
        reason=required_field(payload, at, "reason"),
      )
    _ => raise at.error("unknown WorkflowDetailReply variant \"\{name}\"")
  }
}

///|
/// One validation finding returned by `validate_workflows`.
#derive(Eq, Debug)
pub(all) struct WireWorkflowFinding {
  pack : String?
  stage : String?
  code : String
  message : String
  source : WireWorkflowSource?
}

///|
pub impl ToJson for WireWorkflowFinding with fn to_json(self) {
  let obj : Map[String, Json] = Map([
    ("code", Json::string(self.code)),
    ("message", Json::string(self.message)),
  ])
  if self.pack is Some(p) {
    obj["pack"] = Json::string(p)
  }
  if self.stage is Some(st) {
    obj["stage"] = Json::string(st)
  }
  if self.source is Some(src) {
    obj["source"] = src.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for WireWorkflowFinding with fn from_json(json, path) {
  {
    pack: optional_field(json, path, "pack"),
    stage: optional_field(json, path, "stage"),
    code: required_field(json, path, "code"),
    message: required_field(json, path, "message"),
    source: optional_field(json, path, "source"),
  }
}

///|
/// Reply of `validate_workflows`.
#derive(Eq, Debug)
pub(all) enum WorkflowValidationReply {
  Ready(
    workspace~ : WorkspaceId,
    packs_checked~ : Int32,
    findings~ : ReadOnlyArray[WireWorkflowFinding],
  )
  Unavailable(workspace~ : WorkspaceId, reason~ : String)
}

///|
pub impl ToJson for WorkflowValidationReply with fn to_json(self) {
  match self {
    Ready(workspace~, packs_checked~, findings~) =>
      Json::object({
        "Ready": Json::object({
          "workspace": workspace.to_json(),
          "packs_checked": @json.to_json(packs_checked),
          "findings": Json::array(
            findings.iter().map(f => f.to_json()).collect(),
          ),
        }),
      })
    Unavailable(workspace~, reason~) =>
      Json::object({
        "Unavailable": Json::object({
          "workspace": workspace.to_json(),
          "reason": Json::string(reason),
        }),
      })
  }
}

///|
pub impl @json.FromJson for WorkflowValidationReply with fn from_json(
  json,
  path,
) {
  let (name, payload, at) = workflow_union_case(
    json, path, "WorkflowValidationReply",
  )
  match name {
    "Ready" =>
      Ready(
        workspace=required_field(payload, at, "workspace"),
        packs_checked=required_field(payload, at, "packs_checked"),
        findings=required_list(payload, at, "findings"),
      )
    "Unavailable" =>
      Unavailable(
        workspace=required_field(payload, at, "workspace"),
        reason=required_field(payload, at, "reason"),
      )
    _ => raise at.error("unknown WorkflowValidationReply variant \"\{name}\"")
  }
}

///|
/// Request for `inspect_effective_workflow`.
#derive(Eq, Debug)
pub(all) struct InspectWorkflowRequest {
  workspace : WorkspaceRef
  preset : WireWorkflowName?
}

///|
pub impl ToJson for InspectWorkflowRequest with fn to_json(self) {
  let obj : Map[String, Json] = Map([("workspace", self.workspace.to_json())])
  if self.preset is Some(p) {
    obj["preset"] = p.to_json()
  }
  Json::object(obj)
}

///|
pub impl @json.FromJson for InspectWorkflowRequest with fn from_json(json, path) {
  {
    workspace: required_field(json, path, "workspace"),
    preset: optional_field(json, path, "preset"),
  }
}

///|
/// One pack applied during merge, in merge order.
#derive(Eq, Debug)
pub(all) struct WireAppliedPack {
  layer : WireWorkflowLayer
  source : WireWorkflowSource
  name : WireWorkflowName
}

///|
pub impl ToJson for WireAppliedPack with fn to_json(self) {
  Json::object({
    "layer": self.layer.to_json(),
    "source": self.source.to_json(),
    "name": self.name.to_json(),
  })
}

///|
pub impl @json.FromJson for WireAppliedPack with fn from_json(json, path) {
  {
    layer: required_field(json, path, "layer"),
    source: required_field(json, path, "source"),
    name: required_field(json, path, "name"),
  }
}

///|
/// Reply of `inspect_effective_workflow`.
#derive(Eq, Debug)
pub(all) enum EffectiveWorkflowReply {
  Ready(
    workspace~ : WorkspaceId,
    workflow~ : WireEffectiveWorkflow,
    applied~ : ReadOnlyArray[WireAppliedPack],
  )
  Unavailable(workspace~ : WorkspaceId, reason~ : String)
}

///|
pub impl ToJson for EffectiveWorkflowReply with fn to_json(self) {
  match self {
    Ready(workspace~, workflow~, applied~) =>
      Json::object({
        "Ready": Json::object({
          "workspace": workspace.to_json(),
          "workflow": workflow.to_json(),
          "applied": Json::array(applied.iter().map(a => a.to_json()).collect()),
        }),
      })
    Unavailable(workspace~, reason~) =>
      Json::object({
        "Unavailable": Json::object({
          "workspace": workspace.to_json(),
          "reason": Json::string(reason),
        }),
      })
  }
}

///|
pub impl @json.FromJson for EffectiveWorkflowReply with fn from_json(json, path) {
  let (name, payload, at) = workflow_union_case(
    json, path, "EffectiveWorkflowReply",
  )
  match name {
    "Ready" =>
      Ready(
        workspace=required_field(payload, at, "workspace"),
        workflow=required_field(payload, at, "workflow"),
        applied=required_list(payload, at, "applied"),
      )
    "Unavailable" =>
      Unavailable(
        workspace=required_field(payload, at, "workspace"),
        reason=required_field(payload, at, "reason"),
      )
    _ => raise at.error("unknown EffectiveWorkflowReply variant \"\{name}\"")
  }
}

///|
pub extend WirePackKind with Eq::{not_equal, equal}

///|
pub extend WirePackKind with @debug.Debug::{to_repr}

///|
pub extend WirePackKind with ToJson::{to_json}

///|
pub extend WirePackKind with @json.FromJson::{from_json}

///|
pub extend WireWorkflowPackSummary with Eq::{not_equal, equal}

///|
pub extend WireWorkflowPackSummary with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowPackSummary with ToJson::{to_json}

///|
pub extend WireWorkflowPackSummary with @json.FromJson::{from_json}

///|
pub extend WorkspaceWorkflows with Eq::{not_equal, equal}

///|
pub extend WorkspaceWorkflows with @debug.Debug::{to_repr}

///|
pub extend WorkspaceWorkflows with ToJson::{to_json}

///|
pub extend WorkspaceWorkflows with @json.FromJson::{from_json}

///|
pub extend ShowWorkflowRequest with Eq::{not_equal, equal}

///|
pub extend ShowWorkflowRequest with @debug.Debug::{to_repr}

///|
pub extend ShowWorkflowRequest with ToJson::{to_json}

///|
pub extend ShowWorkflowRequest with @json.FromJson::{from_json}

///|
pub extend WirePackEntry with Eq::{not_equal, equal}

///|
pub extend WirePackEntry with @debug.Debug::{to_repr}

///|
pub extend WirePackEntry with ToJson::{to_json}

///|
pub extend WirePackEntry with @json.FromJson::{from_json}

///|
pub extend WirePackStep with Eq::{not_equal, equal}

///|
pub extend WirePackStep with @debug.Debug::{to_repr}

///|
pub extend WirePackStep with ToJson::{to_json}

///|
pub extend WirePackStep with @json.FromJson::{from_json}

///|
pub extend WirePackStage with Eq::{not_equal, equal}

///|
pub extend WirePackStage with @debug.Debug::{to_repr}

///|
pub extend WirePackStage with ToJson::{to_json}

///|
pub extend WirePackStage with @json.FromJson::{from_json}

///|
pub extend WireWorkflowPackDetail with Eq::{not_equal, equal}

///|
pub extend WireWorkflowPackDetail with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowPackDetail with ToJson::{to_json}

///|
pub extend WireWorkflowPackDetail with @json.FromJson::{from_json}

///|
pub extend WorkflowDetailReply with Eq::{not_equal, equal}

///|
pub extend WorkflowDetailReply with @debug.Debug::{to_repr}

///|
pub extend WorkflowDetailReply with ToJson::{to_json}

///|
pub extend WorkflowDetailReply with @json.FromJson::{from_json}

///|
pub extend WireWorkflowFinding with Eq::{not_equal, equal}

///|
pub extend WireWorkflowFinding with @debug.Debug::{to_repr}

///|
pub extend WireWorkflowFinding with ToJson::{to_json}

///|
pub extend WireWorkflowFinding with @json.FromJson::{from_json}

///|
pub extend WorkflowValidationReply with Eq::{not_equal, equal}

///|
pub extend WorkflowValidationReply with @debug.Debug::{to_repr}

///|
pub extend WorkflowValidationReply with ToJson::{to_json}

///|
pub extend WorkflowValidationReply with @json.FromJson::{from_json}

///|
pub extend InspectWorkflowRequest with Eq::{not_equal, equal}

///|
pub extend InspectWorkflowRequest with @debug.Debug::{to_repr}

///|
pub extend InspectWorkflowRequest with ToJson::{to_json}

///|
pub extend InspectWorkflowRequest with @json.FromJson::{from_json}

///|
pub extend WireAppliedPack with Eq::{not_equal, equal}

///|
pub extend WireAppliedPack with @debug.Debug::{to_repr}

///|
pub extend WireAppliedPack with ToJson::{to_json}

///|
pub extend WireAppliedPack with @json.FromJson::{from_json}

///|
pub extend EffectiveWorkflowReply with Eq::{not_equal, equal}

///|
pub extend EffectiveWorkflowReply with @debug.Debug::{to_repr}

///|
pub extend EffectiveWorkflowReply with ToJson::{to_json}

///|
pub extend EffectiveWorkflowReply with @json.FromJson::{from_json}
