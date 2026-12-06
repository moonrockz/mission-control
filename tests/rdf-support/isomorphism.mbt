// Isomorphism of two RDF datasets, as RDF 1.1 Concepts defines it.
//
// Two datasets are isomorphic when a bijection between their blank nodes maps
// the quads of one onto the quads of the other. Subjects, objects and graph
// names share one blank node namespace.
//
// Steps:
// 1. The quad counts must be equal.
// 2. Quads without a blank node (graph name included) must be equal as sets.
// 3. Blank nodes get colours. A colour starts equal for all nodes. Each round
//    refines the colour of a node with the sorted quads it appears in, where
//    the other blank nodes show their colour. Rounds stop when no new colour
//    appears. Both datasets use one colour table, so colours are comparable.
// 4. Each colour must have the same number of nodes on both sides.
// 5. A backtracking search maps the nodes of `a` to nodes of `b` with the same
//    colour. It starts at the smallest colour class and prefers nodes next to
//    nodes that are already mapped. After each step it checks every quad that
//    has all of its blank nodes mapped.

///|
/// Text of a literal in N-Quads style. Backslash and double quote are escaped,
/// so two different literals never give the same text.
fn literal_text(lit : @rdf.Literal) -> String {
  fn esc(v : String) -> String {
    let buf = StringBuilder()
    for ch in v {
      match ch {
        '\\' => buf.write_string("\\\\")
        '"' => buf.write_string("\\\"")
        _ => buf.write_char(ch)
      }
    }
    buf.to_string()
  }

  match lit {
    Plain(v) => "\"\{esc(v)}\""
    LangString(value~, lang~) => "\"\{esc(value)}\"@\{lang.as_str()}"
    Typed(value~, datatype~) => "\"\{esc(value)}\"^^<\{datatype.as_str()}>"
  }
}

///|
/// Text of a quad in N-Quads style. `blank` gives the text of each blank node
/// label, so the caller can show the label, a colour or a mapped label.
fn quad_text(q : @rdf.Quad, blank : (String) -> String) -> String {
  let subject = match q.subject() {
    IriSubject(i) => "<\{i.as_str()}>"
    BlankSubject(id) => blank(id.as_str())
  }
  let object = match q.object() {
    IriObject(i) => "<\{i.as_str()}>"
    BlankObject(id) => blank(id.as_str())
    LiteralObject(l) => literal_text(l)
  }
  let graph = match q.graph() {
    DefaultGraph => "@default"
    NamedGraph(i) => "<\{i.as_str()}>"
    BlankGraph(id) => blank(id.as_str())
  }
  "\{subject} <\{q.predicate().as_str()}> \{object} \{graph}"
}

///|
/// Blank node labels of a quad, in the order graph, subject, object.
fn quad_blanks(q : @rdf.Quad) -> Array[String] {
  let out : Array[String] = []
  if q.graph() is BlankGraph(id) {
    out.push(id.as_str())
  }
  if q.subject() is BlankSubject(id) {
    out.push(id.as_str())
  }
  if q.object() is BlankObject(id) {
    out.push(id.as_str())
  }
  out
}

///|
/// The blank node part of one dataset.
priv struct Side {
  ground : Array[@rdf.Quad]
  blank_quads : Array[@rdf.Quad]
  nodes : Array[String]
  // For each node label, the indexes of the blank quads that use it.
  incident : Map[String, Array[Int32]]
  // Text of each blank quad with its own labels, for membership checks.
  keys : Map[String, Bool]
}

///|
fn Side::new(d : @rdf.Dataset) -> Side {
  let ground : Array[@rdf.Quad] = []
  let blank_quads : Array[@rdf.Quad] = []
  let nodes : Array[String] = []
  let incident : Map[String, Array[Int32]] = Map([])
  let keys : Map[String, Bool] = Map([])
  for q in d.quads() {
    let labels = quad_blanks(q)
    if labels.is_empty() {
      ground.push(q)
      continue
    }
    let index = blank_quads.length()
    blank_quads.push(q)
    keys[quad_text(q, l => "_:" + l)] = true
    for l in labels {
      match incident.get(l) {
        None => {
          nodes.push(l)
          incident[l] = [index]
        }
        Some(list) => if list.last() != Some(index) { list.push(index) }
      }
    }
  }
  { ground, blank_quads, nodes, incident, keys, }
}

