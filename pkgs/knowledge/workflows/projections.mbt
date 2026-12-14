// The OKF register and the RDF datasets of an effective workflow (MODEL-6).
// They are projections: the typed values stay the source of each decision.

///|
/// The OKF register of an effective workflow for concepts of one type. It has
/// the name of the workflow, one state for each stage that is on, in the order
/// of the definition, and no obligation. It allows a change of state from one
/// stage to a second stage only when the workflow has that transition.
///
/// The names of the workflow and of its stages are valid register and state
/// names, so the function raises `@okf.ValueError` only when OKF changes its
/// rules for those names.
pub fn EffectiveWorkflow::register(
  self : EffectiveWorkflow,
  concept_type : @okf.ConceptType,
  state_key : @okf.FieldKey,
) -> @okf.Register raise @okf.ValueError {
  let states : Array[@okf.StateName] = []
  for stage in self.stages {
    if stage.enabled {
      states.push(@okf.StateName(stage.id.to_string()))
    }
  }
  // One OKF transition for each end, with each start of that end.
  let transitions : Array[@okf.Transition] = []
  for stage in self.stages {
    let starts : Array[@okf.StateName] = []
    for t in self.transitions {
      if t.to == stage.id {
        starts.push(@okf.StateName(t.from.to_string()))
      }
    }
    if !starts.is_empty() {
      transitions.push(
        @okf.Transition(@okf.StateName(stage.id.to_string()), from=starts),
      )
    }
  }
  @okf.Register(
    @okf.RegisterName(self.name.to_string()),
    concept_type,
    state_key~,
    states~,
    transitions~,
  )
}

///|
/// An OKF profile with the register of one effective workflow.
pub struct WorkflowProfile {
  priv workflow : EffectiveWorkflow
  priv concept_type : @okf.ConceptType
  priv state_key : @okf.FieldKey
}

///|
/// The OKF profile of an effective workflow for concepts of one type. Its
/// name is the name of the workflow, and it has the one register of
/// `EffectiveWorkflow::register`.
pub fn EffectiveWorkflow::profile(
  self : EffectiveWorkflow,
  concept_type : @okf.ConceptType,
  state_key : @okf.FieldKey,
) -> WorkflowProfile {
  { workflow: self, concept_type, state_key, }
}

///|
pub impl @knowledge.Profile for WorkflowProfile with fn name(self) {
  self.workflow.name.to_string()
}

///|
pub impl @knowledge.Profile for WorkflowProfile with fn registers(self) {
  [self.workflow.register(self.concept_type, self.state_key)]
}

///|
/// The namespace of the delivery model of the project data dictionary.
pub let delivery_namespace : String = "https://mission-control.local/ns/delivery#"

///|
/// The classes and the properties of the delivery model that the datasets
/// use, by their local names in `delivery_namespace`.
pub let delivery_term_names : ReadOnlyArray[String] = [
  "Workflow", "Stage", "Step", "Transition", "Gate", "Contract", "Artifact", "Producer",
  "Role", "hasStage", "hasStep", "hasNestedWorkflow", "hasRole", "hasTransition",
  "hasGate", "fromStage", "toStage", "hasContract", "requires", "produces", "ofKind",
  "producedBy",
]

///|
fn delivery(name : String) -> @rdf.Iri {
  mechanical_iri(delivery_namespace + name)
}

///|
/// The IRI of the Dublin Core term `isPartOf`, from an artifact to its work
/// item. The delivery model has no property for this relation.
pub fn dcterms_is_part_of() -> @rdf.Iri {
  mechanical_iri("http://purl.org/dc/terms/isPartOf")
}

///|
let hex_digits : String = "0123456789ABCDEF"

