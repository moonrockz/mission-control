// Tests of the types that the RDF files of a workspace declare (design TYP-5):
// which files declare a type, the names of the files in problems, and the parse
// of only the changed files.

///|
let class_prefixes : String =
  #|@prefix mc: <urn:mc:vocab#> .
  #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
  #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
  #|@prefix acme: <https://acme.example/terms#> .
  #|

///|
fn classes(statements : String) -> String {
  "\{class_prefixes}\{statements}\n"
}

///|
let enterprise_suite : String = "acme:EnterpriseSuite a owl:Class ; rdfs:label \"Enterprise Suite\" ; rdfs:subClassOf mc:ProductSuite ."

///|
fn sources_of(
  sources : Array[@core.DomainWorkspaceSource],
) -> @core.DomainWorkspaceSources raise {
  {
    workspace: repo_ws_id(),
    sources: ReadOnlyArray::from_array(sources),
    problems: [],
  }
}

///|
fn load_types(
  sources : Array[@core.DomainWorkspaceSource],
  tree : DictTree,
  cache~ : @core.ClassFileCache = @core.ClassFileCache(),
) -> @types.TypeIndex raise {
  tree.run(
    @core.load_declared_types(linux_path("/repo"), sources_of(sources), cache~),
  )
}

///|
fn local_dictionary() -> @core.DomainWorkspaceSource raise {
  InTree({
    id: @app.SourceId("urn:mc:src:dict-local-1"),
    name: @app.SourceName("dictionary"),
    adapter: @app.AdapterId::dictionary(),
    role: Dictionary,
    location: Subpath(@app.TreePath(".mission-control/dictionary")),
    path: linux_path("/repo/.mission-control/dictionary"),
    access: ReadWrite,
    status: Available,
  })
}

///|
fn org_kb(
  files : Array[(String, String)],
  links~ : Array[(String, @core.FolderPath)] = [],
) -> (Array[@core.DomainWorkspaceSource], DictTree) raise {
  let mount_root = linux_path("/mnt/org-kb")
  let mount = mount_source(
    "org-kb",
    mount_root,
    role=KnowledgeBase,
    access=ReadOnly,
  )
  let bundle = bundle_source(
    repo_ws_id(),
    mount_root,
    "teams",
    container=Mount(mount.id),
    access=ReadOnly,
  )
  ([Mounted(Resolved(mount)), Bundle(bundle)], DictTree(files, links~))
}

///|
test "Built-in types have the classes of efforts and reserve their names" {
  let builtins = @core.builtin_types()
  for
    kind in ["Epic", "Sprint", "Spree", "FeaturePush", "Campaign", "Workstream"] {
    assert_true(builtins.is_a("urn:mc:vocab#\{kind}", @core.effort_class_iri))
  }
  assert_true(builtins.is_a(@core.effort_class_iri, "urn:mc:vocab#Resource"))
  // A class with the label `Feature push` or `feature-push` cannot take the
  // name of the built-in kind.
  let dict = inspect_repo(
    [local_dictionary()],
    DictTree([
      (
        "/repo/.mission-control/dictionary/kinds.ttl",
        classes(
          "acme:A rdfs:label \"feature-push\" ; rdfs:subClassOf mc:Effort . acme:B rdfs:label \"Feature Push\" ; rdfs:subClassOf mc:Effort .",
        ),
      ),
    ]),
  )
  assert_eq(dict.problems.length(), 2)
  assert_true(dict.problems.iter().all(p => p.contains("built-in type")))
}

///|
test "Effort classes in each workspace" {
  let dict = inspect_repo([], DictTree([]))
  let efforts = dict.concepts
    .iter()
    .filter(c => {
      c.iri == @core.effort_class_iri ||
      c.broader.contains(@core.effort_class_iri)
    })
    .collect()
  assert_eq(efforts.map(c => c.pref_label), [
    "Campaign", "Effort", "Epic", "Feature push", "Spree", "Sprint", "Workstream",
  ])
  assert_true(efforts.iter().all(c => !c.definition.is_empty()))
  assert_true(efforts.iter().all(c => c.builtin_ancestor is None))
}

