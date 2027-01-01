// The test of the project data dictionary of this repository: the real files
// of `.mission-control/dictionary/`. It reads the files from disk, as
// `tests/okf-openspec-acceptance` reads the real `openspec/`, and runs the
// dictionary commands on a machine in memory that has those files.
//
// `project_dictionary_defects` has the rules that fail the test: a load
// problem, a file that is not in the canonical form, a label that breaks a rule
// for the labels, an artifact kind without the type `delivery:ArtifactKind`,
// and a framework mapping without its evidence.

///|
/// The folder of the real dictionary, from the folder of the tests module.
let project_dictionary_dir : String = "../.mission-control/dictionary"

///|
let skos_ns : String = "http://www.w3.org/2004/02/skos/core#"

///|
let rdfs_ns : String = "http://www.w3.org/2000/01/rdf-schema#"

///|
let dcterms_ns : String = "http://purl.org/dc/terms/"

///|
let delivery_ns : String = "https://mission-control.local/ns/delivery#"

///|
let kind_ns : String = "https://mission-control.local/ns/artifact-kind#"

///|
let role_ns : String = "https://mission-control.local/ns/role#"

///|
let factory_ns : String = "https://mission-control.local/ns/factory#"

///|
fn framework_ns(id : String) -> String {
  "https://mission-control.local/ns/framework/\{id}#"
}

///|
/// The four frameworks that have a mapping scheme.
let framework_ids : Array[String] = ["openspec", "bmad", "lid", "spec-kit"]

///|
/// The text of each file of the real dictionary, by its path below the
/// dictionary folder, with `/` between the names.
fn project_dictionary_files() -> Map[String, String] raise {
  let files : Map[String, String] = Map([])
  fn walk(rel : String) raise {
    let full = if rel == "" {
      project_dictionary_dir
    } else {
      project_dictionary_dir + "/" + rel
    }
    let names = @fs.read_dir(full).to_owned()
    names.sort_by((a, b) => a.lexical_compare(b))
    for name in names {
      let child = if rel == "" { name } else { rel + "/" + name }
      if @fs.is_dir(project_dictionary_dir + "/" + child) {
        walk(child)
      } else {
        files[child] = @fs.read_file_to_string(
          project_dictionary_dir + "/" + child,
        )
      }
    }
  }
  walk("")
  files
}

///|
/// A machine in memory whose workspace root `/w` has the dictionary files.
fn project_machine(files : Map[String, String]) -> DictionaryMachine {
  let machine : DictionaryMachine = {
    files: @command.MemoryFiles::new(),
    env_vars: Map([]),
    platform: Linux,
    working_dir: "/w",
  }
  machine.files.add_folder(machine.path(machine.working_dir))
  for path, text in files {
    machine.files.add_file(machine.path(dictionary_path(path)), text)
  }
  machine
}

///|
async fn run_project_command(
  machine : DictionaryMachine,
  args : Array[String],
) -> @command.Outcome {
  let (host, _) = machine.host()
  @command.execute(args, host)
}

///|
/// The statements of a Turtle text of the dictionary.
fn project_triples(text : String) -> Array[@rdf.Triple] raise {
  @rdf.parse_turtle(text).quads().iter().map(quad => quad.triple()).collect()
}

///|
/// The IRI of each subject of the statements, one time each, in the order of
/// the statements.
fn subject_iris(triples : Array[@rdf.Triple]) -> Array[String] {
  let out : Array[String] = []
  for t in triples {
    if t.subject() is IriSubject(iri) && !out.contains(iri.as_str()) {
      out.push(iri.as_str())
    }
  }
  out
}

///|
/// The objects of the statements of `subject` with `predicate`.
fn objects_of(
  triples : Array[@rdf.Triple],
  subject : String,
  predicate : String,
) -> Array[@rdf.ObjectTerm] {
  triples
  .iter()
  .filter(t => {
    t.subject() is IriSubject(s) &&
    s.as_str() == subject &&
    t.predicate().as_str() == predicate
  })
  .map(t => t.object())
  .collect()
}

///|
/// The IRI objects of the statements of `subject` with `predicate`.
fn iris_of(
  triples : Array[@rdf.Triple],
  subject : String,
  predicate : String,
) -> Array[String] {
  objects_of(triples, subject, predicate).filter_map(object => {
    match object {
      IriObject(iri) => Some(iri.as_str())
      _ => None
    }
  })
}

///|
/// The literal objects of the statements of `subject` with `predicate`.
fn texts_of(
  triples : Array[@rdf.Triple],
  subject : String,
  predicate : String,
) -> Array[String] {
  objects_of(triples, subject, predicate).filter_map(object => {
    match object {
      LiteralObject(literal) => Some(literal.lexical())
      _ => None
    }
  })
}

///|
fn has_type(
  triples : Array[@rdf.Triple],
  subject : String,
  class : String,
) -> Bool {
  iris_of(triples, subject, @rdf.Iri::rdf_type().as_str()).contains(class)
}

