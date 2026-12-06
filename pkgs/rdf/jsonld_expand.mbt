// JSON-LD 1.1 expansion (JSON-LD 1.1 Processing Algorithms and API,
// section 5.1 Expansion Algorithm and section 5.3 Value Expansion). The
// `frameExpansion` and `ordered` flags are always false.

///|
fn is_scalar(value : JVal) -> Bool {
  value is (JBool(_) | JNum(_) | JStr(_))
}

///|
/// The JSON string of `text`, or `JNull` when it is `None`.
fn nullable_string(text : String?) -> JVal {
  match text {
    Some(s) => JStr(s)
    None => JNull
  }
}

///|
/// The value as an array: the items of an array, or the value alone.
fn as_array(value : JVal) -> Array[JVal] {
  match value {
    JArr(items) => items
    other => [other]
  }
}

///|
fn is_value_object(value : JVal) -> Bool {
  value is JObj(m) && m.contains("@value")
}

///|
fn is_list_object(value : JVal) -> Bool {
  value is JObj(m) && m.contains("@list")
}

///|
fn is_graph_object(value : JVal) -> Bool {
  match value {
    JObj(m) =>
      m.contains("@graph") &&
      m.keys().iter().all(k => k == "@graph" || k == "@id" || k == "@index")
    _ => false
  }
}

///|
/// Adds `value` to the entry `key` of `target`. The entry is always an array.
/// The items of an array value are added one by one.
fn add_value(target : JMap, key : String, value : JVal) -> Unit {
  let items = match target.get(key) {
    Some(JArr(items)) => items
    Some(other) => {
      let items = [other]
      target.set(key, JArr(items))
      items
    }
    None => {
      let items : Array[JVal] = []
      target.set(key, JArr(items))
      items
    }
  }
  match value {
    JArr(values) => items.append(values)
    other => items.push(other)
  }
}

///|
/// Section 5.3.2: expands a scalar `value` of `property`.
fn JsonLdProcessor::expand_value(
  self : JsonLdProcessor,
  active : ActiveContext,
  property : String?,
  value : JVal,
) -> JVal raise JsonLdParseError {
  let definition = match property {
    Some(p) => active.term(p)
    None => None
  }
  let type_mapping = match definition {
    Some(d) => d.type_mapping
    None => None
  }
  match (type_mapping, value) {
    (Some("@id"), JStr(text)) => {
      let iri = self.expand_iri(active, text, document_relative=true)
      return jobj([("@id", nullable_string(iri))])
    }
    (Some("@vocab"), JStr(text)) => {
      let iri = self.expand_iri(
        active,
        text,
        document_relative=true,
        vocab=true,
      )
      return jobj([("@id", nullable_string(iri))])
    }
    _ => ()
  }
  let result = JMap()
  result.set("@value", value)
  match type_mapping {
    Some("@id" | "@vocab" | "@none") | None =>
      if value is JStr(_) {
        let language = match definition {
          Some({ language: Some(l), .. }) => l
          _ => active.default_language
        }
        let direction = match definition {
          Some({ direction: Some(d), .. }) => d
          _ => active.default_direction
        }
        if language is Some(l) {
          result.set("@language", JStr(l))
        }
        if direction is Some(d) {
          result.set("@direction", JStr(d))
        }
      }
    Some(t) => result.set("@type", JStr(t))
  }
  JObj(result)
}

///|
/// Returns `true` when a key of `element` expands to `keyword`.
fn JsonLdProcessor::has_key_expanding_to(
  self : JsonLdProcessor,
  active : ActiveContext,
  element : JMap,
  keyword : String,
) -> Bool raise JsonLdParseError {
  for key in element.keys() {
    if self.expand_iri(active, key, vocab=true) == Some(keyword) {
      return true
    }
  }
  false
}

