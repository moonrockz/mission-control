///|
test "merge_local_concept_turtle creates and merges SKOS concepts cleanly" {
  let first = @core.merge_local_concept_turtle(
    "",
    pref_label="Merchant Account",
    definition="Settlement account for a merchant.",
    alt_labels=["Merchant ID"],
  )
  assert_true(first.contains("Merchant Account"))
  let second = @core.merge_local_concept_turtle(
    first,
    pref_label="Idempotency Key",
    definition="Unique request key preventing duplicate charges.",
  )
  let ds = @rdf.parse_turtle(second)
  let concepts = @rdf.extract_skos_concepts(ds)
  assert_eq(concepts.length(), 2)
}

///|
test "merge_local_concept_turtle rejects blank labels and definitions" {
  let blank_label = try {
    let _ = @core.merge_local_concept_turtle(
      "",
      pref_label="   ",
      definition="Valid def",
    )
    false
  } catch {
    EmptyLabel => true
    _ => false
  }
  assert_true(blank_label)
  let blank_def = try {
    let _ = @core.merge_local_concept_turtle(
      "",
      pref_label="Valid Label",
      definition="   ",
    )
    false
  } catch {
    EmptyDefinition => true
    _ => false
  }
  assert_true(blank_def)
}

///|
test "Local and mounted Turtle glossaries loaded together" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:payments-11223344")
  let root = @core.FolderPath("/repo", Linux)
  let local_dict = @core.FolderPath("/repo/.mission-control/dictionary", Linux)
  let org_dict = @core.FolderPath("/org/pci-dict", Linux)
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [
      InTree({
        id: @app.SourceId("urn:mc:src:dict-11111111"),
        name: @app.SourceName("dictionary"),
        adapter: @app.AdapterId::dictionary(),
        role: Dictionary,
        location: Subpath(@app.TreePath(".mission-control/dictionary")),
        path: local_dict,
        access: ReadWrite,
        status: Available,
      }),
      Mounted(
        Resolved({
          id: @app.SourceId("urn:mc:src:pci-22222222"),
          name: @app.SourceName("pci-org"),
          kind: @app.MountKind::folder(),
          role: Dictionary,
          target: HostPath(org_dict),
          resolved_root: org_dict,
          access: ReadOnly,
          trust: UserMount,
          origin: @app.ConfigOrigin("/home/ada/.config/mission-control.toml"),
          status: Available,
        }),
      ),
    ],
    problems: [],
  }
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: "urn:mc:intent:mask-logs-11111111",
        slug: "mask-logs",
        title: "Mask Logs",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/mask-logs",
        task_progress: { completed: 0, total: 1, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Mask Logs",
              path: "openspec/changes/mask-logs/proposal.md",
              summary: "Redact CC# fields.",
              review: None,
              source_lines: [
                "# Mask Logs", "Never emit raw CC# values to logs.",
              ],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let local_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|local:idempotency-key a skos:Concept ;
    #|  skos:prefLabel "Idempotency Key" ;
    #|  skos:definition "Deduplication key." .
  let org_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix pci: <https://org.example/pci/> .
    #|pci:pan a skos:Concept ;
    #|  skos:prefLabel "Credit Card Number (PAN)" ;
    #|  skos:definition "Primary Account Number." .
    #|pci:cc-legacy a skos:Concept ;
    #|  skos:prefLabel "CC#" ;
    #|  owl:deprecated true ;
    #|  skos:related pci:pan .
  let tree = DictTree([
    ("/repo/.mission-control/dictionary/local.ttl", local_ttl),
    ("/org/pci-dict/org.ttl", org_ttl),
  ])
  let dict = tree.run(
    @core.inspect_workspace_dictionary(ws_id, root, sources, intent),
  )
  tree.assert_dictionary_reads()
  assert_eq(dict.graphs.length(), 3)
  assert_eq(dict.graphs[0].access, ReadWrite)
  assert_eq(dict.graphs[0].origin, Local)
  assert_eq(dict.graphs[1].access, ReadOnly)
  assert_eq(dict.graphs[1].origin, Mount)
  assert_eq(dict.graphs[2].id, "urn:mc:dict:intrinsic")
  assert_eq(dict.graphs[2].access, ReadOnly)
  assert_eq(dict.graphs[2].origin, Intrinsic)
  assert_eq(workspace_concepts(dict).length(), 3)
  assert_eq(dict.findings.length(), 1)
  assert_eq(dict.findings[0].kind, "deprecated_synonym")
  assert_eq(dict.findings[0].term, "CC#")
  assert_eq(dict.findings[0].suggested_label, "Credit Card Number (PAN)")
}

///|
test "merge_local_concept_turtle prevents slug collisions between distinct labels" {
  let ttl1 = @core.merge_local_concept_turtle(
    "",
    pref_label="Order ID",
    definition="Space-separated order identifier.",
  )
  let ttl2 = @core.merge_local_concept_turtle(
    ttl1,
    pref_label="Order-ID",
    definition="Hyphenated order identifier.",
  )
  let ds = @rdf.parse_turtle(ttl2)
  let concepts = @rdf.extract_skos_concepts(ds)
  assert_eq(concepts.length(), 2)
  assert_true(concepts.iter().any(c => c.pref_label() == "Order ID"))
  assert_true(concepts.iter().any(c => c.pref_label() == "Order-ID"))

  // Updating the exact same label replaces it in place without duplicating.
  let ttl3 = @core.merge_local_concept_turtle(
    ttl2,
    pref_label="Order ID",
    definition="Updated space-separated order identifier.",
  )
  let ds3 = @rdf.parse_turtle(ttl3)
  let concepts3 = @rdf.extract_skos_concepts(ds3)
  assert_eq(concepts3.length(), 2)
  assert_true(
    concepts3
    .iter()
    .any(c => c.definition() == "Updated space-separated order identifier."),
  )
}

///|
/// A fake file tree for dictionary inquiries. Each file path makes its parent
/// folders. `links` gives the real path of a path that is a symbolic link, and
/// of each path below a link to a folder. `looks` gives the `Look` answer of a
/// path. The runner records each read, so that tests can check the read limit.
priv struct DictTree {
  dirs : Map[String, Unit]
  files : Map[String, String]
  links : Map[String, @core.FolderPath]
  looks : Map[String, @core.Looked]
  too_large : Array[String]
  limited_reads : Array[(String, @core.ReadLimit)]
  standard_reads : Array[String]
  mut tool_calls : Int32
}

