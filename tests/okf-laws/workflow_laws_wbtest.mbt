// Property-based laws of the workflow packs (`moonrockz/mission-control-knowledge/workflows`): the
// bypass of a stage that is off (PACK-3), the merge of the layers (LAYER-1),
// the name rights of the layers (LAYER-2), and the agreement of the statuses
// of a contract with the RDF dataset of the facts (MODEL-6).

///|
#derive(Debug)
priv struct WorkflowCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for WorkflowCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for WorkflowCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(c => { choices: c, })
}

///|
fn WorkflowCase::pick(self : WorkflowCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
fn wf_name(text : String) -> @workflows.WorkflowName {
  @workflows.WorkflowName(text) catch {
    _ => panic()
  }
}

///|
fn wf_stage(text : String) -> @workflows.StageId {
  @workflows.StageId(text) catch {
    _ => panic()
  }
}

///|
fn wf_kind(text : String) -> @workflows.ArtifactKind {
  @workflows.ArtifactKind(text) catch {
    _ => panic()
  }
}

///|
fn wf_producer(text : String) -> @workflows.Producer {
  @workflows.Producer(text) catch {
    _ => panic()
  }
}

///|
fn wf_floor(value : Int32) -> @workflows.ScoreFloor {
  @workflows.ScoreFloor(value) catch {
    _ => panic()
  }
}

///|
fn wf_path(text : String) -> @workflows.PackPath {
  @workflows.PackPath(text) catch {
    _ => panic()
  }
}

///|
fn wf_iri(text : String) -> @rdf.Iri {
  @rdf.Iri(text) catch {
    _ => panic()
  }
}

///|
/// The stages of a random definition, in their order. The first one is the
/// initial stage.
let wf_stage_pool : Array[String] = ["a", "b", "c", "d", "e"]

///|
/// The stages that a random change names: the stages of a random definition,
/// stages of the built-in packs, and one stage that no definition has.
let wf_change_stage_pool : Array[String] = [
  "a", "b", "c", "d", "e", "propose", "security", "implement", "zz",
]

///|
let wf_kind_pool : Array[String] = ["proposal", "design", "task-list", "code"]

///|
let wf_floor_pool : Array[Int32] = [0, 60, 85, 90, 100]

///|
let wf_builtin_names : Array[String] = [
  "openspec-sdlc-v1", "regulated-bpmn-v1", "lid-v1",
]

///|
/// The names that only a pack of the policy root has in these laws, apart
/// from a workspace pack that tries to take one of them.
let wf_policy_names : Array[String] = ["org-flow", "org-a", "org-b", "org-c"]

///|
/// The names that only a pack of the workspace has.
let wf_team_names : Array[String] = ["team-a", "team-b", "team-c"]

///|
fn WorkflowCase::maybe_bool(self : WorkflowCase, i : Int32) -> Bool? {
  match self.pick(i, 3) {
    0 => Some(true)
    1 => Some(false)
    _ => None
  }
}

///|
fn WorkflowCase::producer(
  self : WorkflowCase,
  i : Int32,
) -> @workflows.Producer? {
  match self.pick(i, 3) {
    0 => Some(wf_producer("team:a"))
    1 => Some(wf_producer("team:b"))
    _ => None
  }
}

///|
fn WorkflowCase::floor(self : WorkflowCase, i : Int32) -> @workflows.ScoreFloor {
  wf_floor(wf_floor_pool[self.pick(i, wf_floor_pool.length())])
}

///|
fn WorkflowCase::defined_entries(
  self : WorkflowCase,
  at : Int32,
) -> Array[@workflows.DefinedEntry] {
  let out : Array[@workflows.DefinedEntry] = []
  for k, kind in wf_kind_pool {
    let base = at + k * 3
    if self.pick(base, 3) == 0 {
      out.push(
        @workflows.DefinedEntry(
          wf_kind(kind),
          producer?=self.producer(base + 1),
          overridable=self.pick(base + 2, 2) == 0,
        ),
      )
    }
  }
  out
}

///|
/// A random definition. Each stage after the first one has a transition from
/// an earlier stage, so the definition can reach each stage. The other
/// transitions are random, so the graph can have cycles. A stage after the
/// first one can be off.
fn WorkflowCase::definition(
  self : WorkflowCase,
  at : Int32,
  name : String,
) -> @workflows.Definition {
  let count = 1 + self.pick(at, wf_stage_pool.length())
  let stages : Array[@workflows.DefinedStage] = []
  for i in 0..<count {
    let base = at + 3 + i * 26
    let stage = @workflows.DefinedStage(
      wf_stage(wf_stage_pool[i]),
      enabled=i == 0 || self.pick(base, 3) != 0,
      overridable=self.pick(base + 1, 2) == 0,
      requires=self.defined_entries(base + 2),
      produces=self.defined_entries(base + 14),
    ) catch {
      _ => panic()
    }
    stages.push(stage)
  }
  let pairs : Array[(Int32, Int32)] = []
  let add = (from : Int32, to : Int32) => {
    if from != to && !pairs.contains((from, to)) {
      pairs.push((from, to))
    }
  }
  let at_transitions = at + 140
  let spine = () => {
    for i in 1..<count {
      add(self.pick(at_transitions + 20 + i, i), i)
    }
  }
  let others = () => {
    for k in 0..<self.pick(at_transitions, 7) {
      add(
        self.pick(at_transitions + 1 + k * 2, count),
        self.pick(at_transitions + 2 + k * 2, count),
      )
    }
  }
  if self.pick(at + 1, 2) == 0 {
    others()
    spine()
  } else {
    spine()
    others()
  }
  let transitions = pairs.map(pair => {
    @workflows.StageTransition(
      from=wf_stage(wf_stage_pool[pair.0]),
      to=wf_stage(wf_stage_pool[pair.1]),
    ) catch {
      _ => panic()
    }
  })
  @workflows.Definition(
    wf_name(name),
    score_floor=@workflows.FloorSetting(
      self.floor(at + 2),
      overridable=self.pick(at + 190, 2) == 0,
    ),
    initial=wf_stage(wf_stage_pool[0]),
    stages~,
    transitions~,
  ) catch {
    _ => panic()
  }
}

///|
fn WorkflowCase::entry_changes(
  self : WorkflowCase,
  at : Int32,
) -> Array[@workflows.EntryChange] {
  let out : Array[@workflows.EntryChange] = []
  for k, kind in wf_kind_pool {
    let base = at + k * 4
    if self.pick(base, 3) == 0 {
      out.push(
        @workflows.EntryChange(
          wf_kind(kind),
          producer?=self.producer(base + 1),
          overridable?=self.maybe_bool(base + 2),
          waive=self.pick(base + 3, 3) == 0,
        ),
      )
    }
  }
  out
}

///|
/// A random change pack: a score floor, marks, and changes of stages that the
/// base can have or not have.
fn WorkflowCase::change_pack(
  self : WorkflowCase,
  at : Int32,
  name : String,
  base : String,
) -> @workflows.ChangePack {
  let stages : Array[@workflows.StageChange] = []
  for i, id in wf_change_stage_pool {
    let b = at + 4 + i * 35
    if self.pick(b, 2) == 0 {
      let change = @workflows.StageChange(
        wf_stage(id),
        enabled?=self.maybe_bool(b + 1),
        overridable?=self.maybe_bool(b + 2),
        requires=self.entry_changes(b + 3),
        produces=self.entry_changes(b + 19),
      ) catch {
        _ => panic()
      }
      stages.push(change)
    }
  }
  let value : @workflows.ScoreFloor? = if self.pick(at, 2) == 0 {
    Some(self.floor(at + 1))
  } else {
    None
  }
  @workflows.ChangePack(
    wf_name(name),
    base=wf_name(base),
    score_floor=@workflows.FloorChange(
      value?,
      overridable?=self.maybe_bool(at + 2),
    ),
    stages~,
  ) catch {
    _ => panic()
  }
}

///|
fn WorkflowCase::settings(
  self : WorkflowCase,
  at : Int32,
) -> Array[@workflows.Setting] {
  Array::makei(self.pick(at, 4), k => {
    let b = at + 1 + k * 3
    let value : @workflows.SettingValue = if self.pick(b, 2) == 0 {
      FloorOf(self.floor(b + 1))
    } else {
      StageState(
        wf_stage(
          wf_change_stage_pool[self.pick(b + 1, wf_change_stage_pool.length())],
        ),
        self.pick(b + 2, 2) == 0,
      )
    }
    @workflows.Setting(
      value,
      file=".mission-control/workflow.toml",
      key="setting-\{k}",
    )
  })
}

///|
/// Random packs of the policy root. A pack with the name `org-flow` is most
/// times a definition, and each other pack is a change pack. A pack can have
/// the name of a built-in pack or of a second pack of the policy root. A
/// change pack extends a built-in pack or a name of `wf_policy_names`, also
/// a name that no pack of the policy root has. It never extends a name of
/// `wf_team_names`: when the policy root names no workflow, a pack of the
/// policy root can change a pack that the workspace selects, which is not a
/// subject of these laws.
fn WorkflowCase::policy_packs(
  self : WorkflowCase,
  at : Int32,
) -> Array[@workflows.SourcedPack] {
  let names = [..wf_policy_names, "lid-v1"]
  let bases = [..wf_builtin_names, ..wf_policy_names]
  Array::makei(self.pick(at, 5), i => {
    let b = at + 1 + i * 400
    let name = names[self.pick(b, names.length())]
    let pack : @workflows.WorkflowPack = if name == "org-flow" &&
      self.pick(b + 1, 4) != 0 {
      Defines(self.definition(b + 2, name))
    } else {
      Changes(
        self.change_pack(b + 2, name, bases[self.pick(b + 1, bases.length())]),
      )
    }
    @workflows.SourcedPack(pack, wf_path("policy/p\{i}.yaml"))
  })
}

///|
/// Random packs of the workspace. A pack has a name of `taken`, which are
/// the names of the packs of the policy root and the name that the policy
/// root selects, or the name of a built-in pack, or a name of the team. A
/// law that gives each name of `wf_policy_names` in `taken` lets a workspace
/// pack have the name of a base that a pack of the policy root extends and
/// that no pack of the policy root has.
fn WorkflowCase::workspace_packs(
  self : WorkflowCase,
  at : Int32,
  taken : Array[String],
) -> Array[@workflows.SourcedPack] {
  let names = [..taken, ..wf_builtin_names, ..wf_team_names]
  let bases = [..wf_builtin_names, ..wf_policy_names, ..wf_team_names]
  Array::makei(self.pick(at, 5), i => {
    let b = at + 1 + i * 400
    let name = names[self.pick(b, names.length())]
    let pack : @workflows.WorkflowPack = if self.pick(b + 1, 3) == 0 {
      Defines(self.definition(b + 2, name))
    } else {
      Changes(
        self.change_pack(b + 2, name, bases[self.pick(b + 3, bases.length())]),
      )
    }
    @workflows.SourcedPack(
      pack,
      wf_path(".mission-control/workflows/w\{i}.yaml"),
    )
  })
}

///|
fn wf_pack_names(packs : Array[@workflows.SourcedPack]) -> Array[String] {
  let out : Array[String] = []
  for sourced in packs {
    let name = sourced.pack.name().to_string()
    if !out.contains(name) {
      out.push(name)
    }
  }
  out
}

///|
/// The parts of an effective workflow that are not its problems.
fn wf_parts(
  workflow : @workflows.EffectiveWorkflow,
) -> (
  @workflows.WorkflowName,
  String,
  String?,
  @workflows.WorkflowName,
  @workflows.StageId,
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
    workflow.initial,
    workflow.score_floor,
    workflow.stages,
    workflow.transitions,
    workflow.applied,
  )
}

