///|
/// What a scenario states for the workflow of the policy root.
priv enum StatedPreset {
  /// The policy root names no workflow.
  NotNamed
  /// The policy root names the workflow with this name.
  NameOf(String)
  /// The policy root names a workflow with this text, which is not the name
  /// of a workflow.
  NotAName(String)
  /// The caller cannot read the workflow policy of the policy root.
  NotReadable
}

///|
/// The state of a workflow pack scenario: the packs and the settings of the
/// layers, and the results of the steps.
struct WorkflowState {
  policy_packs : Array[(String, String)]
  workspace_packs : Array[(String, String)]
  mut preset : StatedPreset
  mut select : String?
  settings : Array[@workflows.Setting]
  mut parsed : Result[@workflows.WorkflowPack, @workflows.WorkflowPackError]?
  mut effective : @workflows.EffectiveWorkflow?
  mut second : @workflows.EffectiveWorkflow?
  facts : Array[@workflows.ArtifactFact]
  tracked : Array[@workflows.ArtifactKind]
  mut evaluation : @workflows.ContractEvaluation?
  mut failures : Array[@workflows.TestFailure]?
  mut made_fact : Result[@workflows.ArtifactFact, @workflows.ArtifactFactError]?
}

///|
fn WorkflowState::empty() -> WorkflowState {
  {
    policy_packs: [],
    workspace_packs: [],
    preset: NotNamed,
    select: None,
    settings: [],
    parsed: None,
    effective: None,
    second: None,
    facts: [],
    tracked: [],
    evaluation: None,
    failures: None,
    made_fact: None,
  }
}

///|
/// The pack of the running example of the requirements.
let workflow_running_example : String =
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
/// The file that states the settings of the workspace.
let workflow_settings_file : String = ".mission-control/workflow.toml"

///|
fn sourced_packs(
  pairs : Array[(String, String)],
) -> Array[@workflows.SourcedPack] raise {
  let out : Array[@workflows.SourcedPack] = []
  for pair in pairs {
    let pack = @workflows.WorkflowPack::parse(pair.1) catch {
      error => fail("the pack \{pair.0} does not parse: \{error.message()}")
    }
    out.push(@workflows.SourcedPack(pack, @workflows.PackPath(pair.0)))
  }
  out
}

///|
fn WorkflowState::merge(
  self : WorkflowState,
) -> @workflows.EffectiveWorkflow raise {
  let preset : @workflows.PolicyPreset = match self.preset {
    NotNamed => NoPreset
    NameOf(text) => Named(@workflows.WorkflowName(text))
    NotAName(text) => Invalid(@workflows.InvalidPreset::NotAName(text))
    NotReadable => Invalid(PolicyNotReadable)
  }
  let select : @workflows.WorkflowName? = match self.select {
    Some(text) => Some(@workflows.WorkflowName(text))
    None => None
  }
  @workflows.merge(
    policy=@workflows.PolicyLayer(
      preset~,
      packs=sourced_packs(self.policy_packs),
    ),
    workspace=@workflows.WorkspaceLayer(
      preset?=select,
      packs=sourced_packs(self.workspace_packs),
      settings=self.settings,
    ),
  )
}

///|
fn WorkflowState::workflow(
  self : WorkflowState,
) -> @workflows.EffectiveWorkflow raise {
  match self.effective {
    Some(workflow) => workflow
    None => fail("this step needs merged layers")
  }
}

///|
fn WorkflowState::pack(self : WorkflowState) -> @workflows.WorkflowPack raise {
  match self.parsed {
    Some(Ok(pack)) => pack
    Some(Err(error)) => fail("the pack does not parse: \{error.message()}")
    None => fail("this step needs a parsed pack")
  }
}

///|
fn WorkflowState::definition(
  self : WorkflowState,
) -> @workflows.Definition raise {
  match self.pack() {
    Defines(definition) => definition
    Changes(_) => fail("the pack is a change pack")
  }
}

///|
fn WorkflowState::refusal(
  self : WorkflowState,
) -> (Int32, @workflows.PackProblem) raise {
  match self.parsed {
    Some(Err(WorkflowPackError(line~, problem~))) => (line, problem)
    Some(Ok(_)) => fail("the pack parses")
    None => fail("this step needs a parsed pack")
  }
}

///|
fn WorkflowState::stage(
  self : WorkflowState,
  id : String,
) -> @workflows.EffectiveStage raise {
  match self.workflow().stage(@workflows.StageId(id)) {
    Some(stage) => stage
    None => fail("the effective workflow has no stage \{id}")
  }
}

///|
fn contract_list(text : String) -> @workflows.ContractList raise {
  match text {
    "requires" => Requires
    "produces" => Produces
    _ => fail("unknown list \{text}")
  }
}

