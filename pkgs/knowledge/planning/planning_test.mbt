// The scenarios of `okf/planning`: the documents, the rules and the declared
// types.

///|
/// One declared subtype for each built-in planning type.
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
        #|mc:Milestone rdfs:subClassOf mc:Resource .
        #|mc:Roadmap rdfs:subClassOf mc:Resource .
        #|mc:Effort a rdfs:Class .
        #|mc:Workstream rdfs:subClassOf mc:Effort .
      ),
    ),
    reserved_names=@planning.PlanningDocType::all()
      .iter()
      .map(kind => kind.name())
      .collect()[:],
  )
  let files = [
    @types.ClassStatements::of_dataset(
      @rdf.parse_turtle(
        prefixes +
        (
          #|acme:Gate rdfs:subClassOf mc:Milestone ; rdfs:label "Release Gate" .
          #|acme:Stream rdfs:subClassOf mc:Workstream ; rdfs:label "Platform Stream" .
          #|acme:Bets rdfs:subClassOf mc:Roadmap ; rdfs:label "Bet Table" .
          #|acme:App rdfs:subClassOf mc:Product ; rdfs:label "Desktop App" .
        ),
      ),
      rank=LocalDictionary,
      file="acme.ttl",
    ),
  ]
  @types.TypeIndex(builtins~, files~)
}

///|
fn root_index(title : String) -> (String, String) {
  (
    "kb/\{title}/index.md",
    "---\nokf_version: \"0.3\"\ntitle: \{title}\n---\n\n# \{title}\n",
  )
}

///|
fn file(
  path : String,
  type_name : String,
  fields : String,
  body~ : String = "",
) -> (String, String) {
  (path, "---\ntype: \{type_name}\ntitle: T\n\{fields}---\n\n\{body}\n")
}

///|
let good_body = "## Conditions\n\n- It works.\n"

///|
fn knowledge_of(
  files : Array[(String, String)],
  profiles : Array[&@knowledge.Profile],
) -> @okf.Knowledge raise {
  @knowledge.discover(@okf.DocumentSet::of_texts(files), profiles~)
}

///|
/// The planning findings of the files: the rule, the path, the line and the
/// message.
fn findings(
  files : Array[(String, String)],
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
  workspace? : @planning.PlanningWorkspace,
) -> Array[String] raise {
  let profiles : Array[&@knowledge.Profile] = [
    @planning.PlanningProfile(types~, workspace?),
    @product.ProductProfile(types~),
  ]
  let report = @knowledge.validate(
    knowledge_of(files, profiles),
    [],
    @okf.FixedClock::at("2026-12-16"),
    profiles~,
  )
  report
  .findings()
  .iter()
  .filter(finding => {
    let rule = finding.rule.to_string()
    rule.has_prefix("planning") ||
    rule.has_prefix("milestone") ||
    rule.has_prefix("roadmap")
  })
  .map(finding => {
    let line = match finding.line {
      Some(line) => ":\{line}"
      None => ""
    }
    "\{finding.rule.to_string()} \{@debug.to_string(finding.severity)}\{line} \{finding.message}"
  })
  .collect()
}

///|
fn first_document(
  text : String,
  path~ : String = "kb/A/doc.md",
) -> @okf.Document raise {
  let knowledge = knowledge_of([root_index("A"), (path, text)], [])
  guard knowledge.document_at(@okf.StorePath(path)) is Some((_, doc)) else {
    fail("no document at \{path}")
  }
  doc
}

