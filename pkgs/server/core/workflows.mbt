// The workflow of a workspace: the files that give it, the merge of the layers
// with `moonrockz/okf/workflows`, the artifact facts of the packet of a live
// intent item, and the wire forms (SRV-1 through SRV-5). Performs no I/O.

///|
/// The path of the workflow settings file of a workspace.
pub let workflow_settings_file : String = ".mission-control/workflow.toml"

///|
/// The folder of the workflow packs of the workspace layer.
pub let workflow_packs_folder : String = ".mission-control/workflows"

///|
/// The number of pack files of `workflow_packs_folder` that the server reads.
pub let max_workflow_pack_files : Int32 = 64

///|
/// The preset name of the earlier releases for a workflow file of the user.
/// The server uses the default workflow for it, and no pack can have the name.
pub let custom_file_preset : String = "custom-file"

///|
/// The value of the key `preset` of a workflow settings file, or of the
/// section `workflow` of the committed project configuration.
#derive(Eq, Debug)
pub(all) enum PresetSetting {
  /// The name of a workflow.
  Named(@workflows.WorkflowName)
  /// The preset name `custom-file` of the earlier releases, which selects the
  /// default workflow.
  CustomFile
  /// A text that is not the name of a workflow. It selects no workflow.
  Invalid(String)
}

///|
pub extend PresetSetting with Eq::{not_equal, equal}

///|
pub extend PresetSetting with @debug.Debug::{to_repr}

///|
/// Parses the text of the key `preset`.
pub fn PresetSetting::parse(text : String) -> PresetSetting {
  if text == custom_file_preset {
    return CustomFile
  }
  Named(@workflows.WorkflowName::WorkflowName(text)) catch {
    _ => Invalid(text)
  }
}

///|
/// The text of the setting, as the file has it.
pub fn PresetSetting::text(self : PresetSetting) -> String {
  match self {
    Named(name) => name.to_string()
    CustomFile => custom_file_preset
    Invalid(text) => text
  }
}

///|
/// The workflow that the setting selects. `custom-file` selects the default
/// workflow, and a text that is not a workflow name selects none.
pub fn PresetSetting::workflow_name(
  self : PresetSetting,
) -> @workflows.WorkflowName? {
  match self {
    Named(name) => Some(name)
    CustomFile => Some(@workflows.default_workflow_name())
    Invalid(_) => None
  }
}

///|
/// The settings that `.mission-control/workflow.toml` states. A key that the
/// file does not state is `None`, and gives no change to the merge.
#derive(Eq, Debug)
pub(all) struct WorkflowSettings {
  /// The selected workflow.
  preset : PresetSetting?
  /// The score floor.
  min_scorecard : @workflows.ScoreFloor?
  /// The state of the stage `security`.
  require_security_gate : Bool?
  /// The path of the file, or `default` when the workspace has no file.
  origin : String
}

///|
pub extend WorkflowSettings with Eq::{not_equal, equal}

///|
pub extend WorkflowSettings with @debug.Debug::{to_repr}

///|
/// The settings of a workspace that has no workflow settings file.
pub fn WorkflowSettings::none() -> WorkflowSettings {
  {
    preset: None,
    min_scorecard: None,
    require_security_gate: None,
    origin: "default",
  }
}

///|
/// Parses `.mission-control/workflow.toml`, and keeps the fact whether the
/// file states each key (SRV-2). A score floor that is not from 0 through 100
/// gives a note and no setting.
pub fn parse_workflow_settings(
  text : String,
  origin~ : String = workflow_settings_file,
) -> (WorkflowSettings, Array[String]) {
  let notes : Array[String] = []
  let stated : WorkflowSettings = { ..WorkflowSettings::none(), origin, }
  let parsed : @toml.TomlValue? = Some(@toml.parse(text)) catch {
    err => {
      notes.push("Workflow TOML parse error in \{origin}: \{err}")
      None
    }
  }
  guard parsed is Some(TomlTable(root)) else { return (stated, notes) }
  let table : Map[String, @toml.TomlValue] = match root.get("workflow") {
    Some(TomlTable(tbl)) => tbl
    _ => root
  }
  let preset = match table.get("preset") {
    Some(TomlString(name)) => Some(PresetSetting::parse(name))
    _ => None
  }
  let min_scorecard : @workflows.ScoreFloor? = match
    table.get("min_scorecard") {
    Some(TomlInteger(n)) => {
      // The number of the file has 64 bits, and a score floor has 32.
      let floor : @workflows.ScoreFloor? = if n >= 0L && n <= 100L {
        Some(@workflows.ScoreFloor::ScoreFloor(n.to_int())) catch {
          _ => None
        }
      } else {
        None
      }
      if floor is None {
        notes.push("Ignored out-of-range min_scorecard \{n} in \{origin}")
      }
      floor
    }
    _ => None
  }
  let require_security_gate = match table.get("require_security_gate") {
    Some(TomlBoolean(state)) => Some(state)
    _ => None
  }
  ({ preset, min_scorecard, require_security_gate, origin, }, notes)
}