///|
/// The text with each byte that is not an RFC 3986 unreserved character in
/// percent-encoded form.
fn percent_encode(text : String) -> String {
  let out = StringBuilder()
  for byte in @utf8.encode(text) {
    let code = byte.to_int()
    let unreserved = (code >= 'a'.to_int() && code <= 'z'.to_int()) ||
      (code >= 'A'.to_int() && code <= 'Z'.to_int()) ||
      (code >= '0'.to_int() && code <= '9'.to_int()) ||
      code == '-'.to_int() ||
      code == '.'.to_int() ||
      code == '_'.to_int() ||
      code == '~'.to_int()
    if unreserved {
      out.write_char(code.unsafe_to_char())
    } else {
      out.write_char('%')
      out.write_char(hex_digits[code / 16].to_int().unsafe_to_char())
      out.write_char(hex_digits[code % 16].to_int().unsafe_to_char())
    }
  }
  out.to_string()
}

///|
/// The IRI of a producer: `urn:mc:actor:<actor>`, with the text of the actor
/// in percent-encoded form. `team:security` gives
/// `urn:mc:actor:team%3Asecurity`.
pub fn Producer::iri(self : Producer) -> @rdf.Iri {
  mechanical_iri("urn:mc:actor:" + percent_encode(self.text))
}

///|
/// The IRI of a workflow by its name: `urn:mc:workflow:<name>`.
pub fn workflow_iri(name : WorkflowName) -> @rdf.Iri {
  mechanical_iri("urn:mc:workflow:\{name}")
}

///|
/// The IRI of the workflow: `urn:mc:workflow:<name>`.
pub fn EffectiveWorkflow::iri(self : EffectiveWorkflow) -> @rdf.Iri {
  workflow_iri(self.name)
}

///|
/// The IRI of a stage of the workflow:
/// `urn:mc:workflow:<name>:stage:<identifier>`.
pub fn EffectiveWorkflow::stage_iri(
  self : EffectiveWorkflow,
  stage : StageId,
) -> @rdf.Iri {
  mechanical_iri("urn:mc:workflow:\{self.name}:stage:\{stage}")
}

///|
/// The IRI of a step of a stage of the workflow:
/// `urn:mc:workflow:<name>:stage:<stage>:step:<step>`.
pub fn EffectiveWorkflow::step_iri(
  self : EffectiveWorkflow,
  stage : StageId,
  step : StepId,
) -> @rdf.Iri {
  mechanical_iri("urn:mc:workflow:\{self.name}:stage:\{stage}:step:\{step}")
}

///|
/// The IRI of a transition exit gate of the workflow:
/// `urn:mc:workflow:<name>:gate:<gate>`.
pub fn EffectiveWorkflow::gate_iri(
  self : EffectiveWorkflow,
  gate : GateId,
) -> @rdf.Iri {
  mechanical_iri("urn:mc:workflow:\{self.name}:gate:\{gate}")
}

///|
/// The IRI of the contract of a stage: the IRI of the stage with `:contract`.
pub fn EffectiveWorkflow::contract_iri(
  self : EffectiveWorkflow,
  stage : StageId,
) -> @rdf.Iri {
  mechanical_iri("urn:mc:workflow:\{self.name}:stage:\{stage}:contract")
}

///|
/// The IRI of a transition of the workflow:
/// `urn:mc:workflow:<name>:transition:<start>:<end>`.
pub fn EffectiveWorkflow::transition_iri(
  self : EffectiveWorkflow,
  transition : StageTransition,
) -> @rdf.Iri {
  mechanical_iri(
    "urn:mc:workflow:\{self.name}:transition:\{transition.from}:\{transition.to}",
  )
}

///|
fn statement(
  subject : @rdf.Iri,
  predicate : @rdf.Iri,
  object : @rdf.Iri,
  graph? : @rdf.GraphName,
) -> @rdf.Quad {
  @rdf.Quad(
    graph?,
    subject=IriSubject(subject),
    predicate~,
    object=IriObject(object),
  )
}

