// `product list|create|update|archive|restore|bin|trash|purge` (design CLI-1):
// full CLI parity backed by the shared server product RPCs.

///|
let product_table_header : Array[String] = [
  "NAME", "KIND", "VERSION", "LIFECYCLE", "OWNER", "COMPONENTS", "REQS", "CHARTER",
  "PROBLEMS", "BUNDLE",
]

///|
let product_trash_table_header : Array[String] = [
  "ID", "KIND", "TITLE", "FILES", "TRASHED_AT", "ORIGINAL",
]

///|
fn charter_text(status : @app.CharterStatus) -> String {
  match status {
    Present(_) => "ok"
    Missing => "missing"
  }
}

///|
fn product_count_of(n : Int32) -> @output.Count {
  @output.Count::Count(if n < 0 { 0 } else { n }) catch {
    _ => panic()
  }
}

///|
fn component_summary_of(
  comp : @app.DeclaredComponent,
) -> @output.ProductComponentSummary {
  {
    title: comp.title,
    description: comp.description,
    bundle_label: comp.bundle_label,
    document_path: comp.document_path,
    kind: comp.kind,
    version: comp.version,
    versioning_strategy: comp.versioning_strategy,
    lifecycle: comp.lifecycle,
    owner: comp.owner,
    attributes: comp.attributes,
    source_paths: comp.source_paths,
    policy_summary: comp.policy,
    problem_count: product_count_of(comp.problem_count),
    declared_type: comp.declared_type,
  }
}

///|
fn product_record_of_declared(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  prod : @app.DeclaredProduct,
) -> @output.ProductRecord {
  @output.ProductRecord::declared(
    project~,
    workspace~,
    kind=prod.kind,
    title=prod.title,
    description=prod.description,
    bundle_label=prod.bundle_label,
    document_path=prod.document_path,
    version=prod.version,
    versioning_strategy=prod.versioning_strategy,
    lifecycle=prod.lifecycle,
    owner=prod.owner,
    suite=prod.suite,
    member_products=prod.member_products,
    attributes=prod.attributes,
    charter=prod.charter,
    requirements=prod.requirements,
    connections=prod.connections,
    components=ReadOnlyArray::from_array(
      prod.components.iter().map(component_summary_of).collect(),
    ),
    problem_count=product_count_of(prod.problem_count),
    shared_components=prod.shared_components,
    source_paths=prod.source_paths,
    policy_summary=prod.policy,
    declared_type=prod.declared_type,
  )
}

///|
fn product_record_of_standalone(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  comp : @app.DeclaredComponent,
) -> @output.ProductRecord {
  @output.ProductRecord::standalone_component(
    project~,
    workspace~,
    title=comp.title,
    description=comp.description,
    bundle_label=comp.bundle_label,
    document_path=comp.document_path,
    version=comp.version,
    versioning_strategy=comp.versioning_strategy,
    lifecycle=comp.lifecycle,
    owner=comp.owner,
    attributes=comp.attributes,
    charter=comp.charter,
    requirements=comp.requirements,
    connections=comp.connections,
    problem_count=product_count_of(comp.problem_count),
    source_paths=comp.source_paths,
    policy_summary=comp.policy,
    declared_type=comp.declared_type,
  )
}

///|
fn capability_record_of_declared(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  cap : @app.DeclaredCapability,
) -> @output.ProductCapabilityRecord {
  {
    project,
    workspace,
    title: cap.title,
    description: cap.description,
    bundle_label: cap.bundle_label,
    document_path: cap.document_path,
    availability: cap.availability,
    components: cap.components,
    source_paths: cap.source_paths,
    linked_documents: cap.linked_documents,
    attributes: cap.attributes,
    policy_summary: cap.policy,
    problem_count: product_count_of(cap.problem_count),
    archived: false,
    archived_at: None,
    archived_note: None,
    declared_type: cap.declared_type,
  }
}

///|
fn capability_record_of_archived(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  cap : @app.ArchivedCapability,
) -> @output.ProductCapabilityRecord {
  {
    project,
    workspace,
    title: cap.title,
    description: cap.description,
    bundle_label: cap.bundle_label,
    document_path: cap.document_path,
    availability: cap.availability,
    components: [],
    source_paths: [],
    linked_documents: [],
    attributes: [],
    policy_summary: None,
    problem_count: product_count_of(0),
    archived: true,
    archived_at: cap.archived_at,
    archived_note: cap.archived_note,
    declared_type: cap.declared_type,
  }
}

