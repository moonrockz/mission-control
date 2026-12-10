// Pure workspace product projection and `inspect_workspace_products` inquiry
// (design PRD-1).
//
// Reuses the bounded bundle loader of `pkgs/server/core/knowledge.mbt`
// (symlink confinement, file limits, container-scoped store roots) and the
// shared resolution helpers of `moonrockz/okf/product`.

///|
/// True when `key` is a built-in OKF concept/bundle key or a core
/// `ProductProfile` vocabulary key (excluded from custom `attributes`).
fn is_standard_product_key(key : String) -> Bool {
  if @okf.okf_concept_keys.contains(key) || @okf.okf_bundle_keys.contains(key) {
    return true
  }
  let profile : &@okf.Profile = @product.ProductProfile()
  let vocab = profile.vocabulary() catch { _ => [] }
  for entry in vocab {
    if entry.key.to_string() == key {
      return true
    }
  }
  false
}

///|
/// Converts an OKF frontmatter `Value` to canonical JSON (with mapping keys
/// sorted lexically so compact JSON serialization is deterministic across
/// targets and insertion orders).
fn okf_value_to_canonical_json(value : @okf.Value) -> Json {
  match value {
    Scalar(s) => Json::string(s)
    Null => Json::null()
    Seq(items) =>
      Json::array(items.iter().map(okf_value_to_canonical_json).collect())
    Mapping(fields) => {
      let entries = fields.entries().iter().collect()
      entries.sort_by((a, b) => a.0.lexical_compare(b.0))
      let obj : Map[String, Json] = Map([])
      for entry in entries {
        obj[entry.0] = okf_value_to_canonical_json(entry.1)
      }
      Json::object(obj)
    }
  }
}

///|
/// Extracts all open/custom frontmatter attributes (including `x-*` keys) from
/// `doc`, encoding non-scalar YAML values as canonical compact JSON and sorting
/// by key lexically.
fn extract_custom_attributes(
  doc : @okf.Document,
) -> ReadOnlyArray[@app.ResourceAttribute] {
  let out : Array[@app.ResourceAttribute] = []
  for entry in doc.metadata().fields().entries() {
    let (key, value) = entry
    if is_standard_product_key(key) {
      continue
    }
    match value {
      Null => ()
      Scalar(text) => {
        let trimmed = text.trim().to_owned()
        if !trimmed.is_empty() {
          out.push({ key, value: trimmed, })
        }
      }
      Seq(_) | Mapping(_) =>
        out.push({ key, value: okf_value_to_canonical_json(value).stringify(), })
    }
  }
  out.sort_by(@app.ResourceAttribute::compare)
  ReadOnlyArray::from_array(out)
}

///|
fn extract_repositories(doc : @okf.Document) -> ReadOnlyArray[String] {
  match doc.metadata().get("repository") {
    Some(val) => {
      let repos = val
        .as_texts()
        .map(s => s.trim().to_owned())
        .filter(s => !s.is_empty())
      ReadOnlyArray::from_array(repos)
    }
    None => []
  }
}

///|
fn extract_tags(doc : @okf.Document) -> ReadOnlyArray[String] {
  match doc.metadata().get("tags") {
    Some(val) => {
      let tags = val
        .as_texts()
        .map(s => s.trim().to_owned())
        .filter(s => !s.is_empty())
      ReadOnlyArray::from_array(tags)
    }
    None => []
  }
}

///|
fn stable_bundle_label_of(
  source : DomainBundleSource,
  sources : DomainWorkspaceSources,
) -> String {
  match source.container {
    Workspace => source.location.key()
    Mount(mount_id) => {
      let mount_name = sources.sources
        .iter()
        .filter_map(s => {
          match s {
            Mounted(Resolved(m)) if m.id == mount_id => Some(m.name.to_string())
            _ => None
          }
        })
        .head()
      match mount_name {
        Some(name) => "\{name}:\{source.location.key()}"
        None => source.location.key()
      }
    }
  }
}

