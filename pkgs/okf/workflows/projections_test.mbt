///|
fn delivery(local_name : String) -> @rdf.Iri {
  iri(@workflows.delivery_namespace + local_name)
}

///|
/// True when the dataset has the statement in this graph.
fn has(
  dataset : @rdf.Dataset,
  subject : String,
  predicate : @rdf.Iri,
  object : String,
  graph~ : @rdf.GraphName = DefaultGraph,
) -> Bool {
  dataset
  .match_quads(
    subject=Some(IriSubject(iri(subject))),
    predicate=Some(predicate),
    object=Some(IriObject(iri(object))),
    graph=Some(graph),
  )
  .length() ==
  1
}

///|
/// The objects of the statements of a subject with a predicate.
fn objects(
  dataset : @rdf.Dataset,
  subject : String,
  predicate : @rdf.Iri,
) -> Array[String] {
  dataset
  .match_quads(
    subject=Some(IriSubject(iri(subject))),
    predicate=Some(predicate),
  )
  .iter()
  .filter_map(quad => {
    match quad.object() {
      IriObject(found) => Some(found.as_str())
      _ => None
    }
  })
  .collect()
}

///|
/// True when a statement of the dataset has this IRI as its subject or object.
fn mentions(dataset : @rdf.Dataset, text : String) -> Bool {
  let found = iri(text)
  dataset
  .quads()
  .iter()
  .any(quad => {
    quad.subject() == IriSubject(found) || quad.object() == IriObject(found)
  })
}

///|
test "the dataset of a workflow has its stages, contracts and transitions" {
  let dataset = effective_of(team_delivery).to_dataset()
  let rdf_type = @rdf.Iri::rdf_type()
  let workflow = "urn:mc:workflow:team-delivery"
  let propose = "urn:mc:workflow:team-delivery:stage:propose"
  let done = "urn:mc:workflow:team-delivery:stage:done"
  let contract = propose + ":contract"
  let transition = "urn:mc:workflow:team-delivery:transition:propose:done"
  let kind_ns = @workflows.artifact_kind_namespace
  @expect.expect_all(s => {
    s
    .expect(
      has(dataset, workflow, rdf_type, delivery("Workflow").as_str()),
      label="workflow",
    )
    .to_equal(true)
    // A dataset is a set: it gives its statements in its own order.
    s
    .expect(objects(dataset, workflow, delivery("hasStage")), label="stages")
    .to_equal([done, propose])
    s
    .expect(
      has(dataset, propose, rdf_type, delivery("Stage").as_str()) &&
      has(dataset, done, rdf_type, delivery("Stage").as_str()),
      label="stage class",
    )
    .to_equal(true)
    s
    .expect(
      objects(dataset, propose, delivery("hasContract")),
      label="contract",
    )
    .to_equal([contract])
    s
    .expect(
      has(dataset, contract, rdf_type, delivery("Contract").as_str()),
      label="contract class",
    )
    .to_equal(true)
    s
    .expect(objects(dataset, contract, delivery("requires")), label="requires")
    .to_equal([kind_ns + "proposal"])
    s
    .expect(objects(dataset, contract, delivery("produces")), label="produces")
    .to_equal([kind_ns + "design", kind_ns + "task-list"])
    s
    .expect(
      objects(dataset, workflow, delivery("hasTransition")),
      label="transition",
    )
    .to_equal([transition])
    s
    .expect(
      has(dataset, transition, rdf_type, delivery("Transition").as_str()) &&
      has(dataset, transition, delivery("fromStage"), propose) &&
      has(dataset, transition, delivery("toStage"), done),
      label="ends of the transition",
    )
    .to_equal(true)
    s
    .expect(dataset.graph_names().iter().collect(), label="graphs")
    .to_equal([DefaultGraph])
  })
}

