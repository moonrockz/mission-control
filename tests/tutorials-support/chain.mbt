///|
/// Tutorials that the suite runs in one folder, in order. Each tutorial after the first
/// continues the one before it (MARK-5).
#derive(Eq, Debug)
pub struct Chain {
  tutorials : ReadOnlyArray[Tutorial]
}

///|
/// The last tutorial of the chain, which names the chain.
pub fn Chain::last(self : Chain) -> Tutorial {
  self.tutorials[self.tutorials.length() - 1]
}

///|
/// The chains of a set of tutorials, in the order of the name of their first tutorial. A
/// tutorial that another tutorial continues runs only in the chain of that tutorial. A
/// tutorial that continues a missing tutorial, and a loop, are markup errors.
pub fn chains(
  tutorials : ArrayView[Tutorial],
) -> ReadOnlyArray[Chain] raise MarkupErrors {
  let by_name : Map[TutorialName, Tutorial] = Map([])
  for tutorial in tutorials {
    by_name[tutorial.name] = tutorial
  }
  let errors = []
  let continued : Array[TutorialName] = []
  for tutorial in tutorials {
    let seen = [tutorial.name]
    let mut current = tutorial
    while current.continues is Some(next) {
      if seen.contains(next) {
        errors.push({
          file: tutorial.name,
          line: tutorial.comment_line,
          problem: Loop(seen.map(name => "\{name}").join(", ")),
        })
        break
      }
      guard by_name.get(next) is Some(other) else {
        errors.push({
          file: current.name,
          line: current.comment_line,
          problem: NoSuchTutorial("\{next}"),
        })
        break
      }
      continued.push(next)
      seen.push(next)
      current = other
    }
  }
  guard errors.is_empty() else {
    // One loop or one missing tutorial gives one error for each tutorial that leads to it.
    let unique = []
    for error in errors {
      if !unique.contains(error) {
        unique.push(error)
      }
    }
    raise MarkupErrors(ReadOnlyArray::from_array(unique[:]))
  }
  let out = []
  for tutorial in tutorials {
    guard !continued.contains(tutorial.name) else { continue }
    let order = [tutorial]
    let mut current = tutorial
    while current.continues is Some(next) && by_name.get(next) is Some(other) {
      order.push(other)
      current = other
    }
    order.rev_in_place()
    out.push({ tutorials: ReadOnlyArray::from_array(order[:]), })
  }
  out.sort_by((a, b) => {
    "\{a.tutorials[0].name}".compare("\{b.tutorials[0].name}")
  })
  ReadOnlyArray::from_array(out[:])
}
