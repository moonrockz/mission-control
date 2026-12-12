// Tests for the parts of the dictionary commands in the pure core: the one
// Prose Term Audit, the edits of a Turtle file, and the inquiries that need
// files.

///|
/// A fake file tree in which an entry that does not exist has no real path.
/// `links` gives the target of a symbolic link.
priv struct StrictTree {
  files : Map[String, String]
  dirs : Map[String, Unit]
  links : Map[String, String]
  unreadable : Array[String]
}

///|
fn StrictTree::StrictTree(
  files : Array[(String, String)],
  dirs~ : Array[String] = [],
  links~ : Array[(String, String)] = [],
  unreadable~ : Array[String] = [],
) -> StrictTree {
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
  for file in files {
    add_parents(file.0)
  }
  for link in links {
    add_parents(link.0)
  }
  {
    files: Map::from_array(files),
    dirs: dir_map,
    links: Map::from_array(links),
    unreadable,
  }
}

///|
/// The path with each link replaced by its target.
fn StrictTree::follow(self : StrictTree, path : String) -> String {
  let mut current = path
  for _ in 0..<8 {
    let mut changed = false
    for link, target in self.links {
      if current == link {
        current = target
        changed = true
        break
      }
      if current.has_prefix(link + "/") {
        current = target + current[link.length():].to_owned()
        changed = true
        break
      }
    }
    if !changed {
      break
    }
  }
  current
}

///|
fn StrictTree::real_path(
  self : StrictTree,
  path : @core.FolderPath,
) -> @core.RealPathAnswer {
  let real = self.follow(path.to_string())
  if self.files.contains(real) || self.dirs.contains(real) {
    Resolved(@core.FolderPath(real, Linux)) catch {
      _ => Failed("not a path")
    }
  } else {
    Missing
  }
}

///|
fn StrictTree::look(self : StrictTree, path : @core.FolderPath) -> @core.Looked {
  let real = self.follow(path.to_string())
  if self.dirs.contains(real) {
    Folder
  } else if self.files.contains(real) {
    File
  } else {
    Missing
  }
}