///|
test "the dataset has no statement for a waived entry and a stage that is off" {
  let body =
    #|stages:
    #|  - id: implement
    #|    requires:
    #|      - kind: task-list
    #|        waive: true
    #|
  let workflow = merged(policy=[
    sourced("org.yaml", change("org-policy", "openspec-sdlc-v1", body)),
  ])
  let dataset = workflow.to_dataset()
  let implement = "urn:mc:workflow:openspec-sdlc-v1:stage:implement"
  let security = "urn:mc:workflow:openspec-sdlc-v1:stage:security"
  assert_eq(objects(dataset, implement + ":contract", delivery("requires")), [
    @workflows.artifact_kind_namespace + "requirements-specification",
  ])
  assert_eq(mentions(dataset, security), false)
  assert_eq(mentions(dataset, security + ":contract"), false)
  // The bypass transition of the stage `security`.
  let bypass = "urn:mc:workflow:openspec-sdlc-v1:transition:propose:implement"
  assert_eq(
    has(
      dataset,
      "urn:mc:workflow:openspec-sdlc-v1",
      delivery("hasTransition"),
      bypass,
    ),
    true,
  )
  assert_eq(objects(dataset, bypass, delivery("toStage")), [implement])
  assert_eq(
    objects(
      dataset,
      "urn:mc:workflow:openspec-sdlc-v1",
      delivery("hasTransition"),
    ).length(),
    4,
  )
}

///|
test "each term of the datasets is a term of the delivery model" {
  let dataset = merged(select="regulated-bpmn-v1").to_dataset()
  let facts = @workflows.facts_dataset([
    fact("security-sign-off", by="team:security"),
  ])
  let terms = @workflows.delivery_term_names
    .iter()
    .map(local_name => delivery(local_name))
    .collect()
  let rdf_type = @rdf.Iri::rdf_type()
  for
    quad in [
      ..dataset.quads().iter().collect(),
      ..facts.quads().iter().collect(),
    ] {
    let predicate = quad.predicate()
    if predicate == rdf_type {
      guard quad.object() is IriObject(class) else { fail("an IRI class") }
      assert_true(terms.contains(class))
    } else {
      assert_true(
        terms.contains(predicate) ||
        predicate == @workflows.dcterms_is_part_of(),
      )
    }
  }
  assert_eq(
    @workflows.dcterms_is_part_of().as_str(),
    "http://purl.org/dc/terms/isPartOf",
  )
}

///|
test "a fact is in the named graph of its origin" {
  let one = fact("proposal")
  let dataset = @workflows.facts_dataset([one])
  let graph = @view.FactOrigin::BuiltIn.graph_name()
  let artifact = one.artifact.as_str()
  assert_eq(dataset.length(), 3)
  assert_eq(dataset.graph_names().iter().collect(), [graph])
  assert_eq(
    has(
      dataset,
      artifact,
      @rdf.Iri::rdf_type(),
      delivery("Artifact").as_str(),
      graph~,
    ),
    true,
  )
  assert_eq(
    has(
      dataset,
      artifact,
      delivery("ofKind"),
      @workflows.artifact_kind_namespace + "proposal",
      graph~,
    ),
    true,
  )
  assert_eq(
    has(dataset, artifact, @workflows.dcterms_is_part_of(), add_status, graph~),
    true,
  )
  assert_eq(objects(dataset, artifact, delivery("producedBy")), [])
}

///|
test "a fact with a producer has the producer in its graph" {
  let one = fact("security-sign-off", by="team:security")
  let dataset = @workflows.facts_dataset([one])
  let graph = @view.FactOrigin::BuiltIn.graph_name()
  let actor = "urn:mc:actor:team%3Asecurity"
  assert_eq(producer("team:security").iri().as_str(), actor)
  assert_eq(
    producer("review-agent/2").iri().as_str(),
    "urn:mc:actor:review-agent%2F2",
  )
  assert_eq(dataset.length(), 5)
  assert_eq(
    has(dataset, one.artifact.as_str(), delivery("producedBy"), actor, graph~),
    true,
  )
  assert_eq(
    has(
      dataset,
      actor,
      @rdf.Iri::rdf_type(),
      delivery("Producer").as_str(),
      graph~,
    ),
    true,
  )
}

///|
test "the facts of two origins are in two graphs" {
  let policy = @workflows.ArtifactFact(
    artifact=iri("https://mission-control.local/files/workspace/approval.md"),
    kind=kind("owner-approval"),
    work_item=iri(add_status),
    origin=PolicyRoot,
    observed=instant("2026-02-01T00:00:00Z"),
  )
  let dataset = @workflows.facts_dataset([fact("proposal"), policy])
  assert_eq(dataset.graph_names().length(), 2)
  assert_eq(
    dataset.triples_in(@view.FactOrigin::PolicyRoot.graph_name()).length(),
    3,
  )
}

