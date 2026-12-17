// Gherkin acceptance tests exercising real temporary workspaces on disk
// against `@core.inspect_workspace_products` and
// `@core.inspect_workspace_dictionary` via `@server.RealMachine` (Task 4.4).

///|
priv struct WorkspaceFixture {
  root : @core.FolderPath
  mount_dir : @core.FolderPath
  user_cfg_dir : @core.FolderPath
  mut server : @server.RunningServer?
  mut ws_ref : @app.WorkspaceRef?
  mut products : @app.WorkspaceProducts?
  mut dictionary : @app.WorkspaceDictionary?
}

///|
async fn write_text(
  base : @core.FolderPath,
  rel : String,
  text : String,
) -> Unit {
  let target = base.join_tree(@app.TreePath(rel))
  if target.parent() is Some(parent) {
    @fs.mkdir(
      parent.to_string(),
      permission=0o755,
      recursive=true,
      allow_exist=true,
    )
  }
  @fs.write_file(target.to_string(), text, create_mode=CreateOrTruncate)
}

///|
async fn with_workspace(run : async (WorkspaceFixture) -> Unit) -> Unit {
  let platform = @server.machine_platform()
  let parent = @core.FolderPath(
    @fs.realpath(@fs.tmpdir(prefix="mc-products-")),
    platform,
  )
  defer @server.remove_tree(parent)
  let root = parent.join_tree(@app.TreePath("repo"))
  let mount_dir = parent.join_tree(@app.TreePath("mounted-kb"))
  let user_cfg_dir = parent.join_tree(@app.TreePath("user-cfg"))
  let home_dir = parent.join_tree(@app.TreePath("mc-home"))
  @fs.mkdir(
    root.to_string(),
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.mkdir(
    mount_dir.to_string(),
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.mkdir(
    user_cfg_dir.to_string(),
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  @fs.mkdir(
    home_dir.to_string(),
    permission=0o755,
    recursive=true,
    allow_exist=true,
  )
  let ws : WorkspaceFixture = {
    root,
    mount_dir,
    user_cfg_dir,
    server: None,
    ws_ref: None,
    products: None,
    dictionary: None,
  }
  let ready = @aqueue.Queue(kind=Unbounded)
  let instance = @core.BaseFolder::of_env(platform, {
    "MISSION_CONTROL_HOME": home_dir.to_string(),
  }).instance(@app.InstanceName::dev())
  @async.with_task_group(group => {
    let serving = group.spawn(no_wait=true, () => {
      @server.serve(
        {
          folder: instance,
          port: Free,
          version: @contracts.Version::current(),
        },
        running => ignore(ready.try_put(running) catch { _ => false }),
        reads=group,
      )
    })
    let running = ready.get()
    ws.server = Some(running)
    run(ws)
    running.stop()
    serving.wait()
  })
}

///|
async fn ensure_registered(
  ws : WorkspaceFixture,
) -> (@server.RunningServer, @app.WorkspaceRef) {
  guard ws.server is Some(server) else { fail("server is not running") }
  if ws.ws_ref is Some(ws_ref) {
    return (server, ws_ref)
  }
  let added = server.call(@app.add_project, {
    path: ws.root.to_string(),
    title: None,
    caption: None,
  })
  let listed = server.call(@app.list_workspaces, added.project.id)
  guard listed is Populated(set) else { fail("project has no workspace") }
  let ws_ref : @app.WorkspaceRef = {
    project: added.project.id,
    workspace: set.default_id(),
  }
  ws.ws_ref = Some(ws_ref)
  (server, ws_ref)
}

///|
async fn inspect_products_on(ws : WorkspaceFixture) -> @app.WorkspaceProducts {
  let host_env : @core.HostEnv = {
    platform: @server.machine_platform(),
    system_config_dir: None,
    user_config_dir: Some(ws.user_cfg_dir),
    env_vars: [],
  }
  @async.with_task_group(reads => {
    let machine = @server.RealMachine(reads)
    @server.derive_products(machine, ws.root, host_env)
  })
}

///|
async fn inspect_dictionary_on(
  ws : WorkspaceFixture,
) -> @app.WorkspaceDictionary {
  let host_env : @core.HostEnv = {
    platform: @server.machine_platform(),
    system_config_dir: None,
    user_config_dir: Some(ws.user_cfg_dir),
    env_vars: [],
  }
  @async.with_task_group(reads => {
    let machine = @server.RealMachine(reads)
    @server.derive_dictionary(machine, ws.root, host_env)
  })
}

///|
priv enum Pass {
  Record(Array[Scenario])
  Report(Iter[Scenario])
}

///|
priv struct Scenario {
  name : String
  actions : Array[async (WorkspaceFixture) -> Unit]
  results : Array[Result[Unit, Error]]
}

///|
priv struct ProductsWorld {
  pass : Pass
  mut scenario : Scenario?
  mut next_step : Int32
}

///|
fn ProductsWorld::step(
  self : ProductsWorld,
  action : async (WorkspaceFixture) -> Unit,
) -> Unit raise {
  guard self.scenario is Some(scenario) else { fail("No scenario began") }
  match self.pass {
    Record(_) => scenario.actions.push(action)
    Report(_) => {
      guard scenario.results.get(self.next_step) is Some(result) else {
        fail("The step did not run")
      }
      self.next_step += 1
      if result is Err(error) {
        raise error
      }
    }
  }
}

///|
fn require_report(ws : WorkspaceFixture) -> @app.ProductsReport raise {
  match ws.products {
    Some(Available(report)) => report
    Some(Unavailable(reason)) => fail("products unavailable: \{reason}")
    None => fail("products were not inspected")
  }
}

///|
impl @moonspec.World for ProductsWorld with fn configure(self, setup) {
  setup.given0("a registered Project with a custom Suite and Component", () => {
    self.step(association_fixture)
  })
  setup.when0("I confirm the Suite, its Component and a member Product", () => {
    self.step(ws => {
      save_associations(ws, ["/suite.md", "/plugin.md", "/one.md"])
    })
  })
  setup.then0("two Products have five paths and a broken member is visible", () => {
    self.step(check_associations)
  })
  setup.when0("I keep only the Suite and Component and remove all members", () => {
    self.step(remove_members)
  })
  setup.then0("setup reopens with both links and no resolved Product", () => {
    self.step(check_reopened_associations)
  })
  setup.given0("a shared vocabulary and a local mapping", () => {
    self.step(async fn(ws) {
      write_text(
        ws.root,
        ".mission-control/dictionary/local.ttl",
        @sample.local_terms,
      )
      install_vocabulary(ws, "1.0.0")
      check_mapping(ws, "1.0.0")
    })
  })
  setup.when0("a new release changes only the guide", () => {
    self.step(async fn(ws) { install_vocabulary(ws, "1.0.1") })
  })
  setup.then0("the mapping keeps the same identifier and both origins", () => {
    self.step(async fn(ws) { check_mapping(ws, "1.0.1") })
  })
  setup.when1("the consumer changes the installed {string}", (part : String) => {
    self.step(async fn(ws) {
      let sample = @sample.example("1.0.0")
      let rel = ".mission-control/standards/\{sample.snapshot.digest.text()}/terms.ttl"
      match part {
        "vocabulary" => write_text(ws.root, rel, "# changed")
        "UTF-8 bytes" => {
          let path = ws.root.join_tree(@app.TreePath(rel))
          let start = @sample.vocabulary.replace(old="�", new="")
          @fs.write_file(path.to_string(), @utf8.encode(start) + b"\xff")
        }
        "release" =>
          write_text(
            ws.root,
            ".mission-control/standards.lock.json",
            sample.graph.encode().replace_all(old="1.0.0", new="2.0.0"),
          )
        _ => fail("unknown part: \{part}")
      }
      let repo = @extension.RepositoryPath(ws.root.to_string())
      let refused = try {
        ignore(@host.standards(repo, Check))
        false
      } catch {
        _ => true
      }
      @expect.expect(refused).to_be_true()
    })
  })
  setup.then1("the server reports {string} and keeps only the local reviewer", (
    problem : String,
  ) => {
    self.step(async fn(ws) {
      let dict = inspect_dictionary_on(ws)
      @expect.expect_all(e => {
        e
        .expect(dict.problems.iter().any(p => p.contains(problem)))
        .to_be_true()
        e
        .expect(dict.concepts.iter().any(t => t.iri == @sample.reviewer))
        .to_be_false()
        e
        .expect(dict.concepts.iter().any(t => t.iri == "urn:local:reviewer"))
        .to_be_true()
      })
    })
  })
  setup.before_test_case(ctx => {
    let name = ctx.scenario().scenario_name
    self.next_step = 0
    self.scenario = Some(
      match self.pass {
        Record(scenarios) => {
          let scenario = { name, actions: [], results: [], }
          scenarios.push(scenario)
          scenario
        }
        Report(scenarios) => {
          guard scenarios.next() is Some(scenario) else {
            fail("No result for \{name}")
          }
          @expect.expect(scenario.name).to_equal(name)
          scenario
        }
      },
    )
  })
  setup.given1(
    "a real temporary workspace with a product suite bundle {string}",
    (bundle_rel : String) => {
      self.step(async fn(ws) {
        write_text(
          ws.root,
          "\{bundle_rel}/index.md",
          "---\nokf_version: \"0.3\"\ntitle: Office\n---\n",
        )
        write_text(
          ws.root,
          "\{bundle_rel}/suite.md",
          "---\ntype: Product Suite\ntitle: Microsoft Office\nversion: \"365\"\nversioning_strategy: custom\nlifecycle: active\nowner: workplace-it\nproducts: [/word/product.md]\nx-license-tier: enterprise\n---\n\n## Charter\n\nOffice productivity suite.\n",
        )
        write_text(
          ws.root,
          "\{bundle_rel}/word/product.md",
          "---\ntype: Product\ntitle: Word\nversion: \"2024\"\n---\n\n## Charter\n\nWord processor.\n",
        )
        write_text(
          ws.root,
          "\{bundle_rel}/word/editor/component.md",
          "---\ntype: Component\ntitle: Editor\nkind: ui\nconnections:\n  - target: ../renderer/component.md\n    relation: calls\n    protocol: IPC\n---\n\n## Charter\n\nRich text editor.\n",
        )
        write_text(
          ws.root,
          "\{bundle_rel}/word/renderer/component.md",
          "---\ntype: Component\ntitle: Renderer\nkind: library\n---\n\n## Charter\n\nLayout renderer.\n",
        )
        write_text(
          ws.root,
          "\{bundle_rel}/word/editor/reqs/v1.md",
          "---\ntype: Requirements\ntitle: Editor v1\nversion: \"1.0.0\"\ndate: \"2026-12-09\"\n---\n",
        )
      })
    },
  )
  setup.given(
    "a real temporary workspace with a standalone component bundle and a mounted product bundle",
    _ => {
      self.step(async fn(ws) {
        write_text(
          ws.root,
          "kb/cli/index.md",
          "---\nokf_version: \"0.3\"\ntitle: CLI\n---\n",
        )
        write_text(
          ws.root,
          "kb/cli/component.md",
          "---\ntype: Component\ntitle: Standalone CLI\ncharter: /charter.md\nkind: cli\n---\n",
        )
        write_text(
          ws.root,
          "kb/cli/charter.md",
          "---\ntype: Charter\ntitle: CLI Charter\n---\n\nStandalone CLI purpose.\n",
        )
        write_text(
          ws.mount_dir,
          "auth/index.md",
          "---\nokf_version: \"0.3\"\ntitle: Auth\n---\n",
        )
        write_text(
          ws.mount_dir,
          "auth/product.md",
          "---\ntype: Product\ntitle: Auth Service\n---\n\n## Charter\n\nIdentity provider.\n",
        )
        let mount_path_escaped = ws.mount_dir
          .to_string()
          .replace_all(old="\\", new="\\\\")
        write_text(
          ws.user_cfg_dir,
          "mission-control.toml",
          "[workspace.mounts.shared]\nkind = \"folder\"\nrole = \"knowledge-base\"\npath = \"\{mount_path_escaped}\"\naccess = \"read-only\"\n",
        )
      })
    },
  )
  setup.given("an empty real temporary workspace", _ => self.step(_ws => ()))
  setup.given(
    "an empty real temporary workspace registered on a running server",
    _ => self.step(async fn(ws) { ignore(ensure_registered(ws)) }),
  )
  setup.when3(
    "I create product {string} in bundle {string} at {string} with bootstrap enabled",
    (title : String, bundle_dir : String, doc_path : String) => {
      self.step(async fn(ws) {
        let (server, ws_ref) = ensure_registered(ws)
        let reply = server.call(@app.save_product_resource, {
          workspace: ws_ref,
          mode: Create({
            kind: Product,
            bundle_dir,
            document_path: doc_path,
            bootstrap_bundle: true,
            title,
            description: Some("Acceptance product."),
            component_kind: None,
            version: Some("1.0.0"),
            versioning_strategy: Some(SemVer),
            lifecycle: Some(Active),
            owner: Some("platform"),
            suite: None,
            member_products: [],
            parent_product: None,
            repositories: [],
            tags: [],
            charter: Some(
              Inline(
                preamble="Acceptance charter.",
                why_it_exists=Some("End-to-end verification."),
                who_it_serves=None,
                what_it_does_not_do=None,
              ),
            ),
            requirements: [],
            connections: [],
            depends_on: [],
            attributes: [],
          }),
        })
        guard reply is Applied(report~, ..) else {
          fail("expected Applied on create, got \{@debug.to_string(reply)}")
        }
        ws.products = Some(Available(report))
      })
    },
  )
  setup.when3("I update product {string} {string} to version {string}", (
    bundle_label : String,
    doc_path : String,
    version : String,
  ) => {
    self.step(async fn(ws) {
      let (server, ws_ref) = ensure_registered(ws)
      let report = require_report(ws)
      let prod = report.products
        .iter()
        .find_first(p => {
          p.bundle_label == bundle_label && p.document_path == doc_path
        })
        .unwrap()
      let patch : @app.UpdateProductPatch = {
        ..@app.UpdateProductPatch::empty(
          bundle_label~,
          document_path=doc_path,
          expected_fingerprint=prod.document_fingerprint.unwrap(),
        ),
        version: Set(version),
      }
      let reply = server.call(@app.save_product_resource, {
        workspace: ws_ref,
        mode: Update(patch),
      })
      guard reply is Applied(report=next, ..) else {
        fail("expected Applied on update, got \{@debug.to_string(reply)}")
      }
      ws.products = Some(Available(next))
    })
  })
  setup.when3("I archive product {string} {string} with note {string}", (
    bundle_label : String,
    doc_path : String,
    note : String,
  ) => {
    self.step(async fn(ws) {
      let (server, ws_ref) = ensure_registered(ws)
      let report = require_report(ws)
      let prod = report.products
        .iter()
        .find_first(p => {
          p.bundle_label == bundle_label && p.document_path == doc_path
        })
        .unwrap()
      let reply = server.call(@app.archive_product_resource, {
        workspace: ws_ref,
        bundle_label,
        document_path: doc_path,
        expected_fingerprint: prod.document_fingerprint.unwrap(),
        note: Some(note),
        children: RefuseIfActiveChildren,
      })
      guard reply is Applied(report=next, ..) else {
        fail("expected Applied on archive, got \{@debug.to_string(reply)}")
      }
      ws.products = Some(Available(next))
    })
  })
  setup.when2("I restore archived product {string} {string}", (
    bundle_label : String,
    doc_path : String,
  ) => {
    self.step(async fn(ws) {
      let (server, ws_ref) = ensure_registered(ws)
      let report = require_report(ws)
      let arch = report.archived_products
        .iter()
        .find_first(a => {
          a.bundle_label == bundle_label && a.document_path == doc_path
        })
        .unwrap()
      let reply = server.call(@app.restore_product_resource, {
        workspace: ws_ref,
        target: FromArchive(
          bundle_label~,
          document_path=doc_path,
          expected_fingerprint=arch.document_fingerprint,
        ),
      })
      guard reply is Applied(report=next, ..) else {
        fail(
          "expected Applied on archive restore, got \{@debug.to_string(reply)}",
        )
      }
      ws.products = Some(Available(next))
    })
  })
  setup.when2("I move product {string} {string} to the recycle bin", (
    bundle_label : String,
    doc_path : String,
  ) => {
    self.step(async fn(ws) {
      let (server, ws_ref) = ensure_registered(ws)
      let report = require_report(ws)
      let prod = report.products
        .iter()
        .find_first(p => {
          p.bundle_label == bundle_label && p.document_path == doc_path
        })
        .unwrap()
      let reply = server.call(@app.bin_product_resource, {
        workspace: ws_ref,
        bundle_label,
        document_path: doc_path,
        expected_fingerprint: prod.document_fingerprint.unwrap(),
        children: RefuseIfActiveChildren,
      })
      guard reply is Applied(report=next, ..) else {
        fail("expected Applied on bin, got \{@debug.to_string(reply)}")
      }
      ws.products = Some(Available(next))
    })
  })
  setup.when("I restore the first recycle bin entry", _ => {
    self.step(async fn(ws) {
      let (server, ws_ref) = ensure_registered(ws)
      let report = require_report(ws)
      let entry_id = report.trashed_items[0].id
      let reply = server.call(@app.restore_product_resource, {
        workspace: ws_ref,
        target: FromTrash(entry_id~),
      })
      guard reply is Applied(report=next, ..) else {
        fail(
          "expected Applied on trash restore, got \{@debug.to_string(reply)}",
        )
      }
      ws.products = Some(Available(next))
    })
  })
  setup.when("I permanently purge all recycle bin entries", _ => {
    self.step(async fn(ws) {
      let (server, ws_ref) = ensure_registered(ws)
      let report = require_report(ws)
      let ids = ReadOnlyArray::from_array(
        report.trashed_items.iter().map(e => e.id).collect(),
      )
      let reply = server.call(@app.purge_product_trash, {
        workspace: ws_ref,
        target: All(expected_entry_ids=ids),
      })
      guard reply is Applied(report=next, ..) else {
        fail("expected Applied on purge, got \{@debug.to_string(reply)}")
      }
      ws.products = Some(Available(next))
    })
  })
  setup.then2("{string} and {string} exist on disk", (p1 : String, p2 : String) => {
    self.step(async fn(ws) {
      let e1 = @fs.exists(ws.root.join_tree(@app.TreePath(p1)).to_string())
      let e2 = @fs.exists(ws.root.join_tree(@app.TreePath(p2)).to_string())
      @expect.expect_all(s => {
        s.expect(e1, label=p1).to_equal(true)
        s.expect(e2, label=p2).to_equal(true)
      })
    })
  })
  setup.then2("active product {string} is reported with version {string}", (
    title : String,
    version : String,
  ) => {
    self.step(ws => {
      let report = require_report(ws)
      let prod = report.products
        .iter()
        .find_first(p => p.title == title)
        .unwrap()
      @expect.expect(prod.version, label="version").to_equal(Some(version))
    })
  })
  setup.then2(
    "archived product {string} is reported and active products count is {int}",
    (title : String, active_count : Int32) => {
      self.step(ws => {
        let report = require_report(ws)
        let has_arch = report.archived_products
          .iter()
          .any(a => a.title == title)
        @expect.expect_all(s => {
          s.expect(has_arch, label="archived").to_equal(true)
          s
          .expect(report.products.length(), label="active count")
          .to_equal(active_count)
        })
      })
    },
  )
  setup.then2("{string} is absent from disk and recycle bin has {int} entry", (
    rel : String,
    count : Int32,
  ) => {
    self.step(async fn(ws) {
      let exists = @fs.exists(ws.root.join_tree(@app.TreePath(rel)).to_string())
      let report = require_report(ws)
      @expect.expect_all(s => {
        s.expect(exists, label="exists").to_equal(false)
        s
        .expect(report.trashed_items.length(), label="trash count")
        .to_equal(count)
      })
    })
  })
  setup.then2(
    "{string} is absent from disk and recycle bin has {int} entries",
    (rel : String, count : Int32) => {
      self.step(async fn(ws) {
        let exists = @fs.exists(
          ws.root.join_tree(@app.TreePath(rel)).to_string(),
        )
        let report = require_report(ws)
        @expect.expect_all(s => {
          s.expect(exists, label="exists").to_equal(false)
          s
          .expect(report.trashed_items.length(), label="trash count")
          .to_equal(count)
        })
      })
    },
  )
  setup.then2("{string} exists on disk and recycle bin has {int} entries", (
    rel : String,
    count : Int32,
  ) => {
    self.step(async fn(ws) {
      let exists = @fs.exists(ws.root.join_tree(@app.TreePath(rel)).to_string())
      let report = require_report(ws)
      @expect.expect_all(s => {
        s.expect(exists, label="exists").to_equal(true)
        s
        .expect(report.trashed_items.length(), label="trash count")
        .to_equal(count)
      })
    })
  })
  setup.when("the server inspects workspace products", _ => {
    self.step(async fn(ws) { ws.products = Some(inspect_products_on(ws)) })
  })
  setup.when("the server inspects workspace dictionary", _ => {
    self.step(async fn(ws) { ws.dictionary = Some(inspect_dictionary_on(ws)) })
  })
  setup.then4(
    "the reply includes suite {string} with version {string} and attribute {string} = {string}",
    (title : String, version : String, attr_key : String, attr_val : String) => {
      self.step(ws => {
        let report = require_report(ws)
        let suite = report.products
          .iter()
          .find_first(p => p.title == title)
          .unwrap()
        @expect.expect_all(s => {
          s.expect(suite.kind, label="kind").to_equal(Suite)
          s.expect(suite.version, label="version").to_equal(Some(version))
          s
          .expect(
            suite.attributes.contains({
              key: attr_key,
              value: attr_val,
              is_scalar: true,
            }),
            label="attribute",
          )
          .to_equal(true)
        })
      })
    },
  )
  setup.then3(
    "product {string} belongs to suite {string} and has component {string}",
    (prod_title : String, suite_title : String, comp_title : String) => {
      self.step(ws => {
        let report = require_report(ws)
        let prod = report.products
          .iter()
          .find_first(p => p.title == prod_title)
          .unwrap()
        @expect.expect_all(s => {
          s
          .expect(prod.suite.map(r => r.title), label="suite")
          .to_equal(Some(suite_title))
          s
          .expect(
            prod.components.iter().any(c => c.title == comp_title),
            label="component",
          )
          .to_equal(true)
        })
      })
    },
  )
  setup.then3(
    "component {string} has an inline charter and requirement {string} version {string}",
    (comp_title : String, req_title : String, req_ver : String) => {
      self.step(ws => {
        let report = require_report(ws)
        let mut found : @app.DeclaredComponent? = None
        for p in report.products {
          for c in p.components {
            if c.title == comp_title {
              found = Some(c)
            }
          }
        }
        let comp = found.unwrap()
        let is_inline = match comp.charter {
          Present(ch) => ch.source == InlineSection
          Missing => false
        }
        let has_req = comp.requirements
          .iter()
          .any(r => r.title == req_title && r.version == Some(req_ver))
        @expect.expect_all(s => {
          s.expect(is_inline, label="inline charter").to_equal(true)
          s.expect(has_req, label="requirement").to_equal(true)
        })
      })
    },
  )
  setup.then4(
    "component {string} has connection to {string} with relation {string} and protocol {string}",
    (
      comp_title : String,
      target_title : String,
      relation : String,
      protocol : String,
    ) => {
      self.step(ws => {
        let report = require_report(ws)
        let mut found : @app.DeclaredComponent? = None
        for p in report.products {
          for c in p.components {
            if c.title == comp_title {
              found = Some(c)
            }
          }
        }
        let comp = found.unwrap()
        let ok = comp.connections
          .iter()
          .any(c => {
            c.target_title == target_title &&
            c.relation == relation &&
            c.protocol == Some(protocol)
          })
        @expect.expect(ok, label="connection").to_equal(true)
      })
    },
  )
  setup.then2(
    "standalone component {string} has a linked charter from {string}",
    (comp_title : String, charter_path : String) => {
      self.step(ws => {
        let report = require_report(ws)
        let comp = report.standalone_components
          .iter()
          .find_first(c => c.title == comp_title)
          .unwrap()
        let matches_linked = match comp.charter {
          Present(ch) =>
            ch.source ==
            LinkedDocument(
              bundle_label=comp.bundle_label,
              document_path=charter_path,
            )
          Missing => false
        }
        @expect.expect(matches_linked, label="linked charter").to_equal(true)
      })
    },
  )
  setup.then2(
    "mounted product {string} is reported under bundle {string} with read-only access",
    (prod_title : String, bundle_label : String) => {
      self.step(ws => {
        let report = require_report(ws)
        let prod = report.products
          .iter()
          .find_first(p => p.title == prod_title)
          .unwrap()
        @expect.expect_all(s => {
          s.expect(prod.bundle_label, label="bundle").to_equal(bundle_label)
          s.expect(prod.access, label="access").to_equal(ReadOnly)
        })
      })
    },
  )
  setup.then3(
    "graph {string} is present with origin {string} and class {string}",
    (graph_id : String, origin_name : String, class_local : String) => {
      self.step(ws => {
        guard ws.dictionary is Some(dict) else {
          fail("dictionary was not inspected")
        }
        let graph = dict.graphs
          .iter()
          .find_first(g => g.id == graph_id)
          .unwrap()
        let has_class = dict.concepts
          .iter()
          .any(c => {
            c.graph_id == graph_id &&
            c.kind == Class &&
            c.iri == "urn:mc:vocab#\{class_local}"
          })
        @expect.expect_all(s => {
          s
          .expect(graph.origin.wire_name(), label="origin")
          .to_equal(origin_name)
          s.expect(has_class, label="class").to_equal(true)
        })
      })
    },
  )
}

///|
async fn run_products_feature(file : String) -> Unit {
  let options = @moonspec.RunOptions::RunOptions([
    @moonspec.FeatureSource::File("products-acceptance/features/\{file}"),
  ])
  let scenarios = []
  @moonspec.run_or_fail(
    () => { pass: Record(scenarios), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(scenarios.is_empty()).to_equal(false)
  for scenario in scenarios {
    @async.with_timeout(60_000, () => {
      with_workspace(ws => {
        for action in scenario.actions {
          try action(ws) catch {
            error => {
              scenario.results.push(Err(error))
              break
            }
          } noraise {
            _ => scenario.results.push(Ok(()))
          }
        }
      })
    })
  }
  let results = scenarios.iter()
  @moonspec.run_or_fail(
    () => { pass: Report(results), scenario: None, next_step: 0, },
    options,
  )
  @expect.expect(results.next() is None).to_equal(true)
}

///|
async test "workspace products and intrinsic vocabulary acceptance scenarios" {
  run_products_feature("products.feature")
}