///|
/// The transitions that the bypass rules give, as a set: from a stage that is
/// on to a different stage that is on, when the definition has a path between
/// the two whose inner stages are all off.
fn wf_expected_transitions(
  stages : ReadOnlyArray[@workflows.EffectiveStage],
  defined : ReadOnlyArray[@workflows.StageTransition],
) -> Array[(@workflows.StageId, @workflows.StageId)] {
  let is_on = (id : @workflows.StageId) => {
    stages.iter().any(s => s.id == id && s.enabled)
  }
  let out : Array[(@workflows.StageId, @workflows.StageId)] = []
  for start in stages {
    guard start.enabled else { continue }
    // The start, and then each stage that is off and that a path reaches.
    let open : Array[@workflows.StageId] = [start.id]
    let mut next = 0
    while next < open.length() {
      let at = open[next]
      next += 1
      for t in defined {
        guard t.from == at else { continue }
        if is_on(t.to) {
          if t.to != start.id && !out.contains((start.id, t.to)) {
            out.push((start.id, t.to))
          }
        } else if !open.contains(t.to) {
          open.push(t.to)
        }
      }
    }
  }
  out
}

///|
/// The rules of the transitions of an effective workflow that need no
/// definition: no transition with two equal ends, each transition one time,
/// each end on, the order of the stages of the starts, and a path from the
/// initial stage to each stage that is on.
fn wf_expect_transition_rules(
  s : @expect.Scope,
  workflow : @workflows.EffectiveWorkflow,
) -> Unit raise Error {
  let order = workflow.stages.iter().map(st => st.id).collect()
  let index = (id : @workflows.StageId) => order.search(id).unwrap_or(-1)
  let seen : Array[(@workflows.StageId, @workflows.StageId)] = []
  let mut last = 0
  for t in workflow.transitions {
    s.expect(t.from == t.to, label="equal ends \{t.from}").to_equal(false)
    s
    .expect(seen.contains((t.from, t.to)), label="two times \{t.from}>\{t.to}")
    .to_equal(false)
    seen.push((t.from, t.to))
    for end in [t.from, t.to] {
      s
      .expect(workflow.stage(end).map(st => st.enabled), label="end \{end}")
      .to_equal(Some(true))
    }
    s
    .expect(index(t.from) >= last, label="order of the start \{t.from}")
    .to_equal(true)
    last = index(t.from)
  }
  let reached : Array[@workflows.StageId] = [workflow.initial]
  let mut next = 0
  while next < reached.length() {
    let at = reached[next]
    next += 1
    for t in workflow.transitions {
      if t.from == at && !reached.contains(t.to) {
        reached.push(t.to)
      }
    }
  }
  for stage in workflow.enabled_stages() {
    s
    .expect(reached.contains(stage.id), label="path to \{stage.id}")
    .to_equal(true)
    s
    .expect(workflow.next_stage(stage.id), label="next stage of \{stage.id}")
    .to_equal(
      workflow.transitions
      .iter()
      .find_first(t => t.from == stage.id)
      .map(t => t.to),
    )
  }
}

