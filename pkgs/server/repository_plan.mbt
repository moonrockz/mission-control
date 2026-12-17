///|
priv struct RepositoryPlan {
  destination : RepositoryDestination
  identity : String?
  files : ReadOnlyArray[(@core.AuthoringRelPath, Bytes)]
  report : @app.RepositorySetupReport
}

///|
let starter_flow =
  #|workflow: local-review
  #|initial: plan
  #|stages:
  #|  - id: plan
  #|    label: Plan
  #|    produces:
  #|      - kind: proposal
  #|  - id: review
  #|    label: Review
  #|    requires:
  #|      - kind: proposal
  #|transitions:
  #|  - from: plan
  #|    to: review
  #|

///|
fn repository_templates(
  options : @app.RepositoryOptions,
  detected : @app.RepositoryOptions,
  title : String,
  dictionary~ : Bool,
  spec~ : Bool,
  starter~ : Bool,
) -> Array[(String, String)] {
  let files = []
  if starter {
    files.push(("README.md", "# " + title + "\n"))
  }
  let product = options.product && !detected.product
  if (product || options.knowledge) && !detected.knowledge {
    let link = if product { "\n* [Product](product.md)\n" } else { "" }
    files.push(
      (
        "kb/index.md",
        "---\nokf_version: \"0.3\"\ntitle: Project knowledge\n---\n\n# Project knowledge\n" +
        link,
      ),
    )
  }
  if product {
    files.push(
      (
        "kb/product.md",
        "---\ntype: Product\ntitle: " +
        Json::string(title).stringify() +
        "\n---\n\n## Charter\n\n## Team\n",
      ),
    )
  }
  if options.knowledge && !dictionary {
    files.push(
      (
        ".mission-control/dictionary/local.ttl", "@prefix skos: <http://www.w3.org/2004/02/skos/core#> .\n",
      ),
    )
  }
  if options.workflow {
    if !spec {
      files.push(("openspec/config.yaml", "schema: spec-driven\n"))
    }
    if !detected.workflow {
      files.push((".mission-control/workflows/local-review.yaml", starter_flow))
    }
  }
  files
}

///|
/// Examine only known paths and their ancestors. A missing ancestor is
/// distinct from a broken link or a directory we cannot read.
async fn setup_probe(
  root : @core.FolderPath,
  relative : String,
  stamps : Array[String],
) -> @fs.FileKind? raise Refusal {
  let mut path = root
  let segments = relative.split("/").collect()
  for i, segment in segments {
    path = path.child(segment.to_owned())
    match repository_kind(path) {
      None => return None
      Some(Directory) => ()
      Some(Regular) => {
        guard i == segments.length() - 1 else {
          raise Refusal(
            "A file blocks " + relative + ". Check its parent directory.",
          )
        }
        let data = read_regular_file_bytes_capped(path, 2097152L) catch {
          _ => None
        }
        guard data is Some(bytes) else {
          raise Refusal(
            "Cannot safely inspect " +
            relative +
            ". Check size and permissions.",
          )
        }
        stamps.push(relative + "=" + @runs.sha256_hex(bytes))
        return Some(Regular)
      }
      _ => raise Refusal("Unsafe file or symbolic link at " + relative + ".")
    }
  }
  stamps.push(relative + "/")
  Some(Directory)
}