///|
fn product_record_of_archived(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  item : @app.ArchivedProductResource,
) -> @output.ProductRecord {
  match item.kind {
    Product =>
      @output.ProductRecord::declared(
        project~,
        workspace~,
        kind=Product,
        title=item.title,
        description=item.description,
        bundle_label=item.bundle_label,
        document_path=item.document_path,
        version=item.version,
        versioning_strategy=item.versioning_strategy,
        lifecycle=item.lifecycle,
        owner=item.owner,
        suite=item.suite,
        member_products=item.member_products,
        attributes=item.attributes,
        charter=item.charter,
        requirements=item.requirements,
        connections=item.connections,
        components=[],
        problem_count=product_count_of(0),
        archived=true,
        archived_at=item.archived_at,
        archived_note=item.archived_note,
        declared_type=item.declared_type,
      )
    Suite =>
      @output.ProductRecord::declared(
        project~,
        workspace~,
        kind=Suite,
        title=item.title,
        description=item.description,
        bundle_label=item.bundle_label,
        document_path=item.document_path,
        version=item.version,
        versioning_strategy=item.versioning_strategy,
        lifecycle=item.lifecycle,
        owner=item.owner,
        suite=item.suite,
        member_products=item.member_products,
        attributes=item.attributes,
        charter=item.charter,
        requirements=item.requirements,
        connections=item.connections,
        components=[],
        problem_count=product_count_of(0),
        archived=true,
        archived_at=item.archived_at,
        archived_note=item.archived_note,
        declared_type=item.declared_type,
      )
    Component =>
      @output.ProductRecord::standalone_component(
        project~,
        workspace~,
        title=item.title,
        description=item.description,
        bundle_label=item.bundle_label,
        document_path=item.document_path,
        version=item.version,
        versioning_strategy=item.versioning_strategy,
        lifecycle=item.lifecycle,
        owner=item.owner,
        attributes=item.attributes,
        charter=item.charter,
        requirements=item.requirements,
        connections=item.connections,
        problem_count=product_count_of(0),
        archived=true,
        archived_at=item.archived_at,
        archived_note=item.archived_note,
        declared_type=item.declared_type,
      )
  }
}

///|
fn declared_product_row(prod : @app.DeclaredProduct) -> Array[String] {
  let kind_str = match prod.kind {
    Product => "product"
    Suite => "suite"
  }
  [
    prod.title,
    @app.type_label(prod.declared_type, kind_str),
    prod.version.unwrap_or("-"),
    prod.lifecycle.map(@app.ProductLifecycle::label).unwrap_or("-"),
    prod.owner.unwrap_or("-"),
    prod.components.length().to_string(),
    prod.requirements.length().to_string(),
    charter_text(prod.charter),
    prod.problem_count.to_string(),
    prod.bundle_label,
  ]
}

///|
fn standalone_component_row(comp : @app.DeclaredComponent) -> Array[String] {
  [
    comp.title,
    @app.type_label(comp.declared_type, "component"),
    comp.version.unwrap_or("-"),
    comp.lifecycle.map(@app.ProductLifecycle::label).unwrap_or("-"),
    comp.owner.unwrap_or("-"),
    "0",
    comp.requirements.length().to_string(),
    charter_text(comp.charter),
    comp.problem_count.to_string(),
    comp.bundle_label,
  ]
}

///|
fn archived_resource_row(item : @app.ArchivedProductResource) -> Array[String] {
  let kind_str = match item.kind {
    Product => "product"
    Suite => "suite"
    Component => "component"
  }
  [
    item.title,
    @app.type_label(item.declared_type, kind_str),
    item.version.unwrap_or("-"),
    "archived",
    item.owner.unwrap_or("-"),
    "0",
    item.requirements.length().to_string(),
    charter_text(item.charter),
    "0",
    item.bundle_label,
  ]
}

///|
fn trash_entry_row(entry : @app.TrashedProductEntry) -> Array[String] {
  let kind_str = match entry.kind {
    Product => "product"
    Suite => "suite"
    Component => "component"
  }
  [
    entry.id,
    kind_str,
    entry.title,
    entry.files.length().to_string(),
    entry.trashed_at,
    "\{entry.bundle_label}:\{entry.document_path}",
  ]
}

