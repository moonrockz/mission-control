///|
/// The store path text of a path that a user gave: absolute, or relative to
/// the working directory, with `.` and `..` resolved. The store is rooted at
/// the file system root, so the text has no leading `/`; the root is "".
fn store_text(working_dir : String, text : String) -> String {
  let joined = if text.has_prefix("/") {
    text
  } else {
    working_dir + "/" + text
  }
  let names : Array[String] = []
  for part in joined.split("/") {
    match part.to_owned() {
      "" | "." => ()
      ".." => names.pop() |> ignore
      name => names.push(name)
    }
  }
  names.join("/")
}

///|
fn store_dir(text : String) -> @okf.StoreDir raise @okf.PathError {
  if text == "" {
    @okf.StoreDir::root()
  } else {
    @okf.StoreDir::StoreDir(text)
  }
}

///|
/// The directory part of a store path text.
fn parent_text(text : String) -> String {
  match text.rev_find("/") {
    Some(at) => text[:at].to_owned()
    None => ""
  }
}

///|
/// True when `path` is `dir` or below it.
fn within(path : String, dir : String) -> Bool {
  dir == "" || path == dir || path.has_prefix(dir + "/")
}

///|
/// A path for people: relative to the working directory when it is below it,
/// else absolute.
fn display_path(working_dir : String, text : String) -> String {
  let cwd = store_text("/", working_dir)
  if cwd != "" && text.has_prefix(cwd + "/") {
    text[cwd.length() + 1:].to_owned()
  } else if cwd == "" {
    text
  } else {
    "/" + text
  }
}

///|
/// What is at a store path.
priv enum Entry {
  Dir
  File
}

///|
async fn entry_at(
  store : &@provider.DocumentStore,
  text : String,
) -> Entry? noraise {
  let is_dir = try {
    store.list(store_dir(text)) |> ignore
    true
  } catch {
    _ => false
  }
  if is_dir {
    return Some(Dir)
  }
  try {
    store.read_text(@okf.StorePath::StorePath(text)) |> ignore
    Some(File)
  } catch {
    _ => None
  }
}

///|
/// True when the directory holds the root `index.md` of an OKF bundle.
async fn is_bundle_root(
  store : &@provider.DocumentStore,
  dir : String,
) -> Bool noraise {
  let index = if dir == "" { "index.md" } else { dir + "/index.md" }
  let text = store.read_text(@okf.StorePath::StorePath(index)) catch {
    _ => return false
  }
  let set = @okf.DocumentSet::of_texts([(index, text)]) catch {
    _ => return false
  }
  @okf.discover(set).bundles().length() > 0
}

///|
/// The root of the outermost bundle that holds the directory, walking up to
/// the file system root. `discover` treats a bundle inside a bundle as part of
/// the outer one, so the command does the same.
async fn enclosing_root(
  store : &@provider.DocumentStore,
  dir : String,
) -> String? noraise {
  let mut found = None
  let mut current = dir
  while true {
    if is_bundle_root(store, current) {
      found = Some(current)
    }
    if current == "" {
      break
    }
    current = parent_text(current)
  }
  found
}

///|
/// True when the directory is the root of an OpenSpec tree: it has a `specs`
/// or `changes` directory, and it is named `openspec` or has a `config.yaml`.
async fn is_openspec_root(
  store : &@provider.DocumentStore,
  dir : String,
) -> Bool noraise {
  let child = (name : String) => if dir == "" { name } else { dir + "/" + name }
  let has_tree = entry_at(store, child("specs")) is Some(Dir) ||
    entry_at(store, child("changes")) is Some(Dir)
  let named = dir == "openspec" || dir.has_suffix("/openspec")
  has_tree && (named || entry_at(store, child("config.yaml")) is Some(File))
}

///|
/// The nearest OpenSpec tree root at or above the directory.
async fn enclosing_openspec_root(
  store : &@provider.DocumentStore,
  dir : String,
) -> String? noraise {
  let mut current = dir
  while true {
    if is_openspec_root(store, current) {
      return Some(current)
    }
    if current == "" {
      return None
    }
    current = parent_text(current)
  }
  None
}
