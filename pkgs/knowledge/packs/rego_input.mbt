///|
/// Converts an OKF validation `Instant` into an immutable `@builtins.Clock`
/// so `time.now_ns()` inside OKF Rego rules is 100% deterministic without
/// reading any host wall clock.
fn clock_of_instant(now : @okf.Instant) -> @builtins.Clock {
  @builtins.Clock::from_unix_nanos(now.millis() * 1_000_000L)
}

///|
fn project_okf_value(v : @okf.Value) -> @value.Value {
  match v {
    Null => @value.Value::Null
    Scalar(s) => @value.Value::String(s)
    Seq(items) => {
      let out : Array[@value.Value] = []
      for item in items {
        out.push(project_okf_value(item))
      }
      @value.Value::array(out)
    }
    Mapping(fields) => project_okf_fields(fields)
  }
}

///|
fn project_okf_fields(fields : @okf.Fields) -> @value.Value {
  let pairs : Array[(String, @value.Value)] = []
  for entry in fields.entries() {
    pairs.push((entry.0, project_okf_value(entry.1)))
  }
  @value.Value::string_object(pairs)
}

///|
/// Projects a document's frontmatter fields into a Rego object, preserving
/// native YAML scalar types (numbers, booleans, arrays, objects) from the raw
/// header when available and overlaying any derived fields from `doc.metadata()`.
fn project_document_fields(doc : @okf.Document) -> @value.Value {
  let meta = doc.metadata()
  let mut obj = @value.RegoObject::empty()
  let raw = meta.raw()
  if !raw.trim(chars=" \t\r\n").is_empty() {
    let parsed : @value.Value? = Some(@value.Value::from_yaml_string(raw)) catch {
      _ => None
    }
    if parsed is Some(Object(raw_obj)) {
      obj = raw_obj
    }
  }
  for entry in meta.fields().entries() {
    let k = @value.Value::String(entry.0)
    if obj.get(k) is None {
      obj = obj.insert(k, project_okf_value(entry.1))
    }
  }
  @value.Value::Object(obj)
}

///|
/// External format: OPA Rego policy input (`okf/rego-rules`).
/// Encodes a document's kind tag for `input.documents[_].kind`.
fn doc_kind_label(kind : @okf.DocKind) -> String {
  match kind {
    RootIndex => "root_index"
    SubIndex => "sub_index"
    Log => "log"
    Concept => "concept"
    NonConcept => "non_concept"
  }
}

///|
/// External format: OPA Rego policy input (`okf/rego-rules`).
/// Projects a link edge with the `"kind"` field expected by OKF Rego rules.
fn project_edge(edge : @okf.Edge) -> @value.Value {
  let (to_bundle, to_path, kind) : (@value.Value, @value.Value, String) = match
    edge.target {
    Doc(key) =>
      (
        @value.Value::String(key.bundle.to_string()),
        @value.Value::String(key.path.to_string()),
        "doc",
      )
    File(sp) =>
      (@value.Value::Null, @value.Value::String(sp.to_string()), "file")
    Uri(u) => (@value.Value::Null, @value.Value::String(u), "uri")
    Fragment(f) => (@value.Value::Null, @value.Value::String(f), "fragment")
    Broken(sp_opt) =>
      (
        @value.Value::Null,
        match sp_opt {
          Some(sp) => @value.Value::String(sp.to_string())
          None => @value.Value::Null
        },
        "broken",
      )
  }
  @value.Value::string_object([
    ("from_bundle", @value.Value::String(edge.from.bundle.to_string())),
    ("from_path", @value.Value::String(edge.from.path.to_string())),
    ("to_bundle", to_bundle),
    ("to_path", to_path),
    ("kind", @value.Value::String(kind)),
    ("raw", @value.Value::String(edge.link.path_part())),
  ])
}

///|
fn project_bundle(bundle : @okf.Bundle) -> @value.Value {
  let ver : @value.Value = match bundle.okf_version() {
    Some(v) => @value.Value::String(v.to_string())
    None => @value.Value::Null
  }
  let title : @value.Value = match bundle.title() {
    Some(t) => @value.Value::String(t)
    None => @value.Value::Null
  }
  @value.Value::string_object([
    ("label", @value.Value::String(bundle.label().to_string())),
    ("name", @value.Value::String(bundle.name())),
    ("title", title),
    ("version", ver),
    ("root", @value.Value::String(bundle.root().to_string())),
  ])
}

