///|
/// The state of one scenario.
priv struct Place {
  suite : Suite
  /// Variables that the scenario adds to the environment of the suite.
  variables : Map[String, String]
  mut above : Above
  mut run : RunReport?
}

///|
fn Place::Place(suite : Suite) -> Place {
  { suite, variables: Map([]), above: Nothing, run: None, }
}

///|
/// The report of the run of the scenario.
fn Place::report(self : Place) -> RunReport raise {
  guard self.run is Some(report) else { fail("the suite did not run") }
  report
}

///|
/// The report of the chain whose last tutorial has a name.
fn Place::chain(self : Place, name : String) -> ChainReport raise {
  let report = self.report()
  if report.before is Some(text) {
    fail("the run failed before the first chain:\n\{text}")
  }
  guard report.chains
    .iter()
    .find_first(chain => chain.names.last() == Some(name))
    is Some(chain) else {
    fail(
      "no chain ends with \{name}; the chains are \{report.chains.map(chain => chain.names.join(", ")).join("; ")}",
    )
  }
  chain
}

///|
/// The names of the tutorials of a text such as `first.md, second.md`.
fn names(text : String) -> Array[String] {
  text
  .split(",")
  .map(name => name.trim().to_owned())
  .filter(name => !name.is_empty())
  .collect()
}

///|
fn configure_steps(world : TutorialWorld, setup : @moonspec.Setup) -> Unit {
  setup.given1("the environment of the suite has the variable {string}", (
    text : String,
  ) => {
    world.step(place => {
      guard text.split_once("=") is Some((name, value)) else {
        fail("a variable has the form NAME=value")
      }
      place.variables[name.to_owned()] = value.to_owned()
    })
  })
  setup.given0(
    "the folder above the folders of the chains has a file mission-control.toml that uses a rule pack",
    () => world.step(place => place.above = ConfigFile),
  )
  setup.given1("the temporary folder of the suite is below a folder {string}", (
    name : String,
  ) => world.step(place => place.above = DotFolder(name)))
  setup.when1("the suite runs the tutorials of the fixture folder {string}", (
    folder : String,
  ) => {
    world.step(place => {
      let source = place.suite.fixtures(folder)
      place.run = Some(
        run_tutorials(place.suite, source, place.variables, place.above, None),
      )
    })
  })
  setup.when1("the suite runs the chain of {string}", (name : String) => {
    world.step(place => {
      let source = place.suite.tutorials()
      let report = run_tutorials(
        place.suite,
        source,
        place.variables,
        place.above,
        Some(name),
      )
      place.run = Some(report)
    })
  })
  setup.then1("the run fails before the first chain with {string}", (
    text : String,
  ) => {
    world.step(place => {
      guard place.report().before is Some(failure) else {
        fail("the run did not fail before the first chain")
      }
      @expect.expect(failure).to_contain(text)
    })
  })
  setup.then1("the run has {int} chains", (count : Int32) => {
    world.step(place => {
      @expect.expect(place.report().chains.length()).to_equal(count)
    })
  })
  setup.then1("the chain {string} passes", (name : String) => {
    world.step(place => place.chain(name).check())
  })
  setup.then2("the chain {string} fails with {string}", (
    name : String,
    text : String,
  ) => {
    world.step(place => {
      guard place.chain(name).failure is Some(failure) else {
        fail("the chain \{name} passed")
      }
      @expect.expect(failure).to_contain(text)
    })
  })
  setup.then1("the chain {string} runs no command", (name : String) => {
    world.step(place => @expect.expect(place.chain(name).commands).to_equal(0))
  })
  setup.then2("the chain {string} runs the tutorials {string}", (
    name : String,
    text : String,
  ) => {
    world.step(place => {
      @expect.expect(place.chain(name).ran).to_equal(names(text))
    })
  })
  setup.then2("the folder of the chain {string} has {string}", (
    name : String,
    path : String,
  ) => {
    world.step(place => {
      @expect.expect(place.chain(name).entries).to_contain_element(path)
    })
  })
  setup.then1(
    "each chain of the tutorials has a scenario in the feature {string}",
    (feature : String) => {
      world.step(place => place.suite.check_scenarios(feature))
    },
  )
}
