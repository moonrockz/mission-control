// The documents of the notes of a workspace: the spelling of a path, the read
// of a document with its limit, the facts for the repair of the bindings, and
// the bounded search for moved files.

///|
/// The names in the folders of a workspace, each folder read one time for a
/// command. A path is at its place only when each folder listing has each of its
/// names with the same spelling, so a change of only the case of a name gives a
/// missing file on each system.
priv struct Listings {
  root : @core.FolderPath
  /// The names of each folder that was read, by its path below the root. The
  /// root has the empty text. `None` is a folder that cannot be listed.
  names : Map[String, Array[String]?]
}

///|
fn Listings::Listings(root : @core.FolderPath) -> Listings {
  { root, names: Map([]), }
}

///|
/// The path of the machine for a path below the root (the root for the empty
/// text), or `None` when the path cannot be a path of the machine.
fn machine_path_of(root : @core.FolderPath, text : String) -> @core.FolderPath? {
  guard !text.is_empty() else { return Some(root) }
  Some(root.join_tree(@app.TreePath(text))) catch {
    _ => None
  }
}

///|
/// The names in a folder below the root.
async fn Listings::names_of(
  self : Listings,
  folder : String,
) -> Array[String]? noraise {
  if self.names.get(folder) is Some(names) {
    return names
  }
  let names = match machine_path_of(self.root, folder) {
    None => None
    Some(path) =>
      Some(@fs.readdir(path.to_string(), include_hidden=true)) catch {
        _ => None
      }
  }
  self.names[folder] = names
  names
}

///|
/// True when each folder listing on the way to `path` has each name of `path`
/// with the same spelling.
async fn Listings::spelled(
  self : Listings,
  path : @resource.WorkspacePath,
) -> Bool noraise {
  let mut folder = ""
  for segment in path.segments() {
    guard self.names_of(folder) is Some(names) && names.contains(segment) else {
      return false
    }
    folder = if folder.is_empty() { segment } else { folder + "/" + segment }
  }
  true
}

///|
/// What a read of a document found.
priv enum DocumentRead {
  /// No file is at the path with that spelling, or it is not a file.
  NotThere
  /// The real path of the file is outside the workspace.
  Outside
  /// The file is larger than 2 MiB.
  Large
  /// The file cannot be read. The text is for people.
  Unreadable(String)
  /// The text of the document and its fingerprint.
  DocumentOf(@text.DocumentText, @text.Fingerprint)
}

///|
/// Reads the document at `path`. The path can be a link, or be below a folder
/// that is a link, when its real path is in the workspace root. The bytes are
/// decoded as UTF-8, and each byte sequence that is not valid becomes the
/// replacement character.
async fn read_document(
  paths : NotesPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
) -> DocumentRead noraise {
  guard listings.spelled(path) &&
    machine_path_of(paths.root, path.to_text()) is Some(file) else {
    return NotThere
  }
  try {
    guard @fs.kind(file.to_string()) is Regular else { return NotThere }
    let real = real_path(file)
    guard paths.real_root.contains(real) else { return Outside }
    match read_limited(real.to_string(), document_size_limit) {
      NoFile => NotThere
      OverLimit => Large
      Content(bytes) => {
        let text = @text.document_text(@utf8.decode_lossy(bytes[:]))
        DocumentOf(text, @text.fingerprint(text))
      }
    }
  } catch {
    error if is_missing(error) => NotThere
    Refusal(_) => NotThere
    error => Unreadable(reason_of(error))
  }
}

///|
/// The document at `path` that a command names. Refuses a path that is not a
/// file in the workspace tree, whose spelling is not that of the file system,
/// whose real path leaves the workspace, or a file larger than 2 MiB.
async fn command_document(
  paths : NotesPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
) -> (@text.DocumentText, @text.Fingerprint) raise Refusal {
  let shown = path.to_text()
  match read_document(paths, listings, path) {
    DocumentOf(text, fingerprint) => (text, fingerprint)
    NotThere =>
      raise Refusal(
        "\{shown} is not a file in the workspace, or its spelling is not the spelling of the file system.",
      )
    Outside =>
      raise Refusal(
        "Refused to access outside workspace root: \{shown} escapes workspace.",
      )
    Large =>
      raise Refusal(
        "\{shown} is larger than 2 MiB. Notes are only for files of at most 2 MiB.",
      )
    Unreadable(reason) => raise Refusal("Cannot read \{shown}: \{reason}.")
  }
}

///|
/// Parses a path of a request into a workspace path.
fn request_path(text : String) -> @resource.WorkspacePath raise Refusal {
  @resource.WorkspacePath(text) catch {
    _ =>
      raise Refusal(
        "\"\{text}\" is not a path in the workspace. Use a relative path with / between the names.",
      )
  }
}

///|
/// The state of the file at a bound path, for the repair of the bindings.
async fn file_state(
  paths : NotesPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
) -> @resource.FileState noraise {
  match read_document(paths, listings, path) {
    DocumentOf(_, fingerprint) => Present(fingerprint)
    Large => TooLarge
    NotThere | Outside | Unreadable(_) => Missing
  }
}

///|
/// The limits of the search for moved files.
priv struct SearchLimits {
  /// The most levels of folders below the root.
  levels : Int32
  /// The most folders that the search lists.
  folders : Int32
  /// The most files with the extension that the search reads.
  files : Int32
}

///|
/// The limits of the server: 32 levels, 8192 folders and 4096 files. Each file
/// is at most 2 MiB, as each document with notes.
let standard_search_limits : SearchLimits = {
  levels: 32,
  folders: 8192,
  files: 4096,
}