///|
fn project_document(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  graph : @okf.Graph,
  markdown? : @okf.FencedBody,
) -> @value.Value {
  let meta = doc.metadata()
  let ctype : @value.Value = match doc.concept_type() {
    Some(t) => @value.Value::String(t.to_string())
    None => @value.Value::Null
  }
  let cid : @value.Value = match doc.concept_id() {
    Some(id) => @value.Value::String(id.to_string())
    None => @value.Value::Null
  }
  let status : @value.Value = match
    meta.effective_status(options=bundle.options()) {
    Some(st) => @value.Value::String(st.to_string())
    None => @value.Value::Null
  }
  let tags : Array[@value.Value] = []
  for tag in meta.texts("tags") {
    tags.push(@value.Value::String(tag))
  }
  let headings : Array[@value.Value] = []
  for h in doc.outline() {
    headings.push(@value.Value::String(h.text))
  }
  let links : Array[@value.Value] = []
  for edge in graph.outbound(@okf.DocKey::of(bundle, doc)) {
    links.push(project_edge(edge))
  }
  let fields = [
    ("bundle", @value.Value::String(bundle.label().to_string())),
    ("path", @value.Value::String(doc.path().to_string())),
    ("store_path", @value.Value::String(doc.store_path().to_string())),
    ("kind", @value.Value::String(doc_kind_label(doc.kind()))),
    ("type", ctype),
    ("id", cid),
    ("title", @value.Value::String(doc.display_title())),
    ("status", status),
    ("tags", @value.Value::array(tags)),
    ("fields", project_document_fields(doc)),
    ("headings", @value.Value::array(headings)),
    ("body", @value.Value::String(doc.body())),
    ("links", @value.Value::array(links)),
  ]
  if markdown is Some(body) {
    fields.push(
      (
        "markdown",
        @value.Value::string_object([
          ("prose", @value.Value::String(body.prose)),
          (
            "prose_segments",
            @value.Value::Array(body.segments.map(s => @value.Value::String(s))),
          ),
          (
            "fences",
            @value.Value::Array(body.fences.map(s => @value.Value::String(s))),
          ),
        ]),
      ),
    )
  }
  @value.Value::string_object(fields)
}

///|
/// Projects an entire `ValidationContext` into deterministic sorted Rego arrays
/// `(documents, bundles, links)`. When `bundle_scope` is `Some(label)`, only
/// documents from that bundle are placed in `documents`.
fn project_knowledge(
  ctx : @knowledge.ValidationContext,
  bundle_scope? : @okf.BundleLabel,
) -> (@value.Value, @value.Value, @value.Value) {
  let bundles_raw = ctx.knowledge.bundles().iter().collect()
  bundles_raw.sort_by((a, b) => {
    a.label().to_string().lexical_compare(b.label().to_string())
  })

  let bundles_out : Array[@value.Value] = []
  let docs_out : Array[@value.Value] = []
  for bundle in bundles_raw {
    bundles_out.push(project_bundle(bundle))
    let in_scope = match bundle_scope {
      Some(label) => bundle.label() == label
      None => true
    }
    if !in_scope {
      continue
    }
    let bdocs = bundle.documents().iter().collect()
    bdocs.sort_by((a, b) => {
      a.path().to_string().lexical_compare(b.path().to_string())
    })
    for doc in bdocs {
      docs_out.push(project_document(bundle, doc, ctx.graph))
    }
  }

  let edges_raw = ctx.graph.edges().iter().collect()
  edges_raw.sort_by((a, b) => {
    let c1 = a.from.bundle
      .to_string()
      .lexical_compare(b.from.bundle.to_string())
    if c1 != 0 {
      return c1
    }
    let c2 = a.from.path.to_string().lexical_compare(b.from.path.to_string())
    if c2 != 0 {
      return c2
    }
    a.link.path_part().lexical_compare(b.link.path_part())
  })
  let links_out : Array[@value.Value] = []
  for edge in edges_raw {
    links_out.push(project_edge(edge))
  }

  (
    @value.Value::array(docs_out),
    @value.Value::array(bundles_out),
    @value.Value::array(links_out),
  )
}

