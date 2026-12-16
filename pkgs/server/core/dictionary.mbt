///|
/// Raised when creating or merging a local SKOS concept fails validation or parsing.
#derive(Eq, Debug)
pub(all) suberror DictionaryConceptError {
  EmptyLabel
  EmptyDefinition
  ExistingTurtleInvalid(String)
}

///|
pub extend DictionaryConceptError with Eq::{not_equal, equal}

///|
pub extend DictionaryConceptError with @debug.Debug::{to_repr}

///|
/// Human-readable message for a `DictionaryConceptError`.
pub fn DictionaryConceptError::message(self : DictionaryConceptError) -> String {
  match self {
    EmptyLabel => "A concept preferred label must not be empty."
    EmptyDefinition => "A concept definition must not be empty."
    ExistingTurtleInvalid(detail) =>
      "Existing local dictionary Turtle could not be parsed: \{detail}"
  }
}

///|
fn skos_exact_match_iri() -> @rdf.Iri {
  @rdf.Iri("http://www.w3.org/2004/02/skos/core#exactMatch") catch {
    _ => abort("valid skos:exactMatch IRI")
  }
}

///|
fn owl_different_from_iri() -> @rdf.Iri {
  @rdf.Iri("http://www.w3.org/2002/07/owl#differentFrom") catch {
    _ => abort("valid owl:differentFrom IRI")
  }
}

///|
fn dcterms_is_replaced_by_iri() -> @rdf.Iri {
  @rdf.Iri("http://purl.org/dc/terms/isReplacedBy") catch {
    _ => abort("valid dcterms:isReplacedBy IRI")
  }
}

///|
fn is_preserved_mapping_predicate(pred : @rdf.Iri) -> Bool {
  pred == skos_exact_match_iri() ||
  pred == owl_different_from_iri() ||
  pred == dcterms_is_replaced_by_iri()
}

///|
fn extract_iri_objects_by_predicate(
  dataset : @rdf.Dataset,
  subject_iri : @rdf.Iri,
  predicate : @rdf.Iri,
) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  let target_sub = @rdf.Subject::IriSubject(subject_iri)
  for q in dataset.quads() {
    if q.subject() == target_sub && q.predicate() == predicate {
      if q.object() is IriObject(obj) {
        let s = obj.as_str()
        if !out.contains(s) {
          out.push(s)
        }
      }
    }
  }
  out.sort_by(code_point_compare)
  ReadOnlyArray::from_array(out)
}

///|
fn local_dictionary_prefixes() -> Array[(String, @rdf.Iri)] {
  dictionary_prefixes()
}

///|
/// Validates a new local SKOS concept, merges it into `existing_ttl` (if any),
/// and returns the updated canonical Turtle serialization.
pub fn merge_local_concept_turtle(
  existing_ttl : String,
  pref_label~ : String,
  definition~ : String,
  alt_labels~ : ReadOnlyArray[String] = [],
) -> String raise DictionaryConceptError {
  let clean_label = pref_label.trim().to_owned()
  guard !clean_label.is_empty() else { raise EmptyLabel }
  let clean_def = definition.trim().to_owned()
  guard !clean_def.is_empty() else { raise EmptyDefinition }
  let existing : @rdf.Dataset = if existing_ttl.trim().is_empty() {
    @rdf.Dataset::empty()
  } else {
    @rdf.parse_turtle(existing_ttl) catch {
      err => raise ExistingTurtleInvalid(@debug.to_string(err))
    }
  }
  let existing_concepts = @rdf.extract_skos_concepts(existing)
  let existing_iri_for_label : @rdf.Iri? = existing_concepts
    .iter()
    .find_first(c => c.pref_label() == clean_label)
    .map(c => c.iri())
  let concept_iri : @rdf.Iri = match existing_iri_for_label {
    Some(iri) => iri
    None => {
      let occupied : Map[String, Bool] = Map([])
      for q in existing.quads() {
        match q.subject() {
          IriSubject(iri) => occupied[iri.as_str()] = true
          BlankSubject(_) => ()
        }
      }
      let base_slug = slug_of(clean_label, "concept")
      let mut candidate_slug = base_slug
      let mut suffix = 2
      while occupied.contains(
              "https://mission-control.local/dict/\{candidate_slug}",
            ) {
        candidate_slug = "\{base_slug}-\{suffix}"
        suffix += 1
      }
      @rdf.Iri("https://mission-control.local/dict/\{candidate_slug}") catch {
        _ =>
          @rdf.Iri("https://mission-control.local/dict/concept") catch {
            _ => abort("fallback concept IRI is valid")
          }
      }
    }
  }
  let clean_alts : Array[String] = []
  for raw in alt_labels {
    let trimmed = raw.trim().to_owned()
    if !trimmed.is_empty() {
      clean_alts.push(trimmed)
    }
  }
  let concept = @rdf.SkosConcept(
    iri=concept_iri,
    pref_label=clean_label,
    definition=clean_def,
    alt_labels=clean_alts,
  )
  let new_quads = @rdf.concept_to_quads(concept)
  let subject = @rdf.Subject::IriSubject(concept_iri)
  let kept : Array[@rdf.Quad] = []
  for q in existing.quads() {
    if q.subject() != subject || is_preserved_mapping_predicate(q.predicate()) {
      kept.push(q)
    }
  }
  for q in new_quads {
    if !kept.contains(q) {
      kept.push(q)
    }
  }
  let merged = @rdf.Dataset(kept)
  let triples = merged.triples_in(DefaultGraph)
  @rdf.serialize_turtle(triples, prefixes=local_dictionary_prefixes())
}

