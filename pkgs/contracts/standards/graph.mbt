///|
#derive(FromJson, ToJson)
priv struct SourceWire {
  id : String
  directory : String
  sha256 : String
  source : Json?
}

///|
#derive(FromJson, ToJson)
priv struct SelectionWire {
  format : Int32
  roots : Array[String]
  sources : Array[SourceWire]
}

///|
/// One consumer-approved source, including the required content digest.
pub struct Pin {
  id : Release
  directory : Path
  digest : @managed.Digest
  source : Source
}

///|
fn pinned(
  id : Release,
  directory : String,
  digest : String,
  source : Source,
) -> Pin raise Problem {
  let checksum = @managed.Digest(digest) catch {
    _ => raise Invalid("\{id.text()}: invalid SHA-256 pin \{digest}")
  }
  { id, directory: Path(directory), digest: checksum, source, }
}

///|
/// An explicit selection. An unreferenced source grants no authority to read it.
pub struct Selection {
  roots : ReadOnlyArray[Release]
  priv sources : ReadOnlyArray[Pin]
}

///|
/// Read the roots and the exact source approvals.
pub fn Selection::Selection(text : String) -> Selection raise Problem {
  guard @utf8.encode(text).length() <= max_file_bytes else {
    raise Invalid("selection too large")
  }
  let wire : SelectionWire = decode(text, "selection")
  guard wire.format is (1 | 2) &&
    !wire.roots.is_empty() &&
    wire.sources.length() <= max_nodes else {
    raise Invalid(
      "expected selection format 1 or 2 with roots and at most \{max_nodes} sources",
    )
  }
  let seen : Map[Release, Unit] = Map([])
  let sources = []
  for source in wire.sources {
    let id = Release(source.id)
    guard !seen.contains(id) else {
      raise Invalid("duplicate source: \{source.id}")
    }
    seen[id] = ()
    sources.push(
      pinned(
        id,
        source.directory,
        source.sha256,
        Source::parse(wire.format, source.source),
      ),
    )
  }
  {
    roots: releases(wire.roots, "roots"),
    sources: ReadOnlyArray::from_array(sources),
  }
}

///|
/// A verified snapshot and the origin that the consumer selected.
pub struct Installed {
  pin : Pin
  snapshot : Snapshot
}

///|
/// Each step either requests one approved source or supplies the entire graph.
pub enum Resolution {
  Need(Pin)
  Complete(Graph)
}

///|
/// A graph in stable order. The manifests keep both edges of a diamond.
pub struct Graph {
  roots : ReadOnlyArray[Release]
  nodes : ReadOnlyArray[Installed]
}

///|
/// Resolve only reachable dependencies. A provider adds one snapshot on each
/// step. Validate its identity before requesting the next source.
pub fn Selection::resolve(
  self : Selection,
  available : ReadOnlyArray[Snapshot],
) -> Resolution raise Problem {
  let nodes : Array[Installed] = []
  let mut size = 0
  let pending = traverse(self.roots, id => {
    guard available.iter().find_first(s => s.manifest.id == id)
      is Some(snapshot) else {
      return None
    }
    guard self.sources.iter().find_first(p => p.id == id) is Some(pin) else {
      raise Invalid("no approved source for \{id.text()}")
    }
    guard snapshot.digest == pin.digest else {
      raise Invalid("\{id.text()} at \{pin.origin()}: digest mismatch")
    }
    size += snapshot.size
    guard size <= max_bytes else {
      raise Invalid("graph too large at \{id.text()}")
    }
    nodes.push({ pin, snapshot, })
    Some(snapshot.manifest)
  })
  // Check every known edge before reporting a missing approval. Another
  // approved parent can reveal a conflict with the missing release.
  for id in pending {
    if self.sources.iter().find_first(p => p.id == id) is Some(pin) {
      return Need(pin)
    }
  }
  if pending.get(0) is Some(id) {
    raise Invalid("no approved source for \{id.text()}")
  }
  nodes.sort_by((a, b) => Compare::compare(a.pin.id, b.pin.id))
  Complete({ roots: self.roots, nodes: ReadOnlyArray::from_array(nodes), })
}

///|
/// Check the same graph invariants for a selection and a decoded lock.
/// Return the frontier of releases whose manifests still need a provider.
fn traverse(
  roots : ReadOnlyArray[Release],
  find : (Release) -> Manifest? raise Problem,
) -> Array[Release] raise Problem {
  let seen : Map[String, (Release, String)] = Map([])
  let active : Array[Release] = []
  let pending = []
  fn visit(id : Release) -> Unit raise Problem {
    let route = active.map(r => r.text())
    route.push(id.text())
    let path = route.join(" -> ")
    if seen.get(id.name) is Some((prior, first)) {
      guard prior == id else {
        raise Invalid("incompatible pins: \{first} and \{path}")
      }
      guard !active.contains(id) else {
        raise Invalid("dependency cycle: \{path}")
      }
      return
    }
    guard seen.length() < max_nodes else {
      raise Invalid("too many releases at \{path}")
    }
    seen[id.name] = (id, path)
    guard find(id) is Some(manifest) else {
      pending.push(id)
      return
    }
    active.push(id)
    for dep in manifest.dependencies {
      visit(dep)
    }
    ignore(active.pop())
  }
  for root in roots {
    visit(root)
  }
  pending
}
