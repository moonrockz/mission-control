// The scenarios of `okf/product` for the types that a workspace declares.

///|
/// One declared subtype for each built-in product type: the built-in name, the
/// label of the subtype and the class of the built-in type.
let subtypes : Array[(String, String, String)] = [
  ("Product Suite", "Enterprise Suite", "ProductSuite"),
  ("Product", "Desktop App", "Product"),
  ("Component", "Data Pipeline", "Component"),
  ("Charter", "Mandate", "Charter"),
  ("Requirements", "Regulation", "RequirementsDocument"),
  ("Capability", "Regulated Capability", "Capability"),
]

///|
fn type_index() -> @types.TypeIndex raise {
  let prefixes =
    #|@prefix mc: <urn:mc:vocab#> .
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix acme: <https://acme.example/terms#> .
    #|
  let builtins = @types.BuiltinVocabulary::of_dataset(
    @rdf.parse_turtle(
      prefixes +
      (
        #|mc:Resource a rdfs:Class .
        #|mc:Product rdfs:subClassOf mc:Resource .
        #|mc:ProductSuite rdfs:subClassOf mc:Product .
        #|mc:Component rdfs:subClassOf mc:Resource .
        #|mc:Charter rdfs:subClassOf mc:Resource .
        #|mc:RequirementsDocument rdfs:subClassOf mc:Resource .
        #|mc:Capability rdfs:subClassOf mc:Resource .
        #|mc:Team a rdfs:Class .
      ),
    ),
    reserved_names=@product.ProductDocType::names()[:],
  )
  let declared = StringBuilder()
  declared.write_string(prefixes)
  for i, entry in subtypes {
    declared.write_string(
      "acme:T\{i} rdfs:subClassOf mc:\{entry.2} ; rdfs:label \"\{entry.1}\" .\n",
    )
  }
  declared.write_string(
    "acme:Squad rdfs:subClassOf mc:Team ; rdfs:label \"Squad\" .\n",
  )
  let files = [
    @types.ClassStatements::of_dataset(
      @rdf.parse_turtle(declared.to_string()),
      rank=LocalDictionary,
      file="acme.ttl",
    ),
  ]
  @types.TypeIndex(builtins~, files~)
}

///|
fn report_with(
  files : Array[(String, String)],
  types : @types.TypeIndex,
) -> (@okf.Knowledge, @knowledge.Report) raise {
  let profile : &@knowledge.Profile = @product.ProductProfile(types~)
  let knowledge = @knowledge.discover(@okf.DocumentSet::of_texts(files), profiles=[
    profile,
  ])
  let report = @knowledge.validate(
    knowledge,
    [@knowledge.okf_v03_conformance(), @knowledge.advisory()],
    @okf.FixedClock::at("2026-12-09"),
    profiles=[profile],
  )
  (knowledge, report)
}

///|
fn concept(type_name : String, title : String, rest : String) -> String {
  "---\ntype: \{type_name}\ntitle: \{title}\n\{rest}"
}

///|
/// A bundle that breaks each rule of the profile. `name` gives the text of a
/// built-in type.
fn broken_bundle(name : (String) -> String) -> Array[(String, String)] {
  [
    ("kb/a/index.md", root_index("A")),
    (
      "kb/a/suite.md",
      concept(
        name("Product Suite"),
        "Suite",
        "products: [/one/product.md, /missing.md]\nsuite: /one/product.md\n---\n\nNo charter.\n",
      ),
    ),
    (
      "kb/a/one/product.md",
      concept(
        name("Product"),
        "One",
        "charter: /one/mandate.md\nversion: banana\nversioning_strategy: semver\nrequirements: [/nothing.md]\nconnections:\n  - target: /one/pipe/pipe.md\n  - target: /one/mandate.md\narchived_at: never\n---\n\n# One\n",
      ),
    ),
    (
      "kb/a/one/mandate.md",
      concept(name("Charter"), "Mandate", "---\n\n# Mandate\n"),
    ),
    (
      "kb/a/one/rules.md",
      concept(
        name("Requirements"),
        "Rules",
        "date: 2026-99-99\n---\n\n# Rules\n",
      ),
    ),
    (
      "kb/a/one/pipe/pipe.md",
      concept(name("Component"), "Pipe", "---\n\n## Charter\n\nMoves data.\n"),
    ),
    (
      "kb/a/one/cap.md",
      concept(
        name("Capability"),
        "Cap",
        "components: [/one/mandate.md, /one/pipe/pipe.md]\n---\n\n# Cap\n",
      ),
    ),
    ("kb/b/index.md", root_index("B")),
    ("kb/b/alone.md", concept(name("Component"), "Alone", "---\n\n# Alone\n")),
  ]
}