///|
fn term_kind_wire(kind : @rdf.TermKind) -> @app.DictionaryTermKind {
  match kind {
    Concept => Concept
    Class => Class
    Property => Property
  }
}

///|
/// The name of the graph of a term when it is not the graph of the source:
/// the IRI, or `_:<label>` for a blank graph name.
fn source_graph_of(
  graph : @rdf.GraphName,
  spec_graph : @rdf.GraphName,
) -> String? {
  if graph == spec_graph {
    return None
  }
  match graph {
    NamedGraph(iri) => Some(iri.as_str())
    BlankGraph(id) => Some("_:\{id.as_str()}")
    DefaultGraph => None
  }
}

///|
fn render_concept_wire(
  term : @rdf.VocabularyTerm,
  spec : DictGraphSpec,
  dataset : @rdf.Dataset,
) -> @app.WireDictionaryConcept {
  let exact_matches = extract_iri_objects_by_predicate(
    dataset,
    term.iri(),
    skos_exact_match_iri(),
  )
  let different_from = extract_iri_objects_by_predicate(
    dataset,
    term.iri(),
    owl_different_from_iri(),
  )
  let triples : Array[@rdf.Triple] = term
    .to_quads()
    .iter()
    .map(q => q.triple())
    .collect()
  let target_sub = @rdf.Subject::IriSubject(term.iri())
  for q in dataset.quads() {
    if q.subject() == target_sub &&
      (
        q.predicate() == skos_exact_match_iri() ||
        q.predicate() == owl_different_from_iri()
      ) {
      let tr = q.triple()
      if !triples.contains(tr) {
        triples.push(tr)
      }
    }
  }
  let ro_triples = ReadOnlyArray::from_array(triples)
  let prefixes = local_dictionary_prefixes()
  let turtle = @rdf.serialize_turtle(ro_triples, prefixes~)
  let jsonld = @rdf.serialize_jsonld(ro_triples, prefixes~)
  {
    iri: term.iri().as_str(),
    kind: term_kind_wire(term.kind()),
    source_graph: source_graph_of(term.graph(), spec.graph_name()),
    graph_id: spec.id,
    graph_name: spec.name,
    origin: spec.origin,
    access: spec.access,
    pref_label: term.label(),
    definition: term.definition(),
    alt_labels: term.alt_labels(),
    deprecated: term.deprecated(),
    broader: ReadOnlyArray::from_array(
      term.broader().iter().map(i => i.as_str()).collect(),
    ),
    narrower: ReadOnlyArray::from_array(
      term.narrower().iter().map(i => i.as_str()).collect(),
    ),
    related: ReadOnlyArray::from_array(
      term.related().iter().map(i => i.as_str()).collect(),
    ),
    exact_matches,
    different_from,
    builtin_ancestor: None,
    constraints: ReadOnlyArray::from_array(
      term.constraints().iter().map(c => c.summary()).collect(),
    ),
    turtle,
    jsonld,
  }
}

///|
fn ascii_lower(text : String) -> String {
  let buf = StringBuilder()
  for c in text {
    if c is ('A'..<='Z') {
      buf.write_char((c.to_int() + 32).unsafe_to_char())
    } else {
      buf.write_char(c)
    }
  }
  buf.to_string()
}