///|
/// The subjects of the statements that have the type `class`.
fn subjects_of_type(
  triples : Array[@rdf.Triple],
  class : String,
) -> Array[String] {
  subject_iris(triples).filter(subject => has_type(triples, subject, class))
}

///|
/// The three mapping properties of a framework concept.
fn mapping_properties() -> Array[String] {
  [skos_ns + "exactMatch", skos_ns + "closeMatch", skos_ns + "broadMatch"]
}

///|
/// Each rule that the dictionary with these files breaks, as a sentence that
/// names the file or the term and the rule. An empty list is a pass.
async fn project_dictionary_defects(
  files : Map[String, String],
) -> Array[String] {
  let defects : Array[String] = []
  let machine = project_machine(files)
  // No load problem, and the terms for the rules for the labels.
  let shown = run_project_command(machine, [
    "dictionary", "show", "--intrinsic", "--format", "jsonl",
  ])
  if shown.exit.to_int() != 0 {
    defects.push(
      "load: `dictionary show` exits with \{shown.exit.to_int()}: \{stderr_text(shown)}",
    )
  }
  let terms : Array[@core.AuditTerm] = []
  for record in records_of(shown) {
    match record {
      DictionaryProblem(problem) => defects.push("load: \{problem.message}")
      DictionaryTerm(term) =>
        terms.push({
          iri: term.iri,
          label: term.label,
          alt_labels: term.alt_labels,
          deprecated: term.deprecated,
          audited: !(term.origin is Intrinsic),
          replaced_by: term.replaced_by,
          related: [],
        })
      _ => ()
    }
  }
  // Each file in the canonical form.
  let checked = run_project_command(machine, [
    "dictionary", "format", "--check", "--format", "jsonl",
  ])
  for record in records_of(checked) {
    match record {
      DictionaryWrite({ file, change: Format(canonical=false), .. }) =>
        defects.push("canonical form: \{file} is not in the canonical form")
      Error(error) => defects.push("canonical form: \{error.message}")
      _ => ()
    }
  }
  // The rules for the labels.
  for problem in @core.label_rule_problems(ReadOnlyArray::from_array(terms)) {
    defects.push("label rule: \{problem.message()}")
  }
  // The two types of each artifact kind.
  if files.get("artifact-kinds.ttl") is Some(text) {
    let triples = project_triples(text) catch { _ => [] }
    for concept in subjects_of_type(triples, skos_ns + "Concept") {
      if !has_type(triples, concept, delivery_ns + "ArtifactKind") {
        defects.push(
          "artifact kind: <\{concept}> of artifact-kinds.ttl has no type delivery:ArtifactKind",
        )
      }
    }
  }
  // The two types of each role.
  if files.get("roles.ttl") is Some(text) {
    let triples = project_triples(text) catch { _ => [] }
    for concept in subjects_of_type(triples, skos_ns + "Concept") {
      if !has_type(triples, concept, delivery_ns + "Role") {
        defects.push(
          "role: <\{concept}> of roles.ttl has no type delivery:Role",
        )
      }
    }
  }
  // The evidence of each exact or close mapping of a framework.
  for id in framework_ids {
    let file = "frameworks/\{id}.ttl"
    guard files.get(file) is Some(text) else { continue }
    let triples = project_triples(text) catch { _ => [] }
    for concept in subjects_of_type(triples, skos_ns + "Concept") {
      let strong = iris_of(triples, concept, skos_ns + "exactMatch").length() +
        iris_of(triples, concept, skos_ns + "closeMatch").length()
      if strong > 0 &&
        iris_of(triples, concept, dcterms_ns + "source").is_empty() {
        defects.push(
          "mapping evidence: <\{concept}> of \{file} has an exact or a close mapping and no dcterms:source",
        )
      }
    }
  }
  defects
}

///|
/// The defects of the real dictionary with one file changed by `change`.
async fn defects_with_change(
  file : String,
  change : (String) -> String,
) -> Array[String] {
  let files = project_dictionary_files()
  guard files.get(file) is Some(text) else {
    fail("the dictionary has no file \{file}")
  }
  files[file] = change(text)
  project_dictionary_defects(files)
}

///|
/// The labels that an audit of one Markdown text reports, with the preferred
/// label of each finding.
async fn project_audit_findings(text : String) -> Array[(String, String)] {
  let machine = project_machine(project_dictionary_files())
  machine.files.add_file(machine.path("guide.md"), text)
  let outcome = run_project_command(machine, [
    "dictionary", "audit", "guide.md", "--format", "jsonl",
  ])
  records_of(outcome).filter_map(record => {
    match record {
      DictionaryFinding(finding) =>
        Some((finding.label, finding.preferred.map(p => p.label).unwrap_or("")))
      _ => None
    }
  })
}

