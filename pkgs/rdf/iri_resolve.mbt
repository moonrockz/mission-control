// RFC 3986 section 5.2 relative IRI resolution.

///|
/// Parts of an IRI reference. A part that is absent is `None`.
priv struct IriParts {
  scheme : String?
  authority : String?
  path : String
  query : String?
  fragment : String?
}

///|
/// Splits `scheme:` from the front of `text`. The scheme is `None` when the
/// text has no valid scheme.
fn split_scheme(text : String) -> (String?, String) {
  guard text.find(":") is Some(colon) else { return (None, text) }
  if colon == 0 {
    return (None, text)
  }
  let mut idx = 0
  for ch in text[:colon] {
    if idx == 0 && !is_ascii_letter(ch) {
      return (None, text)
    }
    if !is_scheme_char(ch) {
      return (None, text)
    }
    idx += 1
  }
  (Some(text[:colon].to_owned()), text[colon + 1:].to_owned())
}

///|
/// Returns `true` when the text starts with a valid `scheme:`.
fn is_absolute_iri(text : String) -> Bool {
  split_scheme(text).0 is Some(_)
}

///|
fn parse_iri_parts(text : String) -> IriParts {
  let (scheme, after_scheme) = split_scheme(text)
  let (before_fragment, fragment) = match after_scheme.find("#") {
    Some(i) =>
      (after_scheme[:i].to_owned(), Some(after_scheme[i + 1:].to_owned()))
    None => (after_scheme, None)
  }
  let (before_query, query) = match before_fragment.find("?") {
    Some(i) =>
      (before_fragment[:i].to_owned(), Some(before_fragment[i + 1:].to_owned()))
    None => (before_fragment, None)
  }
  if before_query.has_prefix("//") {
    let rest = before_query[2:].to_owned()
    match rest.find("/") {
      Some(i) =>
        {
          scheme,
          authority: Some(rest[:i].to_owned()),
          path: rest[i:].to_owned(),
          query,
          fragment,
        }
      None => { scheme, authority: Some(rest), path: "", query, fragment, }
    }
  } else {
    { scheme, authority: None, path: before_query, query, fragment, }
  }
}

///|
fn recompose_iri_parts(parts : IriParts) -> String {
  let buf = StringBuilder()
  if parts.scheme is Some(scheme) {
    buf.write_string(scheme)
    buf.write_string(":")
  }
  if parts.authority is Some(authority) {
    buf.write_string("//")
    buf.write_string(authority)
  }
  buf.write_string(parts.path)
  if parts.query is Some(query) {
    buf.write_string("?")
    buf.write_string(query)
  }
  if parts.fragment is Some(fragment) {
    buf.write_string("#")
    buf.write_string(fragment)
  }
  buf.to_string()
}

///|
/// Removes the last segment of an output path, with its leading slash.
fn drop_last_segment(output : String) -> String {
  match output.rev_find("/") {
    Some(i) => output[:i].to_owned()
    None => ""
  }
}

///|
/// RFC 3986 section 5.2.4: removes the `.` and `..` segments of a path.
fn remove_dot_segments(path : String) -> String {
  let mut input = path
  let mut output = ""
  while !input.is_empty() {
    if input.has_prefix("../") {
      input = input[3:].to_owned()
    } else if input.has_prefix("./") {
      input = input[2:].to_owned()
    } else if input.has_prefix("/./") {
      input = "/" + input[3:].to_owned()
    } else if input == "/." {
      input = "/"
    } else if input.has_prefix("/../") {
      input = "/" + input[4:].to_owned()
      output = drop_last_segment(output)
    } else if input == "/.." {
      input = "/"
      output = drop_last_segment(output)
    } else if input == "." || input == ".." {
      input = ""
    } else {
      let start = if input.has_prefix("/") { 1 } else { 0 }
      let end = match input[start:].to_owned().find("/") {
        Some(i) => start + i
        None => input.length()
      }
      output = output + input[:end].to_owned()
      input = input[end:].to_owned()
    }
  }
  output
}

///|
/// RFC 3986 section 5.2.3: merges a relative path with the path of the base.
fn merge_iri_paths(base : IriParts, reference_path : String) -> String {
  if base.authority is Some(_) && base.path.is_empty() {
    "/" + reference_path
  } else {
    match base.path.rev_find("/") {
      Some(i) => base.path[:i + 1].to_owned() + reference_path
      None => reference_path
    }
  }
}

///|
/// Resolves an IRI reference against an absolute base IRI (RFC 3986
/// section 5.2.2, strict). The base fragment never reaches the result.
fn resolve_iri(base : Iri, reference : String) -> Iri raise IriError {
  Iri(resolve_iri_text(base.as_str(), reference))
}

///|
/// Resolves an IRI reference against the text of an absolute base IRI (RFC
/// 3986 section 5.2.2, strict). This function does not validate the result.
fn resolve_iri_text(base : String, reference : String) -> String {
  let base_parts = parse_iri_parts(base)
  let r = parse_iri_parts(reference)
  let target : IriParts = if r.scheme is Some(_) {
    { ..r, path: remove_dot_segments(r.path), }
  } else if r.authority is Some(_) {
    {
      scheme: base_parts.scheme,
      authority: r.authority,
      path: remove_dot_segments(r.path),
      query: r.query,
      fragment: r.fragment,
    }
  } else if r.path.is_empty() {
    {
      scheme: base_parts.scheme,
      authority: base_parts.authority,
      path: base_parts.path,
      query: if r.query is Some(_) {
        r.query
      } else {
        base_parts.query
      },
      fragment: r.fragment,
    }
  } else {
    let path = if r.path.has_prefix("/") {
      remove_dot_segments(r.path)
    } else {
      remove_dot_segments(merge_iri_paths(base_parts, r.path))
    }
    {
      scheme: base_parts.scheme,
      authority: base_parts.authority,
      path,
      query: r.query,
      fragment: r.fragment,
    }
  }
  recompose_iri_parts(target)
}
