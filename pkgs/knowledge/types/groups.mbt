// The groups of classes that are ancestors of each other.

///|
/// The strongly connected components of a graph, where `next[i]` has the nodes
/// that node `i` points to. A component comes after each component that it
/// points to, so with edges from a class to its parents the parents come first.
///
/// This is the algorithm of Tarjan with an explicit stack. A chain of classes
/// can be longer than the call stack of a WebAssembly host.
fn components(next : Array[Array[Int32]]) -> Array[Array[Int32]] {
  let n = next.length()
  let unvisited = -1
  let index = Array::make(n, unvisited)
  let low = Array::make(n, 0)
  let on_stack = Array::make(n, false)
  let stack : Array[Int32] = []
  let out : Array[Array[Int32]] = []
  let mut counter = 0
  // One frame: a node and the position of its next edge.
  let frames : Array[(Int32, Int32)] = []
  for start in 0..<n {
    if index[start] != unvisited {
      continue
    }
    frames.push((start, 0))
    while frames.pop() is Some((node, at)) {
      if at == 0 {
        index[node] = counter
        low[node] = counter
        counter += 1
        stack.push(node)
        on_stack[node] = true
      } else {
        // The edge before `at` is complete.
        let child = next[node][at - 1]
        if on_stack[child] && low[child] < low[node] {
          low[node] = low[child]
        }
      }
      let edges = next[node]
      let mut i = at
      let mut descend = false
      while i < edges.length() {
        let child = edges[i]
        if index[child] == unvisited {
          frames.push((node, i + 1))
          frames.push((child, 0))
          descend = true
          break
        }
        if on_stack[child] && index[child] < low[node] {
          low[node] = index[child]
        }
        i += 1
      }
      if descend {
        continue
      }
      if low[node] == index[node] {
        let group : Array[Int32] = []
        while stack.pop() is Some(found) {
          on_stack[found] = false
          group.push(found)
          if found == node {
            break
          }
        }
        out.push(group)
      }
    }
  }
  out
}