///|
/// The transitions of the workflow are the set that the bypass rules give
/// for these transitions of its definition.
fn wf_expect_bypass_set(
  s : @expect.Scope,
  workflow : @workflows.EffectiveWorkflow,
  defined : ReadOnlyArray[@workflows.StageTransition],
) -> Unit raise Error {
  let expected = wf_expected_transitions(workflow.stages, defined)
  let actual = workflow.transitions.iter().map(t => (t.from, t.to)).collect()
  s.expect(actual.length(), label="count").to_equal(expected.length())
  for pair in expected {
    s
    .expect(actual.contains(pair), label="has \{pair.0}>\{pair.1}")
    .to_equal(true)
  }
}

///|
/// No item of `baseline` without the mark `overridable` is less strict in
/// `result`, and no mark is different.
fn wf_expect_not_looser(
  s : @expect.Scope,
  baseline : @workflows.EffectiveWorkflow,
  result : @workflows.EffectiveWorkflow,
) -> Unit raise Error {
  s
  .expect(result.score_floor.overridable, label="mark of the floor")
  .to_equal(baseline.score_floor.overridable)
  if !baseline.score_floor.overridable {
    s
    .expect(
      result.score_floor.value >= baseline.score_floor.value,
      label="floor not lower",
    )
    .to_equal(true)
  }
  s
  .expect(result.stages.length(), label="stage count")
  .to_equal(baseline.stages.length())
  for before in baseline.stages {
    guard result.stage(before.id) is Some(after) else {
      s.expect(false, label="stage \{before.id} is kept").to_equal(true)
      continue
    }
    s
    .expect(after.overridable, label="mark of \{before.id}")
    .to_equal(before.overridable)
    if before.enabled && !before.overridable {
      s.expect(after.enabled, label="\{before.id} stays on").to_equal(true)
    }
    let lists : Array[@workflows.ContractList] = [Requires, Produces]
    for list in lists {
      for entry in before.entries(list) {
        let label = "\{before.id} \{list.key()} \{entry.kind.pack_text()}"
        guard after.entries(list).iter().find_first(e => e.kind == entry.kind)
          is Some(found) else {
          s.expect(false, label="\{label} is kept").to_equal(true)
          continue
        }
        s
        .expect(found.overridable, label="mark of \{label}")
        .to_equal(entry.overridable)
        if !entry.overridable {
          if !entry.waived {
            s.expect(found.waived, label="\{label} not waived").to_equal(false)
          }
          if entry.producer is Some(producer) {
            s
            .expect(found.producer, label="producer of \{label}")
            .to_equal(Some(producer))
          }
        }
      }
    }
  }
}