///|
/// Resolves the target server, project, and default workspace reference for
/// any `product` CLI subcommand and for `planning list`.
async fn resolve_product_target(
  host : Host,
  argument : String?,
  instance : @request.InstanceRequest,
  subject~ : String = "products",
) -> Result[
  (ProjectCommand, ServerInfo, @app.Project, @app.WorkspaceRef),
  Outcome,
] raise @request.UsageError {
  let command = ProjectCommand::of(host, instance)
  let (server, projects) = command.projects() catch {
    failure => return Err(command.launch_failure(failure))
  }
  let project = match argument {
    Some(arg) =>
      host.find_project(projects, arg) catch {
        error => return Err(command.no_project(arg, error))
      }
    None => {
      let current = host.current_project_target(server, projects) catch {
        failure => return Err(command.launch_failure(failure))
      }
      guard current is Some((proj, _)) else {
        return Err(
          command.writer.fail(
            "no project contains \{host.working_dir}. To add a project: mission-control project add\{command.selection.option} <folder>",
          ),
        )
      }
      proj
    }
  }
  let ws_result = host.call(server, @app.list_workspaces, project.id) catch {
    failure => return Err(command.launch_failure(failure))
  }
  let default_ws_id = match ws_result {
    Populated(set) => set.default_id()
    Empty =>
      return Err(
        command.writer.fail(
          "the \{subject} of \{project.title} are unavailable: no workspace found",
        ),
      )
    Unavailable(reason~, remembered~) =>
      return Err(
        command.writer.fail(unavailable_message(project, reason, remembered)),
      )
  }
  Ok(
    (
      command,
      server,
      project,
      { project: project.id, workspace: default_ws_id, },
    ),
  )
}

///|
async fn fetch_products_report(
  host : Host,
  command : ProjectCommand,
  server : ServerInfo,
  project : @app.Project,
  ws_ref : @app.WorkspaceRef,
) -> Result[@app.ProductsReport, Outcome] noraise {
  let reply = host.call(server, @app.list_products, ws_ref) catch {
    failure => return Err(command.launch_failure(failure))
  }
  match reply {
    Available(report) => Ok(report)
    Unavailable(reason) =>
      Err(
        command.writer.fail(
          "the products of \{project.title} are unavailable: \{reason}",
        ),
      )
  }
}

///|
fn normalize_cli_doc_path(path : String) -> String {
  let trimmed = path.trim().to_owned()
  if trimmed.has_prefix("/") {
    trimmed
  } else {
    "/" + trimmed
  }
}

///|
fn parse_product_ref_arg(
  default_bundle : String,
  raw : String,
) -> @app.ProductRef {
  match raw.find(":") {
    Some(idx) if idx > 0 => {
      let bl = raw[:idx].trim().to_owned()
      let dp = normalize_cli_doc_path(raw[idx + 1:].to_owned())
      { title: "", bundle_label: bl, document_path: dp, }
    }
    _ =>
      {
        title: "",
        bundle_label: default_bundle,
        document_path: normalize_cli_doc_path(raw),
      }
  }
}

///|
fn find_live_fingerprint(
  report : @app.ProductsReport,
  bundle_label : String,
  doc_path : String,
  include_archived~ : Bool,
) -> String? {
  let norm = normalize_cli_doc_path(doc_path)
  for p in report.products {
    if p.bundle_label == bundle_label && p.document_path == norm {
      return p.document_fingerprint
    }
    for c in p.components {
      if c.bundle_label == bundle_label && c.document_path == norm {
        return c.document_fingerprint
      }
    }
  }
  for c in report.standalone_components {
    if c.bundle_label == bundle_label && c.document_path == norm {
      return c.document_fingerprint
    }
  }
  if include_archived {
    for ap in report.archived_products {
      if ap.bundle_label == bundle_label && ap.document_path == norm {
        return Some(ap.document_fingerprint)
      }
    }
    for ac in report.archived_components {
      if ac.bundle_label == bundle_label && ac.document_path == norm {
        return Some(ac.document_fingerprint)
      }
    }
  }
  None
}