///|
fn WorkflowState::entry(
  self : WorkflowState,
  kind : String,
  list : String,
  stage : String,
) -> @workflows.EffectiveEntry raise {
  let wanted = @workflows.ArtifactKind(kind)
  match
    self
    .stage(stage)
    .entries(contract_list(list))
    .iter()
    .find_first(e => e.kind == wanted) {
    Some(entry) => entry
    None => fail("the stage \{stage} has no entry \{kind} in \{list}")
  }
}

///|
fn WorkflowState::status(
  self : WorkflowState,
  kind : String,
  list : String,
) -> @workflows.EntryStatus? raise {
  let wanted = @workflows.ArtifactKind(kind)
  match self.evaluation {
    Some(Evaluated(statuses)) =>
      statuses
      .entries(contract_list(list))
      .iter()
      .find_first(s => s.kind == wanted)
    Some(StageNotInWorkflow) => fail("the stage is not in the workflow")
    None => fail("this step needs an evaluated contract")
  }
}

///|
fn WorkflowState::found_status(
  self : WorkflowState,
  kind : String,
  list : String,
) -> @workflows.EntryStatus raise {
  match self.status(kind, list) {
    Some(status) => status
    None => fail("the contract has no status for \{kind} in \{list}")
  }
}

///|
/// The kinds of the entries that are not waived, as `a, b`.
fn kinds_text(entries : ReadOnlyArray[@workflows.EffectiveEntry]) -> String {
  entries
  .iter()
  .filter(e => !e.waived)
  .map(e => e.kind.pack_text())
  .collect()
  .join(", ")
}

///|
fn defined_kinds_text(
  entries : ReadOnlyArray[@workflows.DefinedEntry],
) -> String {
  entries.iter().map(e => e.kind.pack_text()).collect().join(", ")
}

///|
fn transitions_text(
  transitions : ReadOnlyArray[@workflows.StageTransition],
) -> String {
  transitions.iter().map(t => "\{t.from}>\{t.to}").collect().join(", ")
}

///|
fn workflow_instant(text : String) -> @okf.Instant raise {
  match @okf.Instant::parse(text) {
    Some(instant) => instant
    None => fail("not an instant: \{text}")
  }
}

///|
/// The four texts of a merge step, for a table with the columns `layer`,
/// `source`, `change` and `result`.
fn step_row(step : @workflows.MergeStep) -> Array[String] {
  let layer = match step.layer {
    Preset => "preset"
    PolicyRoot => "policy root"
    Workspace => "workspace"
  }
  let source = match step.source {
    BuiltIn(name) => name.to_string()
    PackFile(path) => path.to_string()
    Setting(file~, key~) => "\{file}#\{key}"
  }
  let change = match step.change {
    Defined => "defined"
    EntryAdded => "entry added"
    ProducerSet(producer) => "producer \{producer}"
    Waived => "waived"
    ScoreFloorSet(value) => "score floor \{value.to_int()}"
    StageTurnedOn => "stage on"
    StageTurnedOff => "stage off"
    MarkSet(mark) => "mark \{mark}"
    StepAdded => "step added"
    StepTurnedOn => "step on"
    StepTurnedOff => "step off"
    RoleAdded(role) => "role added \{role.pack_text()}"
    RoleRemoved(role) => "role removed \{role.pack_text()}"
    NestedWorkflowAdded(wf) => "nested workflow added \{wf}"
    NestedWorkflowRemoved(wf) => "nested workflow removed \{wf}"
  }
  let result = match step.result {
    Applied => "applied"
    Refused(NotOverridable) => "refused: not overridable"
    Refused(MarkNotPermitted) => "refused: mark not permitted"
    Refused(InitialStage) => "refused: initial stage"
    NotApplied(SameValue) => "not applied: same value"
  }
  [layer, source, change, result]
}

///|
/// An IRI from a text with one of the prefixes `delivery:`, `kind:`, `rdf:`
/// and `dcterms:`, or from the text of an absolute IRI.
fn prefixed_iri(text : String) -> @rdf.Iri raise {
  let expanded = if text.has_prefix("delivery:") {
    @workflows.delivery_namespace + text[9:].to_owned()
  } else if text.has_prefix("kind:") {
    @workflows.artifact_kind_namespace + text[5:].to_owned()
  } else if text.has_prefix("role:") {
    @workflows.role_namespace + text[5:].to_owned()
  } else if text == "rdf:type" {
    @rdf.Iri::rdf_type().as_str()
  } else if text == "dcterms:isPartOf" {
    @workflows.dcterms_is_part_of().as_str()
  } else {
    text
  }
  @rdf.Iri(expanded)
}

///|
fn has_statement(
  dataset : @rdf.Dataset,
  subject : String,
  predicate : String,
  object : String,
  graph? : @rdf.GraphName,
) -> Bool raise {
  dataset
  .match_quads(
    subject=Some(IriSubject(prefixed_iri(subject))),
    predicate=Some(prefixed_iri(predicate)),
    object=Some(IriObject(prefixed_iri(object))),
    graph~,
  )
  .length() ==
  1
}