///|
test "law: the transitions of a definition with stages that are off follow the bypass rules" {
  @expect.for_all(
    (input : WorkflowCase) => {
      let definition = input.definition(0, "flow")
      let workflow = definition.effective()
      @expect.expect_all(s => {
        wf_expect_transition_rules(s, workflow)
        wf_expect_bypass_set(s, workflow, definition.transitions)
        s.expect(workflow, label="same result").to_equal(definition.effective())
        s.expect(workflow.problems.length(), label="problems").to_equal(0)
      })
    },
    count=400,
    max_size=60,
    max_shrinks=200,
    seed=4101,
  )
}

///|
test "law: a chain of packs that turn stages on and off gives transitions that follow the bypass rules" {
  @expect.for_all(
    (input : WorkflowCase) => {
      // A definition and a chain of change packs of the policy root, which
      // has the permit to turn off each stage that is not the initial stage.
      let definition = input.definition(0, "org-flow")
      let packs : Array[@workflows.SourcedPack] = [
        @workflows.SourcedPack(Defines(definition), wf_path("policy/flow.yaml")),
      ]
      let length = 1 + input.pick(1, 6)
      for i in 0..<length {
        let base = if i == 0 { "org-flow" } else { "chain-\{i - 1}" }
        packs.push(
          @workflows.SourcedPack(
            Changes(input.change_pack(300 + i * 400, "chain-\{i}", base)),
            wf_path("policy/chain-\{i}.yaml"),
          ),
        )
      }
      let make = () => {
        @workflows.merge(
          policy=@workflows.PolicyLayer(packs~),
          workspace=@workflows.WorkspaceLayer(
            preset=wf_name("chain-\{length - 1}"),
            settings=input.settings(2),
          ),
        )
      }
      let workflow = make()
      @expect.expect_all(s => {
        s
        .expect(workflow.name, label="name")
        .to_equal(wf_name("chain-\{length - 1}"))
        s
        .expect(workflow.applied.length(), label="applied")
        .to_equal(length + 1)
        wf_expect_transition_rules(s, workflow)
        wf_expect_bypass_set(s, workflow, definition.transitions)
        s.expect(workflow, label="same result").to_equal(make())
      })
    },
    count=300,
    max_size=60,
    max_shrinks=200,
    seed=4102,
  )
}

///|
test "law: the merge gives the same effective workflow for the same layers, with transitions that follow the rules" {
  @expect.for_all(
    (input : WorkflowCase) => {
      // Layers with no limit on the names: a pack of each layer can extend
      // each name, and each layer can select each name.
      let all = [
        ..wf_builtin_names, ..wf_policy_names, ..wf_team_names, "no-such-flow",
      ]
      let choose = (i : Int32) => {
        if input.pick(i, 3) == 0 {
          None
        } else {
          Some(wf_name(all[input.pick(i + 1, all.length())]))
        }
      }
      let make = () => {
        @workflows.merge(
          policy=@workflows.PolicyLayer(
            preset=@workflows.PolicyPreset::of_name(choose(1)),
            packs=[
              ..input.policy_packs(10),
              ..input
              .workspace_packs(5000, wf_policy_names)
              .map(p => {
                @workflows.SourcedPack(p.pack, wf_path("policy/\{p.path}"))
              }),
            ],
          ),
          workspace=@workflows.WorkspaceLayer(
            preset?=choose(3),
            packs=input.workspace_packs(3000, wf_policy_names),
            settings=input.settings(2000),
          ),
        )
      }
      let workflow = make()
      @expect.expect_all(s => {
        s.expect(workflow, label="same result").to_equal(make())
        wf_expect_transition_rules(s, workflow)
        s
        .expect(
          workflow.stage(workflow.initial).map(st => st.enabled),
          label="initial stage",
        )
        .to_equal(Some(true))
        s
        .expect(workflow.applied[0].name, label="definition")
        .to_equal(workflow.definition)
      })
    },
    count=300,
    max_size=60,
    max_shrinks=200,
    seed=4103,
  )
}

