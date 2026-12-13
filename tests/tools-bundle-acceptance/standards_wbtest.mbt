///|
priv struct StandardsWorld {
  mut operation : String
  results : Map[String, String]?
  pending : Array[String]
}

///|
impl @moonspec.World for StandardsWorld with fn configure(self, setup) {
  setup.given0("the team installed a diamond with two paths to governance", () => {
    ()
  })
  setup.given0("the publisher supplies packaged governance", () => ())
  setup.when1("the team tries {string}", (op : String) => {
    self.operation = op
    if self.results is None {
      self.pending.push(op)
    }
  })
  setup.then1("the result mentions {string}", (detail : String) => {
    if self.results is Some(results) {
      let actual = results[self.operation]
      @expect.expect(actual.contains(detail), label=actual).to_be_true()
    }
  })
  setup.then0("the previous lock and local files still work offline", () => {
    if self.results is Some(results) {
      @expect.expect(results[self.operation].has_suffix(" verified")).to_be_true()
    }
  })
}

///|
async fn write_graph(root : String, change : String) -> Unit {
  let sources : Array[Json] = []
  let gov = "team/governance@1.0.0"
  let top = "team/engineering@1.0.0"
  for name in ["governance", "dry", "architecture", "engineering"] {
    let directory = @extension.RepositoryPath("\{root}/\{name}")
    let id = "team/\{name}@1.0.0"
    let dependencies : Array[String] = match name {
      "governance" => if change == "cycle" { [top] } else { [] }
      "engineering" => ["team/dry@1.0.0", "team/architecture@1.0.0"]
      "dry" if change == "conflict" => ["team/governance@2.0.0"]
      _ => [gov]
    }
    let manifest : Json = {
      "format": 1,
      "id": ToJson::to_json(id),
      "requires": [],
      "dependencies": ToJson::to_json(dependencies),
      "exports": { "guide.md": "Documentation" },
    }
    write_text(root, name + "/standards.json", manifest.stringify())
    write_text(
      root,
      name + "/guide.md",
      if change == "republished" {
        "new"
      } else {
        "guide"
      },
    )
    let digest = @host.inspect_standards(directory).digest.text()
    if name == "dry" {
      match change {
        "no permission" => continue
        "unexpected" => write_text(root, "dry/run", "unlisted")
        "wrong pin" => write_text(root, "dry/guide.md", "changed")
        "missing" => @fs.remove("\{root}/dry/guide.md")
        "renamed" =>
          write_text(
            root,
            "dry/standards.json",
            manifest.stringify().replace(old="team/dry", new="team/other"),
          )
        "incompatible" =>
          write_text(
            root,
            "dry/standards.json",
            manifest.stringify().replace(old="[]", new="[\"future\"]"),
          )
        _ => ()
      }
    }
    sources.push({
      "id": ToJson::to_json(id),
      "directory": if change == "traversal" && name == "dry" {
        "../dry"
      } else {
        ToJson::to_json(name)
      },
      "sha256": ToJson::to_json(digest),
    })
  }
  let selection : Json = {
    "format": 1,
    "roots": [ToJson::to_json(top)],
    "sources": ToJson::to_json(sources),
  }
  write_text(root, "selection.json", selection.stringify())
}

///|
async fn try_graph(op : String) -> String {
  let base = @fs.tmpdir(prefix="standards")
  defer @fs.rmdir(base, recursive=true)
  let repo = @extension.RepositoryPath("\{base}/consumer")
  let origin = @extension.RepositoryPath("\{base}/publisher")
  write_text(repo.text(), ".mission-control/dictionary/local.ttl", "# local")
  write_graph(origin.text(), "")
  let first = @host.standards(repo, Install(Some(origin)))
  let edges = first.nodes
    .iter()
    .filter(n => n.dependencies().iter().any(d => d.name() == "team/governance"))
    .count()
  @expect.expect_all(e => {
    e.expect(first.nodes.length()).to_equal(4)
    e.expect(edges).to_equal(2)
  })
  let before = snapshot(repo.text())
  let result = if op == "offline" {
    @fs.rmdir(origin.text(), recursive=true)
    let repeated = @host.standards(repo, Install(Some(origin)))
    guard repeated.nodes.length() == 4 else { fail("offline graph changed") }
    "four releases"
  } else {
    write_graph(origin.text(), op)
    let message = try {
      ignore(@host.standards(repo, Update(origin)))
      ""
    } catch {
      err => "\{err}"
    }
    if op == "conflict" {
      @expect.expect(message.contains("team/dry@1.0.0"), label=message).to_be_true()
      @expect.expect(message.contains("team/architecture@1.0.0")).to_be_true()
    }
    message
  }
  ignore(@host.standards(repo, Check))
  let after = snapshot(repo.text())
  @expect.expect(before == after).to_be_true()
  result + " verified"
}

///|
async test "a failed update preserves the installed graph and local files" {
  let opts = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File(
      "tools-bundle-acceptance/features/standards.feature",
    ),
  ])
  let pending = []
  @moonspec.run_or_fail(
    () => StandardsWorld::{ operation: "", results: None, pending, },
    opts,
  )
  for channel in ["Npm", "Maven", "GitHub", "Zip", "TarGz"] {
    @expect.expect(pending.contains("package " + channel), label=channel).to_be_true()
  }
  let results = Map([])
  for op in pending {
    results[op] = if op.has_prefix("package ") {
      try_package(op[8:].to_owned())
    } else {
      try_graph(op)
    }
  }
  @moonspec.run_or_fail(
    () => StandardsWorld::{ operation: "", results: Some(results), pending, },
    opts,
  )
}
