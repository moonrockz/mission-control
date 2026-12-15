// The merge of the layers (LAYER-1, LAYER-2, LAYER-3). It never raises: each
// input gives an effective workflow, and a pack or a change that the merge
// cannot use becomes a problem of that workflow.

///|
/// A pack of a caller, with the path of its file.
#derive(Eq, Debug)
pub struct SourcedPack {
  pack : WorkflowPack
  path : PackPath
}

///|
/// Makes a pack of a caller.
pub fn SourcedPack::SourcedPack(
  pack : WorkflowPack,
  path : PackPath,
) -> SourcedPack {
  { pack, path, }
}

///|
/// Why the preset of the policy root gives no workflow name.
#derive(Eq, Debug)
pub(all) enum InvalidPreset {
  /// The value is this text, which is not the name of a workflow.
  NotAName(String)
  /// The value is not a text.
  NotAText
  /// The caller cannot read the workflow policy of the policy root, so it
  /// cannot know if the policy root names a workflow.
  PolicyNotReadable
}

///|
/// What the policy root states for the workflow of a workspace.
#derive(Eq, Debug)
pub(all) enum PolicyPreset {
  /// The policy root names no workflow.
  NoPreset
  /// The policy root names this workflow.
  Named(WorkflowName)
  /// The policy root gives no workflow name, and it is not known to name no
  /// workflow: the value is not the name of a workflow, or the caller cannot
  /// read the policy. The merge then uses the default workflow, and the
  /// workspace layer cannot select a workflow.
  Invalid(InvalidPreset)
}

///|
/// The policy preset for the name of a workflow that the policy root can
/// name: `Named` for a name, and `NoPreset` for `None`.
pub fn PolicyPreset::of_name(name : WorkflowName?) -> PolicyPreset {
  match name {
    Some(name) => Named(name)
    None => NoPreset
  }
}

///|
/// The workflow policy of the policy root: what it states for the workflow,
/// and its packs in the order of the configuration.
#derive(Eq, Debug)
pub struct PolicyLayer {
  preset : PolicyPreset
  packs : ReadOnlyArray[SourcedPack]
}

///|
/// Makes the workflow policy of the policy root.
pub fn PolicyLayer::PolicyLayer(
  preset~ : PolicyPreset = NoPreset,
  packs~ : ArrayView[SourcedPack] = [],
) -> PolicyLayer {
  { preset, packs: ReadOnlyArray::from_array(packs.to_owned()), }
}

///|
/// A change that a setting of the workspace asks for.
#derive(Eq, Debug)
pub(all) enum SettingValue {
  /// The score floor.
  FloorOf(ScoreFloor)
  /// The state of a stage: true turns the stage on.
  StageState(StageId, Bool)
}

///|
/// One setting of the workspace layer, with the file and the key that state
/// it. The two texts are labels for reports.
#derive(Eq, Debug)
pub struct Setting {
  value : SettingValue
  file : String
  key : String
}

///|
/// Makes a setting of the workspace layer.
pub fn Setting::Setting(
  value : SettingValue,
  file~ : String,
  key~ : String,
) -> Setting {
  { value, file, key, }
}

///|
/// The workspace layer: the workflow that it selects, its packs, and its
/// settings in the order in which the merge applies them.
#derive(Eq, Debug)
pub struct WorkspaceLayer {
  preset : WorkflowName?
  packs : ReadOnlyArray[SourcedPack]
  settings : ReadOnlyArray[Setting]
}

///|
/// Makes the workspace layer.
pub fn WorkspaceLayer::WorkspaceLayer(
  preset? : WorkflowName,
  packs~ : ArrayView[SourcedPack] = [],
  settings~ : ArrayView[Setting] = [],
) -> WorkspaceLayer {
  {
    preset,
    packs: ReadOnlyArray::from_array(packs.to_owned()),
    settings: ReadOnlyArray::from_array(settings.to_owned()),
  }
}

///|
/// Who gave a pack. It decides the right to a name and the permits.
priv enum PackOwner {
  BuiltInOwner
  PolicyOwner
  WorkspaceOwner
}

///|
priv struct Registered {
  pack : WorkflowPack
  owner : PackOwner
  source : StepSource
}

///|
fn Registered::layer(self : Registered) -> Layer {
  match (self.pack, self.owner) {
    (Defines(_), _) => Preset
    (Changes(_), WorkspaceOwner) => Workspace
    (Changes(_), _) => PolicyRoot
  }
}

///|
/// Why a selected workflow cannot be used.
priv enum NotUsableReason {
  NoSuchPack
  NoSuchBase(pack~ : WorkflowName, base~ : WorkflowName)
  Cycle(Array[WorkflowName])
  ChainTooLong
  /// The policy root names the workflow, and the pack `pack` of the policy
  /// root extends the pack `base` of the workspace layer.
  WorkspaceInPolicyChain(pack~ : Registered, base~ : Registered)
}

///|
/// The longest chain of packs, from the selected pack to its definition.
let max_chain_length : Int32 = 8

///|
/// Maximum nesting depth of nested child workflows (root is depth 0).
pub let max_nested_depth : Int32 = 8

///|
/// Maximum total distinct resolved workflows (root plus all normalized `children`).
pub let max_resolved_workflows : Int32 = 64

///|
/// Maximum total stages across root and all normalized `children`.
pub let max_total_stages : Int32 = 512

///|
/// Maximum total stage steps across root and all normalized `children`.
pub let max_total_steps : Int32 = 2048

///|
/// The packs that the merge can use, by name.
priv struct Registry {
  packs : Map[WorkflowName, Registered]
  /// True when the policy root names a workflow, also with a value that is
  /// not the name of a workflow, and when the caller cannot read the policy
  /// of the policy root. A pack of the policy root then extends only
  /// a built-in pack or a pack of the policy root: a pack of the workspace
  /// layer is not the base of a pack of the policy root in a chain, and it
  /// does not make a change pack of the policy root eligible.
  policy_selects : Bool
}

///|
fn names_of(sources : ArrayView[StepSource]) -> String {
  sources.iter().map(s => s.describe()).collect().join(", ")
}

///|
/// The groups of packs with one name, in the order of the first pack of each
/// group.
fn group_by_name(
  packs : ReadOnlyArray[SourcedPack],
) -> Array[(WorkflowName, Array[SourcedPack])] {
  let groups : Array[(WorkflowName, Array[SourcedPack])] = []
  for sourced in packs {
    let name = sourced.pack.name()
    match groups.iter().find_first(g => g.0 == name) {
      Some(group) => group.1.push(sourced)
      None => groups.push((name, [sourced]))
    }
  }
  groups
}

