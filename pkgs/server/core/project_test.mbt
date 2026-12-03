///|
fn project_time(value : Int64) -> @app.UnixMillis {
  @app.UnixMillis::UnixMillis(value) catch {
    _ => abort("not a time: \{value}")
  }
}

///|
fn project_id(value : Int32) -> @app.ProjectId {
  @app.ProjectId::ProjectId(value) catch {
    _ => abort("not a project ID: \{value}")
  }
}

///|
/// A list with the folders, added in this order at the times 1, 2, 3 and so on.
fn listed(
  platform : @core.Platform,
  paths : Array[String],
) -> @core.ProjectList raise @core.FolderPathError {
  let mut list = @core.ProjectList::empty()
  for i, path in paths {
    let folder = @core.FolderPath::FolderPath(path, platform)
    list = list.add(folder, project_time(i.to_int64() + 1L)).0
  }
  list
}

///|
/// The projects of a list, all with a folder that exists.
fn shown(
  platform : @core.Platform,
  paths : Array[String],
) -> Array[@app.Project] raise @core.FolderPathError {
  listed(platform, paths).describe(_ => Present)
}

///|
fn paths_of(list : @core.ProjectList) -> Array[String] {
  list.entries().iter().map(entry => entry.folder.to_string()).collect()
}

///|
fn ids_text(projects : ReadOnlyArray[@app.Project]) -> String {
  projects.map(project => project.id.to_int().to_string()).join(", ")
}

///|
test "add puts a folder at the end and does not open it" {
  let empty = @core.ProjectList::empty()
  assert_eq(empty.entries().length(), 0)
  let (one, research, addition) = empty.add(
    linux("/code/research"),
    project_time(5L),
  )
  assert_eq(addition, New)
  assert_eq(research.id.to_int(), 1)
  assert_eq(research.folder, linux("/code/research"))
  assert_eq(research.added, project_time(5L))
  assert_eq(research.opened, None)
  let (two, docs, _) = one.add(linux("/work/docs"), project_time(6L))
  assert_eq(docs.id.to_int(), 2)
  assert_eq(paths_of(two), ["/code/research", "/work/docs"])
  // The earlier lists are the same.
  assert_eq(paths_of(empty), [])
  assert_eq(paths_of(one), ["/code/research"])
}

///|
test "add of a listed folder changes nothing" {
  let list = listed(Linux, ["/code/research"])
  let (again, entry, addition) = list.add(
    linux("/code/research/../research/"),
    project_time(99L),
  )
  assert_eq(addition, AlreadyListed)
  assert_eq(again, list)
  assert_eq(entry, list.entries()[0])
  assert_eq(entry.added, project_time(1L))
}

///|
test "add compares folders with the rule of the platform" {
  let (_, entry, addition) = listed(Windows, ["C:\\Code\\Docs"]).add(
    win("c:/code/docs"),
    project_time(9L),
  )
  assert_eq(addition, AlreadyListed)
  assert_eq(entry.folder.to_string(), "C:\\Code\\Docs")
  let (both, _, other) = listed(Linux, ["/Code/Docs"]).add(
    linux("/code/docs"),
    project_time(9L),
  )
  assert_eq(other, New)
  assert_eq(both.entries().length(), 2)
}

///|
test "open sets the time and keeps the order" {
  let list = listed(Linux, ["/a", "/b"])
  let (opened, entry) = list.open(project_id(1), project_time(7L))
  assert_eq(entry.opened, Some(project_time(7L)))
  assert_eq(entry.added, project_time(1L))
  assert_eq(paths_of(opened), ["/a", "/b"])
  assert_eq(opened.entries()[0], entry)
  assert_eq(opened.entries()[1], list.entries()[1])
  assert_eq(list.entries()[0].opened, None)
}

