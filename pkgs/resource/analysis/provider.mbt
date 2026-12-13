///|
/// Bound guest output before decoding it.
pub const MAX_REPLY : Int32 = 524288

///|
/// A provider receives one immutable request. The host verifies its answer.
pub(open) trait Provider {
  fn collect(Self, Bytes) -> Bytes raise Problem
}

///|
/// A host can inject an in-process implementation of the collection contract.
pub struct Adapter {
  priv run : (Bytes) -> Bytes raise Problem
}

///|
/// Make a provider from a function.
pub fn Adapter::Adapter(run : (Bytes) -> Bytes raise Problem) -> Adapter {
  { run, }
}

///|
pub impl Provider for Adapter with fn collect(self, request) {
  (self.run)(request)
}

///|
/// Use the same host and limits as document extensions, with a separate
/// export. The operator supplies the expected digest of the module.
pub fn wasm_provider(
  host : &@extension.ExtensionHost,
  bytes : Bytes,
  digest : @extension.Sha256Digest,
) -> Adapter raise Problem {
  let name = @extension.ExtensionName("source-analysis") catch {
    _ => raise Invalid("extension name")
  }
  let export_name = @extension.ExportName(function="analyze", version=1) catch {
    _ => raise Invalid("extension export")
  }
  let guest = @extension.ExtensionModule(name, bytes, digest~)
  guard host.load(guest) is Loaded(port) else {
    raise Invalid("module unavailable or digest mismatch")
  }
  Adapter(request => {
    port.call(export_name, request) catch {
      _ => raise Invalid("analyze_v1 failed or exceeded a host limit")
    }
  })
}

///|
#derive(FromJson)
priv struct UseWire {
  file : Int32
  start : Int32
  end : Int32
}

///|
#derive(FromJson)
priv struct DefinitionWire {
  file : Int32
  name : String
  start : Int32
  body : Int32
  end : Int32
  visible : Bool
  complete : Bool
  uses : Array[UseWire]
}

///|
#derive(FromJson)
priv struct ReplyWire {
  format : Int32
  provider : String
  scope : String
  assessed_files : Array[Int32]?
  definitions : Array[DefinitionWire]
  diagnostic : String?
}

///|
priv struct Use {
  file : Int32
  range : @text.TextRange
}

///|
priv struct Definition {
  file : Int32
  name : String
  range : @text.TextRange
  body_start : Int32
  visible : Bool
  asynchronous : Bool
  complete : Bool
  uses : ReadOnlyArray[Use]
  provider : String
}

///|
priv struct Evidence {
  assessed : ReadOnlyArray[Int32]
  definitions : ReadOnlyArray[Definition]
  diagnostic : String?
}

///|
fn Collection::file(self : Collection, index : Int32) -> Source raise Problem {
  guard index >= 0 && index < self.sources.length() else {
    raise Invalid("unknown source reference")
  }
  self.sources[index]
}