///|
/// One workflow pack file, as the shell read it.
#derive(Eq, Debug)
pub(all) enum WorkflowPackFile {
  /// The path of the file from the workspace root, and its text.
  PackText(path~ : String, text~ : String)
  /// The path of a file that the server did not read, and the reason.
  PackRefused(path~ : String, reason~ : String)
}

///|
pub extend WorkflowPackFile with Eq::{not_equal, equal}

///|
pub extend WorkflowPackFile with @debug.Debug::{to_repr}

///|
/// The path of the file from the workspace root.
pub fn WorkflowPackFile::path(self : WorkflowPackFile) -> String {
  match self {
    PackText(path~, ..) | PackRefused(path~, ..) => path
  }
}

///|
/// The files that give the workflow of a workspace, as the shell read them
/// for one request (SRV-1).
#derive(Eq, Debug)
pub(all) struct WorkflowFiles {
  /// The text of `.mission-control/workflow.toml`, when the file is there.
  settings_text : String?
  /// The section `workflow` of the committed project configuration.
  policy : CommittedWorkflowPolicy
  /// The pack files that the key `use` of the section names, in its order.
  policy_packs : ReadOnlyArray[WorkflowPackFile]
  /// The pack files of `.mission-control/workflows/` in the order of their
  /// names, without the files that the key `use` names.
  workspace_packs : ReadOnlyArray[WorkflowPackFile]
  /// The number of pack files of the folder, when it is more than the limit.
  folder_file_count : Int32?
}

///|
pub extend WorkflowFiles with Eq::{not_equal, equal}

///|
pub extend WorkflowFiles with @debug.Debug::{to_repr}

///|
/// The files of a workspace that has no workflow file.
pub fn WorkflowFiles::none() -> WorkflowFiles {
  {
    settings_text: None,
    policy: CommittedWorkflowPolicy::none(),
    policy_packs: [],
    workspace_packs: [],
    folder_file_count: None,
  }
}

///|
/// A digest of the files for the key of the scorecard cache (SRV-6). A change
/// of the text of a file, of the reason of a refused file, of the list of the
/// files or of the section `workflow` changes the digest.
pub fn WorkflowFiles::digest(self : WorkflowFiles) -> String {
  let hash = (text : String) => raw_byte_fingerprint(@utf8.encode(text))
  let entries : Array[(String, String)] = [
    (
      "settings",
      match self.settings_text {
        Some(text) => hash(text)
        None => "missing"
      },
    ),
  ]
  let add_pack = (label : String, file : WorkflowPackFile) => {
    match file {
      PackText(path~, text~) => entries.push(("\{label}:\{path}", hash(text)))
      PackRefused(path~, reason~) =>
        entries.push(("\{label}:\{path}", "refused:\{reason}"))
    }
  }
  match self.policy {
    NotReadable(file~, problem~, ..) =>
      entries.push(
        ("policy-not-readable", "\{file}\n\{problem.key}\n\{problem.message}"),
      )
    Loaded(preset~, uses~, problems~) => {
      match preset {
        NotStated => ()
        Stated(text~, file~) =>
          entries.push(("policy-preset", "\{file}\n\{text}"))
        NotText(file~) => entries.push(("policy-preset-not-text", file))
      }
      for path in uses {
        entries.push(("policy-use", path))
      }
      for problem in problems {
        entries.push(
          (
            "policy-problem",
            "\{problem.key}\n\{problem.file}\n\{problem.message}",
          ),
        )
      }
      for file in self.policy_packs {
        add_pack("policy-pack", file)
      }
    }
  }
  for file in self.workspace_packs {
    add_pack("workspace-pack", file)
  }
  if self.folder_file_count is Some(count) {
    entries.push(("folder-files", count.to_string()))
  }
  PolicySignature::from_entries(entries[:]).as_str()
}