///|
test "the milestone of the spec gives each value" {
  let doc = first_document(
    (
      #|---
      #|type: Milestone
      #|title: Outside work is traceable to delivery
      #|id: traceable-intake
      #|owner: Intake team
      #|target: 2027-01-31
      #|workstream: /workstreams/work-intake.md
      #|products: [/mission-control/product.md]
      #|progress: 80%
      #|---
      #|
      #|## Conditions
      #|
      #|- A person can follow a GitHub issue from the report to the release.
      #|- The release notes name each issue that the release closes.
      #|
    ),
  )
  assert_eq(@planning.doc_type(doc), Some(Milestone))
  let milestone = @planning.Milestone::of_document(doc)
  assert_eq(milestone.id, @planning.PlanningId::parse("traceable-intake"))
  assert_true(milestone.id is Some(_))
  assert_eq(milestone.title, "Outside work is traceable to delivery")
  assert_eq(milestone.owner, Some("Intake team"))
  assert_eq(milestone.target.map(date => date.to_string()), Some("2027-01-31"))
  assert_eq(milestone.workstream, Some("/workstreams/work-intake.md"))
  assert_eq(milestone.products, ["/mission-control/product.md"])
  assert_eq(milestone.conditions, [
    "A person can follow a GitHub issue from the report to the release.", "The release notes name each issue that the release closes.",
  ])
  // A field that the reader does not know stays in the document.
  assert_eq(doc.metadata().text("progress"), Some("80%"))
}

///|
test "a field that is not valid is absent" {
  let doc = first_document(
    "---\ntype: milestone\nid: _beta\nowner: \"  \"\ntarget: end of Q1\nworkstream: \"\"\nproducts: [\"\", /p.md, /p.md]\n---\n\n# M\n",
  )
  assert_eq(@planning.doc_type(doc), Some(Milestone))
  let milestone = @planning.Milestone::of_document(doc)
  assert_eq(milestone.id, None)
  assert_eq(milestone.owner, None)
  assert_eq(milestone.target, None)
  assert_eq(milestone.workstream, None)
  assert_eq(milestone.products, ["/p.md"])
  assert_eq(milestone.conditions, [])
}

///|
test "an identifier has 1 to 64 characters of the rule" {
  let longest = "a".repeat(64)
  for text in ["a", "7", "A-b_9", "a-", longest] {
    guard @planning.PlanningId::parse(text) is Some(id) else { fail(text) }
    assert_eq(id.to_string(), text)
  }
  for text in ["", " ", "-a", "_a", "a b", " a", "a/b", "é", longest + "a"] {
    assert_true(@planning.PlanningId::parse(text) is None, msg=text)
  }
}

///|
test "the conditions are the top items of their section" {
  let doc = first_document(
    (
      #|---
      #|type: Milestone
      #|---
      #|
      #|- Not a condition.
      #|
      #|### conditions ###
      #|
      #|Text before the list.
      #|
      #|1. The first
      #|   goes on.
      #|2) The second
      #|   - has a detail
      #|
      #|```
      #|- Not in code.
      #|```
      #|
      #|#### Notes
      #|
      #|* The third.
      #|
      #|## Risks
      #|
      #|- Not a condition.
      #|
    ),
  )
  assert_eq(@planning.Milestone::of_document(doc).conditions, [
    "The first goes on.", "The second has a detail", "The third.",
  ])
}

///|
test "an item below a condition can have a tab before it" {
  let doc = first_document(
    "---\ntype: Milestone\n---\n\n## Conditions\n\n- The first\n\t- has a detail\n\tand more.\n- The second.\n",
  )
  assert_eq(@planning.Milestone::of_document(doc).conditions, [
    "The first has a detail and more.", "The second.",
  ])
}

///|
test "a roadmap keeps the order and each word for the confidence" {
  let doc = first_document(
    (
      #|---
      #|type: Roadmap
      #|title: Product
      #|milestones:
      #|  - milestone: /march.md
      #|    confidence: HIGH
      #|  - /january.md
      #|  - milestone: /may.md
      #|    confidence: committed
      #|  - confidence: low
      #|---
      #|
    ),
  )
  let roadmap = @planning.Roadmap::of_document(doc)
  debug_inspect(
    roadmap.entries,
    content=(
      #|<ReadOnlyArray:
      #|  [
      #|    { target: "/march.md", confidence: Some(High) },
      #|    { target: "/january.md", confidence: None },
      #|    { target: "/may.md", confidence: Some(Custom("committed")) },
      #|    { target: "", confidence: Some(Low) },
      #|  ]>
    ),
  )
}