///|
async test "the project data dictionary has no defect" {
  let files = project_dictionary_files()
  let names : Array[String] = files.keys().collect()
  names.sort_by((a, b) => a.lexical_compare(b))
  @expect.expect(names).to_equal([
    "artifact-kinds.ttl", "configuration.ttl", "delivery-model.ttl", "dry.ttl", "frameworks/bmad.ttl",
    "frameworks/lid.ttl", "frameworks/openspec.ttl", "frameworks/spec-kit.ttl", "local.ttl",
    "roles.ttl", "software-factory.ttl",
  ])
  @expect.expect(files["dry.ttl"]).to_equal(
    @fs.read_file_to_string("../standards/trial/dry/terms.ttl"),
  )
  @expect.expect(project_dictionary_defects(files)).to_equal([])
}

///|
async test "each file of the project data dictionary has LF line ends and the language en" {
  let files = project_dictionary_files()
  for file, text in files {
    @expect.expect(text.contains("\r"), label=file).to_equal(false)
    for t in project_triples(text) {
      let predicate = t.predicate().as_str()
      let is_text = [
        skos_ns + "prefLabel",
        skos_ns + "altLabel",
        skos_ns + "definition",
        rdfs_ns + "label",
        rdfs_ns + "comment",
      ].contains(predicate)
      guard is_text else { continue }
      guard t.object() is LiteralObject(LangString(value~, lang~)) else {
        fail("\{file}: a label or a definition has no language tag")
      }
      @expect.expect("\{lang}", label="\{file}: \{value}").to_equal("en")
    }
  }
}

///|
async test "the command shows the terms of all dictionary files with no problem" {
  let machine = project_machine(project_dictionary_files())
  let shown = run_project_command(machine, ["dictionary", "show"])
  @expect.expect(shown.exit.to_int(), label=stderr_text(shown)).to_equal(0)
  @expect.expect(stderr_text(shown)).to_equal("")
  let lines = output_lines(shown)
  for
    label in [
      "Perspective  concept  current  <https://mission-control.local/dict/perspective>",
      "Persona  concept  current  <https://mission-control.local/dict/persona>",
      "Config DB  concept  current  <https://mission-control.local/dict/config-db>",
      "Line of Business (LOB)  concept  current  <https://mission-control.local/dict/line-of-business>",
      "Stage  class  current  <https://mission-control.local/ns/delivery#Stage>",
      "produced by  property  current  <https://mission-control.local/ns/delivery#producedBy>",
      "Requirements specification  concept  current  <https://mission-control.local/ns/artifact-kind#requirements-specification>",
      "Product owner  concept  current  <https://mission-control.local/ns/role#product-owner>",
      "Landing wave  concept  current  <https://mission-control.local/ns/factory#landing-wave>",
      "Delta spec  concept  current  <https://mission-control.local/ns/framework/openspec#delta-spec>",
      "PRD  concept  current  <https://mission-control.local/ns/framework/bmad#prd>",
      "HLD  concept  current  <https://mission-control.local/ns/framework/lid#hld>",
      "Feature specification  concept  current  <https://mission-control.local/ns/framework/spec-kit#feature-specification>",
    ] {
    @expect.expect(lines.contains(label), label~).to_equal(true)
  }
}

///|
async test "the delivery model has the delivery and Project classes with their definitions" {
  let files = project_dictionary_files()
  let triples = project_triples(files.get("delivery-model.ttl").unwrap_or(""))
  let classes : Map[String, String] = Map([])
  for class in subjects_of_type(triples, rdfs_ns + "Class") {
    let labels = texts_of(triples, class, rdfs_ns + "label")
    let comments = texts_of(triples, class, rdfs_ns + "comment")
    @expect.expect(labels.length(), label=class).to_equal(1)
    @expect.expect(comments.length(), label=class).to_equal(1)
    classes[labels[0]] = class
  }
  let expected : Array[(String, String)] = [
    ("Workflow", "Workflow"),
    ("Stage", "Stage"),
    ("Step", "Step"),
    ("Transition", "Transition"),
    ("Gate", "Gate"),
    ("Contract", "Contract"),
    ("Artifact", "Artifact"),
    ("Artifact kind", "ArtifactKind"),
    ("Producer", "Producer"),
    ("Role", "Role"),
    ("Work item", "WorkItem"),
    ("Layer", "Layer"),
  ]
  let vocabulary = [
    ("Project", "Project"),
    ("Product", "Product"),
    ("Product Suite", "ProductSuite"),
    ("Component", "Component"),
  ]
  @expect.expect(classes.length()).to_equal(
    expected.length() + vocabulary.length(),
  )
  for entry in vocabulary {
    @expect.expect(classes.get(entry.0), label=entry.0).to_equal(
      Some("urn:mc:vocab#" + entry.1),
    )
  }
  @expect.expect(
    iris_of(triples, "urn:mc:vocab#ProductSuite", rdfs_ns + "subClassOf"),
  ).to_equal(["urn:mc:vocab#Product"])
  for entry in expected {
    @expect.expect(classes.get(entry.0), label=entry.0).to_equal(
      Some(delivery_ns + entry.1),
    )
  }
  let comment = (name : String) => {
    texts_of(triples, delivery_ns + name, rdfs_ns + "comment").join(" ")
  }
  let stage = comment("Stage")
  @expect.expect(stage.contains("A place where a work item is"), label=stage).to_equal(
    true,
  )
  @expect.expect(stage.contains("a state of an OKF register"), label=stage).to_equal(
    true,
  )
  let work_item = comment("WorkItem")
  for
    part in [
      "One thing that moves through a workflow, such as a change or a wave of a campaign",
      "does not need a change folder", "A run is the record of the work on a work item, and is not a work item",
    ] {
    @expect.expect(work_item.contains(part), label=part).to_equal(true)
  }
  let artifact = comment("Artifact")
  for
    part in [
      "an identity, a producer and a status that a check can read", "a file, a pull request, a check result, a review verdict, an approval",
    ] {
    @expect.expect(artifact.contains(part), label=part).to_equal(true)
  }
  @expect.expect(
    sorted_distinct(
      texts_of(triples, delivery_ns + "Stage", skos_ns + "altLabel"),
    ),
  ).to_equal(["workflow node", "workflow state"])
  @expect.expect(
    texts_of(triples, delivery_ns + "WorkItem", skos_ns + "altLabel"),
  ).to_equal(["workflow item"])
}

