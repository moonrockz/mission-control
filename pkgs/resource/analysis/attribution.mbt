///|
priv enum Change {
  Added
  Expanded
  Existing
  Moved
  Removed
  Uncertain
}

///|
fn Change::name(self : Change) -> String {
  match self {
    Added => "new"
    Expanded => "expanded"
    Existing => "unchanged"
    Moved => "moved"
    Removed => "removed"
    Uncertain => "uncertain"
  }
}

///|
/// Group by exact tokens, never by a short digest. Teams can instead
/// identify a shared domain rule or an intentional port by explicit tags.
fn Implementation::behavior(self : Implementation) -> String {
  match self.tag {
    Some(tag) if tag.has_prefix("decision:") || tag.has_prefix("parity:") => tag
    _ => "tokens:" + self.source.language + ":" + self.key
  }
}

///|
/// Range offsets and paths locate observations. They do not identify a
/// logical member across two revisions.
fn Implementation::logical_id(self : Implementation) -> String {
  Json::array([self.source.id.to_text(), self.definition.name, self.signature]).stringify()
}

///|
priv struct Group {
  before : Array[Implementation]
  after : Array[Implementation]
}

///|
priv struct Difference {
  change : Change
  focus : Implementation
  gained : Int32?
}

///|
fn differences(group : Group, same_scope : Bool) -> Difference {
  let old = group.before
  let current = group.after
  if current.length() < 2 {
    let survivor = current.get(0).map(item => item.logical_id())
    return {
      change: Removed,
      focus: old
      .filter(item => Some(item.logical_id()) != survivor)
      .get(0)
      .unwrap_or(old[0]),
      gained: None,
    }
  }
  let last = current[current.length() - 1]
  let previous : Map[String, Implementation] = Map([])
  for item in old {
    let id = item.logical_id()
    if previous.contains(id) {
      return { change: Uncertain, focus: last, gained: None, }
    }
    previous[id] = item
  }
  let seen : Map[String, Bool] = Map([])
  let additions = []
  let mut moved = false
  let mut growth = None
  let mut comparable = same_scope
  let mut gained = 0
  for item in current {
    let id = item.logical_id()
    if seen.contains(id) {
      return { change: Uncertain, focus: item, gained: None, }
    }
    seen[id] = true
    guard previous.get(id) is Some(prior) else {
      additions.push(item)
      continue
    }
    if item.source.path != prior.source.path {
      moved = true
    }
    if item.extent > prior.extent {
      growth = Some(item)
    }
    let now = item.definition
    let earlier = prior.definition
    if same_scope &&
      now.complete &&
      earlier.complete &&
      now.provider == earlier.provider &&
      item.source.targets == prior.source.targets {
      if now.uses.length() > earlier.uses.length() {
        gained += now.uses.length() - earlier.uses.length()
        growth = Some(item)
      }
    } else {
      comparable = false
    }
  }
  let removed = old.length() - (current.length() - additions.length())
  if removed > 0 && !additions.is_empty() {
    if removed == 1 && additions.length() == 1 {
      return { change: Moved, focus: additions[0], gained: None, }
    }
    return { change: Uncertain, focus: last, gained: None, }
  }
  if !additions.is_empty() {
    let focus = additions
      .filter(item => !item.definition.visible)
      .get(0)
      .unwrap_or(additions[additions.length() - 1])
    return { change: Added, focus, gained: None, }
  }
  let delta = if comparable { Some(gained) } else { None }
  if growth is Some(focus) {
    return { change: Expanded, focus, gained: delta, }
  }
  if old.filter(item => !seen.contains(item.logical_id())).get(0) is Some(gone) {
    return { change: Removed, focus: gone, gained: delta, }
  }
  { change: if moved { Moved } else { Existing }, focus: last, gained: delta, }
}

///|
/// Recover groups whose members changed together. Each old member can
/// contribute to only one change. Without a unique predecessor keep the
/// actual observations from both sides.
fn group_changes(symbols : Array[Implementation]) -> Array[(String, Group)] {
  let groups : Map[String, Group] = Map([])
  let membership : Map[String, String] = Map([])
  for item in symbols {
    let key = item.behavior()
    let g = groups.get_or_init(key, () => { before: [], after: [], })
    if item.source.side != Candidate {
      g.before.push(item)
      membership[item.logical_id()] = key
    }
    if item.source.side != Base {
      g.after.push(item)
    }
  }
  let keys = groups.keys().to_array()
  keys.sort()
  let result = []
  for key in keys {
    let g = groups[key]
    if g.after.length() < 2 {
      continue
    }
    if g.before.is_empty() &&
      membership.get(g.after[0].logical_id()) is Some(old_key) &&
      g.after
      .iter()
      .all(item => membership.get(item.logical_id()) == Some(old_key)) {
      let prior = groups[old_key]
      let moved = prior.before.filter(old => {
        g.after.iter().any(now => old.logical_id() == now.logical_id())
      })
      if moved.length() == g.after.length() {
        g.before.append(moved)
        let remaining = prior.before.filter(old => {
          !g.after.iter().any(now => old.logical_id() == now.logical_id())
        })
        prior.before.clear()
        prior.before.append(remaining)
      }
    }
    result.push((key, g))
  }
  for key in keys {
    let g = groups[key]
    if g.before.length() >= 2 && g.after.length() < 2 {
      result.push((key, g))
    }
  }
  result
}