///|
fn DictTree::DictTree(
  files : Array[(String, String)],
  dirs~ : Array[String] = [],
  links~ : Array[(String, @core.FolderPath)] = [],
  looks~ : Array[(String, @core.Looked)] = [],
  too_large~ : Array[String] = [],
) -> DictTree {
  let dir_map : Map[String, Unit] = Map([])
  let add_parents = (path : String) => {
    let parts = path.split("/").map(p => p.to_owned()).collect()
    for i in 1..<parts.length() {
      let parent = parts[:i].iter().collect().join("/")
      dir_map.set(if parent.is_empty() { "/" } else { parent }, ())
    }
  }
  for dir in dirs {
    dir_map.set(dir, ())
    add_parents(dir)
  }
  let file_map : Map[String, String] = Map([])
  for file in files {
    file_map.set(file.0, file.1)
    add_parents(file.0)
  }
  {
    dirs: dir_map,
    files: file_map,
    links: Map::from_array(links),
    looks: Map::from_array(looks),
    too_large,
    limited_reads: [],
    standard_reads: [],
    tool_calls: 0,
  }
}

///|
fn DictTree::names(self : DictTree, path : String) -> @core.Listing {
  guard self.dirs.contains(path) else { return Missing }
  let prefix = if path == "/" { "/" } else { path + "/" }
  let children : Array[String] = []
  let add = (entry : String) => {
    if entry.has_prefix(prefix) && entry != prefix {
      let rest = entry[prefix.length():].to_owned()
      if !rest.contains("/") {
        children.push(rest)
      }
    }
  }
  for entry, _ in self.dirs {
    add(entry)
  }
  for entry, _ in self.files {
    add(entry)
  }
  Entries(ReadOnlyArray::from_array(children))
}

///|
fn DictTree::read(self : DictTree, path : String) -> @core.FileText {
  if self.too_large.contains(path) {
    return TooLarge
  }
  match self.files.get(path) {
    Some(text) => Found(text)
    None => Missing
  }
}

///|
/// The real path of a path: the target of a link, or the target of a link to
/// a folder plus the rest of the path.
fn DictTree::real_path(
  self : DictTree,
  path : @core.FolderPath,
) -> @core.FolderPath {
  let text = path.to_string()
  for link, target in self.links {
    if text == link {
      return target
    }
    if text.has_prefix(link + "/") {
      let rest = text[link.length() + 1:].to_owned()
      return @core.FolderPath::resolve(rest, target) catch { _ => path }
    }
  }
  path
}

///|
fn[T] DictTree::run(self : DictTree, inquiry : @core.Inquiry[T]) -> T {
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(_, next) => {
        self.tool_calls += 1
        step = next(NotInstalled)
      }
      Look(path, next) => {
        let text = path.to_string()
        let looked : @core.Looked = if self.looks.get(text) is Some(answer) {
          answer
        } else if self.dirs.contains(text) {
          Folder
        } else if self.files.contains(text) {
          File
        } else {
          Missing
        }
        step = next(looked)
      }
      Names(path, next) => step = next(self.names(path.to_string()))
      ReadFile(path, next) => {
        self.standard_reads.push(path.to_string())
        step = next(self.read(path.to_string()))
      }
      ReadFileUpTo(path, limit, next) => {
        self.limited_reads.push((path.to_string(), limit))
        step = next(self.read(path.to_string()))
      }
      RealPath(path, next) => step = next(Resolved(self.real_path(path)))
    }
  }
  panic()
}

///|
/// Checks that each dictionary file read used the 16 MiB limit, and that no
/// read used the standard step.
fn DictTree::assert_dictionary_reads(self : DictTree) -> Unit raise {
  assert_eq(self.standard_reads, [])
  assert_true(self.limited_reads.length() > 0)
  for read in self.limited_reads {
    assert_eq(read.1, @core.ReadLimit::dictionary())
  }
}

///|
/// The paths that the inquiry read.
fn DictTree::read_paths(self : DictTree) -> Array[String] {
  self.limited_reads.map(read => read.0)
}

///|
fn linux_path(text : String) -> @core.FolderPath raise {
  @core.FolderPath(text, Linux)
}

///|
fn empty_intent(ws_id : @app.WorkspaceId) -> @app.WorkspaceIntent {
  { workspace: ws_id, items: [], specs: [], diagnostics: [], }
}

///|
/// A bundle source. An empty `location` is the root of the container.
fn bundle_source(
  ws_id : @app.WorkspaceId,
  container_root : @core.FolderPath,
  location : String,
  container~ : @app.BundleContainer = Workspace,
  access~ : @app.SourceAccess = ReadWrite,
  status~ : @app.BundleStatus = Available,
) -> @core.DomainBundleSource raise {
  let (bundle_location, path, name) : (
    @app.BundleLocation,
    @core.FolderPath,
    String,
  ) = if location.is_empty() {
    (Root, container_root, "kb-root")
  } else {
    let tree_path = @app.TreePath(location)
    (
      Subpath(tree_path),
      container_root.join_tree(tree_path),
      tree_path.segments().last().unwrap_or("kb"),
    )
  }
  let source_name = @app.SourceName(name)
  {
    id: @core.source_id_bundle(ws_id, container, bundle_location, source_name),
    name: source_name,
    kind: Folder,
    container,
    location: bundle_location,
    path,
    access,
    status,
    found_by: [@app.StrategyId::declared()],
  }
}

///|
/// A resolved, available mount.
fn mount_source(
  name : String,
  root : @core.FolderPath,
  role~ : @app.SourceRole,
  access~ : @app.SourceAccess,
) -> @core.DomainResolvedMount raise {
  {
    id: @app.SourceId("urn:mc:src:\{name}-12345678"),
    name: @app.SourceName(name),
    kind: @app.MountKind::folder(),
    role,
    target: HostPath(root),
    resolved_root: root,
    access,
    trust: UserMount,
    origin: @app.ConfigOrigin("/home/ada/.config/mission-control.toml"),
    status: Available,
  }
}

///|
/// Runs `inspect_workspace_dictionary` for the workspace `/repo`.
fn inspect_repo(
  sources : Array[@core.DomainWorkspaceSource],
  tree : DictTree,
) -> @app.WorkspaceDictionary raise {
  let root = linux_path("/repo")
  let ws_id = @core.workspace_id_of(root)
  tree.run(
    @core.inspect_workspace_dictionary(
      ws_id,
      root,
      {
        workspace: ws_id,
        sources: ReadOnlyArray::from_array(sources),
        problems: [],
      },
      empty_intent(ws_id),
    ),
  )
}