///|
async test "the delivery model has the delivery and Project properties with their domains and ranges" {
  let files = project_dictionary_files()
  let triples = project_triples(files.get("delivery-model.ttl").unwrap_or(""))
  let classes = subjects_of_type(triples, rdfs_ns + "Class")
  let expected : Array[(String, String?, String)] = [
    ("hasStage", Some("Workflow"), "Stage"),
    ("hasStep", Some("Stage"), "Step"),
    ("hasNestedWorkflow", Some("Stage"), "Workflow"),
    ("hasRole", None, "Role"),
    ("hasTransition", Some("Workflow"), "Transition"),
    ("definedIn", Some("Workflow"), "Layer"),
    ("fromStage", Some("Transition"), "Stage"),
    ("toStage", Some("Transition"), "Stage"),
    ("hasGate", Some("Transition"), "Gate"),
    ("hasContract", Some("Stage"), "Contract"),
    ("requires", Some("Contract"), "ArtifactKind"),
    ("produces", Some("Contract"), "ArtifactKind"),
    ("ofKind", Some("Artifact"), "ArtifactKind"),
    ("producedBy", Some("Artifact"), "Producer"),
    ("inStage", Some("WorkItem"), "Stage"),
    ("followsWorkflow", Some("WorkItem"), "Workflow"),
  ]
  let properties = subjects_of_type(triples, @rdf.Iri::rdf_property().as_str())
  let association = "urn:mc:vocab#productAssociation"
  @expect.expect(sorted_distinct(properties)).to_equal(
    sorted_distinct(
      [..expected.map(entry => delivery_ns + entry.0), association],
    ),
  )
  @expect.expect_all(s => {
    s
    .expect(texts_of(triples, association, rdfs_ns + "label"))
    .to_equal(["Product association"])
    s
    .expect(texts_of(triples, association, rdfs_ns + "comment").length())
    .to_equal(1)
    s
    .expect(iris_of(triples, association, rdfs_ns + "domain"))
    .to_equal(["urn:mc:vocab#Project"])
    s
    .expect(iris_of(triples, association, rdfs_ns + "range"))
    .to_equal(["urn:mc:vocab#Resource"])
  })
  for entry in expected {
    let property = delivery_ns + entry.0
    @expect.expect(
      texts_of(triples, property, rdfs_ns + "label").length(),
      label=property,
    ).to_equal(1)
    let comments = texts_of(triples, property, rdfs_ns + "comment")
    @expect.expect(comments.length(), label=property).to_equal(1)
    let domain = iris_of(triples, property, rdfs_ns + "domain")
    let range = iris_of(triples, property, rdfs_ns + "range")
    match entry.1 {
      Some(dom) => {
        @expect.expect(domain, label=property).to_equal([delivery_ns + dom])
        @expect.expect(classes.contains(domain[0]), label=property).to_equal(
          true,
        )
      }
      None => {
        // `hasRole` omits conjunctive `rdfs:domain` and documents its
        // `delivery:Stage` or `delivery:Step` subjects in `rdfs:comment`.
        @expect.expect(domain, label=property).to_equal([])
        @expect.expect(
          comments[0].contains("delivery:Stage") &&
          comments[0].contains("delivery:Step"),
          label=property,
        ).to_equal(true)
      }
    }
    @expect.expect(range, label=property).to_equal([delivery_ns + entry.2])
    @expect.expect(classes.contains(range[0]), label=property).to_equal(true)
  }
}

