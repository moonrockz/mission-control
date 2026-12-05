// Isolated local preview fixture provider for the unified adaptive shell.
// Follow-on OpenSpec changes replace this module with live server RPC contracts.

///|
/// Canned SDLC workflow presets and custom diagram option.
#derive(Eq, Debug)
pub(all) enum WorkflowPreset {
  OpenSpecSdlcV1
  RegulatedBpmnV1
  LightweightRfcV1
  CustomProjectFile
}

///|
pub extend WorkflowPreset with Eq::{equal, not_equal}

///|
pub extend WorkflowPreset with @debug.Debug::{to_repr}

///|
/// Returns all selectable workflow presets in display order.
pub fn WorkflowPreset::all() -> ReadOnlyArray[WorkflowPreset] {
  [OpenSpecSdlcV1, RegulatedBpmnV1, LightweightRfcV1, CustomProjectFile]
}

///|
/// Returns the stable machine identifier of a workflow preset.
pub fn WorkflowPreset::id(self : WorkflowPreset) -> String {
  match self {
    OpenSpecSdlcV1 => "openspec-sdlc-v1"
    RegulatedBpmnV1 => "regulated-bpmn-v1"
    LightweightRfcV1 => "lightweight-rfc-v1"
    CustomProjectFile => "custom-file"
  }
}

///|
/// Returns the display title of a workflow preset.
pub fn WorkflowPreset::title(self : WorkflowPreset) -> String {
  match self {
    OpenSpecSdlcV1 => "OpenSpec SDLC v1"
    RegulatedBpmnV1 => "Regulated / PCI BPMN 2.0"
    LightweightRfcV1 => "Lightweight RFC -> Ship"
    CustomProjectFile => "Custom Project Diagram"
  }
}

///|
/// Returns the status badge text for a workflow preset.
pub fn WorkflowPreset::badge(self : WorkflowPreset) -> String {
  match self {
    OpenSpecSdlcV1 => "Canned Default"
    RegulatedBpmnV1 | LightweightRfcV1 => "Canned Preset"
    CustomProjectFile => "Project File"
  }
}

///|
/// Returns the diagram notation label for a workflow preset.
pub fn WorkflowPreset::diagram_kind(self : WorkflowPreset) -> String {
  match self {
    OpenSpecSdlcV1 | LightweightRfcV1 => "Mermaid stateDiagram-v2"
    RegulatedBpmnV1 => "BPMN 2.0 XML"
    CustomProjectFile => "Mermaid / BPMN 2.0"
  }
}

///|
/// Returns a short description of a workflow preset.
pub fn WorkflowPreset::summary(self : WorkflowPreset) -> String {
  match self {
    OpenSpecSdlcV1 =>
      "Explore -> Propose -> Implement -> Verify Gate -> Archived. Selected when openspec/ exists."
    RegulatedBpmnV1 =>
      "Adds a mandatory Security and Data Dictionary sign-off gateway before Implementation."
    LightweightRfcV1 =>
      "Four-stage flow (Explore -> Propose -> Implement -> Archived) for personal workspaces or spikes."
    CustomProjectFile =>
      "Repository .mmd or .bpmn diagram rendered with moonrockz/diagrams.mbt."
  }
}

///|
/// A typed stage in the SDLC workflow state machine.
#derive(Eq, Debug)
pub(all) enum StageId {
  Explore
  Propose
  SecurityGate
  Implement
  VerifyGate
  Archived
}

///|
pub extend StageId with Eq::{equal, not_equal}

///|
pub extend StageId with @debug.Debug::{to_repr}

///|
/// Returns the display label of a workflow stage.
pub fn StageId::label(self : StageId) -> String {
  match self {
    Explore => "Explore"
    Propose => "Propose"
    SecurityGate => "Security Gate"
    Implement => "Implement"
    VerifyGate => "Verify Gate"
    Archived => "Archived"
  }
}

///|
/// Returns the stable machine key of a workflow stage.
pub fn StageId::key(self : StageId) -> String {
  match self {
    Explore => "explore"
    Propose => "propose"
    SecurityGate => "security"
    Implement => "implement"
    VerifyGate => "verify"
    Archived => "archived"
  }
}

///|
/// Reports whether this stage acts as a verification or security gate.
pub fn StageId::is_gate(self : StageId) -> Bool {
  self is (SecurityGate | VerifyGate)
}

///|
/// Required artifact verification status.
#derive(Eq, Debug)
pub(all) enum ArtifactStatus {
  Clean
  Warning
  Missing
}

///|
pub extend ArtifactStatus with Eq::{equal, not_equal}

///|
pub extend ArtifactStatus with @debug.Debug::{to_repr}

///|
/// Typed artifact file slot attached to a workflow item.
#derive(Eq, Debug)
pub(all) enum ArtifactKind {
  ProposalMd
  DesignMd
  SpecMd
  TasksMd
  Adr0015
  Adr0014
  ExploreMd
  SpecsSynced
}

///|
pub extend ArtifactKind with Eq::{equal, not_equal}

///|
pub extend ArtifactKind with @debug.Debug::{to_repr}

///|
/// Returns the display name of an artifact slot.
pub fn ArtifactKind::label(self : ArtifactKind) -> String {
  match self {
    ProposalMd => "proposal.md"
    DesignMd => "design.md"
    SpecMd => "spec.md"
    TasksMd => "tasks.md"
    Adr0015 => "ADR-0015"
    Adr0014 => "ADR-0014"
    ExploreMd => "explore.md"
    SpecsSynced => "specs synced"
  }
}

///|
/// Adapter source that owns a workflow item.
#derive(Eq, Debug)
pub(all) enum WorkflowAdapter {
  OpenSpec
  CompanionOkf
  NativeOkf
}

///|
pub extend WorkflowAdapter with Eq::{equal, not_equal}

///|
pub extend WorkflowAdapter with @debug.Debug::{to_repr}

///|
/// Returns the display label of a workflow adapter.
pub fn WorkflowAdapter::label(self : WorkflowAdapter) -> String {
  match self {
    OpenSpec => "OpenSpec"
    CompanionOkf => "Companion OKF"
    NativeOkf => "Native OKF"
  }
}

///|
/// Whether a workflow item tracks a top-level Intent or an OpenSpec Change.
#derive(Eq, Debug)
pub(all) enum WorkflowItemKind {
  Intent
  Change
}

///|
pub extend WorkflowItemKind with Eq::{equal, not_equal}

///|
pub extend WorkflowItemKind with @debug.Debug::{to_repr}

///|
/// Kind of document inside the Review reading packet.
#derive(Eq, Debug)
pub(all) enum DocKind {
  ProposalDoc
  DesignDoc
  SpecDeltaDoc
  AdrDoc
  MountedKbDoc
  TasksDoc
}

///|
pub extend DocKind with Eq::{equal, not_equal}

///|
pub extend DocKind with @debug.Debug::{to_repr}