///|
/// Section 5.1.2: expands `element`. `JNull` is the null result.
fn JsonLdProcessor::expand(
  self : JsonLdProcessor,
  active : ActiveContext,
  property : String?,
  element : JVal,
  base_url : String?,
  from_map~ : Bool = false,
) -> JVal raise JsonLdParseError {
  let property_def = match property {
    Some(p) => active.term(p)
    None => None
  }
  let property_scoped = match property_def {
    Some({ context: Some(c), .. }) => Some(c)
    _ => None
  }
  let property_base = match property_def {
    Some(d) => d.base_url
    None => None
  }
  match element {
    JNull => return JNull
    JBool(_) | JNum(_) | JStr(_) => {
      if property is (None | Some("@graph")) {
        return JNull
      }
      let ctx = match property_scoped {
        Some(c) => self.process_context(active, c, property_base)
        None => active
      }
      return self.expand_value(ctx, property, element)
    }
    JArr(items) => {
      let result : Array[JVal] = []
      let is_list = match property_def {
        Some(d) => d.has_container("@list")
        None => false
      }
      for item in items {
        let mut expanded = self.expand(
          active,
          property,
          item,
          base_url,
          from_map~,
        )
        if is_list && expanded is JArr(_) {
          expanded = jobj([("@list", expanded)])
        }
        match expanded {
          JArr(values) => result.append(values)
          JNull => ()
          other => result.push(other)
        }
      }
      return JArr(result)
    }
    JObj(_) => ()
  }
  guard element is JObj(m) else { return JNull }
  self.at(m.line)
  let mut active = active
  if active.previous is Some(previous) && !from_map {
    let keeps = self.has_key_expanding_to(active, m, "@value") ||
      (
        m.size() == 1 &&
        self.expand_iri(active, m.keys()[0], vocab=true) == Some("@id")
      )
    if !keeps {
      active = previous
    }
  }
  if property_scoped is Some(c) {
    active = self.process_context(
      active,
      c,
      property_base,
      override_protected=true,
    )
  }
  if m.get("@context") is Some(c) {
    self.at(m.line_of("@context"))
    active = self.process_context(active, c, base_url)
  }
  let type_scoped = active
  let type_keys : Array[String] = []
  for key in sorted_strings(m.keys()) {
    if self.expand_iri(type_scoped, key, vocab=true) == Some("@type") {
      type_keys.push(key)
    }
  }
  for key in type_keys {
    self.at(m.line_of(key))
    let terms : Array[String] = []
    for v in as_array(m.get(key).unwrap_or(JNull)) {
      if v is JStr(t) {
        terms.push(t)
      }
    }
    for t in sorted_strings(terms) {
      if type_scoped.term(t) is Some({ context: Some(c), base_url, .. }) {
        active = self.process_context(active, c, base_url, propagate=false)
      }
    }
  }
  let mut input_type : String? = None
  if type_keys.length() > 0 {
    let values = as_array(m.get(type_keys[0]).unwrap_or(JNull))
    if values.last() is Some(JStr(t)) {
      input_type = self.expand_iri(active, t, vocab=true)
    }
  }
  let result = JMap(line=m.line)
  self.expand_entries(
    active, type_scoped, property, m, result, input_type, base_url,
  )
  self.at(m.line)
  self.finish_expanded(property, result)
}

