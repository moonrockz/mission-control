// The documents of the comments of a workspace: the spelling of a path, the read
// of a document with its limit, the facts for the repair of the bindings, and
// the bounded search for moved files.

///|
/// The names in the folders of a workspace, each folder read one time for a
/// command. A path is at its place only when each folder listing has each of its
/// names with the same spelling, so a change of only the case of a name gives a
/// missing file on each system.
///
/// A folder below the root is listed only when its real path is in the real
/// root. A folder that is a link out of the workspace is not read, so a refusal
/// tells nothing of the names, the spelling or the kinds of the files outside.
priv struct Listings {
  root : @core.FolderPath
  /// The real path of the root.
  real_root : @core.FolderPath
  /// What the read of each folder found, by its path below the root. The root
  /// has the empty text.
  names : Map[String, Listing]
}

///|
/// What the read of a folder found.
priv enum Listing {
  /// The names in the folder.
  Listed(Array[String])
  /// The real path of the folder is outside the workspace. It was not read.
  OutsideRoot
  /// The folder cannot be listed: it is missing, it is not a folder, or the
  /// system refused the read.
  Unlisted
}

///|
fn Listings::Listings(paths : CommentsPaths) -> Listings {
  { root: paths.root, real_root: paths.real_root, names: Map([]), }
}

///|
/// The path of the machine for a path below the root (the root for the empty
/// text), or `None` when the path cannot be a path of the machine.
///
/// The names join one at a time, so a path of any length can be formed. A name
/// gives `None` only when it is longer than 256 code points; no file system of
/// Linux, macOS or Windows has such a name.
fn machine_path_of(root : @core.FolderPath, text : String) -> @core.FolderPath? {
  let mut path = root
  guard !text.is_empty() else { return Some(root) }
  for name in text.split("/") {
    let name = @app.TreePath(name.to_owned()) catch { _ => return None }
    path = path.join_tree(name)
  }
  Some(path)
}

///|
/// The names in a folder below the root.
async fn Listings::names_of(
  self : Listings,
  folder : String,
) -> Listing noraise {
  if self.names.get(folder) is Some(listing) {
    return listing
  }
  let listing = match machine_path_of(self.root, folder) {
    None => Unlisted
    Some(path) => self.read_folder(folder, path)
  }
  self.names[folder] = listing
  listing
}

///|
/// Reads the names of a folder after the check that its real path is in the
/// real root. The root itself is the workspace.
async fn Listings::read_folder(
  self : Listings,
  folder : String,
  path : @core.FolderPath,
) -> Listing noraise {
  let real = if folder.is_empty() {
    self.real_root
  } else {
    real_path(path) catch {
      _ => return Unlisted
    }
  }
  guard self.real_root.contains(real) else { return OutsideRoot }
  Listed(@fs.readdir(real.to_string(), include_hidden=true)) catch {
    _ => Unlisted
  }
}

///|
/// What the folder listings on the way to a path found.
priv enum Spelling {
  /// Each folder listing has each name of the path with the same spelling.
  Spelled
  /// A folder listing does not have a name of the path, or a folder cannot be
  /// listed.
  NotSpelled
  /// A folder on the way to the path has its real path outside the workspace.
  LeavesRoot
}

