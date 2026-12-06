///|
fn run_fake_dict_inquiry(
  inquiry : @core.Inquiry[@app.WorkspaceDictionary],
  files : Map[String, String],
  listings : Map[String, Array[String]],
) -> @app.WorkspaceDictionary {
  let mut cur = inquiry
  while true {
    match cur {
      Done(value) => return value
      Run(_, resume_fn) => cur = resume_fn(NotInstalled)
      Look(_, resume_fn) => cur = resume_fn(Folder)
      Names(path, resume_fn) => {
        let listing : @core.Listing = match listings.get(path.to_string()) {
          Some(entries) => Entries(ReadOnlyArray::from_array(entries))
          None => Missing
        }
        cur = resume_fn(listing)
      }
      ReadFile(path, resume_fn) | ReadFileUpTo(path, _, resume_fn) => {
        let text : @core.FileText = match files.get(path.to_string()) {
          Some(content) => Found(content)
          None => Missing
        }
        cur = resume_fn(text)
      }
      RealPath(path, resume_fn) => cur = resume_fn(Resolved(path))
    }
  } nobreak {
    abort("unreachable")
  }
}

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
test "inspect_workspace_dictionary loads local and mounted RDF graphs and runs prose audit" {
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
  let files : Map[String, String] = Map([
    ("/repo/.mission-control/dictionary/local.ttl", local_ttl),
    ("/org/pci-dict/org.ttl", org_ttl),
  ])
  let listings : Map[String, Array[String]] = Map([
    ("/repo/.mission-control/dictionary", ["local.ttl"]),
    ("/org/pci-dict", ["org.ttl"]),
  ])
  let dict = run_fake_dict_inquiry(
    @core.inspect_workspace_dictionary(ws_id, root, sources, intent),
    files,
    listings,
  )
  assert_eq(dict.graphs.length(), 2)
  assert_eq(dict.graphs[0].access, ReadWrite)
  assert_eq(dict.graphs[1].access, ReadOnly)
  assert_eq(dict.concepts.length(), 3)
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