///|
fn find_archived_fingerprint(
  report : @app.ProductsReport,
  bundle_label : String,
  doc_path : String,
) -> String? {
  let norm = normalize_cli_doc_path(doc_path)
  for ap in report.archived_products {
    if ap.bundle_label == bundle_label && ap.document_path == norm {
      return Some(ap.document_fingerprint)
    }
  }
  for ac in report.archived_components {
    if ac.bundle_label == bundle_label && ac.document_path == norm {
      return Some(ac.document_fingerprint)
    }
  }
  None
}

///|
fn children_policy_for_cli(
  mode : @request.ProductChildrenMode,
  report : @app.ProductsReport,
  bundle_label : String,
  doc_path : String,
) -> @app.ChildLifecyclePolicy {
  let norm = normalize_cli_doc_path(doc_path)
  match mode {
    Refuse => RefuseIfActiveChildren
    Cascade =>
      Cascade(
        expected_children=@core.active_descendants_of(
          report, bundle_label, norm,
        ),
      )
    Detach =>
      Detach(
        expected_children=@core.active_descendants_of(
          report, bundle_label, norm,
        ),
      )
  }
}

///|
fn finish_product_mutation_cli(
  command : ProjectCommand,
  ws_ref : @app.WorkspaceRef,
  action : @output.ProductMutationAction,
  reply : @app.ProductMutationReply,
  trash_id~ : String? = None,
  summary_prefix : String,
) -> Outcome {
  match reply {
    Applied(written_files~, selected_bundle~, selected_path~, ..) => {
      let text = if written_files.is_empty() {
        "\{summary_prefix}."
      } else {
        "\{summary_prefix}: \{written_files.iter().collect().join(", ")}"
      }
      command.writer.record(
        ProductMutation({
          project: ws_ref.project,
          workspace: ws_ref.workspace,
          action,
          bundle_label: selected_bundle,
          document_path: selected_path,
          trash_id,
          written_files,
        }),
        text,
      )
      command.writer.done(ExitCode::success())
    }
    BlockedByActiveChildren(children~) => {
      let names = children
        .iter()
        .map(c => "\{c.title} (\{c.bundle_label}:\{c.document_path})")
        .collect()
        .join(", ")
      command.writer.fail(
        "blocked by active children: \{names}. Re-run with --children cascade or --children detach.",
      )
    }
    ChildSetChanged(current_children~) => {
      let names = current_children
        .iter()
        .map(c => "\{c.title} (\{c.bundle_label}:\{c.document_path})")
        .collect()
        .join(", ")
      command.writer.fail(
        "active children changed concurrently (\{names}). Re-run the command to retry.",
      )
    }
    FingerprintConflict(message~, ..) => command.writer.fail(message)
    Refused(message~, ..) => command.writer.fail(message)
  }
}