///|
/// Returns the display label of a reading packet document kind.
pub fn DocKind::label(self : DocKind) -> String {
  match self {
    ProposalDoc => "Proposal"
    DesignDoc => "Design"
    SpecDeltaDoc => "Spec Delta"
    AdrDoc => "ADR"
    MountedKbDoc => "Mounted KB"
    TasksDoc => "Tasks"
  }
}

///|
/// Policy or artifact source of a transition gate check.
#derive(Eq, Debug)
pub(all) enum GateSource {
  Artifact
  OkfGraph
  Ears
  RegoAndDict
  DocumentScorer
  InputContract
  TasksCheck
  OkfAndRego
  Terminal
}

///|
pub extend GateSource with Eq::{equal, not_equal}

///|
pub extend GateSource with @debug.Debug::{to_repr}

///|
/// Returns the display label of a gate check source.
pub fn GateSource::label(self : GateSource) -> String {
  match self {
    Artifact => "Artifact"
    OkfGraph => "OKF Graph"
    Ears => "EARS"
    RegoAndDict => "Rego + Dict"
    DocumentScorer => "DocumentScorer"
    InputContract => "Input Contract"
    TasksCheck => "Tasks"
    OkfAndRego => "OKF + Rego"
    Terminal => "Terminal"
  }
}

///|
/// Recorded editorial review outcome for the active workflow item.
#derive(Eq, Debug)
pub(all) enum ReviewDecision {
  Pending
  Approved(StageId)
  ChangesRequested(StageId)
}

///|
pub extend ReviewDecision with Eq::{equal, not_equal}

///|
pub extend ReviewDecision with @debug.Debug::{to_repr}

///|
/// Returns display text for a recorded review decision, if any.
pub fn ReviewDecision::banner(self : ReviewDecision) -> String? {
  match self {
    Pending => None
    Approved(stage) => Some("Approved -> \{stage.label()}")
    ChangesRequested(stage) => Some("Sent Back -> \{stage.label()}")
  }
}

///|
/// Source format displayed inside the Workflow Studio editor.
#derive(Eq, Debug)
pub(all) enum StudioFormat {
  Mermaid
  BpmnXml
  ArtifactYaml
}

///|
pub extend StudioFormat with Eq::{equal, not_equal}

///|
pub extend StudioFormat with @debug.Debug::{to_repr}

///|
/// Diagram rendering style inside the Workflow Studio preview.
#derive(Eq, Debug)
pub(all) enum StudioDiagramKind {
  MermaidState
  BpmnFlow
}

///|
pub extend StudioDiagramKind with Eq::{equal, not_equal}

///|
pub extend StudioDiagramKind with @debug.Debug::{to_repr}

///|
/// Active tab of the Review perspective Reading Companion.
#derive(Eq, Debug)
pub(all) enum ReviewTab {
  ConceptPeek
  ScoreReview
}

///|
pub extend ReviewTab with Eq::{equal, not_equal}

///|
pub extend ReviewTab with @debug.Debug::{to_repr}

///|
/// Preview RDF Data Dictionary concepts referenced in prose.
#derive(Eq, Debug)
pub(all) enum ConceptId {
  Pan
  DeprecatedCc
  AuditEvent
}

///|
pub extend ConceptId with Eq::{equal, not_equal}

///|
pub extend ConceptId with @debug.Debug::{to_repr}

///|
/// Optional extra artifact requirement that can be toggled onto a stage in
/// Workflow Studio.
#derive(Eq, Debug)
pub(all) enum ExtraArtifactInput {
  ThreatModel
  DictionaryAudit
  RunbookSignoff
}

///|
pub extend ExtraArtifactInput with Eq::{equal, not_equal}

///|
pub extend ExtraArtifactInput with @debug.Debug::{to_repr}

///|
/// Returns the display label of an optional stage input artifact.
pub fn ExtraArtifactInput::label(self : ExtraArtifactInput) -> String {
  match self {
    ThreatModel => "Threat Model"
    DictionaryAudit => "Data Dictionary Audit"
    RunbookSignoff => "Runbook Sign-off"
  }
}

///|
/// An artifact slot attached to a workflow item.
#derive(Eq, Debug)
pub struct WorkflowArtifact {
  kind : ArtifactKind
  status : ArtifactStatus
}

///|
pub extend WorkflowArtifact with Eq::{equal, not_equal}

///|
pub extend WorkflowArtifact with @debug.Debug::{to_repr}

///|
/// A workflow item flowing through the SDLC state machine.
#derive(Eq, Debug)
pub struct WorkflowItem {
  id : WorkflowItemId
  title : String
  kind : WorkflowItemKind
  adapter : WorkflowAdapter
  intent : String
  stage : StageId
  score : Score
  progress : TaskProgress
  warnings : WarningCount
  artifacts : ReadOnlyArray[WorkflowArtifact]
}

///|
pub extend WorkflowItem with Eq::{equal, not_equal}

///|
pub extend WorkflowItem with @debug.Debug::{to_repr}

///|
/// Returns the letter grade of this workflow item's scorecard score.
pub fn WorkflowItem::grade(self : WorkflowItem) -> Grade {
  self.score.grade()
}

///|
/// Contract describing a state's required inputs, expected outputs, and edges.
#derive(Eq, Debug)
pub struct StageSpec {
  id : StageId
  inputs : ReadOnlyArray[String]
  outputs : ReadOnlyArray[String]
  next : StageId?
  back : StageId?
}

///|
pub extend StageSpec with Eq::{equal, not_equal}

///|
pub extend StageSpec with @debug.Debug::{to_repr}

///|
/// A single evaluated transition guard check.
#derive(Eq, Debug)
pub struct GateCheck {
  passed : Bool
  label : String
  source : GateSource
}

///|
pub extend GateCheck with Eq::{equal, not_equal}

///|
pub extend GateCheck with @debug.Debug::{to_repr}

///|
/// The transition gate evaluation for a workflow item.
#derive(Eq, Debug)
pub struct GateEvaluation {
  target : StageId?
  checks : ReadOnlyArray[GateCheck]
}

///|
pub extend GateEvaluation with Eq::{equal, not_equal}

///|
pub extend GateEvaluation with @debug.Debug::{to_repr}

///|
/// Reports whether every gate check in this evaluation passed.
pub fn GateEvaluation::all_passed(self : GateEvaluation) -> Bool {
  self.checks.iter().all(check => check.passed)
}

///|
/// Returns the count of gate checks that have not passed.
pub fn GateEvaluation::open_count(self : GateEvaluation) -> Int32 {
  self.checks.iter().filter(check => !check.passed).count()
}

///|
/// An RDF concept summary displayed in the Review Reading Companion.
#derive(Eq, Debug)
pub struct ConceptCard {
  id : ConceptId
  label : String
  deprecated : Bool
  iri : ConceptIri
  graph : String
  shacl : String
  definition : String
}