///|
fn repo_ws_id() -> @app.WorkspaceId raise {
  @core.workspace_id_of(linux_path("/repo"))
}

///|
fn workspace_graphs(
  dict : @app.WorkspaceDictionary,
) -> Array[@app.WireDictionaryGraph] {
  dict.graphs.iter().filter(g => g.origin != Intrinsic).collect()
}

///|
fn workspace_concepts(
  dict : @app.WorkspaceDictionary,
) -> Array[@app.WireDictionaryConcept] {
  dict.concepts.iter().filter(c => c.origin != Intrinsic).collect()
}

///|
fn concept_iris(dict : @app.WorkspaceDictionary) -> Array[String] {
  let iris = workspace_concepts(dict).map(c => c.iri)
  iris.sort_by((a, b) => a.lexical_compare(b))
  iris
}

///|
fn find_concept(
  dict : @app.WorkspaceDictionary,
  iri : String,
) -> @app.WireDictionaryConcept raise {
  match dict.concepts.iter().find_first(c => c.iri == iri) {
    Some(concept) => concept
    None => fail("no concept \{iri}")
  }
}

///|
let currency_amount_rdf : String =
  #|<?xml version="1.0"?>
  #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
  #|         xmlns:rdfs="http://www.w3.org/2000/01/rdf-schema#"
  #|         xmlns:owl="http://www.w3.org/2002/07/owl#">
  #|  <owl:Class rdf:about="https://spec.edmcouncil.org/fibo/ontology/FND/Accounting/CurrencyAmount/CurrencyAmount">
  #|    <rdfs:label xml:lang="en">currency amount</rdfs:label>
  #|  </owl:Class>
  #|</rdf:RDF>

///|
let glossary_ttl : String =
  #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
  #|<https://example.org/glossary/Loan> a skos:Concept ;
  #|  skos:prefLabel "Loan"@en .

///|
test "FIBO in an OKF bundle at depth" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let tree = DictTree([
    ("/repo/kb/finance/index.md", "---\nokf_version: 0.3\n---\n# Finance\n"),
    (
      "/repo/kb/finance/fibo/FND/Accounting/CurrencyAmount.rdf", currency_amount_rdf,
    ),
    ("/repo/kb/finance/glossary.ttl", glossary_ttl),
  ])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(workspace_graphs(dict).length(), 1)
  assert_eq(dict.graphs[0].id, bundle.id.to_string())
  assert_eq(dict.graphs[0].name, "kb/finance")
  assert_eq(dict.graphs[0].origin, Bundle)
  assert_eq(dict.graphs[0].access, ReadOnly)
  assert_eq(dict.graphs[0].concept_count, 2)
  assert_eq(concept_iris(dict), [
    "https://example.org/glossary/Loan", "https://spec.edmcouncil.org/fibo/ontology/FND/Accounting/CurrencyAmount/CurrencyAmount",
  ])
  let fibo = find_concept(
    dict, "https://spec.edmcouncil.org/fibo/ontology/FND/Accounting/CurrencyAmount/CurrencyAmount",
  )
  assert_eq(fibo.kind, Class)
  assert_eq(fibo.pref_label, "currency amount")
  assert_eq(fibo.graph_id, bundle.id.to_string())
  assert_eq(fibo.access, ReadOnly)
  assert_eq(fibo.source_graph, None)
  tree.assert_dictionary_reads()
}

///|
test "Declared folder bundle with a dictionary" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "glossary")
  let terms =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<https://example.org/terms/Payment> a skos:Concept ;
    #|  skos:prefLabel "Payment" ;
    #|  skos:definition "A transfer of money." .
    #|<https://example.org/terms/Refund> a skos:Concept ;
    #|  skos:prefLabel "Refund" .
  let tree = DictTree([("/repo/glossary/terms.ttl", terms)])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(workspace_graphs(dict).length(), 1)
  assert_eq(dict.graphs[0].name, "glossary")
  assert_eq(dict.graphs[0].access, ReadOnly)
  assert_eq(workspace_concepts(dict).map(c => c.pref_label), [
    "Payment", "Refund",
  ])
  assert_eq(workspace_concepts(dict)[0].kind, Concept)
  assert_eq(workspace_concepts(dict)[0].definition, "A transfer of money.")
  tree.assert_dictionary_reads()
}

