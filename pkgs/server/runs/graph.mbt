// The parse of `git rev-list --parents --timestamp --stdin` and the pure
// commit graph queries for batched run derivation. This package has no I/O: it
// reads the text that Git prints.

///|
/// The arguments of `git` (with no program name) that print the commit graph
/// for multiple tips and a negated base read from standard input.
pub fn rev_list_arguments() -> Array[String] {
  ["rev-list", "--parents", "--timestamp", "--stdin"]
}

///|
/// Standard input for `git rev-list --stdin` and `git log --stdin`: each
/// distinct tip revision followed by the negated base revision (`^<base>`).
pub fn rev_list_stdin(
  base : @app.RevisionId,
  tips : ArrayView[@app.RevisionId],
) -> String {
  let seen : Map[@app.RevisionId, Unit] = Map([])
  let buf = StringBuilder()
  for tip in tips {
    if !seen.contains(tip) {
      seen[tip] = ()
      buf.write_string(tip.to_string())
      buf.write_char('\n')
    }
  }
  buf.write_char('^')
  buf.write_string(base.to_string())
  buf.write_char('\n')
  buf.to_string()
}

///|
/// Raised when the output of `git rev-list --parents --timestamp` cannot be
/// parsed.
#derive(Eq, Debug)
pub(all) suberror RevListError {
  /// A line that is not `<unix_seconds> <commit_id> [<parent_id> ...]`.
  BadRevListLine(String)
}

///|
/// One commit in the graph of commits after the base.
priv struct CommitNode {
  committed_at : Int64
  /// Distinct parents of the commit, in the order Git printed them.
  parents : ReadOnlyArray[@app.RevisionId]
  /// True when the commit has two or more parents (including duplicate parents).
  is_merge : Bool
}

///|
/// The immutable commit graph of commits reachable from candidate branch tips
/// and not reachable from the base.
pub struct CommitGraph {
  priv nodes : Map[@app.RevisionId, CommitNode]
}

///|
/// Parses a signed Unix timestamp in seconds (1 to 12 digits, optional leading
/// `-` for commits before 1970).
fn signed_seconds_of(text : StringView) -> Int64? {
  let (negative, digits) = if text.strip_prefix("-") is Some(rest) {
    (true, rest)
  } else {
    (false, text)
  }
  guard !digits.is_empty() &&
    digits.length() <= 12 &&
    digits.iter().all(c => c is ('0'..<='9')) else {
    return None
  }
  let magnitude = digits
    .iter()
    .fold(init=0L, (sum, c) => sum * 10L + (c.to_int() - '0').to_int64())
  Some(if negative { -magnitude } else { magnitude })
}

///|
/// Parses the output of `git rev-list --parents --timestamp --stdin`. Each
/// non-empty line has the form `<unix_seconds> <commit_id> [<parent_id> ...]`.
pub fn parse_rev_list(text : String) -> CommitGraph raise RevListError {
  let nodes : Map[@app.RevisionId, CommitNode] = Map([])
  for raw in text.split("\n") {
    let line = if raw.has_suffix("\r") { raw[:raw.length() - 1] } else { raw }
    if line.is_empty() {
      continue
    }
    let parts = line.split(" ").collect()
    guard parts.length() >= 2 && signed_seconds_of(parts[0]) is Some(seconds) else {
      raise BadRevListLine(line.to_owned())
    }
    let id = @app.RevisionId::RevisionId(parts[1].to_owned()) catch {
      _ => raise BadRevListLine(line.to_owned())
    }
    let parent_count = parts.length() - 2
    let parents : Array[@app.RevisionId] = []
    let seen_parents : Map[@app.RevisionId, Unit] = Map([])
    for i in 2..<parts.length() {
      let parent = @app.RevisionId::RevisionId(parts[i].to_owned()) catch {
        _ => raise BadRevListLine(line.to_owned())
      }
      if !seen_parents.contains(parent) {
        seen_parents[parent] = ()
        parents.push(parent)
      }
    }
    nodes[id] = {
      committed_at: seconds,
      parents: ReadOnlyArray::from_array(parents),
      is_merge: parent_count >= 2,
    }
  }
  { nodes, }
}

