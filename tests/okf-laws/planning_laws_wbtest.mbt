// Property-based laws for `moonrockz/mission-control-knowledge/planning`
// (`add-planning-concepts`, task 1.5).

///|
/// The choices of one case. Each shrunk case is also a valid case.
#derive(Debug)
priv struct PlanningCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for PlanningCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for PlanningCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
/// Gives the choices of a case one after the other.
priv struct PlanningDice {
  choices : ReadOnlyArray[UInt32]
  mut next : Int32
}

///|
fn PlanningCase::dice(self : PlanningCase) -> PlanningDice {
  { choices: self.choices, next: 0, }
}

///|
fn PlanningDice::below(self : PlanningDice, n : Int32) -> Int32 {
  let at = self.next
  self.next += 1
  if self.choices.is_empty() {
    return 0
  }
  // Mix the position, so that a short list of choices gives different values.
  let choice = self.choices[at % self.choices.length()] +
    (at * 7919).reinterpret_as_uint()
  (choice % n.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn[T] PlanningDice::pick(self : PlanningDice, items : ArrayView[T]) -> T {
  items[self.below(items.length())]
}

///|
/// A generated set of planning documents in one bundle.
fn planning_files(dice : PlanningDice) -> Array[(String, String)] {
  let files : Array[(String, String)] = [
    ("kb/index.md", "---\nokf_version: \"0.3\"\ntitle: Plans\n---\n"),
  ]
  let ids = ["alpha", "beta", "gamma", "_bad", ""]
  let links = [
    "/m0.md", "/m1.md", "/m2.md", "/s0.md", "/s1.md", "/r0.md", "/none.md", "",
  ]
  for i in 0..<3 {
    let body = if dice.below(2) == 0 {
      "## Conditions\n\n- It works.\n"
    } else {
      ""
    }
    let archived = if dice.below(4) == 0 { "archived: true\n" } else { "" }
    let owner = if dice.below(2) == 0 { "owner: Team\n" } else { "" }
    let target = dice.pick(["", "target: 2027-01\n", "target: soon\n"])
    files.push(
      (
        "kb/m\{i}.md",
        "---\ntype: Milestone\ntitle: M\{i}\nid: \"\{dice.pick(ids)}\"\nworkstream: \"\{dice.pick(links)}\"\n\{owner}\{target}\{archived}---\n\n\{body}",
      ),
    )
  }
  for i in 0..<2 {
    files.push(
      (
        "kb/s\{i}.md",
        "---\ntype: Workstream\ntitle: S\{i}\nid: \"\{dice.pick(ids)}\"\n---\n",
      ),
    )
  }
  let entries = StringBuilder()
  for _ in 0..<dice.below(6) {
    entries.write_string("\n  - milestone: \"\{dice.pick(links)}\"")
  }
  files.push(
    (
      "kb/r0.md",
      "---\ntype: Roadmap\ntitle: R0\nmilestones:\{entries.to_string()}\n---\n",
    ),
  )
  files
}

///|
fn planning_findings(files : Array[(String, String)]) -> Array[String] raise {
  let profile : &@knowledge.Profile = @planning.PlanningProfile()
  let knowledge = @knowledge.discover(@okf.DocumentSet::of_texts(files), profiles=[
    profile,
  ])
  @knowledge.validate(
    knowledge,
    [],
    @okf.FixedClock(@okf.Instant::of_millis(0L)),
    profiles=[profile],
  )
  .findings()
  .iter()
  .map(f => {
    "\{f.rule} \{@debug.to_string(f.subject)} \{@debug.to_string(f.line)} \{f.message}"
  })
  .collect()
}

///|
test "law: the order of the files does not change the planning findings" {
  @expect.for_all((choices : PlanningCase) => {
    let dice = choices.dice()
    let files = planning_files(dice)
    let expected = planning_findings(files)
    let shuffled = files.copy()
    for i = shuffled.length() - 1; i > 0; i = i - 1 {
      shuffled.swap(i, dice.below(i + 1))
    }
    @expect.expect(planning_findings(shuffled)).to_equal(expected)
  })
}

///|
test "law: a roadmap has the entries of its document in their order" {
  @expect.for_all((choices : PlanningCase) => {
    let dice = choices.dice()
    let words = ["high", "Medium", "low", "committed", "a guess"]
    let written : Array[(String, String?)] = []
    let text = StringBuilder()
    for i in 0..<dice.below(9) {
      // The date in the name is not in the order of the list.
      let target = "/2027-0\{dice.below(9) + 1}-\{i}.md"
      if dice.below(3) == 0 {
        text.write_string("\n  - \{target}")
        written.push((target, None))
      } else {
        let word = dice.pick(words)
        text.write_string("\n  - milestone: \{target}\n    confidence: \{word}")
        written.push((target, Some(word)))
      }
    }
    let set = @okf.DocumentSet::of_texts([
      ("kb/index.md", "---\nokf_version: \"0.3\"\n---\n"),
      ("kb/r.md", "---\ntype: Roadmap\nmilestones:\{text.to_string()}\n---\n"),
    ])
    let knowledge = @knowledge.discover(set)
    guard knowledge.document_at(@okf.StorePath("kb/r.md")) is Some((_, doc)) else {
      fail("no roadmap")
    }
    let read = @planning.Roadmap::of_document(doc).entries
      .iter()
      .map(entry => (entry.target, entry.confidence.map(c => c.label())))
      .collect()
    // The three known words have one form, and each other word stays.
    let expected = written.map(pair => {
      (
        pair.0,
        pair.1.map(word => if word == "Medium" { "medium" } else { word }),
      )
    })
    @expect.expect(read).to_equal(expected)
  })
}

///|
test "law: the targets are past in the order of the days" {
  @expect.for_all((choices : PlanningCase) => {
    let dice = choices.dice()
    let two = (n : Int32) => if n < 10 { "0\{n}" } else { "\{n}" }
    let month = "20\{two(20 + dice.below(30))}-\{two(dice.below(12) + 1)}"
    let day = "\{month}-\{two(dice.below(28) + 1)}"
    let today = "20\{two(20 + dice.below(30))}-\{two(dice.below(12) + 1)}-\{two(dice.below(28) + 1)}"
    let is_before = (text : String) => {
      @planning.TargetDate::parse(text).map(date => date.is_before(today))
    }
    // A day is past when it is before today. Its month is past only when the
    // day is past also.
    @expect.expect(is_before(day)).to_equal(
      Some(day.lexical_compare(today) < 0),
    )
    if is_before(month) is Some(true) {
      @expect.expect(is_before(day)).to_equal(Some(true))
    }
    @expect.expect(today.has_prefix(month) && is_before(month) is Some(true)).to_equal(
      false,
    )
  })
}

///|
test "law: a change of the mapping keeps each other line of the document" {
  @expect.for_all((choices : PlanningCase) => {
    let dice = choices.dice()
    let ending = dice.pick(["\n", "\r\n"])
    let known = [
      "https://github.com/a/b/milestone/1", "https://github.com/a/b/milestone/2",
      "https://tracker.example/versions/3",
    ]
    let others = [
      "title: \"A: b\"",
      "# a comment",
      "x-own:   [ 1,2 ]",
      "owner: Team # us",
      "tags:\{ending}  - plan",
      "",
    ]
    let lines : Array[String] = ["type: Milestone"]
    let before = dice.below(others.length() + 1)
    lines.append(others[:before])
    let has_field = dice.below(3) > 0
    let written : Array[String] = []
    if has_field {
      for url in known {
        if dice.below(2) == 0 {
          written.push(url)
        }
      }
      if dice.below(2) == 0 {
        lines.push("maps_to: [\{written.join(", ")}]")
      } else {
        lines.push("maps_to:")
        lines.append(written.map(url => "  - \{url}"))
      }
    }
    lines.append(others[before:])
    let bom = dice.pick(["", "\u{feff}"])
    let body = dice.pick(["", "text", "---\nmaps_to: x\n"])
    let text = "\{bom}---\{ending}\{lines.join(ending)}\{ending}---\{ending}\{body}"
    let pick = () => {
      @planning.MappedAddress::parse(dice.pick(known[:])).unwrap()
    }
    let add = pick()
    let remove = pick()
    let edit = @planning.edit_mapping(text, add=[add], remove=[remove])
    // What is not the field is equal, in the same order.
    let rest = (text : String, field : ReadOnlyArray[String]) => {
      let all = text.split(ending).map(part => part.to_owned()).to_array()
      match field {
        [] => all
        _ => {
          guard all.search_by(line => line == field[0]) is Some(at) else {
            fail("the field is not in the text")
          }
          all[:at].to_owned() + all[at + field.length():].to_owned()
        }
      }
    }
    @expect.expect(rest(edit.text, edit.after)).to_equal(
      rest(text, edit.before),
    )
    // The same change again gives the same entries.
    let again = @planning.edit_mapping(edit.text, add=[add])
    @expect.expect(again.is_changed()).to_equal(false)
    @expect.expect(edit.text.contains(add.to_string())).to_equal(true)
  })
}
