///|
/// Raised when a text is not a project file (`projects.toml`) that this version
/// can read.
#derive(Eq, Debug)
pub(all) suberror ProjectFileError {
  /// The text is not a valid `projects.toml` file. The message names what is
  /// wrong and, if it can, the place in the file.
  Damaged(String)
  /// The file has a format that is newer than this version knows. A format above
  /// 2147483647 has the value 2147483647 here.
  NewerFormat(Int32)
}

///|
/// The format that this version writes.
let project_file_format : Int32 = 2

///|
let project_largest_int : Int32 = 2147483647

// ---------------------------------------------------------------------------
// Package-private TOML persistence DTOs (isolated from core domain types)
// ---------------------------------------------------------------------------

///|
priv struct SavedProjectsFile {
  format : Int32
  projects : Array[SavedProject]
}

///|
priv struct SavedProject {
  title : String?
  caption : String?
  added : String
  opened : String?
  anchor : SavedAnchor
}

///|
priv enum SavedAnchor {
  SavedFolder(String)
  SavedRepository(SavedRepository)
}

///|
priv struct SavedRepository {
  store_identity : String?
  version : Int64
  pending : Bool
  backend : String
  store : String
  workspaces : Array[SavedWorkspace]
}

///|
priv struct SavedWorkspace {
  origin : RegistrationOrigin
  root : String
  opened : String?
}

///|
/// Maps the pure domain `ProjectList` into the private TOML persistence DTO.
fn SavedProjectsFile::from_domain(list : ProjectList) -> SavedProjectsFile {
  let projects = list
    .entries()
    .iter()
    .map(entry => {
      let anchor = match entry.anchor {
        Folder(path) => SavedFolder(path.to_string())
        Repository(backend~, store~, seen~) =>
          SavedRepository({
            backend: backend.to_string(),
            store: store.to_string(),
            pending: seen.pending(),
            version: seen.version,
            store_identity: seen.store_identity,
            workspaces: [..seen.items(), ..seen.history()]
            .iter()
            .map(ws => SavedWorkspace::{
              root: ws.root.to_string(),
              origin: ws.origin,
              opened: ws.opened.map(format_utc_timestamp),
            })
            .collect(),
          })
      }
      {
        title: Some(entry.title.to_string()),
        caption: entry.caption.map(c => c.to_string()),
        added: format_utc_timestamp(entry.added),
        opened: entry.opened.map(format_utc_timestamp),
        anchor,
      }
    })
    .collect()
  { format: project_file_format, projects, }
}

