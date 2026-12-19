///|
/// A library belongs to one YAML pack. Keep its parsed module for linking and
/// its exact source for check equality.
priv struct RegoLibrary {
  source : String
  bytes : Int64
  mod : @ast.Module
}

///|
/// This state lives only while loading one pack. Charge a library each time
/// it enters a separate compilation, even if the parser already saw it.
priv struct PackLibraries {
  by_name : Map[String, RegoLibrary]
  mut remaining : Int64
}

///|
fn library_segment(segment : @ast.RefSegment) -> String? {
  match segment {
    Dot(key) => Some(key.to_string())
    Bracket(term) => if term.kind() is String(s) { Some(s) } else { None }
  }
}

///|
/// Extract a direct import of a whole package. Other Rego imports continue
/// through the compiler's normal resolver.
fn library_import(
  imp : @ast.Import,
  owner : String,
  line : Int32,
) -> String? raise PackError {
  let path = imp.path()
  let parts = path.segments()
  guard path.base().kind() is Var(root) &&
    root.to_string() == "data" &&
    !parts.is_empty() &&
    library_segment(parts[0]) == Some("lib") else {
    return None
  }
  guard parts.length() == 2 && library_segment(parts[1]) is Some(name) else {
    raise problem_at(
      line,
      InvalidRego(owner, "import a whole package with import data.lib.NAME"),
    )
  }
  let alias_name = imp.alias_name().map(id => id.to_string()).unwrap_or(name)
  if alias_name == "input" || alias_name == "data" {
    raise problem_at(
      line,
      InvalidRego(owner, "library alias \{alias_name} is reserved"),
    )
  }
  Some(name)
}

///|
fn reject_library_imports(
  mod : @ast.Module,
  owner : String,
  line : Int32,
) -> Unit raise PackError {
  for imp in mod.imports() {
    if library_import(imp, owner, line) is Some(name) {
      raise problem_at(
        line,
        InvalidRego(owner, "only embedded checks can import data.lib.\{name}"),
      )
    }
  }
}

///|
fn read_libraries(
  entries : Array[(String, Int32, Node)],
) -> PackLibraries? raise PackError {
  let mut declaration : Node? = None
  for (key, line, node) in entries {
    if key == "rego-libraries" {
      if declaration is Some(_) {
        raise problem_at(line, InvalidYaml("duplicate rego-libraries key"))
      }
      declaration = Some(node)
    }
  }
  guard declaration is Some(node) else { return None }
  guard node is Seq(items, _) else {
    raise problem_at(
      node.line(),
      WrongShape("rego-libraries", "a list of Rego modules"),
    )
  }
  let by_name : Map[String, RegoLibrary] = Map([])
  for item in items {
    let line = item.line()
    let source = text(item, "rego-libraries")
    let mod = @rego.parse_module(source) catch {
      err => raise problem_at(line, InvalidRego("rego-libraries", "\{err}"))
    }
    let path = mod.package_path().segments()
    guard path.length() == 2 &&
      path[0] is Dot(prefix) &&
      prefix.to_string() == "lib" &&
      path[1] is Dot(key) else {
      raise problem_at(
        line,
        InvalidRego("rego-libraries", "expected package lib.NAME"),
      )
    }
    let name = key.to_string()
    let owner = "lib.\{name}"
    if by_name.contains(name) {
      raise problem_at(line, InvalidRego(owner, "duplicate library package"))
    }
    reject_library_imports(mod, owner, line)
    // Reject invalid helpers even when no check uses them.
    let _ = @rego.compile([mod]) catch {
      err => raise problem_at(line, InvalidRego(owner, "\{err}"))
    }
    by_name[name] = { source, bytes: loader_utf8_byte_len(source), mod, }
  }
  Some({ by_name, remaining: admission_max_source_bytes, })
}

///|
fn PackLibraries::link(
  self : PackLibraries,
  entry : @ast.Module,
  owner : String,
  line : Int32,
) -> (Array[@ast.Module], ReadOnlyArray[String]) raise PackError {
  let modules = [entry]
  let linked : Map[String, Bool] = Map([])
  let sources : Array[String] = []
  for imp in entry.imports() {
    guard library_import(imp, owner, line) is Some(name) else { continue }
    guard self.by_name.get(name) is Some(lib) else {
      raise problem_at(
        line,
        InvalidRego(owner, "missing library package lib.\{name}"),
      )
    }
    if linked.contains(name) {
      continue
    }
    if lib.bytes > self.remaining {
      raise problem_at(
        line,
        AdmissionRefused(
          "linked Rego libraries exceed \{admission_max_source_bytes} UTF-8 bytes per pack at \{owner}",
        ),
      )
    }
    self.remaining -= lib.bytes
    linked[name] = true
    modules.push(lib.mod)
    sources.push(lib.source)
  }
  (modules, ReadOnlyArray::from_array(sources))
}
