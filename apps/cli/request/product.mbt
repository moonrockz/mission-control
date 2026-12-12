// CLI flag parsers for `mission-control product list|create|update|archive|restore|bin|trash|purge`
// (design CLI-1).

///|
/// Active-children lifecycle mode chosen on the CLI (`--children`).
#derive(Eq, Debug)
pub(all) enum ProductChildrenMode {
  Refuse
  Cascade
  Detach
}

///|
/// Request for `mission-control product list [<project>] [--include-archived]`.
#derive(Eq, Debug)
pub(all) struct ProductListRequest {
  project : String?
  include_archived : Bool
  instance : InstanceRequest
}

///|
/// Request for `mission-control product create`.
#derive(Eq, Debug)
pub(all) struct ProductCreateRequest {
  project : String?
  kind : @app.ProductResourceKind
  title : String
  bundle_dir : String
  document_path : String
  bootstrap_bundle : Bool
  description : String?
  component_kind : String?
  version : String?
  versioning_strategy : @app.VersioningStrategy?
  lifecycle : @app.ProductLifecycle?
  owner : String?
  suite : String?
  parent_product : String?
  charter : String?
  charter_path : String?
  requirements : ReadOnlyArray[String]
  tags : ReadOnlyArray[String]
  repositories : ReadOnlyArray[String]
  attributes : ReadOnlyArray[(String, String)]
  instance : InstanceRequest
}

///|
/// Request for `mission-control product update`.
#derive(Eq, Debug)
pub(all) struct ProductUpdateRequest {
  project : String?
  bundle_label : String
  document_path : String
  title : String?
  description : String?
  component_kind : String?
  version : String?
  versioning_strategy : @app.VersioningStrategy?
  lifecycle : @app.ProductLifecycle?
  owner : String?
  charter : String?
  charter_path : String?
  attributes_set : ReadOnlyArray[(String, String)]
  attributes_remove : ReadOnlyArray[String]
  instance : InstanceRequest
}

///|
/// Request for `mission-control product archive`.
#derive(Eq, Debug)
pub(all) struct ProductArchiveRequest {
  project : String?
  bundle_label : String
  document_path : String
  note : String?
  children : ProductChildrenMode
  instance : InstanceRequest
}

///|
/// Target of `mission-control product restore`.
#derive(Eq, Debug)
pub(all) enum ProductRestoreTarget {
  FromArchive(bundle_label~ : String, document_path~ : String)
  FromTrash(entry_id~ : String)
}

///|
/// Request for `mission-control product restore`.
#derive(Eq, Debug)
pub(all) struct ProductRestoreRequest {
  project : String?
  target : ProductRestoreTarget
  instance : InstanceRequest
}

///|
/// Request for `mission-control product bin`.
#derive(Eq, Debug)
pub(all) struct ProductBinRequest {
  project : String?
  bundle_label : String
  document_path : String
  children : ProductChildrenMode
  instance : InstanceRequest
}

///|
/// Request for `mission-control product trash`.
#derive(Eq, Debug)
pub(all) struct ProductTrashRequest {
  project : String?
  instance : InstanceRequest
}

///|
/// Target of `mission-control product purge`.
#derive(Eq, Debug)
pub(all) enum ProductPurgeTarget {
  Single(entry_id~ : String)
  All
}

///|
/// Request for `mission-control product purge`.
#derive(Eq, Debug)
pub(all) struct ProductPurgeRequest {
  project : String?
  target : ProductPurgeTarget
  instance : InstanceRequest
}

///|
fn slugify_product_title(title : String) -> String {
  let buf = StringBuilder()
  let mut prev_dash = false
  for ch in title.to_lower() {
    if (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') {
      buf.write_char(ch)
      prev_dash = false
    } else if !prev_dash && !buf.is_empty() {
      buf.write_char('-')
      prev_dash = true
    }
  }
  let s = buf.to_string().trim_end(chars="-").to_owned()
  if s.is_empty() {
    "product"
  } else {
    s
  }
}

///|
fn parse_product_kind_value(
  option : String,
  raw : String,
) -> @app.ProductResourceKind raise UsageError {
  match raw.trim().to_owned().to_lower() {
    "product" => Product
    "suite" | "product-suite" => Suite
    "component" => Component
    _ => raise InvalidValue(option, raw, "use product, suite, or component")
  }
}

///|
fn parse_product_children_mode(
  option : String,
  raw : String,
) -> ProductChildrenMode raise UsageError {
  match raw.trim().to_owned().to_lower() {
    "refuse" => Refuse
    "cascade" => Cascade
    "detach" => Detach
    _ => raise InvalidValue(option, raw, "use refuse, cascade, or detach")
  }
}