///|
fn StrictTree::names(
  self : StrictTree,
  path : @core.FolderPath,
) -> @core.Listing {
  let real = self.follow(path.to_string())
  guard self.dirs.contains(real) else { return Missing }
  let prefix = if real == "/" { "/" } else { real + "/" }
  let children : Array[String] = []
  let add = (entry : String) => {
    if entry.has_prefix(prefix) && entry != prefix {
      let rest = entry[prefix.length():].to_owned()
      if !rest.contains("/") && !children.contains(rest) {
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
  for entry, _ in self.links {
    add(entry)
  }
  Entries(ReadOnlyArray::from_array(children))
}

///|
fn[T] StrictTree::run(self : StrictTree, inquiry : @core.Inquiry[T]) -> T {
  let read = (path : @core.FolderPath) => {
    let real = self.follow(path.to_string())
    if self.unreadable.contains(real) {
      @core.FileText::Failed("Permission denied")
    } else {
      match self.files.get(real) {
        Some(text) => Found(text)
        None => Missing
      }
    }
  }
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(_, next) => step = next(NotInstalled)
      Look(path, next) => step = next(self.look(path))
      Names(path, next) => step = next(self.names(path))
      ReadFile(path, next) => step = next(read(path))
      ReadFileUpTo(path, _, next) => step = next(read(path))
      RealPath(path, next) => step = next(self.real_path(path))
    }
  }
  panic()
}

///|
/// The path of a file of the local dictionary folder of `/repo`.
fn dict_file(name : String) -> String {
  "/repo/.mission-control/dictionary/\{name}"
}

///|
fn local_dictionary_source() -> @core.DomainWorkspaceSource raise {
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
/// Loads the dictionary of `/repo` with its local dictionary folder and the
/// other sources.
fn load_repo(
  tree : StrictTree,
  others~ : Array[@core.DomainWorkspaceSource] = [],
) -> @core.LoadedDictionary raise {
  let root = linux_path("/repo")
  let ws_id = repo_ws_id()
  tree.run(
    @core.load_workspace_dictionary(
      ws_id,
      root,
      {
        workspace: ws_id,
        sources: ReadOnlyArray::from_array([local_dictionary_source()] + others),
        problems: [],
      },
      empty_intent(ws_id),
    ),
  )
}

///|
/// The dictionary of `/repo` with one text in `local.ttl`.
fn load_local(text : String) -> @core.LoadedDictionary raise {
  load_repo(StrictTree([(dict_file("local.ttl"), text)]))
}

///|
fn file_path(text : String) -> @core.DictionaryFilePath raise {
  @core.DictionaryFilePath(text)
}

///|
/// A text of a dictionary command.
fn txt(text : String) -> @core.DictionaryText raise {
  @core.DictionaryText(text)
}

///|
/// The edit `add` from texts that are not blank.
fn add_edit(
  label~ : String,
  definition~ : String,
  alt_labels~ : ReadOnlyArray[String],
  file~ : @core.DictionaryFilePath,
  iri~ : String?,
) -> @core.DictionaryEdit raise {
  let alts : Array[@core.DictionaryText] = []
  for alt in alt_labels {
    alts.push(txt(alt))
  }
  Add(
    label=txt(label),
    definition=txt(definition),
    alt_labels=ReadOnlyArray::from_array(alts),
    file~,
    iri=match iri {
      Some(text) => Some(txt(text))
      None => None
    },
  )
}

///|
/// The edit `alias` from texts that are not blank.
fn alias_edit(term : String, label : String) -> @core.DictionaryEdit raise {
  Alias(term=txt(term), label=txt(label))
}

///|
/// The edit `deprecate` from texts that are not blank.
fn deprecate_edit(
  term : String,
  replaced_by? : String,
) -> @core.DictionaryEdit raise {
  Deprecate(
    term=txt(term),
    replaced_by=match replaced_by {
      Some(text) => Some(txt(text))
      None => None
    },
  )
}

///|
/// The new text of an edit that changes its file.
fn new_text(write : @core.DictionaryWrite) -> String raise {
  guard write.text is Some(text) else { fail("the edit gives no new text") }
  text
}

///|
/// The reason that an edit is refused.
fn edit_error(
  loaded : @core.LoadedDictionary,
  edit : @core.DictionaryEdit,
) -> @core.DictionaryEditError raise {
  try @core.plan_dictionary_edit(loaded, edit) catch {
    error => error
  } noraise {
    write => fail("the edit is accepted: \{@debug.to_string(write)}")
  }
}

///|
/// The text of a dictionary file after an edit, as the loader would read it.
fn after_edit(write : @core.DictionaryWrite) -> @core.LoadedDictionary raise {
  load_repo(StrictTree([(dict_file(write.file.to_string()), new_text(write))]))
}

///|
/// The canonical text of a Turtle text of `local.ttl`.
fn canonical_local(text : String) -> String raise {
  let loaded = load_local(text)
  match @core.plan_dictionary_format(loaded, [])[0].text {
    Some(canonical) => canonical
    None => text
  }
}

///|
let stage_and_gate : String =
  #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
  #|@prefix local: <https://mission-control.local/dict/> .
  #|local:stage a skos:Concept ;
  #|  skos:prefLabel "Stage"@en ;
  #|  skos:definition "A place where a work item is."@en ;
  #|  skos:altLabel "workflow state"@en .
  #|local:gate a skos:Concept ;
  #|  skos:prefLabel "Gate"@en ;
  #|  skos:definition "A check on a transition."@en .
  #|

///|
fn term(
  name : String,
  label : String,
  alt_labels~ : Array[String] = [],
  deprecated~ : Bool = false,
  audited~ : Bool = true,
  replaced_by~ : Array[String] = [],
  related~ : Array[String] = [],
) -> @core.AuditTerm {
  {
    iri: "https://example.org/\{name}",
    label,
    alt_labels: ReadOnlyArray::from_array(alt_labels),
    deprecated,
    audited,
    replaced_by: ReadOnlyArray::from_array(
      replaced_by.map(r => "https://example.org/\{r}"),
    ),
    related: ReadOnlyArray::from_array(
      related.map(r => "https://example.org/\{r}"),
    ),
  }
}

///|
fn occurrences(
  terms : Array[@core.AuditTerm],
  lines : Array[String],
) -> Array[(Int32, String, @core.TermOccurrenceKind, String?)] {
  @core.audit_prose(ReadOnlyArray::from_array(terms), [
    { path: "notes.md", lines: ReadOnlyArray::from_array(lines), },
  ])
  .iter()
  .map(found => {
    (
      found.line.to_int(),
      found.label,
      found.kind,
      found.preferred.map(p => p.label),
    )
  })
  .collect()
}

///|
test "audit_prose reports a non-preferred label on each line that has it" {
  let terms = [term("stage", "Stage", alt_labels=["workflow state"])]
  let lines = [
    "# Flow", "", "Each workflow state has a contract.", "A stage, which older text names a workflow state, has a contract.",
    "A Workflow State is a place.",
  ]
  assert_eq(occurrences(terms, lines), [
    (3, "workflow state", NonPreferred, Some("Stage")),
    (5, "workflow state", NonPreferred, Some("Stage")),
  ])
  let found = @core.audit_prose(ReadOnlyArray::from_array(terms), [
    { path: "docs/guides/web-ui.md", lines: ReadOnlyArray::from_array(lines), },
  ])
  assert_eq(found[0].path, "docs/guides/web-ui.md")
  assert_eq(found[0].iri, "https://example.org/stage")
  assert_eq(found[0].term_label, "Stage")
  assert_eq(found[0].excerpt, "Each workflow state has a contract.")
}

///|
test "audit_prose gives the replacement of a deprecated term, then its related term, then no term" {
  let terms = [
    term("delta", "Spec Delta", deprecated=true, replaced_by=["req"], related=[
      "proposal",
    ]),
    term("req", "Requirements specification"),
    term("proposal", "Proposal"),
    term("cc", "CC#", deprecated=true, related=["pan"]),
    term("pan", "Card number"),
    term("sprint", "Sprint", deprecated=true),
    term("gone", "Old gate", deprecated=true, replaced_by=["nowhere"], related=[
      "pan",
    ]),
  ]
  assert_eq(
    occurrences(terms, [
      "A spec delta is a file.", "Mask the cc# field.", "The sprint ends.", "The old gate is closed.",
    ]),
    [
      (1, "Spec Delta", Deprecated, Some("Requirements specification")),
      (2, "CC#", Deprecated, Some("Card number")),
      (3, "Sprint", Deprecated, None),
      // A replacement that is not a term of the dictionary gives the related term.
      (4, "Old gate", Deprecated, Some("Card number")),
    ],
  )
}

///|
test "audit_prose reports no label of a term of the intrinsic vocabulary, but uses it as a preferred term" {
  let terms = [
    term("product", "Product", alt_labels=["offering"], audited=false),
    term("app", "App", deprecated=true, replaced_by=["product"]),
  ]
  assert_eq(occurrences(terms, ["An offering is an app."]), [
    (1, "App", Deprecated, Some("Product")),
  ])
}

///|
test "the number of a line starts at 1" {
  assert_eq(@core.LineNumber::first().to_int(), 1)
  assert_eq(@core.LineNumber::first().next().next().to_int(), 3)
  assert_eq(@core.LineNumber(1), @core.LineNumber::first())
  assert_eq(@core.LineNumber(90).to_int(), 90)
  assert_true(@core.LineNumber(2) > @core.LineNumber(1))
  for number in [0, -1, -90] {
    let refused : @core.LineNumberError? = try @core.LineNumber(number) catch {
      error => Some(error)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(NotALineNumber(number)))
  }
}

///|
test "audit_prose gives each line its number, also the first line and a line after an empty line" {
  let terms = [term("stage", "Stage", alt_labels=["workflow state"])]
  let found = @core.audit_prose(ReadOnlyArray::from_array(terms), [
    {
      path: "notes.md",
      lines: [
        "A workflow state.", "", "   ", "No label.", "A second workflow state.",
      ],
    },
  ])
  assert_eq(found.iter().map(f => f.line).collect(), [
    @core.LineNumber::first(),
    @core.LineNumber(5),
  ])
}

///|
test "audit_terms takes the replacements by the IRI of the term" {
  let concepts = [
    audit_concept("delta", "Spec Delta", deprecated=true),
    { ..audit_concept("product", "Product"), origin: Intrinsic, },
  ]
  let terms = @core.audit_terms(
    ReadOnlyArray::from_array(concepts),
    replaced_by=Map::from_array([
      ("https://example.org/delta", ["https://example.org/req"]),
    ]),
  )
  assert_eq(terms[0].replaced_by, ["https://example.org/req"])
  assert_true(terms[0].audited)
  assert_eq(terms[1].replaced_by, [])
  assert_true(!terms[1].audited)
}

///|
/// An intent with one document.
fn one_document_intent(
  path : String,
  lines : Array[String],
) -> @app.WorkspaceIntent raise {
  let ws_id = repo_ws_id()
  {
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
        packet: { documents: [audit_document(path, lines)], },
      },
    ],
    specs: [],
    diagnostics: [],
  }
}

