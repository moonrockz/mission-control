// The workflow packs of the delivery flows of this repository (PACK-6, delta
// `tooling/software-factory` of the change `add-workflow-contracts`), and the
// example packs of the guide `docs/guides/workflow-packs.md`.
//
// `mise run test` runs these tests, so a change of a pack is a change of code:
// a pack that does not parse, that merges with a problem or whose test fails
// stops the task.

///|
/// The text of a file of the repository, with `\n` as the end of each line.
/// `path` starts at the repository root.
fn repository_text(path : String) -> String raise {
  @fs.read_file_to_string("../" + path).replace_all(old="\r\n", new="\n")
}

///|
/// The paths of the workflow packs of the delivery flows, from the repository
/// root.
let repository_pack_paths : ReadOnlyArray[String] = [
  ".mission-control/workflows/standard-flow.yaml", ".mission-control/workflows/ci-optimized-campaign-flow.yaml",
  ".mission-control/workflows/campaign-flow-with-landing-waves.yaml", ".mission-control/workflows/spike-flow.yaml",
  ".mission-control/workflows/product-lifecycle.yaml",
]

///|
/// The local names of the artifact kinds of the project data dictionary. A
/// pack of this repository names no other kind.
let delivery_kind_names : ReadOnlyArray[String] = [
  "requirements-specification", "proposal", "design", "task-list", "wave-plan", "code",
  "test", "documentation", "pull-request", "check-result", "review-verdict", "approval",
  "owner-approval", "security-sign-off", "issue", "release", "attestation",
]

///|
/// The faults of one workflow pack of the repository: the parse error with
/// its line, each problem of the merge of the pack, and each test of the pack
/// that fails. Each fault starts with the path of the file, so the output of
/// the task names the pack.
fn repository_pack_faults(
  path : String,
  text : String,
  companion_packs~ : Array[@workflows.SourcedPack] = [],
) -> Array[String] {
  let pack = @workflows.WorkflowPack::parse(text) catch {
    error => return ["\{path}: \{error.message()}"]
  }
  guard pack is Defines(definition) else {
    return ["\{path}: the pack is not a definition of a workflow"]
  }
  let pack_path = @workflows.PackPath::PackPath(path) catch {
    _ => return ["\{path}: the path of the pack is blank"]
  }
  let packs : Array[@workflows.SourcedPack] = [
    @workflows.SourcedPack(pack, pack_path),
  ]
  for other in companion_packs {
    if other.pack.name() != definition.name {
      packs.push(other)
    }
  }
  let workflow = @workflows.merge(
    workspace=@workflows.WorkspaceLayer(preset=definition.name, packs~),
  )
  let faults : Array[String] = []
  for problem in workflow.problems {
    faults.push("\{path}: \{problem.code.key()}: \{problem.message}")
  }
  if workflow.name != definition.name {
    faults.push(
      "\{path}: the merge gives the workflow `\{workflow.name}`, not `\{definition.name}`",
    )
  }
  if definition.tests.is_empty() {
    faults.push("\{path}: the pack has no test")
  }
  for stage in definition.stages {
    for list in [@workflows.ContractList::Requires, Produces] {
      let entries = match list {
        Requires => stage.requires
        Produces => stage.produces
      }
      for entry in entries {
        let kind = entry.kind.pack_text()
        if !delivery_kind_names.contains(kind) {
          faults.push(
            "\{path}: `\{list.key()}` of the stage `\{stage.id}` names the kind `\{kind}`, which the project data dictionary does not have",
          )
        }
      }
    }
  }
  for
    failure in @workflows.run_tests(workflow, definition.tests.iter().collect()) {
    faults.push("\{path}: \{failure.message()}")
  }
  faults
}

///|
/// The number (1-based) of the first line of `text` that is equal to `line`.
fn line_number(text : String, line : String) -> Int32? {
  for index, candidate in text.split("\n").collect() {
    if candidate.to_owned() == line {
      return Some(index + 1)
    }
  }
  None
}