///|
test "remove gives the entry and its ID is not used again" {
  let list = listed(Linux, ["/a", "/b", "/c"])
  let (rest, entry) = list.remove(project_id(3))
  assert_eq(entry, list.entries()[2])
  assert_eq(paths_of(rest), ["/a", "/b"])
  let (again, added, addition) = rest.add(linux("/c"), project_time(9L))
  assert_eq(addition, New)
  assert_eq(added.id.to_int(), 4)
  assert_eq(paths_of(again), ["/a", "/b", "/c"])
  // The file keeps the next ID too.
  let read = @core.ProjectList::of_file_text(rest.to_file_text(), Linux)
  assert_eq(read.add(linux("/c"), project_time(9L)).1.id.to_int(), 4)
}

///|
test "open and remove refuse an unknown ID" {
  let list = listed(Linux, ["/a"])
  let refused : Array[Int32] = []
  ignore(list.open(project_id(2), project_time(1L))) catch {
    UnknownProject(id) => refused.push(id.to_int())
  }
  ignore(list.remove(project_id(8))) catch {
    UnknownProject(id) => refused.push(id.to_int())
  }
  assert_eq(refused, [2, 8])
}

///|
test "describe gives the details of each project" {
  let (list, _) = listed(Linux, ["/code/research", "/work/docs"]).open(
    project_id(2),
    project_time(7L),
  )
  let projects = list.describe(entry => {
    if entry.folder.name() == "docs" {
      Missing
    } else {
      Present
    }
  })
  assert_eq(projects, [
    {
      id: project_id(1),
      name: "research",
      parent: None,
      path: "/code/research",
      folder: Present,
      added: project_time(1L),
      opened: None,
    },
    {
      id: project_id(2),
      name: "docs",
      parent: None,
      path: "/work/docs",
      folder: Missing,
      added: project_time(2L),
      opened: Some(project_time(7L)),
    },
  ])
}

///|
test "projects with one name have a parent" {
  let list = listed(Linux, ["/work/docs", "/home/docs", "/code/research"])
  assert_eq(list.describe(_ => Present).map(project => project.parent), [
    Some("work"),
    Some("home"),
    None,
  ])
  let (rest, _) = list.remove(project_id(1))
  assert_eq(rest.describe(_ => Present).map(project => project.parent), [
    None,
    None,
  ])
  // The parent shows also when it does not tell the projects apart.
  assert_eq(
    shown(Linux, ["/a/x/docs", "/b/x/docs"]).map(project => project.parent),
    [Some("x"), Some("x")],
  )
}

///|
test "names are equal by the rule of the platform" {
  assert_eq(
    shown(Windows, ["C:\\work\\Docs", "C:\\home\\docs"]).map(project => {
      (project.name, project.parent)
    }),
    [("Docs", Some("work")), ("docs", Some("home"))],
  )
  assert_eq(
    shown(Linux, ["/work/Docs", "/home/docs"]).map(project => project.parent),
    [None, None],
  )
}

///|
fn nearest_path(
  projects : Array[@app.Project],
  current : @core.FolderPath,
) -> String? {
  @core.nearest_project(projects, current).map(project => project.path)
}

///|
test "nearest project of a folder" {
  let projects = shown(Linux, ["/code/research", "/code/research/papers"])
  let papers = Some("/code/research/papers")
  assert_eq(nearest_path(projects, linux("/code/research/papers/2026")), papers)
  assert_eq(nearest_path(projects, linux("/code/research/papers")), papers)
  assert_eq(
    nearest_path(projects, linux("/code/research/papers-old")),
    Some("/code/research"),
  )
  assert_eq(nearest_path(projects, linux("/code")), None)
  // The order of the list has no effect.
  assert_eq(
    nearest_path(projects.rev(), linux("/code/research/papers/2026")),
    papers,
  )
  assert_eq(nearest_path([], linux("/code")), None)
}

///|
test "nearest project on windows ignores case and paths that do not parse" {
  let projects = shown(Windows, ["C:\\Code"])
  assert_eq(nearest_path(projects, win("c:\\code\\docs")), Some("C:\\Code"))
  let broken = { ..projects[0], path: "code", }
  assert_eq(
    nearest_path([broken, projects[0]], win("C:\\Code")),
    Some("C:\\Code"),
  )
  assert_eq(nearest_path([broken], win("C:\\Code")), None)
  assert_eq(nearest_path(projects, linux("/Code")), None)
  assert_eq(nearest_path(shown(Linux, ["/Code", "/"]), win("C:\\Code")), None)
}