///|
/// The effective workflow as an RDF dataset, in the default graph, with the
/// terms of the delivery model:
///
/// - the workflow is a `delivery:Workflow`, with `delivery:hasStage` to each
///   stage that is on, which is a `delivery:Stage`;
/// - each such stage has `delivery:hasContract` to a `delivery:Contract`,
///   which has `delivery:requires` or `delivery:produces` to the kind of each
///   entry that is not waived;
/// - the workflow has `delivery:hasTransition` to a `delivery:Transition` for
///   each transition, with `delivery:fromStage` and `delivery:toStage`.
///
/// The dataset has no statement about a stage that is off or a waived entry.
pub fn EffectiveWorkflow::to_dataset(self : EffectiveWorkflow) -> @rdf.Dataset {
  let rdf_type = @rdf.Iri::rdf_type()
  let workflow = self.iri()
  let quads : Array[@rdf.Quad] = [
    statement(workflow, rdf_type, delivery("Workflow")),
  ]
  for stage in self.stages {
    guard stage.enabled else { continue }
    let stage_iri = self.stage_iri(stage.id)
    let contract = self.contract_iri(stage.id)
    quads.push(statement(workflow, delivery("hasStage"), stage_iri))
    quads.push(statement(stage_iri, rdf_type, delivery("Stage")))
    quads.push(statement(stage_iri, delivery("hasContract"), contract))
    quads.push(statement(contract, rdf_type, delivery("Contract")))
    for entry in stage.requires {
      if !entry.waived {
        quads.push(statement(contract, delivery("requires"), entry.kind.iri()))
      }
    }
    for entry in stage.produces {
      if !entry.waived {
        quads.push(statement(contract, delivery("produces"), entry.kind.iri()))
      }
    }
    for role in stage.roles {
      quads.push(statement(stage_iri, delivery("hasRole"), role.iri()))
    }
    for nested in stage.nested_workflows {
      if self.children.iter().any(entry => entry.0 == nested) {
        quads.push(
          statement(
            stage_iri,
            delivery("hasNestedWorkflow"),
            workflow_iri(nested),
          ),
        )
      }
    }
    for step in stage.stage_steps {
      guard step.enabled else { continue }
      let step_iri = self.step_iri(stage.id, step.id)
      quads.push(statement(stage_iri, delivery("hasStep"), step_iri))
      quads.push(statement(step_iri, rdf_type, delivery("Step")))
      for role in step.roles {
        quads.push(statement(step_iri, delivery("hasRole"), role.iri()))
      }
    }
  }
  for transition in self.transitions {
    let iri = self.transition_iri(transition)
    quads.push(statement(workflow, delivery("hasTransition"), iri))
    quads.push(statement(iri, rdf_type, delivery("Transition")))
    quads.push(
      statement(iri, delivery("fromStage"), self.stage_iri(transition.from)),
    )
    quads.push(
      statement(iri, delivery("toStage"), self.stage_iri(transition.to)),
    )
    if transition.gate is Some(gate) {
      let gate_iri = self.gate_iri(gate)
      quads.push(statement(iri, delivery("hasGate"), gate_iri))
      quads.push(statement(gate_iri, rdf_type, delivery("Gate")))
    }
  }
  @rdf.Dataset(quads)
}

///|
/// A list of artifact facts as an RDF dataset. Each fact is in the named
/// graph of its origin: the artifact is a `delivery:Artifact`, has its kind
/// with `delivery:ofKind`, and is `dcterms:isPartOf` its work item. A fact
/// with a producer also has `delivery:producedBy` to a `delivery:Producer`.
pub fn facts_dataset(facts : ArrayView[ArtifactFact]) -> @rdf.Dataset {
  let rdf_type = @rdf.Iri::rdf_type()
  let quads : Array[@rdf.Quad] = []
  for fact in facts {
    let graph = fact.origin.graph_name()
    quads.push(statement(fact.artifact, rdf_type, delivery("Artifact"), graph~))
    quads.push(
      statement(fact.artifact, delivery("ofKind"), fact.kind.iri(), graph~),
    )
    quads.push(
      statement(fact.artifact, dcterms_is_part_of(), fact.work_item, graph~),
    )
    if fact.producer is Some(producer) {
      let iri = producer.iri()
      quads.push(statement(fact.artifact, delivery("producedBy"), iri, graph~))
      quads.push(statement(iri, rdf_type, delivery("Producer"), graph~))
    }
  }
  @rdf.Dataset(quads)
}
