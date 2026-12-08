// JSON-LD 1.1 context processing (JSON-LD 1.1 Processing Algorithms and API,
// section 4.1 Context Processing, section 4.2 Create Term Definition and
// section 5.2 IRI Expansion). The processing mode is always `json-ld-1.1`.

///|
/// The keywords of JSON-LD 1.1.
let jsonld_keywords : Array[String] = [
  "@base", "@container", "@context", "@direction", "@graph", "@id", "@import", "@included",
  "@index", "@json", "@language", "@list", "@nest", "@none", "@prefix", "@propagate",
  "@protected", "@reverse", "@set", "@type", "@value", "@version", "@vocab",
]

///|
fn is_jsonld_keyword(text : String) -> Bool {
  jsonld_keywords.contains(text)
}

///|
/// Returns `true` when the text has the form of a keyword: `@` and one or
/// more ASCII letters.
fn has_keyword_form(text : String) -> Bool {
  if text.length() < 2 || !text.has_prefix("@") {
    return false
  }
  for ch in text[1:] {
    if !is_ascii_letter(ch) {
      return false
    }
  }
  true
}

///|
/// Returns `true` when the text is an absolute IRI with no white space.
fn has_iri_form(text : String) -> Bool {
  is_absolute_iri(text) &&
  !text.iter().any(ch => ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r')
}

///|
fn is_blank_node_text(text : String) -> Bool {
  text.has_prefix("_:")
}

///|
/// Returns `true` when an IRI ends with a gen-delim character of RFC 3986.
fn ends_with_gen_delim(text : String) -> Bool {
  match text.rev_iter().next() {
    Some(':' | '/' | '?' | '#' | '[' | ']' | '@') => true
    _ => false
  }
}

///|
/// One term definition of an active context. In `language` and `direction`,
/// `Some(None)` is an explicit null mapping and `None` is no mapping.
priv struct TermDef {
  /// The IRI mapping. `None` is the null mapping of `"@id": null`.
  iri : String?
  prefix : Bool
  is_protected : Bool
  reverse : Bool
  base_url : String?
  /// The scoped context. `Some(JNull)` is a scoped null context.
  context : JVal?
  container : Array[String]
  direction : String??
  index : String?
  language : String??
  nest : String?
  type_mapping : String?
}

///|
fn TermDef::has_container(self : TermDef, keyword : String) -> Bool {
  self.container.contains(keyword)
}

///|
/// Returns `true` when the two definitions are the same, other than the
/// protected flag.
fn TermDef::same_as(self : TermDef, other : TermDef) -> Bool {
  let same_context = match (self.context, other.context) {
    (None, None) => true
    (Some(a), Some(b)) => a.same(b)
    _ => false
  }
  self.iri == other.iri &&
  self.prefix == other.prefix &&
  self.reverse == other.reverse &&
  same_context &&
  sorted_strings(self.container) == sorted_strings(other.container) &&
  self.direction == other.direction &&
  self.index == other.index &&
  self.language == other.language &&
  self.nest == other.nest &&
  self.type_mapping == other.type_mapping
}

///|
/// The term definitions of an active context. The map is persistent, so a
/// copy shares it and a change makes a new map. `protected_count` is the
/// number of protected definitions in `map`, so that the check of a null
/// context does not look at each term.
priv struct TermMap {
  map : @hashmap.HashMap[String, TermDef]
  protected_count : Int32
}

///|
fn TermMap::empty() -> TermMap {
  { map: @hashmap.HashMap::empty(), protected_count: 0, }
}

///|
fn TermMap::get(self : TermMap, term : String) -> TermDef? {
  self.map.get(term)
}

///|
/// Returns `true` when a definition of the map is protected.
fn TermMap::has_protected(self : TermMap) -> Bool {
  self.protected_count > 0
}

///|
/// The number of protected definitions in `definition`: 0 or 1.
fn protected_units(definition : TermDef?) -> Int32 {
  match definition {
    Some({ is_protected: true, .. }) => 1
    _ => 0
  }
}

///|
/// The map with `definition` for `term`, in place of an earlier definition.
fn TermMap::insert(
  self : TermMap,
  term : String,
  definition : TermDef,
) -> TermMap {
  {
    map: self.map.insert(term, definition),
    protected_count: self.protected_count -
    protected_units(self.map.get(term)) +
    protected_units(Some(definition)),
  }
}

///|
/// The map without a definition for `term`.
fn TermMap::remove(self : TermMap, term : String) -> TermMap {
  match self.map.get(term) {
    None => self
    old =>
      {
        map: self.map.remove(term),
        protected_count: self.protected_count - protected_units(old),
      }
  }
}

///|
/// The active context of the JSON-LD algorithms. The algorithms clone it
/// before they change it. The term map is persistent, so a clone shares it:
/// the cost of a clone does not grow with the number of terms.
priv struct ActiveContext {
  mut terms : TermMap
  mut base : String?
  /// `true` after `"@base": null` in the document. A relative reference then
  /// stays relative and the RDF conversion drops it.
  mut base_nulled : Bool
  original_base : String?
  mut vocab : String?
  mut default_language : String?
  mut default_direction : String?
  mut previous : ActiveContext?
}

///|
/// A new active context with no term definitions.
fn ActiveContext::ActiveContext(base : String?) -> ActiveContext {
  {
    terms: TermMap::empty(),
    base,
    base_nulled: false,
    original_base: base,
    vocab: None,
    default_language: None,
    default_direction: None,
    previous: None,
  }
}

///|
fn ActiveContext::clone(self : ActiveContext) -> ActiveContext {
  { ..self, }
}

///|
fn ActiveContext::term(self : ActiveContext, term : String) -> TermDef? {
  self.terms.get(term)
}

///|
/// The state of one run of the JSON-LD reader.
priv struct JsonLdProcessor {
  contexts : ContextDocuments
  /// The `@context` value of each remote document that the run has read.
  loaded : Map[String, JVal]
  /// The line of the value that the algorithms process now.
  mut line : Int32
  /// More than zero while the run processes a remote context. Lines of a
  /// remote document do not replace the line of the reference.
  mut in_remote : Int32
  /// The number of calls of `process_context` that are open now.
  mut context_depth : Int32
  /// The blank node identifier map of the node map generation.
  blank_labels : Map[String, String]
  mut blank_count : Int32
  /// The most units of context work that the run can do.
  budget : Int32
  /// The units of context work that the run did: one for each call of
  /// `process_context` and one for each term definition.
  mut work : Int32
}

///|
/// The default processing budget. A context can apply many times, for
/// example a scoped context for each node, and the check of scoped contexts
/// can double at each remote context. The budget stops such a run with an
/// error in a few seconds.
let max_context_work : Int32 = 1_000_000

///|
fn JsonLdProcessor::JsonLdProcessor(
  contexts : ContextDocuments,
  budget~ : Int32 = max_context_work,
) -> JsonLdProcessor {
  {
    contexts,
    loaded: Map([]),
    line: 1,
    in_remote: 0,
    context_depth: 0,
    blank_labels: Map([]),
    blank_count: 0,
    budget,
    work: 0,
  }
}

///|
/// Counts one unit of context work. More work than the budget gives
/// `processing budget exceeded`.
fn JsonLdProcessor::spend(
  self : JsonLdProcessor,
) -> Unit raise JsonLdParseError {
  self.work += 1
  if self.work > self.budget {
    raise self.error("processing budget exceeded")
  }
}

///|
/// Records `line` as the line of the value in process.
fn JsonLdProcessor::at(self : JsonLdProcessor, line : Int32) -> Unit {
  if self.in_remote == 0 {
    self.line = line
  }
}

///|
/// A processing error with the JSON-LD 1.1 error code `code`.
fn JsonLdProcessor::error(
  self : JsonLdProcessor,
  code : String,
) -> JsonLdParseError {
  Processing(code~, line=self.line)
}

///|
/// The greatest number of nested remote contexts.
let max_remote_contexts : Int32 = 32

///|
/// Resolves a context reference against `base_url`. A relative reference with
/// no base raises `RemoteContext`.
fn resolve_context_url(
  reference : String,
  base_url : String?,
) -> String raise JsonLdParseError {
  if is_absolute_iri(reference) {
    return reference
  }
  match base_url {
    Some(base) => resolve_iri_text(base, reference)
    None => raise RemoteContext(url=reference)
  }
}

///|
/// The top-level object of the remote document at `url`. The document comes
/// only from the context documents of the caller.
fn JsonLdProcessor::load_document(
  self : JsonLdProcessor,
  url : String,
) -> JMap raise JsonLdParseError {
  guard self.contexts.get(url) is Some(text) else { raise RemoteContext(url~) }
  let doc = parse_json_text(text) catch {
    _ => raise self.error("loading remote context failed")
  }
  guard doc is JObj(m) && m.get("@context") is Some(_) else {
    raise self.error("invalid remote context")
  }
  m
}

///|
/// The value of the `@context` entry of the remote document at `url`.
fn JsonLdProcessor::load_context(
  self : JsonLdProcessor,
  url : String,
) -> JVal raise JsonLdParseError {
  match self.loaded.get(url) {
    Some(ctx) => ctx
    None => {
      let m = self.load_document(url)
      let ctx = m.get("@context").unwrap_or(JNull)
      self.loaded[url] = ctx
      ctx
    }
  }
}

///|
/// The inputs of Create Term Definition that stay the same for all terms of
/// one local context.
priv struct TermScope {
  local_ctx : JMap
  defined : Map[String, Bool]
  base_url : String?
  override_protected : Bool
  remote_contexts : Array[String]
  /// The keys that come from an `@import` document and not from the local
  /// context itself.
  imported_keys : @set.Set[String]
}

///|
/// Returns `true` when `term` is a key of the local context that is not
/// defined yet.
fn TermScope::waits_for(self : TermScope, term : String) -> Bool {
  self.local_ctx.contains(term) && self.defined.get(term) != Some(true)
}

///|
/// How `define_term` starts: for the first time, or again after the terms
/// that it uses are defined. `previous` is the definition that the first
/// attempt removed from the active context.
priv enum TermAttempt {
  First
  Resume(previous~ : TermDef?)
}

///|
/// The result of `define_term`. `Waiting` stops the definition because it
/// uses `dependency`, a term of the local context that is not defined yet.
/// The stopped attempt has removed the earlier definition of the term from
/// the active context, and `previous` keeps it for the next attempt.
priv enum TermOutcome {
  Defined
  Waiting(dependency~ : String, previous~ : TermDef?)
}

///|
/// The result of `expand_iri_in_scope`.
priv enum ScopedIri {
  Ready(String?)
  Needs(String)
}

///|
/// Section 4.1.2: updates `active` with `local`. Remote contexts and
/// scoped contexts make nested calls. A nesting deeper than
/// `max_nesting_depth` gives `context overflow`, so that the call stack
/// stays small.
fn JsonLdProcessor::process_context(
  self : JsonLdProcessor,
  active : ActiveContext,
  local_ctx : JVal,
  base_url : String?,
  remote_contexts~ : Array[String] = [],
  override_protected~ : Bool = false,
  propagate~ : Bool = true,
  validate_scoped~ : Bool = true,
) -> ActiveContext raise JsonLdParseError {
  self.spend()
  if self.context_depth >= max_nesting_depth {
    raise self.error("context overflow")
  }
  self.context_depth += 1
  defer {
    self.context_depth -= 1
  }
  let mut result = active.clone()
  let mut propagate = propagate
  if local_ctx is JObj(m) && m.get("@propagate") is Some(p) {
    self.at(m.line_of("@propagate"))
    guard p is JBool(b) else { raise self.error("invalid @propagate value") }
    propagate = b
  }
  if !propagate && result.previous is None {
    result.previous = Some(active)
  }
  let items = match local_ctx {
    JArr(items) => items
    other => [other]
  }
  for item in items {
    match item {
      JNull => {
        if !override_protected && result.terms.has_protected() {
          raise self.error("invalid context nullification")
        }
        let previous = result
        result = ActiveContext(active.original_base)
        if !propagate {
          result.previous = Some(previous)
        }
        continue
      }
      JStr(reference) => {
        let url = resolve_context_url(reference, base_url)
        if !validate_scoped && remote_contexts.contains(url) {
          continue
        }
        if remote_contexts.length() >= max_remote_contexts {
          raise self.error("context overflow")
        }
        let nested_remote = remote_contexts.copy()
        nested_remote.push(url)
        let loaded = self.load_context(url)
        self.in_remote += 1
        errdefer {
          self.in_remote -= 1
        }
        result = self.process_context(
          result,
          loaded,
          Some(url),
          remote_contexts=nested_remote,
          validate_scoped~,
        )
        self.in_remote -= 1
        continue
      }
      JObj(_) => ()
      _ => raise self.error("invalid local context")
    }
    guard item is JObj(original) else { continue }
    let scope = self.prepare_context_terms(
      result,
      original,
      base_url,
      remote_contexts,
      override_protected~,
      validate_scoped~,
    )
    for key in scope.local_ctx.keys() {
      match key {
        "@base"
        | "@direction"
        | "@import"
        | "@language"
        | "@propagate"
        | "@protected"
        | "@version"
        | "@vocab" => ()
        _ => self.define_local_term(result, scope, key)
      }
    }
  }
  result
}

///|
/// Section 4.2.2 defines the terms that a term uses before the term, by
/// recursion. A chain of terms such as `{"a0": "a1", "a1": "a2", ...}` would
/// then use one stack frame for each term. This loop keeps the waiting terms
/// on a stack in the heap instead: a term that uses an undefined term stops,
/// and starts again after that term is defined. The second attempt sees the
/// same context as the recursive algorithm at that point, so the result is
/// the same. A term starts with `First` at most once, and a `Waiting` term
/// names a term that has not started (otherwise the next attempt raises
/// `cyclic IRI mapping`), so the loop ends.
fn JsonLdProcessor::define_local_term(
  self : JsonLdProcessor,
  active : ActiveContext,
  scope : TermScope,
  term : String,
) -> Unit raise JsonLdParseError {
  guard self.create_term(active, scope, term, First)
    is Waiting(dependency~, previous~) else {
    return
  }
  let stack : Array[(String, TermAttempt)] = [
    (term, Resume(previous~)),
    (dependency, First),
  ]
  while stack.pop() is Some((current, attempt)) {
    match self.create_term(active, scope, current, attempt) {
      Defined => ()
      Waiting(dependency~, previous~) => {
        stack.push((current, Resume(previous~)))
        stack.push((dependency, First))
      }
    }
  }
}

///|
/// Splits a compact IRI at its first colon after the first character.
fn split_compact_iri(text : String) -> (String, String)? {
  match text.find(":") {
    Some(colon) if colon > 0 =>
      Some((text[:colon].to_owned(), text[colon + 1:].to_owned()))
    _ => None
  }
}

///|
/// Returns `true` when the term has a colon that is not its first or last
/// character, or has a slash.
fn term_looks_like_iri(term : String) -> Bool {
  if term.contains("/") {
    return true
  }
  let last = term.length() - 1
  for i in 1..<last {
    if term.code_unit_at(i) == ':'.to_int().to_uint16() {
      return true
    }
  }
  false
}

///|
/// The container keywords of a term definition.
let container_keywords : Array[String] = [
  "@graph", "@id", "@index", "@language", "@list", "@set", "@type",
]

///|
/// Section 4.2.2 step 19.1: parses a container mapping.
fn JsonLdProcessor::parse_container(
  self : JsonLdProcessor,
  value : JVal,
) -> Array[String] raise JsonLdParseError {
  let items : Array[String] = []
  match value {
    JStr(text) => items.push(text)
    JArr(values) =>
      for v in values {
        guard v is JStr(text) else {
          raise self.error("invalid container mapping")
        }
        items.push(text)
      }
    _ => raise self.error("invalid container mapping")
  }
  for item in items {
    if !container_keywords.contains(item) {
      raise self.error("invalid container mapping")
    }
  }
  let has_set = items.contains("@set")
  let valid = if items.contains("@list") {
    items.length() == 1
  } else if items.contains("@graph") {
    items
    .iter()
    .all(k => k == "@graph" || k == "@id" || k == "@index" || k == "@set") &&
    !(items.contains("@id") && items.contains("@index"))
  } else {
    items.length() <= (if has_set { 2 } else { 1 })
  }
  if !valid {
    raise self.error("invalid container mapping")
  }
  items
}

///|
/// Section 4.2.2: defines `term` of the local context of `scope` in `active`.
/// For a term from an `@import` document, errors give the line of `@import`.
fn JsonLdProcessor::create_term(
  self : JsonLdProcessor,
  active : ActiveContext,
  scope : TermScope,
  term : String,
  attempt : TermAttempt,
) -> TermOutcome raise JsonLdParseError {
  if scope.imported_keys.contains(term) {
    self.at(scope.local_ctx.line_of(term))
    self.in_remote += 1
    errdefer {
      self.in_remote -= 1
    }
    let outcome = self.define_term(active, scope, term, attempt)
    self.in_remote -= 1
    outcome
  } else {
    self.define_term(active, scope, term, attempt)
  }
}

///|
/// The steps of section 4.2.2 for `create_term`. Where the steps would
/// define a term of the local context first, this function returns
/// `Waiting` (see `define_local_term`).
fn JsonLdProcessor::define_term(
  self : JsonLdProcessor,
  active : ActiveContext,
  scope : TermScope,
  term : String,
  attempt : TermAttempt,
) -> TermOutcome raise JsonLdParseError {
  if attempt is First {
    match scope.defined.get(term) {
      Some(true) => return Defined
      Some(false) => raise self.error("cyclic IRI mapping")
      None => ()
    }
    // One unit for each term definition. A `Resume` attempt continues the
    // same definition, so it is not a new unit.
    self.spend()
  }
  let local_ctx = scope.local_ctx
  self.at(local_ctx.line_of(term))
  if term.is_empty() {
    raise self.error("invalid term definition")
  }
  scope.defined[term] = false
  let raw = local_ctx.get(term).unwrap_or(JNull)
  if term == "@type" {
    let allowed = match raw {
      JObj(m) =>
        m.size() > 0 &&
        m
        .keys()
        .iter()
        .all(k => {
          (k == "@container" && m.get(k) is Some(JStr("@set"))) ||
          k == "@protected"
        })
      _ => false
    }
    if !allowed {
      raise self.error("keyword redefinition")
    }
  } else if is_jsonld_keyword(term) {
    raise self.error("keyword redefinition")
  } else if has_keyword_form(term) {
    scope.defined[term] = true
    return Defined
  }
  let previous = match attempt {
    First => active.terms.get(term)
    Resume(previous~) => previous
  }
  active.terms = active.terms.remove(term)
  let (value, simple) = match raw {
    JNull => (jobj([("@id", JNull)]), false)
    JStr(_) => (jobj([("@id", raw)]), true)
    JObj(_) => (raw, false)
    _ => raise self.error("invalid term definition")
  }
  guard value is JObj(v) else { return Defined }
  let default_protected = local_ctx.get("@protected") is Some(JBool(true))
  let mut is_protected = default_protected
  if v.get("@protected") is Some(p) {
    guard p is JBool(b) else { raise self.error("invalid @protected value") }
    is_protected = b
  }
  let mut type_mapping : String? = None
  if v.get("@type") is Some(t) {
    guard t is JStr(type_text) else { raise self.error("invalid type mapping") }
    let expanded = match self.expand_iri_in_scope(active, type_text, scope) {
      Ready(expanded) => expanded
      Needs(dependency) => return Waiting(dependency~, previous~)
    }
    match expanded {
      Some("@id" | "@json" | "@none" | "@vocab" as kw) =>
        type_mapping = Some(kw)
      Some(iri) if is_absolute_iri(iri) => type_mapping = Some(iri)
      _ => raise self.error("invalid type mapping")
    }
  }
  if v.get("@reverse") is Some(r) {
    if v.contains("@id") || v.contains("@nest") {
      raise self.error("invalid reverse property")
    }
    guard r is JStr(reverse_text) else {
      raise self.error("invalid IRI mapping")
    }
    if has_keyword_form(reverse_text) {
      scope.defined[term] = true
      return Defined
    }
    let iri = match self.expand_iri_in_scope(active, reverse_text, scope) {
      Needs(dependency) => return Waiting(dependency~, previous~)
      Ready(Some(iri)) if is_absolute_iri(iri) || is_blank_node_text(iri) => iri
      Ready(_) => raise self.error("invalid IRI mapping")
    }
    let container : Array[String] = []
    match v.get("@container") {
      None | Some(JNull) => ()
      Some(JStr("@set" | "@index" as c)) => container.push(c)
      _ => raise self.error("invalid reverse property")
    }
    active.terms = active.terms.insert(term, {
      iri: Some(iri),
      prefix: false,
      is_protected,
      reverse: true,
      base_url: None,
      context: None,
      container,
      direction: None,
      index: None,
      language: None,
      nest: None,
      type_mapping,
    })
    scope.defined[term] = true
    return Defined
  }
  let mut iri : String? = None
  let mut prefix = false
  match v.get("@id") {
    Some(id_value) if !(id_value is JStr(s) && s == term) =>
      match id_value {
        JNull => ()
        JStr(id_text) => {
          if !is_jsonld_keyword(id_text) && has_keyword_form(id_text) {
            scope.defined[term] = true
            return Defined
          }
          let expanded = match
            self.expand_iri_in_scope(active, id_text, scope) {
            Ready(expanded) => expanded
            Needs(dependency) => return Waiting(dependency~, previous~)
          }
          match expanded {
            Some(e) if is_jsonld_keyword(e) ||
              is_absolute_iri(e) ||
              is_blank_node_text(e) => {
              if e == "@context" {
                raise self.error("invalid keyword alias")
              }
              iri = Some(e)
            }
            _ => raise self.error("invalid IRI mapping")
          }
          if term_looks_like_iri(term) {
            // The term counts as defined for the expansion of the term
            // itself. A `Resume` attempt does not check this mark, so the
            // term starts again after its prefix is defined.
            scope.defined[term] = true
            let term_iri = match self.expand_iri_in_scope(active, term, scope) {
              Ready(term_iri) => term_iri
              Needs(dependency) => return Waiting(dependency~, previous~)
            }
            if term_iri != iri {
              raise self.error("invalid IRI mapping")
            }
          }
          if !term.contains(":") &&
            !term.contains("/") &&
            simple &&
            iri is Some(i) &&
            (ends_with_gen_delim(i) || is_blank_node_text(i)) {
            prefix = true
          }
        }
        _ => raise self.error("invalid IRI mapping")
      }
    _ =>
      if split_compact_iri(term) is Some((term_prefix, suffix)) {
        if scope.waits_for(term_prefix) {
          return Waiting(dependency=term_prefix, previous~)
        }
        match active.term(term_prefix) {
          Some({ iri: Some(prefix_iri), .. }) => iri = Some(prefix_iri + suffix)
          _ => iri = Some(term)
        }
      } else if term.contains("/") {
        match self.expand_iri(active, term, vocab=true) {
          Some(e) if is_absolute_iri(e) => iri = Some(e)
          _ => raise self.error("invalid IRI mapping")
        }
      } else if term == "@type" {
        iri = Some("@type")
      } else {
        match active.vocab {
          Some(vocab) => iri = Some(vocab + term)
          None => raise self.error("invalid IRI mapping")
        }
      }
  }
  let mut container : Array[String] = []
  if v.get("@container") is Some(c) {
    container = self.parse_container(c)
    if container.contains("@type") {
      match type_mapping {
        None => type_mapping = Some("@id")
        Some("@id" | "@vocab") => ()
        _ => raise self.error("invalid type mapping")
      }
    }
  }
  let mut index : String? = None
  if v.get("@index") is Some(i) {
    if !container.contains("@index") {
      raise self.error("invalid term definition")
    }
    guard i is JStr(index_text) else {
      raise self.error("invalid term definition")
    }
    match self.expand_iri(active, index_text, vocab=true) {
      Some(e) if is_absolute_iri(e) => index = Some(index_text)
      _ => raise self.error("invalid term definition")
    }
  }
  let mut context : JVal? = None
  if v.get("@context") is Some(c) {
    let validated : Result[ActiveContext, JsonLdParseError] = Ok(
      self.process_context(
        active,
        c,
        scope.base_url,
        remote_contexts=scope.remote_contexts.copy(),
        override_protected=true,
        validate_scoped=false,
      ),
    ) catch {
      e => Err(e)
    }
    match validated {
      Err(RemoteContext(_) as e) => raise e
      // The budget is for the whole run, so it stays exceeded.
      Err(_) if self.work > self.budget =>
        raise self.error("processing budget exceeded")
      Err(_) => {
        self.at(local_ctx.line_of(term))
        raise self.error("invalid scoped context")
      }
      Ok(_) => ()
    }
    context = Some(c)
  }
  let mut language : String?? = None
  if v.get("@language") is Some(l) && !v.contains("@type") {
    match l {
      JNull => language = Some(None)
      JStr(text) => language = Some(Some(text))
      _ => raise self.error("invalid language mapping")
    }
  }
  let mut direction : String?? = None
  if v.get("@direction") is Some(d) && !v.contains("@type") {
    match d {
      JNull => direction = Some(None)
      JStr("ltr" | "rtl" as text) => direction = Some(Some(text))
      _ => raise self.error("invalid base direction")
    }
  }
  let mut nest : String? = None
  if v.get("@nest") is Some(n) {
    match n {
      JStr(text) if text == "@nest" || !is_jsonld_keyword(text) =>
        nest = Some(text)
      _ => raise self.error("invalid @nest value")
    }
  }
  if v.get("@prefix") is Some(p) {
    if term.contains(":") || term.contains("/") {
      raise self.error("invalid term definition")
    }
    guard p is JBool(b) else { raise self.error("invalid @prefix value") }
    prefix = b
    if b && iri is Some(i) && is_jsonld_keyword(i) {
      raise self.error("invalid term definition")
    }
  }
  for key in v.keys() {
    match key {
      "@id"
      | "@reverse"
      | "@container"
      | "@context"
      | "@direction"
      | "@index"
      | "@language"
      | "@nest"
      | "@prefix"
      | "@protected"
      | "@type" => ()
      _ => raise self.error("invalid term definition")
    }
  }
  let mut definition : TermDef = {
    iri,
    prefix,
    is_protected,
    reverse: false,
    base_url: scope.base_url,
    context,
    container,
    direction,
    index,
    language,
    nest,
    type_mapping,
  }
  if !scope.override_protected && previous is Some(prev) && prev.is_protected {
    if !definition.same_as(prev) {
      self.at(local_ctx.line_of(term))
      raise self.error("protected term redefinition")
    }
    definition = prev
  }
  active.terms = active.terms.insert(term, definition)
  scope.defined[term] = true
  Defined
}

///|
/// Section 5.2.2 during context processing, with `vocab` set: returns
/// `Needs` with the term of the local context that the expansion of `value`
/// would define first (steps 3 and 6.3), otherwise the result of
/// `expand_iri`.
fn JsonLdProcessor::expand_iri_in_scope(
  self : JsonLdProcessor,
  active : ActiveContext,
  value : String,
  scope : TermScope,
) -> ScopedIri raise JsonLdParseError {
  if !is_jsonld_keyword(value) && !has_keyword_form(value) {
    if scope.waits_for(value) {
      return Needs(value)
    }
    // With `vocab` set, a term gives its own IRI and the prefix is not used.
    if active.term(value) is None &&
      split_compact_iri(value) is Some((prefix, suffix)) &&
      prefix != "_" &&
      !suffix.has_prefix("//") &&
      scope.waits_for(prefix) {
      return Needs(prefix)
    }
  }
  Ready(self.expand_iri(active, value, vocab=true))
}

///|
/// Section 5.2.2: expands `value` to an IRI, a blank node identifier or a
/// keyword. `None` is the null result. During context processing,
/// `expand_iri_in_scope` first finds the terms of the local context that
/// `value` uses.
fn JsonLdProcessor::expand_iri(
  self : JsonLdProcessor,
  active : ActiveContext,
  value : String,
  document_relative~ : Bool = false,
  vocab~ : Bool = false,
) -> String? raise JsonLdParseError {
  if is_jsonld_keyword(value) {
    return Some(value)
  }
  if has_keyword_form(value) {
    return None
  }
  match active.term(value) {
    Some({ iri: Some(iri), .. }) if is_jsonld_keyword(iri) => return Some(iri)
    Some(definition) if vocab => return definition.iri
    _ => ()
  }
  if split_compact_iri(value) is Some((prefix, suffix)) {
    if prefix == "_" || suffix.has_prefix("//") {
      return Some(value)
    }
    match active.term(prefix) {
      Some({ iri: Some(prefix_iri), prefix: true, .. }) =>
        return Some(prefix_iri + suffix)
      _ => ()
    }
    if is_absolute_iri(value) {
      return Some(value)
    }
  }
  if vocab && active.vocab is Some(mapping) {
    return Some(mapping + value)
  }
  if document_relative {
    match active.base {
      Some(base) => return Some(resolve_iri_text(base, value))
      None =>
        if !active.base_nulled {
          raise NoBase(line=self.line, reference=value)
        }
    }
  }
  Some(value)
}

///|
/// Prepare an object context before defining its terms. This helper returns
/// before scoped contexts recurse, so its locals do not occupy each recursive
/// processing frame.
fn JsonLdProcessor::prepare_context_terms(
  self : JsonLdProcessor,
  result : ActiveContext,
  original : JMap,
  base_url : String?,
  remote_contexts : Array[String],
  override_protected~ : Bool,
  validate_scoped~ : Bool,
) -> TermScope raise JsonLdParseError {
  self.at(original.line)
  let mut ctx = original
  let imported_keys : @set.Set[String] = @set.Set([])
  let mut term_remote_contexts = remote_contexts
  if ctx.get("@version") is Some(v) {
    self.at(ctx.line_of("@version"))
    guard v is JNum(n) && n == 1.1 else {
      raise self.error("invalid @version value")
    }
  }
  if ctx.get("@import") is Some(import_value) {
    self.at(ctx.line_of("@import"))
    guard import_value is JStr(import_ref) else {
      raise self.error("invalid @import value")
    }
    let import_url = resolve_context_url(import_ref, base_url)
    if validate_scoped || !remote_contexts.contains(import_url) {
      if remote_contexts.length() >= max_remote_contexts {
        raise self.error("context overflow")
      }
      let import_line = ctx.line_of("@import")
      let doc = self.load_document(import_url)
      guard doc.get("@context") is Some(JObj(import_ctx)) else {
        raise self.error("invalid remote context")
      }
      if import_ctx.contains("@import") {
        raise self.error("invalid context entry")
      }
      let merged = import_ctx.copy()
      for key in import_ctx.keys() {
        merged.lines[key] = import_line
        if !original.contains(key) {
          imported_keys.insert(key)
        }
      }
      for key in ctx.keys() {
        merged.set(key, ctx.get(key).unwrap_or(JNull))
        merged.lines[key] = ctx.line_of(key)
      }
      ctx = merged
      term_remote_contexts = remote_contexts.copy()
      term_remote_contexts.push(import_url)
    }
  }
  if ctx.get("@base") is Some(value) && remote_contexts.is_empty() {
    self.at(ctx.line_of("@base"))
    match value {
      JNull => {
        result.base = None
        result.base_nulled = true
      }
      JStr(text) if is_absolute_iri(text) => {
        result.base = Some(text)
        result.base_nulled = false
      }
      JStr(text) if result.base is Some(current) =>
        result.base = Some(resolve_iri_text(current, text))
      _ => raise self.error("invalid base IRI")
    }
  }
  if ctx.get("@vocab") is Some(value) {
    self.at(ctx.line_of("@vocab"))
    match value {
      JNull => result.vocab = None
      JStr(text) => {
        let expanded = self.expand_iri(
          result,
          text,
          document_relative=true,
          vocab=true,
        )
        match expanded {
          Some(iri) if is_absolute_iri(iri) || is_blank_node_text(iri) =>
            result.vocab = Some(iri)
          _ => raise self.error("invalid vocab mapping")
        }
      }
      _ => raise self.error("invalid vocab mapping")
    }
  }
  if ctx.get("@language") is Some(value) {
    self.at(ctx.line_of("@language"))
    match value {
      JNull => result.default_language = None
      JStr(text) => result.default_language = Some(text)
      _ => raise self.error("invalid default language")
    }
  }
  if ctx.get("@direction") is Some(value) {
    self.at(ctx.line_of("@direction"))
    match value {
      JNull => result.default_direction = None
      JStr("ltr" | "rtl" as text) => result.default_direction = Some(text)
      _ => raise self.error("invalid base direction")
    }
  }
  if ctx.get("@propagate") is Some(value) {
    self.at(ctx.line_of("@propagate"))
    guard value is JBool(_) else {
      raise self.error("invalid @propagate value")
    }
  }
  if ctx.get("@protected") is Some(value) {
    self.at(ctx.line_of("@protected"))
    guard value is JBool(_) else {
      raise self.error("invalid @protected value")
    }
  }
  let scope : TermScope = {
    local_ctx: ctx,
    defined: Map([]),
    base_url,
    override_protected,
    remote_contexts: term_remote_contexts,
    imported_keys,
  }
  scope
}
