// The inquiries of the dictionary commands that need files: the load of the
// dictionary of a workspace root, the place of a write, and the Markdown files
// of an audit.

///|
/// Loads the dictionary of a workspace root with the sources that the server
/// loads for `list_workspace_dictionary` of that folder: the local dictionary
/// folder, the mounted dictionary sources of the configuration files, the
/// knowledge bundles and the intrinsic vocabulary. The load has no intent
/// documents, so the dictionary has no findings.
pub fn load_root_dictionary(
  root : FolderPath,
  host_env : HostEnv,
) -> Inquiry[LoadedDictionary] {
  load_root_sources(root, host_env).then(sources => {
    let workspace = sources.workspace
    load_workspace_dictionary(workspace, root, sources, {
      workspace,
      items: [],
      specs: [],
      diagnostics: [],
    })
  })
}

///|
/// The sources that the server finds for the folder: the local dictionary, the
/// knowledge bundles, and the mounts of the configuration files.
fn load_root_sources(
  root : FolderPath,
  host_env : HostEnv,
) -> Inquiry[DomainWorkspaceSources] {
  let workspace = workspace_id_of(root)
  load_workspace_mounts(Some(workspace), Some(root), host_env).then(config => {
    compose_workspace_sources(
      workspace,
      root,
      default_source_adapters(),
      default_mount_providers(),
      config.mounts,
      config.source_problems(),
      plan=config.plan,
    )
  })
}

///|
/// The folder `.mission-control/dictionary` of a workspace root.
pub fn local_dictionary_folder(root : FolderPath) -> FolderPath {
  root.join([".mission-control", "dictionary"])
}

///|
/// The path of a file of the local dictionary folder of a workspace root.
pub fn local_dictionary_file(
  root : FolderPath,
  file : DictionaryFilePath,
) -> FolderPath {
  local_dictionary_folder(root).join(file.segments().iter().collect())
}

///|
/// Where a command writes a dictionary file.
#derive(Eq, Debug)
pub(all) enum DictionaryWritePlace {
  /// The path to replace: the real path of the file, or the real path of the
  /// deepest folder that exists and the names below it. `make` has the folders
  /// that do not exist, the outermost first.
  Inside(path~ : FolderPath, make~ : ReadOnlyArray[FolderPath])
  /// The reason that the command writes no file. It names the entry.
  Refused(String)
}

///|
/// Finds where a command writes a file of the local dictionary folder. The
/// inquiry resolves the real path of `.mission-control`, of the local
/// dictionary folder, of each folder of the path of the file, and of the file.
/// It refuses the write when one of these real paths is outside the real path
/// of the workspace root, or does not resolve for a reason other than that
/// the entry does not exist.
pub fn find_dictionary_write_place(
  root : FolderPath,
  file : DictionaryFilePath,
) -> Inquiry[DictionaryWritePlace] {
  let names : Array[String] = [".mission-control", "dictionary"]
  for segment in file.segments() {
    names.push(segment)
  }
  RealPath(root, answer => {
    match answer {
      Resolved(real_root) => place_from(root, real_root, real_root, names, 0)
      Missing =>
        Done(Refused("the workspace root \{root.to_string()} does not exist"))
      TimedOut =>
        Done(
          Refused(
            "cannot resolve the workspace root \{root.to_string()} (timed out)",
          ),
        )
      Failed(reason) =>
        Done(
          Refused(
            "cannot resolve the workspace root \{root.to_string()} (\{reason})",
          ),
        )
    }
  })
}

