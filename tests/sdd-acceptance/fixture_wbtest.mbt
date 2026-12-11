///|
/// The files of one SDD fixture project: workspace-relative paths with `/`,
/// in path order, with `LF` line ends.
struct Fixture {
  name : String
  files : Array[(String, String)]
}

///|
/// Reads `sdd-fixtures/<name>/workspace/` (relative to the tests module).
fn Fixture::load(name : String) -> Fixture raise {
  let root = "sdd-fixtures/\{name}/workspace"
  guard @fs.is_dir(root) else { fail("no fixture \{name} at \{root}") }
  let files = []
  fn walk(rel : String) raise {
    let dir = if rel == "" { root } else { root + "/" + rel }
    let names = @fs.read_dir(dir).to_owned()
    names.sort()
    for entry in names {
      let child = if rel == "" { entry } else { rel + "/" + entry }
      if @fs.is_dir(root + "/" + child) {
        walk(child)
      } else {
        let text = @fs.read_file_to_string(root + "/" + child)
        files.push((child, text.replace_all(old="\r\n", new="\n")))
      }
    }
  }
  walk("")
  files.sort_by((a, b) => a.0.compare(b.0))
  { name, files, }
}

///|
fn Fixture::text_of(self : Fixture, path : String) -> String raise {
  for pair in self.files {
    if pair.0 == path {
      return pair.1
    }
  }
  fail("fixture \{self.name} has no file \{path}")
}

///|
fn Fixture::with_file(self : Fixture, path : String, text : String) -> Fixture {
  let files = self.files.filter(p => p.0 != path)
  files.push((path, text))
  files.sort_by((a, b) => a.0.compare(b.0))
  { name: self.name, files, }
}

///|
/// The files whose path is under `folder`.
fn Fixture::files_under(
  self : Fixture,
  folder : String,
) -> Array[(String, String)] {
  self.files.filter(p => p.0.has_prefix(folder + "/"))
}

///|
let virtual_root : String = "/w"

///|
/// Answers the steps of a server inquiry from the fixture files, as if the
/// fixture were the folder `/w` on Linux.
fn[T] Fixture::answer(self : Fixture, inquiry : @core.Inquiry[T]) -> T {
  let files : Map[String, String] = Map([])
  let folders : Map[String, Array[String]] = Map([])
  folders[virtual_root] = []
  for pair in self.files {
    files[virtual_root + "/" + pair.0] = pair.1
    let segments = pair.0.split("/").map(s => s.to_owned()).collect()
    let mut parent = virtual_root
    for i, segment in segments {
      let children = folders.get(parent).unwrap_or([])
      if !children.contains(segment) {
        children.push(segment)
      }
      folders[parent] = children
      let path = parent + "/" + segment
      if i < segments.length() - 1 && !folders.contains(path) {
        folders[path] = []
      }
      parent = path
    }
  }
  let mut step = inquiry
  while true {
    match step {
      Done(value) => return value
      Run(_, next) => step = next(NotInstalled)
      Look(path, next) => {
        let key = path.to_string()
        step = next(
          if folders.contains(key) {
            Folder
          } else if files.contains(key) {
            File
          } else {
            Missing
          },
        )
      }
      Names(path, next) =>
        step = next(
          match folders.get(path.to_string()) {
            Some(children) => {
              let sorted = children.copy()
              sorted.sort()
              Entries(ReadOnlyArray::from_array(sorted))
            }
            None => Missing
          },
        )
      ReadFile(path, next) | ReadFileUpTo(path, _, next) =>
        step = next(
          match files.get(path.to_string()) {
            Some(text) => Found(text)
            None => Missing
          },
        )
      RealPath(path, next) => step = next(Resolved(path))
    }
  }
  panic()
}
