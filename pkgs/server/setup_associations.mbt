///|
priv struct AssociationSources {
  catalog : @app.AssociationCatalog
  overviews : ReadOnlyArray[@app.ProductOverview]
  hidden : Map[@app.CatalogSource, @app.CatalogSource]
  notice : String?
}

///|
/// Config DB is an instance resource. A read-only checkout can still be linked.
fn App::require_setup_write(self : App) -> Unit raise Refusal {
  let file = self.folder.file("setup.json")
  if self.workspace_access_policy.val.check(
      "Config DB",
      ["config-db", file],
      Write,
    )
    is Denied(..) {
    raise Refusal("You need permission to save links in Config DB.")
  }
}

///|
async fn App::association_sources(
  self : App,
  data : @app.SetupData,
  selected : @app.WorkspaceRef?,
  assist : Bool,
) -> AssociationSources raise Refusal {
  let nodes : Array[@app.AssociationNode] = []
  let overviews : Array[@app.ProductOverview] = []
  let targets : Array[@app.WorkspaceRef] = []
  let hidden : Map[@app.CatalogSource, @app.CatalogSource] = Map([])
  let unavailable : Array[@app.CatalogSource] = []
  let mut writable = false
  let mut notice = None
  if selected is Some(target) {
    targets.push(target)
  }
  let linked = data.linked_products()
  for product in linked {
    if product.source is Some(source) && !targets.contains(source.target) {
      targets.push(source.target)
    }
  }
  for target in targets {
    if self.resolve_sync_workspace(target) is Ok(ws) &&
      self.authorize_sync_workspace(ws, Read) is Allowed {
      let result = self.analysis_executor().list_products(target, FreshSnapshot) catch {
          Refusal(_) =>
            @app.WorkspaceProducts::Unavailable("Source unavailable.")
        }
      if result is Available(report) &&
        report.workspace == target.workspace &&
        self.authorize_sync_workspace(ws, Read) is Allowed {
        let projection = @core.studio_associations(target, report)
        nodes.append(projection.nodes[:])
        if selected == Some(target) {
          writable = self.authorize_sync_workspace(ws, Write) is Allowed
          overviews.append(projection.overviews[:])
          if assist &&
            (
              !report.problems.is_empty() ||
              !report.archived_products.is_empty() ||
              !report.archived_components.is_empty() ||
              !report.trashed_items.is_empty()
            ) {
            notice = Some("Check the Studio catalog before creating a product.")
          }
        }
        continue
      }
    }
    notice = Some(
      "A source is unavailable. Restore access or review its links.",
    )
    for product in linked {
      guard product.source is Some(source) && source.target == target else {
        continue
      }
      let token = @runs.sha256_hex(
        @utf8.encode(ToJson::to_json((self.folder.path(), source)).stringify()),
      )
      let mask : @app.CatalogSource = {
        target: {
          project: @app.ProjectId("urn:mc:proj:unavailable") catch {
            _ => raise Refusal("Cannot mask the source.")
          },
          workspace: @app.WorkspaceId("urn:mc:ws:unavailable") catch {
            _ => raise Refusal("Cannot mask the source.")
          },
        },
        bundle: "",
        document: token,
      }
      hidden[source] = mask
      unavailable.push(mask)
    }
  }
  for product in linked {
    if product.source is None {
      nodes.push({
        item: product,
        kind: Product,
        targets: [],
        problems: [],
        revision: "",
      })
    }
  }
  {
    catalog: {
      nodes: ReadOnlyArray::from_array(nodes),
      writable,
      unavailable: ReadOnlyArray::from_array(unavailable),
    },
    overviews: ReadOnlyArray::from_array(overviews),
    hidden,
    notice,
  }
}

///|
/// The only authority is a new read of the registered checkout and Config DB.
async fn App::confirm_links(
  self : App,
  request : @app.SetupRequest,
  reviewed : @app.AssociationReview,
  current : @app.SetupData,
  sources : AssociationSources,
) -> @app.SetupData raise Refusal {
  let target = reviewed.target
  guard request.workspace == Some(target.workspace) &&
    request.project == Some(target.project) &&
    self.resolve_sync_workspace(target) is Ok(ws) &&
    self.authorize_sync_workspace(ws, Read) is Allowed else {
    raise Refusal("Choose a readable checkout and review the links again.")
  }
  self.require_setup_write()
  @core.confirm_associations(
    current,
    @core.visible_setup(current, sources.hidden),
    target,
    sources.catalog,
    reviewed,
  ) catch {
    err => raise Refusal(err.message())
  }
}