///|
/// Section 5.1.2 steps 13 and 14: expands the entries of `element` into
/// `result`, also the entries of nested values.
fn JsonLdProcessor::expand_entries(
  self : JsonLdProcessor,
  active : ActiveContext,
  type_scoped : ActiveContext,
  property : String?,
  element : JMap,
  result : JMap,
  input_type : String?,
  base_url : String?,
) -> Unit raise JsonLdParseError {
  let nests : Array[String] = []
  for key in element.keys() {
    guard element.get(key) is Some(value) else { continue }
    self.at(element.line_of(key))
    if key == "@context" {
      continue
    }
    let expanded_property = match self.expand_iri(active, key, vocab=true) {
      Some(p) if p.contains(":") || is_jsonld_keyword(p) => p
      _ => continue
    }
    if is_jsonld_keyword(expanded_property) {
      if property == Some("@reverse") {
        raise self.error("invalid reverse property map")
      }
      if result.contains(expanded_property) &&
        expanded_property != "@included" &&
        expanded_property != "@type" {
        raise self.error("colliding keywords")
      }
      let mut expanded_value = JNull
      match expanded_property {
        "@id" => {
          guard value is JStr(text) else {
            raise self.error("invalid @id value")
          }
          let iri = self.expand_iri(active, text, document_relative=true)
          result.set("@id", nullable_string(iri))
          continue
        }
        "@type" => {
          let items : Array[JVal] = []
          match value {
            JStr(_) => ()
            JArr(values) =>
              for v in values {
                guard v is JStr(_) else {
                  raise self.error("invalid type value")
                }
              }
            _ => raise self.error("invalid type value")
          }
          for v in as_array(value) {
            guard v is JStr(text) else { continue }
            let iri = self.expand_iri(
              type_scoped,
              text,
              document_relative=true,
              vocab=true,
            )
            if iri is Some(i) {
              items.push(JStr(i))
            }
          }
          expanded_value = match value {
            JStr(_) => if items.length() == 1 { items[0] } else { JNull }
            _ => JArr(items)
          }
          if result.get("@type") is Some(existing) {
            let merged = as_array(existing).copy()
            merged.append(as_array(expanded_value))
            expanded_value = JArr(merged)
          }
        }
        "@graph" =>
          expanded_value = JArr(
            as_array(self.expand(active, Some("@graph"), value, base_url)).filter(v => {
                !(v is JNull)
              },
            ),
          )
        "@included" => {
          let items = as_array(
            self.expand(active, Some("@included"), value, base_url),
          ).filter(v => !(v is JNull))
          for item in items {
            let is_node = match item {
              JObj(n) =>
                !n.contains("@value") &&
                !n.contains("@list") &&
                !n.contains("@set")
              _ => false
            }
            if !is_node {
              raise self.error("invalid @included value")
            }
          }
          let merged = match result.get("@included") {
            Some(existing) => as_array(existing).copy()
            None => []
          }
          merged.append(items)
          expanded_value = JArr(merged)
        }
        "@value" => {
          if input_type == Some("@json") {
            expanded_value = value
          } else if is_scalar(value) || value is JNull {
            expanded_value = value
          } else {
            raise self.error("invalid value object value")
          }
          if expanded_value is JNull {
            result.set("@value", JNull)
            continue
          }
        }
        "@language" => {
          guard value is JStr(_) else {
            raise self.error("invalid language-tagged string")
          }
          expanded_value = value
        }
        "@direction" => {
          guard value is JStr("ltr" | "rtl") else {
            raise self.error("invalid base direction")
          }
          expanded_value = value
        }
        "@index" => {
          guard value is JStr(_) else {
            raise self.error("invalid @index value")
          }
          expanded_value = value
        }
        "@list" => {
          if property is (None | Some("@graph")) {
            continue
          }
          expanded_value = JArr(
            as_array(self.expand(active, property, value, base_url)),
          )
        }
        "@set" =>
          expanded_value = self.expand(active, property, value, base_url)
        "@reverse" => {
          guard value is JObj(_) else {
            raise self.error("invalid @reverse value")
          }
          let expanded = self.expand(active, Some("@reverse"), value, base_url)
          guard expanded is JObj(em) else { continue }
          if em.get("@reverse") is Some(JObj(twice)) {
            for p in twice.keys() {
              add_value(result, p, twice.get(p).unwrap_or(JNull))
            }
          }
          let others = em.keys().filter(k => k != "@reverse")
          if others.length() > 0 {
            let reverse_map = match result.get("@reverse") {
              Some(JObj(r)) => r
              _ => {
                let r = JMap()
                result.set("@reverse", JObj(r))
                r
              }
            }
            for p in others {
              for item in as_array(em.get(p).unwrap_or(JNull)) {
                if is_value_object(item) || is_list_object(item) {
                  raise self.error("invalid reverse property value")
                }
                add_value(reverse_map, p, item)
              }
            }
          }
          continue
        }
        "@nest" => {
          nests.push(key)
          continue
        }
        _ => continue
      }
      if !(expanded_value is JNull) {
        result.set(expanded_property, expanded_value)
      }
      continue
    }
    let definition = active.term(key)
    let container = match definition {
      Some(d) => d.container
      None => []
    }
    let mut expanded_value = JNull
    if definition is Some({ type_mapping: Some("@json"), .. }) {
      expanded_value = jobj([("@value", value), ("@type", JStr("@json"))])
    } else if container.contains("@language") && value is JObj(language_map) {
      let items : Array[JVal] = []
      let direction = match definition {
        Some({ direction: Some(d), .. }) => d
        _ => active.default_direction
      }
      for language in language_map.keys() {
        self.at(language_map.line_of(language))
        for item in as_array(language_map.get(language).unwrap_or(JNull)) {
          match item {
            JNull => continue
            JStr(_) => ()
            _ => raise self.error("invalid language map value")
          }
          let v = JMap()
          v.set("@value", item)
          let is_none = language == "@none" ||
            self.expand_iri(active, language, vocab=true) == Some("@none")
          if !is_none {
            v.set("@language", JStr(language))
          }
          if direction is Some(d) {
            v.set("@direction", JStr(d))
          }
          items.push(JObj(v))
        }
      }
      expanded_value = JArr(items)
    } else if (
        container.contains("@index") ||
        container.contains("@type") ||
        container.contains("@id")
      ) &&
      value is JObj(index_map) {
      expanded_value = JArr(
        self.expand_index_map(
          active, key, definition, container, index_map, base_url,
        ),
      )
    } else {
      expanded_value = self.expand(active, Some(key), value, base_url)
    }
    self.at(element.line_of(key))
    if expanded_value is JNull {
      continue
    }
    if container.contains("@list") && !is_list_object(expanded_value) {
      expanded_value = jobj([("@list", JArr(as_array(expanded_value)))])
    }
    if container.contains("@graph") &&
      !container.contains("@id") &&
      !container.contains("@index") {
      expanded_value = JArr(
        as_array(expanded_value).map(ev => {
          jobj([("@graph", JArr(as_array(ev)))])
        }),
      )
    }
    if definition is Some({ reverse: true, .. }) {
      let reverse_map = match result.get("@reverse") {
        Some(JObj(r)) => r
        _ => {
          let r = JMap()
          result.set("@reverse", JObj(r))
          r
        }
      }
      for item in as_array(expanded_value) {
        if is_value_object(item) || is_list_object(item) {
          raise self.error("invalid reverse property value")
        }
        add_value(reverse_map, expanded_property, item)
      }
    } else {
      add_value(result, expanded_property, expanded_value)
    }
  }
  for nesting_key in nests {
    guard element.get(nesting_key) is Some(nest_value) else { continue }
    for nested in as_array(nest_value) {
      self.at(element.line_of(nesting_key))
      guard nested is JObj(nm) else { raise self.error("invalid @nest value") }
      if self.has_key_expanding_to(active, nm, "@value") {
        raise self.error("invalid @nest value")
      }
      let nested_active = match active.term(nesting_key) {
        Some({ context: Some(c), base_url: b, .. }) =>
          self.process_context(active, c, b, override_protected=true)
        _ => active
      }
      self.expand_entries(
        nested_active, type_scoped, property, nm, result, input_type, base_url,
      )
    }
  }
}

