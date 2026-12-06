///|
/// The most RDF files that the walk keeps for one source.
let max_rdf_files_per_source : Int32 = 4096

///|
/// The deepest folder level that the walk enters. The source folder has depth 0.
let dictionary_walk_depth_limit : Int32 = 32

///|
/// The scope whose root starts the path in the base IRI of a dictionary file.
priv enum FileContainer {
  /// The workspace checkout.
  Workspace
  /// A mounted source, with the mount name.
  Mount(String)
}

///|
/// True when a UTF-8 byte is an RFC 3986 `pchar` character that is not `%`:
/// an unreserved character, a sub-delimiter, `:` or `@`.
fn is_pchar_byte(code : Int32) -> Bool {
  (code >= 'a'.to_int() && code <= 'z'.to_int()) ||
  (code >= 'A'.to_int() && code <= 'Z'.to_int()) ||
  (code >= '0'.to_int() && code <= '9'.to_int()) ||
  "-._~!$&'()*+,;=:@".contains_char(code.unsafe_to_char())
}

///|
/// Encodes one path segment for an IRI. The function keeps each `pchar`
/// character and writes each other UTF-8 byte as `%XX`.
fn percent_encode_segment(segment : String) -> String {
  let hex = "0123456789ABCDEF".to_array()
  let out = StringBuilder()
  for byte in @utf8.encode(segment) {
    let code = byte.to_int()
    if code < 0x80 && is_pchar_byte(code) {
      out.write_char(code.unsafe_to_char())
    } else {
      out.write_char('%')
      out.write_char(hex[code / 16])
      out.write_char(hex[code % 16])
    }
  }
  out.to_string()
}

///|
/// The base IRI of a dictionary file: `https://mission-control.local/files/`,
/// then `workspace/` or `mount/<mount name>/`, then the path of the file from
/// the container root. The function encodes each segment. The IRI does not
/// contain a host path.
fn dictionary_base_iri(
  container : FileContainer,
  rel_path : String,
) -> @rdf.Iri {
  let prefix = match container {
    Workspace => "https://mission-control.local/files/workspace/"
    Mount(name) =>
      "https://mission-control.local/files/mount/\{percent_encode_segment(name)}/"
  }
  let path = rel_path
    .split("/")
    .map(segment => percent_encode_segment(segment.to_owned()))
    .collect()
    .join("/")
  let text = prefix + path
  @rdf.Iri(text) catch {
    // Each segment has only `pchar` characters and `%XX` escapes.
    _ => abort("dictionary base IRI is invalid: \{text}")
  }
}

///|
/// The state of one walk of a source folder.
priv struct DictWalk {
  spec : DictGraphSpec
  /// The canonical keys of the folders that the walk does not enter.
  skip_keys : Map[String, Unit]
  problems : Array[String]
  files : Array[(FolderPath, String)]
  /// The canonical keys of the real paths of the visited folders.
  seen : Map[String, Unit]
  mut stopped : Bool
  mut depth_reported : Bool
}

///|
/// The text that names a path of the walk in a problem: the source name, then
/// the path from the source folder.
fn DictWalk::label(self : DictWalk, rel : Array[String]) -> String {
  if rel.is_empty() {
    self.spec.name
  } else {
    "\{self.spec.name}/\{rel.join("/")}"
  }
}

///|
/// Walks the folder of `spec` and gives each RDF file with its path from the
/// source folder (`/`-separated). The order is depth first, with the names of
/// each folder in character order. The walk skips hidden names,
/// `node_modules`, `_build`, `target` and each folder in `skip_roots`. It does
/// not enter a folder whose real path is outside the containment root, or a
/// folder deeper than 32 levels. It stops at 4,096 RDF files. Each run of the
/// inquiry makes new state.
fn walk_rdf_files(
  spec : DictGraphSpec,
  skip_roots : ReadOnlyArray[FolderPath],
  problems : Array[String],
) -> Inquiry[Array[(FolderPath, String)]] {
  RealPath(spec.folder, answer => {
    let skip_keys : Map[String, Unit] = Map([])
    for root in skip_roots {
      skip_keys.set(root.canonical_key(), ())
    }
    let walk : DictWalk = {
      spec,
      skip_keys,
      problems,
      files: [],
      seen: Map([]),
      stopped: false,
      depth_reported: false,
    }
    walk_folder(walk, [], answer).map(_ => walk.files)
  })
}

///|
/// Visits one folder from the answer to its real path.
fn walk_folder(
  walk : DictWalk,
  rel : Array[String],
  answer : RealPathAnswer,
) -> Inquiry[Unit] {
  match answer {
    Missing => Done(())
    TimedOut => {
      walk.problems.push("\{walk.label(rel)}: cannot read (timed out)")
      Done(())
    }
    Failed(reason) => {
      walk.problems.push("\{walk.label(rel)}: cannot read (\{reason})")
      Done(())
    }
    Resolved(real) => {
      if !walk.spec.containment_root.contains(real) {
        walk.problems.push(
          "\{walk.label(rel)}: skipped (outside the source root)",
        )
        return Done(())
      }
      let key = real.canonical_key()
      if walk.seen.contains(key) {
        return Done(())
      }
      walk.seen.set(key, ())
      Names(walk.spec.folder.join(rel), listing => {
        match listing {
          Missing => Done(())
          Failed(reason) => {
            walk.problems.push("\{walk.label(rel)}: cannot read (\{reason})")
            Done(())
          }
          Entries(names) => {
            let sorted : Array[String] = names
              .iter()
              .filter(name => !is_skipped_folder(name))
              .collect()
            sorted.sort_by(compare_names)
            walk_entry(walk, rel, sorted, 0)
          }
        }
      })
    }
  }
}

