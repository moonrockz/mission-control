///|
/// The link graph of one fixture bundle.
struct LinkResult {
  bundle : @okf.Bundle
  graph : @okf.Graph
  knowledge : @okf.Knowledge
}

///|
/// A fixture loaded as one bundle at the workspace root, as the server loads
/// it for an overlay verification.
struct RootBundle {
  uses_openspec : Bool
  bundle : @okf.Bundle
}

///|
struct SddWorld {
  mut fixture : Fixture?
  mut sources : Array[String]?
  mut source_problems : Int32
  mut view : @view.ResourceView?
  mut ears_facts : Array[(String, String)]
  mut links : LinkResult?
  mut root_bundle : RootBundle?
  mut scorecards : @core.WorkspaceScorecards?
  mut projection : @intent.IntentProjection?
}

///|
fn SddWorld::SddWorld() -> SddWorld {
  {
    fixture: None,
    sources: None,
    source_problems: 0,
    view: None,
    ears_facts: [],
    links: None,
    root_bundle: None,
    scorecards: None,
    projection: None,
  }
}

///|
fn SddWorld::loaded(self : SddWorld) -> Fixture raise {
  guard self.fixture is Some(f) else { fail("load a fixture first") }
  f
}

///|
/// The non-empty lines of a doc string, without the white space around them.
fn lines_of(doc : @moonspec.DocString) -> Array[String] {
  doc.content
  .split("\n")
  .map(l => l.trim().to_owned())
  .filter(l => l != "")
  .collect()
}

///|
/// A sorted copy of `lines`, so that a step compares two lists with no
/// regard to their order.
fn sorted(lines : Array[String]) -> Array[String] {
  let copy = lines.copy()
  copy.sort()
  copy
}

///|
fn workspace_root() -> @core.FolderPath raise {
  @core.FolderPath::FolderPath(virtual_root, Linux)
}

///|
fn source_line(source : @core.DomainWorkspaceSource) -> String {
  match source {
    InTree(s) => "in-tree \{s.adapter.to_string()} \{s.location.key()}"
    Mounted(_) => "mounted"
    Bundle(b) => {
      let kind = match b.kind {
        Folder => "folder"
        Okf(version~) => "okf \{version}"
      }
      let found_by = b.found_by.iter().map(s => s.to_string()).collect()
      "bundle \{b.location.key()} \{kind} found by \{found_by.join(",")}"
    }
  }
}

///|
fn SddWorld::compose_sources(
  self : SddWorld,
  declared : Array[String],
) -> Unit raise {
  let fixture = self.loaded()
  let root = workspace_root()
  let origin = @app.ConfigOrigin::ConfigOrigin(
    virtual_root + "/mission-control.toml",
  )
  let roots = declared.map(path => @core.DeclaredRoot::{
    name: @app.SourceName::SourceName(
      path.trim_start(chars="_").to_owned().replace_all(old="/", new="-"),
    ),
    path: @app.TreePath::TreePath(path),
    origin,
  })
  let plan : @core.DiscoveryPlan = {
    okf_scan: true,
    legacy: true,
    declared: ReadOnlyArray::from_array(roots),
  }
  let result = fixture.answer(
    @core.compose_workspace_sources(
      @core.workspace_id_of(root),
      root,
      @core.default_source_adapters(),
      @core.default_mount_providers(),
      [],
      [],
      plan~,
    ),
  )
  self.sources = Some(result.sources.iter().map(source_line).collect())
  self.source_problems = result.problems.length()
}

///|
fn subject_of(path : String) -> @view.Subject raise {
  @view.Subject::Unbound(
    at=@resource.Location::InWorkspace(@resource.WorkspacePath(path)),
  )
}

///|
fn SddWorld::make_view(self : SddWorld, path : String) -> Unit raise {
  let text = @text.document_text(self.loaded().text_of(path))
  let outcome = @core.resource_view_of(
    text,
    @core.ViewContext(subject=subject_of(path)),
  )
  self.view = Some(outcome.view)
}

///|
fn SddWorld::made_view(self : SddWorld) -> @view.ResourceView raise {
  guard self.view is Some(v) else { fail("make a resource view first") }
  v
}

///|
fn kind_name(kind : @view.PartKind) -> String {
  match kind {
    Section(level~) => "section \{level}"
    Heading(level~) => "heading \{level}"
    Paragraph => "paragraph"
    List => "list"
    ListItem => "list item"
    Table => "table"
    CodeBlock => "code block"
    Quote => "quote"
    Custom(name) => "custom \{name}"
  }
}