///|
/// Gives each name to the pack with the right to it (LAYER-2): a built-in
/// pack, then a pack of the policy root, then a pack of the workspace layer.
fn Registry::build(
  policy : PolicyLayer,
  workspace : WorkspaceLayer,
  problems : Array[WorkflowProblem],
  builtins : ReadOnlyArray[Definition],
) -> Registry {
  let packs : Map[WorkflowName, Registered] = Map([])
  for definition in builtins {
    packs[definition.name] = {
      pack: Defines(definition),
      owner: BuiltInOwner,
      source: BuiltIn(definition.name),
    }
  }
  // The names of the packs of the policy root, also of the ones that the
  // merge does not use, with their sources.
  let policy_names : Array[(WorkflowName, Array[StepSource])] = []
  for group in group_by_name(policy.packs) {
    let (name, members) = group
    let sources : Array[StepSource] = members.map(m => PackFile(m.path))
    if packs.get(name) is Some(taken) {
      problems.push({
        code: NameConflict,
        message: "\{names_of(sources)} of the policy root cannot have the name `\{name}` of \{taken.source.describe()}; the merge does not use it",
        sources: ReadOnlyArray::from_array([..sources, taken.source]),
      })
      continue
    }
    policy_names.push((name, sources))
    if members.length() > 1 {
      problems.push({
        code: NameConflict,
        message: "\{names_of(sources)} of the policy root have the one name `\{name}`; the merge uses none of them",
        sources: ReadOnlyArray::from_array(sources),
      })
      continue
    }
    packs[name] = {
      pack: members[0].pack,
      owner: PolicyOwner,
      source: PackFile(members[0].path),
    }
  }
  for group in group_by_name(workspace.packs) {
    let (name, members) = group
    let sources : Array[StepSource] = members.map(m => PackFile(m.path))
    if policy_names.iter().find_first(p => p.0 == name) is Some(taken) {
      problems.push({
        code: NameConflict,
        message: "\{names_of(sources)} of the workspace cannot have the name `\{name}` of \{names_of(taken.1)} of the policy root; the merge does not use it",
        sources: ReadOnlyArray::from_array([..sources, ..taken.1]),
      })
      continue
    }
    if packs.get(name) is Some(taken) {
      problems.push({
        code: NameConflict,
        message: "\{names_of(sources)} of the workspace cannot have the name `\{name}` of \{taken.source.describe()}; the merge does not use it",
        sources: ReadOnlyArray::from_array([..sources, taken.source]),
      })
      continue
    }
    if policy.preset == Named(name) {
      problems.push({
        code: NameConflict,
        message: "\{names_of(sources)} of the workspace cannot have the name `\{name}`, because the policy root selects that workflow; the merge does not use it",
        sources: ReadOnlyArray::from_array(sources),
      })
      continue
    }
    if members.length() > 1 {
      problems.push({
        code: NameConflict,
        message: "\{names_of(sources)} of the workspace have the one name `\{name}`; the merge uses none of them",
        sources: ReadOnlyArray::from_array(sources),
      })
      continue
    }
    packs[name] = {
      pack: members[0].pack,
      owner: WorkspaceOwner,
      source: PackFile(members[0].path),
    }
  }
  { packs, policy_selects: !(policy.preset is NoPreset), }
}

///|
/// The chain of a workflow: its definition first, and the selected pack last.
/// When the policy root names a workflow, a chain in which a pack of the
/// policy root extends a pack of the workspace layer cannot be used.
fn Registry::chain(
  self : Registry,
  name : WorkflowName,
) -> Result[Array[Registered], NotUsableReason] {
  let chain : Array[Registered] = []
  let seen : Array[WorkflowName] = []
  let mut current = name
  while true {
    if seen.contains(current) {
      return Err(Cycle([..seen, current]))
    }
    guard self.packs.get(current) is Some(registered) else {
      return Err(
        match seen.last() {
          Some(pack) => NoSuchBase(pack~, base=current)
          None => NoSuchPack
        },
      )
    }
    if self.policy_selects &&
      registered.owner is WorkspaceOwner &&
      chain.last() is Some({ owner: PolicyOwner, .. } as pack) {
      return Err(WorkspaceInPolicyChain(pack~, base=registered))
    }
    chain.push(registered)
    seen.push(current)
    if chain.length() > max_chain_length {
      return Err(ChainTooLong)
    }
    match registered.pack {
      Defines(_) => break
      Changes(change) => current = change.base
    }
  }
  chain.rev_in_place()
  Ok(chain)
}

///|
/// If the merge applies a change pack of the policy root.
priv enum Eligibility {
  Eligible
  /// The packs that the change pack extends have no pack of the chain.
  NotInChain
  /// The policy root names the workflow, and the change pack extends this
  /// pack of the workspace layer, which is in the chain.
  ExtendsWorkspacePack(Registered)
}

///|
/// A change pack of the policy root is eligible when the packs that it
/// extends, directly or through other packs of the policy root, have a pack
/// of `chain`. The search does not go through a pack of the workspace layer,
/// because the merge applies that pack only when it is in the chain. When the
/// policy root names a workflow, a pack of the workspace layer in the chain
/// makes no pack of the policy root eligible.
fn Registry::eligibility(
  self : Registry,
  change : ChangePack,
  chain : ArrayView[Registered],
) -> Eligibility {
  let visited : Array[WorkflowName] = [change.name]
  let mut current = change.base
  while true {
    if chain.iter().find_first(r => r.pack.name() == current) is Some(found) {
      return if self.policy_selects && found.owner is WorkspaceOwner {
        ExtendsWorkspacePack(found)
      } else {
        Eligible
      }
    }
    if visited.contains(current) {
      return NotInChain
    }
    visited.push(current)
    match self.packs.get(current) {
      Some({ pack: Changes(base), owner: PolicyOwner, .. }) =>
        current = base.base
      _ => return NotInChain
    }
  }
  NotInChain
}

///|
/// The words for a pack of the policy root that extends a pack of the
/// workspace layer, when the policy root names the workflow.
fn workspace_base_text(pack : Registered, base : Registered) -> String {
  "\{pack.source.describe()} of the policy root extends `\{base.pack.name()}`, which is \{base.source.describe()} of the workspace, and a pack of the policy root cannot extend a pack of the workspace when the policy root names the workflow"
}

