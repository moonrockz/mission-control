// Laws of the index of the declared types (`resource/declared-types`).

///|
/// The choices for a small class graph. Each shrunk case is also a graph.
#derive(Debug)
priv struct ClassGraphCase {
  choices : ReadOnlyArray[UInt32]
}

///|
impl @quickcheck.Arbitrary for ClassGraphCase with fn arbitrary(size, state) {
  { choices: @quickcheck.Arbitrary::arbitrary(size, state), }
}

///|
impl @shrink.Shrink for ClassGraphCase with fn shrink(self) {
  @shrink.Shrink::shrink(self.choices).map(choices => { choices, })
}

///|
fn ClassGraphCase::pick(self : ClassGraphCase, i : Int32, n : Int32) -> Int32 {
  if self.choices.is_empty() {
    0
  } else {
    // Mix the position, so that a short list of choices gives different values.
    let at = self.choices[i % self.choices.length()] +
      (i * 7919).reinterpret_as_uint()
    (at % n.reinterpret_as_uint()).reinterpret_as_int()
  }
}

///|
let law_mc : String = "urn:mc:vocab#"

///|
/// The built-in classes of the laws with their parents.
let law_builtin_parents : Array[(String, Array[String])] = [
  ("Resource", []),
  ("Product", ["Resource"]),
  ("ProductSuite", ["Product"]),
  ("Component", ["Resource"]),
  ("Charter", ["Resource"]),
]

///|
let law_prefixes : String =
  #|@prefix mc: <urn:mc:vocab#> .
  #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
  #|@prefix t: <https://law.example/t#> .
  #|@prefix m: <https://law.example/m#> .
  #|

///|
fn law_builtins() -> @types.BuiltinVocabulary raise {
  let text = StringBuilder()
  text.write_string(law_prefixes)
  for entry in law_builtin_parents {
    text.write_string("mc:\{entry.0} a rdfs:Class .\n")
    for parent in entry.1 {
      text.write_string("mc:\{entry.0} rdfs:subClassOf mc:\{parent} .\n")
    }
  }
  @types.BuiltinVocabulary::of_dataset(@rdf.parse_turtle(text.to_string()), reserved_names=[
    "Product", "Product Suite", "Component", "Charter",
  ])
}

///|
/// One to three parents for each of the classes `0..<count`, as built-in names
/// (`mc:`) or numbers of classes (`t:`).
fn ClassGraphCase::parents(
  self : ClassGraphCase,
  count : Int32,
) -> Array[Array[String]] {
  Array::makei(count, i => {
    let n = 1 + self.pick(i * 5, 3)
    Array::makei(n, k => {
      let at = i * 5 + k + 1
      if self.pick(at, 3) == 0 {
        "mc:\{law_builtin_parents[self.pick(at + 31, law_builtin_parents.length())].0}"
      } else {
        "t:c\{self.pick(at + 57, count)}"
      }
    })
  })
}

///|
fn law_file(
  turtle : String,
  name : String,
  rank : @types.SourceRank,
) -> @types.ClassStatements raise {
  @types.ClassStatements::of_dataset(
    @rdf.parse_turtle(law_prefixes + turtle),
    rank~,
    file=name,
  )
}

///|
/// The Turtle statements of one class. Two classes can have the same label.
fn class_turtle(
  case : ClassGraphCase,
  i : Int32,
  parents : Array[String],
) -> String {
  "t:c\{i} rdfs:label \"Kind \{case.pick(i + 211, 9)}\" ; rdfs:subClassOf \{parents.join(" , ")} .\n"
}

///|
/// Each name that `start` reaches through one or more statements. This is the
/// definition, and it is slow: it walks the graph again for each class.
fn reachable(
  parents : Array[Array[String]],
  start : Int32,
) -> Map[String, Unit] {
  let found : Map[String, Unit] = Map([])
  let queue = parents[start].copy()
  while queue.pop() is Some(name) {
    if found.contains(name) {
      continue
    }
    found[name] = ()
    for i, list in parents {
      if name == "t:c\{i}" {
        queue.append(list)
      }
    }
    for entry in law_builtin_parents {
      if name == "mc:\{entry.0}" {
        queue.append(entry.1.map(p => "mc:\{p}"))
      }
    }
  }
  found
}

///|
/// The answer that the specification gives for one class.
fn expected_ancestor(parents : Array[Array[String]], i : Int32) -> String? {
  let own = reachable(parents, i)
  // A self reference is not a circle. A longer way back to a class is one.
  let in_circle = (c : Int32) => {
    parents[c].any(p => {
      p != "t:c\{c}" &&
      (match p.strip_prefix("t:c") {
        Some(_) => {
          let mut back = false
          for j in 0..<parents.length() {
            if p == "t:c\{j}" && reachable(parents, j).contains("t:c\{c}") {
              back = true
            }
          }
          back
        }
        None => false
      })
    })
  }
  if in_circle(i) {
    return None
  }
  for j in 0..<parents.length() {
    if own.contains("t:c\{j}") && in_circle(j) {
      return None
    }
  }
  let builtin = own.keys().filter(name => name.has_prefix("mc:")).collect()
  let above = (name : String) => {
    let out : Array[String] = []
    let queue = [name]
    while queue.pop() is Some(n) {
      for entry in law_builtin_parents {
        if n == "mc:\{entry.0}" {
          for p in entry.1 {
            out.push("mc:\{p}")
            queue.push("mc:\{p}")
          }
        }
      }
    }
    out
  }
  let nearest = builtin.filter(a => !builtin.any(b => above(b).contains(a)))
  match nearest {
    [only] => Some(only.replace(old="mc:", new=law_mc))
    _ => None
  }
}