///|
/// Runs the Prose Term Audit over the live intent documents of a workspace
/// against all loaded Data Dictionary concepts, and gives one finding for each
/// label of each document: the first line that has it.
///
/// `replaced_by` gives the replacements of a deprecated concept by its IRI
/// (`dcterms:isReplacedBy`). The suggested term of a deprecated concept is its
/// replacement, then its first related concept, then the concept itself.
pub fn audit_intent_prose(
  concepts : ReadOnlyArray[@app.WireDictionaryConcept],
  intent : @app.WorkspaceIntent,
  replaced_by~ : Map[String, ReadOnlyArray[String]] = Map([]),
) -> ReadOnlyArray[@app.WireTermAuditFinding] {
  let documents : Array[AuditDocument] = []
  for item in intent.items {
    for doc in item.packet.documents {
      documents.push({ path: doc.path, lines: doc.source_lines, })
    }
  }
  let occurrences = audit_prose(
    audit_terms(concepts, replaced_by~),
    ReadOnlyArray::from_array(documents),
  )
  let findings : Array[@app.WireTermAuditFinding] = []
  let seen : Map[String, Bool] = Map([])
  for occurrence in occurrences {
    let dedup = "\{occurrence.path}::\{occurrence.label}"
    if seen.contains(dedup) {
      continue
    }
    seen[dedup] = true
    let (suggested_label, suggested_iri) = match occurrence.preferred {
      Some(term) => (term.label, term.iri)
      None => (occurrence.term_label, occurrence.iri)
    }
    findings.push({
      id: "audit-\{findings.length() + 1}",
      kind: match occurrence.kind {
        Deprecated => "deprecated_synonym"
        NonPreferred => "synonym_normalization"
      },
      term: occurrence.label,
      suggested_label,
      suggested_iri,
      document_path: occurrence.path,
      excerpt: occurrence.excerpt,
    })
  }
  ReadOnlyArray::from_array(findings)
}

///|
/// What makes a dictionary graph.
priv enum DictSourceKind {
  /// A local or mounted dictionary folder. It gives a graph also when it has
  /// no RDF files.
  DictionaryFolder
  /// A knowledge bundle. It gives a graph only when it has RDF files.
  KnowledgeBundle
}

///|
/// One source that gives a named graph of the Data Dictionary.
priv struct DictGraphSpec {
  id : String
  name : String
  kind : DictSourceKind
  origin : @app.DictionaryGraphOrigin
  access : @app.SourceAccess
  origin_path : String
  /// The lexical folder of the source.
  folder : FolderPath
  container : FileContainer
  /// The real path of the workspace root or of the mount root. The walk
  /// skips each file and folder whose real path is outside it.
  containment_root : FolderPath
  /// The folder path from the container root, `/`-separated. Empty for the
  /// container root.
  rel_folder : String
}

///|
/// The graph of the source: the graph id as an IRI.
fn DictGraphSpec::graph_name(self : DictGraphSpec) -> @rdf.GraphName {
  match (Some(@rdf.Iri(self.id)) catch { _ => None }) {
    Some(iri) => NamedGraph(iri)
    None => DefaultGraph
  }
}

///|
/// The path of a file from the container root, from its path in the source
/// folder.
fn DictGraphSpec::container_path(self : DictGraphSpec, rel : String) -> String {
  if self.rel_folder.is_empty() {
    rel
  } else {
    "\{self.rel_folder}/\{rel}"
  }
}

///|
fn truncate_chars(text : String, max_chars : Int32) -> String {
  let chars = text.iter().collect()
  if chars.length() <= max_chars {
    return text
  }
  let keep = if max_chars > 3 { max_chars - 3 } else { max_chars }
  let buf = StringBuilder()
  for i in 0..<keep {
    buf.write_char(chars[i])
  }
  if max_chars > 3 {
    buf.write_string("...")
  }
  buf.to_string()
}

///|
/// The key of the folder of a source: the canonical key of its real path when
/// the path resolves, and of its lexical folder otherwise.
fn folder_owner_key(
  folder : FolderPath,
  source_roots : Array[SourceRoot],
) -> String {
  let lexical = folder.canonical_key()
  for root in source_roots {
    if root.folder.canonical_key() == lexical && root.real is Some(real) {
      return real.canonical_key()
    }
  }
  lexical
}

