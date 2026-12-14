///|
fn OkfWorld::pack(self : OkfWorld, path : String) -> @packs.PackLoad raise {
  match self.packs.iter().find_first(p => origin_of(p) == path) {
    Some(p) => p
    None => fail("no rule pack \{path}")
  }
}

///|
fn origin_of(load : @packs.PackLoad) -> String {
  match load {
    Loaded(pack) => pack.origin().to_string()
    Invalid(origin, _) => origin.to_string()
  }
}

///|
fn OkfWorld::loaded_pack(
  self : OkfWorld,
  path : String,
) -> @packs.RulePack raise {
  match self.pack(path) {
    Loaded(pack) => pack
    Invalid(_, PackError(line~, problem~)) =>
      fail(
        "the rule pack \{path} is invalid on line \{line}: \{problem.message()}",
      )
  }
}

///|
fn configure_rule_packs(world : OkfWorld, setup : @moonspec.Setup) -> Unit {
  setup.given2("the rule pack {string}:", (
    path : String,
    doc : @moonspec.DocString,
  ) => {
    world.packs.push(
      @packs.PackLoad::read(@packs.PackOrigin(path), doc.content),
    )
  })
  setup.then3("the rule pack {string} has {int} rules and {int} test cases", (
    path : String,
    rules : Int32,
    tests : Int32,
  ) => {
    let pack = world.loaded_pack(path)
    @expect.expect((pack.rules().length(), pack.tests().length())).to_equal(
      (rules, tests),
    )
  })
  setup.then3(
    "the rule pack {string} is refused on line {int} because {string}",
    (path : String, line : Int32, message : String) => {
      match world.pack(path) {
        Loaded(_) => fail("the rule pack \{path} parsed")
        Invalid(_, PackError(line=actual, problem~)) =>
          @expect.expect((actual, problem.message())).to_equal((line, message))
      }
    },
  )
  setup.when1("the knowledge at {string} is validated with the rule packs", (
    root : String,
  ) => {
    let root = @okf.StoreDir(root)
    let profiles = world.profiles + world.packs.map(p => p.profile())
    let knowledge = @okf.Knowledge(
      [
        @knowledge.load_bundle(
          world.set(),
          root~,
          options=world.options,
          profiles~,
        ),
      ],
      options=world.options,
    )
    world.knowledge = Some(knowledge)
    world.report = Some(
      @knowledge.validate(
        knowledge,
        [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
        world.clock,
        profiles~,
      ),
    )
  })
  setup.then2("the findings of the rule {string} are {string}", (
    rule : String,
    list : String,
  ) => {
    let actual = world
      .validated()
      .findings()
      .iter()
      .filter(f => f.rule.to_string() == rule)
      .map(f => f.subject.path_text().unwrap_or(""))
      .collect()
    @expect.expect(actual).to_equal(items(list))
  })
  setup.then2("the test case {int} of the rule pack {string} passes", (
    index : Int32,
    path : String,
  ) => {
    let pack = world.loaded_pack(path)
    let outcome = pack.tests()[index - 1].compare(
      pack,
      world.validated().findings().iter().collect(),
    )
    @expect.expect(outcome.passed()).to_equal(true)
  })
  setup.then3("the test case {int} of the rule pack {string} misses {string}", (
    index : Int32,
    path : String,
    list : String,
  ) => {
    let pack = world.loaded_pack(path)
    let outcome = pack.tests()[index - 1].compare(
      pack,
      world.validated().findings().iter().collect(),
    )
    @expect.expect(
      outcome.missing.iter().map(e => e.path.to_string()).collect(),
    ).to_equal(items(list))
  })
}