///|
test "law: the ancestor of each class is the one of the definition" {
  let builtins = law_builtins()
  let seen : Map[String, Int32] = Map([])
  @expect.for_all(
    (case : ClassGraphCase) => {
      let count = 2 + case.pick(400, 9)
      let parents = case.parents(count)
      let text = StringBuilder()
      for i, list in parents {
        text.write_string(class_turtle(case, i, list))
      }
      let index = @types.TypeIndex(builtins~, files=[
        law_file(text.to_string(), "a.ttl", LocalDictionary),
      ])
      @expect.expect_all(s => {
        for i in 0..<count {
          let want = expected_ancestor(parents, i)
          seen[want.unwrap_or("none")] = seen.get_or_default(
              want.unwrap_or("none"),
              0,
            ) +
            1
          s
          .expect(
            index.resolve("https://law.example/t#c\{i}").map(t => t.ancestor()),
            label="class \{i} of \{@debug.to_string(parents)}",
          )
          .to_equal(want)
        }
      })
    },
    seed=26001,
    count=150,
    max_size=24,
    max_shrinks=60,
  )
  // The law says nothing when the generator makes only one kind of class.
  assert_true(seen.length() >= 4, msg=@debug.to_string(seen))
}

///|
test "law: the order of the files does not change an index" {
  let builtins = law_builtins()
  @expect.for_all(
    (case : ClassGraphCase) => {
      let count = 3 + case.pick(400, 8)
      let ranks : Array[@types.SourceRank] = [
        LocalDictionary,
        WorkspaceBundle,
        Mount,
      ]
      let files : Array[@types.ClassStatements] = []
      for i, list in case.parents(count) {
        files.push(
          law_file(
            class_turtle(case, i, list),
            "f\{i}.ttl",
            ranks[case.pick(i + 300, 3)],
          ),
        )
        // A second file can disagree about the same class.
        if case.pick(i + 500, 2) == 0 {
          files.push(
            law_file(
              class_turtle(case, (i + 1) % count, list),
              "g\{i}.ttl",
              ranks[case.pick(i + 600, 3)],
            ),
          )
        }
      }
      let turned : Array[@types.ClassStatements] = []
      let shift = case.pick(700, files.length())
      for i in 0..<files.length() {
        turned.push(files[(i + shift) % files.length()])
      }
      let a = @types.TypeIndex(builtins~, files~)
      @expect.expect_all(s => {
        s
        .expect(
          @types.TypeIndex(builtins~, files=turned).canonical_text(),
          label="turned",
        )
        .to_equal(a.canonical_text())
        s
        .expect(
          @types.TypeIndex(builtins~, files=files.rev()).canonical_text(),
          label="reversed",
        )
        .to_equal(a.canonical_text())
      })
    },
    seed=26002,
    count=120,
    max_size=24,
    max_shrinks=60,
  )
}

///|
test "law: a mount does not change the types that the workspace declares" {
  let builtins = law_builtins()
  @expect.for_all(
    (case : ClassGraphCase) => {
      let count = 2 + case.pick(400, 7)
      // A class that names only itself has no parent, so a mount can give it
      // one. This law is about classes that the workspace gives a parent.
      let parents = case
        .parents(count)
        .mapi((i, list) => {
          let others = list.filter(p => p != "t:c\{i}")
          if others.is_empty() {
            ["mc:Resource"]
          } else {
            others
          }
        })
      let workspace = StringBuilder()
      let mount = StringBuilder()
      for i, list in parents {
        workspace.write_string(class_turtle(case, i, list))
        // The mount declares the same classes, its own classes with the same
        // labels, and parents of the built-in classes.
        let other = parents[(i + 1) % count]
        mount.write_string(class_turtle(case, i, other))
        mount.write_string(
          "m:c\{i} rdfs:label \"Kind \{case.pick(i + 211, 9)}\" ; rdfs:subClassOf mc:Component .\n",
        )
        mount.write_string(
          "mc:\{law_builtin_parents[i % 5].0} rdfs:subClassOf \{other.join(" , ")} .\n",
        )
      }
      let own = law_file(workspace.to_string(), "local.ttl", LocalDictionary)
      let alone = @types.TypeIndex(builtins~, files=[own])
      let both = @types.TypeIndex(builtins~, files=[
        law_file(mount.to_string(), "m:terms.ttl", Mount),
        own,
      ])
      @expect.expect_all(s => {
        for i in 0..<count {
          let iri = "https://law.example/t#c\{i}"
          let label = "Kind \{case.pick(i + 211, 9)}"
          s.expect(both.resolve(iri), label=iri).to_equal(alone.resolve(iri))
          s.expect(both.resolve(label), label~).to_equal(alone.resolve(label))
        }
      })
    },
    seed=26003,
    count=120,
    max_size=24,
    max_shrinks=60,
  )
}

///|
test "law: a declared class never takes the name of a built-in type" {
  let builtins = law_builtins()
  let names = ["Product", "product suite", " COMPONENT ", "Charter"]
  @expect.for_all(
    (case : ClassGraphCase) => {
      let name = names[case.pick(0, names.length())]
      let parent = law_builtin_parents[case.pick(1, 5)].0
      let index = @types.TypeIndex(builtins~, files=[
        law_file(
          "t:x rdfs:label \"\{name}\" ; rdfs:subClassOf mc:\{parent} .",
          "a.ttl",
          LocalDictionary,
        ),
      ])
      @expect.expect_all(s => {
        for n in names {
          s.expect(index.resolve(n), label=n).to_equal(None)
        }
        s.expect(index.problems().length(), label="problems").to_equal(1)
      })
    },
    seed=26004,
    count=40,
    max_size=8,
    max_shrinks=20,
  )
}
