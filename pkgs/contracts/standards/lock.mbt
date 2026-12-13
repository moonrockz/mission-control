///|
/// The original manifest retains exact dependency declarations. Each hash
/// belongs to one declared export in lexical path order.
#derive(FromJson, ToJson)
priv struct NodeWire {
  directory : String
  sha256 : String
  manifest : String
  hashes : Array[String]
  source : Json?
}

///|
#derive(FromJson, ToJson)
priv struct LockWire {
  format : Int32
  roots : Array[String]
  nodes : Array[NodeWire]
}

///|
/// Render one canonical line. The digest also identifies the directory revision.
pub fn Graph::encode(self : Graph) -> String {
  let format = if self.nodes.iter().all(n => n.pin.source is Directory) {
    1
  } else {
    2
  }
  let wire : LockWire = {
    format,
    roots: self.roots.iter().map(id => id.text()).collect(),
    nodes: self.nodes
    .iter()
    .map(node => {
      let hashes = []
      for file in node.snapshot.files {
        if file.path.text() != "standards.json" {
          hashes.push(@managed.Digest::of(file.bytes).text())
        }
      }
      NodeWire::{
        directory: node.pin.directory.text(),
        sha256: node.pin.digest.text(),
        manifest: node.snapshot.manifest.text,
        hashes,
        source: if format == 1 {
          None
        } else {
          Some(node.pin.source.wire())
        },
      }
    })
    .collect(),
  }
  ToJson::to_json(wire).stringify()
}

///|
/// One export that a reader can verify without acquiring a source.
pub struct LockedFile {
  entry : Export
  digest : @managed.Digest
}

///|
/// A release in the lock. The snapshot folder is its content digest.
pub struct LockedNode {
  pin : Pin
  files : ReadOnlyArray[LockedFile]
  priv manifest : Manifest
}

///|
/// The direct dependencies in stable order.
pub fn LockedNode::dependencies(self : LockedNode) -> ReadOnlyArray[Release] {
  self.manifest.dependencies
}

///|
/// The lock after checking every path, the release graph and the hash list.
pub struct Lock {
  roots : ReadOnlyArray[Release]
  nodes : ReadOnlyArray[LockedNode]
}

///|
/// Allow two bytes per byte of manifest JSON after escaping, one quoted
/// SHA-256 per export and 3 KiB for each node's pin, root and delimiters.
pub let max_lock_bytes : Int32 = max_nodes *
  (2 * max_manifest_bytes + 67 * max_files + 3072)

///|
/// Check the actual manifest before trusting the release in a partial read.
pub fn LockedNode::matches_manifest(self : LockedNode, text : String) -> Bool {
  self.manifest.text == text
}

///|
/// Read a lock without following any installed or source paths.
pub fn Lock::Lock(text : String) -> Lock raise Problem {
  guard @utf8.encode(text).length() <= max_lock_bytes else {
    raise Invalid("lock too large")
  }
  let wire : LockWire = decode(text, "standards.lock.json")
  guard wire.format is (1 | 2) &&
    !wire.roots.is_empty() &&
    wire.nodes.length() <= max_nodes else {
    raise Invalid(
      "expected lock format 1 or 2 with roots and at most \{max_nodes} nodes",
    )
  }
  let roots = releases(wire.roots, "locked roots")
  let nodes : Array[LockedNode] = []
  for raw in wire.nodes {
    let manifest = Manifest(raw.manifest)
    let pin = pinned(
      manifest.id,
      raw.directory,
      raw.sha256,
      Source::parse(wire.format, raw.source),
    )
    if nodes.last() is Some(last) && last.pin.id >= pin.id {
      raise Invalid("duplicate or out-of-order node: \{pin.id.text()}")
    }
    guard raw.hashes.length() == manifest.exports.length() else {
      raise Invalid("incomplete hash list for \{pin.id.text()}")
    }
    let files = []
    for i, entry in manifest.exports {
      let digest = @managed.Digest(raw.hashes[i]) catch {
        _ => raise Invalid("invalid digest for \{entry.path.text()}")
      }
      files.push(LockedFile::{ entry, digest, })
    }
    nodes.push({ pin, manifest, files: ReadOnlyArray::from_array(files), })
  }
  let mut count = 0
  let missing = traverse(roots, id => {
    count += 1
    nodes.iter().find_first(n => n.pin.id == id).map(n => n.manifest)
  })
  if missing.get(0) is Some(id) {
    raise Invalid("missing locked release: \{id.text()}")
  }
  guard count == nodes.length() else {
    raise Invalid("unreachable release in lock")
  }
  { roots, nodes: ReadOnlyArray::from_array(nodes), }
}

///|
/// Verify a local copy against the lock, including its declared file set.
pub fn LockedNode::check(
  self : LockedNode,
  snapshot : Snapshot,
) -> Unit raise Problem {
  guard self.pin.digest == snapshot.digest &&
    self.matches_manifest(snapshot.manifest.text) else {
    raise Invalid("\{self.pin.id.text()}: snapshot does not match lock")
  }
  let mut i = 0
  for file in snapshot.files {
    if file.path.text() != "standards.json" {
      guard @managed.Digest::of(file.bytes) == self.files[i].digest else {
        raise Invalid(
          "\{self.pin.id.text()}: incorrect lock hash for \{file.path.text()}",
        )
      }
      i += 1
    }
  }
}

///|
/// A publisher must change the version when it changes a release.
pub fn Lock::check_update(self : Lock, next : Graph) -> Unit raise Problem {
  for node in next.nodes {
    if self.nodes.iter().find_first(n => n.pin.id == node.pin.id) is Some(old) &&
      old.pin.digest != node.pin.digest {
      raise Invalid(
        "changed content for the same release: \{node.pin.id.text()}",
      )
    }
  }
}
