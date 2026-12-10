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
/// A chain that cannot run: its last tutorial, and the markup error of the chain.
#derive(Eq, Debug)
pub struct ChainFailure {
  last : TutorialName
  error : MarkupError
}

///|
/// The chains of a set of tutorials: the chains that can run, and the chains with a markup
/// error. A fault of one chain does not stop the other chains.
#derive(Eq, Debug)
pub struct Chains {
  chains : ReadOnlyArray[Chain]
  failures : ReadOnlyArray[ChainFailure]
}

///|
/// The tutorials of the chain that ends with `tutorial`, from the first to the last, or the
/// markup error of the chain.
fn walk(
  tutorial : Tutorial,
  by_name : Map[TutorialName, Tutorial],
  broken : ArrayView[TutorialName],
) -> Result[Array[Tutorial], MarkupError] {
  let order = [tutorial]
  let seen = [tutorial.name]
  let mut current = tutorial
  while current.continues is Some(next) {
    if seen.contains(next) {
      return Err({
        file: tutorial.name,
        line: tutorial.comment_line,
        problem: Loop(seen.map(name => "\{name}").join(", ")),
      })
    }
    guard by_name.get(next) is Some(other) else {
      let problem = if broken.contains(next) {
        BrokenTutorial("\{next}")
      } else {
        NoSuchTutorial("\{next}")
      }
      return Err({ file: current.name, line: current.comment_line, problem, })
    }
    order.push(other)
    seen.push(next)
    current = other
  }
  order.rev_in_place()
  Ok(order)
}

///|
/// The order of two names as in a dictionary: by the first character that is different.
/// `String::compare` puts a shorter text first.
fn in_order(a : TutorialName, b : TutorialName) -> Int32 {
  let x = "\{a}".to_array()
  let y = "\{b}".to_array()
  let n = if x.length() < y.length() { x.length() } else { y.length() }
  for i in 0..<n {
    if x[i] != y[i] {
      return x[i].compare(y[i])
    }
  }
  x.length().compare(y.length())
}

///|
/// The names of `tutorial` and of each tutorial that it continues, up to a missing tutorial
/// or a tutorial that comes again.
fn reached(
  tutorial : Tutorial,
  by_name : Map[TutorialName, Tutorial],
) -> Array[TutorialName] {
  let names = [tutorial.name]
  let mut current = tutorial
  while current.continues is Some(next) &&
        !names.contains(next) &&
        by_name.get(next) is Some(other) {
    names.push(next)
    current = other
  }
  names
}

///|
/// The chains of a set of tutorials, in the order of the name of their first tutorial. A
/// tutorial that another tutorial continues runs only in the chain of that tutorial. A
/// tutorial that continues a missing tutorial, a tutorial of `broken` (a page with a markup
/// error), or a loop, is a markup error of its chain. A loop with no other tutorial after it
/// gives a failure for each tutorial of the loop.
pub fn chains(
  tutorials : ArrayView[Tutorial],
  broken~ : ArrayView[TutorialName] = [][:],
) -> Chains {
  let by_name : Map[TutorialName, Tutorial] = Map([])
  for tutorial in tutorials {
    by_name[tutorial.name] = tutorial
  }
  let continued = tutorials.iter().filter_map(t => t.continues).collect()
  let out = []
  let failures = []
  let in_chain : Array[TutorialName] = []
  for tutorial in tutorials {
    guard !continued.contains(tutorial.name) else { continue }
    in_chain.append(reached(tutorial, by_name))
    match walk(tutorial, by_name, broken) {
      Ok(order) => out.push({ tutorials: ReadOnlyArray::from_array(order[:]), })
      Err(error) => failures.push({ last: tutorial.name, error, })
    }
  }
  // A tutorial of a loop that no other tutorial continues is not the end of a chain.
  for tutorial in tutorials {
    guard !in_chain.contains(tutorial.name) else { continue }
    if walk(tutorial, by_name, broken) is Err(error) {
      failures.push({ last: tutorial.name, error, })
    }
  }
  out.sort_by((a, b) => in_order(a.tutorials[0].name, b.tutorials[0].name))
  failures.sort_by((a, b) => in_order(a.last, b.last))
  {
    chains: ReadOnlyArray::from_array(out[:]),
    failures: ReadOnlyArray::from_array(failures[:]),
  }
}