///|
test "a target date is past only after its day or its month" {
  let is_before = (target : String, today : String) => {
    @planning.TargetDate::parse(target).map(date => date.is_before(today))
  }
  assert_eq(is_before("2027-01-31", "2027-01-31"), Some(false))
  assert_eq(is_before("2027-01-31", "2027-02-01"), Some(true))
  assert_eq(is_before("2027-01", "2027-01-31"), Some(false))
  assert_eq(is_before("2027-01", "2027-02-01"), Some(true))
  assert_eq(is_before("2027-02-30", "2027-03-01"), None)
  assert_eq(is_before("2027", "2028-03-01"), None)
}

///|
test "a declared subtype has the meaning of its built-in type" {
  let types = type_index()
  for
    entry in [
      ("Release Gate", @planning.PlanningDocType::Milestone),
      ("platform stream", Workstream),
      ("Bet Table", Roadmap),
    ] {
    let doc = first_document("---\ntype: \{entry.0}\n---\n")
    assert_eq(@planning.doc_type(doc, types~), Some(entry.1))
    assert_eq(@planning.doc_type(doc), None)
    assert_true(@planning.declared_type(doc, types) is Some(_))
  }
  let product = first_document("---\ntype: Desktop App\n---\n")
  assert_eq(@planning.doc_type(product, types~), None)
  assert_true(@planning.declared_type(product, types) is None)
}

///|
/// A workspace that each planning rule accepts.
fn complete(
  name~ : (String) -> String = name => name,
) -> Array[(String, String)] {
  [
    root_index("A"),
    file("kb/A/product.md", name("Product"), "", body="## Charter\n\nText.\n"),
    file("kb/A/stream.md", name("Workstream"), "id: intake\n"),
    file(
      "kb/A/m1.md",
      name("Milestone"),
      "id: intake\nowner: Team\nworkstream: /stream.md\nproducts: [/product.md]\n",
      body=good_body,
    ),
    file(
      "kb/A/m2.md",
      name("Milestone"),
      "id: later\nowner: Team\ntarget: 2027-03\n",
      body=good_body,
    ),
    file(
      "kb/A/roadmap.md",
      name("Roadmap"),
      "milestones:\n  - /m2.md\n  - milestone: /m1.md\n    confidence: committed\n",
    ),
  ]
}

///|
test "complete planning documents have no finding" {
  assert_eq(findings(complete()), [])
  // Also with the declared types, which have the same meaning.
  let types = type_index()
  assert_eq(
    findings(
      complete(name=name => {
        match name {
          "Product" => "Desktop App"
          "Workstream" => "Platform Stream"
          "Milestone" => "Release Gate"
          _ => "Bet Table"
        }
      }),
      types~,
    ),
    [],
  )
}

///|
test "each rule of a milestone reports at its line" {
  let broken = (type_name : String) => {
    [
      root_index("A"),
      file(
        "kb/A/m.md", type_name, "id: _beta\ntarget: end of Q1\nworkstream: /p.md\nproducts: [/none.md]\n",
      ),
      file("kb/A/p.md", "Product", "", body="## Charter\n\nText.\n"),
    ]
  }
  let expected = [
    "milestone-missing-owner Warning milestone `T` has no `owner`", "milestone-missing-conditions Warning milestone `T` has no list item in a section `Conditions`",
    "milestone-invalid-target Warning:5 target `end of Q1` is not a day `YYYY-MM-DD` or a month `YYYY-MM`",
    "planning-invalid-id Warning:4 id `_beta` of a milestone is not 1 to 64 ASCII letters, digits, `-` or `_` with a letter or a digit first",
    "planning-invalid-link Warning:6 workstream link `/p.md` does not resolve to an active `type: Workstream` document",
    "planning-invalid-link Warning:7 products link `/none.md` does not resolve to an active `type: Product` or `type: Product Suite` document",
  ]
  let sorted = (found : Array[String]) => {
    found.sort()
    found
  }
  expected.sort()
  assert_eq(sorted(findings(broken("Milestone"))), expected)
  // A declared type cannot drop a rule.
  assert_eq(
    sorted(findings(broken("Release Gate"), types=type_index())),
    expected,
  )
}

///|
test "an identifier that is not present is reported" {
  assert_eq(
    findings([root_index("A"), file("kb/A/s.md", "Workstream", "owner: T\n")]),
    ["planning-invalid-id Warning workstream `T` has no `id`"],
  )
}