///|
async test "the scheme of the roles has the ten roles, each with two types" {
  let files = project_dictionary_files()
  let triples = project_triples(files.get("roles.ttl").unwrap_or(""))
  @expect.expect(subjects_of_type(triples, skos_ns + "ConceptScheme")).to_equal([
      role_ns + "scheme",
    ],
  )
  let concepts = concepts_by_label(triples, role_ns + "scheme")
  let labels : Array[String] = concepts.keys().collect()
  @expect.expect(sorted_distinct(labels)).to_equal(
    sorted_distinct([
      "Product owner", "Architect", "Developer", "Reviewer", "Release manager", "Security reviewer",
      "Director of Engineering", "Director of Product", "Team Lead", "Engineering Lead",
    ]),
  )
  @expect.expect(labels.length()).to_equal(10)
  for
    (title, id) in [
      ("Director of Engineering", "director-of-engineering"),
      ("Director of Product", "director-of-product"),
      ("Team Lead", "team-lead"),
      ("Engineering Lead", "engineering-lead"),
    ] {
    @expect.expect(concepts.get(title), label=title).to_equal(
      Some(role_ns + id),
    )
    @expect.expect(
      @core.intrinsic_vocabulary_turtle.contains("rdfs:label \"" + title + "\""),
      label=title,
    ).to_be_true()
  }
  for label, concept in concepts {
    @expect.expect(concept.has_prefix(role_ns), label~).to_equal(true)
    @expect.expect(has_type(triples, concept, delivery_ns + "Role"), label~).to_equal(
      true,
    )
  }
}

///|
/// The concepts of a scheme file by their preferred labels. Each concept has
/// one preferred label and one definition, and is in `scheme`.
fn concepts_by_label(
  triples : Array[@rdf.Triple],
  scheme : String,
) -> Map[String, String] raise {
  let concepts : Map[String, String] = Map([])
  for concept in subjects_of_type(triples, skos_ns + "Concept") {
    let labels = texts_of(triples, concept, skos_ns + "prefLabel")
    @expect.expect(labels.length(), label=concept).to_equal(1)
    @expect.expect(
      texts_of(triples, concept, skos_ns + "definition").length(),
      label=concept,
    ).to_equal(1)
    @expect.expect(
      iris_of(triples, concept, skos_ns + "inScheme"),
      label=concept,
    ).to_equal([scheme])
    concepts[labels[0]] = concept
  }
  concepts
}

///|
async test "the scheme of the artifact kinds has the seventeen kinds, each with two types" {
  let files = project_dictionary_files()
  let triples = project_triples(files.get("artifact-kinds.ttl").unwrap_or(""))
  @expect.expect(subjects_of_type(triples, skos_ns + "ConceptScheme")).to_equal([
      kind_ns + "scheme",
    ],
  )
  let concepts = concepts_by_label(triples, kind_ns + "scheme")
  let labels : Array[String] = concepts.keys().collect()
  @expect.expect(sorted_distinct(labels)).to_equal(
    sorted_distinct([
      "Requirements specification", "Proposal", "Design", "Task list", "Wave plan",
      "Code", "Test", "Documentation", "Pull request", "Check result", "Review verdict",
      "Approval", "Attestation", "Owner approval", "Security sign-off", "Issue",
      "Release",
    ]),
  )
  @expect.expect(labels.length()).to_equal(17)
  for label, concept in concepts {
    @expect.expect(concept.has_prefix(kind_ns), label~).to_equal(true)
    @expect.expect(
      has_type(triples, concept, delivery_ns + "ArtifactKind"),
      label~,
    ).to_equal(true)
  }
  @expect.expect(concepts.get("Requirements specification")).to_equal(
    Some(kind_ns + "requirements-specification"),
  )
  @expect.expect(concepts.get("Attestation")).to_equal(
    Some(kind_ns + "attestation"),
  )
  @expect.expect(iris_of(triples, kind_ns + "attestation", skos_ns + "broader")).to_equal([],
  )
  @expect.expect(
    files.get("artifact-kinds.ttl").unwrap_or("").contains("Spec Delta"),
  ).to_equal(false)
  for label in ["Owner approval", "Security sign-off"] {
    @expect.expect(
      iris_of(triples, concepts.get(label).unwrap_or(""), skos_ns + "broader"),
      label~,
    ).to_equal([kind_ns + "approval"])
  }
}

