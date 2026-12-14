///|
/// Only the server can translate a root reference to a machine path.
#derive(Eq, Debug)
pub(all) enum Root {
  Worktree
  External(String)
}

///|
/// A rename carries the previous path followed by the new path.
#derive(Eq, Debug)
pub(all) enum Change {
  Created(String)
  Modified(String)
  Deleted(String)
  Renamed(String, String)
}

///|
/// Parsed, relative patterns and the quiet period required before reporting.
#derive(Eq, Debug)
pub struct Filter {
  root : Root
  priv includes : ReadOnlyArray[ReadOnlyArray[String]]
  priv excludes : ReadOnlyArray[ReadOnlyArray[String]]
  debounce_ms : Int64
}

///|
fn parts(path : String) -> ReadOnlyArray[String] {
  ReadOnlyArray::from_iter(path.split("/").map(s => s.to_owned()))
}

///|
fn patterns(
  values : ReadOnlyArray[String],
) -> ReadOnlyArray[ReadOnlyArray[String]] raise SourceError {
  values.map(value => {
    let segments = parts(value)
    if value.is_empty() ||
      value.contains("\\") ||
      value.contains(":") ||
      value.contains("\u0000") ||
      segments
      .iter()
      .any(s => {
        s == "" || s == "." || s == ".." || (s.contains("**") && s != "**")
      }) {
      raise InvalidPattern(value)
    }
    segments
  })
}

///|
/// Reject rooted paths and parent traversal before any access.
pub fn Filter::Filter(
  root : Root,
  includes : ReadOnlyArray[String],
  excludes : ReadOnlyArray[String],
  debounce_ms : Int64,
) -> Filter raise SourceError {
  guard !includes.is_empty() else { raise InvalidPattern("") }
  if root is External(name) && name.trim().is_empty() {
    raise MissingIdentity
  }
  guard debounce_ms >= 0 else { raise InvalidDuration(debounce_ms) }
  {
    root,
    includes: patterns(includes),
    excludes: patterns(excludes),
    debounce_ms,
  }
}

///|
fn segment(pattern : String, name : String) -> Bool {
  let mut i = 0
  let mut j = 0
  let mut star = -1
  let mut retry = 0
  while j < name.length() {
    if i < pattern.length() && pattern[i] == '*' {
      star = i
      retry = j
      i += 1
    } else if i < pattern.length() && pattern[i] == name[j] {
      i += 1
      j += 1
    } else if star >= 0 {
      i = star + 1
      retry += 1
      j = retry
    } else {
      return false
    }
  }
  while i < pattern.length() && pattern[i] == '*' {
    i += 1
  }
  i == pattern.length()
}

///|
// One row of reachable path prefixes. Adjacent recursive globs never branch exponentially.
fn matches(
  pattern : ReadOnlyArray[String],
  path : ReadOnlyArray[String],
) -> Bool {
  let row = Array::make(path.length() + 1, false)
  row[0] = true
  for item in pattern {
    if item == "**" {
      for i in 0..<path.length() {
        row[i + 1] = row[i + 1] || row[i]
      }
    } else {
      for i = path.length(); i > 0; i = i - 1 {
        row[i] = row[i - 1] && segment(item, path[i - 1])
      }
      row[0] = false
    }
  }
  row[path.length()]
}

///|
/// Apply exclusions last and keep repository metadata out of snapshots.
pub fn Filter::includes(self : Filter, path : String) -> Bool {
  let p = parts(path)
  !path.contains("\\") &&
  !path.contains(":") &&
  !p.iter().any(s => s == "" || s == "." || s == ".." || reserved(s)) &&
  self.includes.iter().any(pattern => matches(pattern, p)) &&
  !self.excludes.iter().any(pattern => matches(pattern, p))
}

///|
/// Do not descend into Git metadata or private state.
pub fn reserved(name : String) -> Bool {
  match name.to_lower() {
    ".git" | ".mission-control" => true
    _ => false
  }
}

///|
/// A complete scan, sorted for reproducible occurrence IDs.
#derive(Eq, Debug)
pub struct Snapshot {
  priv location : String?
  priv entries : Array[(String, String)]
}

///|
/// Copy only the matching relative names and content fingerprints.
pub fn Snapshot::Snapshot(
  filter : Filter,
  files : Map[String, String],
  location? : String,
) -> Snapshot {
  let names = files.keys().filter(name => filter.includes(name)).collect()
  names.sort_by(String::lexical_compare)
  { location, entries: names.map(name => (name, files[name])), }
}

///|
/// A candidate path must stay unchanged through the quiet period.
#derive(Eq, Debug)
pub struct FileState {
  priv baseline : Snapshot
  priv waiting : Array[(String, String?, Int64)]
}

///|
/// Make the first complete scan silent.
pub fn FileState::FileState(snapshot : Snapshot) -> FileState {
  { baseline: snapshot, waiting: [], }
}

///|
fn index_by_digest(
  paths : Array[String],
  files : Map[String, String],
) -> Map[String, String?] {
  let index = Map([])
  for name in paths {
    let digest = files[name]
    index[digest] = if index.contains(digest) { None } else { Some(name) }
  }
  index
}

///|
/// Compare only complete observations. A denied pass never calls this method.
pub fn FileState::observe(
  self : FileState,
  filter : Filter,
  snapshot : Snapshot,
  now : @app.UnixMillis,
) -> (FileState, ReadOnlyArray[Change]) {
  if self.baseline.location != snapshot.location {
    return (self, [])
  }
  let old = Map::from_array(self.baseline.entries[:])
  let current = Map::from_array(snapshot.entries[:])
  let pending = Map([])
  for (name, digest, since) in self.waiting {
    pending[name] = (digest, since)
  }
  let waiting = []
  let settled = old.copy()
  let removed = []
  let added = []
  let modified = []
  let names = old.keys().collect()
  for name, _ in current {
    if !old.contains(name) {
      names.push(name)
    }
  }
  names.sort_by(String::lexical_compare)
  for name in names {
    let next = current.get(name)
    if old.get(name) == next {
      continue
    }
    let since = match pending.get(name) {
      Some((candidate, start)) if candidate == next => start
      _ => now.to_int64()
    }
    if now.to_int64() - since < filter.debounce_ms {
      waiting.push((name, next, since))
      continue
    }
    match next {
      None => {
        removed.push(name)
        settled.remove(name)
      }
      Some(hash) => {
        if old.contains(name) {
          modified.push(Modified(name))
        } else {
          added.push(name)
        }
        settled[name] = hash
      }
    }
  }
  let before = index_by_digest(removed, old)
  let after = index_by_digest(added, current)
  let paired = Map([])
  for name in removed {
    let hash = old[name]
    if before[hash] is Some(_) && after.get(hash) is Some(Some(to)) {
      modified.push(Renamed(name, to))
      paired[to] = true
    } else {
      modified.push(Deleted(name))
    }
  }
  for name in added {
    if !paired.contains(name) {
      modified.push(Created(name))
    }
  }
  (
    {
      baseline: Snapshot(filter, settled, location?=snapshot.location),
      waiting,
    },
    ReadOnlyArray::from_array(modified),
  )
}
