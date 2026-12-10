// `product list` (design CLI-1): lists the declared products, product suites,
// and standalone components of a project's default workspace from the server.

///|
let product_table_header : Array[String] = [
  "NAME", "KIND", "VERSION", "LIFECYCLE", "OWNER", "COMPONENTS", "REQS", "CHARTER",
  "PROBLEMS", "BUNDLE",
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
    versioning_strategy: comp.versioning_strategy.map(
      @app.VersioningStrategy::label,
    ),
    lifecycle: comp.lifecycle.map(@app.ProductLifecycle::label),
    owner: comp.owner,
    problem_count: product_count_of(comp.problem_count),
  }
}

///|
fn product_record_of_declared(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  prod : @app.DeclaredProduct,
) -> @output.ProductRecord {
  let kind : @output.ProductRecordKind = match prod.kind {
    Product => Product
    Suite => Suite
  }
  {
    project,
    workspace,
    kind,
    title: prod.title,
    description: prod.description,
    bundle_label: prod.bundle_label,
    document_path: prod.document_path,
    version: prod.version,
    versioning_strategy: prod.versioning_strategy.map(
      @app.VersioningStrategy::label,
    ),
    lifecycle: prod.lifecycle.map(@app.ProductLifecycle::label),
    owner: prod.owner,
    suite: prod.suite,
    member_products: prod.member_products,
    attributes: prod.attributes,
    charter: prod.charter,
    requirements: prod.requirements,
    connections: prod.connections,
    components: ReadOnlyArray::from_array(
      prod.components.iter().map(component_summary_of).collect(),
    ),
    problem_count: product_count_of(prod.problem_count),
  }
}

///|
fn product_record_of_standalone(
  project : @app.ProjectId,
  workspace : @app.WorkspaceId,
  comp : @app.DeclaredComponent,
) -> @output.ProductRecord {
  {
    project,
    workspace,
    kind: Component,
    title: comp.title,
    description: comp.description,
    bundle_label: comp.bundle_label,
    document_path: comp.document_path,
    version: comp.version,
    versioning_strategy: comp.versioning_strategy.map(
      @app.VersioningStrategy::label,
    ),
    lifecycle: comp.lifecycle.map(@app.ProductLifecycle::label),
    owner: comp.owner,
    suite: None,
    member_products: [],
    attributes: comp.attributes,
    charter: comp.charter,
    requirements: comp.requirements,
    connections: comp.connections,
    components: [],
    problem_count: product_count_of(comp.problem_count),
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
    kind_str,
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
    "component",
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
/// `product list`: lists declared products, product suites, and standalone
/// components of a project's default workspace (or the project containing the
/// current folder).
async fn product_list(
  host : Host,
  argument : String?,
  request : @request.InstanceRequest,
) -> Outcome raise @request.UsageError {
  let command = ProjectCommand::of(host, request)
  let (server, projects) = command.projects() catch {
    failure => return command.launch_failure(failure)
  }
  let project = match argument {
    Some(argument) =>
      host.find_project(projects, argument) catch {
        error => return command.no_project(argument, error)
      }
    None => {
      let current = host.current_project_target(server, projects) catch {
        failure => return command.launch_failure(failure)
      }
      guard current is Some((project, _)) else {
        return command.writer.fail(
          "no project contains \{host.working_dir}. To add a project: mission-control project add\{command.selection.option} <folder>",
        )
      }
      project
    }
  }
  let ws_result = host.call(server, @app.list_workspaces, project.id) catch {
    failure => return command.launch_failure(failure)
  }
  let default_ws_id = match ws_result {
    Populated(set) => set.default_id()
    Empty =>
      return command.writer.fail(
        "the products of \{project.title} are unavailable: no workspace found",
      )
    Unavailable(reason~, remembered~) =>
      return command.writer.fail(
        unavailable_message(project, reason, remembered),
      )
  }
  let ws_ref : @app.WorkspaceRef = {
    project: project.id,
    workspace: default_ws_id,
  }
  let reply = host.call(server, @app.list_products, ws_ref) catch {
    failure => return command.launch_failure(failure)
  }
  let report = match reply {
    Available(report) => report
    Unavailable(reason) =>
      return command.writer.fail(
        "the products of \{project.title} are unavailable: \{reason}",
      )
  }
  let products = report.products
  let standalone = report.standalone_components
  let rows = [product_table_header]
  for prod in products {
    rows.push(declared_product_row(prod))
  }
  for comp in standalone {
    rows.push(standalone_component_row(comp))
  }
  let lines = columns(rows)
  if products.is_empty() && standalone.is_empty() {
    command.writer.message("No products declared in \{project.title}.")
  } else if request.format is Text {
    command.writer.lines.push(Stdout(lines[0]))
  }
  for i, prod in products {
    command.writer.record(
      Product(product_record_of_declared(project.id, default_ws_id, prod)),
      lines[i + 1],
    )
  }
  for i, comp in standalone {
    command.writer.record(
      Product(product_record_of_standalone(project.id, default_ws_id, comp)),
      lines[products.length() + i + 1],
    )
  }
  command.writer.done(ExitCode::success())
}