///|
fn parse_attr_pair(
  option : String,
  raw : String,
) -> (String, String) raise UsageError {
  match raw.find("=") {
    Some(idx) if idx > 0 => {
      let key = raw[:idx].trim().to_owned()
      let val = raw[idx + 1:].trim().to_owned()
      if key.is_empty() {
        raise InvalidValue(option, raw, "use KEY=VALUE with a non-empty key")
      }
      (key, val)
    }
    _ => raise InvalidValue(option, raw, "use KEY=VALUE")
  }
}

///|
fn parse_product_list(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project = None
  let mut include_archived = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--include-archived" => {
        if inline is Some(_) {
          raise InvalidValue(arg, inline.unwrap(), "this flag takes no value")
        }
        include_archived = true
      }
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  ProductList({ project, include_archived, instance: { instance, format, }, })
}

///|
fn parse_product_create(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut kind : @app.ProductResourceKind? = None
  let mut title : String? = None
  let mut bundle_dir : String? = None
  let mut document_path : String? = None
  let mut bootstrap_bundle = true
  let mut description : String? = None
  let mut component_kind : String? = None
  let mut version : String? = None
  let mut versioning_strategy : @app.VersioningStrategy? = None
  let mut lifecycle : @app.ProductLifecycle? = None
  let mut owner : String? = None
  let mut suite : String? = None
  let mut parent_product : String? = None
  let mut charter : String? = None
  let mut charter_path : String? = None
  let requirements : Array[String] = []
  let tags : Array[String] = []
  let repositories : Array[String] = []
  let attributes : Array[(String, String)] = []
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--kind" =>
        kind = Some(parse_product_kind_value(arg, r.value(arg, inline)))
      "--title" => {
        let v = r.value(arg, inline).trim().to_owned()
        if v.is_empty() {
          raise InvalidValue(arg, v, "title must not be empty")
        }
        title = Some(v)
      }
      "--bundle" => bundle_dir = Some(r.value(arg, inline))
      "--path" => document_path = Some(r.value(arg, inline))
      "--no-bootstrap" => {
        if inline is Some(_) {
          raise InvalidValue(arg, inline.unwrap(), "this flag takes no value")
        }
        bootstrap_bundle = false
      }
      "--description" => description = Some(r.value(arg, inline))
      "--component-kind" => component_kind = Some(r.value(arg, inline))
      "--version" => version = Some(r.value(arg, inline))
      "--versioning-strategy" => {
        let raw = r.value(arg, inline)
        match @app.VersioningStrategy::of_text(raw) {
          Some(s) => versioning_strategy = Some(s)
          None =>
            raise InvalidValue(
              arg, raw, "use semver, calver, date, or a custom label",
            )
        }
      }
      "--lifecycle" => {
        let raw = r.value(arg, inline)
        match @app.ProductLifecycle::of_text(raw) {
          Some(l) => lifecycle = Some(l)
          None =>
            raise InvalidValue(
              arg, raw, "use experimental, active, deprecated, or a custom label",
            )
        }
      }
      "--owner" => owner = Some(r.value(arg, inline))
      "--suite" => suite = Some(r.value(arg, inline))
      "--product" => parent_product = Some(r.value(arg, inline))
      "--charter" => charter = Some(r.value(arg, inline))
      "--charter-path" => charter_path = Some(r.value(arg, inline))
      "--requirement" => requirements.push(r.value(arg, inline))
      "--tag" => tags.push(r.value(arg, inline))
      "--repo" => repositories.push(r.value(arg, inline))
      "--attr" => attributes.push(parse_attr_pair(arg, r.value(arg, inline)))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard kind is Some(k) else { raise MissingValue("--kind") }
  guard title is Some(t) else { raise MissingValue("--title") }
  if charter is Some(_) && charter_path is Some(_) {
    raise Conflict("--charter", "--charter-path")
  }
  let resolved_bundle = match bundle_dir {
    Some(b) => b
    None => "kb/\{slugify_product_title(t)}"
  }
  let resolved_path = match document_path {
    Some(p) => p
    None =>
      match k {
        Product => "/product.md"
        Suite => "/suite.md"
        Component => "/component.md"
      }
  }
  ProductCreate({
    project,
    kind: k,
    title: t,
    bundle_dir: resolved_bundle,
    document_path: resolved_path,
    bootstrap_bundle,
    description,
    component_kind,
    version,
    versioning_strategy,
    lifecycle,
    owner,
    suite,
    parent_product,
    charter,
    charter_path,
    requirements: ReadOnlyArray::from_array(requirements),
    tags: ReadOnlyArray::from_array(tags),
    repositories: ReadOnlyArray::from_array(repositories),
    attributes: ReadOnlyArray::from_array(attributes),
    instance: { instance, format, },
  })
}

