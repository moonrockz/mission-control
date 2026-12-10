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
/// The names of the tutorials of each chain.
fn chain_names(tutorials : Array[Tutorial]) -> Array[Array[String]] raise {
  chains(tutorials[:])
  .iter()
  .map(chain => chain.tutorials.iter().map(t => "\{t.name}").collect())
  .collect()
}

///|
/// The problems of the chains of a set of tutorials.
fn chain_problems(tutorials : Array[Tutorial]) -> Array[Problem] {
  try chains(tutorials[:]) catch {
    MarkupErrors(errors) => errors.iter().map(error => error.problem).collect()
  } noraise {
    _ => []
  }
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
    .to_equal([Loop("a.md, b.md"), Loop("b.md, a.md")])
    s.expect(chain_problems([lost])).to_equal([NoSuchTutorial("missing.md")])
  })
}

///|
test "an unknown comment of the suite is a markup error" {
  @expect.expect(problems(page("<!-- tutorial-run: after first.md -->\n"))).to_equal([
      (11, UnknownComment("<!-- tutorial-run: after first.md -->")),
    ],
  )
}
