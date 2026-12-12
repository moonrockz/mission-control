///|
impl @moonspec.World for SddWorld with fn configure(self, setup) {
  // Fixtures
  setup.given1("the fixture {string}", (name : String) => {
    self.fixture = Some(Fixture::load(name))
  })
  setup.given1("the root index of the fixture is:", (doc : @moonspec.DocString) => {
    self.fixture = Some(self.loaded().with_file("index.md", doc.content + "\n"))
  })

  // Discovery
  setup.when0("the server composes the sources of the fixture", () => {
    self.compose_sources([])
  })
  setup.when1(
    "the server composes the sources of the fixture with the declared bundle {string}",
    (path : String) => self.compose_sources([path]),
  )
  setup.then0("the fixture has no source", () => {
    guard self.sources is Some(sources) else { fail("compose sources first") }
    @expect.expect(sources).to_equal([])
  })
  setup.then1("the sources are:", (doc : @moonspec.DocString) => {
    guard self.sources is Some(sources) else { fail("compose sources first") }
    @expect.expect(sources).to_equal(lines_of(doc))
  })
  setup.then0("discovery reports no problem", () => {
    @expect.expect(self.source_problems).to_equal(0)
  })

  // Resource views and outlines
  setup.when1("the server makes the resource view of {string}", (path : String) => {
    self.make_view(path)
  })
  setup.then1("the sections are:", (doc : @moonspec.DocString) => {
    let sections = self
      .made_view()
      .outline()
      .all_parts()
      .iter()
      .filter_map(p => {
        match p.kind() {
          Section(level~) => Some("\{level} \{p.title().unwrap_or("")}")
          _ => None
        }
      })
      .collect()
    @expect.expect(sections).to_equal(lines_of(doc))
  })
  setup.then2("the outline has {int} parts of the kind {string}", (
    count : Int32,
    kind : String,
  ) => {
    let parts = self
      .made_view()
      .outline()
      .all_parts()
      .iter()
      .filter(p => kind_name(p.kind()) == kind)
      .count()
    @expect.expect(parts).to_equal(count)
  })
  setup.then0("the outline has no parts", () => {
    @expect.expect(self.made_view().outline().all_parts().length()).to_equal(0)
  })
  setup.then0("the view has no type", () => {
    @expect.expect(self.made_view().value_of(Whole, @view.FactKey::type_key())).to_equal(
      None,
    )
  })
  setup.then1("the view has the type {string}", (expected : String) => {
    @expect.expect(self.made_view().value_of(Whole, @view.FactKey::type_key())).to_equal(
      Some(expected),
    )
  })
  setup.then1("the view has no fact with the key {string}", (key : String) => {
    let keys = self
      .made_view()
      .facts()
      .iter()
      .filter(f => f.key().as_str() == key)
      .count()
    @expect.expect(keys).to_equal(0)
  })
  setup.then3(
    "the requirement part {string} has the fact {string} with the value {string}",
    (name : String, key : String, value : String) => {
      let view = self.made_view()
      let name_key = @view.FactKey("name")
      let mut found : String? = None
      for part in view.outline().all_parts() {
        if view.value_of(Part(part.key()), name_key) == Some(name) {
          found = view.value_of(Part(part.key()), @view.FactKey(key))
        }
      }
      @expect.expect(found).to_equal(Some(value))
    },
  )

  // EARS facts
  setup.when2(
    "the EARS classifier reads the sentence after {string} in {string}",
    (marker : String, path : String) => {
      self.classify(marker, path, whole_line=false)
    },
  )
  setup.when2(
    "the EARS classifier reads the whole line of {string} in {string}",
    (marker : String, path : String) => {
      self.classify(marker, path, whole_line=true)
    },
  )
  setup.then1("the EARS pattern is {string}", (expected : String) => {
    let patterns = values_of(self.ears_facts, "ears-pattern")
    @expect.expect_all(s => {
      s.expect(patterns.is_empty()).to_equal(false)
      s.expect(patterns.filter(p => p != expected)).to_equal([])
      s.expect(values_of(self.ears_facts, "ears-problem")).to_equal([])
    })
  })
  setup.then1("the EARS problem is {string} with no pattern", (
    expected : String,
  ) => {
    @expect.expect_all(s => {
      s.expect(values_of(self.ears_facts, "ears-problem")).to_equal([expected])
      s.expect(values_of(self.ears_facts, "ears-pattern")).to_equal([])
    })
  })

  // Links
  setup.when1("the suite builds the link graph of the bundle {string}", (
    root : String,
  ) => self.build_links(root))
  setup.then0("the graph has no broken link", () => {
    let links = self.built_links()
    let broken = links.graph
      .broken()
      .map(e => "\{links.path_of(e.from)} -> \{e.link.path_part()}")
    @expect.expect(broken).to_equal([])
  })
  setup.then0("the graph has no orphan", () => {
    let links = self.built_links()
    let orphans = links.graph
      .orphans(links.knowledge)
      .map(k => links.path_of(k))
    @expect.expect(orphans).to_equal([])
  })
  setup.then1("the orphans are:", (doc : @moonspec.DocString) => {
    let links = self.built_links()
    let orphans = links.graph
      .orphans(links.knowledge)
      .map(k => links.path_of(k))
    @expect.expect(sorted(orphans)).to_equal(sorted(lines_of(doc)))
  })
  setup.then1("the documents without a backlink are:", (
    doc : @moonspec.DocString,
  ) => {
    let links = self.built_links()
    let lonely = links.bundle
      .documents()
      .iter()
      .filter(d => {
        links.graph.backlinks(@okf.DocKey::of(links.bundle, d)).is_empty()
      })
      .map(d => bundle_path_text(d.path()))
      .collect()
    @expect.expect(sorted(lonely)).to_equal(sorted(lines_of(doc)))
  })
  setup.then2("{string} has a backlink from {string}", (
    target : String,
    from : String,
  ) => {
    let links = self.built_links()
    let from_key = links.key_of(from)
    let edges = links.graph
      .backlinks(links.key_of(target))
      .filter(e => e.from == from_key && !e.is_broken())
    @expect.expect(edges.is_empty()).to_equal(false)
  })