///|
test "project that was opened last" {
  let list = listed(Linux, ["/a", "/b", "/c"])
  let last = (list : @core.ProjectList) => {
    @core.last_opened(list.describe(_ => Present)).map(project => project.path)
  }
  assert_eq(@core.last_opened([]), None)
  assert_eq(last(list), None)
  let (first, _) = list.open(project_id(1), project_time(20L))
  assert_eq(last(first), Some("/a"))
  let (older, _) = first.open(project_id(3), project_time(10L))
  assert_eq(last(older), Some("/a"))
  // For equal times, the later one in the list.
  let (equal, _) = older.open(project_id(2), project_time(20L))
  assert_eq(last(equal), Some("/b"))
}

///|
/// The reference of a text, or the text that the error names.
fn read_ref(
  text : String,
  current : @core.FolderPath,
) -> Result[@core.ProjectRef, String] {
  try @core.ProjectRef::ProjectRef(text, current) catch {
    InvalidRef(refused) => Err(refused)
    _ => abort("another error for \{text}")
  } noraise {
    found => Ok(found)
  }
}

///|
test "a text of digits is an ID" {
  let current = linux("/code")
  assert_eq(read_ref("3", current), Ok(ById(project_id(3))))
  assert_eq(read_ref("007", current), Ok(ById(project_id(7))))
  assert_eq(read_ref("2147483647", current), Ok(ById(project_id(2147483647))))
  for
    text in ["", "0", "000", "2147483648", "4294967297", "99999999999999999999"] {
    assert_eq(read_ref(text, current), Err(text))
  }
  // These texts have other characters than digits.
  for text in ["-1", "+1", "1_000", "0x10", "3a", "٣"] {
    assert_eq(read_ref(text, current), Ok(ByName(text)))
  }
}

///|
test "a text with a separator is a path" {
  let current = linux("/code/docs")
  for
    entry in [
      (".", "/code/docs"),
      ("..", "/code"),
      ("./2026", "/code/docs/2026"),
      ("a/b", "/code/docs/a/b"),
      ("/work", "/work"),
      ("/", "/"),
    ] {
    assert_eq(read_ref(entry.0, current), Ok(ByPath(linux(entry.1))))
  }
  for text in ["docs", "2026 notes", "...", "a\\b", ".git"] {
    assert_eq(read_ref(text, current), Ok(ByName(text)))
  }
}

///|
test "a path on windows" {
  let current = win("C:\\Code")
  for
    entry in [
      ("a\\b", "C:\\Code\\a\\b"),
      ("a/b", "C:\\Code\\a\\b"),
      (".\\2026", "C:\\Code\\2026"),
      ("D:\\work", "D:\\work"),
      ("\\work", "C:\\work"),
      ("..", "C:\\"),
    ] {
    assert_eq(read_ref(entry.0, current), Ok(ByPath(win(entry.1))))
  }
  // These texts have a separator and are not paths.
  for text in ["\\\\server", "C:a\\b"] {
    assert_eq(read_ref(text, current), Err(text))
  }
}

///|
/// The ID of the project that a text selects, or a text for the error.
fn found(
  text : String,
  current : @core.FolderPath,
  projects : Array[@app.Project],
) -> String {
  try @core.ProjectRef::ProjectRef(text, current).find(projects) catch {
    NoMatch(text) => "no match: \{text}"
    Ambiguous(text, matches) => "ambiguous: \{text} \{ids_text(matches)}"
    InvalidRef(text) => "invalid: \{text}"
  } noraise {
    project => project.id.to_int().to_string()
  }
}