///|
/// Projects a `ValidationContext` into a deterministic immutable OPA Rego
/// policy input document (`documents`, `bundles`, `links`). External format:
/// OPA Rego policy input (`okf/rego-rules`), whose `"kind"` and `"type"` fields
/// follow the Rego rule input contract. When `bundle_scope` is given,
/// `documents` contains only documents from that bundle.
pub fn rego_input_of_context(
  ctx : @knowledge.ValidationContext,
  bundle_scope? : @okf.BundleLabel,
) -> @value.Value {
  let (documents, bundles, links) = project_knowledge(ctx, bundle_scope?)
  @value.Value::string_object([
    ("documents", documents),
    ("bundles", bundles),
    ("links", links),
  ])
}

///|
/// Extracts the static string path segments of a Rego module's `package` header.
fn module_package_segments(mod : @ast.Module) -> Array[String]? {
  let out : Array[String] = []
  for seg in mod.package_path().segments() {
    match seg {
      @ast.Dot(k) => out.push(k.to_string())
      @ast.Bracket(t) =>
        match t.kind() {
          @ast.String(s) => out.push(s)
          _ => return None
        }
    }
  }
  Some(out)
}

///|
/// Builds the Rego `input` document for an embedded YAML `rego:` check running
/// on one selected document while keeping the shared knowledge projection.
fn embedded_rego_input(
  bundle : @okf.Bundle,
  doc : @okf.Document,
  graph : @okf.Graph,
  documents : @value.Value,
  bundles : @value.Value,
  links : @value.Value,
  markdown? : @okf.FencedBody,
) -> @value.Value {
  @value.Value::string_object([
    ("document", project_document(bundle, doc, graph, markdown?)),
    ("bundle", project_bundle(bundle)),
    ("documents", documents),
    ("bundles", bundles),
    ("links", links),
  ])
}

///|
fn resolve_doc_target(
  ctx : @knowledge.ValidationContext,
  bundle_text : String?,
  path_text : String,
  bundle_scope? : @okf.BundleLabel,
) -> (@okf.Bundle, @okf.Document)? {
  let path = @okf.BundlePath::BundlePath(path_text) catch { _ => return None }
  match bundle_text {
    Some(b_str) => {
      let label = @okf.BundleLabel::BundleLabel(b_str) catch {
        _ => return None
      }
      for b in ctx.knowledge.bundles() {
        if b.label() == label {
          return b.document(path).map(d => (b, d))
        }
      }
      None
    }
    None =>
      match bundle_scope {
        Some(label) => {
          for b in ctx.knowledge.bundles() {
            if b.label() == label {
              return b.document(path).map(d => (b, d))
            }
          }
          None
        }
        None => {
          let mut found : (@okf.Bundle, @okf.Document)? = None
          for b in ctx.knowledge.bundles() {
            if b.document(path) is Some(d) {
              if found is Some(_) {
                return None // ambiguous across multiple bundles
              }
              found = Some((b, d))
            }
          }
          found
        }
      }
  }
}