  // Profiles, findings and scores
  setup.when0(
    "the suite loads the fixture as one bundle at the workspace root with the profile gate of the server",
    () => self.load_root_bundle(),
  )
  setup.then0("the profile gate does not give the OpenSpec profile", () => {
    @expect.expect(self.loaded_root_bundle().uses_openspec).to_equal(false)
  })
  setup.then0("the profile gate gives the OpenSpec profile", () => {
    @expect.expect(self.loaded_root_bundle().uses_openspec).to_equal(true)
  })
  setup.then1("the document {string} has no type", (path : String) => {
    let bundle = self.loaded_root_bundle().bundle
    guard bundle.document(@okf.BundlePath(path)) is Some(d) else {
      fail("no document \{path}")
    }
    @expect.expect(d.metadata().text("type")).to_equal(None)
  })
  setup.then2("the document {string} has the type {string}", (
    path : String,
    expected : String,
  ) => {
    let bundle = self.loaded_root_bundle().bundle
    guard bundle.document(@okf.BundlePath(path)) is Some(d) else {
      fail("no document \{path}")
    }
    @expect.expect(d.metadata().text("type")).to_equal(Some(expected))
  })
  setup.when0("the server scores the OpenSpec documents of the fixture", () => {
    self.score()
  })
  setup.then0("no document has a finding with the severity error", () => {
    let errors = self.scored().doc_replies
      .iter()
      .filter(p => p.1.error_findings > 0)
      .map(p => p.0)
      .collect()
    @expect.expect(errors).to_equal([])
  })
  setup.then1("the scored documents are:", (doc : @moonspec.DocString) => {
    let scored = self.scored().doc_replies
      .iter()
      .filter(p => p.1.outcome is Scored(..))
      .map(p => p.0)
      .collect()
    @expect.expect(sorted(scored)).to_equal(sorted(lines_of(doc)))
  })
  setup.then1("the findings are:", (doc : @moonspec.DocString) => {
    let findings = []
    for pair in self.scored().doc_replies {
      for f in pair.1.findings {
        let severity = match f.severity {
          Error => "error"
          Warning => "warning"
          Info => "info"
        }
        findings.push("\{pair.0} \{f.rule} \{severity}")
      }
    }
    @expect.expect(sorted(findings)).to_equal(sorted(lines_of(doc)))
  })

  // OpenSpec and Superpowers projection
  setup.when0("the OpenSpec adapter projects the fixture", () => self.project())
  setup.when0("the Superpowers adapter projects the fixture", () => {
    self.project_superpowers()
  })
  setup.when0("the default adapters project the fixture", () => {
    self.project_default_adapters()
  })
  setup.then1("the projection has {int} items", (count : Int32) => {
    @expect.expect(self.projected().items().length()).to_equal(count)
  })
  setup.then0("the projection has no diagnostic", () => {
    let kinds = self
      .projected()
      .diagnostics()
      .iter()
      .map(d => @debug.to_string(d.kind()))
      .collect()
    @expect.expect(kinds).to_equal([])
  })
  setup.then3(
    "the item {string} has the stage {string} and the status {string}",
    (slug : String, stage : String, status : String) => {
      let item = self.item(slug)
      @expect.expect((item.stage().as_str(), status_name(item.status()))).to_equal(
        (stage, status),
      )
    },
  )
  setup.then3("the item {string} has {int} of {int} tasks done", (
    slug : String,
    done : Int32,
    total : Int32,
  ) => {
    let progress = self.item(slug).task_progress()
    @expect.expect((progress.completed(), progress.total())).to_equal(
      (done, total),
    )
  })
  setup.then2("the reading packet of {string} has the documents:", (
    slug : String,
    doc : @moonspec.DocString,
  ) => {
    let documents = self
      .item(slug)
      .packet()
      .documents()
      .iter()
      .map(d => "\{role_name(d.role())} \{d.path().as_str()}")
      .collect()
    @expect.expect(documents).to_equal(lines_of(doc))
  })
  setup.then3("the requirements of the document {string} of {string} are:", (
    path : String,
    slug : String,
    doc : @moonspec.DocString,
  ) => {
    let found = self
      .item(slug)
      .packet()
      .documents()
      .iter()
      .find_first(d => d.path().as_str() == path)
    guard found is Some(d) else { fail("no document \{path}") }
    let requirements = d
      .requirements()
      .iter()
      .map(r => {
        match r.change() {
          Some(change) => "\{@debug.to_string(change)} \{r.title().as_str()}"
          None => r.title().as_str()
        }
      })
      .collect()
    @expect.expect(requirements).to_equal(lines_of(doc))
  })
  setup.then2("the main specification {string} has the requirements:", (
    path : String,
    doc : @moonspec.DocString,
  ) => {
    let found = self
      .projected()
      .specs()
      .iter()
      .find_first(d => d.path().as_str() == path)
    guard found is Some(d) else { fail("no main specification \{path}") }
    let requirements = d
      .requirements()
      .iter()
      .map(r => r.title().as_str())
      .collect()
    @expect.expect_all(s => {
      s
      .expect(role_name(d.role()))
      .to_equal("Current requirements specification")
      s.expect(requirements).to_equal(lines_of(doc))
    })
  })
  setup.then1("the projection has {int} main specification", (count : Int32) => {
    @expect.expect(self.projected().specs().length()).to_equal(count)
  })
}
