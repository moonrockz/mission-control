///|
/// A workspace in a fake file system. The Data Dictionary reads it through the
/// same fake machine as the source acceptance tests.
priv struct DictionaryWorld {
  files : SourcesWorld
  mut dictionary : @app.WorkspaceDictionary?
}

///|
fn DictionaryWorld::DictionaryWorld() -> DictionaryWorld {
  { files: SourcesWorld::SourcesWorld(), dictionary: None, }
}

///|
fn DictionaryWorld::list(
  self : DictionaryWorld,
  raw_root : String,
) -> Unit raise {
  let root = @core.FolderPath::FolderPath(raw_root, Linux)
  let ws_id = @core.workspace_id_of(root)
  let machine = self.files.machine()
  let cfg = machine.answer_sync(
    @core.load_workspace_mounts(Some(ws_id), Some(root), self.files.host_env()),
  )
  let sources = machine.answer_sync(
    @core.compose_workspace_sources(
      ws_id,
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      cfg.mounts,
      cfg.source_problems(),
      plan=cfg.plan,
    ),
  )
  self.dictionary = Some(
    machine.answer_sync(
      @core.inspect_workspace_dictionary(ws_id, root, sources, {
        workspace: ws_id,
        items: [],
        specs: [],
        diagnostics: [],
      }),
    ),
  )
}

///|
fn DictionaryWorld::reply(
  self : DictionaryWorld,
) -> @app.WorkspaceDictionary raise {
  match self.dictionary {
    Some(dict) => dict
    None => fail("the dictionary was not listed")
  }
}

///|
fn DictionaryWorld::term(
  self : DictionaryWorld,
  label : String,
) -> @app.WireDictionaryConcept raise {
  match self.reply().concepts.iter().find_first(c => c.pref_label == label) {
    Some(concept) => concept
    None => fail("no term \{label}")
  }
}

///|
fn DictionaryWorld::graph_named(
  self : DictionaryWorld,
  name : String,
) -> @app.WireDictionaryGraph raise {
  match self.reply().graphs.iter().find_first(g => g.name == name) {
    Some(graph) => graph
    None => fail("no graph \{name}")
  }
}

///|
fn DictionaryWorld::labels_in(
  self : DictionaryWorld,
  graph : @app.WireDictionaryGraph,
) -> String raise {
  let labels = self.reply().concepts
    .iter()
    .filter(c => c.graph_id == graph.id)
    .map(c => c.pref_label)
    .collect()
  labels.sort_by((a, b) => a.lexical_compare(b))
  labels.join(", ")
}

///|
impl @moonspec.World for DictionaryWorld with fn configure(self, setup) {
  setup.given1("a workspace folder {string}", (path : String) => {
    self.files.folders[path] = true
  })
  setup.given1("folder {string} exists", (path : String) => {
    self.files.folders[path] = true
  })
  setup.given2("file {string} has text:", (
    path : String,
    doc : @moonspec.DocString,
  ) => self.files.files[path] = Found(doc.content))
  setup.given2("config file {string} has text:", (
    path : String,
    doc : @moonspec.DocString,
  ) => self.files.files[path] = Found(doc.content))
  setup.given2("file {string} declares okf_version {string}", (
    path : String,
    version : String,
  ) => {
    self.files.files[path] = Found(
      "---\nokf_version: \"\{version}\"\n---\n# Index\n",
    )
  })
  setup.given2("path {string} resolves via realpath to {string}", (
    path : String,
    target : String,
  ) => self.files.symlinks[path] = target)
  setup.when1("the dictionary is listed for workspace {string}", (
    raw_root : String,
  ) => self.list(raw_root))
  setup.then1("the dictionary has {int} graphs", (expected : Int32) => {
    let graphs = self.reply().graphs
    @expect.expect(graphs.iter().any(g => g.origin == Intrinsic)).to_equal(true)
    let workspace_graphs = graphs
      .iter()
      .filter(g => g.origin != Intrinsic)
      .count()
    @expect.expect(workspace_graphs).to_equal(expected)
  })
  setup.then2(
    "the dictionary graph with the term {string} has access {string}",
    (label : String, access : String) => {
      let term = self.term(label)
      @expect.expect(term.access.wire_name()).to_equal(access)
      let graph = self.reply().graphs
        .iter()
        .find_first(g => g.id == term.graph_id)
      @expect.expect(graph.map(g => g.access.wire_name())).to_equal(
        Some(access),
      )
    },
  )
  setup.then2("the dictionary graph named {string} has access {string}", (
    name : String,
    access : String,
  ) => {
    @expect.expect(self.graph_named(name).access.wire_name()).to_equal(access)
  })
  setup.then2("the dictionary graph named {string} has the terms {string}", (
    name : String,
    labels : String,
  ) => @expect.expect(self.labels_in(self.graph_named(name))).to_equal(labels))
  setup.then1("the term {string} has Turtle and JSON-LD renderings", (
    label : String,
  ) => {
    let term = self.term(label)
    @expect.expect(term.turtle.is_empty(), label="turtle").to_equal(false)
    @expect.expect(term.jsonld.is_empty(), label="jsonld").to_equal(false)
  })
  setup.then2("the term {string} has the IRI {string}", (
    label : String,
    iri : String,
  ) => {
    // A workspace term and an intrinsic class can have the same label.
    let found = self.reply().concepts
      .iter()
      .any(c => c.pref_label == label && c.iri == iri)
    @expect.expect(found, label="\{label} with IRI \{iri}").to_equal(true)
  })
  setup.then1("the dictionary has an entry with the IRI {string}", (
    iri : String,
  ) => {
    let found = self.reply().concepts.iter().any(c => c.iri == iri)
    @expect.expect(found, label="entry \{iri}").to_equal(true)
  })
  setup.then2("the term {string} is in {int} graphs", (
    label : String,
    expected : Int32,
  ) => {
    let count = self.reply().concepts
      .iter()
      .filter(c => c.pref_label == label)
      .count()
    @expect.expect(count).to_equal(expected)
  })
  setup.then2("the term {string} is in the graph named {string}", (
    label : String,
    name : String,
  ) => @expect.expect(self.term(label).graph_name).to_equal(name))
  setup.then2("the term {string} has kind {string}", (
    label : String,
    kind : String,
  ) => @expect.expect(self.term(label).kind.wire_name()).to_equal(kind))
  setup.then2("the term {string} has the source graph {string}", (
    label : String,
    graph : String,
  ) => @expect.expect(self.term(label).source_graph).to_equal(Some(graph)))
  setup.then1("the term {string} has no source graph", (label : String) => {
    @expect.expect(self.term(label).source_graph).to_equal(None)
  })
  setup.then1("the dictionary has no term {string}", (label : String) => {
    let found = self.reply().concepts.iter().any(c => c.pref_label == label)
    @expect.expect(found, label="term \{label}").to_equal(false)
  })
  setup.then1("the dictionary problems include {string}", (text : String) => {
    let found = self.reply().problems.iter().any(p => p.contains(text))
    @expect.expect(found, label="problem naming \{text}").to_equal(true)
  })
}

///|
async test "acceptance: Data Dictionary from knowledge bundles" {
  @moonspec.run_or_fail(
    () => DictionaryWorld::DictionaryWorld(),
    @moonspec.RunOptions::RunOptions([
      @moonspec.FeatureSource::File(
        "workspace-acceptance/features/data_dictionary_bundles.feature",
      ),
    ]),
  )
}