///|
test "Bundle in a knowledge base mount" {
  let mount_root = linux_path("/mnt/org-kb")
  let mount = mount_source(
    "org-kb",
    mount_root,
    role=KnowledgeBase,
    access=ReadWrite,
  )
  let bundle = bundle_source(
    repo_ws_id(),
    mount_root,
    "",
    container=Mount(mount.id),
    access=ReadWrite,
  )
  let org_jsonld =
    #|{
    #|  "@context": {"skos": "http://www.w3.org/2004/02/skos/core#"},
    #|  "@id": "#Team",
    #|  "@type": "skos:Concept",
    #|  "skos:prefLabel": "Team"
    #|}
  let tree = DictTree([("/mnt/org-kb/vocab/org.jsonld", org_jsonld)])
  let dict = inspect_repo([Mounted(Resolved(mount)), Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(workspace_graphs(dict).length(), 1)
  assert_eq(dict.graphs[0].id, bundle.id.to_string())
  assert_eq(dict.graphs[0].name, "org-kb:.")
  assert_eq(dict.graphs[0].origin_path, "org-kb:.")
  assert_eq(dict.graphs[0].access, ReadWrite)
  assert_eq(concept_iris(dict), [
    "https://mission-control.local/files/mount/org-kb/vocab/org.jsonld#Team",
  ])
  assert_eq(workspace_concepts(dict)[0].access, ReadWrite)
  tree.assert_dictionary_reads()
}

///|
test "Bundle in a mount subfolder has no host path in its origin" {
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
    "teams/finance",
    container=Mount(mount.id),
    access=ReadOnly,
  )
  let tree = DictTree([("/mnt/org-kb/teams/finance/glossary.ttl", glossary_ttl)])
  let dict = inspect_repo([Mounted(Resolved(mount)), Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(workspace_graphs(dict).length(), 1)
  assert_eq(dict.graphs[0].name, "org-kb:teams/finance")
  assert_eq(dict.graphs[0].origin_path, "org-kb:teams/finance")
}

///|
test "Dictionary files in subfolders and other formats" {
  let mount_root = linux_path("/org/pci-dict")
  let mount = mount_source(
    "pci-org",
    mount_root,
    role=Dictionary,
    access=ReadOnly,
  )
  let products_rdf =
    #|<?xml version="1.0"?>
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:skos="http://www.w3.org/2004/02/skos/core#">
    #|  <skos:Concept rdf:about="https://org.example/pci/Product">
    #|    <skos:prefLabel>Product</skos:prefLabel>
    #|  </skos:Concept>
    #|</rdf:RDF>
  let org_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<https://org.example/pci/pan> a skos:Concept ;
    #|  skos:prefLabel "PAN" .
  let tree = DictTree([
    ("/org/pci-dict/org.ttl", org_ttl),
    ("/org/pci-dict/terms/products.rdf", products_rdf),
  ])
  let dict = inspect_repo([Mounted(Resolved(mount))], tree)
  assert_eq(dict.problems, [])
  assert_eq(workspace_graphs(dict).length(), 1)
  assert_eq(dict.graphs[0].id, "urn:mc:dict:mount:pci-org")
  assert_eq(dict.graphs[0].concept_count, 2)
  assert_eq(concept_iris(dict), [
    "https://org.example/pci/Product", "https://org.example/pci/pan",
  ])
  assert_true(
    workspace_concepts(dict)
    .iter()
    .all(c => c.graph_id == "urn:mc:dict:mount:pci-org"),
  )
  tree.assert_dictionary_reads()
}

///|
test "Nested bundle files load once" {
  let root = linux_path("/repo")
  let ws_id = repo_ws_id()
  let root_bundle = bundle_source(ws_id, root, "")
  let finance = bundle_source(ws_id, root, "kb/finance")
  let openspec_path = linux_path("/repo/openspec")
  let openspec : @core.DomainInTreeSource = {
    id: @app.SourceId("urn:mc:src:openspec-12345678"),
    name: @app.SourceName("openspec"),
    adapter: @app.AdapterId::openspec(),
    role: Intent,
    location: Subpath(@app.TreePath("openspec")),
    path: openspec_path,
    access: ReadWrite,
    status: Available,
  }
  let top_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<https://example.org/top/Workspace> a skos:Concept ;
    #|  skos:prefLabel "Workspace" .
  let openspec_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<https://example.org/openspec/Change> a skos:Concept .
  let tree = DictTree([
    ("/repo/top.ttl", top_ttl),
    ("/repo/kb/finance/index.md", "# Finance\n"),
    ("/repo/kb/finance/glossary.ttl", glossary_ttl),
    ("/repo/openspec/specs/vocab.ttl", openspec_ttl),
  ])
  let dict = inspect_repo(
    [InTree(openspec), Bundle(root_bundle), Bundle(finance)],
    tree,
  )
  assert_eq(dict.problems, [])
  assert_eq(workspace_graphs(dict).map(g => g.name), [".", "kb/finance"])
  assert_eq(concept_iris(dict), [
    "https://example.org/glossary/Loan", "https://example.org/top/Workspace",
  ])
  let loan = find_concept(dict, "https://example.org/glossary/Loan")
  assert_eq(loan.graph_id, finance.id.to_string())
  assert_eq(tree.read_paths(), [
    "/repo/top.ttl", "/repo/kb/finance/glossary.ttl",
  ])
  tree.assert_dictionary_reads()
}

///|
test "A dictionary mount that is also a bundle loads its files once, into the dictionary graph" {
  let mount_root = linux_path("/mnt/finance")
  let mount = mount_source(
    "finance",
    mount_root,
    role=Dictionary,
    access=ReadOnly,
  )
  // The mount root has an OKF index, so discovery also gives a bundle there.
  let bundle = bundle_source(
    repo_ws_id(),
    mount_root,
    "",
    container=Mount(mount.id),
    access=ReadOnly,
  )
  let tree = DictTree([
    ("/mnt/finance/index.md", "# Finance\n"),
    ("/mnt/finance/glossary.ttl", glossary_ttl),
  ])
  // The order of the sources does not change the owner.
  let mounted = @core.DomainWorkspaceSource::Mounted(Resolved(mount))
  let found = @core.DomainWorkspaceSource::Bundle(bundle)
  for sources in [[mounted, found], [found, mounted]] {
    let dict = inspect_repo(sources, tree)
    assert_eq(dict.problems, [])
    assert_eq(workspace_graphs(dict).map(g => g.id), [
      "urn:mc:dict:mount:finance",
    ])
    assert_eq(concept_iris(dict), ["https://example.org/glossary/Loan"])
  }
}

///|
test "Symbolic link out of the workspace" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let tree = DictTree(
    [
      ("/repo/kb/finance/external.ttl", glossary_ttl),
      ("/repo/kb/finance/glossary.ttl", glossary_ttl),
    ],
    links=[("/repo/kb/finance/external.ttl", linux_path("/outside/secret.ttl"))],
  )
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [
    "kb/finance/external.ttl: skipped (outside the source root)",
  ])
  assert_eq(tree.read_paths(), ["/repo/kb/finance/glossary.ttl"])
  assert_eq(workspace_concepts(dict).length(), 1)
  tree.assert_dictionary_reads()
}

///|
test "Symbolic link out of a mount" {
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
    "",
    container=Mount(mount.id),
    access=ReadOnly,
  )
  let tree = DictTree(
    [
      ("/mnt/org-kb/terms/shared.ttl", glossary_ttl),
      ("/mnt/org-kb/terms/own.ttl", glossary_ttl),
      ("/repo/shared.ttl", glossary_ttl),
    ],
    links=[("/mnt/org-kb/terms/shared.ttl", linux_path("/repo/shared.ttl"))],
  )
  let dict = inspect_repo([Mounted(Resolved(mount)), Bundle(bundle)], tree)
  assert_eq(dict.problems, [
    "org-kb:./terms/shared.ttl: skipped (outside the source root)",
  ])
  assert_eq(tree.read_paths(), ["/mnt/org-kb/terms/own.ttl"])
  tree.assert_dictionary_reads()
}

///|
test "Relative IRI in RDF/XML" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let terms_rdf =
    #|<?xml version="1.0"?>
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:owl="http://www.w3.org/2002/07/owl#">
    #|  <owl:Class rdf:about="#Loan"/>
    #|</rdf:RDF>
  let tree = DictTree([("/repo/kb/finance/terms.rdf", terms_rdf)])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(concept_iris(dict), [
    "https://mission-control.local/files/workspace/kb/finance/terms.rdf#Loan",
  ])
  tree.assert_dictionary_reads()
}

