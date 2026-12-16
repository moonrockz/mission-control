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
  /// The original path in a standards release, independent of its digest.
  Standards(@standards.LockedNode)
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
    Standards(node) =>
      "https://mission-control.local/files/standards/\{node.pin.id.name()}/"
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
/// The root folder of a bundle, dictionary or OpenSpec source, with its real
/// path when the path resolves.
priv struct SourceRoot {
  folder : FolderPath
  real : FolderPath?
}

///|
/// One RDF file that a source loads: its lexical path, and its path from the
/// source folder (`/`-separated).
priv struct DictFile {
  path : FolderPath
  rel : String
}

///|
/// One RDF file that a source reads: its real path, and its path from the
/// source folder (`/`-separated). The path from the source folder gives the
/// base IRI and the name in problems.
priv struct RdfFileToRead {
  real : FolderPath
  rel : String
}

///|
/// The state of one walk of a source folder.
priv struct DictWalk {
  spec : DictGraphSpec
  /// The real path of the source folder.
  own_real : FolderPath?
  /// The roots of the other sources.
  others : ReadOnlyArray[SourceRoot]
  /// The canonical keys of the lexical roots of the other sources.
  skip_keys : Map[String, Unit]
  problems : Array[String]
  /// The RDF files that the walk found, before the check of their real paths.
  found : Array[DictFile]
  /// The canonical keys of the real paths of the visited folders.
  seen : Map[String, Unit]
  /// The links to folders, as names from the source folder. The walk visits
  /// them after the other folders, so that a folder gets its real location
  /// first.
  links : Array[Array[String]]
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
/// True when a real path belongs to another source, which loads it: the real
/// root of the other source holds the path, and the other root is inside this
/// source folder or this source folder does not hold the path. Thus each file
/// goes to the innermost source that holds it.
fn DictWalk::owned_by_other(self : DictWalk, real : FolderPath) -> Bool {
  self.others
  .iter()
  .any(root => {
    match (root.real, self.own_real) {
      (Some(other), Some(own)) =>
        other.contains(real) && (!own.contains(real) || !other.contains(own))
      (Some(other), None) => other.contains(real)
      (None, _) => false
    }
  })
}

///|
/// Walks the folder of `spec` and gives each RDF file that the source loads,
/// with its path from the source folder. The order is depth first, with the
/// names of each folder in character order, and links to folders last. The
/// walk skips hidden names, `node_modules`, `_build`, `target` and the root of
/// each other source. It does not enter a folder deeper than 32 levels. It
/// skips each folder and file whose real path is outside the containment root
/// or belongs to another source, and reads a real file one time only. It stops
/// at 4,096 RDF files. Each entry that cannot be checked or listed gives a
/// problem. Each run of the inquiry makes new state.
fn walk_rdf_files(
  spec : DictGraphSpec,
  others : ReadOnlyArray[SourceRoot],
  problems : Array[String],
) -> Inquiry[Array[RdfFileToRead]] {
  if spec.container is Standards(node) {
    return locked_vocabulary_files(spec, node, problems)
  }
  RealPath(spec.folder, answer => {
    let skip_keys : Map[String, Unit] = Map([])
    for root in others {
      skip_keys.set(root.folder.canonical_key(), ())
    }
    let walk : DictWalk = {
      spec,
      own_real: match answer {
        Resolved(real) => Some(real)
        Missing | TimedOut | Failed(_) => None
      },
      others,
      skip_keys,
      problems,
      found: [],
      seen: Map([]),
      links: [],
      stopped: false,
      depth_reported: false,
    }
    walk_folder(walk, [], None, answer, link_ok=true)
    .then(_ => walk_links(walk, 0))
    .then(_ => resolve_found_files(walk))
  })
}

///|
/// Visits one folder from the answer to its real path. `parent_real` is the
/// real path of the folder that holds it. A folder is a link when its real
/// path is not the real path of its parent plus its name. When `link_ok` is
/// false, the walk puts a link aside for later.
fn walk_folder(
  walk : DictWalk,
  rel : Array[String],
  parent_real : FolderPath?,
  answer : RealPathAnswer,
  link_ok~ : Bool,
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
      if walk.owned_by_other(real) {
        return Done(())
      }
      if !link_ok &&
        parent_real is Some(parent) &&
        rel.last() is Some(name) &&
        !parent.join([name]).same_folder(real) {
        walk.links.push(rel)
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
            walk_entry(walk, rel, real, sorted, 0)
          }
        }
      })
    }
  }
}