///|
async test "the scheme of the software factory has the twenty-eight terms and the four flows" {
  let files = project_dictionary_files()
  let text = files.get("software-factory.ttl").unwrap_or("")
  let triples = project_triples(text)
  @expect.expect(subjects_of_type(triples, skos_ns + "ConceptScheme")).to_equal([
      factory_ns + "scheme",
    ],
  )
  let concepts = concepts_by_label(triples, factory_ns + "scheme")
  let labels : Array[String] = concepts.keys().collect()
  @expect.expect(sorted_distinct(labels)).to_equal(
    sorted_distinct([
      "Delivery flow", "Standard flow", "Campaign", "Campaign flow with landing waves",
      "CI-optimized campaign flow", "Spike flow", "Squash wave", "Landing wave",
      "Integration branch", "Working branch", "Orchestrator", "Worker", "Final pull request",
      "Delivery checkpoint", "Command role", "Core skill", "Language profile", "Local factory rules",
      "Port manifest", "Retry cost", "Retry recovery", "Runner starvation", "Source pin",
      "Capability parity", "Source drift", "Standards bundle", "Direct run", "Pull request pass",
    ]),
  )
  @expect.expect(labels.length()).to_equal(28)
  let definition = (label : String) => {
    texts_of(triples, concepts.get(label).unwrap_or(""), skos_ns + "definition").join(
      " ",
    )
  }
  @expect.expect(concepts.get("Squash wave")).to_equal(
    Some(factory_ns + "squash-wave"),
  )
  @expect.expect(definition("Squash wave")).to_equal(
    "One squash merge into the integration branch of a CI-optimized campaign.",
  )
  @expect.expect(definition("Landing wave")).to_equal(
    "A group of changes that land in one integration pull request of the campaign flow with landing waves.",
  )
  for
    label in [
      "Standard flow", "Campaign flow with landing waves", "CI-optimized campaign flow",
      "Spike flow",
    ] {
    @expect.expect(
      iris_of(triples, concepts.get(label).unwrap_or(""), skos_ns + "broader"),
      label~,
    ).to_equal([factory_ns + "delivery-flow"])
  }
  @expect.expect(
    triples.any(t => t.predicate().as_str() == skos_ns + "narrower"),
  ).to_equal(false)
  // `SOFTWARE_FACTORY.md` uses "a wave" alone only for a landing wave, so no
  // term has that label.
  let wave_alone : Array[String] = []
  for subject in subject_iris(triples) {
    for name in ["prefLabel", "altLabel", "hiddenLabel"] {
      for label in texts_of(triples, subject, skos_ns + name) {
        if label.to_lower() == "wave" {
          wave_alone.push(subject)
        }
      }
    }
  }
  @expect.expect(wave_alone).to_equal([])
}

///|
async test "each framework file has one scheme with its source, and each concept has one mapping to an artifact kind" {
  let files = project_dictionary_files()
  let kinds = subjects_of_type(
    project_triples(files.get("artifact-kinds.ttl").unwrap_or("")),
    skos_ns + "Concept",
  )
  for id in framework_ids {
    let file = "frameworks/\{id}.ttl"
    let triples = project_triples(files.get(file).unwrap_or(""))
    let scheme = framework_ns(id) + "scheme"
    @expect.expect(
      subjects_of_type(triples, skos_ns + "ConceptScheme"),
      label=file,
    ).to_equal([scheme])
    @expect.expect(
      iris_of(triples, scheme, dcterms_ns + "source").length(),
      label=file,
    ).to_equal(1)
    let concepts = concepts_by_label(triples, scheme)
    @expect.expect(concepts.is_empty(), label=file).to_equal(false)
    for label, concept in concepts {
      @expect.expect(concept.has_prefix(framework_ns(id)), label~).to_equal(
        true,
      )
      let mappings : Array[String] = []
      for property in mapping_properties() {
        for target in iris_of(triples, concept, property) {
          mappings.push(target)
        }
      }
      @expect.expect(mappings.length(), label="\{file}: \{label}").to_equal(1)
      @expect.expect(kinds.contains(mappings[0]), label="\{file}: \{label}").to_equal(
        true,
      )
    }
    // A term for a kind of work item is a class below `Work item`.
    for class in subjects_of_type(triples, rdfs_ns + "Class") {
      @expect.expect(
        texts_of(triples, class, rdfs_ns + "label").length(),
        label=class,
      ).to_equal(1)
      @expect.expect(
        texts_of(triples, class, rdfs_ns + "comment").length(),
        label=class,
      ).to_equal(1)
      @expect.expect(
        iris_of(triples, class, rdfs_ns + "subClassOf"),
        label=class,
      ).to_equal([delivery_ns + "WorkItem"])
    }
  }
}