///|
fn charter_status_of_resolved(
  resolved : @product.ResolvedCharter,
  stable_label_of : (@okf.BundleLabel) -> String,
) -> @app.CharterStatus {
  match resolved {
    Inline(ch) =>
      Present({
        source: InlineSection,
        title: ch.title,
        body: ch.body,
        why_it_exists: ch.why_it_exists,
        who_it_serves: ch.who_it_serves,
        what_it_does_not_do: ch.what_it_does_not_do,
      })
    Linked(bundle_label~, document_path~, charter~, ..) =>
      Present({
        source: LinkedDocument(
          bundle_label=stable_label_of(bundle_label),
          document_path=document_path.to_string(),
        ),
        title: charter.title,
        body: charter.body,
        why_it_exists: charter.why_it_exists,
        who_it_serves: charter.who_it_serves,
        what_it_does_not_do: charter.what_it_does_not_do,
      })
    BrokenLink(..) | EmptyInline | EmptyLinked(..) | Missing => Missing
  }
}

///|
fn requirement_doc_of(
  stable_bundle : String,
  doc : @okf.Document,
) -> @app.ProductRequirementDoc {
  let meta = doc.metadata()
  let clean_opt = (k : String) => {
    match meta.text(k) {
      Some(v) if v.trim().length() > 0 => Some(v.trim().to_owned())
      _ => None
    }
  }
  {
    title: doc.display_title(),
    bundle_label: stable_bundle,
    document_path: doc.path().to_string(),
    version: clean_opt("version"),
    date: clean_opt("date"),
    status: clean_opt("status"),
  }
}

///|
fn connections_of(
  knowledge : @okf.Knowledge,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  stable_label_of : (@okf.BundleLabel) -> String,
) -> ReadOnlyArray[@app.ResourceConnection] {
  let out : Array[@app.ResourceConnection] = []
  for conn in @product.parse_connections(doc) {
    let wire : @app.ResourceConnection = match
      @product.resolve_path_ref(knowledge, bundle, doc, conn.target) {
      Some((tb, td)) => {
        let target_kind : @app.ConnectionTargetKind = match
          @product.doc_type(td) {
          Some(Product | ProductSuite) => Product
          Some(Component) => Component
          _ => Unresolved
        }
        {
          target_title: td.display_title(),
          target_bundle: stable_label_of(tb.label()),
          target_path: td.path().to_string(),
          target_kind,
          relation: conn.relation,
          protocol: conn.protocol,
          description: conn.description,
        }
      }
      None =>
        {
          target_title: conn.target,
          target_bundle: stable_label_of(bundle.label()),
          target_path: conn.target,
          target_kind: Unresolved,
          relation: conn.relation,
          protocol: conn.protocol,
          description: conn.description,
        }
    }
    if !out.contains(wire) {
      out.push(wire)
    }
  }
  out.sort_by(@app.ResourceConnection::compare)
  ReadOnlyArray::from_array(out)
}

///|
fn product_finding_severity_of(
  severity : @okf.Severity,
) -> @app.ProductFindingSeverity {
  match severity {
    Error => Error
    Warning => Warning
    Info => Info
  }
}

///|
fn compare_product_findings(
  a : @app.ProductFinding,
  b : @app.ProductFinding,
) -> Int32 {
  let sr = a.severity.rank().compare(b.severity.rank())
  if sr != 0 {
    return sr
  }
  let bl = a.bundle_label.lexical_compare(b.bundle_label)
  if bl != 0 {
    return bl
  }
  let dp = a.document_path.lexical_compare(b.document_path)
  if dp != 0 {
    return dp
  }
  let rl = a.rule.lexical_compare(b.rule)
  if rl != 0 {
    return rl
  }
  a.message.lexical_compare(b.message)
}