///|
pub extend ConceptCard with Eq::{equal, not_equal}

///|
pub extend ConceptCard with @debug.Debug::{to_repr}

///|
/// A document inside the Review narrative reading packet.
#derive(Eq, Debug)
pub struct ReadDoc {
  id : ReviewDocId
  step : StepNumber
  title : String
  kind : DocKind
  file : String
  score : Score
  read : Bool
}

///|
pub extend ReadDoc with Eq::{equal, not_equal}

///|
pub extend ReadDoc with @debug.Debug::{to_repr}

///|
/// Per-document reading body for Structured, Preview, and Source modes.
#derive(Eq, Debug)
pub struct DocContent {
  summary : String
  preview_paragraphs : ReadOnlyArray[String]
  source_lines : ReadOnlyArray[String]
}

///|
pub extend DocContent with Eq::{equal, not_equal}

///|
pub extend DocContent with @debug.Debug::{to_repr}

///|
/// Pure local preview state scoped to one open `@app.Project`.
/// Fields are private so every transition preserves invariants.
#derive(Eq, Debug)
pub struct MockupWorkspace {
  priv preset : WorkflowPreset
  priv min_scorecard : Score
  priv policy_floor : Score
  priv has_security_gate : Bool
  priv include_verify : Bool
  priv studio_diagram : StudioDiagramKind
  priv studio_format : StudioFormat
  priv studio_stage : StageId
  priv extra_inputs : ReadOnlyArray[(StageId, ExtraArtifactInput)]
  priv studio_override_source : String?
  priv studio_parse_error : String?
  priv selected_item : WorkflowItemId
  priv inspector_open : Bool
  priv items : ReadOnlyArray[WorkflowItem]
  priv docs : ReadOnlyArray[ReadDoc]
  priv active_concept : ConceptId
  priv review_tab : ReviewTab
  priv review_decisions : ReadOnlyArray[(WorkflowItemId, ReviewDecision)]
}

///|
pub extend MockupWorkspace with Eq::{equal, not_equal}

///|
pub extend MockupWorkspace with @debug.Debug::{to_repr}

///|
fn seed_progress(done : Int32, total : Int32) -> TaskProgress {
  try! TaskProgress(done, total)
}

///|
fn seed_warnings(count : Int32) -> WarningCount {
  try! WarningCount(count)
}

///|
fn seed_step(value : Int32) -> StepNumber {
  try! StepNumber(value)
}

///|
/// Builds the deterministic seed preview workspace for any real open project.
pub fn MockupWorkspace::seed() -> MockupWorkspace {
  {
    preset: OpenSpecSdlcV1,
    min_scorecard: Score::clamped(85),
    policy_floor: Score::clamped(85),
    has_security_gate: false,
    include_verify: true,
    studio_diagram: MermaidState,
    studio_format: Mermaid,
    studio_stage: Implement,
    extra_inputs: [],
    studio_override_source: None,
    studio_parse_error: None,
    selected_item: ChgMask,
    inspector_open: false,
    items: [
      {
        id: ChgMask,
        title: "mask-card-numbers-in-logs",
        kind: Change,
        adapter: OpenSpec,
        intent: "INT-004 · Zero Raw PAN",
        stage: Implement,
        score: Score::clamped(83),
        progress: seed_progress(3, 5),
        warnings: seed_warnings(2),
        artifacts: [
          { kind: ProposalMd, status: Clean, },
          { kind: DesignMd, status: Clean, },
          { kind: SpecMd, status: Warning, },
          { kind: TasksMd, status: Warning, },
          { kind: Adr0015, status: Clean, },
        ],
      },
      {
        id: ChgRefund,
        title: "idempotent-refund-posting",
        kind: Change,
        adapter: OpenSpec,
        intent: "INT-007 · Exactly-Once",
        stage: VerifyGate,
        score: Score::clamped(94),
        progress: seed_progress(6, 6),
        warnings: WarningCount::zero(),
        artifacts: [
          { kind: ProposalMd, status: Clean, },
          { kind: DesignMd, status: Clean, },
          { kind: SpecMd, status: Clean, },
          { kind: TasksMd, status: Clean, },
        ],
      },
      {
        id: Int3ds,
        title: "3ds2-challenge-orchestration",
        kind: Intent,
        adapter: CompanionOkf,
        intent: "INT-009 · PSD2 SCA",
        stage: Propose,
        score: Score::clamped(86),
        progress: seed_progress(0, 4),
        warnings: WarningCount::zero(),
        artifacts: [
          { kind: ProposalMd, status: Clean, },
          { kind: DesignMd, status: Clean, },
          { kind: SpecMd, status: Missing, },
          { kind: TasksMd, status: Missing, },
        ],
      },
      {
        id: IntBmad,
        title: "q3-bmad-migration-spike",
        kind: Intent,
        adapter: NativeOkf,
        intent: "INT-011 · SDD Portability",
        stage: Explore,
        score: Score::clamped(74),
        progress: seed_progress(0, 0),
        warnings: WarningCount::zero(),
        artifacts: [{ kind: ExploreMd, status: Clean, }],
      },
      {
        id: ChgVault,
        title: "pci-vault-bootstrap",
        kind: Change,
        adapter: OpenSpec,
        intent: "INT-004 · Zero Raw PAN",
        stage: Archived,
        score: Score::clamped(96),
        progress: seed_progress(8, 8),
        warnings: WarningCount::zero(),
        artifacts: [
          { kind: SpecsSynced, status: Clean, },
          { kind: Adr0014, status: Clean, },
        ],
      },
    ],
    docs: [
      {
        id: Proposal,
        step: seed_step(1),
        title: "Proposal: Why & Scope",
        kind: ProposalDoc,
        file: "openspec/changes/mask-card-numbers-in-logs/proposal.md",
        score: Score::clamped(92),
        read: true,
      },
      {
        id: Design,
        step: seed_step(2),
        title: "Design: Token Boundary",
        kind: DesignDoc,
        file: "openspec/changes/mask-card-numbers-in-logs/design.md",
        score: Score::clamped(88),
        read: true,
      },
      {
        id: Spec,
        step: seed_step(3),
        title: "Spec Delta: Log Redaction (EARS)",
        kind: SpecDeltaDoc,
        file: "openspec/changes/mask-card-numbers-in-logs/specs/logging/spec.md",
        score: Score::clamped(74),
        read: false,
      },
      {
        id: Adr,
        step: seed_step(4),
        title: "ADR-0015: Tokenize Before Log",
        kind: AdrDoc,
        file: "intent/decisions/ADR-0015-tokenize-before-log.md",
        score: Score::clamped(95),
        read: false,
      },
      {
        id: Kb,
        step: seed_step(5),
        title: "KB: PCI Logging Runbook",
        kind: MountedKbDoc,
        file: "mounted://platform-runbooks/pci-logging.md",
        score: Score::clamped(91),
        read: false,
      },
      {
        id: Tasks,
        step: seed_step(6),
        title: "Tasks & Verification",
        kind: TasksDoc,
        file: "openspec/changes/mask-card-numbers-in-logs/tasks.md",
        score: Score::clamped(82),
        read: false,
      },
    ],
    active_concept: DeprecatedCc,
    review_tab: ConceptPeek,
    review_decisions: [],
  }
}

