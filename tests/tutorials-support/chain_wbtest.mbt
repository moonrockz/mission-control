///|
/// A tutorial with a name, which can continue another tutorial.
fn tutorial(name : String, continues? : String) -> Tutorial raise {
  let comment = match continues {
    Some(other) => "<!-- tutorial-run: continues \{other} -->\n\n"
    None => ""
  }
  Tutorial::parse(
    TutorialName(name),
    page(comment + fence("shell", ["mission-control version"])),
  )
}

///|
/// The names of the tutorials of each chain that can run.
fn chain_names(
  tutorials : Array[Tutorial],
  broken~ : Array[String] = [],
) -> Array[Array[String]] raise {
  let broken = broken.map(name => TutorialName(name))
  chains(tutorials[:], broken=broken[:]).chains
  .iter()
  .map(chain => chain.tutorials.iter().map(t => "\{t.name}").collect())
  .collect()
}

///|
/// The last tutorial and the problem of each chain that cannot run.
fn chain_problems(
  tutorials : Array[Tutorial],
  broken~ : Array[String] = [],
) -> Array[(String, Problem)] raise {
  let broken = broken.map(name => TutorialName(name))
  chains(tutorials[:], broken=broken[:]).failures
  .iter()
  .map(failure => ("\{failure.last}", failure.error.problem))
  .collect()
}

///|
test "a tutorial that continues another one runs after it in one chain" {
  let first = tutorial("first.md")
  let second = tutorial("second.md", continues="first.md")
  let alone = tutorial("alone.md")
  @expect.expect_all(s => {
    s.expect(second.continues).to_equal(Some(TutorialName("first.md")))
    s
    .expect(chain_names([second, alone, first]))
    .to_equal([["alone.md"], ["first.md", "second.md"]])
  })
}

///|
test "a loop and a missing tutorial are markup errors" {
  let a = tutorial("a.md", continues="b.md")
  let b = tutorial("b.md", continues="a.md")
  let lost = tutorial("lost.md", continues="missing.md")
  @expect.expect_all(s => {
    s
    .expect(chain_problems([a, b]))
    .to_equal([("a.md", Loop("a.md, b.md")), ("b.md", Loop("b.md, a.md"))])
    s
    .expect(chain_problems([lost]))
    .to_equal([("lost.md", NoSuchTutorial("missing.md"))])
  })
}

///|
test "a broken chain does not stop the other chains" {
  let alone = tutorial("alone.md")
  let lost = tutorial("lost.md", continues="missing.md")
  let after = tutorial("after.md", continues="lost.md")
  let next = tutorial("next.md", continues="broken.md")
  @expect.expect_all(s => {
    s
    .expect(chain_names([alone, lost, after, next], broken=["broken.md"]))
    .to_equal([["alone.md"]])
    s
    .expect(chain_problems([alone, lost, after, next], broken=["broken.md"]))
    .to_equal([
      ("after.md", NoSuchTutorial("missing.md")),
      ("next.md", BrokenTutorial("broken.md")),
    ])
  })
}

///|
test "an unknown comment of the suite is a markup error" {
  @expect.expect(problems(page("<!-- tutorial-run: after first.md -->\n"))).to_equal([
      (11, UnknownComment("<!-- tutorial-run: after first.md -->")),
    ],
  )
}