///|
/// Resolves the entry at `index` of `names` below the workspace root, then the
/// next entries. `real` is the real path of the entry before it.
fn place_from(
  root : FolderPath,
  real_root : FolderPath,
  real : FolderPath,
  names : Array[String],
  index : Int32,
) -> Inquiry[DictionaryWritePlace] {
  if index >= names.length() {
    return Done(Inside(path=real, make=[]))
  }
  let shown = names[:index + 1].iter().collect().join("/")
  let lexical = root.join(names[:index + 1].iter().collect())
  RealPath(lexical, answer => {
    match answer {
      Resolved(found) =>
        if !real_root.contains(found) {
          Done(Refused("\{shown} is outside the workspace root"))
        } else if index + 1 < names.length() {
          place_from(root, real_root, found, names, index + 1)
        } else {
          Look(found, looked => {
            match looked {
              File | Missing => Done(Inside(path=found, make=[]))
              Folder => Done(Refused("\{shown} is a folder"))
              TimedOut => Done(Refused("cannot read \{shown} (timed out)"))
              Failed(reason) =>
                Done(Refused("cannot read \{shown} (\{reason})"))
            }
          })
        }
      // The entry and each entry below it do not exist.
      Missing => {
        let make : Array[FolderPath] = []
        for last in index..<(names.length() - 1) {
          make.push(real.join(names[index:last + 1].iter().collect()))
        }
        Done(
          Inside(
            path=real.join(names[index:].iter().collect()),
            make=ReadOnlyArray::from_array(make),
          ),
        )
      }
      TimedOut => Done(Refused("cannot resolve \{shown} (timed out)"))
      Failed(reason) => Done(Refused("cannot resolve \{shown} (\{reason})"))
    }
  })
}

///|
/// The deepest folder level that the walk of an audit enters. A path of the
/// audit has depth 0.
let audit_walk_depth_limit : Int32 = 32

///|
/// One Markdown file of an audit.
#derive(Eq, Debug)
pub(all) struct AuditFile {
  /// The path from the workspace root, with `/` between the names.
  path : String
  /// The real path of the file, which the audit reads.
  real : FolderPath
}

///|
/// Why a path of an audit is not usable. Each case is a wrong use of the
/// command.
#derive(Eq, Debug)
pub(all) enum AuditPathError {
  /// The text is not a path.
  NotAPath(String)
  NotFound(String)
  /// The path, or its real path, is outside the workspace root.
  OutsideRoot(String)
  /// The path, or the workspace root, cannot be read.
  NotReadable(path~ : String, reason~ : String)
}

///|
/// The reason as a text for people. It names the path.
pub fn AuditPathError::message(self : AuditPathError) -> String {
  match self {
    NotAPath(path) => "'\{path}' is not a path"
    NotFound(path) =>
      "'\{path}' does not exist. A relative path starts at the workspace root"
    OutsideRoot(path) => "'\{path}' is outside the workspace root"
    NotReadable(path~, reason~) => "'\{path}' cannot be read (\{reason})"
  }
}

///|
/// The Markdown files of an audit, and the entries that the walk did not
/// read.
#derive(Eq, Debug)
pub(all) struct AuditFiles {
  /// The files in the order of the paths, and of the names in each folder.
  files : ReadOnlyArray[AuditFile]
  /// One text for each entry that the walk skipped: an entry whose real path
  /// is outside the workspace root or does not resolve, and a folder that
  /// cannot be listed.
  problems : ReadOnlyArray[String]
}

///|
/// The state of the walk of an audit.
priv struct AuditWalk {
  root : FolderPath
  real_root : FolderPath
  files : Array[AuditFile]
  problems : Array[String]
  /// The canonical keys of the real paths of the files and of the folders that
  /// the walk has.
  seen : Map[String, Unit]
}

///|
/// True for the name of a Markdown file: it ends in `.md`, without regard to
/// the case of the letters.
fn is_markdown_name(name : String) -> Bool {
  ascii_lower(name).has_suffix(".md")
}