///|
/// The name of an artifact role in a feature file. The name of a requirements
/// specification starts with its baseline, because the label of the role is
/// the same for the two baselines.
fn role_name(role : @intent.ArtifactRole) -> String {
  match role {
    RequirementsSpecification(Proposed) => "Proposed requirements specification"
    RequirementsSpecification(Current) => "Current requirements specification"
    _ => role.label()
  }
}

///|
/// The offset of the first line that contains `marker`, and the range of the
/// EARS sentence on that line or on a later line: from its first `WHEN ` or
/// `IF ` to the end of the line. With `whole_line`, the range is the whole
/// line that contains `marker`.
fn requirement_range(
  text : String,
  marker : String,
  whole_line~ : Bool,
) -> @text.TextRange raise {
  let lines = text.split("\n").map(l => l.to_owned()).collect()
  let mut offset = 0
  let mut found = false
  for i, line in lines {
    if !found && line.contains(marker) {
      found = true
      if whole_line {
        return @text.TextRange(start=offset, end=offset + line.length())
      }
      for j in i..<lines.length() {
        let candidate = lines[j]
        let from = if j == i { candidate.find(marker).unwrap_or(0) } else { 0 }
        let rest = candidate.clamped_view(start=from)
        let at = match (rest.find("WHEN "), rest.find("IF ")) {
          (Some(a), Some(b)) => Some(if a < b { a } else { b })
          (Some(a), None) | (None, Some(a)) => Some(a)
          (None, None) => None
        }
        if at is Some(k) {
          return @text.TextRange(
            start=offset + from + k,
            end=offset + candidate.length(),
          )
        }
        offset += candidate.length() + 1
      }
      fail("no EARS sentence after \{marker}")
    }
    offset += line.length() + 1
  }
  fail("no line with \{marker}")
}

///|
/// The deepest part of `outline` whose text span holds `range`.
fn part_holding(
  outline : @view.Outline,
  range : @text.TextRange,
) -> @view.PartKey raise {
  let mut best : @view.PartKey? = None
  for part in outline.all_parts() {
    if part.selector() is TextSpan(span) &&
      span.start() <= range.start() &&
      range.end() <= span.end() {
      match best {
        Some(b) if b.depth() >= part.key().depth() => ()
        _ => best = Some(part.key())
      }
    }
  }
  guard best is Some(key) else { fail("no part holds the range") }
  key
}

///|
fn SddWorld::classify(
  self : SddWorld,
  marker : String,
  path : String,
  whole_line~ : Bool,
) -> Unit raise {
  let raw = self.loaded().text_of(path)
  let text = @text.document_text(raw)
  let range = requirement_range(raw, marker, whole_line~)
  let outline = @core.resource_view_of(
    text,
    @core.ViewContext(subject=subject_of(path)),
  ).view.outline()
  let part = part_holding(outline, range)
  let facts = @knowledge.classify_ears_range(text, part, range, [], outline~)
  self.ears_facts = facts
    .iter()
    .map(f => (f.key().as_str(), f.value()))
    .collect()
}

///|
fn values_of(facts : Array[(String, String)], key : String) -> Array[String] {
  facts.filter(f => f.0 == key).map(f => f.1)
}

///|
fn bundle_root(root : String) -> @okf.StoreDir raise {
  if root == "." {
    @okf.StoreDir::root()
  } else {
    @okf.StoreDir(root)
  }
}

///|
fn SddWorld::build_links(self : SddWorld, root : String) -> Unit raise {
  let fixture = self.loaded()
  let set = @okf.DocumentSet::of_texts(fixture.files[:])
  let store_root = bundle_root(root)
  let plain = @okf.load_bundle(set, root=store_root)
  let profiles : Array[&@knowledge.Profile] = if @core.bundle_uses_openspec_profile(
      root, plain,
    ) {
    [@openspec.OpenSpecProfile()]
  } else {
    []
  }
  let bundle = @knowledge.load_bundle(
    set,
    root=store_root,
    profiles=profiles[:],
  )
  let knowledge = @okf.Knowledge([bundle])
  let graph = @knowledge.build_graph(knowledge, profiles=profiles[:])
  self.links = Some({ bundle, graph, knowledge, })
}

///|
fn SddWorld::built_links(self : SddWorld) -> LinkResult raise {
  guard self.links is Some(l) else { fail("build the link graph first") }
  l
}

///|
fn bundle_path_text(path : @okf.BundlePath) -> String {
  let text = path.to_string()
  if text.has_prefix("/") {
    text.clamped_view(start=1).to_owned()
  } else {
    text
  }
}