///|
/// The names of the pack files of `workflow_packs_folder` that the server
/// reads, from the names of the entries of the folder: each name with the
/// extension `.yaml`, in the order of the names, and not more than
/// `max_workflow_pack_files`. The second part is the number of such names
/// when the folder has more than the limit.
pub fn workflow_pack_file_names(
  names : ArrayView[String],
) -> (Array[String], Int32?) {
  let packs = names.iter().filter(name => name.has_suffix(".yaml")).collect()
  packs.sort_by((a, b) => a.lexical_compare(b))
  if packs.length() > max_workflow_pack_files {
    (packs[:max_workflow_pack_files].to_owned(), Some(packs.length()))
  } else {
    (packs, None)
  }
}

///|
fn workflow_pack_invalid(
  path : String,
  reason : String,
) -> @app.WireWorkflowProblem {
  {
    code: PackInvalid,
    message: "the server cannot use the workflow pack file `\{path}`: \{reason}",
    source: Some(PackFile(path)),
  }
}

///|
/// The packs of the files that parse. Each other file gives a problem: a
/// `PackInvalid` problem for a file that the server did not read or that does
/// not parse, and a `NameConflict` problem for a pack with the name
/// `custom-file`.
fn usable_workflow_packs(
  files : ReadOnlyArray[WorkflowPackFile],
  problems : Array[@app.WireWorkflowProblem],
) -> Array[@workflows.SourcedPack] {
  let packs : Array[@workflows.SourcedPack] = []
  for file in files {
    match file {
      PackRefused(path~, reason~) =>
        problems.push(workflow_pack_invalid(path, reason))
      PackText(path~, text~) => {
        let pack = @workflows.WorkflowPack::parse(text) catch {
          err => {
            problems.push(workflow_pack_invalid(path, err.message()))
            continue
          }
        }
        if pack.name().to_string() == custom_file_preset {
          problems.push({
            code: NameConflict,
            message: "the workflow pack file `\{path}` has the name `\{custom_file_preset}`, which the server keeps for the default workflow; the server uses no pack of the file",
            source: Some(PackFile(path)),
          })
          continue
        }
        let pack_path = @workflows.PackPath::PackPath(path) catch {
          _ => {
            problems.push(workflow_pack_invalid(path, "the path is blank"))
            continue
          }
        }
        packs.push(@workflows.SourcedPack(pack, pack_path))
      }
    }
  }
  packs
}

///|
/// The preset of the policy root for the merge, from the key `preset` of the
/// section `workflow`. A value that is not the name of a workflow, and a
/// section that the server cannot read, do not give `NoPreset`: the merge
/// then uses the default workflow, and the workspace layer selects no
/// workflow. `custom-file` names the default workflow.
fn resolved_policy_preset(
  policy : CommittedWorkflowPolicy,
) -> @workflows.PolicyPreset {
  match policy {
    NotReadable(..) => Invalid(PolicyNotReadable)
    Loaded(preset~, ..) =>
      match preset {
        NotStated => NoPreset
        NotText(..) => Invalid(NotAText)
        Stated(text~, ..) =>
          match PresetSetting::parse(text) {
            Named(name) => Named(name)
            CustomFile => Named(@workflows.default_workflow_name())
            Invalid(text) => Invalid(NotAName(text))
          }
      }
  }
}

///|
/// The workflow of a workspace for one evaluation: the settings that the
/// workspace states, the effective workflow, and the problems that the merge
/// does not see.
pub struct WorkspaceWorkflow {
  /// The settings that the workflow settings file states.
  settings : WorkflowSettings
  /// The effective workflow after the merge of the layers. It has a wire form.
  effective : @workflows.EffectiveWorkflow
  /// The problems of the files and of the settings: a file that the server
  /// cannot use, a key that the section `workflow` does not have, a pack with
  /// the name `custom-file`, and a preset that is not a workflow name.
  file_problems : ReadOnlyArray[@app.WireWorkflowProblem]
  /// The committed configuration file that failed to load/parse for the
  /// workflow policy (and not a post-parse schema error on the `workflow`
  /// key), if any.
  unloaded_policy_file : String?
  /// The notes of the settings file for `policy_notes` of the reply.
  notes : ReadOnlyArray[String]
}