///|
/// `product list`: lists declared products, product suites, and standalone
/// components of a project's default workspace (plus archived items when
/// `--include-archived` is passed).
async fn product_list(
  host : Host,
  req : @request.ProductListRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let report = match
    fetch_products_report(host, command, server, project, ws_ref) {
    Ok(r) => r
    Err(out) => return out
  }
  let products = report.products
  let standalone = report.standalone_components
  let capabilities = report.capabilities
  let archived_items : Array[@app.ArchivedProductResource] = []
  let archived_caps : Array[@app.ArchivedCapability] = []
  if req.include_archived {
    for ap in report.archived_products {
      archived_items.push(ap)
    }
    for ac in report.archived_components {
      archived_items.push(ac)
    }
    for cap in report.archived_capabilities {
      archived_caps.push(cap)
    }
  }
  let rows = [product_table_header]
  for prod in products {
    rows.push(declared_product_row(prod))
  }
  for comp in standalone {
    rows.push(standalone_component_row(comp))
  }
  for arch in archived_items {
    rows.push(archived_resource_row(arch))
  }
  for cap in capabilities {
    rows.push([
      cap.title,
      @app.type_label(cap.declared_type, "capability"),
      "-",
      cap.availability.map(@app.CapabilityAvailability::label).unwrap_or("-"),
      "-",
      cap.components.length().to_string(),
      cap.linked_documents.length().to_string(),
      "-",
      cap.problem_count.to_string(),
      cap.bundle_label,
    ])
  }
  for cap in archived_caps {
    rows.push([
      cap.title,
      @app.type_label(cap.declared_type, "capability"),
      "-",
      "archived",
      "-",
      "0",
      "0",
      "-",
      "0",
      cap.bundle_label,
    ])
  }
  let lines = columns(rows)
  let has_catalog_rows = !products.is_empty() ||
    !standalone.is_empty() ||
    !archived_items.is_empty() ||
    !capabilities.is_empty() ||
    !archived_caps.is_empty()
  if !has_catalog_rows && !req.include_baseline {
    command.writer.message("No products declared in \{project.title}.")
  } else if has_catalog_rows && req.instance.format is Text {
    command.writer.lines.push(Stdout(lines[0]))
  }
  let mut row_idx = 1
  for prod in products {
    command.writer.record(
      Product(product_record_of_declared(project.id, ws_ref.workspace, prod)),
      lines[row_idx],
    )
    row_idx += 1
  }
  for comp in standalone {
    command.writer.record(
      Product(product_record_of_standalone(project.id, ws_ref.workspace, comp)),
      lines[row_idx],
    )
    row_idx += 1
  }
  for arch in archived_items {
    command.writer.record(
      Product(product_record_of_archived(project.id, ws_ref.workspace, arch)),
      lines[row_idx],
    )
    row_idx += 1
  }
  for cap in capabilities {
    command.writer.record(
      ProductCapability(
        capability_record_of_declared(project.id, ws_ref.workspace, cap),
      ),
      lines[row_idx],
    )
    row_idx += 1
  }
  for cap in archived_caps {
    command.writer.record(
      ProductCapability(
        capability_record_of_archived(project.id, ws_ref.workspace, cap),
      ),
      lines[row_idx],
    )
    row_idx += 1
  }
  if req.include_baseline {
    let baseline = report.baseline_policy.unwrap_or(
      @app.PolicyApplicabilitySummary::baseline_default(),
    )
    let text = "Baseline policy: \{baseline.effective_minimum.title()} (\{baseline.effective_minimum.label()})"
    command.writer.record(
      ProductPolicyBaseline({
        project: project.id,
        workspace: ws_ref.workspace,
        policy_summary: baseline,
      }),
      text,
    )
  }
  command.writer.done(ExitCode::success())
}