///|
/// Section 5.1.2 step 13.8: expands an index map, an id map or a type map.
fn JsonLdProcessor::expand_index_map(
  self : JsonLdProcessor,
  active : ActiveContext,
  key : String,
  definition : TermDef?,
  container : Array[String],
  index_map : JMap,
  base_url : String?,
) -> Array[JVal] raise JsonLdParseError {
  let items : Array[JVal] = []
  let index_key = match definition {
    Some({ index: Some(i), .. }) => i
    _ => "@index"
  }
  let id_or_type = container.contains("@id") || container.contains("@type")
  for index in index_map.keys() {
    self.at(index_map.line_of(index))
    let mut map_context = if id_or_type {
      match active.previous {
        Some(previous) => previous
        None => active
      }
    } else {
      active
    }
    if container.contains("@type") &&
      map_context.term(index) is Some({ context: Some(c), base_url: b, .. }) {
      map_context = self.process_context(map_context, c, b)
    }
    let expanded_index = self.expand_iri(active, index, vocab=true)
    let index_value = self.expand(
      map_context,
      Some(key),
      JArr(as_array(index_map.get(index).unwrap_or(JNull))),
      base_url,
      from_map=true,
    )
    self.at(index_map.line_of(index))
    for raw_item in as_array(index_value) {
      let item = if container.contains("@graph") && !is_graph_object(raw_item) {
        jobj([("@graph", JArr(as_array(raw_item)))])
      } else {
        raw_item
      }
      guard item is JObj(im) else { continue }
      let not_none = expanded_index != Some("@none")
      if container.contains("@index") && index_key != "@index" && not_none {
        let re_expanded = self.expand_value(
          active,
          Some(index_key),
          JStr(index),
        )
        guard self.expand_iri(active, index_key, vocab=true)
          is Some(expanded_key) else {
          continue
        }
        let values = [re_expanded]
        if im.get(expanded_key) is Some(existing) {
          values.append(as_array(existing))
        }
        im.set(expanded_key, JArr(values))
        if im.contains("@value") {
          raise self.error("invalid value object")
        }
      } else if container.contains("@index") &&
        !im.contains("@index") &&
        not_none {
        im.set("@index", JStr(index))
      } else if container.contains("@id") && !im.contains("@id") && not_none {
        let iri = self.expand_iri(active, index, document_relative=true)
        im.set("@id", nullable_string(iri))
      } else if container.contains("@type") && not_none {
        let types : Array[JVal] = [nullable_string(expanded_index)]
        if im.get("@type") is Some(existing) {
          types.append(as_array(existing))
        }
        im.set("@type", JArr(types))
      }
      items.push(item)
    }
  }
  items
}