///|
/// The specs with one owner for each folder. Two sources can have the same
/// folder, for example a dictionary mount whose root also has an OKF index.
/// Without one owner, the walk of each of them loads all the files of the
/// folder. A dictionary folder owns the folder over a bundle, because the
/// user configured it and it gives a graph also with no RDF files. Of two
/// sources of the same kind, the first one owns the folder.
fn one_owner_per_folder(
  specs : Array[DictGraphSpec],
  source_roots : Array[SourceRoot],
) -> Array[DictGraphSpec] {
  let owners : Array[DictGraphSpec] = []
  let index_of : Map[String, Int32] = Map([])
  for spec in specs {
    let key = folder_owner_key(spec.folder, source_roots)
    match index_of.get(key) {
      None => {
        index_of.set(key, owners.length())
        owners.push(spec)
      }
      Some(i) =>
        if owners[i].kind is KnowledgeBundle && spec.kind is DictionaryFolder {
          owners[i] = spec
        }
    }
  }
  owners
}

///|
/// The roots of the sources other than `spec`.
fn other_roots(
  spec : DictGraphSpec,
  source_roots : Array[SourceRoot],
) -> ReadOnlyArray[SourceRoot] {
  let own = spec.folder.canonical_key()
  ReadOnlyArray::from_array(
    source_roots.filter(root => root.folder.canonical_key() != own),
  )
}

///|
/// One file of the local dictionary folder that the loader read.
#derive(Eq, Debug)
pub(all) struct LocalDictionaryFile {
  /// The path from the local dictionary folder, with `/` between the names.
  path : String
  /// The path from the workspace root, with `/` between the names.
  workspace_path : String
  /// The real path of the file, which the loader read.
  real : FolderPath
  text : String
  /// The IRI of each subject of a statement of the file, in dataset order.
  /// `None` when the file has an error.
  subjects : ReadOnlyArray[String]?
}

///|
/// A loaded Data Dictionary, with the facts that the dictionary commands need
/// and that the wire type does not have.
pub(all) struct LoadedDictionary {
  dictionary : @app.WorkspaceDictionary
  /// The replacements of a term (`dcterms:isReplacedBy`), by the IRI of the
  /// term, in dataset order.
  replaced_by : Map[String, ReadOnlyArray[String]]
  /// The files of the local dictionary folder, in the order of the walk.
  local_files : ReadOnlyArray[LocalDictionaryFile]
  /// The IRI of each subject of a statement of a graph of the dictionary, and
  /// of each term of the intrinsic vocabulary.
  subjects : Map[String, Unit]
  /// The classes that the same files declare below a built-in class.
  types : @types.TypeIndex
}

///|
/// What the load of the graphs of a dictionary collects.
priv struct DictLoad {
  definitions : Array[DictionaryDefinition]
  source_roots : Array[SourceRoot]
  graphs : Array[@app.WireDictionaryGraph]
  concepts : Array[@app.WireDictionaryConcept]
  problems : Array[String]
  replaced : Map[String, Array[String]]
  local_files : Array[LocalDictionaryFile]
  subjects : Map[String, Unit]
  /// The statements about classes of each file.
  classes : Array[@types.ClassStatements]
  want : DictWant
}

///|
/// What a load makes from the files of a dictionary.
priv enum DictWant {
  /// The graphs, the terms and the declared types.
  Dictionary
  /// Only the statements about classes.
  Classes(ClassFileCache)
}

///|
fn DictLoad::DictLoad(
  problems : Array[String],
  source_roots : Array[SourceRoot],
  want : DictWant,
) -> DictLoad {
  {
    definitions: [],
    source_roots,
    graphs: [],
    concepts: [],
    problems,
    replaced: Map([]),
    local_files: [],
    subjects: Map([]),
    classes: [],
    want,
  }
}

///|
/// The IRI of each subject of a dataset, one time each, in dataset order.
fn iri_subjects(dataset : @rdf.Dataset) -> Array[String] {
  let seen : Map[String, Unit] = Map([])
  for quad in dataset.quads() {
    if quad.subject() is IriSubject(iri) {
      seen.set(iri.as_str(), ())
    }
  }
  seen.keys().collect()
}