///|
/// Visits the entry at `index` of a folder, then the next entries.
fn walk_entry(
  walk : DictWalk,
  rel : Array[String],
  names : Array[String],
  index : Int32,
) -> Inquiry[Unit] {
  if walk.stopped || index >= names.length() {
    return Done(())
  }
  let name = names[index]
  let child_rel = rel + [name]
  let path = walk.spec.folder.join(child_rel)
  Look(path, looked => {
    match looked {
      Folder =>
        if walk.skip_keys.contains(path.canonical_key()) {
          walk_entry(walk, rel, names, index + 1)
        } else if rel.length() >= dictionary_walk_depth_limit {
          if !walk.depth_reported {
            walk.depth_reported = true
            walk.problems.push(
              "\{walk.spec.name}: stopped at folder depth \{dictionary_walk_depth_limit}",
            )
          }
          walk_entry(walk, rel, names, index + 1)
        } else {
          RealPath(path, answer => walk_folder(walk, child_rel, answer)).then(_ => {
            walk_entry(walk, rel, names, index + 1)
          })
        }
      File =>
        if @rdf.RdfFormat::of_path(name) is None {
          walk_entry(walk, rel, names, index + 1)
        } else if walk.files.length() >= max_rdf_files_per_source {
          walk.stopped = true
          walk.problems.push(
            "\{walk.spec.name}: stopped at \{max_rdf_files_per_source} RDF files",
          )
          Done(())
        } else {
          walk.files.push((path, child_rel.join("/")))
          walk_entry(walk, rel, names, index + 1)
        }
      Missing | TimedOut | Failed(_) => walk_entry(walk, rel, names, index + 1)
    }
  })
}

///|
/// Reads and parses the files that the walk found, and gives one dataset with
/// the quads of all files. A file that cannot be read or parsed adds a problem.
fn read_rdf_files(
  spec : DictGraphSpec,
  files : Array[(FolderPath, String)],
  problems : Array[String],
) -> Inquiry[@rdf.Dataset] {
  let quads : Array[@rdf.Quad] = []
  fn read_at(index : Int32) -> Inquiry[@rdf.Dataset] {
    if index >= files.length() {
      return Done(@rdf.Dataset(quads))
    }
    let (path, rel) = files[index]
    let label = "\{spec.name}/\{rel}"
    RealPath(path, answer => {
      match answer {
        Resolved(real) if spec.containment_root.contains(real) =>
          ReadFileUpTo(path, ReadLimit::dictionary(), text => {
            match text {
              Found(content) =>
                match parse_dictionary_file(spec, rel, index, content) {
                  Ok(dataset) =>
                    for quad in dataset.quads() {
                      quads.push(quad)
                    }
                  Err(problem) => problems.push("\{label}: \{problem}")
                }
              TooLarge => problems.push("\{label}: skipped (exceeds 16 MiB)")
              TimedOut => problems.push("\{label}: cannot read (timed out)")
              Failed(reason) =>
                problems.push("\{label}: cannot read (\{reason})")
              Missing => ()
            }
            read_at(index + 1)
          })
        Resolved(_) => {
          problems.push("\{label}: skipped (outside the source root)")
          read_at(index + 1)
        }
        Missing => read_at(index + 1)
        TimedOut => {
          problems.push("\{label}: cannot read (timed out)")
          read_at(index + 1)
        }
        Failed(reason) => {
          problems.push("\{label}: cannot read (\{reason})")
          read_at(index + 1)
        }
      }
    })
  }

  read_at(0)
}

///|
/// Parses one dictionary file into the graph of `spec`, with the base IRI of
/// the file and no remote contexts. The blank nodes get the prefix
/// `f<index>x`, so that two files do not share a blank node. Gives the text of
/// the problem when the file has an error.
fn parse_dictionary_file(
  spec : DictGraphSpec,
  rel : String,
  index : Int32,
  text : String,
) -> Result[@rdf.Dataset, String] {
  guard @rdf.RdfFormat::of_path(rel) is Some(format) else {
    return Err("no RDF format for the file extension")
  }
  let base = dictionary_base_iri(spec.container, spec.container_path(rel))
  let parsed = @rdf.parse_rdf(
    text,
    format,
    graph=spec.graph_name(),
    base~,
    contexts=@rdf.ContextDocuments::empty(),
  ) catch {
    JsonLd(RemoteContext(url~)) =>
      return Err("JSON-LD remote context \{url} not loaded")
    err =>
      return Err(
        "\{format} parse error on line \{err.line()}: \{err.message()}",
      )
  }
  Ok(parsed.relabel_blank_nodes("f\{index}x"))
}