///|
test "Search for a planning term" {
  let dict = inspect_repo([], DictTree([]))
  for
    entry in [
      ("Milestone", "urn:mc:vocab#Resource"),
      ("Roadmap", "urn:mc:vocab#Resource"),
      ("Workstream", @core.effort_class_iri),
    ] {
    guard dict.concepts
      .iter()
      .find_first(c => c.iri == "urn:mc:vocab#\{entry.0}")
      is Some(concept) else {
      fail("no class \{entry.0}")
    }
    assert_eq(concept.pref_label, entry.0)
    assert_true(!concept.definition.is_empty())
    assert_true(concept.broader.contains(entry.1))
  }
  assert_true(
    dict.concepts.iter().any(c => c.iri == "urn:mc:vocab#contributesTo"),
  )
}

///|
test "A workspace class with the name of a planning class" {
  let dict = inspect_repo(
    [local_dictionary()],
    DictTree([
      (
        "/repo/.mission-control/dictionary/plan.ttl",
        classes(
          "acme:Workstream rdfs:label \"Workstream\" ; rdfs:subClassOf mc:Effort . acme:Goal rdfs:label \"milestone\" ; rdfs:subClassOf mc:Resource . acme:Map a owl:Class ; rdfs:label \"Roadmap\" . acme:word a <http://www.w3.org/2004/02/skos/core#Concept> ; <http://www.w3.org/2004/02/skos/core#prefLabel> \"Roadmap\" .",
        ),
      ),
    ]),
  )
  // Only the two classes with a built-in ancestor give a report.
  assert_eq(dict.problems.length(), 2)
  assert_true(dict.problems.iter().all(p => p.contains("built-in type")))
  assert_true(dict.problems.iter().all(p => !p.contains("Roadmap")))
}

///|
test "Ancestor of an enterprise suite" {
  let dict = inspect_repo(
    [local_dictionary()],
    DictTree([
      (
        "/repo/.mission-control/dictionary/types.ttl",
        classes(
          "\{enterprise_suite}\nacme:Plain a owl:Class ; rdfs:label \"Plain\" .",
        ),
      ),
    ]),
  )
  assert_eq(dict.problems, [])
  assert_eq(
    find_concept(dict, "https://acme.example/terms#EnterpriseSuite").builtin_ancestor,
    Some("urn:mc:vocab#ProductSuite"),
  )
  assert_eq(
    find_concept(dict, "https://acme.example/terms#Plain").builtin_ancestor,
    None,
  )
}

///|
test "Circle in two files of one mount" {
  let (sources, tree) = org_kb([
    ("/mnt/org-kb/teams/a.ttl", classes("acme:A rdfs:subClassOf acme:B .")),
    ("/mnt/org-kb/teams/b.ttl", classes("acme:B rdfs:subClassOf acme:A .")),
  ])
  let dict = inspect_repo(sources, tree)
  assert_eq(dict.problems, [
    "org-kb:teams/a.ttl, org-kb:teams/b.ttl: these classes are subclasses of each other: <https://acme.example/terms#A>, <https://acme.example/terms#B>",
  ])
}