///|
async fn App::repository_plan(
  self : App,
  request : @app.RepositorySetupRequest,
) -> RepositoryPlan raise Refusal {
  let destination = self.repository_destination(request.target)
  let root = destination.root
  let keep = []
  let add = []
  let conflicts = []
  let stamps = [
    root.canonical_key(),
    ToJson::to_json(request.target).stringify(),
    ToJson::to_json(request.options).stringify(),
  ]
  let demo = destination.operation is (CreateDemo | Reset(_) | Exit(_))
  let existing = destination.operation is Configure(_)
  let identity = if existing { Some(setup_identity(root)) } else { None }
  if identity is Some(id) {
    stamps.push(id)
  }
  self.require_setup_access(root, Write)
  let mut product = false
  let mut local_index = false
  let mut kb = false
  let mut workflow = false
  let mut dictionary = false
  let mut spec = false
  if destination.origin is Some(origin) {
    stamps.push(setup_identity(origin))
    stamps.push(origin.canonical_key())
    keep.push("Original repository and all its files · " + origin.to_string())
  }
  match destination.operation {
    Exit(_) => {
      keep.push("All demo files · " + root.to_string())
      add.push("Leave the demo and remove only its registration")
    }
    Configure(registered) => {
      keep.push("Git history, index, working files and existing relationships")
      if registered is Some(ws) {
        let entry = self.entry_of(ws.project)
        stamps.push(ws.to_json().stringify())
        stamps.push(entry.membership_revision())
        keep.push("Registered project · " + entry.title.to_string())
        let data = read_stored_setup(self.folder.file("setup.json")).data
        for link in data.products {
          if link.project == Some(ws.project) {
            product = true
            if link.product.source is Some(source) &&
              !(self.resolve_sync_workspace(source.target) is Ok(peer) &&
              self.authorize_sync_workspace(peer, Read) is Allowed) {
              keep.push("Unavailable source · Review access in Project setup")
              continue
            }
            keep.push("Product · " + link.product.label())
            for record in data.records {
              if record.party.kind is Team &&
                record.relation is Some(Owns(p)) &&
                p.same_product(link.product) {
                keep.push("Team · " + record.party.name)
              }
            }
          }
        }
      } else {
        add.push("Register the local checkout")
      }
      if repository_kind(root.child(".git")) is Some(Directory) {
        guard store_identity(root.child(".git")) is Some(identity) else {
          raise Refusal("Cannot identify this Git repository.")
        }
        stamps.push(identity)
      }
      // Check every layer before the product reader can open any of them.
      for relative in @core.workspace_layered_config_files {
        let kind = setup_probe(root, relative, stamps) catch {
          Refusal(message) => {
            conflicts.push(message)
            continue
          }
        }
        match kind {
          Some(Regular) => keep.push("Configuration · " + relative)
          Some(_) =>
            conflicts.push("Expected a configuration file at " + relative)
          None => ()
        }
      }
      if conflicts.is_empty() {
        // Reuse the bounded catalog and RDF readers with only in-tree
        // sources. Preview never loads configured mounts or provider state.
        let workspace = @core.workspace_id_of(root)
        let sources = answer(
          @core.compose_workspace_sources(
            workspace,
            root,
            @core.default_source_adapters(),
            @core.default_mount_providers(),
            [],
            [],
          ),
          self.machine,
        )
        for source in sources.sources {
          if source is Bundle(bundle) &&
            bundle.status is Available &&
            bundle.kind is Okf(_) {
            keep.push("Knowledge · " + bundle.path.to_string())
            kb = true
          }
        }
        match
          answer(
            @core.load_local_writable_product_bundles(root, sources).map(loaded => {
              @core.project_loaded_workspace_products(workspace, loaded)
            }),
            self.machine,
          ) {
          Available(catalog) =>
            for item in catalog.products {
              if item.kind is Product {
                product = true
                keep.push(
                  "Product · " +
                  item.title +
                  " · " +
                  item.bundle_label +
                  item.document_path,
                )
                if item.owner is Some(owner) {
                  keep.push("Team or owner · " + owner)
                }
              }
            }
          Unavailable(_) =>
            conflicts.push("Cannot inspect the local product catalog.")
        }
      }
      for
        (label, relative, directory) in [
          ("Knowledge", "kb/index.md", false),
          ("Document", "kb/product.md", false),
          ("Dictionary", ".mission-control/dictionary", true),
          ("OpenSpec", "openspec/config.yaml", false),
          ("Workflow", ".mission-control/workflows", true),
        ] {
        let kind = setup_probe(root, relative, stamps) catch {
          Refusal(message) => {
            conflicts.push(message)
            continue
          }
        }
        if kind is None {
          continue
        }
        if (kind is Some(Directory)) != directory {
          conflicts.push("Check the file type at " + relative)
          continue
        }
        keep.push(label + " · " + relative)
        match relative {
          "kb/index.md" => {
            kb = true
            local_index = true
          }
          ".mission-control/dictionary" | ".mission-control/workflows" => {
            let dir = root
              .child(".mission-control")
              .child(
                if relative.has_suffix("dictionary") {
                  "dictionary"
                } else {
                  "workflows"
                },
              )
            let entries = @fs.readdir(dir.to_string(), sort=true) catch {
              _ => {
                conflicts.push("Cannot read " + relative)
                continue
              }
            }
            let terms = relative.has_suffix("dictionary")
            for name in entries {
              let template = if terms {
                name.has_suffix(".ttl")
              } else {
                name.has_suffix(".yaml") || name.has_suffix(".yml")
              }
              if template && repository_kind(dir.child(name)) is Some(Regular) {
                if terms {
                  dictionary = true
                } else {
                  workflow = true
                }
                break
              }
            }
          }
          "openspec/config.yaml" => spec = true
          _ => ()
        }
      }
    }
    CreateDemo | CreateStarter | Reset(_) => {
      if repository_kind(root) is Some(_) ||
        (demo && repository_kind(self.demo_proof(root)) is Some(_)) {
        conflicts.push(
          "This destination already exists. Choose another name or review it as an existing repository.",
        )
      }
      add.push("Create a local Git repository on main and register it")
      if demo {
        add.push(
          "Commit the Orbit Calendar sample locally · simulated activity only",
        )
      }
      if destination.operation is Reset(_) {
        add.push(
          "Switch to the fresh demo and retire only the old registration",
        )
      }
    }
  }
  if existing && kb && !product && request.options.product && !local_index {
    conflicts.push(
      "Choose the existing knowledge bundle in Product catalog to add a product, or clear Product and team details.",
    )
  }
  let detected : @app.RepositoryOptions = { product, knowledge: kb, workflow, }
  let candidates = match destination.operation {
    Exit(_) => []
    CreateDemo | Reset(_) => orbit_files()
    Configure(_) | CreateStarter =>
      repository_templates(
        request.options,
        detected,
        root.name(),
        dictionary~,
        spec~,
        starter=!existing,
      )
  }
  let files = []
  let tracked = if existing &&
    !candidates.is_empty() &&
    repository_kind(root.child(".git")) is Some(_) {
    setup_tracked_paths(root, candidates.map(item => item.0))
  } else {
    []
  }
  for (relative, text) in candidates {
    if tracked.contains(relative) {
      conflicts.push("Git tracks a deleted path · " + relative)
      continue
    }
    let path = @core.AuthoringRelPath(relative, root.platform()) catch {
      _ => raise Refusal("Invalid setup path " + relative)
    }
    if existing {
      let kind = setup_probe(root, relative, stamps) catch {
        Refusal(message) => {
          conflicts.push(message)
          continue
        }
      }
      if kind is Some(_) {
        conflicts.push("Already exists · " + relative)
        continue
      }
    }
    let bytes = @utf8.encode(text)
    files.push((path, bytes))
    add.push(relative)
    stamps.push(relative + "=" + @runs.sha256_hex(bytes))
  }
  let digest = @runs.sha256_hex(
    @utf8.encode(ToJson::to_json((stamps, keep, add, conflicts)).stringify()),
  )
  let report : @app.RepositorySetupReport = {
    path: root.to_string(),
    keep: ReadOnlyArray::from_array(keep),
    add: ReadOnlyArray::from_array(add),
    conflicts: ReadOnlyArray::from_array(conflicts),
    digest,
    demo,
    detected,
    applied: false,
    open: None,
  }
  { destination, identity, files: ReadOnlyArray::from_array(files), report, }
}