///|
test "law: a workspace pack that the workspace does not select changes nothing, with each name" {
  @expect.for_all(
    (input : WorkflowCase) => {
      let policy_packs = input.policy_packs(10)
      // The last three presets give no workflow name: a value that is not
      // the name of a workflow, a value that is not a text, and a policy
      // that the caller cannot read.
      let presets : Array[@workflows.PolicyPreset] = [
        NoPreset,
        Named(wf_name("org-flow")),
        Named(wf_name("org-a")),
        Named(wf_name("org-b")),
        Named(wf_name("openspec-sdlc-v1")),
        Named(wf_name("lid-v1")),
        Invalid(NotAName("Org-Flow")),
        Invalid(NotAText),
        Invalid(PolicyNotReadable),
      ]
      let preset = presets[input.pick(3, presets.length())]
      let taken = wf_pack_names(policy_packs)
      if preset is Named(pin) && !taken.contains(pin.to_string()) {
        taken.push(pin.to_string())
      }
      // The selection names no pack of the workspace: a workspace pack with
      // one of these names has no right to the name.
      let selections : Array[String?] = [None, Some("no-such-flow")]
      for text in [..wf_builtin_names, ..taken] {
        selections.push(Some(text))
      }
      let select = selections[input.pick(4, selections.length())]
      let settings = input.settings(2000)
      let policy = @workflows.PolicyLayer(preset~, packs=policy_packs)
      let with_packs = @workflows.merge(
        policy~,
        workspace=@workflows.WorkspaceLayer(
          preset?=select.map(wf_name),
          packs=input.workspace_packs(3000, taken),
          settings~,
        ),
      )
      let without = @workflows.merge(
        policy~,
        workspace=@workflows.WorkspaceLayer(
          preset?=select.map(wf_name),
          settings~,
        ),
      )
      @expect.expect_all(s => {
        s
        .expect(wf_parts(with_packs), label="workflow")
        .to_equal(wf_parts(without))
        for problem in without.problems {
          s
          .expect(
            with_packs.problems.contains(problem),
            label="keeps the problem \{problem.message}",
          )
          .to_equal(true)
        }
        for problem in with_packs.problems {
          if !without.problems.contains(problem) {
            s
            .expect(problem.code, label="new problem \{problem.message}")
            .to_equal(NameConflict)
          }
        }
      })
    },
    count=400,
    max_size=60,
    max_shrinks=200,
    seed=4104,
  )
}

///|
test "law: no workspace layer drops a pack of the policy root or weakens the workflow that the policy root selects" {
  @expect.for_all(
    (input : WorkflowCase) => {
      let policy_packs = input.policy_packs(10)
      // The policy root names a workflow, also one that no pack has, or
      // gives a value that is not the name of a workflow, or has a policy
      // that the caller cannot read.
      let presets : Array[@workflows.PolicyPreset] = [
        Named(wf_name("org-flow")),
        Named(wf_name("org-a")),
        Named(wf_name("org-b")),
        Named(wf_name("openspec-sdlc-v1")),
        Named(wf_name("regulated-bpmn-v1")),
        Named(wf_name("lid-v1")),
        Invalid(NotAName("Org-Flow")),
        Invalid(NotAText),
        Invalid(PolicyNotReadable),
      ]
      let preset = presets[input.pick(3, presets.length())]
      let taken = wf_pack_names(policy_packs)
      if preset is Named(pin) && !taken.contains(pin.to_string()) {
        taken.push(pin.to_string())
      }
      // The workspace can select each name, also a pack of its own.
      let selections : Array[String?] = [None]
      for text in [..wf_builtin_names, ..wf_team_names, ..taken] {
        selections.push(Some(text))
      }
      // One more workspace pack, `team-default`, extends a built-in pack, and
      // one time in two the default workflow. The workspace selects it one
      // time in three. So the law has cases in which the workspace tries to
      // take the place of a workflow of the policy root that the merge cannot
      // use.
      let default_base = if input.pick(6, 2) == 0 {
        "openspec-sdlc-v1"
      } else {
        wf_builtin_names[input.pick(7, wf_builtin_names.length())]
      }
      let team_default = @workflows.SourcedPack(
        Changes(input.change_pack(7000, "team-default", default_base)),
        wf_path(".mission-control/workflows/default.yaml"),
      )
      let select = if input.pick(5, 3) == 0 {
        Some("team-default")
      } else {
        selections[input.pick(4, selections.length())]
      }
      let policy = @workflows.PolicyLayer(preset~, packs=policy_packs)
      let baseline = @workflows.merge(policy~)
      // True when the merge can use the workflow that the policy root names.
      let usable = preset is Named(pin) && baseline.name == pin
      // A workspace pack can also have each name of `wf_policy_names` that
      // no pack of the policy root has. A pack of the policy root can extend
      // such a name, so the workspace tries to give the base of a pack of the
      // policy root.
      let result = @workflows.merge(
        policy~,
        workspace=@workflows.WorkspaceLayer(
          preset?=select.map(wf_name),
          packs=[
            ..input.workspace_packs(3000, [..taken, ..wf_policy_names]),
            team_default,
          ],
          settings=input.settings(2000),
        ),
      )
      @expect.expect_all(s => {
        s
        .expect(result.definition, label="definition")
        .to_equal(baseline.definition)
        s
        .expect(
          result.applied.iter().filter(a => a.layer != Workspace).collect(),
          label="packs of the preset layer and the policy root",
        )
        .to_equal(baseline.applied.iter().collect())
        wf_expect_not_looser(s, baseline, result)
        if usable {
          // The selected workflow is the workflow of the policy root, or a
          // pack that extends it.
          s
          .expect(
            result.applied.iter().any(a => a.name == baseline.name),
            label="the workflow of the policy root is in the chain",
          )
          .to_equal(true)
        } else {
          // The merge cannot use the workflow that the policy root names. The
          // workspace layer then selects no workflow and gives no pack: only
          // its settings change the default workflow.
          s
          .expect(result.name, label="name without a usable policy workflow")
          .to_equal(baseline.name)
          s
          .expect(
            result.applied.iter().collect(),
            label="packs without a usable policy workflow",
          )
          .to_equal(baseline.applied.iter().collect())
        }
      })
    },
    count=400,
    max_size=60,
    max_shrinks=200,
    seed=4105,
  )
}

