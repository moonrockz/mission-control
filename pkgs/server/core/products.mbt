// Pure workspace product projection and `inspect_workspace_products` inquiry
// (design PRD-1).
//
// Reuses the bounded bundle loader of `pkgs/server/core/knowledge.mbt`
// (symlink confinement, file limits, container-scoped store roots) and the
// shared resolution helpers of `moonrockz/mission-control-knowledge/product`.

///|
/// True when `key` is a built-in OKF concept/bundle key or a core
/// `ProductProfile` vocabulary key (excluded from custom `attributes`).
fn is_standard_product_key(key : String) -> Bool {
  if @okf.okf_concept_keys.contains(key) || @okf.okf_bundle_keys.contains(key) {
    return true
  }
  let profile : &@knowledge.Profile = @product.ProductProfile()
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
          out.push({ key, value: trimmed, is_scalar: true, })
        }
      }
      Seq(_) | Mapping(_) =>
        out.push({
          key,
          value: okf_value_to_canonical_json(value).stringify(),
          is_scalar: false,
        })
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
        preamble: ch.preamble,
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
        preamble: charter.preamble,
        why_it_exists: charter.why_it_exists,
        who_it_serves: charter.who_it_serves,
        what_it_does_not_do: charter.what_it_does_not_do,
      })
    BrokenLink(..) | EmptyInline | EmptyLinked(..) | Missing => Missing
  }
}

///|
/// The exact type of a document for a reply: the IRI and the label of its
/// declared subtype. A document of a built-in type has none.
fn wire_declared_type(
  doc : @okf.Document,
  types~ : @types.TypeIndex,
) -> @app.DeclaredType? {
  @product.declared_type(doc, types).map(declared => {
    iri: declared.iri(),
    label: declared.label(),
  })
}

///|
fn requirement_doc_of(
  stable_bundle : String,
  doc : @okf.Document,
  types~ : @types.TypeIndex,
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
    declared_type: wire_declared_type(doc, types~),
  }
}