///|
test "the server suggests the replacement of a deprecated concept before a related concept" {
  let ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix owl: <http://www.w3.org/2002/07/owl#> .
    #|@prefix dcterms: <http://purl.org/dc/terms/> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|local:spec-delta a skos:Concept ;
    #|  skos:prefLabel "Spec Delta" ;
    #|  owl:deprecated true ;
    #|  dcterms:isReplacedBy local:requirements-specification ;
    #|  skos:related local:proposal .
    #|local:requirements-specification a skos:Concept ;
    #|  skos:prefLabel "Requirements specification" .
    #|local:proposal a skos:Concept ; skos:prefLabel "Proposal" .
    #|local:cc a skos:Concept ;
    #|  skos:prefLabel "CC#" ;
    #|  owl:deprecated true ;
    #|  skos:related local:c-sharp .
    #|local:c-sharp a skos:Concept ; skos:prefLabel "C#" .
    #|local:sprint a skos:Concept ;
    #|  skos:prefLabel "Sprint" ;
    #|  owl:deprecated true .
    #|local:old-gate a skos:Concept ;
    #|  skos:prefLabel "Old gate" ;
    #|  owl:deprecated true ;
    #|  dcterms:isReplacedBy <https://example.org/no-such-term> ;
    #|  skos:related local:c-sharp .
  let tree = StrictTree([(dict_file("local.ttl"), ttl)])
  let root = linux_path("/repo")
  let ws_id = repo_ws_id()
  let dict = tree.run(
    @core.inspect_workspace_dictionary(
      ws_id,
      root,
      { workspace: ws_id, sources: [local_dictionary_source()], problems: [], },
      one_document_intent("openspec/changes/audit/proposal.md", [
        "A Spec Delta is a file.", "Mask the CC# field.", "The sprint ends.", "The old gate is closed.",
        "A second spec delta.",
      ]),
    ),
  )
  assert_eq(dict.problems, [])
  assert_eq(
    dict.findings.iter().map(f => (f.term, f.suggested_label)).collect(),
    [
      ("Spec Delta", "Requirements specification"),
      ("CC#", "C#"),
      ("Sprint", "Sprint"),
      ("Old gate", "C#"),
    ],
  )
}

///|
test "the server returns one finding for a label on three lines, and the audit returns three" {
  let concepts = [
    audit_concept("stage", "Stage", alt_labels=["workflow state"]),
  ]
  let lines = [
    "A workflow state.", "A second workflow state.", "A third workflow state.",
  ]
  let findings = @core.audit_intent_prose(
    ReadOnlyArray::from_array(concepts),
    one_document_intent("proposal.md", lines),
  )
  assert_eq(findings.iter().map(f => (f.id, f.term, f.excerpt)).collect(), [
    ("audit-1", "workflow state", "A workflow state."),
  ])
  let found = @core.audit_prose(
    @core.audit_terms(ReadOnlyArray::from_array(concepts)),
    [{ path: "proposal.md", lines: ReadOnlyArray::from_array(lines), }],
  )
  assert_eq(found.iter().map(f => f.line.to_int()).collect(), [1, 2, 3])
}

///|
test "DictionaryFilePath accepts a Turtle path below the folder only" {
  assert_eq(file_path("local.ttl").to_string(), "local.ttl")
  assert_eq(
    file_path("kinds/operations.ttl").workspace_path(),
    ".mission-control/dictionary/kinds/operations.ttl",
  )
  assert_eq(@core.DictionaryFilePath::local_file().to_string(), "local.ttl")
  let refused = (text : String) => {
    try @core.DictionaryFilePath(text) catch {
      error => Some(error)
    } noraise {
      _ => None
    }
  }
  assert_eq(refused(""), Some(EmptyFilePath))
  assert_eq(refused("/etc/terms.ttl"), Some(AbsoluteFilePath("/etc/terms.ttl")))
  assert_eq(refused("../../notes.ttl"), Some(DotSegment("../../notes.ttl")))
  assert_eq(refused("a/./b.ttl"), Some(DotSegment("a/./b.ttl")))
  assert_eq(refused("a//b.ttl"), Some(DotSegment("a//b.ttl")))
  assert_eq(refused("a\\b.ttl"), Some(PlatformCharacter("a\\b.ttl")))
  assert_eq(refused("C:terms.ttl"), Some(PlatformCharacter("C:terms.ttl")))
  assert_eq(refused("terms.rdf"), Some(NotTurtleFile("terms.rdf")))
  assert_eq(
    refused(".hidden/terms.ttl"),
    Some(SkippedName(".hidden/terms.ttl")),
  )
  assert_true(refused("terms.rdf").unwrap().message().contains("terms.rdf"))
}

///|
test "add makes a concept in English in a new local file" {
  let loaded = load_repo(
    StrictTree([], dirs=["/repo/.mission-control/dictionary"]),
  )
  let write = @core.plan_dictionary_edit(
    loaded,
    add_edit(
      label="Stage",
      definition="A place where a work item is.",
      alt_labels=["workflow state"],
      file=@core.DictionaryFilePath::local_file(),
      iri=None,
    ),
  )
  assert_eq(write.original, None)
  assert_eq(
    write.change,
    Add(iri="https://mission-control.local/dict/stage", label="Stage"),
  )
  assert_eq(
    new_text(write),
    (
      #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
      #|@prefix local: <https://mission-control.local/dict/> .
      #|
      #|local:stage a skos:Concept ;
      #|    skos:altLabel "workflow state"@en ;
      #|    skos:definition "A place where a work item is."@en ;
      #|    skos:prefLabel "Stage"@en .
      #|
    ),
  )
  let after = after_edit(write)
  assert_eq(after.dictionary.problems, [])
  let stage = find_concept(
    after.dictionary,
    "https://mission-control.local/dict/stage",
  )
  assert_eq(stage.pref_label, "Stage")
  assert_eq(stage.alt_labels, ["workflow state"])
}

///|
test "a text of a dictionary command is not blank and has no space at its ends" {
  assert_eq(@core.DictionaryText("Stage").to_string(), "Stage")
  assert_eq(@core.DictionaryText("  work item \t\n").to_string(), "work item")
  assert_eq(@core.DictionaryText("x").to_string(), "x")
  // Two texts that are different only in the space at their ends are equal.
  assert_eq(@core.DictionaryText(" Stage"), @core.DictionaryText("Stage "))
  for blank in ["", " ", "   ", "\t", "\n", " \t\r\n "] {
    let refused : @core.DictionaryTextError? = try
      @core.DictionaryText(blank)
    catch {
      error => Some(error)
    } noraise {
      _ => None
    }
    assert_eq(refused, Some(BlankDictionaryText), msg="'\{blank}'")
  }
  assert_true(
    @core.DictionaryTextError::BlankDictionaryText.message().contains("blank"),
  )
}