///|
test "law: the workspace layer makes a workflow less strict only for an item with the mark" {
  @expect.for_all(
    (input : WorkflowCase) => {
      let definition = input.definition(0, "team-flow")
      let file = ".mission-control/workflows/flow.yaml"
      let packs : Array[@workflows.SourcedPack] = [
        @workflows.SourcedPack(Defines(definition), wf_path(file)),
      ]
      let length = input.pick(1, 4)
      for i in 0..<length {
        let base = if i == 0 { "team-flow" } else { "team-\{i - 1}" }
        packs.push(
          @workflows.SourcedPack(
            Changes(input.change_pack(300 + i * 400, "team-\{i}", base)),
            wf_path(".mission-control/workflows/team-\{i}.yaml"),
          ),
        )
      }
      let selected = if length == 0 {
        "team-flow"
      } else {
        "team-\{length - 1}"
      }
      let baseline = definition.effective(source=PackFile(wf_path(file)))
      let alone = @workflows.merge(
        workspace=@workflows.WorkspaceLayer(preset=wf_name("team-flow"), packs~),
      )
      let result = @workflows.merge(
        workspace=@workflows.WorkspaceLayer(
          preset=wf_name(selected),
          packs~,
          settings=input.settings(2000),
        ),
      )
      @expect.expect_all(s => {
        // The merge of a definition with no other layer gives the definition.
        s.expect(alone, label="definition alone").to_equal(baseline)
        s
        .expect(
          baseline.stages
          .iter()
          .map(st => (st.id, st.enabled, st.overridable))
          .collect(),
          label="stages of the definition",
        )
        .to_equal(
          definition.stages
          .iter()
          .map(st => (st.id, st.enabled, st.overridable))
          .collect(),
        )
        s
        .expect(result.definition, label="definition")
        .to_equal(definition.name)
        s.expect(result.applied.length(), label="applied").to_equal(length + 1)
        wf_expect_not_looser(s, baseline, result)
        wf_expect_transition_rules(s, result)
        wf_expect_bypass_set(s, result, definition.transitions)
      })
    },
    count=400,
    max_size=60,
    max_shrinks=200,
    seed=4106,
  )
}

///|
/// Random facts for two work items, with a producer or none, and with an end
/// before or after the time of the evaluation or none.
fn WorkflowCase::facts(
  self : WorkflowCase,
  at : Int32,
  items : Array[@rdf.Iri],
) -> Array[@workflows.ArtifactFact] {
  let origins : Array[@view.FactOrigin] = [BuiltIn, PolicyRoot]
  Array::makei(self.pick(at, 9), i => {
    let b = at + 1 + i * 5
    let valid_until : @okf.Instant? = match self.pick(b + 3, 3) {
      0 => Some(@okf.Instant::of_millis(500L))
      1 => Some(@okf.Instant::of_millis(2000L))
      _ => None
    }
    @workflows.ArtifactFact(
      artifact=wf_iri("https://mission-control.local/files/workspace/f\{i}.md"),
      kind=wf_kind(wf_kind_pool[self.pick(b, wf_kind_pool.length())]),
      work_item=items[self.pick(b + 1, items.length())],
      producer?=self.producer(b + 2),
      origin=origins[self.pick(b + 4, origins.length())],
      observed=@okf.Instant::of_millis(0L),
      valid_until?,
    ) catch {
      _ => panic()
    }
  })
}

