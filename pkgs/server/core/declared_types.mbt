// The types that the RDF files of a workspace declare below a built-in class
// (design TYP-5). They come from the same files as the Data Dictionary.

///|
/// The statements about classes of the files of an earlier load. A load parses
/// only the files whose text changed. The owner of the cache keeps one for each
/// workspace.
pub struct ClassFileCache {
  /// The fingerprint of the text, and the statements or the error of the file,
  /// by rank, base IRI and name of the file.
  priv mut entries : Map[
    String,
    (String, Result[@types.ClassStatements, String]),
  ]
  priv mut next : Map[String, (String, Result[@types.ClassStatements, String])]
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
          Ok(dataset) => Ok(class_statements_of(spec, file.rel, dataset))
          Err(problem) => Err(problem)
        }
      }
    }
    cache.next[key] = (fingerprint, statements)
    match statements {
      Ok(statements) => load.classes.push(statements)
      Err(problem) =>
        load.problems.push("\{spec.file_name(file.rel)}: \{problem}")
    }
  })
}

///|
/// The index of the declared types of these files. `unread` has the sources and
/// the files that cannot be read. The Data Dictionary reports them itself.
fn type_index_of(
  classes : Array[@types.ClassStatements],
  unread~ : Array[String] = [],
) -> @types.TypeIndex {
  @types.TypeIndex(builtins=builtin_types(), files=classes[:], unread=unread[:])
}

///|
/// Reads the declared types of a workspace from the files that the Data
/// Dictionary of the workspace reads. The problems of the index have each source
/// and file that cannot be read.
pub fn load_declared_types(
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  cache~ : ClassFileCache = ClassFileCache(),
) -> Inquiry[@types.TypeIndex] {
  cache.next = Map([])
  load_dictionary_sources(workspace_root, sources, Classes(cache)).map(load => {
    cache.entries = cache.next
    type_index_of(load.classes, unread=load.problems)
  })
}

///|
/// The root of the workspace that holds the folder, for a command that has no
/// server: the nearest folder at or above it that has an entry `.git` or the
/// folder `.mission-control`, or else the nearest one that has a configuration
/// file of a project. `None` when the folder is in no workspace.
pub fn find_workspace_root(folder : FolderPath) -> Inquiry[FolderPath?] {
  fn has_config(at : FolderPath, index : Int32) -> Inquiry[Bool] {
    if index >= committed_project_config_files.length() {
      return Done(false)
    }
    let names = committed_project_config_files[index]
      .split("/")
      .map(name => name.to_owned())
      .collect()
    Look(at.join(names), looked => {
      if looked is File {
        Done(true)
      } else {
        has_config(at, index + 1)
      }
    })
  }
  fn search(at : FolderPath, configured : FolderPath?) -> Inquiry[FolderPath?] {
    Look(at.join([".git"]), git => {
      if git is (File | Folder) {
        return Done(Some(at))
      }
      Look(at.join([".mission-control"]), own => {
        if own is Folder {
          return Done(Some(at))
        }
        has_config(at, 0).then(found => {
          let configured = if configured is None && found {
            Some(at)
          } else {
            configured
          }
          match at.parent() {
            Some(parent) => search(parent, configured)
            None => Done(configured)
          }
        })
      })
    })
  }

  search(folder, None)
}

///|
/// Reads the declared types of a workspace root with the sources that the
/// server finds for that folder.
pub fn load_root_types(
  root : FolderPath,
  host_env : HostEnv,
) -> Inquiry[@types.TypeIndex] {
  load_root_sources(root, host_env).then(sources => {
    load_declared_types(root, sources)
  })
}

///|
/// Reads the declared types of a bundle that is in no workspace: only the RDF
/// files of the bundle declare them.
pub fn load_bundle_types(bundle_root : FolderPath) -> Inquiry[@types.TypeIndex] {
  let workspace = workspace_id_of(bundle_root)
  let name = source_name_of_slug("kb-root", "kb")
  load_declared_types(bundle_root, {
    workspace,
    sources: [
      Bundle({
        id: source_id_bundle(workspace, Workspace, Root, name),
        name,
        kind: Folder,
        container: Workspace,
        location: Root,
        path: bundle_root,
        access: ReadOnly,
        status: Available,
        found_by: [],
      }),
    ],
    problems: [],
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
  guard concept.origin != Intrinsic && types.find(concept.iri) is Some(declared) else {
    return concept
  }
  { ..concept, builtin_ancestor: Some(declared.ancestor()), }
}