///|
fn decode_single_rego_finding(
  ctx : @knowledge.ValidationContext,
  item : @value.Value,
  origin_path : String,
  default_doc : (@okf.Bundle, @okf.Document)?,
  default_message : String,
  bundle_scope? : @okf.BundleLabel,
) -> @knowledge.Issue? {
  match item {
    Bool(true) =>
      match default_doc {
        Some((b, d)) => Some(@knowledge.Issue::at(b, d, default_message))
        None => Some(@knowledge.Issue::pack(origin_path, default_message))
      }
    Bool(false) | Null => None
    String(msg) => {
      let text = if msg.trim(chars=" \t\r\n").is_empty() {
        default_message
      } else {
        msg
      }
      match default_doc {
        Some((b, d)) => Some(@knowledge.Issue::at(b, d, text))
        None => Some(@knowledge.Issue::pack(origin_path, text))
      }
    }
    Object(obj) => {
      let message = match obj.get_string("message") {
        Some(String(m)) if !m.trim(chars=" \t\r\n").is_empty() => m
        _ => default_message
      }
      let line : Int32? = match obj.get_string("line") {
        Some(Number(d)) =>
          match d.to_int() {
            Some(n) if n > 0 => Some(n)
            _ => None
          }
        _ => None
      }
      let hint : String? = match obj.get_string("hint") {
        Some(String(h)) if !h.trim(chars=" \t\r\n").is_empty() => Some(h)
        _ => None
      }
      let bundle_str : String? = match obj.get_string("bundle") {
        Some(String(b)) if !b.trim(chars=" \t\r\n").is_empty() => Some(b)
        _ => None
      }
      let path_str : String? = match obj.get_string("path") {
        Some(String(p)) if !p.trim(chars=" \t\r\n").is_empty() => Some(p)
        _ => None
      }
      let target_doc : (@okf.Bundle, @okf.Document)? = match path_str {
        Some(p) =>
          match resolve_doc_target(ctx, bundle_str, p, bundle_scope?) {
            Some(pair) => Some(pair)
            None => default_doc
          }
        None => default_doc
      }
      match target_doc {
        Some((b, d)) => Some(@knowledge.Issue::at(b, d, message, line?, hint?))
        None => Some(@knowledge.Issue::pack(origin_path, message, line?, hint?))
      }
    }
    _ => None
  }
}

///|
/// Evaluates a compiled Rego rule path on the Plan VM with injected `ctx.now`
/// clock and explicit `StepBudget`, decoding outputs into `@knowledge.Issue` values
/// and safely containing any `@vm.EvalError` as a pack-origin issue.
fn eval_rego_rule_issues(
  ctx : @knowledge.ValidationContext,
  policy : @compile.CompiledPolicy,
  rule_path : ArrayView[String],
  input : @value.Value,
  budget : @vm.StepBudget,
  origin_path : String,
  rule_label : String,
  default_doc : (@okf.Bundle, @okf.Document)?,
  default_message : String,
  bundle_scope? : @okf.BundleLabel,
  step_budget? : PackStepBudget,
) -> Array[@knowledge.Issue] {
  let (eff_budget, capped_by_outer) = match step_budget {
    Some(sb) =>
      match sb.effective_cap(budget) {
        Some(pair) => pair
        None => return []
      }
    None => (budget, false)
  }
  let opts = @vm.EngineOptions::default()
    .with_clock(clock_of_instant(ctx.now))
    .with_step_budget(eff_budget)
  let eval_res : Result[@value.Value?, @vm.EvalError] = match step_budget {
    Some(sb) => {
      let (res, used) = @vm.eval_rule_counted(
        policy,
        rule_path,
        input=Some(input),
        options=opts,
      )
      if sb.record_usage(
          used,
          res is Err(@vm.BudgetExceeded(_)),
          capped_by_outer,
        ) {
        return []
      }
      res
    }
    None =>
      Ok(@vm.eval_rule(policy, rule_path, input=Some(input), options=opts)) catch {
        err => Err(err)
      }
  }
  let out : Array[@knowledge.Issue] = []
  match eval_res {
    Err(err) => {
      out.push(
        @knowledge.Issue::pack(
          origin_path,
          "rego rule `\{rule_label}` failed during evaluation: \{err}",
          severity=Error,
        ),
      )
      return out
    }
    Ok(None) => return out
    Ok(Some(Array(items))) =>
      for item in items {
        if decode_single_rego_finding(
            ctx,
            item,
            origin_path,
            default_doc,
            default_message,
            bundle_scope?,
          )
          is Some(issue) {
          out.push(issue)
        }
      }
    Ok(Some(Set(s))) =>
      for item in s.items() {
        if decode_single_rego_finding(
            ctx,
            item,
            origin_path,
            default_doc,
            default_message,
            bundle_scope?,
          )
          is Some(issue) {
          out.push(issue)
        }
      }
    Ok(Some(single)) =>
      if decode_single_rego_finding(
          ctx,
          single,
          origin_path,
          default_doc,
          default_message,
          bundle_scope?,
        )
        is Some(issue) {
        out.push(issue)
      }
  }
  out
}
