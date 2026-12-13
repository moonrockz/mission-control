///|
priv struct Implementation {
  source : Source
  definition : Definition
  signature : String
  key : String
  extent : Int32
  tag : String?
}

///|
priv struct Inventory {
  symbols : Array[Implementation]
  gaps : Array[Json]
  diagnostic : String?
}

///|
fn token_at(ts : Array[Token], i : Int32) -> String {
  if i >= 0 && i < ts.length() {
    ts[i].value
  } else {
    ""
  }
}

///|
/// Locate the name and async modifier from the declaration keyword.
/// A qualified invocation has no declaration keyword.
fn declaration_head(ts : Array[Token], at : Int32) -> (Int32, Bool) {
  let mut name = at + 1
  while token_at(ts, name + 1) == ":" && token_at(ts, name + 2) == ":" {
    name += 3
  }
  (name, ts[at].value == "fn" && token_at(ts, at - 1) == "async")
}

///|
/// Read a named function. Do not guess the boundary of a signature we
/// cannot parse. Skip anonymous MoonBit functions inside a definition.
fn declaration(
  file : Int32,
  source : Source,
  ts : Array[Token],
  at : Int32,
) -> (Definition, Int32) raise Problem {
  let scala = source.language == "scala3"
  let size = ts.length()
  let (name, asynchronous) = declaration_head(ts, at)
  guard name < size &&
    word(ts[name].value.to_array()[0]) &&
    ts[name].value.length() <= 256 else {
    raise Invalid("unsupported declaration")
  }
  let mut cursor = name + 1
  let mut depth = 0
  while cursor < size {
    let token = ts[cursor].value
    if depth == 0 &&
      (
        (scala && token == "=" && token_at(ts, cursor + 1) != ">") ||
        (!scala && token == "{")
      ) {
      break
    }
    if token == "(" || token == "[" {
      depth += 1
    }
    if token == ")" || token == "]" {
      depth -= 1
    }
    guard depth >= 0 &&
      token != "}" &&
      token != "def" &&
      token != "fn" &&
      cursor - name <= 1024 else {
      raise Invalid("unsupported signature")
    }
    cursor += 1
  }
  if scala {
    cursor += 1
  }
  guard cursor < size else { raise Invalid("missing body") }
  let body = cursor
  if ts[body].value == "{" {
    depth = 1
    cursor += 1
    while cursor < size && depth > 0 {
      match ts[cursor].value {
        "{" => depth += 1
        "}" => depth -= 1
        _ => ()
      }
      cursor += 1
    }
    guard depth == 0 else { raise Invalid("unclosed body") }
  } else {
    // Scala 3 expression or indented block. Stop at the next peer.
    let mut first = at
    while first > 0 && ts[first - 1].row == ts[at].row {
      first -= 1
    }
    while cursor < size {
      if ts[cursor].value == ";" ||
        ts[cursor].value == "}" ||
        (ts[cursor].row > ts[at].row && ts[cursor].column <= ts[first].column) {
        break
      }
      cursor += 1
    }
    guard cursor > body else { raise Invalid("empty expression") }
  }
  let visible = if scala {
    let mut public = true
    let mut j = at - 1
    while j >= 0 && ts[j].row == ts[at].row {
      if ts[j].value == "private" || ts[j].value == "protected" {
        public = false
      }
      j -= 1
    }
    public
  } else {
    let modifier = if asynchronous { at - 2 } else { at - 1 }
    token_at(ts, modifier) == "pub"
  }
  let range = source.range(ts[name].start, ts[cursor - 1].end)
  (
    {
      file,
      name: ts[name].value,
      range,
      body_start: ts[body].start,
      visible,
      asynchronous,
      complete: false,
      uses: [],
      provider: source.language + "/lexical@1",
    },
    cursor,
  )
}