///|
/// Returns the selected workflow preset.
pub fn MockupWorkspace::preset(self : MockupWorkspace) -> WorkflowPreset {
  self.preset
}

///|
/// Returns the active minimum scorecard score gate.
pub fn MockupWorkspace::min_scorecard(self : MockupWorkspace) -> Score {
  self.min_scorecard
}

///|
/// Returns the organization policy floor that limits the minimum score gate.
pub fn MockupWorkspace::policy_floor(self : MockupWorkspace) -> Score {
  self.policy_floor
}

///|
/// Reports whether the optional Security Gate stage is enabled.
pub fn MockupWorkspace::has_security_gate(self : MockupWorkspace) -> Bool {
  self.has_security_gate
}

///|
/// Returns the active Workflow Studio diagram kind.
pub fn MockupWorkspace::studio_diagram(
  self : MockupWorkspace,
) -> StudioDiagramKind {
  self.studio_diagram
}

///|
/// Returns the active Workflow Studio source format.
pub fn MockupWorkspace::studio_format(self : MockupWorkspace) -> StudioFormat {
  self.studio_format
}

///|
/// Returns the stage selected in Workflow Studio.
pub fn MockupWorkspace::studio_stage(self : MockupWorkspace) -> StageId {
  self.studio_stage
}

///|
/// Returns the selected workflow item identifier.
pub fn MockupWorkspace::selected_item(self : MockupWorkspace) -> WorkflowItemId {
  self.selected_item
}

///|
/// Reports whether the gate inspector drawer is open.
pub fn MockupWorkspace::inspector_open(self : MockupWorkspace) -> Bool {
  self.inspector_open
}

///|
/// Returns the immutable list of workflow items.
pub fn MockupWorkspace::items(
  self : MockupWorkspace,
) -> ReadOnlyArray[WorkflowItem] {
  self.items
}

///|
/// Returns the immutable list of reading packet documents.
pub fn MockupWorkspace::docs(self : MockupWorkspace) -> ReadOnlyArray[ReadDoc] {
  self.docs
}

///|
/// Returns the active RDF concept in the Reading Companion.
pub fn MockupWorkspace::active_concept(self : MockupWorkspace) -> ConceptId {
  self.active_concept
}

///|
/// Returns the active tab in the Reading Companion.
pub fn MockupWorkspace::review_tab(self : MockupWorkspace) -> ReviewTab {
  self.review_tab
}

///|
/// Returns the recorded editorial review decision for the selected workflow item.
pub fn MockupWorkspace::review_decision(
  self : MockupWorkspace,
) -> ReviewDecision {
  match
    self.review_decisions
    .iter()
    .find_first(pair => pair.0 == self.selected_item) {
    Some((_, decision)) => decision
    None => Pending
  }
}

///|
/// Returns the current Workflow Studio source parse error, if the edited draft
/// is invalid.
pub fn MockupWorkspace::studio_error(self : MockupWorkspace) -> String? {
  self.studio_parse_error
}

///|
/// Reports whether `extra` is enabled as an input requirement on `stage`.
pub fn MockupWorkspace::has_extra_input(
  self : MockupWorkspace,
  stage : StageId,
  extra : ExtraArtifactInput,
) -> Bool {
  self.extra_inputs.iter().any(pair => pair.0 == stage && pair.1 == extra)
}

///|
/// Returns the ordered stages for this workspace preset and gate configuration.
pub fn MockupWorkspace::stages(
  self : MockupWorkspace,
) -> ReadOnlyArray[StageSpec] {
  let extras_for = (stage : StageId, base : Array[String]) => {
    let out : Array[String] = [..base]
    for pair in self.extra_inputs {
      if pair.0 == stage {
        out.push(pair.1.label())
      }
    }
    ReadOnlyArray::from_array(out)
  }
  let include_verify = self.include_verify
  let explore : StageSpec = {
    id: Explore,
    inputs: extras_for(Explore, ["Intent or Problem Note"]),
    outputs: ["Exploration notes", "Scope decisions"],
    next: Some(Propose),
    back: None,
  }
  let propose : StageSpec = {
    id: Propose,
    inputs: extras_for(Propose, ["Linked Intent (INT-*)"]),
    outputs: ["proposal.md", "design.md", "EARS specs", "tasks.md"],
    next: Some(if self.has_security_gate { SecurityGate } else { Implement }),
    back: Some(Explore),
  }
  let security : StageSpec = {
    id: SecurityGate,
    inputs: extras_for(SecurityGate, [
      "ADR", "Data Dictionary Terms", "PCI Classification",
    ]),
    outputs: ["Security Sign-Off", "Threat Checklist"],
    next: Some(Implement),
    back: Some(Propose),
  }
  let implement : StageSpec = {
    id: Implement,
    inputs: extras_for(Implement, [
      "Approved Proposal", "Design", "EARS Specs", "Tasks",
    ]),
    outputs: ["Code & Tests", "Dictionary/ADR updates", "Tasks checked"],
    next: Some(if include_verify { VerifyGate } else { Archived }),
    back: Some(if self.has_security_gate { SecurityGate } else { Propose }),
  }
  let verify : StageSpec = {
    id: VerifyGate,
    inputs: extras_for(VerifyGate, [
      "100% Tasks", "0 Warnings", "Scorecard >= Floor",
    ]),
    outputs: ["Verification Sign-off", "Spec Sync Plan"],
    next: Some(Archived),
    back: Some(Implement),
  }
  let archived : StageSpec = {
    id: Archived,
    inputs: extras_for(Archived, [
      if include_verify {
        "Verification Sign-off"
      } else {
        "Tasks checked"
      },
    ]),
    outputs: ["Merged Canonical OKF Specs"],
    next: None,
    back: None,
  }
  let list : Array[StageSpec] = [explore, propose]
  if self.has_security_gate {
    list.push(security)
  }
  list.push(implement)
  if include_verify {
    list.push(verify)
  }
  list.push(archived)
  ReadOnlyArray::from_array(list)
}

///|
/// Finds the stage contract for `id`, or falls back to `Explore`.
pub fn MockupWorkspace::stage_spec(
  self : MockupWorkspace,
  id : StageId,
) -> StageSpec {
  let stages = self.stages()
  match stages.iter().find_first(spec => spec.id == id) {
    Some(spec) => spec
    None =>
      // `Explore` is always the first stage in `stages()`.
      match stages.get(0) {
        Some(first) => first
        None =>
          { id: Explore, inputs: [], outputs: [], next: None, back: None, }
      }
  }
}