///|
test "The dictionary and the type loader read the same declarations" {
  let (mounted, _) = org_kb([])
  let tree = DictTree([
    (
      "/repo/.mission-control/dictionary/types.ttl",
      classes("acme:Local rdfs:subClassOf mc:ProductSuite ."),
    ),
    (
      "/mnt/org-kb/teams/types.ttl",
      classes(
        "acme:Local rdfs:subClassOf mc:Component . acme:Shared rdfs:subClassOf mc:Component .",
      ),
    ),
    ("/mnt/org-kb/teams/broken.ttl", "acme:Broken rdfs:subClassOf"),
  ])
  let sources = [local_dictionary(), ..mounted]
  let types = load_types(sources, tree)
  let loaded = tree.run(
    @core.load_workspace_dictionary(
      repo_ws_id(),
      linux_path("/repo"),
      sources_of(sources),
      empty_intent(repo_ws_id()),
    ),
  )
  assert_eq(
    loaded.types.below("urn:mc:vocab#Product"),
    types.below("urn:mc:vocab#Product"),
  )
  assert_eq(
    loaded.types.below("urn:mc:vocab#Component"),
    types.below("urn:mc:vocab#Component"),
  )
  // The dictionary has one problem for the file with the error.
  assert_eq(loaded.dictionary.problems.length(), 2)
  assert_eq(@core.type_problem_texts(types).length(), 2)
  assert_eq(
    types.resolve("https://acme.example/terms#Local").map(t => t.ancestor()),
    Some("urn:mc:vocab#ProductSuite"),
  )
  assert_eq(
    types.resolve("https://acme.example/terms#Shared").map(t => t.ancestor()),
    Some("urn:mc:vocab#Component"),
  )
}

///|
test "A link to a file outside the mount declares nothing" {
  let outside = classes("acme:Outside rdfs:subClassOf mc:Product .")
  let (sources, tree) = org_kb(
    [
      (
        "/mnt/org-kb/teams/inside.ttl",
        classes("acme:Inside rdfs:subClassOf mc:Product ."),
      ),
      ("/mnt/org-kb/teams/outside.ttl", outside),
      ("/home/ada/types.ttl", outside),
    ],
    links=[("/mnt/org-kb/teams/outside.ttl", linux_path("/home/ada/types.ttl"))],
  )
  let types = load_types(sources, tree)
  assert_true(types.resolve("https://acme.example/terms#Inside") is Some(_))
  assert_eq(types.resolve("https://acme.example/terms#Outside"), None)
}

///|
test "A new load parses only the changed files" {
  let cache = @core.ClassFileCache()
  let suite = (
    "/repo/.mission-control/dictionary/a.ttl",
    classes(enterprise_suite),
  )
  let other = text => ("/repo/.mission-control/dictionary/b.ttl", classes(text))
  let sources = [local_dictionary()]
  let first = load_types(
    sources,
    DictTree([suite, other("acme:X rdfs:subClassOf mc:Product .")]),
    cache~,
  )
  assert_eq(cache.parsed_files(), 2)
  let same = load_types(
    sources,
    DictTree([suite, other("acme:X rdfs:subClassOf mc:Product .")]),
    cache~,
  )
  assert_eq(cache.parsed_files(), 2)
  assert_eq(same, first)
  let changed = load_types(
    sources,
    DictTree([suite, other("acme:X rdfs:subClassOf mc:Component .")]),
    cache~,
  )
  assert_eq(cache.parsed_files(), 3)
  assert_eq(
    changed.resolve("https://acme.example/terms#X").map(t => t.ancestor()),
    Some("urn:mc:vocab#Component"),
  )
  // A file that the workspace no longer has declares nothing.
  let removed = load_types(sources, DictTree([suite]), cache~)
  assert_eq(cache.parsed_files(), 3)
  assert_eq(removed.resolve("https://acme.example/terms#X"), None)
  assert_true(removed.resolve("Enterprise Suite") is Some(_))
}

///|
test "A file with a syntax error is a problem of the types at each load" {
  let cache = @core.ClassFileCache()
  let tree = DictTree([
    (
      "/repo/.mission-control/dictionary/broken.ttl",
      classes("acme:Track rdfs:subClassOf mc:Effort"),
    ),
    ("/repo/.mission-control/dictionary/good.ttl", classes(enterprise_suite)),
  ])
  for _ in 0..<2 {
    let types = load_types([local_dictionary()], tree, cache~)
    assert_eq(cache.parsed_files(), 2)
    assert_true(types.resolve("Enterprise Suite") is Some(_))
    let texts = @core.type_problem_texts(types)
    assert_eq(texts.length(), 1)
    assert_true(
      texts[0].has_prefix(
        ".mission-control/dictionary/broken.ttl: Turtle parse error on line ",
      ),
    )
    let found = @core.resolve_effort_kinds(types, ["Track", "Epic"])
    assert_eq(found.answers.length(), 2)
    assert_eq(found.answers[0].kind, None)
    assert_eq(found.answers[0].reason, Some("\{texts[0]}."))
    assert_eq(found.answers[1].reason, None)
  }
}