///|
test "add writes the texts without the space at their ends, and refuses a non-preferred label that is the label" {
  let loaded = load_local(canonical_local(stage_and_gate))
  let add = (label : String, definition : String, alt : String) => {
    add_edit(
      label~,
      definition~,
      alt_labels=[alt],
      file=@core.DictionaryFilePath::local_file(),
      iri=None,
    )
  }
  let write = @core.plan_dictionary_edit(
    loaded,
    add("  Wave ", " A group of changes.  ", " batch "),
  )
  assert_eq(
    write.change,
    Add(iri="https://mission-control.local/dict/wave", label="Wave"),
  )
  let text = new_text(write)
  assert_true(text.contains("skos:prefLabel \"Wave\"@en"))
  assert_true(text.contains("skos:definition \"A group of changes.\"@en"))
  assert_true(text.contains("skos:altLabel \"batch\"@en"))
  assert_eq(
    edit_error(loaded, add("Wave", "A text.", "wave")),
    LabelIsPreferred(label="wave"),
  )
}

///|
test "add makes the IRI from the one scheme of the file, and from the local namespace otherwise" {
  let kinds =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix kind: <https://mission-control.local/ns/artifact-kind#> .
    #|kind:scheme a skos:ConceptScheme ; skos:prefLabel "Artifact kinds"@en .
  let tree = StrictTree([
    (dict_file("artifact-kinds.ttl"), canonical_kinds(kinds)),
    (dict_file("local.ttl"), canonical_local(stage_and_gate)),
  ])
  let loaded = load_repo(tree)
  let in_scheme = @core.plan_dictionary_edit(
    loaded,
    add_edit(
      label="Wave plan",
      definition="The waves of a campaign.",
      alt_labels=[],
      file=file_path("artifact-kinds.ttl"),
      iri=None,
    ),
  )
  assert_eq(
    in_scheme.change,
    Add(
      iri="https://mission-control.local/ns/artifact-kind#wave-plan",
      label="Wave plan",
    ),
  )
  let text = new_text(in_scheme)
  assert_true(
    text.contains(
      "@prefix kind: <https://mission-control.local/ns/artifact-kind#> .",
    ),
  )
  assert_true(
    text.contains(
      (
        #|kind:wave-plan a skos:Concept ;
        #|    skos:definition "The waves of a campaign."@en ;
        #|    skos:inScheme kind:scheme ;
        #|    skos:prefLabel "Wave plan"@en .
      ),
    ),
  )
  let in_local = @core.plan_dictionary_edit(
    loaded,
    add_edit(
      label="Work item",
      definition="A unit of work.",
      alt_labels=[],
      file=@core.DictionaryFilePath::local_file(),
      iri=None,
    ),
  )
  assert_eq(
    in_local.change,
    Add(iri="https://mission-control.local/dict/work-item", label="Work item"),
  )
  assert_true(!new_text(in_local).contains("inScheme"))
}

///|
/// The canonical text of a Turtle text of `artifact-kinds.ttl`.
fn canonical_kinds(text : String) -> String raise {
  let loaded = load_repo(StrictTree([(dict_file("artifact-kinds.ttl"), text)]))
  new_text(@core.plan_dictionary_format(loaded, [])[0])
}

///|
test "add takes the next free IRI for a slug that is taken, and refuses a given IRI that is taken" {
  let ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|local:c a skos:Concept ;
    #|  skos:prefLabel "C++"@en ;
    #|  skos:definition "A language."@en .
    #|local:c-2 skos:note "A statement without a term."@en .
  let loaded = load_local(canonical_local(ttl))
  let add = (label : String, iri : String?) => {
    add_edit(
      label~,
      definition="A language.",
      alt_labels=[],
      file=@core.DictionaryFilePath::local_file(),
      iri~,
    )
  }
  assert_eq(
    @core.plan_dictionary_edit(loaded, add("C#", None)).change,
    Add(iri="https://mission-control.local/dict/c-3", label="C#"),
  )
  assert_eq(
    edit_error(loaded, add("C#", Some("https://mission-control.local/dict/c"))),
    IriTaken("https://mission-control.local/dict/c"),
  )
  assert_eq(
    edit_error(loaded, add("C#", Some("c-sharp"))),
    IriNotAbsolute("c-sharp"),
  )
  assert_eq(
    @core.plan_dictionary_edit(
      loaded,
      add("C#", Some("https://example.org/lang#c-sharp")),
    ).change,
    Add(iri="https://example.org/lang#c-sharp", label="C#"),
  )
}

///|
test "add and alias refuse a label that a different term has" {
  let openspec =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix os: <https://mission-control.local/ns/openspec#> .
    #|os:scheme a skos:ConceptScheme ; skos:prefLabel "OpenSpec"@en .
  let frameworks = canonical_kinds(openspec)
  let tree = StrictTree([
    (dict_file("local.ttl"), canonical_local(stage_and_gate)),
    (dict_file("frameworks/openspec.ttl"), frameworks),
  ])
  let loaded = load_repo(tree)
  let add = (label : String, alt : Array[String], file : String) => {
    add_edit(
      label~,
      definition="A second definition.",
      alt_labels=ReadOnlyArray::from_array(alt),
      file=file_path(file),
      iri=None,
    )
  }
  // The preferred label of a term of the target file.
  assert_eq(
    edit_error(loaded, add("stage", [], "local.ttl")),
    LabelTaken(
      label="stage",
      term="Stage",
      iri="https://mission-control.local/dict/stage",
    ),
  )
  // A non-preferred label of a different term.
  assert_true(
    edit_error(loaded, add("Workflow State", [], "frameworks/openspec.ttl"))
    is LabelTaken(term="Stage", ..),
  )
  // A non-preferred label that is a preferred label of a different term.
  assert_true(
    edit_error(loaded, add("Checkpoint", ["gate"], "local.ttl"))
    is LabelTaken(term="Gate", ..),
  )
  assert_eq(
    edit_error(loaded, alias_edit("Stage", "gate")),
    LabelTaken(
      label="gate",
      term="Gate",
      iri="https://mission-control.local/dict/gate",
    ),
  )
  assert_eq(
    edit_error(loaded, alias_edit("Gate", "Workflow state")),
    LabelTaken(
      label="Workflow state",
      term="Stage",
      iri="https://mission-control.local/dict/stage",
    ),
  )
  assert_eq(
    edit_error(loaded, alias_edit("Gate", "gate")),
    LabelIsPreferred(label="gate"),
  )
  // One preferred label in two files is not a conflict.
  let second = @core.plan_dictionary_edit(
    loaded,
    add("Stage", [], "frameworks/openspec.ttl"),
  )
  assert_eq(
    second.change,
    Add(iri="https://mission-control.local/ns/openspec#stage", label="Stage"),
  )
  // A label of a term of the intrinsic vocabulary is free.
  assert_true(
    @core.plan_dictionary_edit(
      loaded,
      add("Product", ["Component"], "local.ttl"),
    ).text
    is Some(_),
  )
}