///|
test "Syntax error in one file" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let bad_rdf =
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:owl="http://www.w3.org/2002/07/owl#">
    #|
    #|  <owl:Class rdf:about="https://example.org/Loan">
    #|
    #|</rdf:RDF>
  let tree = DictTree([
    ("/repo/kb/finance/bad.rdf", bad_rdf),
    ("/repo/kb/finance/good.ttl", glossary_ttl),
  ])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [
    "kb/finance/bad.rdf: RDF/XML parse error on line 4: InvalidSyntax(end tag mismatch: expected </owl:Class>, found </rdf:RDF>)",
  ])
  assert_eq(concept_iris(dict), ["https://example.org/glossary/Loan"])
  tree.assert_dictionary_reads()
}

///|
test "Remote JSON-LD context" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let org_jsonld =
    #|{
    #|  "@context": "https://schema.org/",
    #|  "@id": "https://example.org/org",
    #|  "name": "Org"
    #|}
  let tree = DictTree([("/repo/kb/finance/org.jsonld", org_jsonld)])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [
    "kb/finance/org.jsonld: JSON-LD remote context https://schema.org/ not loaded",
  ])
  assert_eq(tree.tool_calls, 0)
  assert_eq(tree.read_paths(), ["/repo/kb/finance/org.jsonld"])
  tree.assert_dictionary_reads()
}

///|
test "OWL class entry" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let loan_ttl =
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix ex: <https://example.org/> .
    #|ex:Loan a owl:Class ; rdfs:label "loan"@en .
  let tree = DictTree([("/repo/kb/finance/loan.ttl", loan_ttl)])
  let dict = inspect_repo([Bundle(bundle)], tree)
  let loan = find_concept(dict, "https://example.org/Loan")
  assert_eq(loan.kind, Class)
  assert_eq(loan.pref_label, "loan")
  assert_true(
    loan.turtle.contains("owl#Class") || loan.turtle.contains("owl:Class"),
  )
  tree.assert_dictionary_reads()
}

///|
test "Named graph in a TriG file" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let terms_trig =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix ex: <https://example.org/> .
    #|ex:Fee a skos:Concept ; skos:prefLabel "Fee" .
    #|<https://example.org/lending> {
    #|  ex:Loan a skos:Concept ; skos:prefLabel "Loan" .
    #|}
  let tree = DictTree([("/repo/kb/finance/terms.trig", terms_trig)])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  let loan = find_concept(dict, "https://example.org/Loan")
  assert_eq(loan.graph_id, bundle.id.to_string())
  assert_eq(loan.source_graph, Some("https://example.org/lending"))
  let fee = find_concept(dict, "https://example.org/Fee")
  assert_eq(fee.graph_id, bundle.id.to_string())
  assert_eq(fee.source_graph, None)
  tree.assert_dictionary_reads()
}

///|
test "same blank label in two files gives two nodes" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let a_ttl =
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix ex: <https://example.org/> .
    #|ex:A a owl:Class ; rdfs:subClassOf _:b0 .
    #|_:b0 a owl:Restriction ; owl:onProperty ex:p1 .
  let b_ttl =
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix ex: <https://example.org/> .
    #|ex:A rdfs:subClassOf _:b0 .
    #|_:b0 a owl:Restriction ; owl:onProperty ex:p2 .
  let c_trig =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix ex: <https://example.org/> .
    #|_:g { ex:X a skos:Concept . }
  let d_trig =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix ex: <https://example.org/> .
    #|_:g { ex:Y a skos:Concept . }
  let tree = DictTree([
    ("/repo/kb/finance/a.ttl", a_ttl),
    ("/repo/kb/finance/b.ttl", b_ttl),
    ("/repo/kb/finance/c.trig", c_trig),
    ("/repo/kb/finance/d.trig", d_trig),
  ])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  let class_a = find_concept(dict, "https://example.org/A")
  let snippet = @rdf.parse_turtle(class_a.turtle)
  let restrictions : Array[@rdf.ObjectTerm] = []
  for quad in snippet.quads() {
    if quad.predicate() == @rdf.Iri::rdfs_sub_class_of() &&
      !restrictions.contains(quad.object()) {
      restrictions.push(quad.object())
    }
  }
  assert_eq(restrictions.length(), 2)
  assert_true(restrictions.iter().all(o => o is BlankObject(_)))
  let x = find_concept(dict, "https://example.org/X")
  let y = find_concept(dict, "https://example.org/Y")
  guard x.source_graph is Some(x_graph) && y.source_graph is Some(y_graph) else {
    fail("expected blank source graphs")
  }
  assert_true(x_graph.has_prefix("_:"))
  assert_true(y_graph.has_prefix("_:"))
  assert_true(x_graph != y_graph)
  tree.assert_dictionary_reads()
}

///|
test "base IRI with spaces and non-ASCII" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let money_ttl =
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|<#X> a owl:Class .
  let tree = DictTree([("/repo/kb/finance/Währung/Geld Betrag.ttl", money_ttl)])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(concept_iris(dict), [
    "https://mission-control.local/files/workspace/kb/finance/W%C3%A4hrung/Geld%20Betrag.ttl#X",
  ])
  tree.assert_dictionary_reads()
}

///|
test "bundle without RDF files gives no graph" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/notes")
  let tree = DictTree([
    ("/repo/kb/notes/index.md", "---\nokf_version: 0.3\n---\n# Notes\n"),
    ("/repo/kb/notes/meeting.md", "# Meeting\n"),
  ])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(workspace_graphs(dict), [])
  assert_eq(workspace_concepts(dict), [])
  assert_eq(dict.graphs.length(), 1)
  assert_eq(dict.graphs[0].id, "urn:mc:dict:intrinsic")
  assert_eq(dict.graphs[0].origin, Intrinsic)
  assert_eq(dict.problems, [])
  assert_eq(tree.limited_reads, [])
  assert_eq(tree.standard_reads, [])
}

///|
test "walk skips node_modules and hidden folders" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let tree = DictTree([
    ("/repo/kb/finance/glossary.ttl", glossary_ttl),
    ("/repo/kb/finance/node_modules/pkg/x.ttl", glossary_ttl),
    ("/repo/kb/finance/.cache/y.ttl", glossary_ttl),
    ("/repo/kb/finance/.hidden.ttl", glossary_ttl),
    ("/repo/kb/finance/_build/z.ttl", glossary_ttl),
    ("/repo/kb/finance/target/w.ttl", glossary_ttl),
    ("/repo/kb/finance/notes.txt", "not RDF"),
  ])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(tree.read_paths(), ["/repo/kb/finance/glossary.ttl"])
  assert_eq(workspace_concepts(dict).length(), 1)
  tree.assert_dictionary_reads()
}