///|
fn scan(file : Int32, source : Source) -> Array[Definition] raise Problem {
  let keyword = match source.language {
    "moonbit" => "fn"
    "scala3" => "def"
    _ => raise Invalid("unsupported language")
  }
  let ts = tokenize(source.document.as_str())
  let defs : Array[Definition] = []
  let names : Map[Int32, Bool] = Map([])
  let mut i = 0
  while i < ts.length() {
    if ts[i].value == keyword {
      let (d, next) = declaration(file, source, ts, i)
      defs.push(d)
      names[d.range.start()] = true
      i = next
    } else {
      i += 1
    }
  }
  guard !defs.is_empty() || ts.is_empty() else {
    raise Invalid("no supported definitions")
  }
  let calls : Map[String, Array[Use]] = Map([])
  for index, t in ts {
    if token_at(ts, index + 1) == "(" &&
      !names.contains(t.start) &&
      token_at(ts, index - 1) != "." &&
      token_at(ts, index - 1) != ":" {
      let uses = calls.get_or_init(t.value, () => [])
      uses.push({ file, range: source.range(t.start, t.end), })
    }
  }
  let mut count = 0
  for index, d in defs {
    let uses = calls.get(d.name).unwrap_or([])
    count += uses.length()
    guard count <= 4096 && defs.length() <= 512 else {
      raise Invalid("observation limit")
    }
    defs[index] = { ..d, uses: ReadOnlyArray::from_array(uses), }
  }
  defs
}

///|
fn implementation(
  source : Source,
  d : Definition,
) -> Implementation raise Problem {
  let scala = source.language == "scala3"
  let name_end = d.range.start() + d.name.to_array().length()
  let signature = if name_end < d.body_start {
    let key = token_key(source.content(name_end, d.body_start), scala~).0
    if d.asynchronous {
      "async:" + key
    } else {
      key
    }
  } else {
    ""
  }
  let (key, extent) = token_key(
    source.content(d.body_start, d.range.end()),
    scala~,
  )
  guard extent > 0 else { raise Invalid("empty implementation") }
  { source, definition: d, signature, key, extent, tag: (source.tag)(d.name), }
}

///|
fn Collection::index(
  self : Collection,
  provider : &Provider?,
) -> Inventory raise Problem {
  let evidence = self.external(provider)
  self.merge_evidence(evidence) catch {
    Invalid(reason) =>
      self.merge_evidence({
        definitions: [],
        assessed: [],
        diagnostic: Some(reason),
      })
  }
}

///|
/// Validate the combined inventory before exposing any provider facts. A bad
/// range or an exhausted budget invalidates the whole external contribution.
fn Collection::merge_evidence(
  self : Collection,
  evidence : Evidence,
) -> Inventory raise Problem {
  let symbols : Array[Implementation] = []
  let gaps : Array[Json] = []
  let mut uses = 0
  for file, source in self.sources {
    let defs : Map[Int32, Definition] = Map([])
    let mut gap = None
    try {
      for d in scan(file, source) {
        defs[d.range.start()] = d
      }
    } catch {
      Invalid(reason) => gap = Some(reason)
    }
    for d in evidence.definitions {
      if d.file != file {
        continue
      }
      if defs.get(d.range.start()) is Some(local_def) {
        guard local_def.name == d.name &&
          local_def.range == d.range &&
          local_def.body_start == d.body_start &&
          (local_def.visible || !d.visible) else {
          raise Invalid("provider conflicts with scanned definition")
        }
      } else if gap is None {
        raise Invalid("provider cites an unknown symbol")
      }
      defs[d.range.start()] = d
    }
    if gap is Some(reason) && !evidence.assessed.contains(file) {
      gaps.push({ "file": file, "reason": reason })
    }
    let starts = defs.keys().to_array()
    starts.sort()
    for start in starts {
      let d = defs[start]
      uses += d.uses.length()
      guard symbols.length() < 512 && uses <= 4096 else {
        raise Invalid("collection observation limit")
      }
      symbols.push(implementation(source, d))
    }
  }
  { symbols, gaps, diagnostic: evidence.diagnostic, }
}