///|
/// The workflow of a workspace from its files.
pub fn WorkspaceWorkflow::of_files(files : WorkflowFiles) -> WorkspaceWorkflow {
  let (settings, notes) = match files.settings_text {
    Some(text) => parse_workflow_settings(text)
    None => (WorkflowSettings::none(), [])
  }
  build_workspace_workflow(settings, notes, files)
}

///|
/// The workflow of a workspace that has only the settings, with no workflow
/// pack and no policy of the policy root.
pub fn WorkspaceWorkflow::of_settings(
  settings : WorkflowSettings,
) -> WorkspaceWorkflow {
  build_workspace_workflow(settings, [], WorkflowFiles::none())
}

///|
/// The workflow of a workspace that has no workflow file: `openspec-sdlc-v1`.
pub fn WorkspaceWorkflow::default() -> WorkspaceWorkflow {
  WorkspaceWorkflow::of_settings(WorkflowSettings::none())
}

///|
fn security_stage_id() -> @workflows.StageId? {
  Some(@workflows.StageId::StageId("security")) catch {
    _ => None
  }
}

///|
fn build_workspace_workflow(
  settings : WorkflowSettings,
  notes : Array[String],
  files : WorkflowFiles,
) -> WorkspaceWorkflow {
  let problems : Array[@app.WireWorkflowProblem] = []
  let push_section_problem = (problem : WorkflowSectionProblem) => {
    problems.push({
      code: PackInvalid,
      message: problem.message,
      source: Some(Setting(file=problem.file, key=problem.key)),
    })
  }
  match files.policy {
    Loaded(problems=section_problems, ..) =>
      for problem in section_problems {
        push_section_problem(problem)
      }
    NotReadable(problem~, ..) => push_section_problem(problem)
  }
  if files.folder_file_count is Some(count) {
    problems.push({
      code: PackInvalid,
      message: "the folder `\{workflow_packs_folder}` has \{count} files with the extension `.yaml`, and the server reads only the first \{max_workflow_pack_files} in the order of the names",
      source: Some(PackFile(workflow_packs_folder)),
    })
  }
  // When the committed configuration cannot be read, ignore any policy packs
  // passed alongside it so no partially loaded or stale policy pack can take
  // effect.
  let policy_packs = match files.policy {
    Loaded(..) => usable_workflow_packs(files.policy_packs, problems)
    NotReadable(..) => []
  }
  let workspace_packs = usable_workflow_packs(files.workspace_packs, problems)
  if files.policy is Loaded(preset=Stated(text~, file~), ..) &&
    PresetSetting::parse(text) is Invalid(_) {
    problems.push({
      code: PackInvalid,
      message: "the key `workflow.preset` of `\{file}` has the value `\{text}`, which is not the name of a workflow",
      source: Some(Setting(file~, key="workflow.preset")),
    })
  }
  let workspace_preset : @workflows.WorkflowName? = match settings.preset {
    Some(Invalid(text)) => {
      problems.push({
        code: NotUsable,
        message: "the setting `preset` of `\{settings.origin}` has the value `\{text}`, which is not the name of a workflow",
        source: Some(Setting(file=settings.origin, key="preset")),
      })
      None
    }
    Some(preset) => preset.workflow_name()
    None => None
  }
  let policy = @workflows.PolicyLayer(
    preset=resolved_policy_preset(files.policy),
    packs=policy_packs[:],
  )
  let changes : Array[@workflows.Setting] = []
  if settings.min_scorecard is Some(floor) {
    changes.push(
      @workflows.Setting(
        FloorOf(floor),
        file=settings.origin,
        key="min_scorecard",
      ),
    )
  }
  let merge_with = (changes : Array[@workflows.Setting]) => {
    @workflows.merge(
      policy~,
      workspace=@workflows.WorkspaceLayer(
        preset?=workspace_preset,
        packs=workspace_packs[:],
        settings=changes[:],
      ),
    )
  }
  let merged = match (settings.require_security_gate, security_stage_id()) {
    (Some(enabled), Some(security)) => {
      let with_state = [
        ..changes,
        @workflows.Setting(
          StageState(security, enabled),
          file=settings.origin,
          key="require_security_gate",
        ),
      ]
      if enabled {
        merge_with(with_state)
      } else {
        // `Settings` writes the key at each save. So the value `false` for a
        // workflow without the stage is no change and no problem (SRV-2).
        let plain = merge_with(changes)
        if plain.stage(security) is Some(_) {
          merge_with(with_state)
        } else {
          plain
        }
      }
    }
    _ => merge_with(changes)
  }
  // The contracts check each value with their own constructors (WIRE-2). A
  // law keeps the checks equal. If a pack has a value that only one of them
  // accepts, the server uses the default workflow and says so.
  let effective = try
    wire_effective_workflow(merged, [], kind => kind.default_label())
  catch {
    err => {
      problems.push({
        code: NotUsable,
        message: "the workflow `\{merged.name}` has no wire form, so the server uses the default workflow: \{err.message()}",
        source: None,
      })
      @workflows.merge()
    }
  } noraise {
    _ => merged
  }
  let unloaded_policy_file = match files.policy {
    NotReadable(file~, cause=LoadFailed, ..) => Some(file)
    NotReadable(cause=SchemaError, ..) | Loaded(..) => None
  }
  {
    settings,
    effective,
    file_problems: ReadOnlyArray::from_array(problems),
    unloaded_policy_file,
    notes: ReadOnlyArray::from_array(notes),
  }
}

