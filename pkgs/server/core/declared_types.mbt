// The types that the RDF files of a workspace declare below a built-in class
// (design TYP-5). They come from the same files as the Data Dictionary.

///|
/// The statements about classes of the files of an earlier load. A load parses
/// only the files whose text changed. The owner of the cache keeps one for each
/// workspace.
pub struct ClassFileCache {
  /// The fingerprint of the text and the statements, by rank, base IRI and
  /// name of the file. A file with an error has no statements.
  priv mut entries : Map[String, (String, @types.ClassStatements?)]
  priv mut next : Map[String, (String, @types.ClassStatements?)]
  priv mut parsed : Int32
}

///|
pub fn ClassFileCache::ClassFileCache() -> ClassFileCache {
  { entries: Map([]), next: Map([]), parsed: 0, }
}

///|
/// The number of files that the loads with this cache parsed.
pub fn ClassFileCache::parsed_files(self : ClassFileCache) -> Int32 {
  self.parsed
}

///|
/// The rank of the source in the order of TYP-6.
fn DictGraphSpec::rank(self : DictGraphSpec) -> @types.SourceRank {
  match (self.origin, self.container) {
    (Local, _) => LocalDictionary
    (_, Workspace) => WorkspaceBundle
    _ => Mount
  }
}

///|
/// The name of a file in a problem: the path from the workspace root for a file
/// of the workspace, and else the name of the mount or of the standard and the
/// path in it. The name has no host path.
fn DictGraphSpec::file_name(self : DictGraphSpec, rel : String) -> String {
  match self.container {
    Workspace => self.container_path(rel)
    Mount(name) => "\{name}:\{self.container_path(rel)}"
    Standards(_) => "\{self.name}/\{rel}"
  }
}

///|
fn class_statements_of(
  spec : DictGraphSpec,
  rel : String,
  dataset : @rdf.Dataset,
) -> @types.ClassStatements {
  @types.ClassStatements::of_dataset(
    dataset,
    rank=spec.rank(),
    file=spec.file_name(rel),
  )
}

///|
/// Reads the statements about classes of the files of one source, and parses
/// only the files that the cache does not have.
fn read_class_files(
  spec : DictGraphSpec,
  files : Array[RdfFileToRead],
  cache : ClassFileCache,
  load : DictLoad,
) -> Inquiry[Unit] {
  read_rdf_texts(spec, files, load.problems, (index, file, text) => {
    let base = dictionary_base_iri(
      spec.container,
      spec.container_path(file.rel),
    )
    let key = "\{@debug.to_string(spec.rank())} \{base} \{spec.file_name(file.rel)}"
    let fingerprint = raw_byte_fingerprint(@utf8.encode(text))
    let statements = match cache.entries.get(key) {
      Some((known, statements)) if known == fingerprint => statements
      _ => {
        cache.parsed += 1
        match parse_dictionary_file(spec, file.rel, index, text) {
          Ok(dataset) => Some(class_statements_of(spec, file.rel, dataset))
          Err(_) => None
        }
      }
    }
    cache.next[key] = (fingerprint, statements)
    if statements is Some(statements) {
      load.classes.push(statements)
    }
  })
}

///|
/// The index of the declared types of these files.
fn type_index_of(classes : Array[@types.ClassStatements]) -> @types.TypeIndex {
  @types.TypeIndex(builtins=builtin_types(), files=classes[:])
}

///|
/// Reads the declared types of a workspace from the files that the Data
/// Dictionary of the workspace reads. The dictionary reports the files that
/// cannot be read, so this load does not report them again.
pub fn load_declared_types(
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  cache~ : ClassFileCache = ClassFileCache(),
) -> Inquiry[@types.TypeIndex] {
  cache.next = Map([])
  load_dictionary_sources(workspace_root, sources, Classes(cache)).map(load => {
    cache.entries = cache.next
    type_index_of(load.classes)
  })
}

///|
/// The problems of the declared types as lines of text, each with its files.
pub fn type_problem_texts(types : @types.TypeIndex) -> ReadOnlyArray[String] {
  let out : Array[String] = []
  for problem in types.problems() {
    let files = shown_files(problem.files())
    if files.is_empty() {
      out.push(problem.message())
    } else {
      out.push("\{files}: \{problem.message()}")
    }
  }
  if types.more_problems() > 0 {
    out.push(
      "\{types.more_problems()} more problems of declared types are not shown",
    )
  }
  ReadOnlyArray::from_array(out)
}

///|
/// The most files that one problem shows. A circle can have thousands.
let shown_problem_files : Int32 = 5

///|
fn shown_files(files : ReadOnlyArray[String]) -> String {
  let shown = files.iter().take(shown_problem_files).join(", ")
  let more = files.length() - shown_problem_files
  if more > 0 {
    "\{shown} and \{more} more files"
  } else {
    shown
  }
}

///|
/// Adds the nearest built-in class to a class that the workspace declares.
fn with_builtin_ancestor(
  concept : @app.WireDictionaryConcept,
  types : @types.TypeIndex,
) -> @app.WireDictionaryConcept {
  guard concept.origin != Intrinsic &&
    concept.kind is Class &&
    types.find(concept.iri) is Some(declared) else {
    return concept
  }
  { ..concept, builtin_ancestor: Some(declared.ancestor()), }
}