///|
fn shown_findings(report : @knowledge.Report) -> Array[String] {
  report
  .findings()
  .iter()
  .map(f => {
    "\{f.rule.to_string()} \{@debug.to_string(f.severity)} \{@debug.to_string(f.subject)} \{f.message}"
  })
  .collect()
}

///|
test "each rule gives a declared subtype the findings of its built-in type" {
  let types = type_index()
  let (_, builtin) = report_with(broken_bundle(name => name), types)
  let (_, declared) = report_with(
    broken_bundle(name => {
      match subtypes.search_by(entry => entry.0 == name) {
        Some(at) => subtypes[at].1
        None => name
      }
    }),
    types,
  )
  assert_eq(shown_findings(declared), shown_findings(builtin))
  // The comparison says nothing about a rule that the bundle does not break.
  let seen = builtin.findings().iter().map(f => f.rule.to_string()).collect()
  for rule in @product.product_rules().rules() {
    let name = rule.name().to_string()
    assert_true(seen.contains(name), msg="no finding of \{name}")
  }
}

///|
test "the same documents without the index have no product type" {
  let (_, report) = report_with(
    broken_bundle(_ => "Enterprise Suite"),
    @types.TypeIndex::empty(),
  )
  for f in report.findings() {
    let rule = f.rule.to_string()
    assert_false(
      @product.product_rules()
      .rules()
      .iter()
      .any(r => r.name().to_string() == rule),
    )
  }
}

///|
test "a subtype of a suite owns a product in a folder below it" {
  let types = type_index()
  let (knowledge, _) = report_with(
    [
      ("kb/index.md", root_index("Suite")),
      (
        "kb/suite.md",
        concept("Enterprise Suite", "Suite", "---\n\n## Charter\n\nAll.\n"),
      ),
      (
        "kb/word/product.md",
        concept("Product", "Word", "---\n\n## Charter\n\nWords.\n"),
      ),
    ],
    types,
  )
  let bundle = knowledge.bundles()[0]
  let word = bundle.document(@okf.BundlePath("/word/product.md")).unwrap()
  assert_eq(
    @product.resolve_enclosing_suite(bundle, word, types~).map(k => {
      k.path.to_string()
    }),
    Some("/suite.md"),
  )
  assert_eq(@product.resolve_enclosing_suite(bundle, word), None)
}

///|
test "a subtype of a component is a target of a connection" {
  let (_, report) = report_with(
    [
      ("kb/index.md", root_index("P")),
      ("kb/product.md", concept("Product", "P", "---\n\n## Charter\n\nAll.\n")),
      (
        "kb/app/app.md",
        concept(
          "Component", "App", "connections:\n  - target: /pipe/pipe.md\n---\n\n## Charter\n\nShows data.\n",
        ),
      ),
      (
        "kb/pipe/pipe.md",
        concept("Data Pipeline", "Pipe", "---\n\n## Charter\n\nMoves data.\n"),
      ),
    ],
    type_index(),
  )
  assert_eq(product_and_link_warnings(report).length(), 0)
}

///|
test "declared_type gives the exact type of a product document only" {
  let types = type_index()
  let (knowledge, _) = report_with(
    [
      ("kb/index.md", root_index("P")),
      ("kb/a.md", concept("enterprise suite", "A", "---\n")),
      ("kb/b.md", concept("Product Suite", "B", "---\n")),
      ("kb/c.md", concept("Squad", "C", "---\n")),
      ("kb/d.md", concept("Unknown", "D", "---\n")),
    ],
    types,
  )
  let bundle = knowledge.bundles()[0]
  let declared = (path : String) => {
    let doc = bundle.document(@okf.BundlePath(path)).unwrap()
    (
      @product.doc_type(doc, types~),
      @product.declared_type(doc, types).map(t => (t.label(), t.iri())),
    )
  }
  assert_eq(
    declared("/a.md"),
    (
      Some(ProductSuite),
      Some(("Enterprise Suite", "https://acme.example/terms#T0")),
    ),
  )
  assert_eq(declared("/b.md"), (Some(ProductSuite), None))
  assert_eq(declared("/c.md"), (None, None))
  assert_eq(declared("/d.md"), (None, None))
}