///|
fn security_stage_is_on(effective : @workflows.EffectiveWorkflow) -> Bool {
  match security_stage_id() {
    Some(security) =>
      match effective.stage(security) {
        Some(stage) => stage.enabled
        None => false
      }
    None => false
  }
}

///|
/// The workflow settings of the reply (the wire form of the settings). A key
/// has the value that the settings file states, or the value of the effective
/// workflow when the file does not state the key or states a preset that is
/// not the name of a workflow.
pub fn WorkspaceWorkflow::config_to_wire(
  self : WorkspaceWorkflow,
) -> @app.WireWorkflowConfig {
  let settings = self.settings
  {
    preset: match settings.preset {
      Some(Named(_) | CustomFile as preset) => preset.text()
      Some(Invalid(_)) | None => self.effective.name.to_string()
    },
    min_scorecard: match settings.min_scorecard {
      Some(floor) => floor.to_int()
      None => self.effective.score_floor.value.to_int()
    },
    require_security_gate: settings.require_security_gate.unwrap_or(
      security_stage_is_on(self.effective),
    ),
    source_origin: settings.origin,
  }
}

///|
/// True when `save_workspace_workflow` accepts the preset: the name of a
/// built-in workflow pack, `custom-file`, or the name of a workflow pack of
/// the files that the server can use. The server can use a pack when the
/// merge of the files selects it, with the workflow that the policy root
/// names. So a name that the policy root names and that no pack of the
/// policy root has is not accepted.
pub fn WorkflowFiles::accepts_preset(
  self : WorkflowFiles,
  preset : String,
) -> Bool {
  let name = match PresetSetting::parse(preset) {
    CustomFile => return true
    Invalid(_) => return false
    Named(name) => name
  }
  if @workflows.builtin_definition(name) is Some(_) {
    return true
  }
  let problems : Array[@app.WireWorkflowProblem] = []
  let policy = match self.policy {
    Loaded(..) => usable_workflow_packs(self.policy_packs, problems)
    NotReadable(..) => []
  }
  let workspace = usable_workflow_packs(self.workspace_packs, problems)
  // The merge selects the wanted workflow when its packs are usable and the
  // policy root permits the selection, and a different workflow when not.
  @workflows.merge(
    policy=@workflows.PolicyLayer(
      preset=resolved_policy_preset(self.policy),
      packs=policy[:],
    ),
    workspace=@workflows.WorkspaceLayer(preset=name, packs=workspace[:]),
  ).name ==
  name
}

///|
/// The score floor that the gates use: the score floor of the effective
/// workflow (SRV-5).
pub fn WorkspaceWorkflow::score_floor(self : WorkspaceWorkflow) -> Int32 {
  self.effective.score_floor.value.to_int()
}

///|
/// True when the effective workflow has the stage `security`, and it is on.
pub fn WorkspaceWorkflow::security_gate(self : WorkspaceWorkflow) -> Bool {
  security_stage_is_on(self.effective)
}