///|
/// Adds the replacements of each term to `replaced`, one time each.
fn collect_replacements(
  terms : ReadOnlyArray[@rdf.VocabularyTerm],
  replaced : Map[String, Array[String]],
) -> Unit {
  for term in terms {
    let targets = term.replaced_by()
    if targets.is_empty() {
      continue
    }
    let key = term.iri().as_str()
    let list = match replaced.get(key) {
      Some(list) => list
      None => {
        let list = []
        replaced.set(key, list)
        list
      }
    }
    for target in targets {
      if !list.contains(target.as_str()) {
        list.push(target.as_str())
      }
    }
  }
}

///|
/// The replacements of each term, as the audit reads them.
fn read_only_replacements(
  replaced : Map[String, Array[String]],
) -> Map[String, ReadOnlyArray[String]] {
  let out : Map[String, ReadOnlyArray[String]] = Map([])
  for iri, targets in replaced {
    out.set(iri, ReadOnlyArray::from_array(targets))
  }
  out
}

///|
fn load_graph_specs(
  specs : Array[DictGraphSpec],
  idx : Int32,
  load : DictLoad,
) -> Inquiry[Unit] {
  if idx >= specs.length() {
    return Done(())
  }
  let spec = specs[idx]
  let next = () => load_graph_specs(specs, idx + 1, load)
  let on_file = (file : RdfFileToRead, text : String, parsed : @rdf.Dataset?) => {
    if parsed is Some(dataset) {
      load.classes.push(class_statements_of(spec, file.rel, dataset))
    }
    if spec.origin is Local {
      load.local_files.push({
        path: file.rel,
        workspace_path: spec.container_path(file.rel),
        real: file.real,
        text,
        subjects: parsed.map(dataset => {
          ReadOnlyArray::from_array(iri_subjects(dataset))
        }),
      })
    }
  }
  walk_rdf_files(spec, other_roots(spec, load.source_roots), load.problems).then(files => {
      if files.is_empty() && spec.kind is KnowledgeBundle {
        return next()
      }
      if load.want is Classes(cache) {
        return read_class_files(spec, files, cache, load).then(_ => next())
      }
      read_rdf_files(spec, files, load.problems, on_file~).then(dataset => {
        collect_definitions(dataset, spec, load.definitions)
        let terms = @rdf.extract_vocabulary_terms(dataset)
        for term in terms {
          load.concepts.push(render_concept_wire(term, spec, dataset))
        }
        collect_replacements(terms, load.replaced)
        for subject in iri_subjects(dataset) {
          load.subjects.set(subject, ())
        }
        load.graphs.push({
          id: spec.id,
          name: spec.name,
          origin: spec.origin,
          access: spec.access,
          origin_path: spec.origin_path,
          concept_count: terms.length(),
        })
        next()
      })
    },
  )
}

///|
/// The roots of the bundle, dictionary and OpenSpec sources. The walk of one
/// source does not enter the root of another source, so each file goes to one
/// graph only.
fn dictionary_source_roots(
  sources : DomainWorkspaceSources,
) -> Array[FolderPath] {
  let roots : Array[FolderPath] = []
  for src in sources.sources {
    match src {
      InTree(in_tree) => roots.push(in_tree.path)
      Mounted(Resolved(mount)) if mount.role is (Dictionary | Intent) =>
        roots.push(mount.resolved_root)
      Bundle(bundle) => roots.push(bundle.path)
      Mounted(_) => ()
    }
  }
  roots
}

///|
/// Resolves the real path of each source root. A root whose real path does
/// not resolve keeps only its lexical folder.
fn resolve_source_roots(
  folders : Array[FolderPath],
  idx : Int32,
  roots : Array[SourceRoot],
) -> Inquiry[Unit] {
  if idx >= folders.length() {
    return Done(())
  }
  let folder = folders[idx]
  RealPath(folder, answer => {
    let real = match answer {
      Resolved(real) => Some(real)
      Missing | TimedOut | Failed(_) => None
    }
    roots.push({ folder, real, })
    resolve_source_roots(folders, idx + 1, roots)
  })
}

///|
/// The available mounts that a dictionary graph needs: the dictionary mounts
/// and the mounts that hold an available bundle.
fn dictionary_mounts(
  sources : DomainWorkspaceSources,
) -> Array[DomainResolvedMount] {
  let bundle_mounts : Array[@app.SourceId] = []
  for src in sources.sources {
    if src is Bundle(bundle) &&
      bundle.status is Available &&
      bundle.container is Mount(mount_id) {
      bundle_mounts.push(mount_id)
    }
  }
  sources.sources
  .iter()
  .filter_map(src => {
    match src {
      Mounted(Resolved(mount)) if mount.status is Available &&
        (mount.role is Dictionary || bundle_mounts.contains(mount.id)) =>
        Some(mount)
      _ => None
    }
  })
  .collect()
}