///|
test "an archived document has no finding for its content" {
  assert_eq(
    findings([
      root_index("A"),
      file("kb/A/m.md", "Milestone", "id: _x\narchived: true\n"),
      file("kb/A/r.md", "Roadmap", "archived: true\nmilestones: [/none.md]\n"),
    ]),
    [],
  )
}

///|
test "an identifier is permanent" {
  let milestone = (path : String, rest : String) => {
    file(path, "Milestone", "id: beta\nowner: T\n\{rest}", body=good_body)
  }
  // Two active files, as after the merge of two branches. Each file names the
  // other one.
  assert_eq(
    findings([
      root_index("A"),
      milestone("kb/A/one.md", ""),
      milestone("kb/A/two.md", ""),
    ]),
    [
      "planning-duplicate-id Warning:4 id `beta` is also the id of `kb/A:/two.md`",
      "planning-duplicate-id Warning:4 id `beta` is also the id of `kb/A:/one.md`",
    ],
  )
  // An archived milestone keeps its identifier.
  assert_eq(
    findings([
      root_index("A"),
      milestone("kb/A/new.md", ""),
      milestone("kb/A/old.md", "archived: true\n"),
    ]).length(),
    2,
  )
  // A file that a user moved or restored is one file.
  assert_eq(findings([root_index("A"), milestone("kb/A/moved/one.md", "")]), [])
}

///|
test "a run on one bundle looks in the whole workspace" {
  let milestone = (link : String) => {
    file(
      "kb/A/m.md",
      "Milestone",
      "id: beta\nowner: T\nworkstream: \{link}\n",
      body=good_body,
    )
  }
  let stream = file("kb/B/stream.md", "Workstream", "id: intake\n")
  let other = file("kb/B/m.md", "Milestone", "id: beta\n")
  // The workspace has its own store, with the mount `shared` beside it.
  let bundle = (files : Array[(String, String)], root : String, label : String) => {
    @okf.load_bundle(
      @okf.DocumentSet::of_texts(files.map(pair => ("ws/" + pair.0, pair.1))),
      root=@okf.StoreDir(root),
      label=@okf.BundleLabel(label),
    )
  }
  let workspace = (link : String, name : String, inside : Bool) => {
    @planning.PlanningWorkspace([
      {
        name: "kb/A",
        bundle: bundle([root_index("A"), milestone(link)], "ws/kb/A", "b0"),
        run_root: Some(@okf.StoreDir("kb/A")),
        in_run: true,
      },
      {
        name,
        bundle: bundle([root_index("B"), stream, other], "ws/kb/B", "b1"),
        run_root: if inside {
          Some(@okf.StoreDir("kb/B"))
        } else {
          None
        },
        in_run: inside,
      },
    ])
  }
  let run = (link : String, name : String) => {
    findings(
      [root_index("A"), milestone(link)],
      workspace=workspace(link, name, false),
    )
  }
  let duplicate = (name : String) => {
    "planning-duplicate-id Warning:4 id `beta` is also the id of `\{name}:/m.md`"
  }
  assert_eq(run("../B/stream.md", "kb/B"), [duplicate("kb/B")])
  assert_eq(run("kb/B:/stream.md", "kb/B"), [duplicate("kb/B")])
  assert_eq(run("shared:auth:/stream.md", "shared:auth"), [
    duplicate("shared:auth"),
  ])
  assert_eq(run("shared:/stream.md", "shared:."), [duplicate("shared")])
  // A mount that is a folder of the workspace has each document one time.
  assert_eq(
    findings(
      [root_index("A"), milestone("shared:/stream.md"), other, root_index("B")],
      workspace=workspace("shared:/stream.md", "shared:.", true),
    ).filter(text => text.has_prefix("planning-duplicate-id")),
    [duplicate("shared"), duplicate("kb/A")],
  )
  // The graph of the run has the link when the run has the other bundle.
  let links = (inside : Bool) => {
    let link = "shared:/stream.md"
    let profile = @planning.PlanningProfile(
      workspace=workspace(link, "shared:.", inside),
    )
    let files = [root_index("A"), milestone(link), root_index("B"), stream]
    let knowledge = knowledge_of(files, [profile])
    let graph = @knowledge.build_graph(knowledge, profiles=[profile])
    guard knowledge.document_at(@okf.StorePath("kb/B/stream.md"))
      is Some((bundle, doc)) else {
      fail("no workstream")
    }
    graph.backlinks(@okf.DocKey::of(bundle, doc)).length()
  }
  assert_eq(links(true), 1)
  assert_eq(links(false), 0)
  // Without the workspace the target is not there.
  assert_eq(findings([root_index("A"), milestone("../B/stream.md")]), [
    "planning-invalid-link Warning:6 workstream link `../B/stream.md` does not resolve to an active `type: Workstream` document",
  ])
}