///|
/// Section 5.1.2 steps 15 to 20: checks and simplifies an expanded map.
fn JsonLdProcessor::finish_expanded(
  self : JsonLdProcessor,
  property : String?,
  result : JMap,
) -> JVal raise JsonLdParseError {
  if result.get("@value") is Some(value) {
    for k in result.keys() {
      match k {
        "@direction" | "@index" | "@language" | "@type" | "@value" => ()
        _ => raise self.error("invalid value object")
      }
    }
    if result.contains("@type") &&
      (result.contains("@language") || result.contains("@direction")) {
      raise self.error("invalid value object")
    }
    if result.get("@type") is Some(JStr("@json")) {
      ()
    } else {
      match value {
        JNull => return JNull
        JArr(a) if a.is_empty() => return JNull
        _ => ()
      }
      if !(value is JStr(_)) && result.contains("@language") {
        raise self.error("invalid language-tagged value")
      }
      match result.get("@type") {
        None => ()
        Some(JStr(t)) if has_iri_form(t) => ()
        _ => raise self.error("invalid typed value")
      }
    }
  } else if result.get("@type") is Some(t) {
    if !(t is JArr(_)) {
      result.set("@type", JArr([t]))
    }
  } else if result.contains("@set") || result.contains("@list") {
    let size = result.size()
    if size > 2 || (size == 2 && !result.contains("@index")) {
      raise self.error("invalid set or list object")
    }
    if result.get("@set") is Some(set_value) {
      return set_value
    }
  }
  if result.size() == 1 && result.contains("@language") {
    return JNull
  }
  if property is (None | Some("@graph")) {
    if result.size() == 0 ||
      result.contains("@value") ||
      result.contains("@list") {
      return JNull
    }
    if result.size() == 1 && result.contains("@id") {
      return JNull
    }
  }
  JObj(result)
}

///|
/// The expansion of a document, as the `expand()` method of the API gives
/// it: always an array. `expand_context` is the text of the `expandContext`
/// option: the reader applies it to the active context before the document.
fn JsonLdProcessor::expand_document(
  self : JsonLdProcessor,
  document : JVal,
  base : String?,
  expand_context : String?,
) -> Array[JVal] raise JsonLdParseError {
  let mut active = ActiveContext(base)
  if expand_context is Some(text) {
    let parsed = parse_json_text(text) catch {
      _ => raise self.error("invalid local context")
    }
    let local_ctx = match parsed {
      JObj(m) if m.get("@context") is Some(inner) => inner
      other => other
    }
    // The lines of the option text are not lines of the document.
    self.in_remote += 1
    errdefer {
      self.in_remote -= 1
    }
    active = self.process_context(active, local_ctx, base)
    self.in_remote -= 1
  }
  let expanded = self.expand(active, None, document, base)
  match expanded {
    JObj(m) if m.size() == 1 && m.get("@graph") is Some(g) => as_array(g)
    JNull => []
    JArr(items) => items
    other => [other]
  }
}