///|
/// Resolves the real path of the root of each mount, keyed by the mount source
/// id. A mount whose root does not resolve gives no entry.
fn resolve_mount_roots(
  mounts : Array[DomainResolvedMount],
  idx : Int32,
  roots : Map[@app.SourceId, FolderPath],
  problems : Array[String],
) -> Inquiry[Unit] {
  if idx >= mounts.length() {
    return Done(())
  }
  let mount = mounts[idx]
  RealPath(mount.resolved_root, answer => {
    match answer {
      Resolved(real) => roots.set(mount.id, real)
      Missing => ()
      TimedOut =>
        problems.push(
          "\{mount.name.to_string()}: cannot resolve the mount root (timed out)",
        )
      Failed(reason) =>
        problems.push(
          "\{mount.name.to_string()}: cannot resolve the mount root (\{reason})",
        )
    }
    resolve_mount_roots(mounts, idx + 1, roots, problems)
  })
}

///|
/// The folder path of a bundle from its container root. Empty for the root.
fn bundle_rel_folder(location : @app.BundleLocation) -> String {
  match location {
    Root => ""
    Subpath(path) => path.to_string()
  }
}

///|
/// Makes the graph spec of each local dictionary, mounted dictionary and
/// available bundle source.
fn dictionary_graph_specs(
  sources : DomainWorkspaceSources,
  real_root : FolderPath?,
  mount_roots : Map[@app.SourceId, FolderPath],
  problems : Array[String],
) -> Array[DictGraphSpec] {
  let specs : Array[DictGraphSpec] = []
  for src in sources.sources {
    match src {
      InTree(in_tree) if in_tree.role is Dictionary &&
        in_tree.status is Available =>
        match real_root {
          Some(root) =>
            specs.push({
              id: "urn:mc:dict:local",
              name: "Local Dictionary",
              kind: DictionaryFolder,
              origin: Local,
              access: ReadWrite,
              origin_path: in_tree.location.key(),
              folder: in_tree.path,
              container: Workspace,
              containment_root: root,
              rel_folder: match in_tree.location {
                WorkspaceRoot => ""
                Subpath(path) => path.to_string()
              },
            })
          None =>
            problems.push(
              "Local Dictionary: skipped because workspace root canonical path could not be verified.",
            )
        }
      Mounted(Resolved(mount)) if mount.role is Dictionary &&
        mount.status is Available =>
        if mount_roots.get(mount.id) is Some(root) {
          specs.push({
            id: "urn:mc:dict:mount:\{mount.name.to_string()}",
            name: mount.name.to_string(),
            kind: DictionaryFolder,
            origin: Mount,
            access: mount.access,
            origin_path: mount.target.display(),
            folder: mount.resolved_root,
            container: Mount(mount.name.to_string()),
            containment_root: root,
            rel_folder: "",
          })
        }
      Bundle(bundle) if bundle.status is Available =>
        match bundle.container {
          Workspace =>
            match real_root {
              Some(root) =>
                specs.push({
                  id: bundle.id.to_string(),
                  name: bundle.location.key(),
                  kind: KnowledgeBundle,
                  origin: Bundle,
                  access: ReadOnly,
                  origin_path: bundle.location.key(),
                  folder: bundle.path,
                  container: Workspace,
                  containment_root: root,
                  rel_folder: bundle_rel_folder(bundle.location),
                })
              None =>
                problems.push(
                  "\{bundle.location.key()}: skipped because workspace root canonical path could not be verified.",
                )
            }
          Mount(mount_id) => {
            let mount = sources.sources
              .iter()
              .filter_map(other => {
                match other {
                  Mounted(Resolved(m)) if m.id == mount_id => Some(m)
                  _ => None
                }
              })
              .head()
            match mount {
              None => problems.push("\{bundle.id.to_string()}: mount not found")
              Some(m) =>
                if mount_roots.get(m.id) is Some(root) {
                  specs.push({
                    id: bundle.id.to_string(),
                    name: "\{m.name.to_string()}:\{bundle.location.key()}",
                    kind: KnowledgeBundle,
                    origin: Bundle,
                    access: m.access,
                    origin_path: "\{m.name.to_string()}:\{bundle.location.key()}",
                    folder: bundle.path,
                    container: Mount(m.name.to_string()),
                    containment_root: root,
                    rel_folder: bundle_rel_folder(bundle.location),
                  })
                }
            }
          }
        }
      _ => ()
    }
  }
  specs
}