///|
/// Finds the Markdown files of an audit. A relative path starts at the
/// workspace root, not at the working directory. A path names a Markdown
/// file, or a folder whose Markdown files at each depth the audit reads.
///
/// The inquiry gives an error for a path that does not exist, that is outside
/// the workspace root, or whose real path is outside the real path of the
/// root. Below a folder, the walk skips each hidden entry and each entry with
/// the name `node_modules`, `_build` or `target`. It resolves the real path of
/// each folder and of each Markdown file first, and does not read an entry
/// whose real path is outside the real path of the root or does not resolve.
/// Such an entry gives a problem. A file that two paths reach is in the result
/// one time.
pub fn find_audit_files(
  root : FolderPath,
  paths : ReadOnlyArray[String],
) -> Inquiry[Result[AuditFiles, AuditPathError]] {
  RealPath(root, answer => {
    match answer {
      Resolved(real_root) => {
        let walk : AuditWalk = {
          root,
          real_root,
          files: [],
          problems: [],
          seen: Map([]),
        }
        audit_path_at(walk, paths, 0)
      }
      Missing => Done(Err(NotFound(root.to_string())))
      TimedOut =>
        Done(Err(NotReadable(path=root.to_string(), reason="timed out")))
      Failed(reason) => Done(Err(NotReadable(path=root.to_string(), reason~)))
    }
  })
}

///|
/// Reads the path at `index`, then the next paths.
fn audit_path_at(
  walk : AuditWalk,
  paths : ReadOnlyArray[String],
  index : Int32,
) -> Inquiry[Result[AuditFiles, AuditPathError]] {
  if index >= paths.length() {
    return Done(
      Ok({
        files: ReadOnlyArray::from_array(walk.files),
        problems: ReadOnlyArray::from_array(walk.problems),
      }),
    )
  }
  let text = paths[index]
  let lexical = FolderPath::resolve(text, walk.root) catch {
    _ => return Done(Err(NotAPath(text)))
  }
  guard walk.root.contains(lexical) else { return Done(Err(OutsideRoot(text))) }
  let rel : Array[String] = lexical.names[walk.root.names.length():]
    .iter()
    .collect()
  let next = () => audit_path_at(walk, paths, index + 1)
  RealPath(lexical, answer => {
    match answer {
      Missing => Done(Err(NotFound(text)))
      TimedOut => Done(Err(NotReadable(path=text, reason="timed out")))
      Failed(reason) => Done(Err(NotReadable(path=text, reason~)))
      Resolved(real) =>
        if !walk.real_root.contains(real) {
          Done(Err(OutsideRoot(text)))
        } else {
          Look(real, looked => {
            match looked {
              Missing => Done(Err(NotFound(text)))
              TimedOut => Done(Err(NotReadable(path=text, reason="timed out")))
              Failed(reason) => Done(Err(NotReadable(path=text, reason~)))
              File => {
                if is_markdown_name(lexical.name()) {
                  walk.add_file(rel, real)
                }
                next()
              }
              Folder => {
                walk.seen.set(real.canonical_key(), ())
                audit_folder(walk, rel, 0).then(_ => next())
              }
            }
          })
        }
    }
  })
}

///|
/// Adds a Markdown file, when the walk does not have its real path.
fn AuditWalk::add_file(
  self : AuditWalk,
  rel : Array[String],
  real : FolderPath,
) -> Unit {
  let key = real.canonical_key()
  if !self.seen.contains(key) {
    self.seen.set(key, ())
    self.files.push({ path: rel.join("/"), real, })
  }
}

///|
/// Walks the folder at `rel` from the workspace root, whose real path is
/// inside the root.
fn audit_folder(
  walk : AuditWalk,
  rel : Array[String],
  depth : Int32,
) -> Inquiry[Unit] {
  let shown = if rel.is_empty() { "." } else { rel.join("/") }
  Names(walk.root.join(rel), listing => {
    match listing {
      Missing => Done(())
      Failed(reason) => {
        walk.problems.push("\{shown}: cannot read (\{reason})")
        Done(())
      }
      Entries(names) => {
        let sorted : Array[String] = names
          .iter()
          .filter(name => !is_skipped_folder(name))
          .collect()
        sorted.sort_by(compare_names)
        audit_entry(walk, rel, depth, sorted, 0)
      }
    }
  })
}

