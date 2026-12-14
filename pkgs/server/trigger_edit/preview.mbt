///|
/// Only a declaration in the selected layer can be replaced. Restricting
/// inherited triggers uses the separate layer merge rules.
#derive(Eq, Debug)
pub(all) enum Edit {
  Create
  Replace(@workflows.TriggerRevision)
}

///|
#derive(Eq, Debug)
pub(all) suberror EditError {
  InvalidPack(@workflows.WorkflowPackError)
  InvalidEncoding
  Conflict
  IneffectiveEdit
  InheritedRestriction
  AmbiguousLayout(Int32)
}

///|
/// A bounded text change. The original bytes remain private to the server.
/// Effective pack resolution and authorization belong to the caller.
pub struct Patch {
  priv original : Bytes
  priv proposed : Bytes
  pack : @workflows.WorkflowPack
  before : @workflows.Trigger?
  after : @workflows.Trigger
  line : Int32
  removed : String
  inserted : String
}

///|
/// Recheck even comments and line endings inside the caller's write lock.
fn Patch::apply(self : Patch, current : Bytes) -> Bytes raise EditError {
  guard current == self.original else { raise Conflict }
  self.proposed
}

///|
fn read_pack(text : String) -> @workflows.WorkflowPack raise EditError {
  @workflows.WorkflowPack::parse(text) catch {
    err => raise InvalidPack(err)
  }
}

///|
fn declaration(
  pack : @workflows.WorkflowPack,
  id : @workflows.TriggerId,
) -> @workflows.TriggerDeclaration? raise EditError {
  match pack {
    Defines(d) => d.triggers.iter().find_first(t => t.rule.id == id)
    Changes(c) => {
      for t in c.triggers {
        match t {
          Declare(d) if d.rule.id == id => return Some(d)
          Restrict(r) if r.id == id => raise InheritedRestriction
          _ => ()
        }
      }
      None
    }
  }
}

///|
priv struct Span {
  from : Int32
  until : Int32
  replacement : String
}

///|
/// Locate the parsed declaration in a block sequence. Refuse flow lists,
/// multiline quoted values that cross the boundary and comments inside
/// the replaced region. Keep neighboring blank and comment lines intact.
fn replace_span(
  lines : Array[String],
  prior : @workflows.TriggerDeclaration,
  rule : @workflows.Trigger,
  eol : String,
) -> Span raise EditError {
  let from = prior.line - 1
  guard from >= 0 && from < lines.length() else {
    raise AmbiguousLayout(prior.line)
  }
  let first = lines[from]
  let entry = first.trim_start(chars=" ")
  guard entry.strip_prefix("- ") is Some(head) else {
    raise AmbiguousLayout(prior.line)
  }
  let indent = first.length() - entry.length()
  let mut until = from + 1
  for i in (from + 1)..<lines.length() {
    let line = lines[i]
    let trimmed = line.trim_start(chars=" ")
    if trimmed.is_empty() || trimmed.has_prefix("#") {
      continue
    }
    if line.length() - trimmed.length() <= indent {
      break
    }
    until = i + 1
  }
  let body = [head.to_owned()]
  for i in from..<until {
    let part = lines[i]
    if part.contains("#") && !(i == from && head == prior.rule.canonical()[:]) {
      raise AmbiguousLayout(i + 1)
    }
    if i > from {
      guard part.has_prefix(" ".repeat(indent + 2)) else {
        raise AmbiguousLayout(i + 1)
      }
      body.push(part[indent + 2:].to_owned())
    }
  }
  let isolated = @workflows.Trigger::parse(body.join("\n")) catch {
    _ => raise AmbiguousLayout(prior.line)
  }
  guard isolated == prior.rule else { raise AmbiguousLayout(prior.line) }
  let tail = if until < lines.length() { eol } else { "" }
  {
    from,
    until,
    replacement: " ".repeat(indent) + "- " + rule.canonical() + tail,
  }
}

///|
fn create_span(
  lines : Array[String],
  rule : @workflows.Trigger,
  eol : String,
) -> Span raise EditError {
  for i, line in lines {
    if !line.has_prefix("triggers:") {
      continue
    }
    let suffix = line["triggers:".length():].trim()
    guard suffix.is_empty() || suffix.has_prefix("#") else {
      raise AmbiguousLayout(i + 1)
    }
    for j in (i + 1)..<lines.length() {
      let entry = lines[j].trim_start(chars=" ")
      if entry.is_empty() || entry.has_prefix("#") {
        continue
      }
      guard entry.has_prefix("- ") else { raise AmbiguousLayout(j + 1) }
      let indent = " ".repeat(lines[j].length() - entry.length())
      return {
        from: i + 1,
        until: i + 1,
        replacement: indent + "- " + rule.canonical() + eol,
      }
    }
    raise AmbiguousLayout(i + 1)
  }
  let newline = lines.last() == Some("")
  let from = if newline { lines.length() - 1 } else { lines.length() }
  let prefix = if newline { "" } else { eol }
  let tail = if newline { eol } else { "" }
  {
    from,
    until: from,
    replacement: prefix + "triggers:" + eol + "  - " + rule.canonical() + tail,
  }
}

///|
/// Build a preview from the actual selected layer. The draft is already a
/// validated rule. Reparse the whole proposed file before returning a diff.
pub fn preview(
  original : Bytes,
  workflow : @workflows.WorkflowName,
  edit : Edit,
  rule : @workflows.Trigger,
) -> Patch raise EditError {
  let text = @utf8.decode(original) catch { _ => raise InvalidEncoding }
  guard @utf8.encode(text) == original else { raise InvalidEncoding }
  let pack = read_pack(text)
  guard pack.name() == workflow else { raise Conflict }
  let selected = declaration(pack, rule.id)
  let normalized = text.replace_all(old="\r\n", new="\n")
  let eol = if text.contains("\r\n") { "\r\n" } else { "\n" }
  guard !normalized.contains("\r") &&
    normalized.replace_all(old="\n", new=eol) == text else {
    raise AmbiguousLayout(1)
  }
  // YAML markers on Windows can count a CRLF twice. Use normalized line
  // numbers only after checking the declaration against the original.
  let prior = if text == normalized {
    selected
  } else {
    let located = declaration(read_pack(normalized), rule.id)
    guard located.map(d => d.rule) == selected.map(d => d.rule) else {
      raise Conflict
    }
    located
  }
  let lines = normalized.split("\n").map(s => s.to_owned()).collect()
  let span = match (edit, prior) {
    (Create, None) => create_span(lines, rule, eol)
    (Replace(revision), Some(d)) if d.rule.revision() == revision =>
      replace_span(lines, d, rule, eol)
    _ => raise Conflict
  }
  let fragment = fn(from : Int32, until : Int32) {
    let buf = StringBuilder()
    for i in from..<until {
      buf.write_string(lines[i])
      if i + 1 < lines.length() {
        buf.write_string(eol)
      }
    }
    buf.to_string()
  }
  let proposed = fragment(0, span.from) +
    span.replacement +
    fragment(span.until, lines.length())
  let result = read_pack(proposed)
  guard result.name() == workflow &&
    declaration(result, rule.id) is Some(saved) &&
    saved.rule == rule else {
    raise AmbiguousLayout(span.from + 1)
  }
  {
    original,
    proposed: @utf8.encode(proposed),
    pack: result,
    before: prior.map(d => d.rule),
    after: rule,
    line: span.from + 1,
    removed: fragment(span.from, span.until),
    inserted: span.replacement,
  }
}