///|
test "an entry that is not a milestone is reported and the others stay" {
  let files = complete()
  files.push(
    file(
      "kb/A/r2.md", "Roadmap", "milestones:\n  - /stream.md\n  - /m1.md\n  - /none.md\n  - /m1.md\n  - confidence: low\n  - /old.md\n",
    ),
  )
  files.push(
    file(
      "kb/A/old.md",
      "Milestone",
      "id: old\nowner: T\narchived: true\n",
      body=good_body,
    ),
  )
  assert_eq(findings(files), [
    "roadmap-invalid-milestone Warning:4 entry 5 of `milestones` names no milestone",
    "roadmap-invalid-milestone Warning:4 milestone `/m1.md` is on the roadmap more than one time",
    "roadmap-invalid-milestone Warning:4 milestone `/none.md` does not resolve to an active `type: Milestone` document",
    "roadmap-invalid-milestone Warning:4 milestone `/old.md` does not resolve to an active `type: Milestone` document",
    "roadmap-invalid-milestone Warning:4 milestone `/stream.md` does not resolve to an active `type: Milestone` document",
  ])
}

///|
test "the links of planning documents are in the graph" {
  let profiles : Array[&@knowledge.Profile] = [@planning.PlanningProfile()]
  let knowledge = knowledge_of(complete(), profiles)
  let links : Array[String] = []
  for pair in knowledge.concepts() {
    let (bundle, doc) = pair
    for link in @planning.PlanningProfile().relations(bundle, doc) {
      links.push(
        "\{doc.store_path().to_string()} \{link.text} \{link.destination}",
      )
    }
  }
  assert_eq(links, [
    "kb/A/m1.md workstream /stream.md", "kb/A/m1.md products /product.md", "kb/A/roadmap.md milestones /m2.md",
    "kb/A/roadmap.md milestones /m1.md",
  ])
}

///|
test "the profiles `product` and `planning` have no conflict" {
  assert_eq(
    @knowledge.profile_conflicts([
      @planning.PlanningProfile(),
      @product.ProductProfile(),
    ]),
    [],
  )
}

///|
test "a mount and a folder of the workspace with one name keep different names" {
  let bundle = (label : String, title : String) => {
    @okf.load_bundle(
      @okf.DocumentSet::of_texts([
        ("\{label}/m.md", "---\ntype: Milestone\ntitle: \{title}\n---\n"),
      ]),
      root=@okf.StoreDir(label),
      label=@okf.BundleLabel(label),
    )
  }
  let entry = (name : String, label : String) => @planning.PlanningBundle::{
    name,
    bundle: bundle(label, name),
    run_root: None,
    in_run: false,
  }
  let names = (workspace : @planning.PlanningWorkspace) => {
    workspace.concepts().map(pair => workspace.document_name(pair.0, pair.1))
  }
  let alone = @planning.PlanningWorkspace([entry("shared:.", "b1")])
  let both = @planning.PlanningWorkspace([
    entry("shared:.", "b1"),
    entry("shared", "b0"),
  ])
  assert_eq(names(alone), ["shared:/m.md"])
  assert_eq(names(both), ["shared:.:/m.md", "shared:/m.md"])
  // Each name gives its own document.
  for pair in both.concepts() {
    let (bundle, doc) = pair
    let name = both.document_name(bundle, doc)
    guard both.resolve(bundle, doc, name) is Some((found, _)) else {
      fail("\{name} gives no document")
    }
    assert_eq(found.label().to_string(), bundle.label().to_string())
  }
}