///|
/// Looks up a workflow item by identifier.
pub fn MockupWorkspace::item(
  self : MockupWorkspace,
  id : WorkflowItemId,
) -> WorkflowItem? {
  self.items.iter().find_first(item => item.id == id)
}

///|
/// Looks up a reading packet document by identifier.
pub fn MockupWorkspace::doc(
  self : MockupWorkspace,
  id : ReviewDocId,
) -> ReadDoc? {
  self.docs.iter().find_first(doc => doc.id == id)
}

///|
/// Returns the currently selected workflow item, if present.
pub fn MockupWorkspace::selected(self : MockupWorkspace) -> WorkflowItem? {
  match self.item(self.selected_item) {
    Some(found) => Some(found)
    None => self.items.get(0)
  }
}

///|
/// Computes the average scorecard score across all workflow items.
pub fn MockupWorkspace::rollup_score(self : MockupWorkspace) -> Score {
  if self.items.is_empty() {
    return Score::clamped(0)
  }
  let mut total = 0
  for item in self.items {
    total += item.score.value()
  }
  Score::clamped(total / self.items.length())
}

///|
/// Computes the letter grade for the workspace rollup score.
pub fn MockupWorkspace::rollup_grade(self : MockupWorkspace) -> Grade {
  self.rollup_score().grade()
}

///|
/// Evaluates transition guards for one workflow item under this workspace's rules.
pub fn MockupWorkspace::evaluate_gates(
  self : MockupWorkspace,
  item : WorkflowItem,
) -> GateEvaluation {
  let floor = self.min_scorecard.value()
  let stage_spec = self.stage_spec(item.stage)
  match item.stage {
    Explore =>
      {
        target: stage_spec.next,
        checks: [
          { passed: true, label: "Problem note present", source: Artifact, },
          { passed: true, label: "Linked to \{item.intent}", source: OkfGraph, },
        ],
      }
    Propose => {
      let has_spec = item.artifacts
        .iter()
        .any(a => a.kind == SpecMd && a.status == Clean)
      let has_tasks = item.artifacts
        .iter()
        .any(a => a.kind == TasksMd && a.status == Clean)
      {
        target: stage_spec.next,
        checks: [
          {
            passed: true,
            label: "Proposal & design present",
            source: Artifact,
          },
          {
            passed: has_spec,
            label: "EARS spec deltas authored",
            source: Ears,
          },
          {
            passed: has_tasks,
            label: "Tasks checklist created",
            source: Artifact,
          },
        ],
      }
    }
    SecurityGate =>
      {
        target: stage_spec.next,
        checks: [
          {
            passed: item.warnings.is_zero(),
            label: "PCI / Data Dictionary terms clean",
            source: RegoAndDict,
          },
          {
            passed: item.score.value() >= floor,
            label: "Scorecard >= \{floor} (current: \{item.score.value()})",
            source: DocumentScorer,
          },
        ],
      }
    Implement => {
      let tasks_ok = item.progress.is_complete()
      let warnings_ok = item.warnings.is_zero()
      let score_ok = item.score.value() >= floor
      {
        target: stage_spec.next,
        checks: [
          {
            passed: true,
            label: "Required inputs satisfied (Proposal, Design, ADR)",
            source: InputContract,
          },
          {
            passed: tasks_ok,
            label: "All tasks complete (\{item.progress.done()}/\{item.progress.total()})",
            source: TasksCheck,
          },
          {
            passed: warnings_ok,
            label: if warnings_ok {
              "0 Rego / Dictionary warnings"
            } else {
              "\{item.warnings.count()} warnings (deprecated CC# + Rego PCI rule)"
            },
            source: RegoAndDict,
          },
          {
            passed: score_ok,
            label: "Scorecard >= \{floor} (current: \{item.score.value()} · Grade \{item.grade().label()})",
            source: DocumentScorer,
          },
        ],
      }
    }
    VerifyGate =>
      {
        target: stage_spec.next,
        checks: [
          {
            passed: item.warnings.is_zero(),
            label: "Validation passing (0 errors)",
            source: OkfAndRego,
          },
          {
            passed: item.score.value() >= floor,
            label: "Scorecard >= \{floor} (current: \{item.score.value()})",
            source: DocumentScorer,
          },
        ],
      }
    Archived =>
      {
        target: None,
        checks: [
          {
            passed: true,
            label: "Synced to canonical OKF & archived",
            source: Terminal,
          },
        ],
      }
  }
}

///|
fn seed_iri(text : String) -> ConceptIri {
  try! ConceptIri(text)
}

///|
/// Returns RDF concept metadata for inline dictionary inspection in Review.
pub fn concept_card(id : ConceptId) -> ConceptCard {
  match id {
    Pan =>
      {
        id: Pan,
        label: "Credit Card Number (PAN)",
        deprecated: false,
        iri: seed_iri("https://org.example/dict#CreditCardNumber"),
        graph: "org-finance-v2.ttl · PCI Restricted",
        shacl: "Must be tokenized via Vault before logging or telemetry export.",
        definition: "Primary Account Number identifying a payment card. Raw PAN digits must never appear in logs.",
      }
    DeprecatedCc =>
      {
        id: DeprecatedCc,
        label: "CC# (Deprecated Alias)",
        deprecated: true,
        iri: seed_iri("https://org.example/dict#CreditCardNumber"),
        graph: "skos:altLabel · deprecated -> Credit Card Number",
        shacl: "Rego rule org/pci-dict flags 'CC#' and offers a one-click fix to canonical 'Credit Card Number'.",
        definition: "Legacy shorthand replaced by Credit Card Number (PAN) in Data Dictionary v2.1.",
      }
    AuditEvent =>
      {
        id: AuditEvent,
        label: "Redaction Audit Event",
        deprecated: false,
        iri: seed_iri("https://org.example/dict#RedactionAuditEvent"),
        graph: "org-sec-v1.ttl · Audit Trail",
        shacl: "Structured log event recording field path and redaction policy version without sensitive payload.",
        definition: "Tamper-evident record emitted whenever the gateway intercepts a PCI-classified token.",
      }
  }
}