///|
test "law: the statuses of a contract agree with the dataset of the facts" {
  let delivery = (local_name : String) => {
    wf_iri(@workflows.delivery_namespace + local_name)
  }
  @expect.for_all(
    (input : WorkflowCase) => {
      let workflow = input.definition(0, "flow").effective()
      let items = [wf_iri("urn:mc:intent:one"), wf_iri("urn:mc:intent:two")]
      let facts = input.facts(400, items)
      let tracked = wf_kind_pool
        .filter(kind => input.pick(500 + kind.length(), 2) == 0)
        .map(wf_kind)
      let time = @okf.Instant::of_millis(1000L)
      let dataset = @workflows.facts_dataset(facts)
      // The artifacts of the dataset with the kind, the work item and, when
      // the entry has one, the producer.
      let artifacts = (
        kind : @workflows.ArtifactKind,
        producer : @workflows.Producer?,
      ) => {
        let out : Array[@rdf.Subject] = []
        for
          quad in dataset.match_quads(
            predicate=Some(delivery("ofKind")),
            object=Some(IriObject(kind.iri())),
          ) {
          let subject = Some(quad.subject())
          let of_item = dataset
            .match_quads(
              subject~,
              predicate=Some(@workflows.dcterms_is_part_of()),
              object=Some(IriObject(items[0])),
            )
            .length() >
            0
          let of_producer = match producer {
            None => true
            Some(expected) =>
              dataset
              .match_quads(
                subject~,
                predicate=Some(delivery("producedBy")),
                object=Some(IriObject(expected.iri())),
              )
              .length() >
              0
          }
          if of_item && of_producer && !out.contains(quad.subject()) {
            out.push(quad.subject())
          }
        }
        out
      }
      @expect.expect_all(s => {
        s
        .expect(
          workflow.evaluate(
            wf_stage("zz"),
            work_item=items[0],
            facts~,
            tracked~,
            time~,
          ),
          label="stage that the workflow does not have",
        )
        .to_equal(StageNotInWorkflow)
        for stage in workflow.stages {
          let evaluation = workflow.evaluate(
            stage.id,
            work_item=items[0],
            facts~,
            tracked~,
            time~,
          )
          guard evaluation is Evaluated(statuses) else {
            s.expect(stage.enabled, label="\{stage.id} is off").to_equal(false)
            continue
          }
          s.expect(stage.enabled, label="\{stage.id} is on").to_equal(true)
          let lists : Array[@workflows.ContractList] = [Requires, Produces]
          for list in lists {
            let entries = stage.entries(list).iter().filter(e => !e.waived)
            s
            .expect(
              statuses.entries(list).iter().map(e => e.kind).collect(),
              label="\{stage.id} \{list.key()} kinds",
            )
            .to_equal(entries.map(e => e.kind).collect())
            for status in statuses.entries(list) {
              let label = "\{stage.id} \{list.key()} \{status.kind.pack_text()}"
              let in_dataset = artifacts(status.kind, status.producer)
              let has_artifact = status.status is (Present | Stale)
              s
              .expect(has_artifact, label="\{label} agrees with the dataset")
              .to_equal(!in_dataset.is_empty())
              s
              .expect(status.artifacts.length(), label="\{label} artifacts")
              .to_equal(in_dataset.length())
              s
              .expect(
                status.status is Present,
                label="\{label} present with a valid fact",
              )
              .to_equal(status.artifacts.iter().any(f => f.is_valid_at(time)))
              if status.detail is Some(ProducerExpected(expected)) {
                s
                .expect(status.status, label="\{label} detail only for missing")
                .to_equal(Missing)
                s
                .expect(status.producer, label="\{label} expected producer")
                .to_equal(Some(expected))
              }
              if status.status is Missing && status.producer is None {
                s
                .expect(tracked.contains(status.kind), label="\{label} tracked")
                .to_equal(true)
              }
              if status.status is NotTracked {
                s
                .expect(
                  tracked.contains(status.kind),
                  label="\{label} not tracked",
                )
                .to_equal(false)
              }
            }
          }
        }
      })
    },
    count=300,
    max_size=60,
    max_shrinks=200,
    seed=4107,
  )
}

///|
/// The next stage of the three presets of the earlier releases, as the
/// function `next_stage_for` of `pkgs/server/core/scorecards.mbt` gave it
/// before the workflow packs. The stage `security` is the one difference:
/// while it is off, the workflow does not have it, so it has no next stage.
/// The OpenSpec adapter never gives that stage to an item.
fn wf_earlier_next_stage(stage : String, require_security : Bool) -> String? {
  match stage {
    "explore" => Some("propose")
    "propose" =>
      if require_security {
        Some("security")
      } else {
        Some("implement")
      }
    "security" => if require_security { Some("implement") } else { None }
    "implement" => Some("verify")
    "verify" => Some("archived")
    _ => None
  }
}

///|
test "law: the next stage of each preset is the next stage of the earlier releases" {
  let presets = ["openspec-sdlc-v1", "regulated-bpmn-v1", "lightweight-rfc-v1"]
  let stages = [
    "explore", "propose", "security", "implement", "verify", "archived", "release",
  ]
  @expect.expect_all(s => {
    for preset in presets {
      for require_security in [true, false] {
        let workflow = @workflows.merge(
          workspace=@workflows.WorkspaceLayer(preset=wf_name(preset), settings=[
            @workflows.Setting(
              StageState(wf_stage("security"), require_security),
              file=".mission-control/workflow.toml",
              key="require_security_gate",
            ),
          ]),
        )
        s
        .expect(workflow.problems.length(), label="\{preset} problems")
        .to_equal(0)
        for stage in stages {
          s
          .expect(
            workflow.next_stage(wf_stage(stage)).map(id => id.to_string()),
            label="\{preset} \{stage} security=\{require_security}",
          )
          .to_equal(wf_earlier_next_stage(stage, require_security))
        }
      }
    }
  })
}

///|
test "law: arbitrary nested workflow graphs terminate, stay bounded, normalize children, and are deterministic" {
  @expect.for_all(
    (case : WorkflowCase) => {
      let node_count = 3 + case.pick(0, 6) // 3..8 workflows
      let packs : Array[@workflows.SourcedPack] = []
      for i in 0..<node_count {
        let nested : Array[@workflows.WorkflowName] = []
        for j in 0..<node_count {
          if j != i && case.pick(1 + i * 8 + j, 3) == 0 {
            nested.push(wf_name("n\{j}"))
          }
        }
        let stage = @workflows.DefinedStage(
          wf_stage("work"),
          nested_workflows=nested[:],
        )
        let def = @workflows.Definition(
          wf_name("n\{i}"),
          initial=wf_stage("work"),
          stages=[stage],
        )
        packs.push(@workflows.SourcedPack(Defines(def), wf_path("n\{i}.yaml")))
      }
      let run_once = () => {
        @workflows.merge(
          workspace=@workflows.WorkspaceLayer(
            preset=wf_name("n0"),
            packs=packs[:],
          ),
        )
      }
      let first = run_once()
      let second = run_once()
      @expect.expect_all(s => {
        s.expect(first, label="deterministic").to_equal(second)
        s
        .expect(
          1 + first.children.length() <= @workflows.max_resolved_workflows,
          label="bounded workflow count",
        )
        .to_equal(true)
        let seen : Array[@workflows.WorkflowName] = []
        let mut total_stages = first.stages.length()
        let mut total_steps = 0
        for st in first.stages {
          total_steps += st.stage_steps.length()
        }
        for entry in first.children {
          let (cname, child) = entry
          s
          .expect(!seen.contains(cname), label="unique child \{cname}")
          .to_equal(true)
          seen.push(cname)
          s
          .expect(child.children.length(), label="flat child \{cname}")
          .to_equal(0)
          total_stages += child.stages.length()
          for st in child.stages {
            total_steps += st.stage_steps.length()
          }
        }
        s
        .expect(
          total_stages <= @workflows.max_total_stages,
          label="bounded stage count",
        )
        .to_equal(true)
        s
        .expect(
          total_steps <= @workflows.max_total_steps,
          label="bounded step count",
        )
        .to_equal(true)
      })
    },
    count=200,
    max_size=60,
    max_shrinks=100,
    seed=4108,
  )
}