///|
fn not_usable_problem(
  name : WorkflowName,
  reason : NotUsableReason,
) -> WorkflowProblem {
  let fallback = default_workflow_name()
  let (why, sources) : (String, Array[StepSource]) = match reason {
    NoSuchPack => ("no pack has the name `\{name}`", [])
    NoSuchBase(pack~, base~) =>
      (
        "the pack `\{pack}` of the chain of `\{name}` extends `\{base}`, which no pack has",
        [],
      )
    Cycle(names) => {
      let path = names.map(n => "`\{n}`").join(" extends ")
      ("the chain of `\{name}` has a cycle: \{path}", [])
    }
    ChainTooLong =>
      ("the chain of `\{name}` has more than \{max_chain_length} packs", [])
    WorkspaceInPolicyChain(pack~, base~) =>
      (workspace_base_text(pack, base), [pack.source, base.source])
  }
  {
    code: NotUsable,
    message: "the workflow `\{name}` cannot be used: \{why}; the merge uses `\{fallback}`",
    sources: ReadOnlyArray::from_array(sources),
  }
}

///|
/// The problem of a workspace layer that selects a workflow when the merge
/// cannot use the workflow that the policy root names. `policy_words` says
/// what the policy root states.
fn selection_refused_problem(
  policy_words : String,
  wanted : WorkflowName,
) -> WorkflowProblem {
  {
    code: OverrideRefused,
    message: "\{policy_words}, and the workspace selects `\{wanted}`; the workspace selects no workflow then, and the merge uses `\{default_workflow_name()}`",
    sources: [],
  }
}

///|
priv struct EntryDraft {
  kind : ArtifactKind
  mut producer : Producer?
  mut overridable : Bool
  mut waived : Bool
  steps : Array[MergeStep]
}

///|
priv struct StageStepDraft {
  id : StepId
  mut label : String
  mut description : String?
  mut enabled : Bool
  mut overridable : Bool
  roles : Array[Role]
  mut model_policy_yaml : String?
  steps : Array[MergeStep]
}

///|
priv struct StageDraft {
  id : StageId
  label : String
  mut enabled : Bool
  mut overridable : Bool
  steps : Array[MergeStep]
  requires : Array[EntryDraft]
  produces : Array[EntryDraft]
  stage_steps : Array[StageStepDraft]
  roles : Array[Role]
  nested_workflows : Array[WorkflowName]
  mut model_policy_yaml : String?
}

///|
priv struct Draft {
  triggers : Map[TriggerId, EffectiveTrigger]
  initial : StageId
  mut floor : ScoreFloor
  mut floor_overridable : Bool
  floor_steps : Array[MergeStep]
  stages : Array[StageDraft]
  mut model_policy_yaml : String?
  problems : Array[WorkflowProblem]
}

///|
fn Draft::of_definition(
  definition : Definition,
  source : StepSource,
  problems : Array[WorkflowProblem],
) -> Draft {
  let defined : MergeStep = {
    layer: Preset,
    source,
    change: Defined,
    result: Applied,
  }
  let entries = (list : ReadOnlyArray[DefinedEntry]) => {
    list
    .iter()
    .map(e => {
      let draft : EntryDraft = {
        kind: e.kind,
        producer: e.producer,
        overridable: e.overridable,
        waived: false,
        steps: [defined],
      }
      draft
    })
    .collect()
  }
  let stage_steps = (list : ReadOnlyArray[DefinedStep]) => {
    list
    .iter()
    .map(st => {
      let draft : StageStepDraft = {
        id: st.id,
        label: st.label,
        description: st.description,
        enabled: st.enabled,
        overridable: st.overridable,
        roles: st.roles.iter().collect(),
        model_policy_yaml: st.model_policy_yaml,
        steps: [defined],
      }
      draft
    })
    .collect()
  }
  let triggers : Map[TriggerId, EffectiveTrigger] = Map([])
  for d in definition.triggers {
    triggers[d.rule.id] = effective_trigger(d.rule, Preset, source, d.line, [])
  }
  {
    triggers,
    initial: definition.initial,
    floor: definition.score_floor.value,
    floor_overridable: definition.score_floor.overridable,
    floor_steps: [defined],
    stages: definition.stages
    .iter()
    .map(s => {
      let draft : StageDraft = {
        id: s.id,
        label: s.label,
        enabled: s.enabled,
        overridable: s.overridable,
        steps: [defined],
        requires: entries(s.requires),
        produces: entries(s.produces),
        stage_steps: stage_steps(s.stage_steps),
        roles: s.roles.iter().collect(),
        nested_workflows: s.nested_workflows.iter().collect(),
        model_policy_yaml: s.model_policy_yaml,
      }
      draft
    })
    .collect(),
    model_policy_yaml: definition.model_policy_yaml,
    problems,
  }
}

///|
/// The words for a change in a message, before the item.
fn verb_of(change : StepChange) -> String {
  match change {
    Defined => "define"
    EntryAdded => "add"
    ProducerSet(producer) => "give the producer `\{producer}` to"
    Waived => "waive"
    ScoreFloorSet(value) => "give the value \{value.to_int()} to"
    StageTurnedOn => "turn on"
    StageTurnedOff => "turn off"
    MarkSet(mark) => "set the mark `overridable` to \{mark} for"
    StepAdded => "add"
    StepTurnedOn => "turn on"
    StepTurnedOff => "turn off"
    RoleAdded(role) => "add the role `\{role.pack_text()}` to"
    RoleRemoved(role) => "remove the role `\{role.pack_text()}` from"
    NestedWorkflowAdded(wf) => "nest the workflow `\{wf}` in"
    NestedWorkflowRemoved(wf) => "remove the nested workflow `\{wf}` from"
  }
}

///|
fn reason_text(reason : RefusalReason) -> String {
  match reason {
    NotOverridable => "the item does not have the mark `overridable`"
    MarkNotPermitted =>
      "only a definition and the policy root set the mark `overridable`"
    InitialStage => "no layer turns off the initial stage"
  }
}

///|
/// Adds the step to the item. A refused step also gives a problem.
fn Draft::record(
  self : Draft,
  steps : Array[MergeStep],
  item : String,
  layer : Layer,
  source : StepSource,
  change : StepChange,
  result : StepResult,
) -> Unit {
  steps.push({ layer, source, change, result, })
  if result is Refused(reason) {
    self.problems.push({
      code: match reason {
        InitialStage => ChangeRefused
        NotOverridable | MarkNotPermitted => OverrideRefused
      },
      message: "\{source.describe()} cannot \{verb_of(change)} \{item}: \{reason_text(reason)}",
      sources: [source],
    })
  }
}

///|
fn Draft::not_applied(self : Draft, source : StepSource, what : String) -> Unit {
  self.problems.push({
    code: ChangeNotApplied,
    message: "\{source.describe()} makes no change: \{what}",
    sources: [source],
  })
}