///|
test "packs that pass: each pack of the delivery flows parses, merges with no problem and passes its tests" {
  // Load all repository packs together so nested workflow references resolve.
  let packs : Array[@workflows.SourcedPack] = []
  for path in repository_pack_paths {
    packs.push(
      @workflows.SourcedPack(
        @workflows.WorkflowPack::parse(repository_text(path)),
        @workflows.PackPath(path),
      ),
    )
  }
  for path in repository_pack_paths {
    assert_eq(
      repository_pack_faults(path, repository_text(path), companion_packs=packs),
      [],
    )
  }
  assert_eq(packs.map(sourced => sourced.pack.name().to_string()), [
    "standard-flow", "ci-optimized-campaign-flow", "campaign-flow-with-landing-waves",
    "spike-flow", "product-lifecycle",
  ])
  let settings = repository_text(".mission-control/workflow.toml")
  assert_true(settings.contains("\npreset = \"standard-flow\"\n"))
  for
    selected in [
      "standard-flow", "ci-optimized-campaign-flow", "campaign-flow-with-landing-waves",
    ] {
    let workflow = @workflows.merge(
      workspace=@workflows.WorkspaceLayer(
        preset=@workflows.WorkflowName(selected),
        packs~,
      ),
    )
    assert_eq(workflow.name.to_string(), selected)
    assert_eq(workflow.problems.map(problem => problem.message), [])
    // A stage of a flow that is a stage of the OpenSpec adapter has the
    // identifier of the adapter, so a live change gets its statuses.
    for id in ["explore", "propose", "implement", "verify"] {
      guard workflow.stage(@workflows.StageId(id)) is Some(stage) else {
        fail("\{selected} has no stage \{id}")
      }
      assert_true(stage.enabled)
    }
    // The first transition of each stage goes forward.
    assert_eq(
      workflow
      .next_stage(@workflows.StageId("verify"))
      .map(stage => stage.to_string()),
      Some(
        if selected == "standard-flow" {
          "land"
        } else if selected == "ci-optimized-campaign-flow" {
          "wave-gate"
        } else {
          "land-wave"
        },
      ),
    )
  }
  let lifecycle = @workflows.merge(
    workspace=@workflows.WorkspaceLayer(
      preset=@workflows.WorkflowName("product-lifecycle"),
      packs~,
    ),
  )
  assert_eq(lifecycle.problems.map(problem => problem.message), [])
  assert_eq(lifecycle.children.map(entry => entry.0.to_string()), [
    "standard-flow", "ci-optimized-campaign-flow", "campaign-flow-with-landing-waves",
    "spike-flow", "improvement-v1",
  ])
  guard lifecycle.stage(@workflows.StageId("improve")) is Some(improve) else {
    fail("missing improve")
  }
  assert_eq(improve.nested_workflows.map(w => w.to_string()), ["improvement-v1"])
  assert_eq(improve.requires.map(e => e.kind.pack_text()), ["release"])
  assert_eq(improve.produces.map(e => e.kind.pack_text()), ["issue"])
  let campaign = @workflows.merge(
    workspace=@workflows.WorkspaceLayer(
      preset=@workflows.WorkflowName("ci-optimized-campaign-flow"),
      packs~,
    ),
  )
  assert_eq(
    campaign
    .next_stage(@workflows.StageId("wave-gate"))
    .map(stage => stage.to_string()),
    Some("integrated"),
  )
}

///|
test "pack test that fails: the fault names the pack and the test" {
  let path = repository_pack_paths[0]
  let text = repository_text(path)
  // A contributor removes the entry `proposal` from `requires` of `propose`.
  let entry = "    label: Propose\n    requires:\n      - kind: proposal\n    produces:\n"
  assert_true(text.contains(entry))
  let changed = text.replace(
    old=entry,
    new="    label: Propose\n    produces:\n",
  )
  let faults = repository_pack_faults(path, changed)
  assert_eq(faults, [
    "\{path}: test `a change with a proposal waits for its design and its tasks`: `requires` of the stage has no entry `proposal`",
  ])
  // A status that differs from the status of the test also names the pack
  // and the test.
  let expected = "      produces:\n        design: missing\n        requirements-specification: missing\n"
  assert_true(text.contains(expected))
  let differs = text.replace(
    old=expected,
    new="      produces:\n        design: present\n        requirements-specification: missing\n",
  )
  assert_eq(repository_pack_faults(path, differs), [
    "\{path}: test `a change with a proposal waits for its design and its tasks`: `design` of `produces` has the status missing, and the test expects present",
  ])
}