///|
/// One refinement round for one side. `table` is shared by both sides.
fn refine_round(
  side : Side,
  colours : Map[String, Int32],
  table : Map[String, Int32],
) -> Map[String, Int32] {
  let next : Map[String, Int32] = Map([])
  for n in side.nodes {
    let parts : Array[String] = []
    for qi in side.incident[n] {
      parts.push(
        quad_text(side.blank_quads[qi], l => {
          if l == n {
            "_:self"
          } else {
            "_:c\{colours[l]}"
          }
        }),
      )
    }
    parts.sort()
    let signature = "\{colours[n]}|" + parts.join("\n")
    let id = match table.get(signature) {
      Some(id) => id
      None => {
        let id = table.length()
        table[signature] = id
        id
      }
    }
    next[n] = id
  }
  next
}

///|
fn initial_colours(side : Side) -> Map[String, Int32] {
  let m : Map[String, Int32] = Map([])
  for n in side.nodes {
    m[n] = 0
  }
  m
}

///|
/// Colours of both sides after refinement is stable.
fn refine(a : Side, b : Side) -> (Map[String, Int32], Map[String, Int32]) {
  let mut ca = initial_colours(a)
  let mut cb = initial_colours(b)
  let mut count = 1
  for _ in 0..<(a.nodes.length() + b.nodes.length() + 1) {
    let table : Map[String, Int32] = Map([])
    let na = refine_round(a, ca, table)
    let nb = refine_round(b, cb, table)
    ca = na
    cb = nb
    if table.length() == count {
      break
    }
    count = table.length()
  }
  (ca, cb)
}

///|
/// Result of the comparison: `None` when isomorphic, else a description.
fn compare_datasets(a : @rdf.Dataset, b : @rdf.Dataset) -> String? {
  let sa = Side::new(a)
  let sb = Side::new(b)
  // Ground quads are in canonical order on both sides.
  let ground_a : Map[String, Bool] = Map([])
  let ground_b : Map[String, Bool] = Map([])
  for q in sa.ground {
    ground_a[quad_text(q, l => l)] = true
  }
  for q in sb.ground {
    ground_b[quad_text(q, l => l)] = true
  }
  for q in sa.ground {
    let t = quad_text(q, l => l)
    if !ground_b.contains(t) {
      return Some("quad only in a: \{t}")
    }
  }
  for q in sb.ground {
    let t = quad_text(q, l => l)
    if !ground_a.contains(t) {
      return Some("quad only in b: \{t}")
    }
  }
  if sa.blank_quads.length() != sb.blank_quads.length() {
    let (side, name) = if sa.blank_quads.length() > sb.blank_quads.length() {
      (sa, "a")
    } else {
      (sb, "b")
    }
    return Some(
      "quad only in \{name} (blank quad count differs: \{sa.blank_quads.length()} in a, \{sb.blank_quads.length()} in b), for example: \{quad_text(side.blank_quads[0], l => "_:" + l)}",
    )
  }
  if sa.nodes.length() != sb.nodes.length() {
    let (side, name) = if sa.nodes.length() > sb.nodes.length() {
      (sa, "a")
    } else {
      (sb, "b")
    }
    let node = side.nodes[0]
    let qi = side.incident[node][0]
    return Some(
      "blank node count differs: \{sa.nodes.length()} in a, \{sb.nodes.length()} in b; a quad of \{name} with a blank node that has no counterpart: \{quad_text(side.blank_quads[qi], l => "_:" + l)}",
    )
  }
  if a.length() != b.length() {
    return Some("quad count differs: \{a.length()} in a, \{b.length()} in b")
  }
  if sa.nodes.is_empty() {
    return None
  }
  let (ca, cb) = refine(sa, sb)
  // Colour classes: colour -> (nodes of a, nodes of b).
  let classes : Map[Int32, (Array[String], Array[String])] = Map([])
  for n in sa.nodes {
    let c = ca[n]
    match classes.get(c) {
      None => classes[c] = ([n], [])
      Some((xs, _)) => xs.push(n)
    }
  }
  for n in sb.nodes {
    let c = cb[n]
    match classes.get(c) {
      None => classes[c] = ([], [n])
      Some((_, ys)) => ys.push(n)
    }
  }
  for _, pair in classes {
    if pair.0.length() != pair.1.length() {
      return Some(
        "blank node structure differs: the blank nodes of a and b do not match by their neighbourhood, for example \{first_unbalanced(sa, sb, ca, cb, classes)}",
      )
    }
  }
  match search(sa, sb, ca, classes) {
    None => None
    Some((best, failed)) => Some(describe_failure(sa, best, failed))
  }
}