///|
test "find a project" {
  let current = linux("/code")
  let projects = shown(Linux, [
    "/code/research", "/work/docs", "/home/docs", "/code/2026",
  ])
  assert_eq(found("1", current, projects), "1")
  assert_eq(found("9", current, projects), "no match: 9")
  assert_eq(found("research", current, projects), "1")
  assert_eq(found("nope", current, projects), "no match: nope")
  assert_eq(found("Research", current, projects), "no match: Research")
  assert_eq(found("docs", current, projects), "ambiguous: docs 2, 3")
  assert_eq(found("./research/", current, projects), "1")
  assert_eq(found("/home/docs", current, projects), "3")
  assert_eq(found("./nope", current, projects), "no match: /code/nope")
  // A folder with a name of digits.
  assert_eq(found("2026", current, projects), "no match: 2026")
  assert_eq(found("./2026", current, projects), "4")
}

///|
test "find a project on windows" {
  let current = win("C:\\code")
  let projects = shown(Windows, [
    "C:\\Code\\Research", "C:\\work\\Docs", "\\\\server\\share\\docs",
  ])
  assert_eq(found("research", current, projects), "1")
  assert_eq(found("RESEARCH\\", current, projects), "1")
  assert_eq(found("docs", current, projects), "ambiguous: docs 2, 3")
  let broken = { ..projects[0], path: "Research", }
  assert_eq(found("research", current, [broken]), "no match: research")
  assert_eq(
    found(".\\research", current, [broken]),
    "no match: C:\\code\\research",
  )
}

///|
test "the text of the project file" {
  assert_eq(
    @core.ProjectList::empty().to_file_text(),
    (
      #|{"format":1,"next":1,"projects":[]}
    ),
  )
  let (list, _) = listed(Windows, ["C:\\code", "D:\\docs"]).open(
    project_id(2),
    project_time(1764720000001L),
  )
  let (rest, _) = list.remove(project_id(1))
  assert_eq(
    rest.to_file_text(),
    (
      #|{"format":1,"next":3,"projects":[{"id":2,"path":"D:\\docs","added":"2","opened":"1764720000001"}]}
    ),
  )
  assert_eq(
    listed(Linux, ["/a"]).to_file_text(),
    (
      #|{"format":1,"next":2,"projects":[{"id":1,"path":"/a","added":"1"}]}
    ),
  )
}

///|
/// The error that a project file gives, or `None`.
fn project_file_error(text : String) -> @core.ProjectFileError? {
  try @core.ProjectList::of_file_text(text, Linux) catch {
    e => Some(e)
  } noraise {
    _ => None
  }
}

///|
test "a newer format" {
  assert_eq(
    project_file_error(
      (
        #|{"format":2,"next":3,"projects":[]}
      ),
    ),
    Some(NewerFormat(2)),
  )
  // The other fields can have another form.
  assert_eq(
    project_file_error(
      (
        #|{"format":7,"items":{"a":true},"projects":"none"}
      ),
    ),
    Some(NewerFormat(7)),
  )
}