///|
/// Applies a change of the mark `overridable` of one item. Only the policy
/// root has the permit.
fn Draft::set_mark(
  self : Draft,
  steps : Array[MergeStep],
  item : String,
  layer : Layer,
  source : StepSource,
  current : Bool,
  mark : Bool,
) -> Bool {
  let change : StepChange = MarkSet(mark)
  if layer is Workspace {
    self.record(steps, item, layer, source, change, Refused(MarkNotPermitted))
    current
  } else if current == mark {
    self.record(steps, item, layer, source, change, NotApplied(SameValue))
    current
  } else {
    self.record(steps, item, layer, source, change, Applied)
    mark
  }
}

///|
fn Draft::set_floor(
  self : Draft,
  layer : Layer,
  source : StepSource,
  value : ScoreFloor,
) -> Unit {
  let change : StepChange = ScoreFloorSet(value)
  let item = "the score floor"
  let result : StepResult = if value == self.floor {
    NotApplied(SameValue)
  } else if value > self.floor || layer is PolicyRoot || self.floor_overridable {
    Applied
  } else {
    Refused(NotOverridable)
  }
  if result is Applied {
    self.floor = value
  }
  self.record(self.floor_steps, item, layer, source, change, result)
}

///|
fn Draft::set_stage_state(
  self : Draft,
  stage : StageDraft,
  layer : Layer,
  source : StepSource,
  enabled : Bool,
) -> Unit {
  let item = "the stage `\{stage.id}`"
  let change : StepChange = if enabled { StageTurnedOn } else { StageTurnedOff }
  let result : StepResult = if enabled == stage.enabled {
    NotApplied(SameValue)
  } else if enabled {
    Applied
  } else if stage.id == self.initial {
    Refused(InitialStage)
  } else if layer is PolicyRoot || stage.overridable {
    Applied
  } else {
    Refused(NotOverridable)
  }
  if result is Applied {
    stage.enabled = enabled
  }
  self.record(stage.steps, item, layer, source, change, result)
}

///|
fn Draft::change_entry(
  self : Draft,
  stage : StageDraft,
  list : ContractList,
  layer : Layer,
  source : StepSource,
  change : EntryChange,
) -> Unit {
  let entries = match list {
    Requires => stage.requires
    Produces => stage.produces
  }
  let item = "the entry `\{change.kind.pack_text()}` of `\{list.key()}` of the stage `\{stage.id}`"
  guard entries.iter().find_first(e => e.kind == change.kind) is Some(entry) else {
    if change.waive {
      self.not_applied(
        source,
        "the stage `\{stage.id}` has no entry `\{change.kind.pack_text()}` in `\{list.key()}` to waive",
      )
      return
    }
    let entry : EntryDraft = {
      kind: change.kind,
      producer: change.producer,
      overridable: false,
      waived: false,
      steps: [],
    }
    self.record(entry.steps, item, layer, source, EntryAdded, Applied)
    if change.producer is Some(producer) {
      self.record(
        entry.steps,
        item,
        layer,
        source,
        ProducerSet(producer),
        Applied,
      )
    }
    if change.overridable is Some(mark) {
      entry.overridable = self.set_mark(
        entry.steps,
        item,
        layer,
        source,
        false,
        mark,
      )
    }
    entries.push(entry)
    return
  }
  let mut stated = false
  if change.overridable is Some(mark) {
    stated = true
    entry.overridable = self.set_mark(
      entry.steps,
      item,
      layer,
      source,
      entry.overridable,
      mark,
    )
  }
  if change.waive {
    stated = true
    let result : StepResult = if entry.waived {
      NotApplied(SameValue)
    } else if layer is PolicyRoot || entry.overridable {
      Applied
    } else {
      Refused(NotOverridable)
    }
    if result is Applied {
      entry.waived = true
    }
    self.record(entry.steps, item, layer, source, Waived, result)
  } else if entry.waived {
    // A pack that lists a waived entry adds it again, which is stricter.
    stated = true
    entry.waived = false
    self.record(entry.steps, item, layer, source, EntryAdded, Applied)
  }
  if change.producer is Some(producer) {
    stated = true
    let result : StepResult = match entry.producer {
      None => Applied
      Some(current) if current == producer => NotApplied(SameValue)
      Some(_) =>
        if layer is PolicyRoot || entry.overridable {
          Applied
        } else {
          Refused(NotOverridable)
        }
    }
    if result is Applied {
      entry.producer = Some(producer)
    }
    self.record(entry.steps, item, layer, source, ProducerSet(producer), result)
  }
  if !stated {
    self.record(
      entry.steps,
      item,
      layer,
      source,
      EntryAdded,
      NotApplied(SameValue),
    )
  }
}

///|
fn Draft::change_stage_step(
  self : Draft,
  stage : StageDraft,
  layer : Layer,
  source : StepSource,
  change : StageStepChange,
) -> Unit {
  let item = "the step `\{change.id}` of the stage `\{stage.id}`"
  guard stage.stage_steps.iter().find_first(s => s.id == change.id)
    is Some(step) else {
    let new_step : StageStepDraft = {
      id: change.id,
      label: change.label.unwrap_or(change.id.to_string()),
      description: change.description,
      enabled: change.enabled.unwrap_or(true),
      overridable: false,
      roles: change.roles.iter().collect(),
      model_policy_yaml: change.model_policy_yaml,
      steps: [],
    }
    self.record(new_step.steps, item, layer, source, StepAdded, Applied)
    if change.overridable is Some(mark) {
      new_step.overridable = self.set_mark(
        new_step.steps,
        item,
        layer,
        source,
        false,
        mark,
      )
    }
    for role in change.roles {
      self.record(new_step.steps, item, layer, source, RoleAdded(role), Applied)
    }
    for role in change.remove_roles {
      self.not_applied(
        source,
        "the step `\{change.id}` of the stage `\{stage.id}` has no role `\{role.pack_text()}` to remove",
      )
    }
    stage.stage_steps.push(new_step)
    return
  }
  if change.overridable is Some(mark) {
    step.overridable = self.set_mark(
      step.steps,
      item,
      layer,
      source,
      step.overridable,
      mark,
    )
  }
  if change.enabled is Some(enabled) {
    let step_change : StepChange = if enabled {
      StepTurnedOn
    } else {
      StepTurnedOff
    }
    let result : StepResult = if enabled == step.enabled {
      NotApplied(SameValue)
    } else if enabled || layer is PolicyRoot || step.overridable {
      Applied
    } else {
      Refused(NotOverridable)
    }
    if result is Applied {
      step.enabled = enabled
    }
    self.record(step.steps, item, layer, source, step_change, result)
  }
  if layer is PolicyRoot {
    if change.label is Some(label) {
      step.label = label
    }
    if change.description is Some(description) {
      step.description = Some(description)
    }
  }
  for role in change.roles {
    if step.roles.contains(role) {
      self.record(
        step.steps,
        item,
        layer,
        source,
        RoleAdded(role),
        NotApplied(SameValue),
      )
    } else {
      step.roles.push(role)
      self.record(step.steps, item, layer, source, RoleAdded(role), Applied)
    }
  }
  for role in change.remove_roles {
    match step.roles.search(role) {
      None =>
        self.not_applied(
          source,
          "the step `\{step.id}` of the stage `\{stage.id}` has no role `\{role.pack_text()}` to remove",
        )
      Some(idx) => {
        let result : StepResult = if layer is PolicyRoot || step.overridable {
          Applied
        } else {
          Refused(NotOverridable)
        }
        if result is Applied {
          ignore(step.roles.remove(idx))
        }
        self.record(step.steps, item, layer, source, RoleRemoved(role), result)
      }
    }
  }
  if change.model_policy_yaml is Some(yaml) {
    step.model_policy_yaml = Some(yaml)
  }
}

