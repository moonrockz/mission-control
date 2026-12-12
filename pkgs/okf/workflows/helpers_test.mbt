///|
/// The pack of the running example of the requirements.
let team_delivery : String =
  #|workflow: team-delivery
  #|initial: propose
  #|stages:
  #|  - id: propose
  #|    label: Propose
  #|    requires:
  #|      - kind: proposal
  #|    produces:
  #|      - kind: design
  #|      - kind: task-list
  #|        by: team:delivery
  #|  - id: done
  #|    label: Done
  #|transitions:
  #|  - from: propose
  #|    to: done
  #|

///|
fn pack(text : String) -> @workflows.WorkflowPack {
  @workflows.WorkflowPack::parse(text) catch {
    error => abort("the test pack does not parse: \{error.message()}")
  }
}

///|
/// The problem and its line when the text does not parse.
fn refusal(text : String) -> (Int32, @workflows.PackProblem)? {
  try @workflows.WorkflowPack::parse(text) catch {
    @workflows.WorkflowPackError(line~, problem~) => Some((line, problem))
  } noraise {
    _ => None
  }
}

///|
fn problem(text : String) -> @workflows.PackProblem? {
  refusal(text).map(pair => pair.1)
}

///|
fn name(text : String) -> @workflows.WorkflowName {
  @workflows.WorkflowName(text) catch {
    _ => panic()
  }
}

///|
fn stage(text : String) -> @workflows.StageId {
  @workflows.StageId(text) catch {
    _ => panic()
  }
}

///|
fn kind(text : String) -> @workflows.ArtifactKind {
  @workflows.ArtifactKind(text) catch {
    _ => panic()
  }
}

///|
fn producer(text : String) -> @workflows.Producer {
  @workflows.Producer(text) catch {
    _ => panic()
  }
}

///|
fn floor(value : Int32) -> @workflows.ScoreFloor {
  @workflows.ScoreFloor(value) catch {
    _ => panic()
  }
}

///|
fn path(text : String) -> @workflows.PackPath {
  @workflows.PackPath(text) catch {
    _ => panic()
  }
}

///|
fn sourced(file : String, text : String) -> @workflows.SourcedPack {
  @workflows.SourcedPack(pack(text), path(file))
}

///|
/// The effective workflow of one workspace definition, selected by its name.
fn effective_of(text : String) -> @workflows.EffectiveWorkflow {
  let sourced = sourced("flow.yaml", text)
  @workflows.merge(
    workspace=@workflows.WorkspaceLayer(preset=sourced.pack.name(), packs=[
      sourced,
    ]),
  )
}

///|
/// The four values of a merge step.
fn step(
  found : @workflows.MergeStep,
) -> (
  @workflows.Layer,
  @workflows.StepSource,
  @workflows.StepChange,
  @workflows.StepResult,
) {
  (found.layer, found.source, found.change, found.result)
}

///|
fn steps(
  found : ReadOnlyArray[@workflows.MergeStep],
) -> Array[
  (
    @workflows.Layer,
    @workflows.StepSource,
    @workflows.StepChange,
    @workflows.StepResult,
  ),
] {
  found.iter().map(step).collect()
}

///|
/// The parts of an effective workflow that are not its problems.
fn without_problems(
  workflow : @workflows.EffectiveWorkflow,
) -> (
  @workflows.WorkflowName,
  String,
  String?,
  @workflows.WorkflowName,
  @workflows.EffectiveFloor,
  ReadOnlyArray[@workflows.EffectiveStage],
  ReadOnlyArray[@workflows.StageTransition],
  ReadOnlyArray[@workflows.AppliedPack],
) {
  (
    workflow.name,
    workflow.title,
    workflow.description,
    workflow.definition,
    workflow.score_floor,
    workflow.stages,
    workflow.transitions,
    workflow.applied,
  )
}

///|
fn codes(workflow : @workflows.EffectiveWorkflow) -> Array[String] {
  workflow.problems.iter().map(p => p.code.key()).collect()
}

///|
fn transitions(workflow : @workflows.EffectiveWorkflow) -> Array[String] {
  workflow.transitions.iter().map(t => "\{t.from}>\{t.to}").collect()
}

///|
fn entry(
  workflow : @workflows.EffectiveWorkflow,
  stage_id : String,
  list : @workflows.ContractList,
  kind_text : String,
) -> @workflows.EffectiveEntry {
  guard workflow.stage(stage(stage_id)) is Some(found) else {
    abort("the workflow has no stage \{stage_id}")
  }
  match found.entries(list).iter().find_first(e => e.kind == kind(kind_text)) {
    Some(entry) => entry
    None => abort("the stage \{stage_id} has no entry \{kind_text}")
  }
}

///|
fn kinds(entries : ReadOnlyArray[@workflows.EffectiveEntry]) -> Array[String] {
  entries.iter().filter(e => !e.waived).map(e => e.kind.pack_text()).collect()
}

///|
fn instant(text : String) -> @okf.Instant {
  match @okf.Instant::parse(text) {
    Some(instant) => instant
    None => abort("not an instant: \{text}")
  }
}

///|
fn iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => panic()
  }
}

///|
let add_status : String = "urn:mc:intent:add-status-1a2b3c4d"

///|
/// A fact of a kind for a work item, observed on 2026-02-01.
fn fact(
  kind_text : String,
  item~ : String = add_status,
  by? : String,
  until? : String,
  number~ : Int32 = 0,
) -> @workflows.ArtifactFact {
  @workflows.ArtifactFact(
    artifact=iri(
      "https://mission-control.local/files/workspace/artifact-\{number}.md",
    ),
    kind=kind(kind_text),
    work_item=iri(item),
    producer?=by.map(producer),
    origin=BuiltIn,
    observed=instant("2026-02-01T00:00:00Z"),
    valid_until?=until.map(instant),
  ) catch {
    _ => panic()
  }
}

///|
/// The status of each entry of one list, as `kind=status`.
fn statuses(
  evaluation : @workflows.ContractEvaluation,
  list : @workflows.ContractList,
) -> Array[String] {
  match evaluation {
    StageNotInWorkflow => ["stage not in workflow"]
    Evaluated(found) =>
      found
      .entries(list)
      .iter()
      .map(s => "\{s.kind.pack_text()}=\{s.status.key()}")
      .collect()
  }
}

///|
fn evaluate(
  workflow : @workflows.EffectiveWorkflow,
  stage_id : String,
  facts : Array[@workflows.ArtifactFact],
  tracked~ : Array[String] = [],
  at~ : String = "2026-03-02T00:00:00Z",
) -> @workflows.ContractEvaluation {
  workflow.evaluate(
    stage(stage_id),
    work_item=iri(add_status),
    facts~,
    tracked=tracked.map(kind),
    time=instant(at),
  )
}