///|
/// The next stage of an item in this stage: the end of the first effective
/// transition from the stage. `None` when the text is not a stage of the
/// workflow, when the stage is off, and when the stage has no transition.
pub fn WorkspaceWorkflow::next_stage(
  self : WorkspaceWorkflow,
  stage : String,
) -> String? {
  let id = @workflows.StageId::StageId(stage) catch { _ => return None }
  self.effective.next_stage(id).map(next => next.to_string())
}

///|
fn wire_workflow_source(
  source : @workflows.StepSource,
) -> @app.WireWorkflowSource raise @app.WireWorkflowError {
  match source {
    BuiltIn(name) =>
      BuiltIn(@app.WireWorkflowName::WireWorkflowName(name.to_string()))
    PackFile(path) => PackFile(path.to_string())
    Setting(file~, key~) => Setting(file~, key~)
  }
}

///|
fn wire_workflow_step(
  step : @workflows.MergeStep,
) -> @app.WireWorkflowStep raise @app.WireWorkflowError {
  {
    layer: match step.layer {
      Preset => Preset
      PolicyRoot => PolicyRoot
      Workspace => Workspace
    },
    source: wire_workflow_source(step.source),
    change: match step.change {
      Defined => Defined
      EntryAdded => EntryAdded
      ProducerSet(producer) => ProducerSet(producer.to_string())
      Waived => Waived
      ScoreFloorSet(floor) =>
        ScoreFloorSet(@app.WireScoreFloor::WireScoreFloor(floor.to_int()))
      StageTurnedOn => StageTurnedOn
      StageTurnedOff => StageTurnedOff
      MarkSet(mark) => MarkSet(mark)
    },
    result: match step.result {
      Applied => Applied
      Refused(NotOverridable) => Refused(NotOverridable)
      Refused(MarkNotPermitted) => Refused(MarkNotPermitted)
      Refused(InitialStage) => Refused(InitialStage)
      NotApplied(SameValue) => NotApplied(SameValue)
    },
  }
}

///|
fn wire_workflow_steps(
  steps : ReadOnlyArray[@workflows.MergeStep],
) -> ReadOnlyArray[@app.WireWorkflowStep] raise @app.WireWorkflowError {
  let out : Array[@app.WireWorkflowStep] = []
  for step in steps {
    out.push(wire_workflow_step(step))
  }
  ReadOnlyArray::from_array(out)
}

///|
fn wire_artifact_kind(
  kind : @workflows.ArtifactKind,
  label : (@workflows.ArtifactKind) -> String,
) -> @app.WireArtifactKind raise @app.WireWorkflowError {
  { iri: @app.WireIri::WireIri(kind.to_string()), label: label(kind), }
}