///|
fn parse_product_update(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut bundle_label : String? = None
  let mut document_path : String? = None
  let mut title : String? = None
  let mut description : String? = None
  let mut component_kind : String? = None
  let mut version : String? = None
  let mut versioning_strategy : @app.VersioningStrategy? = None
  let mut lifecycle : @app.ProductLifecycle? = None
  let mut owner : String? = None
  let mut charter : String? = None
  let mut charter_path : String? = None
  let attributes_set : Array[(String, String)] = []
  let attributes_remove : Array[String] = []
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--bundle" => bundle_label = Some(r.value(arg, inline))
      "--path" => document_path = Some(r.value(arg, inline))
      "--title" => title = Some(r.value(arg, inline))
      "--description" => description = Some(r.value(arg, inline))
      "--component-kind" => component_kind = Some(r.value(arg, inline))
      "--version" => version = Some(r.value(arg, inline))
      "--versioning-strategy" => {
        let raw = r.value(arg, inline)
        match @app.VersioningStrategy::of_text(raw) {
          Some(s) => versioning_strategy = Some(s)
          None =>
            raise InvalidValue(
              arg, raw, "use semver, calver, date, or a custom label",
            )
        }
      }
      "--lifecycle" => {
        let raw = r.value(arg, inline)
        match @app.ProductLifecycle::of_text(raw) {
          Some(l) => lifecycle = Some(l)
          None =>
            raise InvalidValue(
              arg, raw, "use experimental, active, deprecated, or a custom label",
            )
        }
      }
      "--owner" => owner = Some(r.value(arg, inline))
      "--charter" => charter = Some(r.value(arg, inline))
      "--charter-path" => charter_path = Some(r.value(arg, inline))
      "--attr" =>
        attributes_set.push(parse_attr_pair(arg, r.value(arg, inline)))
      "--remove-attr" => attributes_remove.push(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard bundle_label is Some(bl) else { raise MissingValue("--bundle") }
  guard document_path is Some(dp) else { raise MissingValue("--path") }
  if charter is Some(_) && charter_path is Some(_) {
    raise Conflict("--charter", "--charter-path")
  }
  ProductUpdate({
    project,
    bundle_label: bl,
    document_path: dp,
    title,
    description,
    component_kind,
    version,
    versioning_strategy,
    lifecycle,
    owner,
    charter,
    charter_path,
    attributes_set: ReadOnlyArray::from_array(attributes_set),
    attributes_remove: ReadOnlyArray::from_array(attributes_remove),
    instance: { instance, format, },
  })
}

///|
fn parse_product_archive(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut bundle_label : String? = None
  let mut document_path : String? = None
  let mut note : String? = None
  let mut children : ProductChildrenMode = Refuse
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--bundle" => bundle_label = Some(r.value(arg, inline))
      "--path" => document_path = Some(r.value(arg, inline))
      "--note" => note = Some(r.value(arg, inline))
      "--children" =>
        children = parse_product_children_mode(arg, r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard bundle_label is Some(bl) else { raise MissingValue("--bundle") }
  guard document_path is Some(dp) else { raise MissingValue("--path") }
  ProductArchive({
    project,
    bundle_label: bl,
    document_path: dp,
    note,
    children,
    instance: { instance, format, },
  })
}

///|
fn parse_product_restore(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut bundle_label : String? = None
  let mut document_path : String? = None
  let mut trash_id : String? = None
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--bundle" => bundle_label = Some(r.value(arg, inline))
      "--path" => document_path = Some(r.value(arg, inline))
      "--trash-id" => trash_id = Some(r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  match (trash_id, bundle_label, document_path) {
    (Some(_), Some(_), _) => raise Conflict("--trash-id", "--bundle")
    (Some(_), _, Some(_)) => raise Conflict("--trash-id", "--path")
    (Some(entry_id), None, None) =>
      ProductRestore({
        project,
        target: FromTrash(entry_id~),
        instance: { instance, format, },
      })
    (None, Some(bl), Some(dp)) =>
      ProductRestore({
        project,
        target: FromArchive(bundle_label=bl, document_path=dp),
        instance: { instance, format, },
      })
    (None, Some(_), None) => raise Needs("--bundle", "--path")
    (None, None, Some(_)) => raise Needs("--path", "--bundle")
    (None, None, None) =>
      raise MissingArgument(
        "--bundle <BUNDLE> --path <PATH> or --trash-id <ID>",
      )
  }
}

///|
fn parse_product_bin(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut bundle_label : String? = None
  let mut document_path : String? = None
  let mut children : ProductChildrenMode = Refuse
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--bundle" => bundle_label = Some(r.value(arg, inline))
      "--path" => document_path = Some(r.value(arg, inline))
      "--children" =>
        children = parse_product_children_mode(arg, r.value(arg, inline))
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  guard bundle_label is Some(bl) else { raise MissingValue("--bundle") }
  guard document_path is Some(dp) else { raise MissingValue("--path") }
  ProductBin({
    project,
    bundle_label: bl,
    document_path: dp,
    children,
    instance: { instance, format, },
  })
}

///|
fn parse_product_trash(args : ArrayView[String]) -> Request raise UsageError {
  let (project, instance) = parse_single_argument(args)
  ProductTrash({ project, instance, })
}

///|
fn parse_product_purge(args : ArrayView[String]) -> Request raise UsageError {
  let r : Reader = { args, i: 0, }
  let mut project : String? = None
  let mut trash_id : String? = None
  let mut all = false
  let mut yes = false
  let mut instance = None
  let mut format = Text
  while r.next() is Some((arg, inline)) {
    match arg {
      "--trash-id" => trash_id = Some(r.value(arg, inline))
      "--all" => {
        if inline is Some(_) {
          raise InvalidValue(arg, inline.unwrap(), "this flag takes no value")
        }
        all = true
      }
      "--yes" => {
        if inline is Some(_) {
          raise InvalidValue(arg, inline.unwrap(), "this flag takes no value")
        }
        yes = true
      }
      "--format" => format = parse_format(r.value(arg, inline))
      "--instance" => instance = Some(parse_instance(arg, r.value(arg, inline)))
      _ if arg.has_prefix("-") => raise UnknownOption(arg)
      _ if project is None => project = Some(arg)
      _ => raise UnexpectedArgument(arg)
    }
  }
  if trash_id is Some(_) && all {
    raise Conflict("--trash-id", "--all")
  }
  let target : ProductPurgeTarget = match (trash_id, all) {
    (Some(entry_id), false) => Single(entry_id~)
    (None, true) => All
    _ => raise MissingArgument("--trash-id <ID> or --all")
  }
  if !yes {
    let target_flag = match target {
      Single(_) => "--trash-id"
      All => "--all"
    }
    raise Needs(target_flag, "--yes")
  }
  ProductPurge({ project, target, instance: { instance, format, }, })
}

///|
pub extend ProductChildrenMode with Eq::{not_equal, equal}

///|
pub extend ProductChildrenMode with @debug.Debug::{to_repr}

///|
pub extend ProductListRequest with Eq::{not_equal, equal}

///|
pub extend ProductListRequest with @debug.Debug::{to_repr}

///|
pub extend ProductCreateRequest with Eq::{not_equal, equal}

///|
pub extend ProductCreateRequest with @debug.Debug::{to_repr}

///|
pub extend ProductUpdateRequest with Eq::{not_equal, equal}

///|
pub extend ProductUpdateRequest with @debug.Debug::{to_repr}

///|
pub extend ProductArchiveRequest with Eq::{not_equal, equal}

///|
pub extend ProductArchiveRequest with @debug.Debug::{to_repr}

///|
pub extend ProductRestoreTarget with Eq::{not_equal, equal}

///|
pub extend ProductRestoreTarget with @debug.Debug::{to_repr}

///|
pub extend ProductRestoreRequest with Eq::{not_equal, equal}

///|
pub extend ProductRestoreRequest with @debug.Debug::{to_repr}

///|
pub extend ProductBinRequest with Eq::{not_equal, equal}

///|
pub extend ProductBinRequest with @debug.Debug::{to_repr}

///|
pub extend ProductTrashRequest with Eq::{not_equal, equal}

///|
pub extend ProductTrashRequest with @debug.Debug::{to_repr}

///|
pub extend ProductPurgeTarget with Eq::{not_equal, equal}

///|
pub extend ProductPurgeTarget with @debug.Debug::{to_repr}

///|
pub extend ProductPurgeRequest with Eq::{not_equal, equal}

///|
pub extend ProductPurgeRequest with @debug.Debug::{to_repr}