///|
test "file limit" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/big")
  let files : Array[(String, String)] = []
  for i in 0..<4097 {
    let name = "f" + (10000 + i).to_string()
    files.push(
      (
        "/repo/kb/big/\{name}.nt",
        "<https://example.org/\{name}> <http://www.w3.org/1999/02/22-rdf-syntax-ns#type> <http://www.w3.org/2004/02/skos/core#Concept> .\n",
      ),
    )
  }
  let tree = DictTree(files)
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, ["kb/big: stopped at 4096 RDF files"])
  assert_eq(workspace_concepts(dict).length(), 4096)
  assert_eq(tree.limited_reads.length(), 4096)
  assert_false(tree.read_paths().contains("/repo/kb/big/f14096.nt"))
  tree.assert_dictionary_reads()
}

///|
test "file over 16 MiB is skipped" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let tree = DictTree(
    [
      ("/repo/kb/finance/fibo.rdf", currency_amount_rdf),
      ("/repo/kb/finance/glossary.ttl", glossary_ttl),
    ],
    too_large=["/repo/kb/finance/fibo.rdf"],
  )
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, ["kb/finance/fibo.rdf: skipped (exceeds 16 MiB)"])
  assert_eq(concept_iris(dict), ["https://example.org/glossary/Loan"])
  tree.assert_dictionary_reads()
}

///|
test "walk stops at folder depth 32" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/deep")
  let mut folder = "/repo/kb/deep"
  for level in 1..<=31 {
    folder = folder + "/d\{level}"
  }
  let level_31 = folder + "/a.ttl"
  let level_32 = folder + "/d32/b.ttl"
  let level_33 = folder + "/d32/d33/c.ttl"
  let tree = DictTree([
    (level_31, glossary_ttl),
    (level_32, glossary_ttl),
    (level_33, glossary_ttl),
  ])
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, ["kb/deep: stopped at folder depth 32"])
  assert_eq(tree.read_paths(), [level_31, level_32])
  tree.assert_dictionary_reads()
}

///|
test "folder link into another bundle loads the file once" {
  let root = linux_path("/repo")
  let finance = bundle_source(repo_ws_id(), root, "kb/finance")
  let ops = bundle_source(repo_ws_id(), root, "kb/ops")
  let ops_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<https://example.org/ops/Incident> a skos:Concept .
  let tree = DictTree(
    [
      ("/repo/kb/finance/glossary.ttl", glossary_ttl),
      ("/repo/kb/ops/fin/glossary.ttl", glossary_ttl),
      ("/repo/kb/ops/ops.ttl", ops_ttl),
    ],
    links=[("/repo/kb/ops/fin", linux_path("/repo/kb/finance"))],
  )
  let dict = inspect_repo([Bundle(finance), Bundle(ops)], tree)
  assert_eq(dict.problems, [])
  assert_eq(tree.read_paths(), [
    "/repo/kb/finance/glossary.ttl", "/repo/kb/ops/ops.ttl",
  ])
  let loans = dict.concepts
    .iter()
    .filter(c => c.iri == "https://example.org/glossary/Loan")
    .collect()
  assert_eq(loans.length(), 1)
  assert_eq(loans[0].graph_id, finance.id.to_string())
  tree.assert_dictionary_reads()
}

///|
test "file link into another bundle is skipped" {
  let root = linux_path("/repo")
  let finance = bundle_source(repo_ws_id(), root, "kb/finance")
  let ops = bundle_source(repo_ws_id(), root, "kb/ops")
  let ops_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<https://example.org/ops/Incident> a skos:Concept .
  let tree = DictTree(
    [
      ("/repo/kb/finance/glossary.ttl", glossary_ttl),
      ("/repo/kb/ops/loan.ttl", glossary_ttl),
      ("/repo/kb/ops/ops.ttl", ops_ttl),
    ],
    links=[
      ("/repo/kb/ops/loan.ttl", linux_path("/repo/kb/finance/glossary.ttl")),
    ],
  )
  let dict = inspect_repo([Bundle(finance), Bundle(ops)], tree)
  assert_eq(dict.problems, [])
  assert_eq(tree.read_paths(), [
    "/repo/kb/finance/glossary.ttl", "/repo/kb/ops/ops.ttl",
  ])
  assert_eq(workspace_graphs(dict).map(g => g.concept_count), [1, 1])
  tree.assert_dictionary_reads()
}

///|
test "file reached twice in one source is read once" {
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let restriction_ttl =
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix ex: <https://example.org/> .
    #|ex:A a owl:Class ; rdfs:subClassOf [ a owl:Restriction ; owl:onProperty ex:p ] .
  let tree = DictTree(
    [
      ("/repo/kb/finance/alias.ttl", restriction_ttl),
      ("/repo/kb/finance/restriction.ttl", restriction_ttl),
      ("/repo/kb/finance/a-link/t.ttl", glossary_ttl),
      ("/repo/kb/finance/terms/t.ttl", glossary_ttl),
    ],
    links=[
      (
        "/repo/kb/finance/alias.ttl",
        linux_path("/repo/kb/finance/restriction.ttl"),
      ),
      ("/repo/kb/finance/a-link", linux_path("/repo/kb/finance/terms")),
    ],
  )
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(tree.read_paths(), [
    "/repo/kb/finance/restriction.ttl", "/repo/kb/finance/terms/t.ttl",
  ])
  let class_a = find_concept(dict, "https://example.org/A")
  let snippet = @rdf.parse_turtle(class_a.turtle)
  assert_eq(
    snippet
    .quads()
    .iter()
    .filter(q => q.predicate() == @rdf.Iri::rdfs_sub_class_of())
    .count(),
    1,
  )
  tree.assert_dictionary_reads()
}