///|
test "A class that is also a SKOS concept shows its built-in ancestor" {
  let tree = DictTree([
    (
      "/repo/.mission-control/dictionary/line.ttl",
      (
        #|@prefix mc: <urn:mc:vocab#> .
        #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
        #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
        #|<urn:acme:Line> a skos:Concept ; skos:prefLabel "Product Line" ;
        #|  rdfs:subClassOf mc:ProductSuite .
        #|
      ),
    ),
  ])
  let dict = inspect_repo([local_dictionary()], tree)
  let line = dict.concepts.iter().find_first(c => c.iri == "urn:acme:Line")
  assert_eq(
    line.bind(c => c.builtin_ancestor),
    Some("urn:mc:vocab#ProductSuite"),
  )
}

///|
/// The kinds that the dictionary with these classes gives for the names.
fn resolve_kinds(
  statements : String,
  names : ReadOnlyArray[String],
) -> @core.ResolvedEffortKinds raise {
  let types = load_types(
    [local_dictionary()],
    DictTree([
      ("/repo/.mission-control/dictionary/kinds.ttl", classes(statements)),
    ]),
  )
  @core.resolve_effort_kinds(types, names)
}

///|
test "A declared kind of effort is found by its IRI and its label" {
  let found = resolve_kinds(
    "acme:Track a rdfs:Class ; rdfs:label \"Discovery Track\" ; rdfs:subClassOf mc:Effort . acme:Big a rdfs:Class ; rdfs:label \"Big Epic\" ; rdfs:subClassOf mc:Epic . \{enterprise_suite}",
    [
      "discovery track", "https://acme.example/terms#Track", "Big Epic", "Enterprise Suite",
      "Epik",
    ],
  )
  let track : @app.WireEffortKind = Declared(
    @app.DeclaredEffortKind(
      iri="https://acme.example/terms#Track",
      label="Discovery Track",
      ancestor=Effort,
    ),
  )
  let big : @app.WireEffortKind = Declared(
    @app.DeclaredEffortKind(
      iri="https://acme.example/terms#Big",
      label="Big Epic",
      ancestor=Epic,
    ),
  )
  let expected : ReadOnlyArray[@app.WireEffortKind] = [track, track, big]
  // A type of product and an unknown name have no answer.
  assert_eq(found.answers.map(a => a.name), [
    "discovery track", "https://acme.example/terms#Track", "Big Epic",
  ])
  assert_eq(
    found.answers.map(a => a.kind.map(k => k.to_json().stringify())),
    expected.map(k => Some(k.to_json().stringify())),
  )
  assert_eq(found.declared, ["Big Epic", "Discovery Track"])
  assert_eq(found.more_declared, 0)
  // The worker sends the same value.
  let text = ToJson::to_json(found).stringify()
  assert_eq(@json.from_json(@json.parse(text)), found)
}

///|
test "A built-in kind of effort is found by its name, its IRI and its label" {
  let names : ReadOnlyArray[String] = [
    "epic", "SPRINT", "urn:mc:vocab#Spree", "Feature push", "feature-push", "feature_push",
    "FeaturePush", "urn:mc:vocab#Effort", "Effort",
  ]
  let found = resolve_kinds("", names)
  assert_eq(found.answers.map(a => a.kind.map(k => k.label()).unwrap_or("")), [
    "Epic", "Sprint", "Spree", "FeaturePush", "FeaturePush", "FeaturePush", "FeaturePush",
  ])
  assert_eq(found.declared.length(), 0)
}