///|
test "pack that does not parse: the fault names the file, the line and the identifier" {
  let path = repository_pack_paths[1]
  let text = repository_text(path)
  guard line_number(text, "  - id: wave-gate") is Some(line) else {
    fail("the pack has no stage wave-gate")
  }
  let changed = text.replace(
    old="  - id: wave-gate\n",
    new="  - id: Wave Gate\n",
  )
  let faults = repository_pack_faults(path, changed)
  assert_eq(faults.length(), 1)
  assert_true(faults[0].has_prefix("\{path}: line \{line}: "), msg=faults[0])
  assert_true(faults[0].contains("`Wave Gate`"), msg=faults[0])
}

///|
test "guide names the packs: `Delivery flows` of the factory guide names the two files and says that the guide wins" {
  // The section ends at the next heading of the same level.
  let lines : Array[String] = []
  let mut in_section = false
  for part in repository_text("SOFTWARE_FACTORY.md").split("\n") {
    let line = part.to_owned()
    if line.has_prefix("## ") {
      in_section = line == "## Delivery flows"
    } else if in_section {
      lines.push(line)
    }
  }
  assert_false(lines.is_empty())
  let section = lines.join("\n")
  for path in repository_pack_paths {
    assert_true(section.contains("`\{path}`"), msg="the section names \{path}")
  }
  assert_true(
    section.contains("when a pack and this guide disagree, this guide wins"),
  )
}

///|
/// The workflow packs of a Markdown text: each code block of the language
/// `yaml` that has a line that starts with `workflow:`.
fn guide_pack_texts(markdown : String) -> Array[String] {
  let packs : Array[String] = []
  let mut block : Array[String]? = None
  for part in markdown.split("\n") {
    let line = part.to_owned()
    match block {
      None => if line == "```yaml" { block = Some([]) }
      Some(lines) =>
        if line == "```" {
          if lines.iter().any(text => text.has_prefix("workflow:")) {
            packs.push(lines.join("\n") + "\n")
          }
          block = None
        } else {
          lines.push(line)
        }
    }
  }
  packs
}