///|
/// Returns distinct Structured, Preview, and Source content for a reading
/// packet document.
pub fn doc_content(doc_id : ReviewDocId, item : WorkflowItem) -> DocContent {
  let clean = item.warnings.is_zero()
  match doc_id {
    Proposal =>
      {
        summary: "Scope and motivation for \{item.title} under \{item.intent}.",
        preview_paragraphs: [
          "Payment gateway log streams must eliminate raw Credit Card Number values before export to centralized telemetry.",
          "This proposal scopes changes to the HTTP middleware boundary and adds a deterministic redaction audit event.",
        ],
        source_lines: [
          "# Proposal: \{item.title}",
          "",
          "## Why",
          "Raw payment card digits must not appear in application logs.",
          "",
          "## Capabilities",
          "- `logging`: redact Credit Card Number payloads at the gateway edge.",
        ],
      }
    Design =>
      {
        summary: "Architecture boundary for tokenization and redaction middleware.",
        preview_paragraphs: [
          "All inbound payloads pass through a single redaction filter before structured log serialization.",
          "Every matched field emits a Redaction Audit Event carrying policy version and field path, never raw digits.",
        ],
        source_lines: [
          "# Design: Token Boundary", "", "## Decisions", "- Intercept fields before JSON serialization.",
          "- Emit Redaction Audit Event with rule version only.",
        ],
      }
    Spec =>
      {
        summary: "EARS requirements for gateway log redaction and audit emission.",
        preview_paragraphs: [
          "LOG-014: When a gateway handler logs an HTTP payload that contains a Credit Card Number, the redaction middleware shall replace raw digits with a Vault token before log emission.",
          if clean {
            "LOG-019: When a Redaction Audit Event records a blocked Credit Card Number field, the audit entry shall include the field path and policy version without storing digits."
          } else {
            "LOG-019: When a Redaction Audit Event records a blocked CC# field, the audit entry shall include the field path and policy version without storing digits."
          },
        ],
        source_lines: [
          "### Requirement: LOG-014 — Gateway Log Redaction",
          "WHEN a gateway handler logs an HTTP payload containing a Credit Card Number,",
          "THE redaction middleware SHALL replace raw digits with a Vault token.",
          "",
          "### Requirement: LOG-019 — Audit Event Emission",
          if clean {
            "WHEN a Redaction Audit Event records a blocked Credit Card Number field,"
          } else {
            "WHEN a Redaction Audit Event records a blocked CC# field,"
          },
          "THE audit entry SHALL include the field path and policy version.",
        ],
      }
    Adr =>
      {
        summary: "ADR-0015 records why tokenization occurs before structured log writes.",
        preview_paragraphs: [
          "Tokenizing at the ingress boundary guarantees that downstream log shippers never observe raw Credit Card Number values.",
          "Alternative post-processing collectors were rejected because crash dumps could still leak unmasked payloads.",
        ],
        source_lines: [
          "# ADR-0015: Tokenize Before Log", "", "Status: Accepted", "Decision: Replace raw Credit Card Number digits before logging.",
        ],
      }
    Kb =>
      {
        summary: "Mounted platform runbook for PCI-DSS 4.0 log handling.",
        preview_paragraphs: [
          "Operators must verify zero raw Credit Card Number matches in staging logs before promoting a release.",
          "Any redaction trigger must emit a Redaction Audit Event to the security index.",
        ],
        source_lines: [
          "# PCI Logging Runbook", "", "1. Confirm zero Credit Card Number patterns in log samples.",
          "2. Confirm Redaction Audit Event records arrive in the audit index.",
        ],
      }
    Tasks =>
      {
        summary: "Implementation and verification checklist (\{item.progress.done()}/\{item.progress.total()} complete).",
        preview_paragraphs: [
          "Current checklist status: \{item.progress.done()} of \{item.progress.total()} tasks completed with score \{item.score.value()} (Grade \{item.grade().label()}).",
          "Complete all remaining tasks and resolve open Rego or dictionary warnings before Verify Gate approval.",
        ],
        source_lines: [
          "# Tasks: \{item.title}",
          "",
          "- [x] 1.1 Add gateway redaction middleware",
          "- [x] 1.2 Emit Redaction Audit Event on match",
          if item.progress.is_complete() {
            "- [x] 1.3 Run PCI log verification suite"
          } else {
            "- [ ] 1.3 Run PCI log verification suite"
          },
        ],
      }
  }
}

///|
/// Selects a workflow item and opens the gate inspector.
pub fn MockupWorkspace::open_inspector(
  self : MockupWorkspace,
  item_id : WorkflowItemId,
) -> MockupWorkspace {
  { ..self, selected_item: item_id, inspector_open: true, }
}

///|
/// Selects a workflow item without changing inspector visibility.
pub fn MockupWorkspace::select_item(
  self : MockupWorkspace,
  item_id : WorkflowItemId,
) -> MockupWorkspace {
  { ..self, selected_item: item_id, }
}

///|
/// Closes the floating gate inspector.
pub fn MockupWorkspace::close_inspector(
  self : MockupWorkspace,
) -> MockupWorkspace {
  { ..self, inspector_open: false, }
}

///|
/// Switches the Reading Companion tab in Review.
pub fn MockupWorkspace::with_review_tab(
  self : MockupWorkspace,
  tab : ReviewTab,
) -> MockupWorkspace {
  { ..self, review_tab: tab, }
}

///|
/// Focuses a dictionary concept and switches the Reading Companion to Concept
/// Peek.
pub fn MockupWorkspace::select_concept(
  self : MockupWorkspace,
  concept : ConceptId,
) -> MockupWorkspace {
  { ..self, active_concept: concept, review_tab: ConceptPeek, }
}

///|
/// Switches the Workflow Studio diagram style.
pub fn MockupWorkspace::with_studio_diagram(
  self : MockupWorkspace,
  kind : StudioDiagramKind,
) -> MockupWorkspace {
  { ..self, studio_diagram: kind, }
}

///|
/// Switches the Workflow Studio source format and clears any custom source
/// draft when switching formats.
pub fn MockupWorkspace::with_studio_format(
  self : MockupWorkspace,
  format : StudioFormat,
) -> MockupWorkspace {
  {
    ..self,
    studio_format: format,
    studio_override_source: None,
    studio_parse_error: None,
  }
}

///|
/// Selects a stage in Workflow Studio if that stage exists in the active
/// workflow.
pub fn MockupWorkspace::with_studio_stage(
  self : MockupWorkspace,
  stage : StageId,
) -> MockupWorkspace {
  let valid = self.stages().iter().any(spec => spec.id == stage)
  guard valid else { self }
  { ..self, studio_stage: stage, }
}

///|
/// Toggles an optional input artifact requirement on a stage inside Workflow
/// Studio.
pub fn MockupWorkspace::toggle_extra_input(
  self : MockupWorkspace,
  stage : StageId,
  extra : ExtraArtifactInput,
) -> MockupWorkspace {
  let exists = self.has_extra_input(stage, extra)
  let next = if exists {
    self.extra_inputs.filter(pair => !(pair.0 == stage && pair.1 == extra))
  } else {
    ReadOnlyArray::from_array([..self.extra_inputs, (stage, extra)])
  }
  {
    ..self,
    extra_inputs: next,
    studio_override_source: None,
    studio_parse_error: None,
  }
}