///|
/// Visits the entry at `index` of a folder, then the next entries.
fn audit_entry(
  walk : AuditWalk,
  rel : Array[String],
  depth : Int32,
  names : Array[String],
  index : Int32,
) -> Inquiry[Unit] {
  if index >= names.length() {
    return Done(())
  }
  let name = names[index]
  let child = rel + [name]
  let shown = child.join("/")
  let path = walk.root.join(child)
  let next = () => audit_entry(walk, rel, depth, names, index + 1)
  // The real path of an entry inside the root, or `None` after a problem.
  let inside = (answer : RealPathAnswer) => {
    match answer {
      Resolved(real) =>
        if walk.real_root.contains(real) {
          Some(real)
        } else {
          walk.problems.push("\{shown}: skipped (outside the workspace root)")
          None
        }
      // The entry was removed after the listing.
      Missing => None
      TimedOut => {
        walk.problems.push("\{shown}: skipped (cannot resolve: timed out)")
        None
      }
      Failed(reason) => {
        walk.problems.push("\{shown}: skipped (cannot resolve: \{reason})")
        None
      }
    }
  }
  Look(path, looked => {
    match looked {
      Folder =>
        RealPath(path, answer => {
          match inside(answer) {
            None => next()
            Some(real) => {
              let key = real.canonical_key()
              if walk.seen.contains(key) {
                next()
              } else if depth >= audit_walk_depth_limit {
                walk.problems.push(
                  "\{shown}: skipped (deeper than \{audit_walk_depth_limit} folders)",
                )
                next()
              } else {
                walk.seen.set(key, ())
                audit_folder(walk, child, depth + 1).then(_ => next())
              }
            }
          }
        })
      File =>
        if is_markdown_name(name) {
          RealPath(path, answer => {
            if inside(answer) is Some(real) {
              walk.add_file(child, real)
            }
            next()
          })
        } else {
          next()
        }
      // The entry was removed after the listing.
      Missing => next()
      TimedOut => {
        walk.problems.push("\{shown}: cannot read (timed out)")
        next()
      }
      Failed(reason) => {
        walk.problems.push("\{shown}: cannot read (\{reason})")
        next()
      }
    }
  })
}

///|
/// The documents of an audit, and the files that the audit did not read.
pub(all) struct AuditDocuments {
  documents : ReadOnlyArray[AuditDocument]
  /// One text for each file that the audit did not read. It names the file.
  problems : ReadOnlyArray[String]
}

///|
/// Reads the Markdown files of an audit at their real paths, with the read
/// limit of a dictionary file. The lines of a document are the parts of the
/// text between its line feeds.
pub fn read_audit_files(
  files : ReadOnlyArray[AuditFile],
) -> Inquiry[AuditDocuments] {
  let documents : Array[AuditDocument] = []
  let problems : Array[String] = []
  fn read_at(index : Int32) -> Inquiry[AuditDocuments] {
    if index >= files.length() {
      return Done({
        documents: ReadOnlyArray::from_array(documents),
        problems: ReadOnlyArray::from_array(problems),
      })
    }
    let file = files[index]
    ReadFileUpTo(file.real, ReadLimit::dictionary(), text => {
      match text {
        Found(content) =>
          documents.push({
            path: file.path,
            lines: ReadOnlyArray::from_array(
              content.split("\n").map(line => line.to_owned()).collect(),
            ),
          })
        TooLarge => problems.push("\{file.path}: cannot read (exceeds 16 MiB)")
        TimedOut => problems.push("\{file.path}: cannot read (timed out)")
        Failed(reason) => problems.push("\{file.path}: cannot read (\{reason})")
        Missing => problems.push("\{file.path}: cannot read (the file is gone)")
      }
      read_at(index + 1)
    })
  }

  read_at(0)
}

///|
pub extend DictionaryWritePlace with Eq::{not_equal, equal}

///|
pub extend DictionaryWritePlace with @debug.Debug::{to_repr}

///|
pub extend AuditFile with Eq::{not_equal, equal}

///|
pub extend AuditFile with @debug.Debug::{to_repr}

///|
pub extend AuditPathError with Eq::{not_equal, equal}

///|
pub extend AuditPathError with @debug.Debug::{to_repr}

///|
pub extend AuditFiles with Eq::{not_equal, equal}

///|
pub extend AuditFiles with @debug.Debug::{to_repr}