///|
test "guide of the workflow packs: each example pack parses, and the examples do what the guide says" {
  let guide = "docs/guides/workflow-packs.md"
  let texts = guide_pack_texts(repository_text(guide))
  let packs : Array[@workflows.WorkflowPack] = []
  for text in texts {
    let pack = @workflows.WorkflowPack::parse(text) catch {
      error =>
        fail("\{guide}: an example pack does not parse: \{error.message()}")
    }
    packs.push(pack)
  }
  assert_eq(packs.map(pack => pack.name().to_string()), [
    "team-delivery", "team-strict", "org-delivery-policy", "org-floor", "reviews",
    "local-reviews",
  ])
  let reviews = @workflows.merge(
    workspace=@workflows.WorkspaceLayer(preset=packs[5].name(), packs=[
      @workflows.SourcedPack(packs[4], @workflows.PackPath("reviews.yaml")),
      @workflows.SourcedPack(
        packs[5],
        @workflows.PackPath("local-reviews.yaml"),
      ),
    ]),
  )
  guard reviews.triggers is [budget, report] else {
    fail("expected both guide triggers")
  }
  @expect.expect_all(s => {
    s.expect(reviews.problems.length()).to_equal(0)
    s.expect(budget.rule.policy).to_equal(Approval)
    s.expect(report.rule.enabled).to_equal(false)
    s.expect(report.rule.source is FilesystemChanged(_)).to_equal(true)
  })
  guard packs[0] is Defines(definition) else {
    fail("the first example is a definition")
  }
  assert_true(packs[1] is Changes(_))
  assert_true(packs[2] is Changes(_))
  // The definition passes its tests. Its stage `security` is off, so
  // `propose` goes to `build`.
  assert_eq(definition.run_tests().map(failure => failure.message()), [])
  let alone = definition.effective()
  assert_eq(
    alone
    .next_stage(@workflows.StageId("propose"))
    .map(stage => stage.to_string()),
    Some("build"),
  )
  let definition_file = @workflows.SourcedPack(
    packs[0],
    @workflows.PackPath(".mission-control/workflows/team-delivery.yaml"),
  )
  // The change pack of the workspace makes the workflow stricter with no
  // problem, and passes its tests.
  let strict = @workflows.merge(
    workspace=@workflows.WorkspaceLayer(
      preset=@workflows.WorkflowName("team-strict"),
      packs=[
        definition_file,
        @workflows.SourcedPack(
          packs[1],
          @workflows.PackPath(".mission-control/workflows/team-strict.yaml"),
        ),
      ],
    ),
  )
  assert_eq(strict.name.to_string(), "team-strict")
  assert_eq(strict.problems.map(problem => problem.message), [])
  assert_eq(strict.score_floor.value.to_int(), 90)
  assert_eq(
    strict
    .next_stage(@workflows.StageId("propose"))
    .map(stage => stage.to_string()),
    Some("security"),
  )
  assert_eq(
    @workflows.run_tests(strict, packs[1].tests().iter().collect()).map(failure => {
      failure.message()
    }),
    [],
  )
  // The policy root selects `team-delivery`, and its list `use` has the
  // definition and the policy pack. The policy pack sets the score floor 90
  // without the mark, so a workspace that sets 60 keeps 90 and gets one
  // refused override.
  let config = repository_text(guide)
  assert_true(
    config.contains(
      "preset = \"team-delivery\"\nuse = [\".mission-control/workflows/team-delivery.yaml\", \"policies/delivery.yaml\"]\n",
    ),
  )
  let policy_pack = @workflows.SourcedPack(
    packs[2],
    @workflows.PackPath("policies/delivery.yaml"),
  )
  let lower_floor = @workflows.Setting::Setting(
    FloorOf(@workflows.ScoreFloor(60)),
    file=".mission-control/workflow.toml",
    key="min_scorecard",
  )
  let governed = @workflows.merge(
    policy=@workflows.PolicyLayer(
      preset=Named(@workflows.WorkflowName("team-delivery")),
      packs=[definition_file, policy_pack],
    ),
    workspace=@workflows.WorkspaceLayer(
      preset=@workflows.WorkflowName("team-delivery"),
      settings=[lower_floor],
    ),
  )
  assert_eq(governed.score_floor.value.to_int(), 90)
  assert_eq(governed.problems.map(problem => problem.code.key()), [
    "workflow-override-refused",
  ])
  guard governed.stage(@workflows.StageId("security")) is Some(security) else {
    fail("the workflow has the stage security")
  }
  assert_true(security.enabled)
  assert_false(security.overridable)
  // The warning of the guide: the pack `org-floor` raises the score floor to
  // 90 and does not state the mark. The score floor of `team-delivery` has
  // the mark, so a workspace that sets 60 gets 60 with no problem. The steps
  // of the score floor show the definition, the pack and the setting.
  assert_true(config.contains("`overridable: false`"))
  let floor_only = @workflows.merge(
    policy=@workflows.PolicyLayer(
      preset=Named(@workflows.WorkflowName("team-delivery")),
      packs=[
        definition_file,
        @workflows.SourcedPack(
          packs[3],
          @workflows.PackPath("policies/floor.yaml"),
        ),
      ],
    ),
    workspace=@workflows.WorkspaceLayer(settings=[lower_floor]),
  )
  assert_eq(floor_only.score_floor.value.to_int(), 60)
  assert_true(floor_only.score_floor.overridable)
  assert_eq(floor_only.problems.map(problem => problem.message), [])
  assert_eq(floor_only.score_floor.steps.map(step => step.source.describe()), [
    "the pack `.mission-control/workflows/team-delivery.yaml`", "the pack `policies/floor.yaml`",
    "the setting `min_scorecard` of `.mission-control/workflow.toml`",
  ])
  let floor_only_alone = @workflows.merge(
    policy=@workflows.PolicyLayer(
      preset=Named(@workflows.WorkflowName("team-delivery")),
      packs=[
        definition_file,
        @workflows.SourcedPack(
          packs[3],
          @workflows.PackPath("policies/floor.yaml"),
        ),
      ],
    ),
  )
  assert_eq(floor_only_alone.score_floor.value.to_int(), 90)
  // A definition that only the workspace folder gives cannot be the workflow
  // that the policy root selects.
  let not_from_policy = @workflows.merge(
    policy=@workflows.PolicyLayer(
      preset=Named(@workflows.WorkflowName("team-delivery")),
      packs=[policy_pack],
    ),
    workspace=@workflows.WorkspaceLayer(
      preset=@workflows.WorkflowName("team-delivery"),
      packs=[definition_file],
    ),
  )
  let codes = not_from_policy.problems.map(problem => problem.code.key())
  assert_true(codes.contains("workflow-name-conflict"))
  assert_true(codes.contains("workflow-not-usable"))
  assert_eq(not_from_policy.name.to_string(), "openspec-sdlc-v1")
}