///|
/// Names one quad that uses a blank node of a colour class with different
/// sizes on the two sides.
fn first_unbalanced(
  a : Side,
  b : Side,
  ca : Map[String, Int32],
  cb : Map[String, Int32],
  classes : Map[Int32, (Array[String], Array[String])],
) -> String {
  for n in a.nodes {
    let (xs, ys) = classes[ca[n]]
    if xs.length() != ys.length() {
      let qi = a.incident[n][0]
      return "quad of a: \{quad_text(a.blank_quads[qi], l => "_:" + l)}"
    }
  }
  for n in b.nodes {
    let (xs, ys) = classes[cb[n]]
    if xs.length() != ys.length() {
      let qi = b.incident[n][0]
      return "quad of b: \{quad_text(b.blank_quads[qi], l => "_:" + l)}"
    }
  }
  "(none)"
}

///|
/// Backtracking search. Gives `None` when a bijection exists, else the best
/// partial mapping that it found.
fn search(
  a : Side,
  b : Side,
  ca : Map[String, Int32],
  classes : Map[Int32, (Array[String], Array[String])],
) -> (Map[String, String], String)? {
  let order = search_order(a, ca, classes)
  let mapping : Map[String, String] = Map([])
  let used : Map[String, Bool] = Map([])
  let best : Array[Map[String, String]] = [Map([])]
  let failed : Array[String] = []
  // Checks the quads of `x` that have all blank nodes mapped.
  fn consistent(x : String) -> Bool {
    for qi in a.incident[x] {
      let q = a.blank_quads[qi]
      let labels = quad_blanks(q)
      if labels.all(l => mapping.contains(l)) {
        let t = quad_text(q, l => "_:" + mapping[l])
        if !b.keys.contains(t) {
          if mapping.length() >= best[0].length() {
            failed.clear()
            failed.push(t)
          }
          return false
        }
      }
    }
    true
  }

  fn go(i : Int32) -> Bool {
    if i == order.length() {
      return true
    }
    if i > best[0].length() {
      best[0] = mapping.copy()
    }
    let x = order[i]
    let candidates = classes[ca[x]].1
    for y in candidates {
      if used.contains(y) {
        continue
      }
      mapping[x] = y
      used[y] = true
      if consistent(x) && go(i + 1) {
        return true
      }
      mapping.remove(x)
      used.remove(y)
    }
    false
  }

  if go(0) {
    None
  } else {
    Some((best[0], if failed.is_empty() { "" } else { failed[0] }))
  }
}

///|
/// Order of the nodes of `a`: start in the smallest colour class, then take
/// nodes next to the chosen nodes first (smallest class first), and start a
/// new region in the smallest class when no such node is left.
fn search_order(
  a : Side,
  ca : Map[String, Int32],
  classes : Map[Int32, (Array[String], Array[String])],
) -> Array[String] {
  let size = (n : String) => classes[ca[n]].0.length()
  let chosen : Map[String, Bool] = Map([])
  let order : Array[String] = []
  while order.length() < a.nodes.length() {
    let mut pick : String? = None
    let mut pick_adjacent = false
    for n in a.nodes {
      if chosen.contains(n) {
        continue
      }
      let mut adjacent = false
      for qi in a.incident[n] {
        for l in quad_blanks(a.blank_quads[qi]) {
          if chosen.contains(l) {
            adjacent = true
          }
        }
      }
      let better = match pick {
        None => true
        Some(p) =>
          if adjacent != pick_adjacent {
            adjacent
          } else {
            size(n) < size(p)
          }
      }
      if better {
        pick = Some(n)
        pick_adjacent = adjacent
      }
    }
    let n = pick.unwrap()
    chosen[n] = true
    order.push(n)
  }
  order
}

///|
/// Describes a failed search. `failed` is the mapped text of a quad of `a`
/// that has no match in `b` when the search tried to extend the best mapping.
fn describe_failure(
  a : Side,
  best : Map[String, String],
  failed : String,
) -> String {
  if !failed.is_empty() {
    return "no blank node mapping exists; after mapping \{best.length()} blank nodes, a quad of a becomes this quad, which b does not have: \{failed}"
  }
  for q in a.blank_quads {
    if !quad_blanks(q).all(l => best.contains(l)) {
      return "no blank node mapping exists; this quad of a has blank nodes that the best mapping found does not cover: \{quad_text(q, l => "_:" + l)}"
    }
  }
  "no blank node mapping exists"
}

///|
/// Whether `a` and `b` are isomorphic RDF datasets.
pub fn isomorphic(a : @rdf.Dataset, b : @rdf.Dataset) -> Bool {
  compare_datasets(a, b) is None
}

///|
/// Text for a failure message, or `None` when the datasets are isomorphic. It
/// names a quad that one side has and the other side lacks. For blank quads it
/// names a quad of `a` that the best blank node mapping found cannot place.
pub fn first_difference(a : @rdf.Dataset, b : @rdf.Dataset) -> String? {
  compare_datasets(a, b)
}