///|
/// Searches the workspace tree for the files with one of `extensions`, and
/// gives each with the fingerprint of its text.
///
/// The search skips the folders that the discovery of knowledge bundles skips,
/// and each folder whose name starts with `.`. It does not follow a link: an
/// entry of a folder that is a link is not in the search. A file larger than
/// 2 MiB is not in the result. When a limit stops the search, the result is not
/// complete, and it has the files that the search found before it stopped.
async fn search_moved(
  root : @core.FolderPath,
  extensions : Array[String],
  limits~ : SearchLimits = standard_search_limits,
) -> @resource.SearchResult noraise {
  let found : Array[(@resource.WorkspacePath, @text.Fingerprint)] = []
  let mut folders = 0
  let mut files = 0
  let mut complete = true
  // Each folder to list, with its level. The root has the level 0.
  let pending : Array[(String, Int32)] = [("", 0)]
  while pending.pop() is Some((folder, level)) {
    if folders >= limits.folders {
      complete = false
      break
    }
    folders += 1
    guard machine_path_of(root, folder) is Some(folder_path) else { continue }
    let names = @fs.readdir(folder_path.to_string(), include_hidden=true) catch {
      _ => continue
    }
    // The order of the text, not the order of `String::compare`, which puts
    // a shorter name first: with `z.md` before `aa.md`, a limit would keep a
    // different file.
    names.sort_by((a, b) => a.lexical_compare(b))
    let below : Array[(String, Int32)] = []
    for name in names {
      let text = if folder.is_empty() { name } else { folder + "/" + name }
      let path = @resource.WorkspacePath(text) catch { _ => continue }
      guard machine_path_of(root, text) is Some(entry) else { continue }
      let kind = @fs.kind(entry.to_string(), follow_symlink=false) catch {
        _ => continue
      }
      match kind {
        Directory => {
          if @core.is_skipped_folder(name) {
            continue
          }
          if level + 1 > limits.levels {
            complete = false
            continue
          }
          below.push((text, level + 1))
        }
        Regular => {
          guard extensions.contains(path.extension()) else { continue }
          files += 1
          if files > limits.files {
            complete = false
            pending.clear()
            break
          }
          let read = read_limited(entry.to_string(), document_size_limit) catch {
            _ => continue
          }
          if read is Content(bytes) {
            let document = @text.document_text(@utf8.decode_lossy(bytes[:]))
            found.push((path, @text.fingerprint(document)))
          }
        }
        // A link is not followed, and a pipe or a socket is not a document.
        _ => continue
      }
    }
    // The stack lists the folders in the order of their names.
    below.rev_in_place()
    for entry in below {
      pending.push(entry)
    }
  }
  @resource.SearchResult(found[:], complete~)
}

///|
/// What the shell found for the bindings of a workspace: the state of the file
/// at each bound path, the files that the relocators give for each resource,
/// and the result of the search when the file at a bound path is missing.
///
/// A relocator takes the time of the last binding of the resource, so its files
/// are by resource. The states of the files are read one time for each path.
async fn binding_facts(
  paths : NotesPaths,
  listings : Listings,
  bindings : Map[@resource.ResourceId, @resource.CurrentBinding],
  relocators : ArrayView[&@resource.Relocator],
  limits~ : SearchLimits = standard_search_limits,
) -> @resource.BindingFacts noraise {
  let files : Map[@resource.WorkspacePath, @resource.FileState] = Map([])
  let relocated : Map[
    @resource.ResourceId,
    ReadOnlyArray[(@resource.WorkspacePath, @resource.FileState)],
  ] = Map([])
  let states : Map[@resource.WorkspacePath, @resource.FileState] = Map([])
  let state_of = async fn(
    path : @resource.WorkspacePath,
  ) -> @resource.FileState noraise {
    match states.get(path) {
      Some(state) => state
      None => {
        let state = file_state(paths, listings, path)
        states[path] = state
        state
      }
    }
  }
  let missing_extensions : Array[String] = []
  for resource, current in bindings {
    let binding = current.last()
    let path = binding.path()
    let state = state_of(path)
    files[path] = state
    // The relocators matter only for a file that changed or is missing.
    match state {
      TooLarge => continue
      Present(fingerprint) if fingerprint == binding.fingerprint() => continue
      Missing => {
        let extension = path.extension()
        if !missing_extensions.contains(extension) {
          missing_extensions.push(extension)
        }
      }
      Present(_) => ()
    }
    let found : Array[(@resource.WorkspacePath, @resource.FileState)] = []
    for relocator in relocators {
      let listed : Map[@resource.WorkspacePath, ReadOnlyArray[String]] = Map([])
      for folder in relocator.folders_to_list(path) {
        if listings.names_of(folder.to_text()) is Some(names) &&
          listings.spelled(folder) {
          listed[folder] = ReadOnlyArray::from_array(names)
        }
      }
      for moved in relocator.relocate(path, binding.envelope().at(), listed) {
        if !found.iter().any(file => file.0 == moved) {
          found.push((moved, state_of(moved)))
        }
      }
    }
    relocated[resource] = ReadOnlyArray::from_array(found)
  }
  if @resource.needs_search(bindings, files) {
    let search = search_moved(paths.root, missing_extensions, limits~)
    @resource.BindingFacts(files~, relocated~, search~)
  } else {
    @resource.BindingFacts(files~, relocated~)
  }
}