///|
test "alias adds one statement to the file of the term and keeps the others" {
  let model =
    #|@prefix rdfs: <http://www.w3.org/2000/01/rdf-schema#> .
    #|@prefix delivery: <https://mission-control.local/ns/delivery#> .
    #|delivery:Stage a rdfs:Class ;
    #|  rdfs:label "Stage"@en ;
    #|  rdfs:subClassOf delivery:Place .
    #|delivery:Place a rdfs:Class ; rdfs:label "Place"@en .
  let before = canonical_kinds(model)
  let tree = StrictTree([(dict_file("delivery-model.ttl"), before)])
  let loaded = load_repo(tree)
  let write = @core.plan_dictionary_edit(
    loaded,
    alias_edit("stage", "workflow node"),
  )
  assert_eq(write.file.to_string(), "delivery-model.ttl")
  assert_eq(write.original, Some(before))
  assert_eq(
    write.change,
    Alias(
      iri="https://mission-control.local/ns/delivery#Stage",
      label="Stage",
      alt_label="workflow node",
    ),
  )
  let text = new_text(write)
  assert_true(text.contains("skos:altLabel \"workflow node\"@en"))
  assert_true(text.contains("rdfs:subClassOf delivery:Place"))
  // The new text has two more lines: the declaration of `skos:` and the
  // label. The one line of the old text that it does not have is the last
  // line of the class, which now ends with `;`.
  let old_lines = before.split("\n").map(l => l.to_owned()).collect()
  let new_lines = text.split("\n").map(l => l.to_owned()).collect()
  assert_eq(old_lines.filter(line => !new_lines.contains(line)), [
    "    rdfs:subClassOf delivery:Place .",
  ])
  assert_true(new_lines.contains("    rdfs:subClassOf delivery:Place ;"))
  assert_true(new_lines.contains("    skos:altLabel \"workflow node\"@en ."))
  assert_eq(new_lines.length(), old_lines.length() + 2)
  // The same command a second time changes no file.
  let again = @core.plan_dictionary_edit(
    load_repo(StrictTree([(dict_file("delivery-model.ttl"), text)])),
    alias_edit("Stage", "Workflow Node"),
  )
  assert_eq(again.text, None)
}

///|
test "alias and deprecate need one term in one Turtle file of the local folder" {
  let org =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix org: <https://org.example/terms/> .
    #|org:ledger a skos:Concept ; skos:prefLabel "Ledger"@en .
    #|org:stage a skos:Concept ; skos:prefLabel "Stage"@en .
  let rdf_xml =
    #|<?xml version="1.0"?>
    #|<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#"
    #|         xmlns:skos="http://www.w3.org/2004/02/skos/core#">
    #|  <skos:Concept rdf:about="https://example.org/loan">
    #|    <skos:prefLabel xml:lang="en">Loan</skos:prefLabel>
    #|  </skos:Concept>
    #|</rdf:RDF>
  let split =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|local:gate skos:note "A second file."@en .
  let tree = StrictTree([
    (dict_file("local.ttl"), canonical_local(stage_and_gate)),
    (dict_file("terms.rdf"), rdf_xml),
    (dict_file("more.ttl"), split),
    ("/org/glossary/org.ttl", org),
  ])
  let loaded = load_repo(tree, others=[
    Mounted(
      Resolved(
        mount_source(
          "glossary",
          linux_path("/org/glossary"),
          role=Dictionary,
          access=ReadOnly,
        ),
      ),
    ),
  ])
  assert_eq(loaded.dictionary.problems, [])
  assert_eq(
    edit_error(loaded, alias_edit("No Such Term", "other name")),
    NoTerm("No Such Term"),
  )
  assert_eq(
    edit_error(loaded, deprecate_edit("Stage")),
    ManyTerms(term="Stage", iris=[
      "https://mission-control.local/dict/stage", "https://org.example/terms/stage",
    ]),
  )
  assert_eq(
    edit_error(loaded, alias_edit("Ledger", "general ledger")),
    NotLocal(label="Ledger", iri="https://org.example/terms/ledger"),
  )
  assert_eq(
    edit_error(loaded, deprecate_edit("Loan")),
    NotTurtle(
      iri="https://example.org/loan",
      file=".mission-control/dictionary/terms.rdf",
    ),
  )
  assert_eq(
    edit_error(loaded, alias_edit("Gate", "check")),
    ManyFiles(iri="https://mission-control.local/dict/gate", files=[
      ".mission-control/dictionary/local.ttl", ".mission-control/dictionary/more.ttl",
    ]),
  )
  assert_true(
    edit_error(loaded, alias_edit("Product", "offering")) is NotLocal(_),
  )
  // The IRI of one of two terms with one label names that term.
  let by_iri = @core.plan_dictionary_edit(
    loaded,
    deprecate_edit("https://mission-control.local/dict/stage"),
  )
  assert_true(by_iri.text is Some(_))
  let message = edit_error(loaded, deprecate_edit("Stage")).message()
  assert_true(message.contains("https://org.example/terms/stage"))
}

///|
test "deprecate marks the term and records one replacement" {
  let ttl =
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|local:spec-delta a skos:Concept ; skos:prefLabel "Spec Delta"@en .
    #|local:requirements-specification a skos:Concept ;
    #|  skos:prefLabel "Requirements specification"@en .
    #|local:proposal a skos:Concept ; skos:prefLabel "Proposal"@en .
  let loaded = load_local(canonical_local(ttl))
  let first = @core.plan_dictionary_edit(
    loaded,
    deprecate_edit("Spec Delta", replaced_by="requirements specification"),
  )
  assert_eq(
    first.change,
    Deprecate(
      iri="https://mission-control.local/dict/spec-delta",
      label="Spec Delta",
      replaced_by=Some(
        "https://mission-control.local/dict/requirements-specification",
      ),
    ),
  )
  let text = new_text(first)
  assert_true(text.contains("    owl:deprecated true ;"))
  assert_true(
    text.contains("dcterms:isReplacedBy local:requirements-specification"),
  )
  let marked = load_local(text)
  assert_eq(marked.dictionary.problems, [])
  assert_eq(
    marked.replaced_by.get("https://mission-control.local/dict/spec-delta"),
    Some(["https://mission-control.local/dict/requirements-specification"]),
  )
  // The same command a second time, and the command without a replacement,
  // change no file and keep the replacement.
  let same = @core.plan_dictionary_edit(
    marked,
    deprecate_edit("Spec Delta", replaced_by="Requirements specification"),
  )
  assert_eq(same.text, None)
  let plain = @core.plan_dictionary_edit(marked, deprecate_edit("Spec Delta"))
  assert_eq(plain.text, None)
  assert_eq(
    plain.change,
    Deprecate(
      iri="https://mission-control.local/dict/spec-delta",
      label="Spec Delta",
      replaced_by=Some(
        "https://mission-control.local/dict/requirements-specification",
      ),
    ),
  )
  // A new replacement is the one replacement.
  let second = @core.plan_dictionary_edit(
    marked,
    deprecate_edit("Spec Delta", replaced_by="Proposal"),
  )
  let replaced = load_local(new_text(second))
  assert_eq(
    replaced.replaced_by.get("https://mission-control.local/dict/spec-delta"),
    Some(["https://mission-control.local/dict/proposal"]),
  )
  // The replacement must be one other term that is in use.
  assert_eq(
    edit_error(marked, deprecate_edit("Proposal", replaced_by="Spec Delta")),
    ReplacementDeprecated("Spec Delta"),
  )
  assert_eq(
    edit_error(marked, deprecate_edit("Proposal", replaced_by="proposal")),
    ReplacementIsTerm("proposal"),
  )
  assert_eq(
    edit_error(marked, deprecate_edit("Proposal", replaced_by="Nothing")),
    NoReplacement("Nothing"),
  )
}