///|
fn wire_contract_entries(
  entries : ReadOnlyArray[@workflows.EffectiveEntry],
  label : (@workflows.ArtifactKind) -> String,
) -> ReadOnlyArray[@app.WireContractEntry] raise @app.WireWorkflowError {
  let out : Array[@app.WireContractEntry] = []
  for entry in entries {
    out.push({
      artifact_kind: wire_artifact_kind(entry.kind, label),
      producer: entry.producer.map(producer => producer.to_string()),
      overridable: entry.overridable,
      waived: entry.waived,
      steps: wire_workflow_steps(entry.steps),
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
fn wire_problem_code(
  code : @workflows.ProblemCode,
) -> @app.WireWorkflowProblemCode {
  match code {
    OverrideRefused => OverrideRefused
    ChangeRefused => ChangeRefused
    ChangeNotApplied => ChangeNotApplied
    NameConflict => NameConflict
    NotUsable => NotUsable
    PolicyNotApplied => PolicyNotApplied
  }
}

///|
/// The wire form of an effective workflow, with the problems of the files
/// before the problems of the merge, the gates of the gate policy, and a
/// label for each kind.
fn wire_effective_workflow(
  effective : @workflows.EffectiveWorkflow,
  file_problems : ReadOnlyArray[@app.WireWorkflowProblem],
  label : (@workflows.ArtifactKind) -> String,
) -> @app.WireEffectiveWorkflow raise @app.WireWorkflowError {
  let stages : Array[@app.WireWorkflowStage] = []
  for stage in effective.stages {
    stages.push({
      id: @app.WireStageId::WireStageId(stage.id.to_string()),
      label: stage.label,
      enabled: stage.enabled,
      overridable: stage.overridable,
      steps: wire_workflow_steps(stage.steps),
      requires: wire_contract_entries(stage.requires, label),
      produces: wire_contract_entries(stage.produces, label),
    })
  }
  let transitions : Array[@app.WireStageTransition] = []
  for transition in effective.transitions {
    transitions.push({
      from: @app.WireStageId::WireStageId(transition.from.to_string()),
      to: @app.WireStageId::WireStageId(transition.to.to_string()),
    })
  }
  let problems : Array[@app.WireWorkflowProblem] = file_problems
    .iter()
    .collect()
  for problem in effective.problems {
    problems.push({
      code: wire_problem_code(problem.code),
      message: problem.message,
      source: match problem.sources {
        [first, ..] => Some(wire_workflow_source(first))
        [] => None
      },
    })
  }
  let gates : Array[@app.WireWorkflowGate] = default_gate_specs
    .iter()
    .map(spec => {
      let gate : @app.WireWorkflowGate = {
        name: spec.name,
        in_allow: spec.in_allow,
      }
      gate
    })
    .collect()
  @app.WireEffectiveWorkflow::WireEffectiveWorkflow(
    name=@app.WireWorkflowName::WireWorkflowName(effective.name.to_string()),
    title=effective.title,
    score_floor={
      value: @app.WireScoreFloor::WireScoreFloor(
        effective.score_floor.value.to_int(),
      ),
      overridable: effective.score_floor.overridable,
      steps: wire_workflow_steps(effective.score_floor.steps),
    },
    stages=ReadOnlyArray::from_array(stages),
    transitions=ReadOnlyArray::from_array(transitions),
    gates=ReadOnlyArray::from_array(gates),
    problems=ReadOnlyArray::from_array(problems),
  )
}

///|
/// The label of each artifact kind of a reply: the preferred label of the
/// concept with the IRI of the kind in a dictionary of the workspace, or the
/// default label of the kind when no dictionary has the concept.
pub fn artifact_kind_labels(
  dict : @app.WorkspaceDictionary,
) -> (@workflows.ArtifactKind) -> String {
  let labels : Map[String, String] = Map([])
  for concept in dict.concepts {
    if !concept.pref_label.trim().is_empty() && !labels.contains(concept.iri) {
      labels[concept.iri] = concept.pref_label
    }
  }
  kind => {
    match labels.get(kind.to_string()) {
      Some(label) => label
      None => kind.default_label()
    }
  }
}

///|
/// The effective workflow of the reply (WIRE-1).
pub fn WorkspaceWorkflow::to_wire(
  self : WorkspaceWorkflow,
  label~ : (@workflows.ArtifactKind) -> String,
) -> @app.WireEffectiveWorkflow {
  wire_effective_workflow(self.effective, self.file_problems, label) catch {
    // The build of the value made the same wire form with the default labels.
    // A label is text that the wire types do not check.
    _ => abort("the effective workflow of a workspace has a wire form")
  }
}

///|
/// One artifact fact of the packet of a live intent item, with the workspace
/// path of its document.
pub struct PacketArtifactFact {
  fact : @workflows.ArtifactFact
  path : String
}

///|
/// The kind of the artifact fact that a document of a packet gives (SRV-4).
/// A requirements specification with the baseline `Current` and a custom
/// role give no fact.
fn packet_kind_name(role : @app.WireArtifactRole) -> String? {
  match role {
    Proposal => Some("proposal")
    Design => Some("design")
    RequirementsSpecification(Proposed) => Some("requirements-specification")
    Tasks => Some("task-list")
    RequirementsSpecification(Current) | Custom(_) => None
  }
}

///|
/// The kinds that the packet of a live intent item can state: the tracked
/// kinds of the evaluation of a contract (SRV-4).
pub fn packet_tracked_kinds() -> Array[@workflows.ArtifactKind] {
  let kinds : Array[@workflows.ArtifactKind] = []
  for name in ["proposal", "design", "requirements-specification", "task-list"] {
    if (Some(@workflows.ArtifactKind::ArtifactKind(name)) catch { _ => None })
      is Some(kind) {
      kinds.push(kind)
    }
  }
  kinds
}

///|
/// The artifact facts of the packet of a live intent item (SRV-4): one fact
/// for each document whose role is a proposal, a design, a proposed
/// requirements specification or a task list. The artifact is the IRI that `subject_iri` gives for the
/// workspace path of the document, the work item is the item, the origin is
/// the built-in origin, and the fact has no producer and no end.
pub fn packet_artifact_facts(
  item : @app.WireIntentItem,
  subject_iri~ : (String) -> @rdf.Iri,
  observed~ : @okf.Instant,
) -> Array[PacketArtifactFact] {
  let facts : Array[PacketArtifactFact] = []
  let work_item = @rdf.Iri::Iri(item.id) catch { _ => return facts }
  for document in item.packet.documents {
    guard packet_kind_name(document.role) is Some(name) else { continue }
    let kind = @workflows.ArtifactKind::ArtifactKind(name) catch {
      _ => continue
    }
    let fact = @workflows.ArtifactFact::ArtifactFact(
      artifact=subject_iri(document.path),
      kind~,
      work_item~,
      origin=BuiltIn,
      observed~,
    ) catch {
      _ => continue
    }
    facts.push({ fact, path: document.path, })
  }
  facts
}

///|
fn wire_status_entries(
  entries : ReadOnlyArray[@workflows.EntryStatus],
  paths : Map[String, String],
  label : (@workflows.ArtifactKind) -> String,
) -> ReadOnlyArray[@app.WireStatusEntry] raise @app.WireWorkflowError {
  let out : Array[@app.WireStatusEntry] = []
  for entry in entries {
    let artifacts : Array[@app.WireContractArtifact] = []
    for fact in entry.artifacts {
      let text = fact.artifact.as_str()
      // The IRI of an artifact is an IRI of `moonrockz/rdf`, and a law
      // compares that check with the check of the contracts. An artifact
      // that only one of them accepts is not in the reply.
      guard (Some(@app.WireIri::WireIri(text)) catch { _ => None }) is Some(iri) else {
        continue
      }
      artifacts.push({
        iri,
        path: paths.get(text),
        origin: origin_to_wire(fact.origin),
      })
    }
    out.push({
      artifact_kind: wire_artifact_kind(entry.kind, label),
      status: match entry.status {
        Present => Present
        Stale => Stale
        Missing =>
          Missing(
            match entry.detail {
              Some(ProducerExpected(producer)) =>
                Some(ProducerExpected(producer.to_string()))
              None => None
            },
          )
        NotTracked => NotTracked
      },
      artifacts: ReadOnlyArray::from_array(artifacts),
    })
  }
  ReadOnlyArray::from_array(out)
}

///|
/// The contract of the stage of a live intent item (SRV-3): the status of
/// each required kind and of each produced kind, from the artifact facts of
/// the item. `StageNotInWorkflow` when the effective workflow does not have
/// the stage, or the stage is off.
pub fn WorkspaceWorkflow::item_contract(
  self : WorkspaceWorkflow,
  item : @app.WireIntentItem,
  facts~ : ArrayView[PacketArtifactFact],
  time~ : @okf.Instant,
  label~ : (@workflows.ArtifactKind) -> String,
) -> @app.WireItemContract {
  let stage = @workflows.StageId::StageId(item.stage) catch {
    _ => return StageNotInWorkflow
  }
  // An item whose identifier is not an IRI has no fact. The statuses of an
  // evaluation without a fact are the same for each work item.
  let work_item = @rdf.Iri::Iri(item.id) catch { _ => @rdf.Iri::rdf_type() }
  let paths : Map[String, String] = Map([])
  for packet_fact in facts {
    paths[packet_fact.fact.artifact.as_str()] = packet_fact.path
  }
  let evaluation = self.effective.evaluate(
    stage,
    work_item~,
    facts=facts.iter().map(packet_fact => packet_fact.fact).collect()[:],
    tracked=packet_tracked_kinds()[:],
    time~,
  )
  match evaluation {
    StageNotInWorkflow => StageNotInWorkflow
    Evaluated(statuses) =>
      try
        @app.WireItemContract::Evaluated(
          requires=wire_status_entries(statuses.requires, paths, label),
          produces=wire_status_entries(statuses.produces, paths, label),
        )
      catch {
        // Each kind of a status entry is a kind of the effective workflow,
        // and the build of the workflow made the wire form of each of them.
        _ => abort("a kind of the effective workflow has a wire form")
      } noraise {
        contract => contract
      }
  }
}