///|
/// The name starts at the first code point of the definition. Each cited
/// use selects that name in the same snapshot or a use of a reference.
fn Collection::validate_reply(
  self : Collection,
  answer : Bytes,
) -> Evidence raise Problem {
  let wire : ReplyWire = decode(answer, MAX_REPLY)
  guard wire.format == 1 &&
    self.provider == Some(wire.provider) &&
    wire.scope == self.scope() else {
    raise Invalid("wrong provider, scope or contract version")
  }
  guard wire.definitions.length() <= 512 else {
    raise Invalid("definition limit")
  }
  let assessed = wire.assessed_files.unwrap_or([])
  for index in assessed {
    ignore(self.file(index))
  }
  let spans : Map[(Int32, Int32), Token] = Map([])
  let calls : Map[(Int32, Int32), Bool] = Map([])
  let declarations : Map[(Int32, Int32), Bool] = Map([])
  for file, source in self.sources {
    if source.language != "scala3" && source.language != "moonbit" {
      continue
    }
    let ts = tokenize(source.document.as_str())
    let keyword = if source.language == "moonbit" { "fn" } else { "def" }
    for i, t in ts {
      spans[(file, t.start)] = t
      if t.value == keyword {
        let (index, asynchronous) = declaration_head(ts, i)
        if ts.get(index) is Some(name) {
          declarations[(file, name.start)] = asynchronous
        }
      }
      if token_at(ts, i + 1) == "(" && !declarations.contains((file, t.start)) {
        calls[(file, t.start)] = true
      }
    }
  }
  let defs = []
  let seen : Map[(Int32, Int32), Bool] = Map([])
  let mut count = 0
  let mut extent = 0
  for d in wire.definitions {
    let file = self.file(d.file)
    let name = label(d.name)
    let range = file.range(d.start, d.end)
    if file.language == "moonbit" || file.language == "scala3" {
      guard spans.get((d.file, d.start)) is Some(token) &&
        token.value == name &&
        !calls.contains((d.file, d.start)) &&
        spans.contains((d.file, d.body)) else {
        raise Invalid("definition does not match a source token")
      }
    }
    extent += range.length()
    guard extent <= MAX_INPUT &&
      !seen.contains((d.file, d.start)) &&
      d.start + name.to_array().length() <= d.body &&
      d.body < d.end &&
      file.content(d.start, d.start + name.to_array().length()) == name else {
      raise Invalid("invalid or duplicate definition")
    }
    seen[(d.file, d.start)] = true
    let uses : Array[Use] = []
    let locations : Map[(Int32, Int32), Bool] = Map([])
    for call in d.uses {
      count += 1
      guard count <= 4096 else { raise Invalid("reference limit") }
      let caller = self.file(call.file)
      let at = caller.range(call.start, call.end)
      if caller.language == "moonbit" || caller.language == "scala3" {
        guard calls.contains((call.file, call.start)) &&
          spans.get((call.file, call.start)) is Some(token) &&
          token.end == call.end else {
          raise Invalid("use does not match a call token")
        }
      }
      guard (caller.side == file.side || file.side == Reference) &&
        !locations.contains((call.file, call.start)) &&
        (call.file, call.start) != (d.file, d.start) &&
        at.length() == name.to_array().length() &&
        caller.content(call.start, call.end) == name &&
        caller.targets.iter().any(t => file.targets.contains(t)) else {
        raise Invalid("invalid use or incompatible snapshot")
      }
      locations[(call.file, call.start)] = true
      uses.push({ file: call.file, range: at, })
    }
    uses.sort_by((a, b) => (a.file, a.range).compare((b.file, b.range)))
    defs.push(Definition::{
      file: d.file,
      name,
      range,
      body_start: d.body,
      visible: d.visible,
      asynchronous: declarations.get((d.file, d.start)).unwrap_or(false),
      complete: d.complete && wire.diagnostic is None,
      uses: ReadOnlyArray::from_array(uses),
      provider: wire.provider,
    })
  }
  let diagnostic = match wire.diagnostic {
    Some(value) => Some(label(value))
    None => None
  }
  {
    definitions: ReadOnlyArray::from_array(defs),
    diagnostic,
    assessed: if diagnostic is None {
      ReadOnlyArray::from_array(assessed)
    } else {
      []
    },
  }
}

///|
fn Source::content(
  self : Source,
  start : Int32,
  end : Int32,
) -> String raise Problem {
  self.document.slice(self.range(start, end)) catch {
    _ => raise Invalid("invalid normalized offsets")
  }
}

///|
/// A failed optional collection never erases independently scanned symbols.
fn Collection::external(self : Collection, provider : &Provider?) -> Evidence {
  let unavailable = reason => Evidence::{
    definitions: [],
    assessed: [],
    diagnostic: Some(reason),
  }
  guard self.provider is Some(_) else {
    return { definitions: [], assessed: [], diagnostic: None, }
  }
  guard provider is Some(adapter) else {
    return unavailable("provider unavailable or permission missing")
  }
  self.validate_reply(adapter.collect(self.request())) catch {
    Invalid(reason) => unavailable(@extension.GuestMessage(reason).as_str())
  }
}