///|
/// Visits the links to folders that the walk put aside, in the order that it
/// found them. The walk adds the links inside a linked folder to the end of
/// the list.
fn walk_links(walk : DictWalk, at : Int32) -> Inquiry[Unit] {
  if walk.stopped || at >= walk.links.length() {
    return Done(())
  }
  let rel = walk.links[at]
  RealPath(walk.spec.folder.join(rel), answer => {
    walk_folder(walk, rel, None, answer, link_ok=true)
  }).then(_ => walk_links(walk, at + 1))
}

///|
/// Visits the entry at `index` of a folder whose real path is `real`, then the
/// next entries.
fn walk_entry(
  walk : DictWalk,
  rel : Array[String],
  real : FolderPath,
  names : Array[String],
  index : Int32,
) -> Inquiry[Unit] {
  if walk.stopped || index >= names.length() {
    return Done(())
  }
  let name = names[index]
  let child_rel = rel + [name]
  let path = walk.spec.folder.join(child_rel)
  let is_rdf = @rdf.RdfFormat::of_path(name) is Some(_)
  let next = () => walk_entry(walk, rel, real, names, index + 1)
  Look(path, looked => {
    match looked {
      Folder =>
        if walk.skip_keys.contains(path.canonical_key()) {
          next()
        } else if rel.length() >= dictionary_walk_depth_limit {
          if !walk.depth_reported {
            walk.depth_reported = true
            walk.problems.push(
              "\{walk.spec.name}: stopped at folder depth \{dictionary_walk_depth_limit}",
            )
          }
          next()
        } else {
          RealPath(path, answer => {
            walk_folder(walk, child_rel, Some(real), answer, link_ok=false)
          }).then(_ => next())
        }
      File =>
        if !is_rdf {
          next()
        } else if walk.found.length() >= max_rdf_files_per_source {
          walk.stopped = true
          walk.problems.push(
            "\{walk.spec.name}: stopped at \{max_rdf_files_per_source} RDF files",
          )
          Done(())
        } else {
          walk.found.push({ path, rel: child_rel.join("/"), })
          next()
        }
      // A folder, or a file with any name, can hold or be an RDF file.
      TimedOut => {
        walk.problems.push("\{walk.label(child_rel)}: cannot read (timed out)")
        next()
      }
      Failed(reason) => {
        walk.problems.push("\{walk.label(child_rel)}: cannot read (\{reason})")
        next()
      }
      // The entry was removed after the listing.
      Missing => next()
    }
  })
}