///|
fn Draft::apply_pack(
  self : Draft,
  change : ChangePack,
  layer : Layer,
  source : StepSource,
) -> Unit {
  for trigger in change.triggers {
    self.apply_trigger(trigger, layer, source)
  }
  if change.model_policy_yaml is Some(yaml) {
    self.model_policy_yaml = Some(yaml)
  }
  if change.score_floor is Some(floor) {
    if floor.overridable is Some(mark) {
      self.floor_overridable = self.set_mark(
        self.floor_steps,
        "the score floor",
        layer,
        source,
        self.floor_overridable,
        mark,
      )
    }
    if floor.value is Some(value) {
      self.set_floor(layer, source, value)
    }
  }
  for stage_change in change.stages {
    guard self.stages.iter().find_first(s => s.id == stage_change.id)
      is Some(stage) else {
      self.not_applied(
        source,
        "the definition has no stage `\{stage_change.id}`",
      )
      continue
    }
    let stage_item = "the stage `\{stage.id}`"
    if stage_change.overridable is Some(mark) {
      stage.overridable = self.set_mark(
        stage.steps,
        stage_item,
        layer,
        source,
        stage.overridable,
        mark,
      )
    }
    if stage_change.enabled is Some(enabled) {
      self.set_stage_state(stage, layer, source, enabled)
    }
    for entry in stage_change.requires {
      self.change_entry(stage, Requires, layer, source, entry)
    }
    for entry in stage_change.produces {
      self.change_entry(stage, Produces, layer, source, entry)
    }
    for step_change in stage_change.stage_steps {
      self.change_stage_step(stage, layer, source, step_change)
    }
    for role in stage_change.roles {
      if stage.roles.contains(role) {
        self.record(
          stage.steps,
          stage_item,
          layer,
          source,
          RoleAdded(role),
          NotApplied(SameValue),
        )
      } else {
        stage.roles.push(role)
        self.record(
          stage.steps,
          stage_item,
          layer,
          source,
          RoleAdded(role),
          Applied,
        )
      }
    }
    for role in stage_change.remove_roles {
      match stage.roles.search(role) {
        None =>
          self.not_applied(
            source,
            "the stage `\{stage.id}` has no role `\{role.pack_text()}` to remove",
          )
        Some(idx) => {
          let result : StepResult = if layer is PolicyRoot || stage.overridable {
            Applied
          } else {
            Refused(NotOverridable)
          }
          if result is Applied {
            ignore(stage.roles.remove(idx))
          }
          self.record(
            stage.steps,
            stage_item,
            layer,
            source,
            RoleRemoved(role),
            result,
          )
        }
      }
    }
    for wf in stage_change.nested_workflows {
      if stage.nested_workflows.contains(wf) {
        self.record(
          stage.steps,
          stage_item,
          layer,
          source,
          NestedWorkflowAdded(wf),
          NotApplied(SameValue),
        )
      } else {
        stage.nested_workflows.push(wf)
        self.record(
          stage.steps,
          stage_item,
          layer,
          source,
          NestedWorkflowAdded(wf),
          Applied,
        )
      }
    }
    for wf in stage_change.remove_workflows {
      match stage.nested_workflows.search(wf) {
        None =>
          self.not_applied(
            source,
            "the stage `\{stage.id}` has no nested workflow `\{wf}` to remove",
          )
        Some(idx) => {
          let result : StepResult = if layer is PolicyRoot || stage.overridable {
            Applied
          } else {
            Refused(NotOverridable)
          }
          if result is Applied {
            ignore(stage.nested_workflows.remove(idx))
          }
          self.record(
            stage.steps,
            stage_item,
            layer,
            source,
            NestedWorkflowRemoved(wf),
            result,
          )
        }
      }
    }
    if stage_change.model_policy_yaml is Some(yaml) {
      stage.model_policy_yaml = Some(yaml)
    }
  }
}

///|
fn Draft::apply_setting(self : Draft, setting : Setting) -> Unit {
  let source : StepSource = Setting(file=setting.file, key=setting.key)
  match setting.value {
    FloorOf(value) => self.set_floor(Workspace, source, value)
    StageState(id, enabled) =>
      match self.stages.iter().find_first(s => s.id == id) {
        Some(stage) => self.set_stage_state(stage, Workspace, source, enabled)
        None => self.not_applied(source, "the definition has no stage `\{id}`")
      }
  }
}

///|
fn freeze_entries(entries : Array[EntryDraft]) -> ReadOnlyArray[EffectiveEntry] {
  ReadOnlyArray::from_array(
    entries.map(e => {
      let entry : EffectiveEntry = {
        kind: e.kind,
        producer: e.producer,
        overridable: e.overridable,
        waived: e.waived,
        steps: ReadOnlyArray::from_array(e.steps.copy()),
      }
      entry
    }),
  )
}

///|
fn freeze_stage_steps(
  steps : Array[StageStepDraft],
) -> ReadOnlyArray[EffectiveStageStep] {
  ReadOnlyArray::from_array(
    steps.map(st => {
      let step : EffectiveStageStep = {
        id: st.id,
        label: st.label,
        description: st.description,
        enabled: st.enabled,
        overridable: st.overridable,
        roles: ReadOnlyArray::from_array(st.roles.copy()),
        model_policy_yaml: st.model_policy_yaml,
        steps: ReadOnlyArray::from_array(st.steps.copy()),
      }
      step
    }),
  )
}