///|
async test "the framework files have the mappings and the classes that the requirements name" {
  let files = project_dictionary_files()
  let openspec = project_triples(
    files.get("frameworks/openspec.ttl").unwrap_or(""),
  )
  @expect.expect(
    iris_of(
      openspec,
      framework_ns("openspec") + "delta-spec",
      skos_ns + "closeMatch",
    ),
  ).to_equal([kind_ns + "requirements-specification"])
  @expect.expect(
    texts_of(
      openspec,
      framework_ns("openspec") + "delta-spec",
      skos_ns + "prefLabel",
    ),
  ).to_equal(["Delta spec"])
  // The kind has the specifications of each baseline, so each of the two
  // specification terms of OpenSpec is a close mapping that names its baseline.
  for term in [("delta-spec", "proposed"), ("spec", "current")] {
    let concept = framework_ns("openspec") + term.0
    @expect.expect(
      iris_of(openspec, concept, skos_ns + "closeMatch"),
      label=concept,
    ).to_equal([kind_ns + "requirements-specification"])
    @expect.expect(
      iris_of(openspec, concept, skos_ns + "exactMatch"),
      label=concept,
    ).to_equal([])
    @expect.expect(
      texts_of(openspec, concept, skos_ns + "note").any(note => {
        note.contains("requirements specification with the baseline \{term.1}")
      }),
      label=concept,
    ).to_equal(true)
  }
  let kinds = project_triples(files.get("artifact-kinds.ttl").unwrap_or(""))
  let kind_notes = texts_of(
    kinds,
    kind_ns + "requirements-specification",
    skos_ns + "note",
  ).join(" ")
  for
    word in ["baseline", "proposed", "current", "added", "modified", "removed"] {
    @expect.expect(kind_notes.contains(word), label=word).to_equal(true)
  }
  @expect.expect(
    has_type(openspec, framework_ns("openspec") + "Change", rdfs_ns + "Class"),
  ).to_equal(true)
  @expect.expect(
    iris_of(
      openspec,
      framework_ns("openspec") + "Change",
      rdfs_ns + "subClassOf",
    ),
  ).to_equal([delivery_ns + "WorkItem"])
  let lid = project_triples(files.get("frameworks/lid.ttl").unwrap_or(""))
  @expect.expect(
    texts_of(lid, framework_ns("lid") + "hld", skos_ns + "prefLabel"),
  ).to_equal(["HLD"])
  @expect.expect(
    iris_of(lid, framework_ns("lid") + "hld", skos_ns + "broadMatch"),
  ).to_equal([kind_ns + "design"])
  // Each close mapping of Spec Kit names a page of its documentation.
  let speckit = project_triples(
    files.get("frameworks/spec-kit.ttl").unwrap_or(""),
  )
  let mut close = 0
  for concept in subjects_of_type(speckit, skos_ns + "Concept") {
    guard !iris_of(speckit, concept, skos_ns + "closeMatch").is_empty() else {
      continue
    }
    close += 1
    let sources = iris_of(speckit, concept, dcterms_ns + "source")
    @expect.expect(sources.length(), label=concept).to_equal(1)
    @expect.expect(
      sources[0].has_prefix("https://github.com/github/spec-kit/"),
      label=sources[0],
    ).to_equal(true)
  }
  @expect.expect(close > 0).to_equal(true)
}

///|
async test "the audit reports a non-preferred label of the project data dictionary and no common word" {
  @expect.expect(project_audit_findings("Each workflow node has a contract.\n")).to_equal([
      ("workflow node", "Stage"),
    ],
  )
  @expect.expect(
    project_audit_findings("A work item is in one workflow state.\n"),
  ).to_equal([("workflow state", "Stage")])
  @expect.expect(project_audit_findings("Each workflow item has an owner.\n")).to_equal([
      ("workflow item", "Work item"),
    ],
  )
  // The word `state` alone is not a label of the dictionary.
  @expect.expect(
    project_audit_findings("A register has states and transitions.\n"),
  ).to_equal([])
  // `Delta spec` is the preferred label of a term of a framework.
  @expect.expect(
    project_audit_findings("The delta spec of a change has its requirements.\n"),
  ).to_equal([])
}

///|
async test "the test of the dictionary fails for a comment line in a file" {
  let defects = defects_with_change("artifact-kinds.ttl", text => {
    "# The kinds of this project.\n" + text
  })
  @expect.expect(defects).to_equal([
    "canonical form: .mission-control/dictionary/artifact-kinds.ttl is not in the canonical form",
  ])
}

///|
async test "the test of the dictionary fails for a file that does not parse" {
  let defects = defects_with_change("software-factory.ttl", text => {
    text + "factory:broken a\n"
  })
  @expect.expect(
    defects.any(defect => defect.has_prefix("load: ")),
    label=defects.join("\n"),
  ).to_equal(true)
}

///|
async test "the test of the dictionary fails for a non-preferred label of one word" {
  let defects = defects_with_change("delivery-model.ttl", text => {
    text.replace(
      old="skos:altLabel \"workflow node\"@en, \"workflow state\"@en .",
      new="skos:altLabel \"state\"@en, \"workflow node\"@en, \"workflow state\"@en .",
    )
  })
  @expect.expect(defects).to_equal([
    "label rule: the label 'state' of <https://mission-control.local/ns/delivery#Stage> has one word. A non-preferred label and a label of a deprecated term need two or more words.",
  ])
}