///|
/// Pure projection of all declared products, product suites, components,
/// charters, requirements, connections, and policy-filtered `ProductProfile`
/// findings from a loaded `@okf.Knowledge` graph.
pub fn project_products_from_knowledge(
  workspace_id : @app.WorkspaceId,
  knowledge : @okf.Knowledge,
  stable_label_of : (@okf.BundleLabel) -> String,
  access_of : (@okf.BundleLabel) -> @app.SourceAccess,
  disabled_rules~ : ReadOnlyArray[@okf.RuleName] = [],
  severity_overrides~ : ReadOnlyArray[(@okf.RuleName, @okf.Severity)] = [],
  problems~ : ReadOnlyArray[String] = [],
) -> @app.WorkspaceProducts {
  // 1. Validate with `ProductProfile` rules and apply workspace PolicyLayer
  //    disabled rules and severity overrides.
  let profile : &@okf.Profile = @product.ProductProfile()
  let val_cfg = @okf.ValidationConfig::ValidationConfig(
    overrides=severity_overrides[:],
    disabled=disabled_rules[:],
  )
  let clock = @okf.FixedClock::FixedClock(@okf.Instant::of_millis(0L))
  let report = @okf.validate(knowledge, [], clock, config=val_cfg, profiles=[
    profile,
  ])
  let wire_findings : Array[@app.ProductFinding] = []
  let problem_counts_by_doc : Map[(String, String), Int32] = Map([])
  for f in report.findings() {
    match f.subject {
      InBundle(label, path) => {
        let bl = stable_label_of(label)
        let dp = path.to_string()
        let sev = product_finding_severity_of(f.severity)
        wire_findings.push({
          rule: f.rule.to_string(),
          severity: sev,
          bundle_label: bl,
          document_path: dp,
          message: f.message,
        })
        if f.severity is (Error | Warning) {
          let key = (bl, dp)
          problem_counts_by_doc[key] = problem_counts_by_doc
            .get(key)
            .unwrap_or(0) +
            1
        }
      }
      _ => ()
    }
  }
  wire_findings.sort_by(compare_product_findings)

  // 2. Index products/suites, components, and requirements documents.
  let product_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([])
  let component_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([])
  let req_docs : Array[(@okf.Bundle, @okf.Document)] = []
  for pair in knowledge.concepts() {
    let (bundle, doc) = pair
    let key = @okf.DocKey::of(bundle, doc)
    match @product.doc_type(doc) {
      Some(Product | ProductSuite) => product_docs[key] = (bundle, doc)
      Some(Component) => component_docs[key] = (bundle, doc)
      Some(Requirements) => req_docs.push((bundle, doc))
      _ => ()
    }
  }

  // 3. Collect requirements attachments per owner `DocKey` (explicit links on
  //    owner + explicit `component:`/`product:` on Requirements doc + folder
  //    containment).
  let reqs_by_owner : Map[@okf.DocKey, Array[@app.ProductRequirementDoc]] = Map([],
  )
  let add_req = (owner : @okf.DocKey, req : @app.ProductRequirementDoc) => {
    match reqs_by_owner.get(owner) {
      Some(list) =>
        if !list
          .iter()
          .any(r => {
            r.bundle_label == req.bundle_label &&
            r.document_path == req.document_path
          }) {
          list.push(req)
        }
      None => reqs_by_owner[owner] = [req]
    }
  }
  let collect_owner_explicit_reqs = (
    owner_key : @okf.DocKey,
    bundle : @okf.Bundle,
    doc : @okf.Document,
  ) => {
    match doc.metadata().get("requirements") {
      Some(val) =>
        for raw in val.as_texts() {
          match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
            Some((tb, td)) =>
              add_req(
                owner_key,
                requirement_doc_of(stable_label_of(tb.label()), td),
              )
            None => ()
          }
        }
      None => ()
    }
  }
  for entry in product_docs {
    collect_owner_explicit_reqs(entry.0, entry.1.0, entry.1.1)
  }
  for entry in component_docs {
    collect_owner_explicit_reqs(entry.0, entry.1.0, entry.1.1)
  }
  for pair in req_docs {
    let (bundle, rdoc) = pair
    let req_wire = requirement_doc_of(stable_label_of(bundle.label()), rdoc)
    let meta = rdoc.metadata()
    let mut attached = false
    match meta.text("component") {
      Some(raw) if raw.trim().length() > 0 =>
        match @product.resolve_path_ref(knowledge, bundle, rdoc, raw) {
          Some((tb, td)) if @product.doc_type(td) == Some(Component) => {
            add_req(@okf.DocKey::of(tb, td), req_wire)
            attached = true
          }
          _ => ()
        }
      _ => ()
    }
    if !attached {
      match meta.text("product") {
        Some(raw) if raw.trim().length() > 0 =>
          match @product.resolve_path_ref(knowledge, bundle, rdoc, raw) {
            Some((tb, td)) if @product.doc_type(td)
              is Some(Product | ProductSuite) => {
              add_req(@okf.DocKey::of(tb, td), req_wire)
              attached = true
            }
            _ => ()
          }
        _ => ()
      }
    }
    if !attached {
      match @product.resolve_enclosing_component(bundle, rdoc) {
        Some(ckey) => add_req(ckey, req_wire)
        None =>
          if @product.resolve_enclosing_product(bundle, rdoc) is Some(pkey) {
            add_req(pkey, req_wire)
          }
      }
    }
  }

  // 4. Resolve suite membership (`suite_of[member] = suite` and
  //    `members_of[suite] = [...]`).
  let suite_of : Map[@okf.DocKey, @okf.DocKey] = Map([])
  let members_of : Map[@okf.DocKey, Array[@okf.DocKey]] = Map([])
  let add_member = (suite_key : @okf.DocKey, member_key : @okf.DocKey) => {
    if suite_key == member_key {
      return
    }
    match members_of.get(suite_key) {
      Some(list) => if !list.contains(member_key) { list.push(member_key) }
      None => members_of[suite_key] = [member_key]
    }
  }
  for entry in product_docs {
    let (key, (bundle, doc)) = entry
    let meta = doc.metadata()
    let explicit_suite : @okf.DocKey? = match meta.text("suite") {
      Some(raw) if raw.trim().length() > 0 =>
        match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
          Some((tb, td)) if @product.doc_type(td)
            is Some(Product | ProductSuite) => {
            let sk = @okf.DocKey::of(tb, td)
            if sk != key {
              Some(sk)
            } else {
              None
            }
          }
          _ => None
        }
      _ => None
    }
    let resolved_suite = match explicit_suite {
      Some(sk) => Some(sk)
      None => @product.resolve_enclosing_suite(bundle, doc)
    }
    if resolved_suite is Some(sk) {
      suite_of[key] = sk
      add_member(sk, key)
    }
    match meta.get("products") {
      Some(val) =>
        for raw in val.as_texts() {
          match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
            Some((tb, td)) if @product.doc_type(td)
              is Some(Product | ProductSuite) => {
              let mk = @okf.DocKey::of(tb, td)
              if mk != key {
                add_member(key, mk)
              }
            }
            _ => ()
          }
        }
      None => ()
    }
  }
  // Backfill `suite_of` from suite's `products` list when the member didn't
  // declare an explicit `suite` or enclosing suite.
  for entry in members_of {
    let (sk, members) = entry
    for mk in members {
      if suite_of.get(mk) is None {
        suite_of[mk] = sk
      }
    }
  }

  // 5. Project components and group them by owning product or standalone.
  let components_by_product : Map[@okf.DocKey, Array[@app.DeclaredComponent]] = Map([],
  )
  let standalone_components : Array[@app.DeclaredComponent] = []
  let clean_meta_opt = (doc : @okf.Document, k : String) => {
    match doc.metadata().text(k) {
      Some(v) if v.trim().length() > 0 => Some(v.trim().to_owned())
      _ => None
    }
  }
  let charter_problem_count = (
    doc_bl : String,
    doc_path : String,
    resolved : @product.ResolvedCharter,
  ) => {
    let mut count = problem_counts_by_doc.get((doc_bl, doc_path)).unwrap_or(0)
    match resolved {
      Linked(bundle_label~, document_path~, ..)
      | EmptyLinked(bundle_label~, document_path~, ..) => {
        let ch_bl = stable_label_of(bundle_label)
        let ch_dp = document_path.to_string()
        if ch_bl != doc_bl || ch_dp != doc_path {
          count += problem_counts_by_doc.get((ch_bl, ch_dp)).unwrap_or(0)
        }
      }
      _ => ()
    }
    count
  }
  for entry in component_docs {
    let (key, (bundle, doc)) = entry
    let bl = stable_label_of(bundle.label())
    let dp = doc.path().to_string()
    let resolved_ch = @product.resolve_charter(knowledge, bundle, doc)
    let reqs = reqs_by_owner.get(key).unwrap_or([])
    reqs.sort_by(@app.ProductRequirementDoc::compare)
    let comp : @app.DeclaredComponent = {
      title: doc.display_title(),
      description: doc.metadata().description().unwrap_or(""),
      bundle_label: bl,
      document_path: dp,
      access: access_of(bundle.label()),
      kind: clean_meta_opt(doc, "kind"),
      version: clean_meta_opt(doc, "version"),
      versioning_strategy: clean_meta_opt(doc, "versioning_strategy").bind(
        @app.VersioningStrategy::of_text,
      ),
      lifecycle: clean_meta_opt(doc, "lifecycle").bind(
        @app.ProductLifecycle::of_text,
      ),
      owner: clean_meta_opt(doc, "owner"),
      repositories: extract_repositories(doc),
      attributes: extract_custom_attributes(doc),
      charter: charter_status_of_resolved(resolved_ch, stable_label_of),
      requirements: ReadOnlyArray::from_array(reqs),
      connections: connections_of(knowledge, bundle, doc, stable_label_of),
      problem_count: charter_problem_count(bl, dp, resolved_ch),
    }
    match @product.resolve_component_product(knowledge, bundle, doc) {
      Ok(Some(owner_key)) if product_docs.contains(owner_key) =>
        match components_by_product.get(owner_key) {
          Some(list) => list.push(comp)
          None => components_by_product[owner_key] = [comp]
        }
      _ => standalone_components.push(comp)
    }
  }
  standalone_components.sort_by(@app.DeclaredComponent::compare)

  // 6. Project declared products and product suites.
  fn ref_of_key(k : @okf.DocKey) -> @app.ProductRef? {
    match product_docs.get(k) {
      Some((b, d)) =>
        Some({
          title: d.display_title(),
          bundle_label: stable_label_of(b.label()),
          document_path: d.path().to_string(),
        })
      None => None
    }
  }
  let products : Array[@app.DeclaredProduct] = []
  for entry in product_docs {
    let (key, (bundle, doc)) = entry
    let bl = stable_label_of(bundle.label())
    let dp = doc.path().to_string()
    let kind : @app.ProductKind = match @product.doc_type(doc) {
      Some(ProductSuite) => Suite
      _ => Product
    }
    let resolved_ch = @product.resolve_charter(knowledge, bundle, doc)
    let reqs = reqs_by_owner.get(key).unwrap_or([])
    reqs.sort_by(@app.ProductRequirementDoc::compare)
    let comps = components_by_product.get(key).unwrap_or([])
    comps.sort_by(@app.DeclaredComponent::compare)
    let member_refs : Array[@app.ProductRef] = []
    for mk in members_of.get(key).unwrap_or([]) {
      if ref_of_key(mk) is Some(r) {
        member_refs.push(r)
      }
    }
    member_refs.sort_by(@app.ProductRef::compare)
    products.push({
      kind,
      title: doc.display_title(),
      description: doc.metadata().description().unwrap_or(""),
      bundle_label: bl,
      document_path: dp,
      access: access_of(bundle.label()),
      version: clean_meta_opt(doc, "version"),
      versioning_strategy: clean_meta_opt(doc, "versioning_strategy").bind(
        @app.VersioningStrategy::of_text,
      ),
      lifecycle: clean_meta_opt(doc, "lifecycle").bind(
        @app.ProductLifecycle::of_text,
      ),
      owner: clean_meta_opt(doc, "owner"),
      repositories: extract_repositories(doc),
      tags: extract_tags(doc),
      suite: suite_of.get(key).bind(ref_of_key),
      member_products: ReadOnlyArray::from_array(member_refs),
      attributes: extract_custom_attributes(doc),
      charter: charter_status_of_resolved(resolved_ch, stable_label_of),
      requirements: ReadOnlyArray::from_array(reqs),
      connections: connections_of(knowledge, bundle, doc, stable_label_of),
      components: ReadOnlyArray::from_array(comps),
      problem_count: charter_problem_count(bl, dp, resolved_ch),
    })
  }
  products.sort_by(@app.DeclaredProduct::compare)
  Available({
    workspace: workspace_id,
    products: ReadOnlyArray::from_array(products),
    standalone_components: ReadOnlyArray::from_array(standalone_components),
    findings: ReadOnlyArray::from_array(wire_findings),
    problems,
  })
}