///|
fn parse_studio_draft(
  format : StudioFormat,
  source : String,
) -> Result[(Bool, Bool), String] {
  let trimmed = source.trim()
  if trimmed.is_empty() {
    return Err("source is empty")
  }
  match format {
    Mermaid => {
      if !trimmed.has_prefix("stateDiagram-v2") {
        return Err("expected Mermaid header `stateDiagram-v2`")
      }
      if !trimmed.contains("Explore") ||
        !trimmed.contains("Propose") ||
        !trimmed.contains("Implement") ||
        !trimmed.contains("Archived") {
        return Err(
          "Mermaid workflow requires Explore, Propose, Implement, and Archived states",
        )
      }
      Ok((trimmed.contains("SecurityGate"), trimmed.contains("VerifyGate")))
    }
    BpmnXml => {
      if !trimmed.contains("<process") || !trimmed.contains("</process>") {
        return Err("expected BPMN `<process>...</process>` block")
      }
      if !trimmed.contains("Explore") ||
        !trimmed.contains("Propose") ||
        !trimmed.contains("Implement") ||
        !trimmed.contains("Archived") {
        return Err(
          "BPMN process requires Explore, Propose, Implement, and Archived elements",
        )
      }
      Ok((trimmed.contains("SecurityGate"), trimmed.contains("VerifyGate")))
    }
    ArtifactYaml => {
      if !trimmed.contains("workflow:") || !trimmed.contains("stages:") {
        return Err("expected `workflow:` and `stages:` keys")
      }
      if !trimmed.contains("propose:") || !trimmed.contains("implement:") {
        return Err("Artifact YAML requires `propose:` and `implement:` stages")
      }
      Ok((trimmed.contains("security_gate:"), trimmed.contains("verify_gate:")))
    }
  }
}

///|
fn MockupWorkspace::reconcile_stages(self : MockupWorkspace) -> MockupWorkspace {
  let valid_stages = self.stages()
  let studio_stage = if valid_stages
    .iter()
    .any(spec => spec.id == self.studio_stage) {
    self.studio_stage
  } else {
    Implement
  }
  let items = self.items.map(item => {
    if valid_stages.iter().any(spec => spec.id == item.stage) {
      item
    } else if item.stage == VerifyGate {
      { ..item, stage: Implement, }
    } else {
      { ..item, stage: Propose, }
    }
  })
  { ..self, studio_stage, items, }
}

///|
/// Parses an edited Workflow Studio source draft and updates the effective
/// workflow preview when valid, or records a parse error when invalid.
pub fn MockupWorkspace::with_studio_source(
  self : MockupWorkspace,
  source : String,
) -> MockupWorkspace {
  match parse_studio_draft(self.studio_format, source) {
    Ok((has_security_gate, include_verify)) =>
      {
        ..self,
        has_security_gate,
        include_verify,
        studio_override_source: Some(source),
        studio_parse_error: None,
      }.reconcile_stages()
    Err(message) =>
      {
        ..self,
        studio_override_source: Some(source),
        studio_parse_error: Some(message),
      }
  }
}

///|
fn required_stage_artifacts(stage : StageId) -> Array[ArtifactKind] {
  match stage {
    Propose => [ProposalMd, DesignMd, SpecMd, TasksMd]
    Explore => [ExploreMd]
    SecurityGate | Implement | VerifyGate | Archived => []
  }
}

///|
fn ensure_clean_stage_artifacts(
  stage : StageId,
  existing : ReadOnlyArray[WorkflowArtifact],
) -> ReadOnlyArray[WorkflowArtifact] {
  let result : Array[WorkflowArtifact] = existing
    .iter()
    .map(a => { ..a, status: Clean, })
    .to_array()
  for kind in required_stage_artifacts(stage) {
    if !result.iter().any(slot => slot.kind == kind) {
      result.push({ kind, status: Clean, })
    }
  }
  ReadOnlyArray::from_array(result)
}

///|
/// Resolves all open gate checks on `item_id` so transition guards pass,
/// creating any missing required stage artifacts as clean.
pub fn MockupWorkspace::resolve_open_gates(
  self : MockupWorkspace,
  item_id : WorkflowItemId,
) -> MockupWorkspace {
  let min_target = if self.min_scorecard.value() > 92 {
    self.min_scorecard.value()
  } else {
    92
  }
  let items = self.items.map(item => {
    if item.id != item_id {
      item
    } else {
      let next_score = if item.score.value() < min_target {
        Score::clamped(min_target)
      } else {
        item.score
      }
      {
        ..item,
        progress: item.progress.complete_all(),
        warnings: WarningCount::zero(),
        score: next_score,
        artifacts: ensure_clean_stage_artifacts(item.stage, item.artifacts),
      }
    }
  })
  let docs = if item_id == ChgMask {
    self.docs.map(doc => {
      if doc.id == Spec {
        { ..doc, score: Score::clamped(94), read: true, }
      } else {
        doc
      }
    })
  } else {
    self.docs
  }
  { ..self, items, docs, }
}

///|
/// Normalizes the deprecated `CC#` term on the active item (or `ChgMask`),
/// clearing warnings and raising its spec score.
pub fn MockupWorkspace::normalize_deprecated_term(
  self : MockupWorkspace,
) -> MockupWorkspace {
  let target = self.selected_item
  let items = self.items.map(item => {
    if item.id != target {
      item
    } else {
      let next_score = if item.score.value() < 94 {
        Score::clamped(94)
      } else {
        item.score
      }
      {
        ..item,
        warnings: WarningCount::zero(),
        score: next_score,
        progress: item.progress.complete_all(),
        artifacts: item.artifacts.map(a => { ..a, status: Clean, }),
      }
    }
  })
  let docs = self.docs.map(doc => {
    if doc.id == Spec {
      { ..doc, score: Score::clamped(94), read: true, }
    } else {
      doc
    }
  })
  { ..self, items, docs, active_concept: Pan, }
}

///|
/// Marks a reading packet document as read or unread.
pub fn MockupWorkspace::toggle_doc_read(
  self : MockupWorkspace,
  doc_id : ReviewDocId,
) -> MockupWorkspace {
  let docs = self.docs.map(doc => {
    if doc.id == doc_id {
      { ..doc, read: !doc.read, }
    } else {
      doc
    }
  })
  { ..self, docs, }
}

///|
/// Advances `item_id` to its next stage if all transition guards pass.
pub fn MockupWorkspace::advance_item(
  self : MockupWorkspace,
  item_id : WorkflowItemId,
) -> MockupWorkspace {
  match self.item(item_id) {
    None => self
    Some(item) => {
      let eval = self.evaluate_gates(item)
      match eval.target {
        Some(target) if eval.all_passed() => {
          let items = self.items.map(it => {
            if it.id == item_id {
              { ..it, stage: target, }
            } else {
              it
            }
          })
          { ..self, items, }
        }
        _ => self
      }
    }
  }
}

///|
/// Sends `item_id` back to its previous stage when one exists.
pub fn MockupWorkspace::send_back_item(
  self : MockupWorkspace,
  item_id : WorkflowItemId,
) -> MockupWorkspace {
  match self.item(item_id) {
    None => self
    Some(item) =>
      match self.stage_spec(item.stage).back {
        Some(back) => {
          let items = self.items.map(it => {
            if it.id == item_id {
              { ..it, stage: back, }
            } else {
              it
            }
          })
          { ..self, items, }
        }
        None => self
      }
  }
}