///|
async fn product_create(
  host : Host,
  req : @request.ProductCreateRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, _, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let charter : @app.CharterDraft? = match (req.charter, req.charter_path) {
    (Some(text), _) =>
      Some(
        Inline(
          preamble=text,
          why_it_exists=None,
          who_it_serves=None,
          what_it_does_not_do=None,
        ),
      )
    (None, Some(path)) => Some(Linked(path~, create_if_missing=true))
    (None, None) => None
  }
  let requirements : Array[@app.RequirementDraft] = req.requirements
    .iter()
    .map(p => @app.RequirementDraft::LinkExisting(bundle_label=None, path=p))
    .collect()
  let attributes : Array[@app.ResourceAttribute] = req.attributes
    .iter()
    .map(pair => @app.ResourceAttribute::{
      key: pair.0,
      value: pair.1,
      is_scalar: true,
    })
    .collect()
  let draft : @app.CreateProductDraft = {
    kind: req.kind,
    bundle_dir: req.bundle_dir,
    document_path: normalize_cli_doc_path(req.document_path),
    bootstrap_bundle: req.bootstrap_bundle,
    title: req.title,
    description: req.description,
    component_kind: req.component_kind,
    version: req.version,
    versioning_strategy: req.versioning_strategy,
    lifecycle: req.lifecycle,
    owner: req.owner,
    suite: req.suite.map(raw => parse_product_ref_arg(req.bundle_dir, raw)),
    member_products: [],
    parent_product: req.parent_product.map(raw => {
      parse_product_ref_arg(req.bundle_dir, raw)
    }),
    repositories: req.repositories,
    tags: req.tags,
    charter,
    requirements: ReadOnlyArray::from_array(requirements),
    connections: [],
    depends_on: [],
    attributes: ReadOnlyArray::from_array(attributes),
  }
  let reply = host.call(server, @app.save_product_resource, {
    workspace: ws_ref,
    mode: Create(draft),
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_product_mutation_cli(
    command,
    ws_ref,
    Create,
    reply,
    "Created \{req.title}",
  )
}

///|

///|
fn[T] opt_field_patch(v : T?) -> @app.FieldPatchDto[T] {
  match v {
    Some(x) => Set(x)
    None => Keep
  }
}

///|
async fn product_update(
  host : Host,
  req : @request.ProductUpdateRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let report = match
    fetch_products_report(host, command, server, project, ws_ref) {
    Ok(r) => r
    Err(out) => return out
  }
  let norm_doc = normalize_cli_doc_path(req.document_path)
  let fp = match
    find_live_fingerprint(
      report,
      req.bundle_label,
      norm_doc,
      include_archived=false,
    ) {
    Some(f) => f
    None =>
      return command.writer.fail(
        "active product resource '\{req.bundle_label}:\{norm_doc}' was not found",
      )
  }
  let charter_patch : @app.FieldPatchDto[@app.CharterDraft] = match
    (req.charter, req.charter_path) {
    (Some(text), _) =>
      Set(
        Inline(
          preamble=text,
          why_it_exists=None,
          who_it_serves=None,
          what_it_does_not_do=None,
        ),
      )
    (None, Some(path)) => Set(Linked(path~, create_if_missing=true))
    (None, None) => Keep
  }
  let attributes_upsert : Array[@app.ResourceAttribute] = req.attributes_set
    .iter()
    .map(pair => @app.ResourceAttribute::{
      key: pair.0,
      value: pair.1,
      is_scalar: true,
    })
    .collect()
  let patch : @app.UpdateProductPatch = {
    ..@app.UpdateProductPatch::empty(
      bundle_label=req.bundle_label,
      document_path=norm_doc,
      expected_fingerprint=fp,
    ),
    title: opt_field_patch(req.title),
    description: opt_field_patch(req.description),
    component_kind: opt_field_patch(req.component_kind),
    version: opt_field_patch(req.version),
    versioning_strategy: opt_field_patch(req.versioning_strategy),
    lifecycle: opt_field_patch(req.lifecycle),
    owner: opt_field_patch(req.owner),
    charter: charter_patch,
    attributes_upsert: ReadOnlyArray::from_array(attributes_upsert),
    attributes_remove: req.attributes_remove,
  }
  let reply = host.call(server, @app.save_product_resource, {
    workspace: ws_ref,
    mode: Update(patch),
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_product_mutation_cli(
    command,
    ws_ref,
    Update,
    reply,
    "Updated \{req.bundle_label}:\{norm_doc}",
  )
}

///|
async fn product_archive(
  host : Host,
  req : @request.ProductArchiveRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let report = match
    fetch_products_report(host, command, server, project, ws_ref) {
    Ok(r) => r
    Err(out) => return out
  }
  let norm_doc = normalize_cli_doc_path(req.document_path)
  let fp = match
    find_live_fingerprint(
      report,
      req.bundle_label,
      norm_doc,
      include_archived=false,
    ) {
    Some(f) => f
    None =>
      return command.writer.fail(
        "active product resource '\{req.bundle_label}:\{norm_doc}' was not found",
      )
  }
  let children = children_policy_for_cli(
    req.children,
    report,
    req.bundle_label,
    norm_doc,
  )
  let reply = host.call(server, @app.archive_product_resource, {
    workspace: ws_ref,
    bundle_label: req.bundle_label,
    document_path: norm_doc,
    expected_fingerprint: fp,
    note: req.note,
    children,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_product_mutation_cli(
    command,
    ws_ref,
    Archive,
    reply,
    "Archived \{req.bundle_label}:\{norm_doc}",
  )
}

///|
async fn product_restore(
  host : Host,
  req : @request.ProductRestoreRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let (target, trash_id, summary) : (@app.RestoreTarget, String?, String) = match
    req.target {
    FromArchive(bundle_label~, document_path~) => {
      let report = match
        fetch_products_report(host, command, server, project, ws_ref) {
        Ok(r) => r
        Err(out) => return out
      }
      let norm_doc = normalize_cli_doc_path(document_path)
      let fp = match find_archived_fingerprint(report, bundle_label, norm_doc) {
        Some(f) => f
        None =>
          return command.writer.fail(
            "archived product resource '\{bundle_label}:\{norm_doc}' was not found",
          )
      }
      (
        FromArchive(
          bundle_label~,
          document_path=norm_doc,
          expected_fingerprint=fp,
        ),
        None,
        "Restored \{bundle_label}:\{norm_doc} from archive",
      )
    }
    FromTrash(entry_id~) =>
      (
        FromTrash(entry_id~),
        Some(entry_id),
        "Restored recycle bin entry \{entry_id}",
      )
  }
  let reply = host.call(server, @app.restore_product_resource, {
    workspace: ws_ref,
    target,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_product_mutation_cli(
    command,
    ws_ref,
    Restore,
    reply,
    trash_id~,
    summary,
  )
}

///|
async fn product_bin(
  host : Host,
  req : @request.ProductBinRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let report = match
    fetch_products_report(host, command, server, project, ws_ref) {
    Ok(r) => r
    Err(out) => return out
  }
  let norm_doc = normalize_cli_doc_path(req.document_path)
  let fp = match
    find_live_fingerprint(
      report,
      req.bundle_label,
      norm_doc,
      include_archived=true,
    ) {
    Some(f) => f
    None =>
      return command.writer.fail(
        "product resource '\{req.bundle_label}:\{norm_doc}' was not found",
      )
  }
  let before_ids : Map[String, Unit] = Map([])
  for item in report.trashed_items {
    before_ids[item.id] = ()
  }
  let children = children_policy_for_cli(
    req.children,
    report,
    req.bundle_label,
    norm_doc,
  )
  let reply = host.call(server, @app.bin_product_resource, {
    workspace: ws_ref,
    bundle_label: req.bundle_label,
    document_path: norm_doc,
    expected_fingerprint: fp,
    children,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  let created_trash_id : String? = match reply {
    Applied(report=after_rep, ..) =>
      after_rep.trashed_items
      .iter()
      .find_first(item => !before_ids.contains(item.id))
      .map(item => item.id)
    _ => None
  }
  let summary = match created_trash_id {
    Some(id) =>
      "Moved \{req.bundle_label}:\{norm_doc} to recycle bin (entry \{id})"
    None => "Moved \{req.bundle_label}:\{norm_doc} to recycle bin"
  }
  finish_product_mutation_cli(
    command,
    ws_ref,
    Bin,
    reply,
    trash_id=created_trash_id,
    summary,
  )
}

///|
async fn product_trash(
  host : Host,
  req : @request.ProductTrashRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let report = match
    fetch_products_report(host, command, server, project, ws_ref) {
    Ok(r) => r
    Err(out) => return out
  }
  let items = report.trashed_items
  if items.is_empty() {
    command.writer.message("Recycle bin is empty in \{project.title}.")
    return command.writer.done(ExitCode::success())
  }
  let rows = [product_trash_table_header]
  for item in items {
    rows.push(trash_entry_row(item))
  }
  let lines = columns(rows)
  if req.instance.format is Text {
    command.writer.lines.push(Stdout(lines[0]))
  }
  for i, entry in items {
    command.writer.record(
      ProductTrash({ project: project.id, workspace: ws_ref.workspace, entry, }),
      lines[i + 1],
    )
  }
  command.writer.done(ExitCode::success())
}

///|
async fn product_purge(
  host : Host,
  req : @request.ProductPurgeRequest,
) -> Outcome raise @request.UsageError {
  let (command, server, project, ws_ref) = match
    resolve_product_target(host, req.project, req.instance) {
    Ok(v) => v
    Err(out) => return out
  }
  let (target, trash_id, summary) : (@app.PurgeTarget, String?, String) = match
    req.target {
    Single(entry_id~) =>
      (
        Single(entry_id~),
        Some(entry_id),
        "Permanently deleted recycle bin entry \{entry_id}",
      )
    All => {
      let report = match
        fetch_products_report(host, command, server, project, ws_ref) {
        Ok(r) => r
        Err(out) => return out
      }
      let ids : Array[String] = report.trashed_items
        .iter()
        .map(item => item.id)
        .collect()
      (
        All(expected_entry_ids=ReadOnlyArray::from_array(ids)),
        None,
        "Emptied recycle bin (\{ids.length()} item(s))",
      )
    }
  }
  let reply = host.call(server, @app.purge_product_trash, {
    workspace: ws_ref,
    target,
  }) catch {
    failure => return command.launch_failure(failure)
  }
  finish_product_mutation_cli(command, ws_ref, Purge, reply, trash_id~, summary)
}