///|
test "entry that cannot be checked gives a problem" {
  // A folder or a file with another extension can hold or be an RDF file,
  // so each entry that cannot be checked gives a problem. A missing entry
  // gives no problem.
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let tree = DictTree(
    [
      ("/repo/kb/finance/glossary.ttl", glossary_ttl),
      ("/repo/kb/finance/gone.ttl", glossary_ttl),
      ("/repo/kb/finance/notes.md", "# Notes\n"),
      ("/repo/kb/finance/slow.owl", currency_amount_rdf),
      ("/repo/kb/finance/slow2.ttl", glossary_ttl),
      ("/repo/kb/finance/slowdir/terms.ttl", glossary_ttl),
    ],
    looks=[
      ("/repo/kb/finance/gone.ttl", Missing),
      ("/repo/kb/finance/notes.md", Failed("share offline")),
      ("/repo/kb/finance/slow.owl", Failed("share offline")),
      ("/repo/kb/finance/slow2.ttl", TimedOut),
      ("/repo/kb/finance/slowdir", TimedOut),
    ],
  )
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [
    "kb/finance/notes.md: cannot read (share offline)", "kb/finance/slow.owl: cannot read (share offline)",
    "kb/finance/slow2.ttl: cannot read (timed out)", "kb/finance/slowdir: cannot read (timed out)",
  ])
  assert_eq(tree.read_paths(), ["/repo/kb/finance/glossary.ttl"])
  tree.assert_dictionary_reads()
}

///|
test "a file link is read at its real path" {
  // The walk does not enter the hidden folder, so the link is the only
  // location of the file. The base IRI keeps the path of the link.
  let root = linux_path("/repo")
  let bundle = bundle_source(repo_ws_id(), root, "kb/finance")
  let relative_ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<#Loan> a skos:Concept .
  let tree = DictTree(
    [
      ("/repo/kb/finance/loan.ttl", relative_ttl),
      ("/repo/kb/finance/.store/loan-v2.ttl", relative_ttl),
    ],
    links=[
      (
        "/repo/kb/finance/loan.ttl",
        linux_path("/repo/kb/finance/.store/loan-v2.ttl"),
      ),
    ],
  )
  let dict = inspect_repo([Bundle(bundle)], tree)
  assert_eq(dict.problems, [])
  assert_eq(tree.read_paths(), ["/repo/kb/finance/.store/loan-v2.ttl"])
  assert_eq(concept_iris(dict), [
    "https://mission-control.local/files/workspace/kb/finance/loan.ttl#Loan",
  ])
  tree.assert_dictionary_reads()
}

///|
fn audit_concept(
  name : String,
  label : String,
  alt_labels~ : Array[String] = [],
  deprecated~ : Bool = false,
  related~ : Array[String] = [],
) -> @app.WireDictionaryConcept {
  {
    iri: "https://example.org/\{name}",
    kind: Concept,
    source_graph: None,
    graph_id: "urn:mc:dict:local",
    graph_name: "Local Dictionary",
    origin: Local,
    access: ReadWrite,
    pref_label: label,
    definition: "",
    alt_labels: ReadOnlyArray::from_array(alt_labels),
    deprecated,
    broader: [],
    narrower: [],
    related: ReadOnlyArray::from_array(
      related.map(r => "https://example.org/\{r}"),
    ),
    exact_matches: [],
    different_from: [],
    builtin_ancestor: None,
    constraints: [],
    turtle: "",
    jsonld: "",
  }
}

///|
fn audit_document(
  path : String,
  lines : Array[String],
) -> @app.WirePacketDocument {
  {
    step: 1,
    role: Proposal,
    title: path,
    path,
    summary: "",
    review: None,
    source_lines: ReadOnlyArray::from_array(lines),
    requirements: [],
    tasks: [],
  }
}

///|
test "prose term audit findings" {
  let ws_id = repo_ws_id()
  let concepts : Array[@app.WireDictionaryConcept] = [
    audit_concept("cc", "CC#", alt_labels=["Card No", "x"], deprecated=true, related=[
      "pan",
    ]),
    audit_concept("pan", "Credit Card Number (PAN)", alt_labels=[
      "PAN", "Primary Account Number",
    ]),
    audit_concept("key", "Idempotency Key"),
    audit_concept("old", "Old Term", deprecated=true),
    audit_concept("ledger", "Ledger", alt_labels=["Book", " Book "]),
  ]
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: "urn:mc:intent:audit-11111111",
        slug: "audit",
        title: "Audit",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/audit",
        task_progress: { completed: 0, total: 1, },
        packet: {
          documents: [
            audit_document("proposal.md", [
              "Never emit raw cc# values.", "", "The card no is secret.", "x marks the spot.",
              "Store the PAN here.", "The Credit Card Number (PAN) is a PAN.", "Use the OLD TERM.",
              "Write it in the book.", "Never emit cc# again.",
            ]),
            audit_document("design.md", [
              "The PAN again.", "An idempotency key.",
            ]),
          ],
        },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let findings = @core.audit_intent_prose(
    ReadOnlyArray::from_array(concepts),
    intent,
  )
  assert_eq(
    findings
    .iter()
    .map(f => {
      (f.id, f.kind, f.term, f.suggested_label, f.document_path, f.excerpt)
    })
    .collect(),
    [
      (
        "audit-1", "deprecated_synonym", "CC#", "Credit Card Number (PAN)", "proposal.md",
        "Never emit raw cc# values.",
      ),
      (
        "audit-2", "deprecated_synonym", "Card No", "Credit Card Number (PAN)", "proposal.md",
        "The card no is secret.",
      ),
      (
        "audit-3", "synonym_normalization", "PAN", "Credit Card Number (PAN)", "proposal.md",
        "Store the PAN here.",
      ),
      (
        "audit-4", "deprecated_synonym", "Old Term", "Old Term", "proposal.md", "Use the OLD TERM.",
      ),
      (
        "audit-5", "synonym_normalization", "Book", "Ledger", "proposal.md", "Write it in the book.",
      ),
      (
        "audit-6", "synonym_normalization", "PAN", "Credit Card Number (PAN)", "design.md",
        "The PAN again.",
      ),
    ],
  )
}

