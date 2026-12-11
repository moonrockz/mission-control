///|
/// A YAML node with the line where it starts (1-based). The pack parser reads
/// this tree, so that each error can name its line.
priv enum Node {
  /// A scalar: its text, and true when it is plain (not quoted).
  Scalar(String, Bool, Int32)
  Seq(Array[Node], Int32)
  /// The entries in file order: the key, the line of the key and the value.
  Mapping(Array[(String, Int32, Node)], Int32)
}

///|
fn Node::line(self : Node) -> Int32 {
  match self {
    Scalar(_, _, line) | Seq(_, line) | Mapping(_, line) => line
  }
}

///|
/// The first key, in the order of the text, that one mapping of the tree has
/// two times: the key and the line of its second place. A reader of YAML uses
/// the first or the last value of such a key, so a pack with one is refused.
fn Node::duplicate_key(self : Node) -> (String, Int32)? {
  match self {
    Scalar(_, _, _) => None
    Seq(items, _) => {
      for item in items {
        if item.duplicate_key() is Some(found) {
          return Some(found)
        }
      }
      None
    }
    Mapping(entries, _) => {
      let seen : Set[String] = Set([])
      for entry in entries {
        let (key, line, value) = entry
        if seen.contains(key) {
          return Some((key, line))
        }
        seen.insert(key)
        if value.duplicate_key() is Some(found) {
          return Some(found)
        }
      }
      None
    }
  }
}

///|
priv struct MapFrame {
  entries : Array[(String, Int32, Node)]
  line : Int32
  mut key : (String, Int32)?
}

///|
priv enum Frame {
  SeqFrame(Array[Node], Int32)
  MapFrame(MapFrame)
}

///|
/// Builds a `Node` tree from the marked events of the YAML parser.
priv struct TreeBuilder {
  stack : Array[Frame]
  mut root : Node?
}

///|
fn TreeBuilder::push_node(
  self : TreeBuilder,
  node : Node,
  mark : @yaml.Marker,
) -> Unit raise @yaml.YamlError {
  match self.stack.last() {
    None =>
      if self.root is None {
        self.root = Some(node)
      } else {
        raise @yaml.YamlError(
          mark~,
          info="a workflow pack has one YAML document",
        )
      }
    Some(SeqFrame(items, _)) => items.push(node)
    Some(MapFrame(frame)) =>
      match frame.key {
        None =>
          match node {
            Scalar(text, _, line) => frame.key = Some((text, line))
            _ => raise @yaml.YamlError(mark~, info="a key must be a text")
          }
        Some((key, line)) => {
          frame.entries.push((key, line, node))
          frame.key = None
        }
      }
  }
}

///|
/// Maximum YAML collection nesting depth permitted for a workflow pack.
let max_yaml_nesting_depth : Int32 = 16

///|
impl @yaml.MarkedEventReceiver for TreeBuilder with fn on_event(
  self,
  event,
  mark,
) {
  // The parser counts lines from 1.
  let line = mark.line
  match event {
    Scalar(value~, style~, ..) =>
      self.push_node(Scalar(value, style is Plain, line), mark)
    SequenceStart(..) => {
      if self.stack.length() >= max_yaml_nesting_depth {
        raise @yaml.YamlError(
          mark~,
          info="YAML nesting depth exceeds limit of \{max_yaml_nesting_depth}",
        )
      }
      self.stack.push(SeqFrame([], line))
    }
    MappingStart(..) => {
      if self.stack.length() >= max_yaml_nesting_depth {
        raise @yaml.YamlError(
          mark~,
          info="YAML nesting depth exceeds limit of \{max_yaml_nesting_depth}",
        )
      }
      self.stack.push(MapFrame({ entries: [], line, key: None, }))
    }
    SequenceEnd =>
      match self.stack.pop() {
        Some(SeqFrame(items, start)) => self.push_node(Seq(items, start), mark)
        _ => raise @yaml.YamlError(mark~, info="unbalanced sequence")
      }
    MappingEnd =>
      match self.stack.pop() {
        Some(MapFrame(frame)) =>
          self.push_node(Mapping(frame.entries, frame.line), mark)
        _ => raise @yaml.YamlError(mark~, info="unbalanced mapping")
      }
    Alias(..) =>
      raise @yaml.YamlError(
        mark~,
        info="a workflow pack cannot use YAML aliases",
      )
    StreamStart | StreamEnd | DocumentStart | DocumentEnd => ()
  }
}

///|
/// The tree of a YAML text, or `None` for an empty text.
fn parse_tree(text : String) -> Node? raise @yaml.YamlError {
  let builder : TreeBuilder = { stack: [], root: None, }
  @yaml.Parser::Parser(text[:]).load(builder, false)
  builder.root
}