///|
fn count_workflow_steps(workflow : EffectiveWorkflow) -> Int32 {
  let mut total = 0
  for stage in workflow.stages {
    total += stage.stage_steps.length()
  }
  total
}

///|
fn nested_unknown_problem(
  stage_id : StageId,
  child_name : WorkflowName,
  reason : NotUsableReason,
) -> WorkflowProblem {
  let (why, sources) : (String, Array[StepSource]) = match reason {
    NoSuchPack => ("no pack has the name `\{child_name}`", [])
    NoSuchBase(pack~, base~) =>
      (
        "the pack `\{pack}` of the chain of `\{child_name}` extends `\{base}`, which no pack has",
        [],
      )
    Cycle(names) => {
      let path = names.map(n => "`\{n}`").join(" extends ")
      ("the chain of `\{child_name}` has a cycle: \{path}", [])
    }
    ChainTooLong =>
      (
        "the chain of `\{child_name}` has more than \{max_chain_length} packs",
        [],
      )
    WorkspaceInPolicyChain(pack~, base~) =>
      (workspace_base_text(pack, base), [pack.source, base.source])
  }
  {
    code: NestedWorkflowUnknown,
    message: "stage `\{stage_id}` references nested workflow `\{child_name}`, which cannot be used: \{why}",
    sources: ReadOnlyArray::from_array(sources),
  }
}

///|
/// Merges one workflow chain (either root or a resolved nested child) without
/// expanding nested children yet. Tracks which `PolicyOwner` change packs were
/// eligible or hit `ExtendsWorkspacePack`.
fn merge_chain(
  registry : Registry,
  policy_packs : ReadOnlyArray[SourcedPack],
  selected : WorkflowName,
  chain : Array[Registered],
  settings : ReadOnlyArray[Setting],
  applied_policy : Map[WorkflowName, Bool],
  policy_workspace_conflicts : Map[WorkflowName, (Registered, Registered)],
  problems : Array[WorkflowProblem],
) -> EffectiveWorkflow {
  let fallback_name = default_workflow_name()
  let (definition, definition_source) = match chain[0] {
    { pack: Defines(definition), source, .. } => (definition, source)
    _ => (default_definition(), BuiltIn(fallback_name))
  }
  let order : Array[Registered] = []
  for sourced in policy_packs {
    let name = sourced.pack.name()
    guard registry.packs.get(name) is Some(registered) else { continue }
    guard registered.owner is PolicyOwner &&
      registered.source == PackFile(sourced.path) else {
      continue
    }
    guard registered.pack is Changes(change) else { continue }
    match registry.eligibility(change, chain) {
      Eligible => {
        applied_policy[name] = true
        order.push(registered)
      }
      NotInChain => ()
      ExtendsWorkspacePack(base) =>
        if !policy_workspace_conflicts.contains(name) {
          policy_workspace_conflicts[name] = (registered, base)
        }
    }
  }
  for i in 1..<chain.length() {
    let registered = chain[i]
    if !order.iter().any(r => r.pack.name() == registered.pack.name()) {
      order.push(registered)
    }
  }
  let draft = Draft::of_definition(definition, definition_source, problems)
  let applied : Array[AppliedPack] = [
    { layer: Preset, source: definition_source, name: definition.name, },
  ]
  for registered in order {
    guard registered.pack is Changes(change) else { continue }
    let layer = registered.layer()
    draft.apply_pack(change, layer, registered.source)
    applied.push({ layer, source: registered.source, name: change.name, })
  }
  for setting in settings {
    draft.apply_setting(setting)
  }
  let leaf = chain[chain.length() - 1].pack
  draft.finish(
    selected,
    leaf.title(),
    match leaf.description() {
      Some(text) => Some(text)
      None => definition.description
    },
    definition,
    applied,
    [],
  )
}

///|
priv struct NestingState {
  registry : Registry
  policy_packs : ReadOnlyArray[SourcedPack]
  applied_policy : Map[WorkflowName, Bool]
  policy_workspace_conflicts : Map[WorkflowName, (Registered, Registered)]
  children : Array[(WorkflowName, EffectiveWorkflow)]
  resolved_index : Map[WorkflowName, Int32]
  subtree_depth : Map[WorkflowName, Int32]
  problems : Array[WorkflowProblem]
  mut total_workflows : Int32
  mut total_stages : Int32
  mut total_steps : Int32
}

///|
/// Resolves nested workflows referenced by enabled stages of `parent` into
/// `state.children` in deterministic pre-order. Returns the maximum descendant
/// depth below `parent` (0 if `parent` expands no nested child).
fn resolve_nested_children(
  state : NestingState,
  parent : EffectiveWorkflow,
  parent_depth : Int32,
  ancestors : Array[WorkflowName],
) -> Int32 {
  let mut max_sub = 0
  for stage in parent.stages {
    guard stage.enabled else { continue }
    for child_name in stage.nested_workflows {
      // 1. Cycle check on active ancestor stack.
      if ancestors.search(child_name) is Some(start) {
        let cycle_names : Array[String] = []
        for i in start..<ancestors.length() {
          cycle_names.push("`\{ancestors[i]}`")
        }
        cycle_names.push("`\{child_name}`")
        let cycle_path = cycle_names.join(" -> ")
        state.problems.push({
          code: NestedWorkflowCycle,
          message: "stage `\{stage.id}` of `\{parent.name}` forms a nested workflow cycle: \{cycle_path}",
          sources: [],
        })
        continue
      }
      // 2. Normalized DAG reuse: already resolved, not on active ancestor stack.
      if state.resolved_index.contains(child_name) {
        let cached_sub = state.subtree_depth.get(child_name).unwrap_or(0)
        if parent_depth + 1 + cached_sub > max_nested_depth {
          state.problems.push({
            code: NestedWorkflowLimitExceeded,
            message: "stage `\{stage.id}` of `\{parent.name}` nesting `\{child_name}` exceeds max nesting depth (\{max_nested_depth})",
            sources: [],
          })
          continue
        }
        if 1 + cached_sub > max_sub {
          max_sub = 1 + cached_sub
        }
        continue
      }
      // 3. Hard depth cap check.
      if parent_depth + 1 > max_nested_depth {
        state.problems.push({
          code: NestedWorkflowLimitExceeded,
          message: "stage `\{stage.id}` of `\{parent.name}` nesting `\{child_name}` exceeds max nesting depth (\{max_nested_depth})",
          sources: [],
        })
        continue
      }
      // 4. Hard distinct resolved workflows cap check.
      if state.total_workflows + 1 > max_resolved_workflows {
        state.problems.push({
          code: NestedWorkflowLimitExceeded,
          message: "stage `\{stage.id}` of `\{parent.name}` nesting `\{child_name}` exceeds max resolved workflows (\{max_resolved_workflows})",
          sources: [],
        })
        continue
      }
      // 5. Resolve child chain by its own name, separate from top-level policy pin.
      let child_chain = match state.registry.chain(child_name) {
        Ok(c) => c
        Err(reason) => {
          state.problems.push(
            nested_unknown_problem(stage.id, child_name, reason),
          )
          continue
        }
      }
      let child_problems : Array[WorkflowProblem] = []
      let child_effective = merge_chain(
        state.registry,
        state.policy_packs,
        child_name,
        child_chain,
        [],
        state.applied_policy,
        state.policy_workspace_conflicts,
        child_problems,
      )
      // 6. Hard cumulative stage and step caps check.
      let child_stages = child_effective.stages.length()
      let child_steps = count_workflow_steps(child_effective)
      if state.total_stages + child_stages > max_total_stages {
        state.problems.push({
          code: NestedWorkflowLimitExceeded,
          message: "stage `\{stage.id}` of `\{parent.name}` nesting `\{child_name}` exceeds max total stages (\{max_total_stages})",
          sources: [],
        })
        continue
      }
      if state.total_steps + child_steps > max_total_steps {
        state.problems.push({
          code: NestedWorkflowLimitExceeded,
          message: "stage `\{stage.id}` of `\{parent.name}` nesting `\{child_name}` exceeds max total steps (\{max_total_steps})",
          sources: [],
        })
        continue
      }
      // 7. Commit child to normalized table in deterministic pre-order.
      state.total_workflows += 1
      state.total_stages += child_stages
      state.total_steps += child_steps
      for p in child_problems {
        state.problems.push(p)
      }
      let idx = state.children.length()
      state.children.push((child_name, child_effective))
      state.resolved_index[child_name] = idx
      ancestors.push(child_name)
      let sub = resolve_nested_children(
        state,
        child_effective,
        parent_depth + 1,
        ancestors,
      )
      ignore(ancestors.pop())
      state.subtree_depth[child_name] = sub
      if 1 + sub > max_sub {
        max_sub = 1 + sub
      }
    }
  }
  max_sub
}

