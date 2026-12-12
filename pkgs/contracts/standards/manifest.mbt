///|
/// The data in an export. No role grants permission to run a file.
#derive(Eq)
pub enum Role {
  Vocabulary
  Rules
  Rubric
  Workflow
  Rego
  Provider
  Skill
  Documentation
}

///|
fn Role::parse(role : String) -> Role raise Problem {
  match role {
    "Vocabulary" => Vocabulary
    "Rules" => Rules
    "Rubric" => Rubric
    "Workflow" => Workflow
    "Rego" => Rego
    "Provider" => Provider
    "Skill" => Skill
    "Documentation" => Documentation
    _ => raise Invalid("unsupported export: \{role}")
  }
}

///|
#derive(FromJson, ToJson)
priv struct ManifestWire {
  format : Int32
  id : String
  requires : Array[String]
  dependencies : Array[String]
  exports : Map[String, String]
}

///|
/// One checked export in a manifest.
pub struct Export {
  path : Path
  role : Role
}

///|
/// The complete contents of a published directory, or a locked copy.
pub struct Manifest {
  id : Release
  dependencies : ReadOnlyArray[Release]
  exports : ReadOnlyArray[Export]
  priv text : String
}

///|
/// Read a versioned document. Each field is required and extensions need
/// a new contract. A duplicate key cannot replace an approved pin.
fn[T : FromJson + ToJson] decode(
  text : String,
  context : String,
) -> T raise Problem {
  let value = @json.parse(text, reject_duplicate_keys=true) catch {
    _ => raise Invalid("\{context}: invalid JSON or duplicate key")
  }
  let wire : T = @json.from_json(value) catch {
    e => raise Invalid("\{context}: \{e}")
  }
  guard ToJson::to_json(wire) == value else {
    raise Invalid("\{context}: unexpected field or value")
  }
  wire
}

///|
/// One manifest can occupy at most 64 KiB.
pub let max_manifest_bytes : Int32 = 65536

///|
/// Parse a version 1 manifest. A publisher can request only supported features.
pub fn Manifest::Manifest(text : String) -> Manifest raise Problem {
  guard @utf8.encode(text).length() <= max_manifest_bytes else {
    raise Invalid("standards.json exceeds 64 KiB")
  }
  let wire : ManifestWire = decode(text, "standards.json")
  guard wire.format == 1 else {
    raise Invalid("unsupported standards format \{wire.format}")
  }
  let id = Release(wire.id)
  for feature in wire.requires {
    guard feature == "vocabulary-v1" else {
      raise Invalid("\{wire.id}: unsupported feature \{feature}")
    }
  }
  guard wire.exports.length() < max_files else {
    raise Invalid("\{wire.id}: too many exports")
  }
  let exports : Array[Export] = []
  for path, role in wire.exports {
    let kind = Role::parse(role)
    if kind is Vocabulary {
      guard ["ttl", "trig", "nt", "nq", "jsonld", "rdf", "owl"]
        .iter()
        .any(ext => path.has_suffix("." + ext)) else {
        raise Invalid("unsupported vocabulary path: \{path}")
      }
    }
    exports.push({ path: Path(path), role: kind, })
  }
  exports.sort_by((a, b) => Compare::compare(a.path, b.path))
  let paths : Array[File] = [{ path: Path("standards.json"), bytes: b"", }]
  for entry in exports {
    paths.push({ path: entry.path, bytes: b"", })
  }
  ignore(ordered(ReadOnlyArray::from_array(paths)))
  {
    id,
    dependencies: releases(wire.dependencies, wire.id),
    exports: ReadOnlyArray::from_array(exports),
    text,
  }
}

///|
/// The original manifest. Its exact bytes contribute to the digest.
pub fn Manifest::text(self : Manifest) -> String {
  self.text
}

///|
/// A bundle whose actual file set matches the manifest.
pub struct Snapshot {
  manifest : Manifest
  digest : @managed.Digest
  files : ReadOnlyArray[File]
  size : Int32
}

///|
/// Check the directory before it can enter a graph.
pub fn Snapshot::Snapshot(
  files : ReadOnlyArray[File],
) -> Snapshot raise Problem {
  let sorted = ordered(files)
  let by_path : Map[String, Bytes] = Map([])
  let mut size = 0
  for file in sorted {
    by_path[file.path.text()] = file.bytes
    size += file.bytes.length()
  }
  guard by_path.get("standards.json") is Some(bytes) else {
    raise Invalid("missing standards.json")
  }
  let text = @utf8.decode(bytes) catch {
    _ => raise Invalid("standards.json: invalid UTF-8")
  }
  let manifest = Manifest(text)
  by_path.remove("standards.json")
  for entry in manifest.exports {
    guard by_path.get(entry.path.text()) is Some(payload) else {
      raise Invalid("missing export: \{entry.path.text()}")
    }
    if entry.role is Vocabulary {
      ignore(
        @utf8.decode(payload) catch {
          _ => raise Invalid("\{entry.path.text()}: invalid UTF-8")
        },
      )
    }
    by_path.remove(entry.path.text())
  }
  for name, _ in by_path {
    raise Invalid("unlisted file: \{name}")
  }
  {
    manifest,
    digest: digest_of(sorted),
    files: ReadOnlyArray::from_array(sorted),
    size,
  }
}