///|
/// The IRI subjects of a Turtle file whose `rdf:type` is one of `classes`.
fn dictionary_subjects_of_types(
  path : String,
  classes : Array[String],
) -> Array[String] raise {
  let dataset = @rdf.parse_turtle(repository_text(path))
  let rdf_type = @rdf.Iri::rdf_type()
  let out : Array[String] = []
  for quad in dataset.quads() {
    if quad.predicate() == rdf_type &&
      quad.subject() is IriSubject(subject) &&
      quad.object() is IriObject(class) &&
      classes.contains(class.as_str()) &&
      !out.contains(subject.as_str()) {
      out.push(subject.as_str())
    }
  }
  out
}

///|
test "project data dictionary: delivery terms and built-in and repository artifact kinds match the Turtle files" {
  let delivery_terms = dictionary_subjects_of_types(
    ".mission-control/dictionary/delivery-model.ttl",
    [
      "http://www.w3.org/2000/01/rdf-schema#Class", "http://www.w3.org/1999/02/22-rdf-syntax-ns#Property",
    ],
  )
  for local_name in @workflows.delivery_term_names {
    let iri = @workflows.delivery_namespace + local_name
    assert_true(
      delivery_terms.contains(iri),
      msg="delivery-model.ttl has no term <\{iri}>",
    )
  }
  let artifact_kinds = dictionary_subjects_of_types(
    ".mission-control/dictionary/artifact-kinds.ttl",
    ["http://www.w3.org/2004/02/skos/core#Concept"],
  )
  let typed_kinds = dictionary_subjects_of_types(
    ".mission-control/dictionary/artifact-kinds.ttl",
    [@workflows.delivery_namespace + "ArtifactKind"],
  )
  for iri in artifact_kinds {
    assert_true(
      typed_kinds.contains(iri),
      msg="artifact-kinds.ttl concept <\{iri}> has no type delivery:ArtifactKind",
    )
  }
  // Every local name in `delivery_kind_names` matches `artifact-kinds.ttl`
  // one-for-one.
  let expected_kind_iris = delivery_kind_names
    .iter()
    .map(name => @workflows.artifact_kind_namespace + name)
    .collect()
  expected_kind_iris.sort_by((a, b) => a.lexical_compare(b))
  let actual_kind_iris = artifact_kinds.copy()
  actual_kind_iris.sort_by((a, b) => a.lexical_compare(b))
  assert_eq(actual_kind_iris, expected_kind_iris)
  fn check_definition(
    source : String,
    definition : @workflows.Definition,
  ) -> Unit raise {
    for stage in definition.stages {
      for entry in stage.requires {
        let iri = entry.kind.to_string()
        assert_true(
          artifact_kinds.contains(iri),
          msg="\{source}: stage `\{stage.id}` requires unknown kind <\{iri}>",
        )
      }
      for entry in stage.produces {
        let iri = entry.kind.to_string()
        assert_true(
          artifact_kinds.contains(iri),
          msg="\{source}: stage `\{stage.id}` produces unknown kind <\{iri}>",
        )
      }
    }
    for test_case in definition.tests {
      for fact in test_case.facts {
        let iri = fact.kind.to_string()
        assert_true(
          artifact_kinds.contains(iri),
          msg="\{source}: test `\{test_case.name}` fact uses unknown kind <\{iri}>",
        )
      }
      for kind in test_case.not_tracked {
        let iri = kind.to_string()
        assert_true(
          artifact_kinds.contains(iri),
          msg="\{source}: test `\{test_case.name}` not-tracked uses unknown kind <\{iri}>",
        )
      }
      for pair in test_case.expect_requires {
        let iri = pair.0.to_string()
        assert_true(
          artifact_kinds.contains(iri),
          msg="\{source}: test `\{test_case.name}` expect.requires uses unknown kind <\{iri}>",
        )
      }
      for pair in test_case.expect_produces {
        let iri = pair.0.to_string()
        assert_true(
          artifact_kinds.contains(iri),
          msg="\{source}: test `\{test_case.name}` expect.produces uses unknown kind <\{iri}>",
        )
      }
    }
  }
  for definition in @workflows.builtin_definitions() {
    check_definition("builtin:\{definition.name}", definition)
  }
  for path in repository_pack_paths {
    guard @workflows.WorkflowPack::parse(repository_text(path))
      is Defines(definition) else {
      fail("\{path} is not a definition")
    }
    check_definition(path, definition)
  }
}