///|
/// Reads the folder listings on the way to `path`. The check stops at the first
/// folder that is outside the workspace, before its names are read.
async fn Listings::spelling(
  self : Listings,
  path : @resource.WorkspacePath,
) -> Spelling noraise {
  let mut folder = ""
  for segment in path.segments() {
    match self.names_of(folder) {
      OutsideRoot => return LeavesRoot
      Unlisted => return NotSpelled
      Listed(names) => if !names.contains(segment) { return NotSpelled }
    }
    folder = if folder.is_empty() { segment } else { folder + "/" + segment }
  }
  Spelled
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
/// Outcome of reading raw UTF-8 bytes of a workspace document before
/// `@text.document_text` normalization.
priv enum RawDocumentRead {
  RawNotThere
  RawOutside
  RawLarge
  RawUnreadable(String)
  RawOf(String)
}

///|
/// Reads the raw lossy-decoded UTF-8 text of the document at `path` with the
/// exact workspace containment and 2 MiB size limit of `read_document`, without
/// applying `@text.document_text` normalization so downstream callers that run
/// `@text.document_text` never normalize twice.
async fn read_document_raw(
  paths : CommentsPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
  source~ : Bool = false,
) -> RawDocumentRead noraise {
  match listings.spelling(path) {
    LeavesRoot => return RawOutside
    NotSpelled => return RawNotThere
    Spelled => ()
  }
  guard machine_path_of(paths.root, path.to_text()) is Some(file) else {
    return RawNotThere
  }
  try {
    let real = real_path(file)
    guard paths.real_root.contains(real) else { return RawOutside }
    guard @fs.kind(real.to_string()) is Regular else { return RawNotThere }
    let limit = if source && document_size_limit > 1048576L {
      1048576L
    } else {
      document_size_limit
    }
    match read_limited(real.to_string(), limit) {
      NoFile => RawNotThere
      OverLimit => RawLarge
      Content(bytes) =>
        if source {
          let text = @utf8.decode(bytes[:]) catch {
            _ => return RawUnreadable("not UTF-8")
          }
          if text.contains("\u0000") {
            RawUnreadable("binary file")
          } else {
            RawOf(text)
          }
        } else {
          RawOf(@utf8.decode_lossy(bytes[:]))
        }
    }
  } catch {
    error if is_missing(error) => RawNotThere
    Refusal(_) => RawNotThere
    error => RawUnreadable(reason_of(error))
  }
}

///|
async fn App::read_workspace_source(
  self : App,
  request : @app.ReadDocumentText,
) -> @app.DocumentText raise Refusal {
  let paths = CommentsPaths(self.resolve_workspace_root(request.workspace))
  let path = request_path(request.path)
  match read_document_raw(paths, Listings(paths), path, source=true) {
    RawOf(raw) => {
      let text = @text.document_text(raw)
      { text: text.as_str(), fingerprint: @text.fingerprint(text).as_str(), }
    }
    RawLarge => raise Refusal("Source files must be at most 1 MiB.")
    RawUnreadable(_) => raise Refusal("Cannot read this file as UTF-8 text.")
    RawNotThere | RawOutside =>
      raise Refusal("This file is unavailable in the workspace.")
  }
}

///|
/// Reads the document at `path`. The path can be a link, or be below a folder
/// that is a link, when its real path is in the workspace root. The bytes are
/// decoded as UTF-8, and each byte sequence that is not valid becomes the
/// replacement character.
///
/// The containment of each folder on the way is checked before its names are
/// read, and the containment of the file before its kind is read, so a path
/// through a link out of the workspace gives `Outside` whatever is there.
async fn read_document(
  paths : CommentsPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
) -> DocumentRead noraise {
  match read_document_raw(paths, listings, path) {
    RawNotThere => NotThere
    RawOutside => Outside
    RawLarge => Large
    RawUnreadable(reason) => Unreadable(reason)
    RawOf(raw) => {
      let text = @text.document_text(raw)
      DocumentOf(text, @text.fingerprint(text))
    }
  }
}

///|
/// Raw UTF-8 counterpart of `command_document` for callers that normalize via
/// `@text.document_text` downstream (avoiding double normalization).
async fn command_document_raw(
  paths : CommentsPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
) -> String raise Refusal {
  let shown = path.to_text()
  match read_document_raw(paths, listings, path) {
    RawOf(raw) => raw
    RawNotThere =>
      raise Refusal(
        "\{shown} is not a file in the workspace, or its spelling is not the spelling of the file system.",
      )
    RawOutside =>
      raise Refusal(
        "Refused to access outside workspace root: \{shown} escapes workspace.",
      )
    RawLarge =>
      raise Refusal(
        "\{shown} is larger than 2 MiB. Only files of at most 2 MiB can be read.",
      )
    RawUnreadable(reason) => raise Refusal("Cannot read \{shown}: \{reason}.")
  }
}

///|
/// The document at `path` that a command names. Refuses a path that is not a
/// file in the workspace tree, whose spelling is not that of the file system,
/// whose real path leaves the workspace, or a file larger than 2 MiB.
async fn command_document(
  paths : CommentsPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
) -> (@text.DocumentText, @text.Fingerprint) raise Refusal {
  let raw = command_document_raw(paths, listings, path)
  let text = @text.document_text(raw)
  (text, @text.fingerprint(text))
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
  paths : CommentsPaths,
  listings : Listings,
  path : @resource.WorkspacePath,
) -> @resource.FileState noraise {
  match read_document(paths, listings, path) {
    DocumentOf(_, fingerprint) => Present(fingerprint)
    Large => TooLarge
    // The listing has the file. A read that fails does not show that it is
    // gone, so a copy must not take its comments.
    Unreadable(_) => Unreadable
    NotThere | Outside => Missing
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
/// is at most 2 MiB, as each document with comments.
let standard_search_limits : SearchLimits = {
  levels: 32,
  folders: 8192,
  files: 4096,
}

///|
/// Searches the workspace tree for the files whose extension key
/// (`WorkspacePath::extension_key`, ASCII lower case) is one of `extensions`,
/// and gives each with the fingerprint of its text.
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
    // A path that cannot be formed is a folder that the search does not see.
    guard machine_path_of(root, folder) is Some(folder_path) else {
      complete = false
      continue
    }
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
      guard machine_path_of(root, text) is Some(entry) else {
        complete = false
        continue
      }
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
          guard extensions.contains(path.extension_key()) else { continue }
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
  paths : CommentsPaths,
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
      TooLarge | Unreadable => continue
      Present(fingerprint) if fingerprint == binding.fingerprint() => continue
      Missing => {
        let extension = path.extension_key()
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
        // The folders on the way first: a folder below a link out of the
        // workspace is not read.
        if listings.spelling(folder) is Spelled &&
          listings.names_of(folder.to_text()) is Listed(names) {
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