///|
test "law: workspace layer monotonicity holds for stage steps, roles, and nested workflows" {
  @expect.for_all(
    (case : WorkflowCase) => {
      let stage_overridable = case.pick(0, 2) == 0
      let step_overridable = case.pick(1, 2) == 0
      let try_remove_role = case.pick(2, 2) == 0
      let try_remove_wf = case.pick(3, 2) == 0
      let try_disable_step = case.pick(4, 2) == 0
      let role_po = @workflows.Role("product-owner")
      let role_sec = @workflows.Role("security-reviewer")
      let step_a = @workflows.DefinedStep(
        @workflows.StepId("review"),
        enabled=true,
        overridable=step_overridable,
        roles=[role_po],
      )
      let base_stage = @workflows.DefinedStage(
        wf_stage("work"),
        overridable=stage_overridable,
        stage_steps=[step_a],
        roles=[role_po],
        nested_workflows=[wf_name("openspec-sdlc-v1")],
      )
      let base_def = @workflows.Definition(
        wf_name("base-mono"),
        initial=wf_stage("work"),
        stages=[base_stage],
      )
      let step_change = @workflows.StageStepChange(
        @workflows.StepId("review"),
        enabled?=if try_disable_step { Some(false) } else { None },
        roles=[role_sec],
      )
      let stage_change = @workflows.StageChange(
        wf_stage("work"),
        stage_steps=[step_change],
        roles=[role_sec],
        remove_roles=if try_remove_role { [role_po] } else { [] },
        nested_workflows=[wf_name("lid-v1")],
        remove_workflows=if try_remove_wf {
          [wf_name("openspec-sdlc-v1")]
        } else {
          []
        },
      )
      let ws_change = @workflows.ChangePack(
        wf_name("ws-mono"),
        base=wf_name("base-mono"),
        stages=[stage_change],
      )
      let wf = @workflows.merge(
        workspace=@workflows.WorkspaceLayer(preset=wf_name("ws-mono"), packs=[
          @workflows.SourcedPack(Defines(base_def), wf_path("base.yaml")),
          @workflows.SourcedPack(Changes(ws_change), wf_path("ws.yaml")),
        ]),
      )
      guard wf.stage(wf_stage("work")) is Some(work) else {
        fail("expected work stage")
      }
      @expect.expect_all(s => {
        // Additive workspace changes always apply.
        s
        .expect(work.roles.contains(role_sec), label="added role")
        .to_equal(true)
        s
        .expect(
          work.nested_workflows.contains(wf_name("lid-v1")),
          label="added nested",
        )
        .to_equal(true)
        // Removals only succeed when overridable.
        s
        .expect(work.roles.contains(role_po), label="base role retained")
        .to_equal(!(try_remove_role && stage_overridable))
        s
        .expect(
          work.nested_workflows.contains(wf_name("openspec-sdlc-v1")),
          label="base nested retained",
        )
        .to_equal(!(try_remove_wf && stage_overridable))
        s
        .expect(work.stage_steps[0].enabled, label="base step enabled")
        .to_equal(!(try_disable_step && step_overridable))
      })
    },
    count=100,
    max_size=20,
    max_shrinks=50,
    seed=4109,
  )
}

///|
test "law: existing packs without new keys keep empty defaults and zero problems" {
  for
    preset in [
      "openspec-sdlc-v1", "regulated-bpmn-v1", "lightweight-rfc-v1", "lid-v1",
    ] {
    let wf = @workflows.merge(
      workspace=@workflows.WorkspaceLayer(preset=wf_name(preset)),
    )
    @expect.expect_all(s => {
      s.expect(wf.problems.length(), label="\{preset} problems").to_equal(0)
      s.expect(wf.children.length(), label="\{preset} children").to_equal(0)
      s.expect(wf.model_policy_yaml, label="\{preset} model").to_equal(None)
      for st in wf.stages {
        s
        .expect(st.stage_steps.length(), label="\{preset} \{st.id} steps")
        .to_equal(0)
        s
        .expect(st.roles.length(), label="\{preset} \{st.id} roles")
        .to_equal(0)
        s
        .expect(st.nested_workflows.length(), label="\{preset} \{st.id} nested")
        .to_equal(0)
      }
      for t in wf.transitions {
        s.expect(t.gate, label="\{preset} gate").to_equal(None)
      }
    })
  }
}