///|
test "A class that the ledger cannot record gives the reason" {
  let found = resolve_kinds(
    "acme:Long a rdfs:Class ; rdfs:label \"\{"l".repeat(201)}\" ; rdfs:subClassOf mc:Effort .",
    ["https://acme.example/terms#Long"],
  )
  assert_eq(found.answers.length(), 1)
  assert_eq(found.answers[0].kind, None)
  assert_true(
    found.answers[0].reason.unwrap_or("").contains("at most 200 characters"),
  )
}

///|
test "An answer has the labels of no more than 20 declared kinds" {
  let statements = StringBuilder()
  for i in 0..<23 {
    statements.write_string(
      "acme:K\{100 + i} a rdfs:Class ; rdfs:label \"Kind \{100 + i}\" ; rdfs:subClassOf mc:Effort . ",
    )
  }
  let found = resolve_kinds(statements.to_string(), ["Kind 122"])
  assert_eq(found.declared.length(), 20)
  assert_eq(found.more_declared, 3)
  assert_true(found.answers[0].kind is Some(Declared(_)))
}

///|
test "a query for invitations finds the documents of a declared subtype" {
  let offer = (kind : String) => "---\ntype: \{kind}\ntitle: T\n---\n# T\n"
  let terms = "https://acme.example/terms#"
  let documents = [
    ("a.md", "Partner Invitation", Some("PartnerInvitation")),
    ("b.md", "\{terms}PartnerInvitation", Some("PartnerInvitation")),
    ("c.md", "Regional offer", Some("RegionalOffer")),
    ("d.md", "Invitation", None),
    ("e.md", "Guest list", None),
  ]
  let files = documents.map(d => ("/repo/kb/\{d.0}", offer(d.1)))
  files.push(
    (
      "/repo/.mission-control/dictionary/types.ttl",
      classes(
        "acme:PartnerInvitation a owl:Class ; rdfs:label \"Partner Invitation\" ; rdfs:subClassOf mc:Invitation . acme:RegionalOffer a owl:Class ; rdfs:label \"Regional offer\" ; rdfs:subClassOf acme:PartnerInvitation . acme:GuestList <http://www.w3.org/2004/02/skos/core#broader> mc:Invitation ; rdfs:label \"Guest list\" .",
      ),
    ),
  )
  let sources = sources_of([
    local_dictionary(),
    Bundle(bundle_source(repo_ws_id(), linux_path("/repo"), "kb")),
  ])
  let knowledge = DictTree(files).run(
    @core.inspect_workspace_knowledge(
      repo_ws_id(),
      linux_path("/repo"),
      sources,
    ),
  )
  assert_eq(knowledge.problems, [])
  assert_eq(knowledge.documents.length(), documents.length())
  for i, document in knowledge.documents {
    let (_, written, declared) = documents[i]
    assert_eq(document.concept_type, Some(written))
    assert_eq(
      document.declared_type.map(t => t.iri),
      declared.map(name => terms + name),
    )
    assert_eq(document.builtin_type, declared.map(_ => "Invitation"))
    assert_eq(
      document.type_names().iter().any(name => name == "Invitation"),
      written != "Guest list",
    )
    let reply : @app.WireKnowledgeDocument = @json.from_json(document.to_json())
    assert_eq(reply, document)
  }
}

///|
test "a declared class cannot take the name of a built-in invitation" {
  let types = load_types(
    [local_dictionary()],
    DictTree([
      (
        "/repo/.mission-control/dictionary/types.ttl",
        classes(
          "acme:Invitation a owl:Class ; rdfs:label \"invitation\" ; rdfs:subClassOf mc:Product .",
        ),
      ),
    ]),
  )
  assert_true(types.resolve("Invitation") is None)
  assert_true(
    @core.type_problem_texts(types).iter().any(p => p.contains("built-in type")),
  )
}