///|
/// True when a statement of the dataset has this IRI as its subject or object.
fn mentions_iri(dataset : @rdf.Dataset, text : String) -> Bool raise {
  let iri = prefixed_iri(text)
  dataset
  .quads()
  .iter()
  .any(quad => {
    quad.subject() == IriSubject(iri) || quad.object() == IriObject(iri)
  })
}

///|
fn configure_workflow_packs(world : OkfWorld, setup : @moonspec.Setup) -> Unit {
  let state = world.workflows
  setup.then0("the definition has no effective triggers", () => {
    @expect.expect(state.definition().effective().triggers.length()).to_equal(0)
  })
  setup.then0(
    "the budget review requests the delivery manager on entry into Off plan",
    () => {
      guard state.definition().effective().triggers is [review] else {
        fail("expected one review")
      }
      let role = @workflows.Role("delivery-manager")
      @expect.expect_all(s => {
        s.expect(review.rule.id.to_string()).to_equal("budget-review")
        s.expect(review.rule.source).to_equal(RunHealthChanged(OffPlan))
        s.expect(review.rule.action).to_equal(EnlistAgent(role))
        s.expect(review.rule.policy).to_equal(Automatic)
        s.expect(review.line).to_equal(5)
      })
    },
  )
  setup.then0(
    "the trigger trace keeps the protected review and accepts the restriction",
    () => {
      let workflow = state.workflow()
      guard workflow.triggers is [review, check] &&
        workflow.problems is [problem] &&
        review.steps is [original, refused] &&
        check.steps is [before, after] else {
        fail("expected two decisions per rule")
      }
      let role = @workflows.Role("delivery-manager")
      let policy = @workflows.PackPath("policy.yaml")
      let team = @workflows.PackPath("team.yaml")
      let stage = @workflows.StageId("propose")
      @expect.expect_all(s => {
        s.expect(review.rule.action).to_equal(EnlistAgent(role))
        s.expect(review.layer).to_equal(PolicyRoot)
        s.expect(review.source).to_equal(PackFile(policy))
        s.expect(original.result).to_equal(Ok(review.revision))
        s.expect(refused.result).to_equal(Err(Protected))
        s.expect(refused.source).to_equal(PackFile(team))
        s.expect(refused.line).to_equal(4)
        s.expect(problem.sources).to_equal([PackFile(team), PackFile(policy)])
        s.expect(check.layer).to_equal(Workspace)
        s.expect(check.source).to_equal(PackFile(team))
        s.expect(check.rule.policy).to_equal(Approval)
        s.expect(check.rule.conditions).to_equal([Stage(stage)])
        s
        .expect(check.rule.cooldown.map(d => d.millis()))
        .to_equal(Some(300000L))
        s.expect(before.result == after.result).to_equal(false)
        s.expect(after.result).to_equal(Ok(check.revision))
      })
    },
  )
  // The layers.
  setup.given2("the workflow pack {string} of the workspace:", (
    path : String,
    doc : @moonspec.DocString,
  ) => state.workspace_packs.push((path, doc.content)))
  setup.given2("the workflow pack {string} of the policy root:", (
    path : String,
    doc : @moonspec.DocString,
  ) => state.policy_packs.push((path, doc.content)))
  setup.given1(
    "the running example as the workflow pack {string} of the workspace",
    (path : String) => {
      state.workspace_packs.push((path, workflow_running_example))
    },
  )
  setup.given1(
    "the running example as the workflow pack {string} of the policy root",
    (path : String) => state.policy_packs.push((path, workflow_running_example)),
  )
  setup.given1("the policy root names the workflow {string}", (name : String) => {
    state.preset = NameOf(name)
  })
  setup.given1(
    "the policy root names a workflow with the text {string}, which is not a workflow name",
    (text : String) => state.preset = NotAName(text),
  )
  setup.given0("the workflow policy of the policy root cannot be read", () => {
    state.preset = NotReadable
  })
  setup.given1("the workspace selects the workflow {string}", (name : String) => {
    state.select = Some(name)
  })
  setup.given2("the setting {string} gives the score floor {int}", (
    key : String,
    value : Int32,
  ) => {
    state.settings.push(
      @workflows.Setting(
        FloorOf(@workflows.ScoreFloor(value)),
        file=workflow_settings_file,
        key~,
      ),
    )
  })
  setup.given3("the setting {string} turns the stage {string} {string}", (
    key : String,
    stage : String,
    to : String,
  ) => {
    let enabled = match to {
      "on" => true
      "off" => false
      _ => fail("unknown state \{to}")
    }
    state.settings.push(
      @workflows.Setting(
        StageState(@workflows.StageId(stage), enabled),
        file=workflow_settings_file,
        key~,
      ),
    )
  })
  // The parse of a pack.
  setup.when1("the workflow pack is parsed:", (doc : @moonspec.DocString) => {
    state.parsed = Some(
      try @workflows.WorkflowPack::parse(doc.content) catch {
        error => Err(error)
      } noraise {
        pack => Ok(pack)
      },
    )
  })
  setup.when0("the running example is parsed", () => {
    state.parsed = Some(
      try @workflows.WorkflowPack::parse(workflow_running_example) catch {
        error => Err(error)
      } noraise {
        pack => Ok(pack)
      },
    )
  })
  setup.then1("the parse gives a definition with the name {string}", (
    name : String,
  ) => @expect.expect(state.definition().name.to_string()).to_equal(name))
  setup.then2("the parse gives a change pack {string} of {string}", (
    name : String,
    base : String,
  ) => {
    guard state.pack() is Changes(change) else { fail("a change pack") }
    @expect.expect((change.name.to_string(), change.base.to_string())).to_equal(
      (name, base),
    )
  })
  setup.then3(
    "the definition has the initial stage {string}, the stages {string} and the transitions {string}",
    (initial : String, stages : String, transitions : String) => {
      let definition = state.definition()
      @expect.expect(
        (
          definition.initial.to_string(),
          definition.stages
          .iter()
          .map(s => s.id.to_string())
          .collect()
          .join(", "),
          transitions_text(definition.transitions),
        ),
      ).to_equal((initial, stages, transitions))
    },
  )
  setup.then1("the parsed workflow has the title {string}", (title : String) => {
    @expect.expect(state.pack().title()).to_equal(title)
  })
  setup.then2("the defined stage {string} has the label {string}", (
    id : String,
    label : String,
  ) => {
    guard state.definition().stage(@workflows.StageId(id)) is Some(stage) else {
      fail("no stage \{id}")
    }
    @expect.expect(stage.label).to_equal(label)
  })
  setup.then3(
    "the defined stage {string} requires {string} and produces {string}",
    (id : String, requires : String, produces : String) => {
      guard state.definition().stage(@workflows.StageId(id)) is Some(stage) else {
        fail("no stage \{id}")
      }
      @expect.expect(
        (defined_kinds_text(stage.requires), defined_kinds_text(stage.produces)),
      ).to_equal((requires, produces))
    },
  )
  setup.then4(
    "the defined entry {string} of {string} of the stage {string} has the producer {string}",
    (kind : String, list : String, id : String, producer : String) => {
      guard state.definition().stage(@workflows.StageId(id)) is Some(stage) else {
        fail("no stage \{id}")
      }
      let entries = match contract_list(list) {
        Requires => stage.requires
        Produces => stage.produces
      }
      let wanted = @workflows.ArtifactKind(kind)
      guard entries.iter().find_first(e => e.kind == wanted) is Some(entry) else {
        fail("no entry \{kind}")
      }
      @expect.expect(entry.producer.map(p => p.to_string())).to_equal(
        Some(producer),
      )
      // The producer is a valid OKF actor.
      @expect.expect(entry.producer.map(p => p.actor().is_valid())).to_equal(
        Some(true),
      )
    },
  )
  setup.then2("the kind {string} is the IRI {string}", (
    kind : String,
    iri : String,
  ) => @expect.expect(@workflows.ArtifactKind(kind).to_string()).to_equal(iri))
  setup.then2("the definition has the score floor {int} {string} the mark", (
    value : Int32,
    mark : String,
  ) => {
    let floor = state.definition().score_floor
    @expect.expect((floor.value.to_int(), floor.overridable)).to_equal(
      (value, mark == "with"),
    )
  })
  setup.then1("the parse is refused with a problem that names {string}", (
    text : String,
  ) => {
    let (_, problem) = state.refusal()
    @expect.expect(problem.message().contains(text)).to_equal(true)
  })
  setup.then1("the parse is refused on line {int}", (line : Int32) => {
    let (actual, _) = state.refusal()
    @expect.expect(actual).to_equal(line)
  })
  setup.then0("the parse is refused with a line and a problem", () => {
    let (line, problem) = state.refusal()
    @expect.expect(line >= 1 && problem.message().length() > 0).to_equal(true)
  })
  setup.then0("the parse raises no error", () => {
    let _ = state.pack()
  })
  // The merge of the layers.
  setup.when0("the layers are merged", () => {
    state.effective = Some(state.merge())
  })
  setup.when0("the layers are merged a second time", () => {
    state.second = Some(state.merge())
  })
  setup.then0("the two effective workflows are equal", () => {
    @expect.expect(state.second).to_equal(Some(state.workflow()))
  })
  setup.then1("the effective workflow has the name {string}", (name : String) => {
    @expect.expect(state.workflow().name.to_string()).to_equal(name)
  })
  setup.then1("the effective workflow has the definition {string}", (
    name : String,
  ) => @expect.expect(state.workflow().definition.to_string()).to_equal(name))
  setup.then1("the effective workflow has the title {string}", (title : String) => {
    @expect.expect(state.workflow().title).to_equal(title)
  })
  setup.then1("the effective workflow has the stages {string}", (list : String) => {
    @expect.expect(
      state.workflow().stages.iter().map(s => s.id.to_string()).collect(),
    ).to_equal(items(list))
  })
  setup.then1("the effective workflow has the transitions {string}", (
    list : String,
  ) => {
    @expect.expect(transitions_text(state.workflow().transitions)).to_equal(
      list,
    )
  })
  setup.then0("the effective workflow has no transition", () => {
    @expect.expect(state.workflow().transitions.length()).to_equal(0)
  })
  setup.then2("the stage {string} is {string}", (id : String, to : String) => {
    @expect.expect(if state.stage(id).enabled { "on" } else { "off" }).to_equal(
      to,
    )
  })
  setup.then1("the effective workflow has no stage {string}", (id : String) => {
    @expect.expect(state.workflow().stage(@workflows.StageId(id)) is None).to_equal(
      true,
    )
  })
  setup.then3("the stage {string} requires {string} and produces {string}", (
    id : String,
    requires : String,
    produces : String,
  ) => {
    let stage = state.stage(id)
    @expect.expect((kinds_text(stage.requires), kinds_text(stage.produces))).to_equal(
      (requires, produces),
    )
  })
  setup.then1("the effective score floor is {int}", (value : Int32) => {
    @expect.expect(state.workflow().score_floor.value.to_int()).to_equal(value)
  })
  setup.then1("the score floor is {string}", (mark : String) => {
    @expect.expect(
      if state.workflow().score_floor.overridable {
        "overridable"
      } else {
        "not overridable"
      },
    ).to_equal(mark)
  })
  setup.then0("the merge reports no problem", () => {
    @expect.expect(
      state.workflow().problems.iter().map(p => p.message).collect(),
    ).to_equal([])
  })
  setup.then1("the merge reports the problems {string}", (list : String) => {
    @expect.expect(
      state.workflow().problems.iter().map(p => p.code.key()).collect(),
    ).to_equal(items(list))
  })
  setup.then2("a {string} problem names {string}", (
    code : String,
    text : String,
  ) => {
    let messages = state.workflow().problems
      .iter()
      .filter(p => p.code.key() == code)
      .map(p => p.message)
      .collect()
    guard messages.iter().any(m => m.contains(text)) else {
      fail("no \{code} problem names \{text}: " + messages.join("; "))
    }
  })
  setup.then1("the merge applies the packs {string}", (list : String) => {
    let actual = state.workflow().applied
      .iter()
      .map(a => {
        let layer = match a.layer {
          Preset => "preset"
          PolicyRoot => "policy root"
          Workspace => "workspace"
        }
        "\{layer} \{a.name}"
      })
      .collect()
    @expect.expect(actual).to_equal(items(list))
  })
  setup.then4(
    "the entry {string} of {string} of the stage {string} is {string}",
    (kind : String, list : String, stage : String, to : String) => {
      let entry = state.entry(kind, list, stage)
      @expect.expect(if entry.waived { "waived" } else { "required" }).to_equal(
        to,
      )
    },
  )
  setup.then4(
    "the entry {string} of {string} of the stage {string} has the producer {string}",
    (kind : String, list : String, stage : String, producer : String) => {
      @expect.expect(
        state.entry(kind, list, stage).producer.map(p => p.to_string()),
      ).to_equal(Some(producer))
    },
  )
  setup.then3(
    "the entry {string} of {string} of the stage {string} is not overridable",
    (kind : String, list : String, stage : String) => {
      @expect.expect(state.entry(kind, list, stage).overridable).to_equal(false)
    },
  )
  setup.then4(
    "the entry {string} of {string} of the stage {string} has the steps:",
    (kind : String, list : String, stage : String, table : @moonspec.DataTable) => {
      @expect.expect(
        state.entry(kind, list, stage).steps.iter().map(step_row).collect(),
      ).to_equal(table_rows(table, ["layer", "source", "change", "result"]))
    },
  )
  setup.then1("the score floor has the steps:", (table : @moonspec.DataTable) => {
    @expect.expect(
      state.workflow().score_floor.steps.iter().map(step_row).collect(),
    ).to_equal(table_rows(table, ["layer", "source", "change", "result"]))
  })
  setup.then0("each step of the effective workflow has the preset layer", () => {
    let workflow = state.workflow()
    let steps = workflow.score_floor.steps.iter().collect()
    for stage in workflow.stages {
      steps.append(stage.steps.iter().collect())
      for entry in stage.requires {
        steps.append(entry.steps.iter().collect())
      }
      for entry in stage.produces {
        steps.append(entry.steps.iter().collect())
      }
    }
    @expect.expect(steps.iter().all(s => s.layer is Preset)).to_equal(true)
  })
  setup.then2("the next stage of {string} is {string}", (
    id : String,
    next : String,
  ) => {
    @expect.expect(
      state
      .workflow()
      .next_stage(@workflows.StageId(id))
      .map(s => s.to_string()),
    ).to_equal(Some(next))
  })
  setup.then1("the stage {string} has no next stage", (id : String) => {
    @expect.expect(
      state
      .workflow()
      .next_stage(@workflows.StageId(id))
      .map(s => s.to_string()),
    ).to_equal(None)
  })
  // Artifact facts and the evaluation of a contract.
  setup.when2(
    "a fact is made that was observed at {string} and stops being valid at {string}",
    (observed : String, until : String) => {
      state.made_fact = Some(
        try
          @workflows.ArtifactFact(
            artifact=@rdf.Iri(
              "https://mission-control.local/files/workspace/proposal.md",
            ),
            kind=@workflows.ArtifactKind("proposal"),
            work_item=@rdf.Iri("urn:mc:intent:add-status-1a2b3c4d"),
            origin=BuiltIn,
            observed=workflow_instant(observed),
            valid_until=workflow_instant(until),
          )
        catch {
          @workflows.ArtifactFactError::EndsBeforeObservation(..) as error =>
            Err(error)
          error => raise error
        } noraise {
          fact => Ok(fact)
        },
      )
    },
  )
  setup.then0("the fact is refused", () => {
    @expect.expect(state.made_fact is Some(Err(_))).to_equal(true)
  })
  setup.given2("a fact of the kind {string} for the work item {string}", (
    kind : String,
    item : String,
  ) => {
    state.facts.push(
      @workflows.ArtifactFact(
        artifact=@rdf.Iri(
          "https://mission-control.local/files/workspace/artifact-\{state.facts.length()}.md",
        ),
        kind=@workflows.ArtifactKind(kind),
        work_item=@rdf.Iri(item),
        origin=BuiltIn,
        observed=workflow_instant("2026-02-01T00:00:00Z"),
      ),
    )
  })
  setup.given3(
    "a fact of the kind {string} for the work item {string} by {string}",
    (kind : String, item : String, producer : String) => {
      state.facts.push(
        @workflows.ArtifactFact(
          artifact=@rdf.Iri(
            "https://mission-control.local/files/workspace/artifact-\{state.facts.length()}.md",
          ),
          kind=@workflows.ArtifactKind(kind),
          work_item=@rdf.Iri(item),
          producer=@workflows.Producer(producer),
          origin=BuiltIn,
          observed=workflow_instant("2026-02-01T00:00:00Z"),
        ),
      )
    },
  )
  setup.given3(
    "a fact of the kind {string} for the work item {string} that stops being valid at {string}",
    (kind : String, item : String, until : String) => {
      state.facts.push(
        @workflows.ArtifactFact(
          artifact=@rdf.Iri(
            "https://mission-control.local/files/workspace/artifact-\{state.facts.length()}.md",
          ),
          kind=@workflows.ArtifactKind(kind),
          work_item=@rdf.Iri(item),
          origin=BuiltIn,
          observed=workflow_instant("2026-02-01T00:00:00Z"),
          valid_until=workflow_instant(until),
        ),
      )
    },
  )
  setup.then0("the first fact has no producer and no end", () => {
    guard state.facts is [fact, ..] else { fail("no fact") }
    @expect.expect((fact.producer is None, fact.valid_until is None)).to_equal(
      (true, true),
    )
  })
  setup.given1("the tracked kinds {string}", (list : String) => {
    for text in items(list) {
      state.tracked.push(@workflows.ArtifactKind(text))
    }
  })
  setup.when3(
    "the contract of the stage {string} is evaluated for {string} at {string}",
    (stage : String, item : String, time : String) => {
      state.evaluation = Some(
        state
        .workflow()
        .evaluate(
          @workflows.StageId(stage),
          work_item=@rdf.Iri(item),
          facts=state.facts,
          tracked=state.tracked,
          time=workflow_instant(time),
        ),
      )
    },
  )
  setup.then4(
    "the kind {string} of {string} has the status {string} with {int} artifacts",
    (kind : String, list : String, status : String, count : Int32) => {
      let found = state.found_status(kind, list)
      @expect.expect((found.status.key(), found.artifacts.length())).to_equal(
        (status, count),
      )
    },
  )
  setup.then3("the kind {string} of {string} has the status {string}", (
    kind : String,
    list : String,
    status : String,
  ) => {
    @expect.expect(state.found_status(kind, list).status.key()).to_equal(status)
  })
  setup.then3(
    "the kind {string} of {string} names the expected producer {string}",
    (kind : String, list : String, producer : String) => {
      @expect.expect(state.found_status(kind, list).detail).to_equal(
        Some(ProducerExpected(@workflows.Producer(producer))),
      )
    },
  )
  setup.then2("the kind {string} of {string} has no detail", (
    kind : String,
    list : String,
  ) => @expect.expect(state.found_status(kind, list).detail).to_equal(None))
  setup.then2("the contract has no status for the kind {string} of {string}", (
    kind : String,
    list : String,
  ) => @expect.expect(state.status(kind, list) is None).to_equal(true))
  setup.then0("the result is stage not in workflow", () => {
    @expect.expect(state.evaluation).to_equal(Some(StageNotInWorkflow))
  })
  // The tests of a pack.
  setup.when0("the tests of the parsed pack are run", () => {
    state.failures = Some(state.definition().run_tests())
  })
  setup.then0("the run reports no difference", () => {
    @expect.expect(state.failures.map(list => list.map(f => f.message()))).to_equal(
      Some([]),
    )
  })
  setup.then4(
    "the run reports for the test {string} that the kind {string} has the status {string} and not {string}",
    (name : String, kind : String, actual : String, expected : String) => {
      guard state.failures
        is Some(
          [
            StatusDiffers(
              test_name~,
              kind=found,
              expected=wanted,
              actual=given,
              ..
            ),
          ],
        ) else {
        fail("one difference of a status")
      }
      @expect.expect((test_name, found.pack_text(), given.key(), wanted.key())).to_equal(
        (name, kind, actual, expected),
      )
    },
  )
  setup.then0(
    "each built-in pack has tests, and no test reports a difference",
    () => {
      @expect.expect_all(s => {
        for text in @workflows.builtin_pack_texts() {
          guard @workflows.WorkflowPack::parse(text) is Defines(definition) else {
            fail("a built-in pack is a definition")
          }
          s
          .expect(
            definition.tests.length() >= 1,
            label="\{definition.name} tests",
          )
          .to_equal(true)
          s
          .expect(
            definition.run_tests().map(f => f.message()),
            label="\{definition.name} differences",
          )
          .to_equal([])
          s
          .expect(
            definition.effective().problems.length(),
            label="\{definition.name} problems",
          )
          .to_equal(0)
        }
      })
    },
  )
  // The register and the datasets.
  setup.then3(
    "the register for the concept type {string} and the field {string} has the states {string}",
    (concept_type : String, key : String, list : String) => {
      let workflow = state.workflow()
      let register = workflow.register(
        @okf.ConceptType(concept_type),
        @okf.FieldKey(key),
      )
      @expect.expect(
        (
          register.name().to_string(),
          register.states().iter().map(s => s.to_string()).collect(),
          register.transitions().iter().all(t => t.obligations().is_empty()),
        ),
      ).to_equal((workflow.name.to_string(), items(list), true))
    },
  )
  setup.then3("the register {string} the change from {string} to {string}", (
    verb : String,
    from : String,
    to : String,
  ) => {
    let register = state
      .workflow()
      .register(@okf.ConceptType("Change"), @okf.FieldKey("stage"))
    let allowed = register
      .transitions()
      .iter()
      .any(t => {
        t.to().to_string() == to &&
        t.from().iter().any(s => s.to_string() == from)
      })
    @expect.expect(if allowed { "allows" } else { "denies" }).to_equal(verb)
  })
  setup.then2("the profile has the name {string} and {int} register", (
    name : String,
    count : Int32,
  ) => {
    let profile = state
      .workflow()
      .profile(@okf.ConceptType("Change"), @okf.FieldKey("stage"))
    @expect.expect(
      (
        @knowledge.Profile::name(profile),
        @knowledge.Profile::registers(profile).length(),
      ),
    ).to_equal((name, count))
  })
  setup.then3(
    "the dataset of the workflow has the statement {string} {string} {string}",
    (subject : String, predicate : String, object : String) => {
      @expect.expect(
        has_statement(
          state.workflow().to_dataset(),
          subject,
          predicate,
          object,
          graph=DefaultGraph,
        ),
      ).to_equal(true)
    },
  )
  setup.then3(
    "the dataset of the workflow has {int} statements with {string} from {string}",
    (count : Int32, predicate : String, subject : String) => {
      @expect.expect(
        state
        .workflow()
        .to_dataset()
        .match_quads(
          subject=Some(IriSubject(prefixed_iri(subject))),
          predicate=Some(prefixed_iri(predicate)),
        )
        .length(),
      ).to_equal(count)
    },
  )
  setup.then1("the dataset of the workflow has no statement about {string}", (
    iri : String,
  ) => {
    @expect.expect(mentions_iri(state.workflow().to_dataset(), iri)).to_equal(
      false,
    )
  })
  setup.then1(
    "the dataset of the facts has {int} statements, each in the graph of the built-in origin",
    (count : Int32) => {
      let dataset = @workflows.facts_dataset(state.facts)
      @expect.expect((dataset.length(), dataset.graph_names().iter().collect())).to_equal(
        (count, [@view.FactOrigin::BuiltIn.graph_name()]),
      )
    },
  )
  setup.then3(
    "the dataset of the facts has the statement {string} {string} {string}",
    (subject : String, predicate : String, object : String) => {
      @expect.expect(
        has_statement(
          @workflows.facts_dataset(state.facts),
          subject,
          predicate,
          object,
          graph=@view.FactOrigin::BuiltIn.graph_name(),
        ),
      ).to_equal(true)
    },
  )
  setup.then1("the dataset of the facts has no statement with {string}", (
    predicate : String,
  ) => {
    @expect.expect(
      @workflows.facts_dataset(state.facts)
      .match_quads(predicate=Some(prefixed_iri(predicate)))
      .length(),
    ).to_equal(0)
  })
  setup.given1(
    "an 8-level diamond DAG of workspace workflows rooted at {string}",
    (root_name : String) => {
      let make_def = (wf_name : String, nested : Array[String]) => {
        let joined = nested.join(", ")
        let body = if nested.is_empty() {
          "workflow: \{wf_name}\ninitial: work\nstages:\n  - id: work\n"
        } else {
          "workflow: \{wf_name}\ninitial: work\nstages:\n  - id: work\n    workflows: [\{joined}]\n"
        }
        ("\{wf_name}.yaml", body)
      }
      state.workspace_packs.push(make_def(root_name, ["d1a", "d1b"]))
      for level in 1..<8 {
        let next_a = "d\{level + 1}a"
        let next_b = "d\{level + 1}b"
        state.workspace_packs.push(make_def("d\{level}a", [next_a, next_b]))
        state.workspace_packs.push(make_def("d\{level}b", [next_a, next_b]))
      }
      state.workspace_packs.push(make_def("d8a", []))
      state.workspace_packs.push(make_def("d8b", []))
    },
  )
  setup.given1("a depth-{int} chain of workspace workflows rooted at \"c0\"", (
    depth : Int32,
  ) => {
    for i in 0..<=depth {
      let body = if i < depth {
        "workflow: c\{i}\ninitial: work\nstages:\n  - id: work\n    workflows: [c\{i + 1}]\n"
      } else {
        "workflow: c\{i}\ninitial: work\nstages:\n  - id: work\n"
      }
      state.workspace_packs.push(("c\{i}.yaml", body))
    }
  })
  setup.then1("the effective workflow has {int} resolved children", (
    count : Int32,
  ) => {
    let wf = state.workflow()
    @expect.expect(wf.children.length()).to_equal(count)
    for child in wf.children {
      @expect.expect(child.1.children.length()).to_equal(0)
    }
  })
  setup.then1("the effective workflow has the resolved children {string}", (
    list : String,
  ) => {
    let wf = state.workflow()
    @expect.expect(
      wf.children.iter().map(entry => entry.0.to_string()).collect(),
    ).to_equal(items(list))
  })
  setup.then2("the resolved child {string} has score floor {int}", (
    child_name : String,
    expected : Int32,
  ) => {
    guard state.workflow().child(@workflows.WorkflowName(child_name))
      is Some(child) else {
      fail("missing resolved child \{child_name}")
    }
    @expect.expect(child.score_floor.value.to_int()).to_equal(expected)
  })
  setup.then3(
    "the transition from {string} to {string} has the gate {string}",
    (from : String, to : String, gate : String) => {
      let found = state.workflow().transitions
        .iter()
        .find_first(t => t.from.to_string() == from && t.to.to_string() == to)
      @expect.expect(found.bind(t => t.gate).map(g => g.to_string())).to_equal(
        Some(gate),
      )
    },
  )
  setup.then2("the stage {string} has the nested workflows {string}", (
    stage_id : String,
    list : String,
  ) => {
    let stage = state.stage(stage_id)
    @expect.expect(
      stage.nested_workflows.iter().map(w => w.to_string()).collect(),
    ).to_equal(items(list))
  })
  setup.then2("the stage {string} has the roles {string}", (
    stage_id : String,
    list : String,
  ) => {
    let stage = state.stage(stage_id)
    @expect.expect(stage.roles.iter().map(r => r.pack_text()).collect()).to_equal(
      items(list),
    )
  })
  setup.then2("the stage {string} has the steps {string}", (
    stage_id : String,
    list : String,
  ) => {
    let stage = state.stage(stage_id)
    @expect.expect(
      stage.stage_steps.iter().map(st => st.id.to_string()).collect(),
    ).to_equal(items(list))
  })
  setup.then3("the step {string} of stage {string} is {string}", (
    step_id : String,
    stage_id : String,
    expected : String,
  ) => {
    let stage = state.stage(stage_id)
    guard stage.stage_steps
      .iter()
      .find_first(st => st.id.to_string() == step_id)
      is Some(st) else {
      fail("missing step \{step_id} in stage \{stage_id}")
    }
    @expect.expect(if st.enabled { "on" } else { "off" }).to_equal(expected)
  })
  setup.then0(
    "the effective workflow preserves the model policy hooks on pack, stage, and step",
    () => {
      let wf = state.workflow()
      @expect.expect(wf.model_policy_yaml is Some(_)).to_equal(true)
      let refine = state.stage("refine")
      @expect.expect(refine.model_policy_yaml is Some(_)).to_equal(true)
      guard refine.stage_steps
        .iter()
        .find_first(st => st.id.to_string() == "adversarial-review")
        is Some(st) else {
        fail("missing adversarial-review step")
      }
      @expect.expect(st.model_policy_yaml is Some(_)).to_equal(true)
    },
  )
}