///|
/// Pure `Inquiry` loading all available local (`.mission-control/dictionary`)
/// and mounted (`role = "dictionary"`) dictionaries and all available
/// knowledge bundles into named graphs for a workspace, and running live Prose
/// Term Audit against `intent`.
pub fn inspect_workspace_dictionary(
  workspace_id : @app.WorkspaceId,
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  intent : @app.WorkspaceIntent,
) -> Inquiry[@app.WorkspaceDictionary] {
  load_workspace_dictionary(workspace_id, workspace_root, sources, intent).map(loaded => {
    loaded.dictionary
  })
}

///|
/// Loads the files of each dictionary source of a workspace into `load`: the
/// local and the mounted dictionaries, the knowledge bundles, and the
/// installed standards. The result does not have the intrinsic vocabulary.
fn load_dictionary_sources(
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  want : DictWant,
) -> Inquiry[DictLoad] {
  RealPath(workspace_root, root_ans => {
    let problems : Array[String] = []
    let real_root_opt : FolderPath? = match root_ans {
      Resolved(real_root) => Some(real_root)
      Missing => {
        problems.push(
          "Workspace root missing while verifying dictionary confinement.",
        )
        None
      }
      TimedOut => {
        problems.push(
          "Timed out resolving workspace root for dictionary confinement.",
        )
        None
      }
      Failed(reason) => {
        problems.push(
          "Failed resolving workspace root for dictionary confinement: \{reason}",
        )
        None
      }
    }
    let mount_roots : Map[@app.SourceId, FolderPath] = Map([])
    let source_roots : Array[SourceRoot] = []
    resolve_mount_roots(dictionary_mounts(sources), 0, mount_roots, problems)
    .then(_ => {
      resolve_source_roots(dictionary_source_roots(sources), 0, source_roots)
    })
    .then(_ => {
      let specs = one_owner_per_folder(
        dictionary_graph_specs(sources, real_root_opt, mount_roots, problems),
        source_roots,
      )
      let load = DictLoad(problems, source_roots, want)
      load_graph_specs(specs, 0, load)
      .then(_ => load_standards_graphs(real_root_opt, load))
      .map(_ => load)
    })
  })
}

///|
/// The load of `inspect_workspace_dictionary`, with the replacements of the
/// terms, the files of the local dictionary folder, the subjects of the
/// statements and the declared types. The dictionary commands read these
/// facts.
pub fn load_workspace_dictionary(
  workspace_id : @app.WorkspaceId,
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  intent : @app.WorkspaceIntent,
) -> Inquiry[LoadedDictionary] {
  load_dictionary_sources(workspace_root, sources, Dictionary).map(load => {
    let (intrinsic_graph, intrinsic_concepts) = intrinsic_dictionary_entries()
    load.graphs.push(intrinsic_graph)
    for c in intrinsic_concepts {
      load.concepts.push(c)
      load.subjects.set(c.iri, ())
    }
    report_standards_conflicts(load)
    let types = type_index_of(load.classes)
    for problem in type_problem_texts(types) {
      load.problems.push(problem)
    }
    load.concepts.sort_by((a, b) => a.pref_label.lexical_compare(b.pref_label))
    let ro_concepts = ReadOnlyArray::from_iter(
      load.concepts.iter().map(c => with_builtin_ancestor(c, types)),
    )
    let ambiguities = collect_dictionary_ambiguities(ro_concepts)
    let replaced_by = read_only_replacements(load.replaced)
    let findings = audit_intent_prose(ro_concepts, intent, replaced_by~)
    {
      dictionary: {
        workspace: workspace_id,
        graphs: ReadOnlyArray::from_array(load.graphs),
        concepts: ro_concepts,
        findings,
        ambiguities,
        problems: ReadOnlyArray::from_array(load.problems),
      },
      replaced_by,
      local_files: ReadOnlyArray::from_array(load.local_files),
      subjects: load.subjects,
      types,
    }
  })
}