///|
test "an edit refuses a file that is not in the canonical form, but not for a change that is there" {
  let with_comment = "# The terms of the team.\n" +
    canonical_local(stage_and_gate)
  let loaded = load_local(with_comment)
  let refused = edit_error(loaded, alias_edit("Stage", "workflow node"))
  assert_eq(refused, NotCanonical(".mission-control/dictionary/local.ttl"))
  assert_true(refused.message().contains("mission-control dictionary format"))
  assert_true(refused.message().contains("local.ttl"))
  let there = @core.plan_dictionary_edit(
    loaded,
    alias_edit("Stage", "workflow state"),
  )
  assert_eq(there.text, None)
  // A checkout with CRLF line ends is in the canonical form.
  let crlf = canonical_local(stage_and_gate).replace_all(old="\n", new="\r\n")
  let write = @core.plan_dictionary_edit(
    load_local(crlf),
    alias_edit("Stage", "workflow node"),
  )
  assert_true(!new_text(write).contains("\r"))
}

///|
test "format writes the canonical form with the base IRI of the file and no comment" {
  let text =
    #|# Written by a person.
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|<#stage> skos:prefLabel "Stage"@en ;
    #|  a skos:Concept .
  let loaded = load_repo(StrictTree([(dict_file("terms.ttl"), text)]))
  let iri = "https://mission-control.local/files/workspace/.mission-control/dictionary/terms.ttl#stage"
  assert_eq(
    loaded.dictionary.concepts
    .iter()
    .filter(c => c.origin == Local)
    .map(c => c.iri)
    .collect(),
    [iri],
  )
  let writes = @core.plan_dictionary_format(loaded, [file_path("terms.ttl")])
  assert_eq(writes.length(), 1)
  assert_eq(writes[0].change, Format(canonical=false))
  let formatted = new_text(writes[0])
  assert_true(formatted.contains("<\{iri}>"))
  assert_true(!formatted.contains("#"[:1].to_owned() + " Written"))
  assert_true(!formatted.contains("@base"))
  // The file in the canonical form needs no change and gives the same term.
  let after = load_repo(StrictTree([(dict_file("terms.ttl"), formatted)]))
  assert_eq(
    after.dictionary.concepts
    .iter()
    .filter(c => c.origin == Local)
    .map(c => c.iri)
    .collect(),
    [iri],
  )
  let again = @core.plan_dictionary_format(after, [])
  assert_eq(again[0].text, None)
  assert_eq(again[0].change, Format(canonical=true))
  // The canonical form has LF line ends. So a file with CRLF line ends is not
  // canonical for the check, and the write gives LF.
  let crlf = load_repo(
    StrictTree([
      (dict_file("terms.ttl"), formatted.replace_all(old="\n", new="\r\n")),
    ]),
  )
  let crlf_write = @core.plan_dictionary_format(crlf, [])[0]
  assert_eq(crlf_write.change, Format(canonical=false))
  assert_eq(crlf_write.text, Some(formatted))
}

///|
test "format says that a file is canonical exactly when it gives no new text" {
  let canonical = canonical_local(stage_and_gate)
  let texts = [
    canonical,
    canonical.replace_all(old="\n", new="\r\n"),
    "# A comment.\n" + canonical,
    canonical + "\n",
  ]
  for text in texts {
    let write = @core.plan_dictionary_format(load_local(text), [])[0]
    assert_eq(write.change, Format(canonical=text == canonical))
    assert_eq(write.text is None, text == canonical)
  }
}

///|
test "format deduplicates repeated noncanonical targets while preserving order" {
  let noncanonical_a =
    #|# Comment on local.
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|
    #|local:stage a skos:Concept ; skos:prefLabel "Stage"@en .
    #|
  let noncanonical_b =
    #|# Comment on other.
    #|@prefix skos: <http://www.w3.org/2004/02/skos/core#> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|
    #|local:gate a skos:Concept ; skos:prefLabel "Gate"@en .
    #|
  let loaded = load_repo(
    StrictTree([
      (dict_file("local.ttl"), noncanonical_a),
      (dict_file("other.ttl"), noncanonical_b),
    ]),
  )
  let writes = @core.plan_dictionary_format(loaded, [
    file_path("local.ttl"),
    file_path("local.ttl"),
    file_path("other.ttl"),
    file_path("local.ttl"),
  ])
  assert_eq(writes.length(), 2)
  assert_eq(
    writes[0].file.workspace_path(),
    ".mission-control/dictionary/local.ttl",
  )
  assert_eq(writes[0].change, Format(canonical=false))
  assert_eq(
    writes[1].file.workspace_path(),
    ".mission-control/dictionary/other.ttl",
  )
  assert_eq(writes[1].change, Format(canonical=false))
}

///|
test "format accepts a declaration that no statement uses and that has the name of a prefix of the dictionary" {
  // No statement uses `skos:`, so the canonical form has no such declaration.
  // The name is then free for the SKOS prefix of the dictionary.
  let text =
    #|@prefix skos: <https://unused.example/> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|
    #|local:stage a <http://www.w3.org/2004/02/skos/core#Concept> ;
    #|    <http://www.w3.org/2004/02/skos/core#prefLabel> "Stage"@en .
    #|
  let loaded = load_local(text)
  assert_eq(loaded.dictionary.problems, [])
  let write = @core.plan_dictionary_format(loaded, [])[0]
  assert_eq(write.change, Format(canonical=false))
  let formatted = new_text(write)
  assert_true(!formatted.contains("unused.example"))
  assert_true(
    formatted.contains("@prefix skos: <http://www.w3.org/2004/02/skos/core#> ."),
  )
  assert_true(formatted.contains("local:stage a skos:Concept"))
  // The new text is a fixed point: a second format gives no new text.
  let again = @core.plan_dictionary_format(load_local(formatted), [])[0]
  assert_eq(again.text, None)
  assert_eq(again.change, Format(canonical=true))
  // An edit of the file that the format wrote is possible.
  let edit = @core.plan_dictionary_edit(
    load_local(formatted),
    alias_edit("Stage", "workflow node"),
  )
  assert_true(new_text(edit).contains("skos:altLabel \"workflow node\"@en"))
}