///|
fn LinkResult::path_of(self : LinkResult, key : @okf.DocKey) -> String {
  match self.knowledge.document(key) {
    Some(doc) => bundle_path_text(doc.path())
    None => key.to_string()
  }
}

///|
fn LinkResult::key_of(self : LinkResult, path : String) -> @okf.DocKey raise {
  for doc in self.bundle.documents() {
    if bundle_path_text(doc.path()) == path {
      return @okf.DocKey::of(self.bundle, doc)
    }
  }
  fail("the bundle has no document \{path}")
}

///|
fn SddWorld::load_root_bundle(self : SddWorld) -> Unit raise {
  let fixture = self.loaded()
  let set = @okf.DocumentSet::of_texts(fixture.files[:])
  let plain = @okf.load_bundle(set, root=@okf.StoreDir::root())
  let uses_openspec = @core.bundle_uses_openspec_profile("", plain)
  let bundle = if uses_openspec {
    @knowledge.load_bundle(set, root=@okf.StoreDir::root(), profiles=[
      @openspec.OpenSpecProfile(),
    ])
  } else {
    plain
  }
  self.root_bundle = Some({ uses_openspec, bundle, })
}

///|
fn SddWorld::loaded_root_bundle(self : SddWorld) -> RootBundle raise {
  guard self.root_bundle is Some(r) else { fail("load the root bundle first") }
  r
}

///|
fn SddWorld::score(self : SddWorld) -> Unit raise {
  let fixture = self.loaded()
  let workspace = @core.workspace_id_of(workspace_root())
  let intent : @app.WorkspaceIntent = {
    workspace,
    items: [],
    specs: [],
    diagnostics: [],
  }
  let dict : @app.WorkspaceDictionary = {
    workspace,
    graphs: [],
    concepts: [],
    findings: [],
    ambiguities: [],
    problems: [],
  }
  self.scorecards = Some(
    @core.evaluate_sdlc_pure(
      workspace,
      intent,
      dict,
      @core.WorkspaceWorkflow::default(),
      docs=fixture.files_under("openspec")[:],
    ),
  )
}

///|
fn SddWorld::scored(self : SddWorld) -> @core.WorkspaceScorecards raise {
  guard self.scorecards is Some(s) else { fail("score the fixture first") }
  s
}

///|
fn SddWorld::project(self : SddWorld) -> Unit raise {
  let fixture = self.loaded()
  let files = []
  for pair in fixture.files_under("openspec") {
    files.push((@intent.DocumentPath(pair.0), pair.1))
  }
  let urn = @core.workspace_id_of(workspace_root()).to_string()
  self.projection = Some(
    @core.OpenSpecIntentAdapter().project(
      workspace_urn=urn,
      ReadOnlyArray::from_array(files),
    ),
  )
}

///|
fn SddWorld::project_superpowers(self : SddWorld) -> Unit raise {
  let fixture = self.loaded()
  let files = []
  for pair in fixture.files {
    files.push((@intent.DocumentPath(pair.0), pair.1))
  }
  let urn = @core.workspace_id_of(workspace_root()).to_string()
  self.projection = Some(
    @core.SuperpowersIntentAdapter().project(
      workspace_urn=urn,
      ReadOnlyArray::from_array(files),
    ),
  )
}

///|
fn SddWorld::project_default_adapters(self : SddWorld) -> Unit raise {
  let fixture = self.loaded()
  let files = []
  for pair in fixture.files {
    files.push((@intent.DocumentPath(pair.0), pair.1))
  }
  let urn = @core.workspace_id_of(workspace_root()).to_string()
  self.projection = Some(
    @intent.run_adapters(
      @core.default_intent_adapters(),
      workspace_urn=urn,
      ReadOnlyArray::from_array(files),
    ),
  )
}

///|
fn SddWorld::projected(self : SddWorld) -> @intent.IntentProjection raise {
  guard self.projection is Some(p) else { fail("project the fixture first") }
  p
}

///|
fn SddWorld::item(self : SddWorld, slug : String) -> @intent.IntentItem raise {
  for item in self.projected().items() {
    if item.slug() == slug {
      return item
    }
  }
  fail("the projection has no item \{slug}")
}

///|
fn status_name(status : @intent.IntentStatus) -> String {
  match status {
    Active => "Active"
    ReadyToVerify => "ReadyToVerify"
    Archived => "Archived"
    Blocked(_) => "Blocked"
  }
}