///|
async test "the test of the dictionary fails for a non-preferred label that the audit cannot report" {
  let defects = defects_with_change("delivery-model.ttl", text => {
    text.replace(
      old="skos:altLabel \"workflow node\"@en, \"workflow state\"@en .",
      new="skos:altLabel \"workflow node\"@en, \"workflow stage\"@en, \"workflow state\"@en .",
    )
  })
  @expect.expect(defects).to_equal([
    "label rule: the non-preferred label 'workflow stage' of <https://mission-control.local/ns/delivery#Stage> contains the preferred label 'Stage', so the audit never reports it.",
  ])
}

///|
async test "the test of the dictionary fails for a non-preferred label that is a label of a different term" {
  let defects = defects_with_change("delivery-model.ttl", text => {
    text.replace(
      old="skos:altLabel \"workflow item\"@en .",
      new="skos:altLabel \"task list\"@en, \"workflow item\"@en .",
    )
  })
  @expect.expect(defects).to_equal([
    "label rule: the non-preferred label 'task list' of <https://mission-control.local/ns/delivery#WorkItem> is a label of the term <https://mission-control.local/ns/artifact-kind#task-list>.",
  ])
}

///|
async test "the test of the dictionary fails for a kind that a command adds without the type of an artifact kind" {
  let files = project_dictionary_files()
  let machine = project_machine(files)
  let added = run_project_command(machine, [
    "dictionary", "add", "Runbook", "--definition", "A document with the steps of an operation.",
    "--file", "artifact-kinds.ttl",
  ])
  @expect.expect(added.exit.to_int(), label=stderr_text(added)).to_equal(0)
  let path = machine.path(dictionary_path("artifact-kinds.ttl"))
  files["artifact-kinds.ttl"] = machine.files.text(path).unwrap_or("")
  @expect.expect(project_dictionary_defects(files)).to_equal([
    "artifact kind: <https://mission-control.local/ns/artifact-kind#runbook> of artifact-kinds.ttl has no type delivery:ArtifactKind",
  ])
}

///|
async test "the test of the dictionary fails for a close mapping without its page" {
  let defects = defects_with_change("frameworks/spec-kit.ttl", text => {
    text.replace(
      old="speckit:implementation-plan a skos:Concept ;\n    dcterms:source <https://github.com/github/spec-kit/blob/main/spec-driven.md> ;\n",
      new="speckit:implementation-plan a skos:Concept ;\n",
    )
  })
  @expect.expect(defects).to_equal([
    "mapping evidence: <https://mission-control.local/ns/framework/spec-kit#implementation-plan> of frameworks/spec-kit.ttl has an exact or a close mapping and no dcterms:source",
  ])
}

///|
async test "the test of the dictionary passes after a command adds a term with labels that obey the rules" {
  let files = project_dictionary_files()
  let machine = project_machine(files)
  let added = run_project_command(machine, [
    "dictionary", "add", "Release train", "--definition", "A group of changes that a team releases on one date.",
    "--alt", "release wagon",
  ])
  @expect.expect(added.exit.to_int(), label=stderr_text(added)).to_equal(0)
  let path = machine.path(dictionary_path("local.ttl"))
  files["local.ttl"] = machine.files.text(path).unwrap_or("")
  @expect.expect(files.get("local.ttl").unwrap_or("").contains("Release train")).to_equal(
    true,
  )
  @expect.expect(project_dictionary_defects(files)).to_equal([])
}

///|
async test "workflow ledger terms are recorded while work items, campaigns, live runs, and trigger handoffs remain distinct" {
  let files = project_dictionary_files()
  let machine = project_machine(files)
  let shown = run_project_command(machine, ["dictionary", "show"])
  @expect.expect(shown.exit.to_int(), label=stderr_text(shown)).to_equal(0)
  let lines = output_lines(shown)
  for
    entry in [
      "Work item  class  current  <https://mission-control.local/ns/delivery#WorkItem>",
      "Campaign  concept  current  <https://mission-control.local/ns/factory#campaign>",
      "Live run  concept  current  <https://mission-control.local/ns/delivery#LiveRun>",
      "Handoff  concept  current  <https://mission-control.local/dict/handoff>",
      "Workflow ledger  concept  current  <https://mission-control.local/dict/workflow-ledger>",
      "Discovery  concept  current  <https://mission-control.local/dict/discovery>",
      "Intent handoff  concept  current  <https://mission-control.local/dict/intent-handoff>",
      "Effort  concept  current  <https://mission-control.local/dict/effort>",
    ] {
    @expect.expect(lines.contains(entry), label=entry).to_equal(true)
  }
}

///|
async test "Feedback wave resolves by label in the project dictionary" {
  let shown = run_project_command(project_machine(project_dictionary_files()), [
    "dictionary", "show", "Feedback wave",
  ])
  @expect.expect(shown.exit.to_int(), label=stderr_text(shown)).to_equal(0)
  let text = output_lines(shown).join("\n")
  @expect.expect(
    text.contains("https://mission-control.local/dict/feedback-wave"),
  ).to_equal(true)
  @expect.expect(text.contains("requires no campaign")).to_equal(true)
}