///|
/// Checks cumulative stage and step limits on the root workflow itself,
/// recording `NestedWorkflowLimitExceeded` problems when exceeded and
/// returning `true` when the root is within limits.
fn check_root_limits(
  root : EffectiveWorkflow,
  problems : Array[WorkflowProblem],
) -> Bool {
  let root_stages = root.stages.length()
  let root_steps = count_workflow_steps(root)
  let mut ok = true
  if root_stages > max_total_stages {
    problems.push({
      code: NestedWorkflowLimitExceeded,
      message: "workflow `\{root.name}` exceeds max total stages (\{max_total_stages})",
      sources: [],
    })
    ok = false
  }
  if root_steps > max_total_steps {
    problems.push({
      code: NestedWorkflowLimitExceeded,
      message: "workflow `\{root.name}` exceeds max total steps (\{max_total_steps})",
      sources: [],
    })
    ok = false
  }
  ok
}

///|
/// Makes the effective workflow from the built-in packs, the policy of the
/// policy root and the workspace layer. It never raises.
///
/// The merge order is: the definition of the selected workflow (the preset
/// layer), each eligible change pack of the policy root in the order of the
/// caller, each change pack of the chain of the selected workflow from the
/// definition to the selected pack, and each setting of the workspace layer.
/// A pack with two places in this order is applied at its first place. Each
/// change pack has the permits of the layer that gives it.
///
/// When the policy root names a workflow that the merge cannot use, or names
/// one with a value that is not the name of a workflow, or the caller cannot
/// read the policy of the policy root, the selected workflow is the default
/// workflow, and the workspace layer selects no workflow.
pub fn merge(
  builtins~ : ReadOnlyArray[Definition] = builtin_definitions(),
  policy~ : PolicyLayer = PolicyLayer(),
  workspace~ : WorkspaceLayer = WorkspaceLayer(),
) -> EffectiveWorkflow {
  let problems : Array[WorkflowProblem] = []
  let registry = Registry::build(policy, workspace, problems, builtins)
  let fallback_name = default_workflow_name()
  let fallback_chain : Array[Registered] = [
    {
      pack: Defines(default_definition()),
      owner: BuiltInOwner,
      source: BuiltIn(fallback_name),
    },
  ]
  let (selected, chain) = match policy.preset {
    Named(pinned) =>
      match registry.chain(pinned) {
        Ok(pin_chain) =>
          match workspace.preset {
            None => (pinned, pin_chain)
            Some(wanted) if wanted == pinned => (pinned, pin_chain)
            Some(wanted) =>
              match registry.chain(wanted) {
                Ok(chain) if chain.iter().any(r => r.pack.name() == pinned) =>
                  (wanted, chain)
                Err(WorkspaceInPolicyChain(pack~, base~)) => {
                  problems.push({
                    code: OverrideRefused,
                    message: "the policy root selects the workflow `\{pinned}`, and the workspace selects `\{wanted}`, which cannot be used: \{workspace_base_text(pack, base)}; the merge uses `\{pinned}`",
                    sources: [pack.source, base.source],
                  })
                  (pinned, pin_chain)
                }
                _ => {
                  problems.push({
                    code: OverrideRefused,
                    message: "the policy root selects the workflow `\{pinned}`, and the workspace selects `\{wanted}`, which is not that workflow and does not extend it; the merge uses `\{pinned}`",
                    sources: [],
                  })
                  (pinned, pin_chain)
                }
              }
          }
        // The merge cannot use the workflow of the policy root. The workspace
        // layer then selects no workflow: a pack that extends the default
        // workflow does not take the place of the workflow of the policy root.
        Err(reason) => {
          problems.push(not_usable_problem(pinned, reason))
          if workspace.preset is Some(wanted) && wanted != pinned {
            problems.push(
              selection_refused_problem(
                "the policy root selects the workflow `\{pinned}`, which cannot be used",
                wanted,
              ),
            )
          }
          (fallback_name, fallback_chain)
        }
      }
    Invalid(reason) => {
      let stated = match reason {
        NotAName(text) =>
          "the policy root names the workflow `\{text}`, which is not the name of a workflow"
        NotAText =>
          "the policy root names a workflow with a value that is not a text"
        PolicyNotReadable =>
          "the workflow policy of the policy root cannot be read"
      }
      problems.push({
        code: NotUsable,
        message: "\{stated}; the merge uses `\{fallback_name}`",
        sources: [],
      })
      if workspace.preset is Some(wanted) {
        problems.push(selection_refused_problem(stated, wanted))
      }
      (fallback_name, fallback_chain)
    }
    NoPreset => {
      let wanted = workspace.preset.unwrap_or(fallback_name)
      match registry.chain(wanted) {
        Ok(chain) => (wanted, chain)
        Err(reason) => {
          problems.push(not_usable_problem(wanted, reason))
          (fallback_name, fallback_chain)
        }
      }
    }
  }
  let applied_policy : Map[WorkflowName, Bool] = Map([])
  let policy_workspace_conflicts : Map[WorkflowName, (Registered, Registered)] = Map([],
  )
  let root = merge_chain(
    registry,
    policy.packs,
    selected,
    chain,
    workspace.settings,
    applied_policy,
    policy_workspace_conflicts,
    problems,
  )
  let root_stages = root.stages.length()
  let root_steps = count_workflow_steps(root)
  let state : NestingState = {
    registry,
    policy_packs: policy.packs,
    applied_policy,
    policy_workspace_conflicts,
    children: [],
    resolved_index: Map([]),
    subtree_depth: Map([]),
    problems,
    total_workflows: 1,
    total_stages: root_stages,
    total_steps: root_steps,
  }
  if check_root_limits(root, state.problems) {
    ignore(resolve_nested_children(state, root, 0, [selected]))
  }
  // Emit `PolicyNotApplied` for any policy-root change pack that was not
  // applied to the root chain or any resolved child chain (or hit an
  // `ExtendsWorkspacePack` conflict under a policy pin).
  for sourced in policy.packs {
    let name = sourced.pack.name()
    guard registry.packs.get(name) is Some(registered) else { continue }
    guard registered.owner is PolicyOwner &&
      registered.source == PackFile(sourced.path) else {
      continue
    }
    guard registered.pack is Changes(change) else { continue }
    if state.applied_policy.get(name).unwrap_or(false) {
      continue
    }
    match state.policy_workspace_conflicts.get(name) {
      Some((conflict_pack, base)) =>
        state.problems.push({
          code: PolicyNotApplied,
          message: "\{conflict_pack.source.describe()} of the policy root is not for the selected workflow `\{selected}`: it extends `\{base.pack.name()}`, which is \{base.source.describe()} of the workspace, and a pack of the policy root cannot extend a pack of the workspace when the policy root names the workflow; the merge applies no change of it",
          sources: [conflict_pack.source, base.source],
        })
      None =>
        state.problems.push({
          code: PolicyNotApplied,
          message: "\{registered.source.describe()} of the policy root changes `\{change.base}`, which is not in the chain of the selected workflow `\{selected}` or any resolved child workflow; the merge applies no change of it",
          sources: [registered.source],
        })
    }
  }
  {
    ..root,
    problems: ReadOnlyArray::from_array(state.problems.copy()),
    children: ReadOnlyArray::from_array(state.children),
  }
}