///|
fn read_committed_kb_files(
  workspace_root : FolderPath,
  idx : Int32,
  acc : Array[(String, String)],
) -> Inquiry[Array[(String, String)]] {
  if idx >= committed_project_config_files.length() {
    return Done(acc)
  }
  let rel = committed_project_config_files[idx]
  let segments : Array[String] = rel.split("/").map(s => s.to_owned()).collect()
  let path = workspace_root.join(segments)
  ReadFile(path, answer => {
    if answer is Found(content) {
      acc.push((rel, content))
    }
    read_committed_kb_files(workspace_root, idx + 1, acc)
  })
}

///|
/// Pure `Inquiry` loading all available OKF bundles of a workspace (reusing the
/// bounded loader of `knowledge.mbt` with symlink confinement) and projecting
/// declared products, product suites, components, charters, requirements,
/// connections, and `PolicyLayer`-filtered `ProductProfile` findings.
pub fn inspect_workspace_products(
  workspace_id : @app.WorkspaceId,
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  disabled_rules~ : ReadOnlyArray[@okf.RuleName] = [],
  severity_overrides~ : ReadOnlyArray[(@okf.RuleName, @okf.Severity)] = [],
) -> Inquiry[@app.WorkspaceProducts] {
  RealPath(workspace_root, root_ans => {
    let problems : Array[String] = []
    let real_root_opt : FolderPath? = match root_ans {
      Resolved(real_root) => Some(real_root)
      Missing => {
        problems.push(
          "Workspace root missing while verifying product bundle confinement.",
        )
        None
      }
      TimedOut => {
        problems.push(
          "Timed out resolving workspace root for product bundle confinement.",
        )
        None
      }
      Failed(reason) => {
        problems.push(
          "Failed resolving workspace root for product bundle confinement: \{reason}",
        )
        None
      }
    }
    let mount_roots : Map[@app.SourceId, FolderPath] = Map([])
    resolve_mount_roots(kb_mounts(sources), 0, mount_roots, problems).then(_ => {
      let bundles = kb_bundles_of(sources)
      let all_roots_arr : Array[FolderPath] = bundles.map(b => b.path)
      let all_roots = ReadOnlyArray::from_array(all_roots_arr)
      let loaded : Array[LoadedKbBundle] = []
      load_kb_bundles(
        bundles, real_root_opt, mount_roots, all_roots, 0, loaded, problems,
      ).then(_ => {
        read_committed_kb_files(workspace_root, 0, []).map(config_files => {
          let merged_disabled : Array[@okf.RuleName] = []
          let merged_severities : Array[(@okf.RuleName, @okf.Severity)] = []
          match parse_committed_project_kb_settings(config_files[:]) {
            Loaded(settings~, ..) => {
              for r in settings.disabled {
                merged_disabled.push(r)
              }
              for pair in settings.severities {
                merged_severities.push(pair)
              }
            }
            Failed(..) => ()
          }
          for r in disabled_rules {
            merged_disabled.push(r)
          }
          for pair in severity_overrides {
            merged_severities.push(pair)
          }
          let okf_bundles : Array[@okf.Bundle] = []
          let label_map : Map[@okf.BundleLabel, String] = Map([])
          let access_map : Map[@okf.BundleLabel, @app.SourceAccess] = Map([])
          for item in loaded {
            if item.bundle is Some(b) {
              okf_bundles.push(b)
              label_map[item.label] = stable_bundle_label_of(
                item.source,
                sources,
              )
              access_map[item.label] = item.source.access
            }
          }
          let knowledge = @okf.Knowledge(okf_bundles)
          project_products_from_knowledge(
            workspace_id,
            knowledge,
            lbl => label_map.get(lbl).unwrap_or(lbl.to_string()),
            lbl => access_map.get(lbl).unwrap_or(ReadOnly),
            disabled_rules=ReadOnlyArray::from_array(merged_disabled),
            severity_overrides=ReadOnlyArray::from_array(merged_severities),
            problems=ReadOnlyArray::from_array(problems),
          )
        })
      })
    })
  })
}