///|
test "format keeps a used declaration that has the name of a prefix of the dictionary" {
  // A statement uses `skos:` of the file, so the SKOS terms have no prefix.
  let text =
    #|@prefix skos: <https://used.example/> .
    #|@prefix local: <https://mission-control.local/dict/> .
    #|
    #|local:stage a <http://www.w3.org/2004/02/skos/core#Concept> ;
    #|    <http://www.w3.org/2004/02/skos/core#prefLabel> "Stage"@en ;
    #|    skos:note "A note."@en .
    #|
  let write = @core.plan_dictionary_format(load_local(text), [])[0]
  let formatted = match write.text {
    Some(formatted) => formatted
    None => text
  }
  assert_true(formatted.contains("@prefix skos: <https://used.example/> ."))
  assert_true(
    formatted.contains("<http://www.w3.org/2004/02/skos/core#prefLabel>"),
  )
  let again = @core.plan_dictionary_format(load_local(formatted), [])[0]
  assert_eq(again.text, None)
}

///|
test "format refuses a file that is not there, that has an error or that has no statement" {
  let tree = StrictTree([
    (dict_file("local.ttl"), canonical_local(stage_and_gate)),
    (dict_file("notes.ttl"), "# Only a comment.\n"),
    (
      dict_file("bad.ttl"),
      "@prefix skos: <http://www.w3.org/2004/02/skos/core#> .\n<https://example.org/a> skos:prefLabel \"A\"\n",
    ),
  ])
  let loaded = load_repo(tree)
  assert_eq(loaded.dictionary.problems.length(), 1)
  assert_true(loaded.dictionary.problems[0].contains("bad.ttl"))
  assert_true(loaded.dictionary.problems[0].contains("line"))
  let refused = (files : Array[String]) => {
    try
      @core.plan_dictionary_format(
        loaded,
        ReadOnlyArray::from_array(files.map(f => @core.DictionaryFilePath(f))),
      )
    catch {
      @core.DictionaryEditError::NoSuchFile(_) as error => Some(error)
      @core.DictionaryEditError::NoStatement(_) as error => Some(error)
      @core.DictionaryEditError::FileHasError(..) as error => Some(error)
      _ => None
    } noraise {
      _ => None
    }
  }
  assert_eq(
    refused(["nothing.ttl"]),
    Some(NoSuchFile(".mission-control/dictionary/nothing.ttl")),
  )
  assert_eq(
    refused(["notes.ttl"]),
    Some(NoStatement(".mission-control/dictionary/notes.ttl")),
  )
  assert_true(
    refused(["bad.ttl"])
    is Some(FileHasError(file=".mission-control/dictionary/bad.ttl", ..)),
  )
  assert_true(refused(["local.ttl"]) is None)
  // Without a file, one file with an error stops the format of each file.
  assert_true(refused([]) is Some(_))
}

///|
test "the loader gives the files of the local folder with their subjects" {
  let tree = StrictTree([
    (dict_file("local.ttl"), stage_and_gate),
    (dict_file("kinds/operations.ttl"), "# Nothing.\n"),
    (dict_file("bad.ttl"), "this is not Turtle"),
  ])
  let loaded = load_repo(tree)
  assert_eq(
    loaded.local_files
    .iter()
    .map(file => (file.path, file.workspace_path, file.subjects))
    .collect(),
    [
      ("bad.ttl", ".mission-control/dictionary/bad.ttl", None),
      (
        "kinds/operations.ttl",
        ".mission-control/dictionary/kinds/operations.ttl",
        Some([]),
      ),
      (
        "local.ttl",
        ".mission-control/dictionary/local.ttl",
        Some([
          "https://mission-control.local/dict/gate", "https://mission-control.local/dict/stage",
        ]),
      ),
    ],
  )
  assert_eq(loaded.local_files[2].text, stage_and_gate)
  assert_true(
    loaded.subjects.contains("https://mission-control.local/dict/gate"),
  )
  assert_true(loaded.subjects.contains("urn:mc:vocab#Product"))
}

///|
test "load_root_dictionary loads the local folder of a root without a server" {
  let tree = StrictTree([(dict_file("local.ttl"), stage_and_gate)])
  let loaded = tree.run(
    @core.load_root_dictionary(linux_path("/repo"), @core.HostEnv::empty(Linux)),
  )
  assert_eq(loaded.dictionary.problems, [])
  assert_eq(
    loaded.dictionary.concepts
    .iter()
    .filter(c => c.origin == Local)
    .map(c => c.pref_label)
    .collect(),
    ["Gate", "Stage"],
  )
  assert_eq(loaded.local_files.length(), 1)
  assert_eq(loaded.dictionary.findings, [])
}

///|
test "a file that links out of the workspace gives no term and a problem" {
  let tree = StrictTree(
    [("/elsewhere/terms.ttl", stage_and_gate)],
    dirs=["/repo/.mission-control/dictionary"],
    links=[(dict_file("external.ttl"), "/elsewhere/terms.ttl")],
  )
  let loaded = tree.run(
    @core.load_root_dictionary(linux_path("/repo"), @core.HostEnv::empty(Linux)),
  )
  assert_eq(loaded.local_files.length(), 0)
  assert_eq(loaded.dictionary.problems.length(), 1)
  assert_true(loaded.dictionary.problems[0].contains("external.ttl"))
}

///|
fn write_place(
  tree : StrictTree,
  file : String,
) -> @core.DictionaryWritePlace raise {
  tree.run(
    @core.find_dictionary_write_place(linux_path("/repo"), file_path(file)),
  )
}

///|
test "the place of a write is inside the real path of the workspace root" {
  let tree = StrictTree([(dict_file("local.ttl"), stage_and_gate)])
  assert_eq(
    write_place(tree, "local.ttl"),
    Inside(path=linux_path(dict_file("local.ttl")), make=[]),
  )
  assert_eq(
    write_place(tree, "kinds/deep/operations.ttl"),
    Inside(path=linux_path(dict_file("kinds/deep/operations.ttl")), make=[
      linux_path(dict_file("kinds")),
      linux_path(dict_file("kinds/deep")),
    ]),
  )
  // A workspace without the folder: the command makes each folder.
  let empty = StrictTree([], dirs=["/repo"])
  assert_eq(
    write_place(empty, "local.ttl"),
    Inside(path=linux_path(dict_file("local.ttl")), make=[
      linux_path("/repo/.mission-control"),
      linux_path("/repo/.mission-control/dictionary"),
    ]),
  )
  // A file that is a link to a file inside the root is written at its target.
  let inner = StrictTree(
    [("/repo/shared/terms.ttl", stage_and_gate)],
    dirs=["/repo/.mission-control/dictionary"],
    links=[(dict_file("local.ttl"), "/repo/shared/terms.ttl")],
  )
  assert_eq(
    write_place(inner, "local.ttl"),
    Inside(path=linux_path("/repo/shared/terms.ttl"), make=[]),
  )
}