///|
test "Task 3.1: embedded mc: intrinsic vocabulary parses classes, properties, and mc:/dcterms: prefixes" {
  let terms = @core.intrinsic_vocabulary_terms()
  let class_iris = terms
    .iter()
    .filter(t => t.kind() == Class)
    .map(t => t.iri().as_str())
    .collect()
  for
    expected in [
      "urn:mc:vocab#Resource", "urn:mc:vocab#KnowledgeBundle", "urn:mc:vocab#Product",
      "urn:mc:vocab#ProductSuite", "urn:mc:vocab#Component", "urn:mc:vocab#Charter",
      "urn:mc:vocab#RequirementsDocument", "urn:mc:vocab#Connection", "urn:mc:vocab#Account",
      "urn:mc:vocab#Individual", "urn:mc:vocab#Principal", "urn:mc:vocab#VerifiedExternalIdentity",
      "urn:mc:vocab#DefaultPersona", "urn:mc:vocab#FeedbackWave", "urn:mc:vocab#FeedbackHandoff",
      "urn:mc:vocab#ImprovementObservation", "urn:mc:vocab#Learning", "urn:mc:vocab#LearningRevision",
      "urn:mc:vocab#ImprovementPlan", "urn:mc:vocab#User", "urn:mc:vocab#Invitation",
    ] {
    assert_true(class_iris.contains(expected), msg="missing class \{expected}")
  }
  let prop_iris = terms
    .iter()
    .filter(t => t.kind() == Property)
    .map(t => t.iri().as_str())
    .collect()
  assert_true(prop_iris.contains("urn:mc:vocab#version"))
  assert_true(prop_iris.contains("urn:mc:vocab#owner"))
  let (graph, concepts) = @core.intrinsic_dictionary_entries()
  assert_eq(graph.id, "urn:mc:dict:intrinsic")
  assert_eq(graph.origin, Intrinsic)
  assert_eq(graph.access, ReadOnly)
  let owner = concepts
    .iter()
    .find_first(c => c.iri == "urn:mc:vocab#owner")
    .unwrap()
  assert_true(owner.turtle.contains("mc:owner"))
  assert_true(owner.turtle.contains("dcterms:creator"))
  assert_true(
    owner.jsonld.contains("mc:") || owner.jsonld.contains("urn:mc:vocab#"),
  )
}

///|
test "Task 3.2: intrinsic graph coexists with local mc:ProductSuite subclass and is excluded from Prose Term Audit" {
  let root = linux_path("/repo")
  let ws_id = repo_ws_id()
  let local_dict = linux_path("/repo/.mission-control/dictionary")
  let local_src : @core.DomainWorkspaceSource = InTree({
    id: @app.SourceId("urn:mc:src:dict-local-1"),
    name: @app.SourceName("dictionary"),
    adapter: @app.AdapterId::dictionary(),
    role: Dictionary,
    location: Subpath(@app.TreePath(".mission-control/dictionary")),
    path: local_dict,
    access: ReadWrite,
    status: Available,
  })
  let custom_ttl =
    #|@prefix mc: <urn:mc:vocab#> .
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|local:EnterpriseSuite a rdfs:Class ;
    #|  rdfs:subClassOf mc:ProductSuite ;
    #|  rdfs:label "Enterprise Suite" .
    #|local:VisitingReviewer a rdfs:Class ;
    #|  rdfs:subClassOf mc:User ;
    #|  rdfs:label "Visiting reviewer" .
  let tree = DictTree([
    ("/repo/.mission-control/dictionary/local.ttl", custom_ttl),
  ])
  let intent : @app.WorkspaceIntent = {
    workspace: ws_id,
    items: [
      {
        id: "urn:mc:intent:product-prose",
        slug: "product-prose",
        title: "Product Prose",
        adapter: @app.AdapterId::openspec(),
        stage: "implement",
        status: Active,
        origin_path: "openspec/changes/product-prose",
        task_progress: { completed: 0, total: 1, },
        packet: {
          documents: [
            {
              step: 1,
              role: Proposal,
              title: "Product Prose",
              path: "openspec/changes/product-prose/proposal.md",
              summary: "Mentions Product, Product Suite, Component, Charter, and Owner.",
              review: None,
              source_lines: [
                "Each Product and Component has a Charter and Owner.",
              ],
              requirements: [],
              tasks: [],
            },
          ],
        },
      },
    ],
    specs: [],
    diagnostics: [],
  }
  let dict = tree.run(
    @core.inspect_workspace_dictionary(
      ws_id,
      root,
      { workspace: ws_id, sources: [local_src], problems: [], },
      intent,
    ),
  )
  assert_true(dict.graphs.iter().any(g => g.origin == Local))
  assert_true(dict.graphs.iter().any(g => g.origin == Intrinsic))
  let sub = find_concept(
    dict, "https://mission-control.local/dict/EnterpriseSuite",
  )
  assert_eq(sub.origin, Local)
  assert_true(sub.broader.contains("urn:mc:vocab#ProductSuite"))
  // Follow a workspace-defined role to its built-in meaning in Knowledge.
  let visitor = find_concept(
    dict, "https://mission-control.local/dict/VisitingReviewer",
  )
  assert_eq(visitor.broader, ["urn:mc:vocab#User"])
  let user = find_concept(dict, visitor.broader[0])
  assert_eq(user.origin, Intrinsic)
  assert_eq(user.pref_label, "User")
  assert_eq(
    user.definition,
    "A person using Mission Control, including before sign-in. Being a User grants no permissions.",
  )
  assert_true(user.broader.is_empty())
  // Even if an Intrinsic concept were marked deprecated or had alt_labels,
  // audit_intent_prose must skip Intrinsic concepts.
  let fake_intrinsic : @app.WireDictionaryConcept = {
    ..audit_concept("mc-prod", "Product", alt_labels=["Prod"], deprecated=true),
    origin: Intrinsic,
    graph_id: "urn:mc:dict:intrinsic",
  }
  assert_eq(@core.audit_intent_prose([fake_intrinsic], intent), [])
  assert_eq(dict.findings, [])
}

///|
test "merge_local_concept_turtle preserves skos:exactMatch, owl:differentFrom, and dcterms:isReplacedBy on upsert" {
  let initial =
    #|@prefix dcterms: <http://purl.org/dc/terms/> .
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|@prefix gov: <https://moonrockz.org/standards/governance#> .
    #|
    #|local:capability a skos:Concept ;
    #|    skos:prefLabel "Capability"@en ;
    #|    skos:definition "Original definition."@en ;
    #|    skos:exactMatch gov:capability ;
    #|    owl:differentFrom <https://example.org/other#capability> ;
    #|    dcterms:isReplacedBy <https://example.org/v2#capability> .
    #|
  let merged = @core.merge_local_concept_turtle(
    initial,
    pref_label="Capability",
    definition="Updated definition.",
    alt_labels=["Product Capability"],
  )
  assert_true(merged.contains("Updated definition."))
  assert_true(merged.contains("Product Capability"))
  assert_true(
    merged.contains("https://moonrockz.org/standards/governance#capability"),
  )
  assert_true(merged.contains("https://example.org/other#capability"))
  assert_true(merged.contains("https://example.org/v2#capability"))
}