///|
/// Resolves the real path of each file that the walk found. The function
/// skips a file outside the containment root (with a problem) and a file that
/// belongs to another source. When two locations have one real file, it keeps
/// one: the location that is the real path, else the first location. Each
/// kept file is read at its real path, the path that the checks used.
fn resolve_found_files(walk : DictWalk) -> Inquiry[Array[RdfFileToRead]] {
  let kept : Array[(DictFile, FolderPath)] = []
  let by_real : Map[String, Int32] = Map([])
  fn resolve_at(index : Int32) -> Inquiry[Array[RdfFileToRead]] {
    if index >= walk.found.length() {
      return Done(kept.map(item => { real: item.1, rel: item.0.rel, }))
    }
    let file = walk.found[index]
    let label = "\{walk.spec.name}/\{file.rel}"
    RealPath(file.path, answer => {
      match answer {
        Resolved(real) =>
          if !walk.spec.containment_root.contains(real) {
            walk.problems.push("\{label}: skipped (outside the source root)")
          } else if !walk.owned_by_other(real) {
            let key = real.canonical_key()
            match by_real.get(key) {
              None => {
                by_real.set(key, kept.length())
                kept.push((file, real))
              }
              Some(at) => {
                let (first, first_real) = kept[at]
                if !first.path.same_folder(first_real) &&
                  file.path.same_folder(real) {
                  kept[at] = (file, real)
                }
              }
            }
          }
        Missing => ()
        TimedOut => walk.problems.push("\{label}: cannot read (timed out)")
        Failed(reason) =>
          walk.problems.push("\{label}: cannot read (\{reason})")
      }
      resolve_at(index + 1)
    })
  }

  resolve_at(0)
}

///|
/// Reads and parses the files that the walk kept, and gives one dataset with
/// the quads of all files. A file that cannot be read or parsed adds a problem.
/// `on_file` gets each file that the function read, with its text, and with
/// its dataset when the file has no error.
fn read_rdf_files(
  spec : DictGraphSpec,
  files : Array[RdfFileToRead],
  problems : Array[String],
  on_file~ : (RdfFileToRead, String, @rdf.Dataset?) -> Unit = (_, _, _) => (),
) -> Inquiry[@rdf.Dataset] {
  let quads : Array[@rdf.Quad] = []
  read_rdf_texts(spec, files, problems, (index, file, text) => {
    match parse_dictionary_file(spec, file.rel, index, text) {
      Ok(dataset) => {
        on_file(file, text, Some(dataset))
        for quad in dataset.quads() {
          quads.push(quad)
        }
      }
      Err(problem) => {
        on_file(file, text, None)
        problems.push("\{spec.name}/\{file.rel}: \{problem}")
      }
    }
  }).map(_ => @rdf.Dataset(quads))
}

///|
/// Reads the files that the walk kept, and gives the text of each file to
/// `on_text` with its position in `files`. A file that cannot be read, or that
/// differs from the standards lock, adds a problem.
fn read_rdf_texts(
  spec : DictGraphSpec,
  files : Array[RdfFileToRead],
  problems : Array[String],
  on_text : (Int32, RdfFileToRead, String) -> Unit,
) -> Inquiry[Unit] {
  fn read_at(index : Int32) -> Inquiry[Unit] {
    if index >= files.length() {
      return Done(())
    }
    let file = files[index]
    let label = "\{spec.name}/\{file.rel}"
    let limit = if spec.container is Standards(_) {
      ReadLimit::locked(@standards.max_file_bytes)
    } else {
      ReadLimit::dictionary()
    }
    ReadFileUpTo(file.real, limit, text => {
      match text {
        Found(content) if spec.container is Standards(node) &&
          !verified_vocabulary(node, file.rel, content) =>
          problems.push("\{label}: content differs from the standards lock")
        Found(content) => on_text(index, file, content)
        TooLarge if spec.container is Standards(_) =>
          problems.push("\{label}: skipped (exceeds 1 MiB)")
        TooLarge => problems.push("\{label}: skipped (exceeds 16 MiB)")
        TimedOut => problems.push("\{label}: cannot read (timed out)")
        Failed(reason) => problems.push("\{label}: cannot read (\{reason})")
        Missing if spec.container is Standards(_) =>
          problems.push("\{label}: missing vocabulary")
        Missing => ()
      }
      read_at(index + 1)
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
  let prefix = "f\{index}x"
  let relabeled = parsed.relabel_blank_nodes(prefix) catch {
    // `f`, decimal digits and `x` are always a valid prefix.
    _ => return Err("invalid blank node prefix \{prefix}")
  }
  Ok(relabeled)
}