///|
fn MockupWorkspace::with_item_decision(
  self : MockupWorkspace,
  item_id : WorkflowItemId,
  decision : ReviewDecision,
) -> MockupWorkspace {
  let mut replaced = false
  let entries : Array[(WorkflowItemId, ReviewDecision)] = []
  for pair in self.review_decisions {
    if pair.0 == item_id {
      entries.push((item_id, decision))
      replaced = true
    } else {
      entries.push(pair)
    }
  }
  if !replaced {
    entries.push((item_id, decision))
  }
  { ..self, review_decisions: ReadOnlyArray::from_array(entries), }
}

///|
/// Approves the currently selected workflow item from Review when all
/// transition gates pass, recording the actual target stage for that item.
pub fn MockupWorkspace::approve_selected_review(
  self : MockupWorkspace,
) -> MockupWorkspace {
  match self.selected() {
    None => self
    Some(item) => {
      let eval = self.evaluate_gates(item)
      match eval.target {
        Some(target) if eval.all_passed() =>
          self
          .advance_item(item.id)
          .with_item_decision(item.id, Approved(target))
        _ => self
      }
    }
  }
}

///|
/// Sends the currently selected workflow item back from Review when a previous
/// stage exists, recording the actual target stage for that item.
pub fn MockupWorkspace::request_changes_selected_review(
  self : MockupWorkspace,
) -> MockupWorkspace {
  match self.selected() {
    None => self
    Some(item) =>
      match self.stage_spec(item.stage).back {
        Some(back) =>
          self
          .send_back_item(item.id)
          .with_item_decision(item.id, ChangesRequested(back))
        None => self
      }
  }
}

///|
/// Updates the selected workflow preset, reconciling stages and studio state.
pub fn MockupWorkspace::with_preset(
  self : MockupWorkspace,
  preset : WorkflowPreset,
) -> MockupWorkspace {
  let has_security_gate = match preset {
    RegulatedBpmnV1 => true
    OpenSpecSdlcV1 | LightweightRfcV1 => false
    CustomProjectFile => self.has_security_gate
  }
  let include_verify = match preset {
    LightweightRfcV1 => false
    OpenSpecSdlcV1 | RegulatedBpmnV1 => true
    CustomProjectFile => self.include_verify
  }
  let studio_diagram = match preset {
    RegulatedBpmnV1 => BpmnFlow
    OpenSpecSdlcV1 | LightweightRfcV1 | CustomProjectFile => self.studio_diagram
  }
  {
    ..self,
    preset,
    has_security_gate,
    include_verify,
    studio_diagram,
    studio_override_source: None,
    studio_parse_error: None,
  }.reconcile_stages()
}

///|
/// Updates the Verify Gate minimum scorecard score while respecting the policy
/// floor.
pub fn MockupWorkspace::with_min_scorecard(
  self : MockupWorkspace,
  score : Score,
) -> MockupWorkspace {
  let clamped = if score.value() < self.policy_floor.value() {
    self.policy_floor
  } else {
    score
  }
  {
    ..self,
    min_scorecard: clamped,
    studio_override_source: None,
    studio_parse_error: None,
  }
}

///|
/// Toggles the optional Security Gate stage in Workflow Studio.
pub fn MockupWorkspace::toggle_security_gate(
  self : MockupWorkspace,
) -> MockupWorkspace {
  let next = !self.has_security_gate
  let studio_stage = if next {
    SecurityGate
  } else if self.studio_stage == SecurityGate {
    Implement
  } else {
    self.studio_stage
  }
  {
    ..self,
    has_security_gate: next,
    studio_stage,
    studio_override_source: None,
    studio_parse_error: None,
  }.reconcile_stages()
}

///|
/// Generates or returns the editable Workflow Studio source text for the active
/// format.
pub fn MockupWorkspace::studio_source(self : MockupWorkspace) -> String {
  match self.studio_override_source {
    Some(custom) => custom
    None =>
      match self.studio_format {
        Mermaid => {
          let sec = if self.has_security_gate {
            "  Propose --> SecurityGate : spec + ADR\n  SecurityGate --> Implement : PCI sign-off\n"
          } else {
            "  Propose --> Implement : spec + tasks\n"
          }
          let verify = if !self.include_verify {
            "  Implement --> Archived : tasks complete\n"
          } else {
            "  Implement --> VerifyGate : 100% tasks + 0 warnings\n  VerifyGate --> Archived : score >= \{self.min_scorecard.value()}\n"
          }
          "stateDiagram-v2\n  [*] --> Explore\n  Explore --> Propose : intent linked\n\{sec}\{verify}  Archived --> [*]"
        }
        BpmnXml => {
          let sec = if self.has_security_gate {
            "  <exclusiveGateway id=\"SecurityGate\" name=\"Security & Dict Sign-off\"/>\n"
          } else {
            ""
          }
          let verify = if !self.include_verify {
            ""
          } else {
            "  <exclusiveGateway id=\"VerifyGate\" name=\"Scorecard >= \{self.min_scorecard.value()}\"/>\n"
          }
          "<process id=\"\{self.preset.id()}\" isExecutable=\"true\">\n  <startEvent id=\"Explore\"/>\n  <userTask id=\"Propose\" name=\"Propose (OpenSpec)\"/>\n\{sec}  <userTask id=\"Implement\" name=\"Implement\"/>\n\{verify}  <endEvent id=\"Archived\"/>\n</process>"
        }
        ArtifactYaml => {
          let sec_block = if self.has_security_gate {
            "  security_gate:\n    inputs: [adr, data_dictionary, pci_class]\n    outputs: [security_signoff]\n"
          } else {
            ""
          }
          let verify_block = if !self.include_verify {
            ""
          } else {
            "  verify_gate:\n    min_scorecard: \{self.min_scorecard.value()}\n    policy_floor: \{self.policy_floor.value()}\n"
          }
          "workflow: \{self.preset.id()}\nstages:\n  propose:\n    outputs: [proposal.md, design.md, spec.md, tasks.md]\n\{sec_block}  implement:\n    inputs: [proposal.md, design.md, spec.md, tasks.md]\n\{verify_block}"
        }
      }
  }
}

///|
/// Generates the preview `.mission-control/workspace.yaml` excerpt shown in
/// Project Settings.
pub fn MockupWorkspace::config_yaml(self : MockupWorkspace) -> String {
  let stages = self.stages().map(s => s.id.key()).join(", ")
  "workspace: \{self.preset.id()}\nworkflow:\n  preset: \{self.preset.id()}\n  stages: [\{stages}]\n  verify_gate:\n    min_scorecard: \{self.min_scorecard.value()}\n    policy_floor: \{self.policy_floor.value()}"
}