///|
/// Escapes a string as a TOML basic string (`"..."`).
fn toml_string(text : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  for c in text {
    match c {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      '\b' => buf.write_string("\\b")
      '\u{0c}' => buf.write_string("\\f")
      '\n' => buf.write_string("\\n")
      '\r' => buf.write_string("\\r")
      '\t' => buf.write_string("\\t")
      _ if c.to_int() < 0x20 || c.to_int() == 0x7f => {
        let code = c.to_int()
        buf.write_string("\\u")
        let hex = hex_digits
        buf.write_char(hex[(code >> 12) & 0xf])
        buf.write_char(hex[(code >> 8) & 0xf])
        buf.write_char(hex[(code >> 4) & 0xf])
        buf.write_char(hex[code & 0xf])
      }
      _ => buf.write_char(c)
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
/// Serializes the persistence DTO to human-readable `projects.toml`.
fn SavedProjectsFile::to_toml(self : SavedProjectsFile) -> String {
  let buf = StringBuilder()
  buf.write_string("format = \{self.format}\n")
  for project in self.projects {
    buf.write_string("\n[[projects]]\n")
    if project.title is Some(title) {
      buf.write_string("title = \{toml_string(title)}\n")
    }
    if project.caption is Some(caption) {
      buf.write_string("caption = \{toml_string(caption)}\n")
    }
    buf.write_string("added = \{project.added}\n")
    if project.opened is Some(opened) {
      buf.write_string("opened = \{opened}\n")
    }
    match project.anchor {
      SavedFolder(path) => buf.write_string("folder = \{toml_string(path)}\n")
      SavedRepository(repo) => {
        buf.write_string("\n[projects.repository]\n")
        buf.write_string("backend = \{toml_string(repo.backend)}\n")
        buf.write_string("store = \{toml_string(repo.store)}\n")
        if repo.store_identity is Some(identity) {
          buf.write_string("store_identity = \{toml_string(identity)}\n")
        }
        buf.write_string("version = \{repo.version}\n")
        buf.write_string("pending = \{repo.pending}\n")
        for ws in repo.workspaces {
          if ws.origin == Candidate {
            buf.write_string("\n[[projects.repository.history]]\n")
          } else {
            buf.write_string("\n[[projects.repository.workspaces]]\n")
            let name = match ws.origin {
              Created => "created"
              Confirmed => "confirmed"
              Added | Candidate => "added"
            }
            buf.write_string("origin = \{toml_string(name)}\n")
          }
          buf.write_string("root = \{toml_string(ws.root)}\n")
          if ws.opened is Some(opened) {
            buf.write_string("opened = \{opened}\n")
          }
        }
      }
    }
  }
  buf.to_string()
}

///|
/// The text of `projects.toml`. Timestamps are written as native RFC 3339 UTC
/// offset datetimes (`YYYY-MM-DDTHH:MM:SSZ` or `.mmmZ`).
pub fn ProjectList::to_file_text(self : ProjectList) -> String {
  SavedProjectsFile::from_domain(self).to_toml()
}

///|
fn expect_table(
  value : @toml.TomlValue,
  place : String,
) -> Map[String, @toml.TomlValue] raise ProjectFileError {
  match value {
    TomlTable(map) => map
    other =>
      raise Damaged("\{place}: expected a table, got \{other.type_name()}")
  }
}

///|
fn require_string(
  table : Map[String, @toml.TomlValue],
  key : String,
  place : String,
) -> String raise ProjectFileError {
  match table.get(key) {
    Some(TomlString(s)) => s
    Some(other) =>
      raise Damaged(
        "\{place}.\{key}: expected a string, got \{other.type_name()}",
      )
    None => raise Damaged("\{place}: the field \"\{key}\" is missing")
  }
}

///|
fn optional_string(
  table : Map[String, @toml.TomlValue],
  key : String,
  place : String,
) -> String? raise ProjectFileError {
  match table.get(key) {
    None => None
    Some(TomlString(s)) => Some(s)
    Some(other) =>
      raise Damaged(
        "\{place}.\{key}: expected a string, got \{other.type_name()}",
      )
  }
}

///|
fn require_offset_datetime(
  table : Map[String, @toml.TomlValue],
  key : String,
  place : String,
) -> String raise ProjectFileError {
  match table.get(key) {
    Some(TomlDateTime(@toml_datetime.OffsetDateTime(text))) => text
    Some(TomlDateTime(_)) =>
      raise Damaged(
        "\{place}.\{key}: timestamp must be an RFC 3339 offset datetime with a timezone offset (such as Z)",
      )
    Some(other) =>
      raise Damaged(
        "\{place}.\{key}: expected an RFC 3339 offset datetime, got \{other.type_name()}",
      )
    None => raise Damaged("\{place}: the field \"\{key}\" is missing")
  }
}

///|
fn optional_offset_datetime(
  table : Map[String, @toml.TomlValue],
  key : String,
  place : String,
) -> String? raise ProjectFileError {
  match table.get(key) {
    None => None
    Some(TomlDateTime(@toml_datetime.OffsetDateTime(text))) => Some(text)
    Some(TomlDateTime(_)) =>
      raise Damaged(
        "\{place}.\{key}: timestamp must be an RFC 3339 offset datetime with a timezone offset (such as Z)",
      )
    Some(other) =>
      raise Damaged(
        "\{place}.\{key}: expected an RFC 3339 offset datetime, got \{other.type_name()}",
      )
  }
}

///|
fn decode_format(
  root : Map[String, @toml.TomlValue],
) -> Int32 raise ProjectFileError {
  match root.get("format") {
    None => raise Damaged("format: the field \"format\" is missing")
    Some(TomlInteger(n)) =>
      if n < 1L {
        raise Damaged("format: the format number \{n} is less than 1")
      } else if n > project_largest_int.to_int64() {
        project_largest_int
      } else {
        n.to_int()
      }
    Some(other) =>
      raise Damaged("format: expected an integer, got \{other.type_name()}")
  }
}

///|
fn decode_workspace_dto(
  candidate : Bool,
  value : @toml.TomlValue,
  place : String,
) -> SavedWorkspace raise ProjectFileError {
  let table = expect_table(value, place)
  let root = require_string(table, "root", place)
  let opened = optional_offset_datetime(table, "opened", place)
  let origin : RegistrationOrigin = if candidate {
    Candidate
  } else {
    match require_string(table, "origin", place) {
      "added" => Added
      "created" => Created
      "confirmed" => Confirmed
      _ => raise Damaged("\{place}.origin: unknown registration origin")
    }
  }
  { root, opened, origin, }
}

///|
fn decode_project_dto(
  format : Int32,
  value : @toml.TomlValue,
  place : String,
) -> SavedProject raise ProjectFileError {
  let table = expect_table(value, place)
  let title = optional_string(table, "title", place)
  let caption = optional_string(table, "caption", place)
  let added = require_offset_datetime(table, "added", place)
  let opened = optional_offset_datetime(table, "opened", place)
  let anchor = match (table.get("folder"), table.get("repository")) {
    (Some(_), Some(_)) =>
      raise Damaged(
        "\{place}: project cannot set both \"folder\" and \"repository\"",
      )
    (None, None) =>
      raise Damaged(
        "\{place}: project must set either \"folder\" or \"repository\"",
      )
    (Some(TomlString(folder)), None) => SavedFolder(folder)
    (Some(other), None) =>
      raise Damaged(
        "\{place}.folder: expected a string, got \{other.type_name()}",
      )
    (None, Some(repo_val)) => {
      let repo_place = "\{place}.repository"
      let repo_table = expect_table(repo_val, repo_place)
      let backend = require_string(repo_table, "backend", repo_place)
      let store = require_string(repo_table, "store", repo_place)
      let workspaces : Array[SavedWorkspace] = []
      match repo_table.get("workspaces") {
        None => ()
        Some(TomlArray(items)) =>
          for j, item in items {
            workspaces.push(
              decode_workspace_dto(
                format == 1,
                item,
                "\{repo_place}.workspaces[\{j}]",
              ),
            )
          }
        Some(other) =>
          raise Damaged(
            "\{repo_place}.workspaces: expected an array, got \{other.type_name()}",
          )
      }
      let pending = if format == 1 {
        !workspaces.is_empty()
      } else {
        match repo_table.get("history") {
          None => ()
          Some(TomlArray(items)) =>
            for j, item in items {
              workspaces.push(
                decode_workspace_dto(true, item, "\{repo_place}.history[\{j}]"),
              )
            }
          _ => raise Damaged("\{repo_place}.history: expected an array")
        }
        match repo_table.get("pending") {
          Some(TomlBoolean(value)) => value
          _ => raise Damaged("\{repo_place}.pending: expected a boolean")
        }
      }
      let version = if format == 1 {
        0L
      } else {
        match repo_table.get("version") {
          Some(TomlInteger(n)) if n >= 0L => n
          _ =>
            raise Damaged(
              "\{repo_place}.version: expected a non-negative integer",
            )
        }
      }
      let store_identity = if format == 1 {
        None
      } else {
        optional_string(repo_table, "store_identity", repo_place)
      }
      SavedRepository({
        backend,
        store,
        workspaces,
        pending,
        version,
        store_identity,
      })
    }
  }
  { title, caption, added, opened, anchor, }
}

///|
fn parse_saved_timestamp(
  text : String,
  place : String,
) -> @app.UnixMillis raise ProjectFileError {
  parse_offset_datetime(text) catch {
    InvalidFormat(_) =>
      raise Damaged("\{place}: \"\{text}\" is not a valid RFC 3339 timestamp")
    InvalidDate(_) =>
      raise Damaged("\{place}: \"\{text}\" has an invalid calendar date")
    InvalidTime(_) => raise Damaged("\{place}: \"\{text}\" has an invalid time")
    InvalidOffset(_) =>
      raise Damaged("\{place}: \"\{text}\" has an invalid timezone offset")
    BeforeEpoch(_) =>
      raise Damaged("\{place}: \"\{text}\" is before 1970-01-01T00:00:00Z")
  }
}

///|
fn parse_saved_folder(
  path : String,
  platform : Platform,
  place : String,
) -> FolderPath raise ProjectFileError {
  FolderPath::FolderPath(path, platform) catch {
    EmptyPath | RelativePath(_) | DriveRelative(_) =>
      raise Damaged("\{place}: \"\{path}\" is not an absolute path")
  }
}

///|
/// Maps the private TOML persistence DTO into the validated domain `ProjectList`.
fn SavedProjectsFile::to_domain(
  self : SavedProjectsFile,
  platform : Platform,
) -> ProjectList raise ProjectFileError {
  let entries : Array[Entry] = []
  let claimed_roots : Array[FolderPath] = []
  for i, project in self.projects {
    let place = "projects[\{i}]"
    let added = parse_saved_timestamp(project.added, "\{place}.added")
    let opened = match project.opened {
      Some(text) => Some(parse_saved_timestamp(text, "\{place}.opened"))
      None => None
    }
    let anchor = match project.anchor {
      SavedFolder(path_str) => {
        let folder = parse_saved_folder(path_str, platform, "\{place}.folder")
        if claimed_roots
          .iter()
          .any(other => workspace_id_of(other) == workspace_id_of(folder)) {
          raise Damaged("Duplicate workspace folder.")
        }
        claimed_roots.push(folder)
        Anchor::Folder(folder)
      }
      SavedRepository(repo) => {
        let repo_place = "\{place}.repository"
        let backend = @app.BackendId::BackendId(repo.backend) catch {
          InvalidBackendId(..) =>
            raise Damaged(
              "\{repo_place}.backend: \"\{repo.backend}\" is not a valid backend ID",
            )
        }
        let store = parse_saved_folder(
          repo.store,
          platform,
          "\{repo_place}.store",
        )
        let seen_list : Array[SeenWorkspace] = []
        for j, ws in repo.workspaces {
          let ws_place = "\{repo_place}.workspaces[\{j}]"
          let root = parse_saved_folder(ws.root, platform, "\{ws_place}.root")
          if ws.origin != Candidate &&
            claimed_roots
            .iter()
            .any(other => workspace_id_of(other) == workspace_id_of(root)) {
            raise Damaged(
              "\{ws_place}.root: the checkout root \"\{root.to_string()}\" appears more than once",
            )
          }
          if ws.origin != Candidate {
            claimed_roots.push(root)
          }
          let ws_opened = match ws.opened {
            Some(text) =>
              Some(parse_saved_timestamp(text, "\{ws_place}.opened"))
            None => None
          }
          seen_list.push({ root, opened: ws_opened, origin: ws.origin, })
        }
        let seen = SeenWorkspaces::SeenWorkspaces(
          seen_list,
          pending=repo.pending,
          version=repo.version,
          store_identity=repo.store_identity,
        ) catch {
          DuplicateRoot(root) =>
            raise Damaged(
              "\{repo_place}.workspaces: duplicate root \"\{root.to_string()}\"",
            )
        }
        Anchor::Repository(backend~, store~, seen~)
      }
    }
    if entries.iter().any(other => other.anchor.same_anchor(anchor)) {
      raise Damaged(
        "\{place}: the project anchor \"\{anchor.check_folder().to_string()}\" is listed more than once",
      )
    }
    let title = match project.title {
      Some(raw) =>
        @app.ProjectTitle::ProjectTitle(raw) catch {
          InvalidProjectTitle(..) =>
            raise Damaged(
              "\{place}.title: \"\{raw}\" is not a valid project title",
            )
        }
      None => default_project_title(anchor)
    }
    let caption = match project.caption {
      Some(raw) =>
        Some(
          @app.ProjectCaption::ProjectCaption(raw) catch {
            InvalidProjectCaption(..) =>
              raise Damaged(
                "\{place}.caption: \"\{raw}\" is not a valid project caption",
              )
          },
        )
      None => None
    }
    entries.push({
      id: project_id_of(anchor),
      anchor,
      title,
      caption,
      added,
      opened,
    })
  }
  { entries: ReadOnlyArray::from_array(entries), }
}

///|
/// Reads the text of `projects.toml`. Paths follow the rules of `platform`.
///
/// A format above 2 raises `NewerFormat`, even when other fields have an
/// unknown shape. Every other syntax, type, timestamp, duplicate-anchor, or
/// invariant violation raises `Damaged` naming the field path.
pub fn ProjectList::of_file_text(
  text : String,
  platform : Platform,
) -> ProjectList raise ProjectFileError {
  let doc = @toml.parse(text) catch {
    error => raise Damaged("the text is not valid TOML: \{error}")
  }
  let root = expect_table(doc, "projects.toml")
  let format = decode_format(root)
  guard format <= project_file_format else { raise NewerFormat(format) }
  let projects : Array[SavedProject] = []
  match root.get("projects") {
    None => ()
    Some(TomlArray(items)) =>
      for i, item in items {
        projects.push(decode_project_dto(format, item, "projects[\{i}]"))
      }
    Some(other) =>
      raise Damaged(
        "projects: expected an array of tables, got \{other.type_name()}",
      )
  }
  let dto : SavedProjectsFile = { format, projects, }
  dto.to_domain(platform)
}

///|
pub extend ProjectFileError with Eq::{not_equal, equal}

///|
pub extend ProjectFileError with @debug.Debug::{to_repr}
