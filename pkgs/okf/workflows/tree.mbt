///|
/// A YAML node with the line where it starts (1-based). The pack parser reads
/// this tree, so that each error can name its line.
priv enum Node {
  /// A scalar: its text, whether it was plain (not quoted), its optional
  /// explicit YAML tag, and its 1-based start line.
  Scalar(String, Bool, @yaml.Tag?, Int32)
  Seq(Array[Node], Int32)
  /// The entries in file order: the key, the line of the key and the value.
  Mapping(Array[(String, Int32, Node)], Int32)
}

///|
fn Node::line(self : Node) -> Int32 {
  match self {
    Scalar(_, _, _, line) | Seq(_, line) | Mapping(_, line) => line
  }
}

///|
/// The first key, in the order of the text, that one mapping of the tree has
/// two times: the key and the line of its second place. A reader of YAML uses
/// the first or the last value of such a key, so a pack with one is refused.
fn Node::duplicate_key(self : Node) -> (String, Int32)? {
  match self {
    Scalar(_, _, _, _) => None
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
            Scalar(text, _, _, line) => frame.key = Some((text, line))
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
    Scalar(value~, style~, tag~, ..) =>
      self.push_node(Scalar(value, style is Plain, tag, line), mark)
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
    DocumentStart =>
      if self.root is Some(_) {
        raise @yaml.YamlError(
          mark~,
          info="a workflow pack has one YAML document",
        )
      }
    StreamStart | StreamEnd | DocumentEnd => ()
  }
}

///|
/// The tree of a YAML text, or `None` for an empty text.
fn parse_tree(text : String) -> Node? raise @yaml.YamlError {
  let builder : TreeBuilder = { stack: [], root: None, }
  let parser = @yaml.Parser::Parser(text[:])
  parser.keep_tags(true)
  parser.load(builder, true)
  builder.root
}

///|
fn hex_digit(n : Int32) -> Char {
  if n < 10 {
    Int32::unsafe_to_char('0'.to_int() + n)
  } else {
    Int32::unsafe_to_char('a'.to_int() + (n - 10))
  }
}

///|
/// Escapes a scalar as a double-quoted YAML string so any text (including
/// multi-line Rego rules, control characters, and glob characters) round-trips
/// cleanly through YAML.
fn yaml_quote_string(text : String) -> String {
  let out = StringBuilder()
  out.write_char('"')
  for c in text {
    let code = c.to_int()
    match c {
      '"' => out.write_string("\\\"")
      '\\' => out.write_string("\\\\")
      '\n' => out.write_string("\\n")
      '\r' => out.write_string("\\r")
      '\t' => out.write_string("\\t")
      _ if code < 0x20 || code == 0x7F => {
        out.write_string("\\u00")
        out.write_char(hex_digit((code >> 4) & 0xF))
        out.write_char(hex_digit(code & 0xF))
      }
      _ => out.write_char(c)
    }
  }
  out.write_char('"')
  out.to_string()
}

///|
/// True when a plain YAML scalar represents YAML 1.2 null (`~`, `null`, or an
/// empty plain scalar such as `default:`).
fn is_plain_yaml_null(text : String) -> Bool {
  text.is_empty() ||
  text == "~" ||
  text == "null" ||
  text == "Null" ||
  text == "NULL"
}

///|
/// True when `text` is a simple plain YAML scalar that needs no quotes.
fn is_safe_plain_yaml(text : String) -> Bool {
  if text.is_empty() {
    return false
  }
  let chars = text.to_array()
  let first = chars[0]
  let last = chars[chars.length() - 1]
  if first == ' ' ||
    last == ' ' ||
    first == '-' ||
    first == '?' ||
    first == ':' ||
    first == ',' ||
    first == '[' ||
    first == ']' ||
    first == '{' ||
    first == '}' ||
    first == '#' ||
    first == '&' ||
    first == '*' ||
    first == '!' ||
    first == '|' ||
    first == '>' ||
    first == '\'' ||
    first == '"' ||
    first == '%' ||
    first == '@' ||
    first == '`' {
    return false
  }
  for c in chars {
    let code = c.to_int()
    if code < 0x20 ||
      code == 0x7F ||
      c == ':' ||
      c == '#' ||
      c == '[' ||
      c == ']' ||
      c == '{' ||
      c == '}' ||
      c == ',' ||
      c == '"' ||
      c == '\'' ||
      c == '\\' {
      return false
    }
  }
  true
}

///|
fn write_yaml_scalar(
  text : String,
  plain : Bool,
  tag : @yaml.Tag?,
  out : StringBuilder,
) -> Unit {
  match tag {
    Some(t) if t.handle == "tag:yaml.org,2002:" || t.handle == "!!" =>
      match t.suffix {
        "str" => out.write_string(yaml_quote_string(text))
        "null" => out.write_string("null")
        suffix => {
          out.write_string("!!\{suffix} ")
          if plain && is_safe_plain_yaml(text) {
            out.write_string(text)
          } else {
            out.write_string(yaml_quote_string(text))
          }
        }
      }
    Some(t) => {
      out.write_string("\{t.handle}\{t.suffix} ")
      if plain && is_safe_plain_yaml(text) {
        out.write_string(text)
      } else {
        out.write_string(yaml_quote_string(text))
      }
    }
    None =>
      if plain && is_plain_yaml_null(text) {
        out.write_string("null")
      } else if plain && is_safe_plain_yaml(text) {
        out.write_string(text)
      } else {
        out.write_string(yaml_quote_string(text))
      }
  }
}

///|
fn write_yaml_node(node : Node, indent : Int32, out : StringBuilder) -> Unit {
  let pad = " ".repeat(indent)
  match node {
    Scalar(text, plain, tag, _) => write_yaml_scalar(text, plain, tag, out)
    Seq(items, _) =>
      if items.is_empty() {
        out.write_string("[]")
      } else {
        for i, item in items {
          if i > 0 {
            out.write_char('\n')
            out.write_string(pad)
          }
          match item {
            Scalar(_, _, _, _) => {
              out.write_string("- ")
              write_yaml_node(item, indent + 2, out)
            }
            Seq(inner, _) if inner.is_empty() => out.write_string("- []")
            Mapping(inner, _) if inner.is_empty() => out.write_string("- {}")
            _ => {
              out.write_string("-\n")
              out.write_string(" ".repeat(indent + 2))
              write_yaml_node(item, indent + 2, out)
            }
          }
        }
      }
    Mapping(entries, _) =>
      if entries.is_empty() {
        out.write_string("{}")
      } else {
        for i, entry in entries {
          if i > 0 {
            out.write_char('\n')
            out.write_string(pad)
          }
          let (key, _, value) = entry
          if is_safe_plain_yaml(key) {
            out.write_string(key)
          } else {
            out.write_string(yaml_quote_string(key))
          }
          match value {
            Scalar(_, _, _, _) => {
              out.write_string(": ")
              write_yaml_node(value, indent + 2, out)
            }
            Seq(inner, _) if inner.is_empty() => out.write_string(": []")
            Mapping(inner, _) if inner.is_empty() => out.write_string(": {}")
            _ => {
              out.write_string(":\n")
              out.write_string(" ".repeat(indent + 2))
              write_yaml_node(value, indent + 2, out)
            }
          }
        }
      }
  }
}

///|
/// Formats a parsed YAML node back into canonical YAML text.
fn node_to_yaml(node : Node) -> String {
  let out = StringBuilder()
  write_yaml_node(node, 0, out)
  out.to_string()
}
