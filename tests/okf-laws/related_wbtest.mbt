///|
/// Generation choices for a small linked bundle: up to six notes, an index and
/// links between them. Every bundle it renders is valid, and shrinking the
/// choices keeps it valid.
#derive(Debug)
priv struct LinkCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for LinkCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for LinkCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(c => { choices: c, })
}

///|
fn LinkCase::pick(self : LinkCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    (self.choices[i % self.choices.length()] % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
fn LinkCase::count(self : LinkCase) -> Int32 {
  2 + self.pick(0, 5)
}

///|
/// The link targets of note `i`: other notes, or a missing note.
fn LinkCase::targets(self : LinkCase, i : Int32) -> Array[String] {
  let n = self.count()
  Array::makei(self.pick(i * 7 + 1, 4), j => {
    let t = self.pick(i * 7 + 2 + j, n + 1)
    if t == n {
      "/missing.md"
    } else {
      "/n\{t}.md"
    }
  })
}

///|
fn LinkCase::knowledge(self : LinkCase) -> @okf.Knowledge {
  let n = self.count()
  let index_links = Array::makei(n, i => i)
    .filter(i => self.pick(i * 5 + 3, 2) == 0)
    .map(i => "* [N\{i}](/n\{i}.md)\n")
    .join("")
  let files = [("index.md", "---\nokf_version: \"0.3\"\n---\n" + index_links)]
  for i in 0..<n {
    let body = self.targets(i).map(t => "See [x](\{t}).\n").join("")
    files.push(("n\{i}.md", "---\ntype: Note\n---\n" + body))
  }
  @okf.discover(@okf.DocumentSet::of_texts(files)) catch {
    _ => panic()
  }
}

///|
fn LinkCase::start(self : LinkCase, k : @okf.Knowledge) -> Array[@okf.DocKey] {
  let label = k.bundles()[0].label()
  let path = @okf.BundlePath("/n\{self.pick(99, self.count())}.md") catch {
    _ => panic()
  }
  [{ bundle: label, path, }]
}

///|
fn subset(a : Array[@okf.DocKey], b : Array[@okf.DocKey]) -> Bool {
  a.iter().all(k => b.contains(k))
}

///|
fn depth(n : Int32) -> @okf.RelatedDepth {
  @okf.RelatedDepth(n) catch {
    _ => panic()
  }
}

///|
test "law: related documents contain the start and grow with depth" {
  @expect.for_all(
    (input : LinkCase) => {
      let k = input.knowledge()
      let g = @okf.Graph::build(k)
      let start = input.start(k)
      @expect.expect_all(s => {
        for
          pair in [
            (@okf.LinkDirection::Both, "both"),
            (Outgoing, "out"),
            (Incoming, "in"),
          ] {
          let (direction, name) = pair
          let one = g.related(start, depth(1), direction)
          let two = g.related(start, depth(2), direction)
          let five = g.related(start, depth(5), direction)
          s.expect(subset(start, one), label="start in \{name}").to_equal(true)
          s.expect(subset(one, two), label="1 in 2 \{name}").to_equal(true)
          s.expect(subset(two, five), label="2 in 5 \{name}").to_equal(true)
        }
      })
    },
    count=300,
    max_size=24,
    max_shrinks=200,
    seed=2101,
  )
}

///|
test "law: one direction is a subset of both directions" {
  @expect.for_all(
    (input : LinkCase) => {
      let k = input.knowledge()
      let g = @okf.Graph::build(k)
      let start = input.start(k)
      @expect.expect_all(s => {
        for n in [1, 3] {
          let both = g.related(start, depth(n), Both)
          s
          .expect(
            subset(g.related(start, depth(n), Outgoing), both),
            label="out \{n}",
          )
          .to_equal(true)
          s
          .expect(
            subset(g.related(start, depth(n), Incoming), both),
            label="in \{n}",
          )
          .to_equal(true)
        }
      })
    },
    count=300,
    max_size=24,
    max_shrinks=200,
    seed=2102,
  )
}

///|
test "law: related documents are sorted, unique and loaded" {
  @expect.for_all(
    (input : LinkCase) => {
      let k = input.knowledge()
      let g = @okf.Graph::build(k)
      let keys = g.related(input.start(k), depth(4), Both)
      let sorted = keys.copy()
      sorted.sort()
      @expect.expect_all(s => {
        s.expect(keys, label="sorted").to_equal(sorted)
        for i in 1..<keys.length() {
          s.expect(keys[i - 1] != keys[i], label="unique \{i}").to_equal(true)
        }
        for key in keys {
          s
          .expect(k.document(key) is Some(_), label=key.to_string())
          .to_equal(true)
        }
      })
    },
    count=300,
    max_size=24,
    max_shrinks=200,
    seed=2103,
  )
}
