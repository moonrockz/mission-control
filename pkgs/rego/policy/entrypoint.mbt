///|
/// The path of a package, a rule or a value below a rule, such as `demo/allow`
/// for `data.demo.allow`.
#derive(Eq, Compare, Hash, Debug)
struct Entrypoint {
  text : String
}

///|
/// Parses a path with parts between `/`. Each part is a key of the `data`
/// document, so it can have each character except `/`.
pub fn Entrypoint::Entrypoint(
  text : String,
) -> Entrypoint raise EntrypointError {
  for part in text.split("/") {
    if part.is_empty() {
      raise EmptyPart(text~)
    }
  }
  { text, }
}

///|
/// The parts of the path below `data`. There is one part or more.
pub fn Entrypoint::path(self : Entrypoint) -> ReadOnlyArray[String] {
  ReadOnlyArray::from_array(
    self.text.split("/").map(part => part.to_owned()).collect(),
  )
}

///|
/// The text with `/` between the parts.
pub fn Entrypoint::to_string(self : Entrypoint) -> String {
  self.text
}

///|
pub impl Show for Entrypoint with fn output(self, logger) {
  logger.write_string(self.text)
}

///|
/// The ID of an entrypoint in one prepared policy. Only a prepared policy makes
/// it.
#derive(Eq, Compare, Hash, Debug)
struct EntrypointId {
  index : Int32
}

///|
/// The number of the entrypoint, from 0.
pub fn EntrypointId::to_int(self : EntrypointId) -> Int32 {
  self.index
}

///|
/// How the rule tree of a policy knows a path.
priv enum Target {
  /// A package, a rule, or a path below a rule.
  Value
  Function
  Missing
}

///|
fn find_target(
  policy : @compile.CompiledPolicy,
  path : ReadOnlyArray[String],
) -> Target {
  for node = policy.root(), i = 0; i < path.length(); {
    let (children, has_dynamic) = match node {
      Package(children~) => (children, false)
      VirtualObject(static_children~, dynamic_clauses~) =>
        (static_children, !dynamic_clauses.is_empty())
      // The rest of the path is a key in the value of the rule.
      Complete(..) | PartialSet(_) => return Value
      Function(..) => return Missing
    }
    match children.iter().find_first(child => child.0 == path[i]) {
      Some((_, next)) => continue next, i + 1
      None => return if has_dynamic { Value } else { Missing }
    }
  } nobreak {
    if node is Function(..) {
      Function
    } else {
      Value
    }
  }
}