///|
test "a write is refused when the folder or the file is a link out of the workspace" {
  let folder_out = StrictTree(
    [],
    dirs=["/repo/.mission-control", "/tmp/elsewhere"],
    links=[("/repo/.mission-control/dictionary", "/tmp/elsewhere")],
  )
  assert_eq(
    write_place(folder_out, "local.ttl"),
    Refused(".mission-control/dictionary is outside the workspace root"),
  )
  let file_out = StrictTree(
    [("/tmp/elsewhere/local.ttl", stage_and_gate)],
    dirs=["/repo/.mission-control/dictionary"],
    links=[(dict_file("local.ttl"), "/tmp/elsewhere/local.ttl")],
  )
  assert_eq(
    write_place(file_out, "local.ttl"),
    Refused(
      ".mission-control/dictionary/local.ttl is outside the workspace root",
    ),
  )
  let subfolder_out = StrictTree(
    [],
    dirs=["/repo/.mission-control/dictionary", "/tmp/elsewhere"],
    links=[(dict_file("kinds"), "/tmp/elsewhere")],
  )
  assert_eq(
    write_place(subfolder_out, "kinds/operations.ttl"),
    Refused(".mission-control/dictionary/kinds is outside the workspace root"),
  )
  let is_folder = StrictTree([], dirs=[dict_file("local.ttl")])
  assert_eq(
    write_place(is_folder, "local.ttl"),
    Refused(".mission-control/dictionary/local.ttl is a folder"),
  )
}

///|
fn audit_files(
  tree : StrictTree,
  paths : Array[String],
) -> Result[@core.AuditFiles, @core.AuditPathError] raise {
  tree.run(
    @core.find_audit_files(
      linux_path("/repo"),
      ReadOnlyArray::from_array(paths),
    ),
  )
}

///|
fn audit_paths(
  tree : StrictTree,
  paths : Array[String],
) -> (Array[String], Array[String]) raise {
  match audit_files(tree, paths) {
    Ok(found) =>
      (
        found.files.iter().map(file => file.path).collect(),
        found.problems.iter().collect(),
      )
    Err(error) => fail("the paths are refused: \{error.message()}")
  }
}

///|
test "an audit reads the Markdown files of a path from the workspace root" {
  let tree = StrictTree([
    ("/repo/docs/guides/web-ui.md", "a"),
    ("/repo/docs/guides/README.MD", "b"),
    ("/repo/docs/guides/diagram.svg", "c"),
    ("/repo/docs/guides/.cache/old.md", "d"),
    ("/repo/docs/node_modules/pkg/readme.md", "e"),
    ("/repo/docs/_build/out.md", "f"),
    ("/repo/docs/target/out.md", "g"),
    ("/repo/docs/.hidden.md", "h"),
    ("/repo/.agents/skills/review/SKILL.md", "i"),
    ("/repo/.agents/skills/.cache/SKILL.md", "j"),
    ("/repo/AGENTS.md", "k"),
    ("/tmp/docs/other.md", "l"),
  ])
  assert_eq(
    audit_paths(tree, ["docs"]),
    (["docs/guides/README.MD", "docs/guides/web-ui.md"], []),
  )
  // A hidden folder is a path, and the walk skips a hidden folder below it.
  assert_eq(
    audit_paths(tree, [".agents/skills"]),
    ([".agents/skills/review/SKILL.md"], []),
  )
  // A file, a folder that holds it, and an absolute path in the root: each
  // file one time, in the order of the paths.
  assert_eq(
    audit_paths(tree, [
      "AGENTS.md", "/repo/docs/guides", "docs", "docs/guides/diagram.svg",
    ]),
    (["AGENTS.md", "docs/guides/README.MD", "docs/guides/web-ui.md"], []),
  )
}

///|
test "an audit refuses a path that does not exist or that is outside the workspace root" {
  let tree = StrictTree([("/repo/docs/a.md", "a"), ("/elsewhere/b.md", "b")], links=[
    ("/repo/linked", "/elsewhere"),
  ])
  assert_eq(audit_files(tree, ["nothing-here"]), Err(NotFound("nothing-here")))
  assert_eq(
    audit_files(tree, ["../elsewhere"]),
    Err(OutsideRoot("../elsewhere")),
  )
  assert_eq(audit_files(tree, ["/elsewhere"]), Err(OutsideRoot("/elsewhere")))
  assert_eq(audit_files(tree, ["linked"]), Err(OutsideRoot("linked")))
  assert_true(
    @core.AuditPathError::NotFound("nothing-here")
    .message()
    .contains("nothing-here"),
  )
}

///|
test "the walk of an audit does not read an entry whose real path is outside the workspace root" {
  let tree = StrictTree(
    [
      ("/repo/docs/guides/web-ui.md", "a"),
      ("/etc/secret.md", "secret"),
      ("/elsewhere/shared/deep/notes.md", "b"),
    ],
    links=[
      ("/repo/docs/guides/secret.md", "/etc/secret.md"),
      ("/repo/docs/shared", "/elsewhere/shared"),
      ("/repo/docs/loop", "/repo/docs"),
    ],
  )
  assert_eq(
    audit_paths(tree, ["docs"]),
    (
      ["docs/guides/web-ui.md"],
      [
        "docs/guides/secret.md: skipped (outside the workspace root)", "docs/shared: skipped (outside the workspace root)",
      ],
    ),
  )
}

///|
test "read_audit_files gives the lines of each file and a problem for a file that it cannot read" {
  let tree = StrictTree(
    [
      ("/repo/docs/a.md", "# Title\r\n\r\nA workflow state.\n"),
      ("/repo/docs/secret.md", "x"),
    ],
    unreadable=["/repo/docs/secret.md"],
  )
  let files = match audit_files(tree, ["docs"]) {
    Ok(found) => found.files
    Err(error) => fail(error.message())
  }
  let read = tree.run(@core.read_audit_files(files))
  assert_eq(read.documents.length(), 1)
  assert_eq(read.documents[0].path, "docs/a.md")
  assert_eq(read.documents[0].lines, [
    "# Title\r", "\r", "A workflow state.", "",
  ])
  assert_eq(read.problems, ["docs/secret.md: cannot read (Permission denied)"])
  let found = @core.audit_prose(
    [term("stage", "Stage", alt_labels=["workflow state"])],
    read.documents,
  )
  assert_eq(found.iter().map(f => (f.line.to_int(), f.excerpt)).collect(), [
    (3, "A workflow state."),
  ])
}