///|
/// True when `tip` is in the graph (not merged into the base) and shares at
/// least one ancestor with the base (i.e., `git merge-base base tip` succeeds).
/// A branch whose entire reachable history stays inside the graph has no
/// parent in the base's ancestry and is therefore an orphan.
pub fn CommitGraph::has_merge_base(
  self : CommitGraph,
  tip : @app.RevisionId,
) -> Bool {
  guard self.nodes.contains(tip) else { return false }
  let visited : Map[@app.RevisionId, Unit] = Map([])
  let stack : Array[@app.RevisionId] = [tip]
  visited[tip] = ()
  while stack.pop() is Some(id) {
    guard self.nodes.get(id) is Some(node) else { continue }
    for parent in node.parents {
      if !self.nodes.contains(parent) {
        return true
      }
      if !visited.contains(parent) {
        visited[parent] = ()
        stack.push(parent)
      }
    }
  }
  false
}

///|
/// True when `a` comes before `b` in per-branch Git `--date-order`: higher
/// committer timestamp first, breaking equal-timestamp ties by earlier
/// branch-local ready-queue insertion order (matching Git's `prio_queue`
/// `insertion_ctr`, independent of any other branches in the batched graph).
fn comes_before(
  a : CommitNode,
  a_seq : Int32,
  b : CommitNode,
  b_seq : Int32,
) -> Bool {
  if a.committed_at != b.committed_at {
    a.committed_at > b.committed_at
  } else {
    a_seq < b_seq
  }
}

///|
/// The non-merge commits reachable from `tip` and not in the base, ordered in
/// exact per-branch Git `--date-order` (topological order with highest
/// committer timestamp first among ready commits, and branch-local parent-order
/// tie breaking). Returns an empty array when `tip` is not in the graph or all
/// commits after the base are merge commits.
pub fn CommitGraph::non_merge_commits_in_date_order(
  self : CommitGraph,
  tip : @app.RevisionId,
) -> Array[@app.RevisionId] {
  guard self.nodes.contains(tip) else { return [] }
  // 1. Collect all commits reachable from `tip` within this graph.
  let reachable : Map[@app.RevisionId, CommitNode] = Map([])
  let stack : Array[@app.RevisionId] = [tip]
  while stack.pop() is Some(id) {
    if reachable.contains(id) {
      continue
    }
    guard self.nodes.get(id) is Some(node) else { continue }
    reachable[id] = node
    for parent in node.parents {
      if self.nodes.contains(parent) && !reachable.contains(parent) {
        stack.push(parent)
      }
    }
  }
  // 2. Compute in-degrees within the induced subgraph (edges: child -> parent).
  let in_degree : Map[@app.RevisionId, Int32] = Map([])
  for id, _ in reachable {
    in_degree[id] = 0
  }
  for _, node in reachable {
    for parent in node.parents {
      if in_degree.get(parent) is Some(deg) {
        in_degree[parent] = deg + 1
      }
    }
  }
  // 3. Kahn's topological sort prioritizing highest committer timestamp,
  //    breaking ties by branch-local ready-queue insertion sequence.
  let ready : Array[(@app.RevisionId, CommitNode, Int32)] = []
  let mut next_seq = 0
  if in_degree.get(tip) is Some(0) {
    if reachable.get(tip) is Some(tip_node) {
      ready.push((tip, tip_node, next_seq))
      next_seq += 1
    }
  }
  let result : Array[@app.RevisionId] = []
  while !ready.is_empty() {
    let mut best_idx = 0
    for i in 1..<ready.length() {
      if comes_before(
          ready[i].1,
          ready[i].2,
          ready[best_idx].1,
          ready[best_idx].2,
        ) {
        best_idx = i
      }
    }
    let (id, node, _) = ready.remove(best_idx)
    if !node.is_merge {
      result.push(id)
    }
    for parent in node.parents {
      if in_degree.get(parent) is Some(deg) {
        let next_deg = deg - 1
        in_degree[parent] = next_deg
        if next_deg == 0 {
          if reachable.get(parent) is Some(parent_node) {
            ready.push((parent, parent_node, next_seq))
            next_seq += 1
          }
        }
      }
    }
  }
  result
}