///|
/// The effective workflow of a draft after each change.
fn Draft::finish(
  self : Draft,
  name : WorkflowName,
  title : String,
  description : String?,
  definition : Definition,
  applied : Array[AppliedPack],
  children : Array[(WorkflowName, EffectiveWorkflow)],
) -> EffectiveWorkflow {
  let states = self.stages.map(s => (s.id, s.enabled))
  {
    name,
    title,
    description,
    definition: definition.name,
    triggers: ReadOnlyArray::from_array(self.triggers.values().collect()),
    initial: definition.initial,
    score_floor: {
      value: self.floor,
      overridable: self.floor_overridable,
      steps: ReadOnlyArray::from_array(self.floor_steps.copy()),
    },
    stages: ReadOnlyArray::from_array(
      self.stages.map(s => {
        let stage : EffectiveStage = {
          id: s.id,
          label: s.label,
          enabled: s.enabled,
          overridable: s.overridable,
          steps: ReadOnlyArray::from_array(s.steps.copy()),
          requires: freeze_entries(s.requires),
          produces: freeze_entries(s.produces),
          stage_steps: freeze_stage_steps(s.stage_steps),
          roles: ReadOnlyArray::from_array(s.roles.copy()),
          nested_workflows: ReadOnlyArray::from_array(s.nested_workflows.copy()),
          model_policy_yaml: s.model_policy_yaml,
        }
        stage
      }),
    ),
    transitions: ReadOnlyArray::from_array(
      effective_transitions(states, definition.transitions.iter().collect()),
    ),
    problems: ReadOnlyArray::from_array(self.problems.copy()),
    applied: ReadOnlyArray::from_array(applied),
    children: ReadOnlyArray::from_array(children),
    model_policy_yaml: self.model_policy_yaml,
  }
}

///|
/// The effective workflow of a definition with no other layer. Each step has
/// the preset layer and `source`, which is the built-in pack with the name of
/// the definition when the caller gives none. Built-in nested child workflows
/// referenced by enabled stages are resolved into `children`.
pub fn Definition::effective(
  self : Definition,
  source? : StepSource,
) -> EffectiveWorkflow {
  let source = source.unwrap_or(BuiltIn(self.name))
  let problems : Array[WorkflowProblem] = []
  let draft = Draft::of_definition(self, source, problems)
  let root = draft.finish(
    self.name,
    self.title,
    self.description,
    self,
    [{ layer: Preset, source, name: self.name, }],
    [],
  )
  let within_limits = check_root_limits(root, problems)
  let has_nested = root.stages
    .iter()
    .any(s => s.enabled && !s.nested_workflows.is_empty())
  if !within_limits || !has_nested {
    return { ..root, problems: ReadOnlyArray::from_array(problems.copy()), }
  }
  let packs : Map[WorkflowName, Registered] = Map([])
  for definition in builtin_definitions() {
    packs[definition.name] = {
      pack: Defines(definition),
      owner: BuiltInOwner,
      source: BuiltIn(definition.name),
    }
  }
  packs[self.name] = { pack: Defines(self), owner: BuiltInOwner, source, }
  let registry : Registry = { packs, policy_selects: false, }
  let state : NestingState = {
    registry,
    policy_packs: [],
    applied_policy: Map([]),
    policy_workspace_conflicts: Map([]),
    children: [],
    resolved_index: Map([]),
    subtree_depth: Map([]),
    problems,
    total_workflows: 1,
    total_stages: root.stages.length(),
    total_steps: count_workflow_steps(root),
  }
  ignore(resolve_nested_children(state, root, 0, [self.name]))
  {
    ..root,
    problems: ReadOnlyArray::from_array(state.problems.copy()),
    children: ReadOnlyArray::from_array(state.children),
  }
}