///|
test "the dataset projects stage roles, enabled step roles, nested workflows, and transition gates, excluding disabled steps and stages" {
  let yaml =
    #|workflow: full-projection
    #|initial: refine
    #|stages:
    #|  - id: refine
    #|    label: Refine
    #|    roles: [product-owner]
    #|    steps:
    #|      - id: draft-proposal
    #|        label: Draft proposal
    #|        roles: [architect]
    #|      - id: adversarial-review
    #|        label: Adversarial review
    #|        roles: [security-reviewer]
    #|      - id: optional-audit
    #|        label: Optional audit
    #|        enabled: false
    #|        roles: [security-reviewer]
    #|  - id: off-stage
    #|    label: Off stage
    #|    enabled: false
    #|    roles: [developer]
    #|    workflows: [lid-v1]
    #|    steps:
    #|      - id: hidden-step
    #|        roles: [reviewer]
    #|  - id: deliver
    #|    label: Deliver
    #|    workflows: [openspec-sdlc-v1]
    #|transitions:
    #|  - { from: refine, to: deliver, gate: ready }
    #|  - { from: refine, to: off-stage, gate: skipped }
    #|  - { from: off-stage, to: deliver }
    #|
  let workflow = effective_of(yaml)
  let dataset = workflow.to_dataset()
  let rdf_type = @rdf.Iri::rdf_type()
  let role_ns = @workflows.role_namespace
  let refine = "urn:mc:workflow:full-projection:stage:refine"
  let deliver = "urn:mc:workflow:full-projection:stage:deliver"
  let off_stage = "urn:mc:workflow:full-projection:stage:off-stage"
  let draft_step = refine + ":step:draft-proposal"
  let review_step = refine + ":step:adversarial-review"
  let disabled_step = refine + ":step:optional-audit"
  let hidden_step = off_stage + ":step:hidden-step"
  let transition = "urn:mc:workflow:full-projection:transition:refine:deliver"
  let ready_gate = "urn:mc:workflow:full-projection:gate:ready"
  let skipped_gate = "urn:mc:workflow:full-projection:gate:skipped"
  @expect.expect_all(s => {
    s
    .expect(objects(dataset, refine, delivery("hasRole")), label="stage role")
    .to_equal([role_ns + "product-owner"])
    s
    .expect(
      objects(dataset, refine, delivery("hasStep")),
      label="enabled steps only",
    )
    .to_equal([draft_step, review_step])
    s
    .expect(
      has(dataset, draft_step, rdf_type, delivery("Step").as_str()) &&
      has(dataset, review_step, rdf_type, delivery("Step").as_str()),
      label="step types",
    )
    .to_equal(true)
    s
    .expect(
      objects(dataset, draft_step, delivery("hasRole")),
      label="draft step role",
    )
    .to_equal([role_ns + "architect"])
    s
    .expect(
      objects(dataset, review_step, delivery("hasRole")),
      label="review step role",
    )
    .to_equal([role_ns + "security-reviewer"])
    s
    .expect(mentions(dataset, disabled_step), label="disabled step omitted")
    .to_equal(false)
    s
    .expect(mentions(dataset, off_stage), label="disabled stage omitted")
    .to_equal(false)
    s
    .expect(mentions(dataset, hidden_step), label="disabled stage step omitted")
    .to_equal(false)
    s
    .expect(
      objects(dataset, deliver, delivery("hasNestedWorkflow")),
      label="nested workflow",
    )
    .to_equal(["urn:mc:workflow:openspec-sdlc-v1"])
    s
    .expect(
      objects(dataset, transition, delivery("hasGate")),
      label="transition gate",
    )
    .to_equal([ready_gate])
    s
    .expect(
      has(dataset, ready_gate, rdf_type, delivery("Gate").as_str()),
      label="gate type",
    )
    .to_equal(true)
    s
    .expect(mentions(dataset, skipped_gate), label="bypassed gate omitted")
    .to_equal(false)
  })
}

///|
test "every term emitted by product-lifecycle-v1 to_dataset is in delivery_term_names" {
  let dataset = merged(select="product-lifecycle-v1").to_dataset()
  let terms = @workflows.delivery_term_names
    .iter()
    .map(local_name => delivery(local_name))
    .collect()
  let rdf_type = @rdf.Iri::rdf_type()
  for quad in dataset.quads() {
    let predicate = quad.predicate()
    if predicate == rdf_type {
      guard quad.object() is IriObject(class) else { fail("an IRI class") }
      assert_true(terms.contains(class))
    } else {
      assert_true(terms.contains(predicate))
    }
  }
}