///|
test "a damaged file names what is wrong" {
  let one = (fields : String) => {
    "{\"format\":1,\"next\":5,\"projects\":[{\"id\":1,\"path\":\"/a\",\"added\":\"1\"},\{fields}]}"
  }
  for
    entry in [
      ("", "not JSON"),
      ("{\"format\":1", "not JSON"),
      ("[]", "expected an object"),
      ("{\"next\":1,\"projects\":[]}", "\"format\" is missing"),
      ("{\"format\":\"1\",\"next\":1,\"projects\":[]}", "/format: "),
      ("{\"format\":\"Infinity\",\"next\":1,\"projects\":[]}", "/format: "),
      ("{\"format\":\"NaN\",\"next\":1,\"projects\":[]}", "/format: "),
      ("{\"format\":1.5,\"next\":1,\"projects\":[]}", "/format: "),
      ("{\"format\":2147483648.5,\"next\":1,\"projects\":[]}", "/format: "),
      ("{\"format\":-1e400,\"next\":1,\"projects\":[]}", "/format: "),
      ("{\"format\":0,\"next\":1,\"projects\":[]}", "/format: the format 0"),
      ("{\"format\":1,\"projects\":[]}", "\"next\" is missing"),
      ("{\"format\":1,\"next\":0,\"projects\":[]}", "/next: "),
      ("{\"format\":1,\"next\":1}", "\"projects\" is missing"),
      ("{\"format\":1,\"next\":1,\"projects\":{}}", "/projects: "),
      (one("7"), "/projects/1: expected an object"),
      (one("{\"path\":\"/b\",\"added\":\"1\"}"), "\"id\" is missing"),
      (one("{\"id\":2,\"added\":\"1\"}"), "\"path\" is missing"),
      (one("{\"id\":2,\"path\":\"/b\"}"), "\"added\" is missing"),
      (one("{\"id\":0,\"path\":\"/b\",\"added\":\"1\"}"), "/projects/1/id: "),
      (
        one("{\"id\":2,\"path\":\"/b\",\"added\":\"-1\"}"),
        "/projects/1/added: ",
      ),
      (
        one("{\"id\":2,\"path\":\"/b\",\"added\":\"1\",\"opened\":4}"),
        "/projects/1/opened: ",
      ),
      (
        one("{\"id\":2,\"path\":\"b/c\",\"added\":\"1\"}"),
        "/projects/1/path: \"b/c\" is not an absolute path",
      ),
      (
        one("{\"id\":2,\"path\":\"\",\"added\":\"1\"}"),
        "/projects/1/path: \"\" is not an absolute path",
      ),
      (
        one("{\"id\":1,\"path\":\"/b\",\"added\":\"1\"}"),
        "/projects/1/id: the ID 1 is in the list two times",
      ),
      (
        one("{\"id\":2,\"path\":\"/b/../a/\",\"added\":\"1\"}"),
        "/projects/1/path: the folder \"/a\" is in the list two times",
      ),
      (
        one("{\"id\":5,\"path\":\"/b\",\"added\":\"1\"}"),
        "/next: the next ID 5 is not above the ID 5",
      ),
    ] {
    guard project_file_error(entry.0) is Some(Damaged(message)) else {
      fail("not damaged: \{entry.0}")
    }
    assert_true(message.contains(entry.1), msg="\{entry.0} gives \{message}")
  }
}

///|
/// The text of a file without projects.
fn empty_project_file(next : Int32) -> String {
  "{\"format\":1,\"next\":\{next},\"projects\":[]}"
}

///|
test "a list with a high next ID makes the round trip after an add" {
  for next in [1000000000, 1000000001, 2147483646] {
    let list = @core.ProjectList::of_file_text(empty_project_file(next), Linux)
    let (more, entry, _) = list.add(linux("/a"), project_time(1L))
    assert_eq(entry.id.to_int(), next)
    assert_eq(@core.ProjectList::of_file_text(more.to_file_text(), Linux), more)
  }
}

///|
test "the largest next ID can be read and a listed folder can be added" {
  let list = @core.ProjectList::of_file_text(
    (
      #|{"format":1,"next":2147483647,"projects":[{"id":2147483646,"path":"/a","added":"1"}]}
    ),
    Linux,
  )
  let (same, _, addition) = list.add(linux("/a"), project_time(1L))
  assert_eq(addition, AlreadyListed)
  assert_eq(same, list)
}

///|
test "panic an add after the last ID stops" {
  let list = @core.ProjectList::of_file_text(
    empty_project_file(2147483647),
    Linux,
  )
  ignore(list.add(linux("/a"), project_time(1L)))
}

///|
test "a format that is too large for the error is newer" {
  for format in ["2147483647", "2147483648", "3000000000", "1e400"] {
    assert_eq(
      project_file_error("{\"format\":\{format},\"items\":[]}"),
      Some(NewerFormat(2147483647)),
    )
  }
}

///|
test "a file can have a null time and fields that are not known" {
  let list = @core.ProjectList::of_file_text(
    (
      #|{"format":1,"next":4,"note":"x","projects":[{"id":3,"path":"/a","added":"1","opened":null}]}
    ),
    Linux,
  )
  assert_eq(list.entries()[0].opened, None)
  assert_eq(list.entries()[0].id.to_int(), 3)
}