///|
fn connections_of(
  knowledge : @okf.Knowledge,
  bundle : @okf.Bundle,
  doc : @okf.Document,
  stable_label_of : (@okf.BundleLabel) -> String,
  types~ : @types.TypeIndex,
) -> ReadOnlyArray[@app.ResourceConnection] {
  let out : Array[@app.ResourceConnection] = []
  for conn in @product.parse_connections(doc) {
    let wire : @app.ResourceConnection = match
      @product.resolve_path_ref(knowledge, bundle, doc, conn.target) {
      Some((tb, td)) => {
        let target_kind : @app.ConnectionTargetKind = if @product.is_archived(
            td,
          ) {
          Unresolved
        } else {
          match @product.doc_type(td, types~) {
            Some(Product | ProductSuite) => Product
            Some(Component) => Component
            _ => Unresolved
          }
        }
        {
          target_title: td.display_title(),
          target_bundle: stable_label_of(tb.label()),
          target_path: td.path().to_string(),
          target_kind,
          relation: conn.relation,
          protocol: conn.protocol,
          description: conn.description,
          from_depends_on: conn.from_depends_on,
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
          from_depends_on: conn.from_depends_on,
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
  severity : @knowledge.Severity,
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
  disabled_rules~ : ReadOnlyArray[@knowledge.RuleName] = [],
  severity_overrides~ : ReadOnlyArray[
    (@knowledge.RuleName, @knowledge.Severity),
  ] = [],
  problems~ : ReadOnlyArray[String] = [],
  fingerprint_of~ : (@okf.BundleLabel, @okf.BundlePath) -> String? = (_, _) => {
    None
  },
  trashed_items~ : ReadOnlyArray[@app.TrashedProductEntry] = [],
  writable_bundles~ : ReadOnlyArray[String] = [],
  policy_config~ : WorkspacePolicyConfig = {
    baseline: default_policy_baseline_rule(),
    activities: [],
    problems: [],
  },
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> @app.WorkspaceProducts {
  // 1. Validate with `ProductProfile` rules and apply workspace PolicyLayer
  //    disabled rules and severity overrides.
  let profile : &@knowledge.Profile = @product.ProductProfile(types~)
  let val_cfg = @knowledge.ValidationConfig::ValidationConfig(
    overrides=severity_overrides[:],
    disabled=disabled_rules[:],
  )
  let clock = @okf.FixedClock::FixedClock(@okf.Instant::of_millis(0L))
  let report = @knowledge.validate(knowledge, [], clock, config=val_cfg, profiles=[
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

  // 2. Index active and archived products/suites, components, capabilities,
  //    and requirements documents.
  let product_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([])
  let archived_product_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([],
  )
  let component_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([])
  let archived_component_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([],
  )
  let capability_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([])
  let archived_capability_docs : Map[@okf.DocKey, (@okf.Bundle, @okf.Document)] = Map([],
  )
  let req_docs : Array[(@okf.Bundle, @okf.Document)] = []
  for pair in knowledge.concepts() {
    let (bundle, doc) = pair
    let key = @okf.DocKey::of(bundle, doc)
    let archived = @product.is_archived(doc)
    match @product.doc_type(doc, types~) {
      Some(Product | ProductSuite) =>
        if archived {
          archived_product_docs[key] = (bundle, doc)
        } else {
          product_docs[key] = (bundle, doc)
        }
      Some(Component) =>
        if archived {
          archived_component_docs[key] = (bundle, doc)
        } else {
          component_docs[key] = (bundle, doc)
        }
      Some(Capability) =>
        if archived {
          archived_capability_docs[key] = (bundle, doc)
        } else {
          capability_docs[key] = (bundle, doc)
        }
      Some(Requirements) => if !archived { req_docs.push((bundle, doc)) }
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
                requirement_doc_of(stable_label_of(tb.label()), td, types~),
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
    let req_wire = requirement_doc_of(
      stable_label_of(bundle.label()),
      rdoc,
      types~,
    )
    let meta = rdoc.metadata()
    let mut attached = false
    match meta.text("component") {
      Some(raw) if raw.trim().length() > 0 =>
        match @product.resolve_path_ref(knowledge, bundle, rdoc, raw) {
          Some((tb, td)) if @product.doc_type(td, types~) == Some(Component) => {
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
            Some((tb, td)) if @product.doc_type(td, types~)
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
      match @product.resolve_enclosing_component(bundle, rdoc, types~) {
        Some(ckey) => add_req(ckey, req_wire)
        None =>
          if @product.resolve_enclosing_product(bundle, rdoc, types~)
            is Some(pkey) {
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
          Some((tb, td)) if !@product.is_archived(td) &&
            @product.doc_type(td, types~) is Some(Product | ProductSuite) => {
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
      None => @product.resolve_enclosing_suite(bundle, doc, types~)
    }
    if resolved_suite is Some(sk) {
      suite_of[key] = sk
      add_member(sk, key)
    }
    match meta.get("products") {
      Some(val) =>
        for raw in val.as_texts() {
          match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
            Some((tb, td)) if !@product.is_archived(td) &&
              @product.doc_type(td, types~) is Some(Product | ProductSuite) => {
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

  // 5. Collect policy rules, declared classifications, and single-owner
  //    component ownership.
  let selector_id_of = (bundle : @okf.Bundle, doc : @okf.Document) => {
    stable_doc_selector_id(
      stable_label_of(bundle.label()),
      doc.path().to_string(),
    )
  }
  let selector_id_of_key = (k : @okf.DocKey) => {
    match product_docs.get(k) {
      Some((b, d)) => Some(selector_id_of(b, d))
      None =>
        match component_docs.get(k) {
          Some((b, d)) => Some(selector_id_of(b, d))
          None =>
            match capability_docs.get(k) {
              Some((b, d)) => Some(selector_id_of(b, d))
              None => None
            }
        }
    }
  }
  let all_policy_rules : Array[@product.PolicyRule] = []
  for r in policy_config.all_rules() {
    all_policy_rules.push(r)
  }
  let class_by_key : Map[@okf.DocKey, @product.DeclaredRiskClassification] = Map([],
  )
  for entry in product_docs {
    let (key, (bundle, doc)) = entry
    let sel_id = selector_id_of(bundle, doc)
    let is_suite = @product.doc_type(doc, types~) == Some(ProductSuite)
    let auth : @product.AuthorityScope = if is_suite {
      SuiteAuthority(sel_id)
    } else {
      ProductAuthority(sel_id)
    }
    let base_sel : @product.PolicySelector = if is_suite {
      { ..@product.PolicySelector::any(), suite: Some(sel_id), }
    } else {
      { ..@product.PolicySelector::any(), product: Some(sel_id), }
    }
    for
      r in @product.parse_risk_policy_rules(
        doc,
        authority=auth,
        base_selector=base_sel,
        id_prefix=sel_id,
      ) {
      all_policy_rules.push(r)
    }
    if @product.parse_risk_classification(doc, authority=auth) is Some(cls) {
      class_by_key[key] = cls
    }
  }
  for entry in component_docs {
    let (key, (bundle, doc)) = entry
    let sel_id = selector_id_of(bundle, doc)
    let auth : @product.AuthorityScope = ComponentAuthority(sel_id)
    let base_sel : @product.PolicySelector = {
      ..@product.PolicySelector::any(),
      component: Some(sel_id),
    }
    for
      r in @product.parse_risk_policy_rules(
        doc,
        authority=auth,
        base_selector=base_sel,
        id_prefix=sel_id,
      ) {
      all_policy_rules.push(r)
    }
    if @product.parse_risk_classification(doc, authority=auth) is Some(cls) {
      class_by_key[key] = cls
    }
  }
  for entry in capability_docs {
    let (key, (bundle, doc)) = entry
    let sel_id = selector_id_of(bundle, doc)
    let auth : @product.AuthorityScope = CapabilityAuthority(sel_id)
    let base_sel : @product.PolicySelector = {
      ..@product.PolicySelector::any(),
      capability: Some(sel_id),
    }
    for
      r in @product.parse_risk_policy_rules(
        doc,
        authority=auth,
        base_selector=base_sel,
        id_prefix=sel_id,
      ) {
      all_policy_rules.push(r)
    }
    if @product.parse_risk_classification(doc, authority=auth) is Some(cls) {
      class_by_key[key] = cls
    }
  }
  let rules_ro = ReadOnlyArray::from_array(all_policy_rules)

  // Determine single owner for every active component before projecting.
  let owner_of_component : Map[@okf.DocKey, @okf.DocKey] = Map([])
  for entry in component_docs {
    let (key, (bundle, doc)) = entry
    match @product.resolve_component_product(knowledge, bundle, doc, types~) {
      Ok(Some(owner_key)) if product_docs.contains(owner_key) =>
        owner_of_component[key] = owner_key
      _ => ()
    }
  }

  // Project components and group them strictly by owning product or standalone.
  let components_by_product : Map[@okf.DocKey, Array[@app.DeclaredComponent]] = Map([],
  )
  let standalone_components : Array[@app.DeclaredComponent] = []
  let component_source_paths : Map[@okf.DocKey, ReadOnlyArray[String]] = Map([])
  let component_suite_id : Map[@okf.DocKey, String] = Map([])
  let component_product_id : Map[@okf.DocKey, String] = Map([])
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
    let sel_id = stable_doc_selector_id(bl, dp)
    let resolved_ch = @product.resolve_charter(knowledge, bundle, doc, types~)
    let reqs = reqs_by_owner.get(key).unwrap_or([])
    reqs.sort_by(@app.ProductRequirementDoc::compare)
    let src_paths = @product.declared_source_paths(doc)
    component_source_paths[key] = src_paths
    let (suite_opt, prod_opt) : (String?, String?) = match
      owner_of_component.get(key) {
      Some(owner_key) =>
        match product_docs.get(owner_key) {
          Some((ob, od)) =>
            if @product.doc_type(od, types~) == Some(ProductSuite) {
              (Some(selector_id_of(ob, od)), None)
            } else {
              let s_opt = suite_of.get(owner_key).bind(selector_id_of_key)
              (s_opt, Some(selector_id_of(ob, od)))
            }
          None => (None, None)
        }
      None => (None, None)
    }
    if suite_opt is Some(sid) {
      component_suite_id[key] = sid
    }
    if prod_opt is Some(pid) {
      component_product_id[key] = pid
    }
    let classes : Array[@product.DeclaredRiskClassification] = []
    if class_by_key.get(key) is Some(cls) {
      classes.push(cls)
    }
    let eval = @product.evaluate_policy(rules_ro, {
      suite: suite_opt,
      product: prod_opt,
      component: Some(sel_id),
      capability: None,
      source_paths: src_paths,
      activity: None,
      classifications: ReadOnlyArray::from_array(classes),
    })
    let comp : @app.DeclaredComponent = {
      title: doc.display_title(),
      description: doc.metadata().description().unwrap_or(""),
      bundle_label: bl,
      document_path: dp,
      access: access_of(bundle.label()),
      document_fingerprint: fingerprint_of(bundle.label(), doc.path()),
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
      source_paths: src_paths,
      attributes: extract_custom_attributes(doc),
      charter: charter_status_of_resolved(resolved_ch, stable_label_of),
      requirements: ReadOnlyArray::from_array(reqs),
      connections: connections_of(
        knowledge,
        bundle,
        doc,
        stable_label_of,
        types~,
      ),
      policy: Some(policy_summary_of_evaluation(eval)),
      problem_count: charter_problem_count(bl, dp, resolved_ch),
      declared_type: wire_declared_type(doc, types~),
    }
    match owner_of_component.get(key) {
      Some(owner_key) =>
        match components_by_product.get(owner_key) {
          Some(list) => list.push(comp)
          None => components_by_product[owner_key] = [comp]
        }
      None => standalone_components.push(comp)
    }
  }
  standalone_components.sort_by(@app.DeclaredComponent::compare)

  // 5b. Project active capabilities and compute shared component references
  //     for member products without duplicating ownership in `components`.
  let cap_comp_keys_by_cap : Map[@okf.DocKey, Array[@okf.DocKey]] = Map([])
  let comp_ref_of_key = (k : @okf.DocKey) => {
    match component_docs.get(k) {
      Some((b, d)) =>
        Some(@app.ProductRef::{
          title: d.display_title(),
          bundle_label: stable_label_of(b.label()),
          document_path: d.path().to_string(),
        })
      None => None
    }
  }
  let capabilities : Array[@app.DeclaredCapability] = []
  for entry in capability_docs {
    let (key, (bundle, doc)) = entry
    let bl = stable_label_of(bundle.label())
    let dp = doc.path().to_string()
    let sel_id = stable_doc_selector_id(bl, dp)
    let resolved_comp_keys : Array[@okf.DocKey] = []
    let resolved_comp_refs : Array[@app.ProductRef] = []
    let combined_sources : Array[String] = []
    let cap_own_sources : Array[String] = []
    for sp in @product.declared_source_paths(doc) {
      if !cap_own_sources.contains(sp) {
        cap_own_sources.push(sp)
      }
      if !combined_sources.contains(sp) {
        combined_sources.push(sp)
      }
    }
    cap_own_sources.sort_by(code_point_compare)
    let cap_own_classes : Array[@product.DeclaredRiskClassification] = []
    if class_by_key.get(key) is Some(cls) {
      cap_own_classes.push(cls)
    }
    let cap_targets : Array[@product.PolicyTarget] = []
    for raw in @product.capability_component_refs(doc) {
      match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
        Some((tb, td)) if !@product.is_archived(td) &&
          @product.doc_type(td, types~) == Some(Component) => {
          let ck = @okf.DocKey::of(tb, td)
          let c_bl = stable_label_of(tb.label())
          let c_dp = td.path().to_string()
          let c_sel_id = stable_doc_selector_id(c_bl, c_dp)
          if !resolved_comp_keys.contains(ck) {
            resolved_comp_keys.push(ck)
          }
          let r : @app.ProductRef = {
            title: td.display_title(),
            bundle_label: c_bl,
            document_path: c_dp,
          }
          if !resolved_comp_refs.contains(r) {
            resolved_comp_refs.push(r)
          }
          let comp_sources = component_source_paths.get(ck).unwrap_or([])
          let target_sources = cap_own_sources.copy()
          for sp in comp_sources {
            if !combined_sources.contains(sp) {
              combined_sources.push(sp)
            }
            if !target_sources.contains(sp) {
              target_sources.push(sp)
            }
          }
          target_sources.sort_by(code_point_compare)
          let comp_classes : Array[@product.DeclaredRiskClassification] = match
            class_by_key.get(ck) {
            Some(cls) => [cls]
            None => cap_own_classes.copy()
          }
          cap_targets.push({
            suite: component_suite_id.get(ck),
            product: component_product_id.get(ck),
            component: Some(c_sel_id),
            capability: Some(sel_id),
            source_paths: ReadOnlyArray::from_array(target_sources),
            activity: None,
            classifications: ReadOnlyArray::from_array(comp_classes),
          })
        }
        _ => ()
      }
    }
    cap_comp_keys_by_cap[key] = resolved_comp_keys
    resolved_comp_refs.sort_by(@app.ProductRef::compare)
    combined_sources.sort_by(code_point_compare)
    if cap_targets.is_empty() || !cap_own_classes.is_empty() {
      cap_targets.push({
        suite: None,
        product: None,
        component: None,
        capability: Some(sel_id),
        source_paths: ReadOnlyArray::from_array(combined_sources),
        activity: None,
        classifications: ReadOnlyArray::from_array(cap_own_classes),
      })
    }
    let linked_docs : Array[@app.ProductRef] = []
    match doc.metadata().get("requirements") {
      Some(val) =>
        for raw in val.as_texts() {
          match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
            Some((tb, td)) => {
              let r : @app.ProductRef = {
                title: td.display_title(),
                bundle_label: stable_label_of(tb.label()),
                document_path: td.path().to_string(),
              }
              if !linked_docs.contains(r) {
                linked_docs.push(r)
              }
            }
            None => ()
          }
        }
      None => ()
    }
    linked_docs.sort_by(@app.ProductRef::compare)
    let cap_eval = @product.evaluate_policy_across_targets(
      rules_ro,
      ReadOnlyArray::from_array(cap_targets),
    )
    capabilities.push({
      title: doc.display_title(),
      description: doc.metadata().description().unwrap_or(""),
      bundle_label: bl,
      document_path: dp,
      access: access_of(bundle.label()),
      availability: @product.capability_availability(doc).map(
        wire_capability_availability,
      ),
      components: ReadOnlyArray::from_array(resolved_comp_refs),
      source_paths: ReadOnlyArray::from_array(combined_sources),
      linked_documents: ReadOnlyArray::from_array(linked_docs),
      attributes: extract_custom_attributes(doc),
      policy: Some(policy_summary_of_evaluation(cap_eval)),
      problem_count: problem_counts_by_doc.get((bl, dp)).unwrap_or(0),
      declared_type: wire_declared_type(doc, types~),
    })
  }
  capabilities.sort_by(@app.DeclaredCapability::compare)

  // Compute `shared_components` for each product: suite-owned components
  // referenced by the product's connections, its owned components' connections,
  // or capabilities that span both an owned component and a suite-owned
  // component. Never duplicates ownership in `components`.
  let shared_refs_by_product : Map[@okf.DocKey, Array[@app.ProductRef]] = Map([])
  let add_shared = (prod_key : @okf.DocKey, comp_key : @okf.DocKey) => {
    if owner_of_component.get(comp_key) == Some(prod_key) {
      return
    }
    guard comp_ref_of_key(comp_key) is Some(r) else { return }
    match shared_refs_by_product.get(prod_key) {
      Some(list) => if !list.contains(r) { list.push(r) }
      None => shared_refs_by_product[prod_key] = [r]
    }
  }
  // 1) Capabilities that reference both an owned component of P and a suite-owned
  //    component of P's suite.
  for entry in cap_comp_keys_by_cap {
    let comp_keys = entry.1
    for ck in comp_keys {
      if owner_of_component.get(ck) is Some(owner_key) &&
        product_docs.get(owner_key) is Some((_, od)) &&
        @product.doc_type(od, types~) == Some(Product) {
        let p_suite = suite_of.get(owner_key)
        for other_ck in comp_keys {
          if other_ck == ck {
            continue
          }
          if p_suite is Some(sk) && owner_of_component.get(other_ck) == Some(sk) {
            add_shared(owner_key, other_ck)
          }
        }
      }
    }
  }
  // 2) Direct connections from a product or its owned components to a
  //    suite-owned component of that product's suite.
  for entry in product_docs {
    let (pkey, (bundle, doc)) = entry
    guard @product.doc_type(doc, types~) == Some(Product) &&
      suite_of.get(pkey) is Some(sk) else {
      continue
    }
    for conn in @product.parse_connections(doc) {
      if @product.resolve_path_ref(knowledge, bundle, doc, conn.target)
        is Some((tb, td)) {
        let tk = @okf.DocKey::of(tb, td)
        if owner_of_component.get(tk) == Some(sk) {
          add_shared(pkey, tk)
        }
      }
    }
  }
  for entry in component_docs {
    let (ck, (bundle, doc)) = entry
    guard owner_of_component.get(ck) is Some(pkey) &&
      suite_of.get(pkey) is Some(sk) else {
      continue
    }
    for conn in @product.parse_connections(doc) {
      if @product.resolve_path_ref(knowledge, bundle, doc, conn.target)
        is Some((tb, td)) {
        let tk = @okf.DocKey::of(tb, td)
        if owner_of_component.get(tk) == Some(sk) {
          add_shared(pkey, tk)
        }
      }
    }
  }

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
    let sel_id = stable_doc_selector_id(bl, dp)
    let kind : @app.ProductKind = match @product.doc_type(doc, types~) {
      Some(ProductSuite) => Suite
      _ => Product
    }
    let resolved_ch = @product.resolve_charter(knowledge, bundle, doc, types~)
    let reqs = reqs_by_owner.get(key).unwrap_or([])
    reqs.sort_by(@app.ProductRequirementDoc::compare)
    let comps = components_by_product.get(key).unwrap_or([])
    comps.sort_by(@app.DeclaredComponent::compare)
    let shared_refs = shared_refs_by_product.get(key).unwrap_or([])
    shared_refs.sort_by(@app.ProductRef::compare)
    let member_refs : Array[@app.ProductRef] = []
    for mk in members_of.get(key).unwrap_or([]) {
      if ref_of_key(mk) is Some(r) {
        member_refs.push(r)
      }
    }
    member_refs.sort_by(@app.ProductRef::compare)
    let src_paths = @product.declared_source_paths(doc)
    let classes : Array[@product.DeclaredRiskClassification] = []
    if class_by_key.get(key) is Some(cls) {
      classes.push(cls)
    }
    let (suite_sel, prod_sel) : (String?, String?) = match kind {
      Suite => (Some(sel_id), None)
      Product => (suite_of.get(key).bind(selector_id_of_key), Some(sel_id))
    }
    let prod_eval = @product.evaluate_policy(rules_ro, {
      suite: suite_sel,
      product: prod_sel,
      component: None,
      capability: None,
      source_paths: src_paths,
      activity: None,
      classifications: ReadOnlyArray::from_array(classes),
    })
    products.push({
      kind,
      title: doc.display_title(),
      description: doc.metadata().description().unwrap_or(""),
      bundle_label: bl,
      document_path: dp,
      access: access_of(bundle.label()),
      document_fingerprint: fingerprint_of(bundle.label(), doc.path()),
      version: clean_meta_opt(doc, "version"),
      versioning_strategy: clean_meta_opt(doc, "versioning_strategy").bind(
        @app.VersioningStrategy::of_text,
      ),
      lifecycle: clean_meta_opt(doc, "lifecycle").bind(
        @app.ProductLifecycle::of_text,
      ),
      owner: clean_meta_opt(doc, "owner"),
      repositories: extract_repositories(doc),
      source_paths: src_paths,
      tags: extract_tags(doc),
      suite: suite_of.get(key).bind(ref_of_key),
      member_products: ReadOnlyArray::from_array(member_refs),
      attributes: extract_custom_attributes(doc),
      charter: charter_status_of_resolved(resolved_ch, stable_label_of),
      requirements: ReadOnlyArray::from_array(reqs),
      connections: connections_of(
        knowledge,
        bundle,
        doc,
        stable_label_of,
        types~,
      ),
      components: ReadOnlyArray::from_array(comps),
      shared_components: ReadOnlyArray::from_array(shared_refs),
      policy: Some(policy_summary_of_evaluation(prod_eval)),
      problem_count: charter_problem_count(bl, dp, resolved_ch),
      declared_type: wire_declared_type(doc, types~),
    })
  }
  products.sort_by(@app.DeclaredProduct::compare)

  // 7. Project archived products/suites and archived components.
  let project_archived = (
    bundle : @okf.Bundle,
    doc : @okf.Document,
    kind : @app.ProductResourceKind,
  ) => {
    let bl = stable_label_of(bundle.label())
    let dp = doc.path().to_string()
    let resolved_ch = @product.resolve_charter(knowledge, bundle, doc, types~)
    let explicit_reqs : Array[@app.ProductRequirementDoc] = []
    match doc.metadata().get("requirements") {
      Some(val) =>
        for raw in val.as_texts() {
          match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
            Some((tb, td)) => {
              let req = requirement_doc_of(
                stable_label_of(tb.label()),
                td,
                types~,
              )
              if !explicit_reqs.contains(req) {
                explicit_reqs.push(req)
              }
            }
            None => ()
          }
        }
      None => ()
    }
    explicit_reqs.sort_by(@app.ProductRequirementDoc::compare)
    let suite_ref : @app.ProductRef? = match clean_meta_opt(doc, "suite") {
      Some(raw) =>
        match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
          Some((tb, td)) =>
            Some({
              title: td.display_title(),
              bundle_label: stable_label_of(tb.label()),
              document_path: td.path().to_string(),
            })
          None => None
        }
      None => None
    }
    let members : Array[@app.ProductRef] = []
    match doc.metadata().get("products") {
      Some(val) =>
        for raw in val.as_texts() {
          match @product.resolve_path_ref(knowledge, bundle, doc, raw) {
            Some((tb, td)) => {
              let r : @app.ProductRef = {
                title: td.display_title(),
                bundle_label: stable_label_of(tb.label()),
                document_path: td.path().to_string(),
              }
              if !members.contains(r) {
                members.push(r)
              }
            }
            None => ()
          }
        }
      None => ()
    }
    members.sort_by(@app.ProductRef::compare)
    let fp = fingerprint_of(bundle.label(), doc.path()).unwrap_or("")
    @app.ArchivedProductResource::{
      kind,
      title: doc.display_title(),
      description: doc.metadata().description().unwrap_or(""),
      bundle_label: bl,
      document_path: dp,
      access: access_of(bundle.label()),
      document_fingerprint: fp,
      version: clean_meta_opt(doc, "version"),
      versioning_strategy: clean_meta_opt(doc, "versioning_strategy").bind(
        @app.VersioningStrategy::of_text,
      ),
      lifecycle: clean_meta_opt(doc, "lifecycle").bind(
        @app.ProductLifecycle::of_text,
      ),
      owner: clean_meta_opt(doc, "owner"),
      component_kind: match kind {
        Component => clean_meta_opt(doc, "kind")
        Product | Suite => None
      },
      archived_at: clean_meta_opt(doc, "archived_at"),
      archived_note: clean_meta_opt(doc, "archived_note"),
      suite: suite_ref,
      member_products: ReadOnlyArray::from_array(members),
      attributes: extract_custom_attributes(doc),
      charter: charter_status_of_resolved(resolved_ch, stable_label_of),
      requirements: ReadOnlyArray::from_array(explicit_reqs),
      connections: connections_of(
        knowledge,
        bundle,
        doc,
        stable_label_of,
        types~,
      ),
      declared_type: wire_declared_type(doc, types~),
    }
  }
  let archived_products : Array[@app.ArchivedProductResource] = []
  for entry in archived_product_docs {
    let (_, (bundle, doc)) = entry
    let kind : @app.ProductResourceKind = match @product.doc_type(doc, types~) {
      Some(ProductSuite) => Suite
      _ => Product
    }
    archived_products.push(project_archived(bundle, doc, kind))
  }
  archived_products.sort_by(@app.ArchivedProductResource::compare)
  let archived_components : Array[@app.ArchivedProductResource] = []
  for entry in archived_component_docs {
    let (_, (bundle, doc)) = entry
    archived_components.push(project_archived(bundle, doc, Component))
  }
  archived_components.sort_by(@app.ArchivedProductResource::compare)

  let archived_capabilities : Array[@app.ArchivedCapability] = []
  for entry in archived_capability_docs {
    let (_, (bundle, doc)) = entry
    archived_capabilities.push({
      title: doc.display_title(),
      description: doc.metadata().description().unwrap_or(""),
      bundle_label: stable_label_of(bundle.label()),
      document_path: doc.path().to_string(),
      access: access_of(bundle.label()),
      availability: @product.capability_availability(doc).map(
        wire_capability_availability,
      ),
      archived_at: clean_meta_opt(doc, "archived_at"),
      archived_note: clean_meta_opt(doc, "archived_note"),
      declared_type: wire_declared_type(doc, types~),
    })
  }
  archived_capabilities.sort_by(@app.ArchivedCapability::compare)

  let all_problems : Array[String] = []
  for p in problems {
    all_problems.push(p)
  }
  for p in policy_config.problems {
    if !all_problems.contains(p) {
      all_problems.push(p)
    }
  }

  Available({
    workspace: workspace_id,
    products: ReadOnlyArray::from_array(products),
    standalone_components: ReadOnlyArray::from_array(standalone_components),
    capabilities: ReadOnlyArray::from_array(capabilities),
    archived_products: ReadOnlyArray::from_array(archived_products),
    archived_components: ReadOnlyArray::from_array(archived_components),
    archived_capabilities: ReadOnlyArray::from_array(archived_capabilities),
    baseline_policy: Some(evaluate_baseline_policy(policy_config)),
    trashed_items,
    writable_bundles,
    findings: ReadOnlyArray::from_array(wire_findings),
    problems: ReadOnlyArray::from_array(all_problems),
  })
}

///|
/// One loaded workspace or mounted OKF bundle with its physical file paths and
/// store-root metadata.
pub(all) struct LoadedProductBundleEntry {
  source : DomainBundleSource
  label : @okf.BundleLabel
  stable_label : String
  store_prefix : String
  store_root : @okf.StoreDir
  bundle : @okf.Bundle
  files : ReadOnlyArray[(String, FolderPath, String)]
}

///|
/// Loaded workspace product bundles, physical document paths (for raw-byte
/// fingerprinting before lossy UTF-8 decode), writable local bundle labels, and
/// merged policy overrides.
pub(all) struct LoadedWorkspaceProducts {
  knowledge : @okf.Knowledge
  bundles : ReadOnlyArray[LoadedProductBundleEntry]
  label_map : Map[@okf.BundleLabel, String]
  access_map : Map[@okf.BundleLabel, @app.SourceAccess]
  file_paths : Map[(@okf.BundleLabel, String), FolderPath]
  text_fingerprints : Map[(@okf.BundleLabel, String), String]
  writable_bundles : ReadOnlyArray[String]
  disabled_rules : ReadOnlyArray[@knowledge.RuleName]
  severity_overrides : ReadOnlyArray[(@knowledge.RuleName, @knowledge.Severity)]
  policy_config : WorkspacePolicyConfig
  problems : ReadOnlyArray[String]
  /// The types that the workspace declares. They give the built-in type of a
  /// document with a declared type.
  types : @types.TypeIndex
}

///|
/// Pure `Inquiry` loading all available OKF bundles of a workspace with
/// physical paths and merged `PolicyLayer` settings. `types` has the declared
/// types of the workspace when the caller already read them.
pub fn load_workspace_product_bundles(
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  disabled_rules~ : ReadOnlyArray[@knowledge.RuleName] = [],
  severity_overrides~ : ReadOnlyArray[
    (@knowledge.RuleName, @knowledge.Severity),
  ] = [],
  types? : @types.TypeIndex,
) -> Inquiry[LoadedWorkspaceProducts] {
  let declared = match types {
    Some(types) => Done(types)
    None => load_declared_types(workspace_root, sources)
  }
  declared.then(types => {
    load_product_bundles_with_types(
      workspace_root,
      sources,
      disabled_rules~,
      severity_overrides~,
      types~,
    )
  })
}

///|
fn load_product_bundles_with_types(
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  disabled_rules~ : ReadOnlyArray[@knowledge.RuleName],
  severity_overrides~ : ReadOnlyArray[
    (@knowledge.RuleName, @knowledge.Severity),
  ],
  types~ : @types.TypeIndex,
) -> Inquiry[LoadedWorkspaceProducts] {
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
        read_workspace_layered_config_files(workspace_root).map(layered_files => {
          let committed_only : Array[(String, String)] = layered_files
            .iter()
            .filter(pair => committed_project_config_files.contains(pair.0))
            .collect()
          let policy_config = parse_workspace_policy_config(layered_files[:])
          let merged_disabled : Array[@knowledge.RuleName] = []
          let merged_severities : Array[
            (@knowledge.RuleName, @knowledge.Severity),
          ] = []
          match parse_committed_project_kb_settings(committed_only[:]) {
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
          let entries : Array[LoadedProductBundleEntry] = []
          let label_map : Map[@okf.BundleLabel, String] = Map([])
          let access_map : Map[@okf.BundleLabel, @app.SourceAccess] = Map([])
          let file_paths : Map[(@okf.BundleLabel, String), FolderPath] = Map([])
          let text_fingerprints : Map[(@okf.BundleLabel, String), String] = Map([],
          )
          let writable : Array[String] = []
          for item in loaded {
            if item.bundle is Some(b) {
              let stable_label = stable_bundle_label_of(item.source, sources)
              okf_bundles.push(b)
              label_map[item.label] = stable_label
              access_map[item.label] = item.source.access
              entries.push({
                source: item.source,
                label: item.label,
                stable_label,
                store_prefix: item.store_prefix,
                store_root: item.store_root,
                bundle: b,
                files: item.files,
              })
              if item.source.container is Workspace &&
                item.source.access is ReadWrite &&
                item.source.status is Available {
                if !writable.contains(stable_label) {
                  writable.push(stable_label)
                }
              }
              for f in item.files {
                let (doc_path, real_fp, text) = f
                file_paths[(item.label, doc_path)] = real_fp
                text_fingerprints[(item.label, doc_path)] = raw_byte_fingerprint(
                  @utf8.encode(text),
                )
              }
            }
          }
          writable.sort_by(code_point_compare)
          {
            knowledge: @okf.Knowledge(okf_bundles),
            bundles: ReadOnlyArray::from_array(entries),
            label_map,
            access_map,
            file_paths,
            text_fingerprints,
            writable_bundles: ReadOnlyArray::from_array(writable),
            disabled_rules: ReadOnlyArray::from_array(merged_disabled),
            severity_overrides: ReadOnlyArray::from_array(merged_severities),
            policy_config,
            problems: ReadOnlyArray::from_array(problems),
            types,
          }
        })
      })
    })
  })
}

///|
/// Dedicated loader for hub product write and lifecycle handlers (design
/// `SRV-AUTH-1`), avoiding direct calls to `inspect_workspace_products(`
/// outside the `AnalysisExecutor` boundary.
pub fn load_local_writable_product_bundles(
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  disabled_rules~ : ReadOnlyArray[@knowledge.RuleName] = [],
  severity_overrides~ : ReadOnlyArray[
    (@knowledge.RuleName, @knowledge.Severity),
  ] = [],
) -> Inquiry[LoadedWorkspaceProducts] {
  load_workspace_product_bundles(
    workspace_root,
    sources,
    disabled_rules~,
    severity_overrides~,
  )
}

///|
/// Projects a `WorkspaceProducts` reply from `LoadedWorkspaceProducts`,
/// preferring shell-computed raw-byte `raw_fingerprints` over decoded text
/// fingerprints and merging shell-validated `trashed_items` and `extra_problems`.
pub fn project_loaded_workspace_products(
  workspace_id : @app.WorkspaceId,
  loaded : LoadedWorkspaceProducts,
  associations~ : Bool = false,
  raw_fingerprints~ : Map[(@okf.BundleLabel, String), String] = Map([]),
  trashed_items~ : ReadOnlyArray[@app.TrashedProductEntry] = [],
  extra_problems~ : ReadOnlyArray[String] = [],
) -> @app.WorkspaceProducts {
  let all_problems : Array[String] = []
  for p in loaded.problems {
    all_problems.push(p)
  }
  for p in extra_problems {
    if !all_problems.contains(p) {
      all_problems.push(p)
    }
  }
  project_products_from_knowledge(
    workspace_id,
    loaded.knowledge,
    lbl => loaded.label_map.get(lbl).unwrap_or(lbl.to_string()),
    lbl => loaded.access_map.get(lbl).unwrap_or(ReadOnly),
    // Setup needs every dropped edge even if Studio hides the corresponding
    // lint rule. Keep ordinary Studio and policy reports unchanged.
    disabled_rules=if associations {
      loaded.disabled_rules.filter(rule => {
        !(rule.to_string()
        is ("product-invalid-suite" | "component-missing-product"))
      })
    } else {
      loaded.disabled_rules
    },
    severity_overrides=loaded.severity_overrides,
    problems=ReadOnlyArray::from_array(all_problems),
    fingerprint_of=(lbl, doc_path) => {
      let key = (lbl, doc_path.to_string())
      match raw_fingerprints.get(key) {
        Some(fp) => Some(fp)
        None => loaded.text_fingerprints.get(key)
      }
    },
    trashed_items~,
    writable_bundles=loaded.writable_bundles,
    policy_config=loaded.policy_config,
    types=loaded.types,
  )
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
  disabled_rules~ : ReadOnlyArray[@knowledge.RuleName] = [],
  severity_overrides~ : ReadOnlyArray[
    (@knowledge.RuleName, @knowledge.Severity),
  ] = [],
) -> Inquiry[@app.WorkspaceProducts] {
  load_workspace_product_bundles(
    workspace_root,
    sources,
    disabled_rules~,
    severity_overrides~,
  ).map(loaded => project_loaded_workspace_products(workspace_id, loaded))
}
