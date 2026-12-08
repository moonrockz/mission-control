///|
fn run_kb_tree(
  files : Array[(String, String)],
  links~ : Array[(String, @core.FolderPath)] = [],
  inquiry : @core.Inquiry[@app.WorkspaceKnowledge],
) -> @app.WorkspaceKnowledge {
  let dirs : Map[String, Unit] = Map([])
  let file_map : Map[String, String] = Map([])
  let link_map : Map[String, @core.FolderPath] = Map([])
  for item in links {
    link_map[item.0] = item.1
  }
  for item in files {
    file_map[item.0] = item.1
    let mut cur = item.0
    while cur.rev_find("/") is Some(pos) && pos > 0 {
      cur = cur[:pos].to_owned()
      dirs[cur] = ()
    }
    dirs["/"] = ()
  }
  let mut step = inquiry
  for ;; {
    match step {
      Done(res) => return res
      RealPath(path, resume_fn) => {
        let key = path.to_string()
        let ans : @core.RealPathAnswer = match link_map.get(key) {
          Some(target) => Resolved(target)
          None =>
            if dirs.contains(key) || file_map.contains(key) {
              Resolved(path)
            } else {
              Missing
            }
        }
        step = resume_fn(ans)
      }
      Look(path, resume_fn) => {
        let key = path.to_string()
        let ans : @core.Looked = if file_map.contains(key) {
          File
        } else if dirs.contains(key) || link_map.contains(key) {
          Folder
        } else {
          Missing
        }
        step = resume_fn(ans)
      }
      Names(path, resume_fn) => {
        let prefix = path.to_string() + "/"
        let seen : Map[String, Unit] = Map([])
        for k in file_map.keys() {
          if k.has_prefix(prefix) {
            let rest = k[prefix.length():].to_owned()
            let seg = match rest.find("/") {
              Some(pos) => rest[:pos].to_owned()
              None => rest
            }
            if !seg.is_empty() {
              seen[seg] = ()
            }
          }
        }
        for k in dirs.keys() {
          if k.has_prefix(prefix) {
            let rest = k[prefix.length():].to_owned()
            let seg = match rest.find("/") {
              Some(pos) => rest[:pos].to_owned()
              None => rest
            }
            if !seg.is_empty() {
              seen[seg] = ()
            }
          }
        }
        for k in link_map.keys() {
          if k.has_prefix(prefix) {
            let rest = k[prefix.length():].to_owned()
            let seg = match rest.find("/") {
              Some(pos) => rest[:pos].to_owned()
              None => rest
            }
            if !seg.is_empty() {
              seen[seg] = ()
            }
          }
        }
        let entries : Array[String] = seen.keys().collect()
        step = resume_fn(Entries(ReadOnlyArray::from_array(entries)))
      }
      ReadFile(path, resume_fn) | ReadFileUpTo(path, _, resume_fn) => {
        let ans : @core.FileText = match file_map.get(path.to_string()) {
          Some(text) => Found(text)
          None => Missing
        }
        step = resume_fn(ans)
      }
      Run(_, resume_fn) => step = resume_fn(NotInstalled)
    }
  }
}

///|
test "inspect_workspace_knowledge loads OKF bundle documents, outlines, and link neighborhood" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:acme-11111111")
  let root = @core.FolderPath("/repo", Linux)
  let bundle_path = @core.FolderPath("/repo/kb/acme", Linux)
  let bundle_id = @app.SourceId("urn:mc:src:acme-11111111")
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [
      Bundle({
        id: bundle_id,
        name: @app.SourceName("acme"),
        kind: Okf(version="0.3"),
        container: Workspace,
        location: Subpath(@app.TreePath("kb/acme")),
        path: bundle_path,
        access: ReadWrite,
        status: Available,
        found_by: [@app.StrategyId::okf_scan()],
      }),
    ],
    problems: [],
  }
  let files : Array[(String, String)] = [
    (
      "/repo/kb/acme/index.md", "---\nokf_version: \"0.3\"\ntitle: Acme Retail\ndescription: Finance knowledge bundle.\n---\n# Subdirectories\n\n* [Metrics](metrics/index.md) - Headline metrics.\n",
    ),
    (
      "/repo/kb/acme/metrics/index.md", "---\ntitle: Metrics\n---\n# Metrics\n\n* [Revenue](revenue.md) - Recognized revenue.\n",
    ),
    (
      "/repo/kb/acme/metrics/revenue.md", "---\ntype: Metric\ntitle: Revenue\ndescription: Net delivered revenue.\ntags: [finance, revenue]\nstatus: stable\nverified:\n  - { by: human:ada@acme, at: 2026-07-01T09:00:00Z }\n---\n# Definition\n\nSee [Policies](../policies/missing.md) and [Metrics Index](index.md).\n\n## Reporting cuts\n\nBy fiscal year.\n",
    ),
  ]
  let kb = run_kb_tree(
    files,
    @core.inspect_workspace_knowledge(ws_id, root, sources),
  )
  assert_eq(kb.bundles.length(), 1)
  assert_eq(kb.bundles[0].title, "Acme Retail")
  assert_eq(kb.bundles[0].document_count, 3)
  assert_eq(kb.documents.length(), 3)
  // Root index comes first, then metrics/index.md, then metrics/revenue.md.
  assert_eq(kb.documents[0].bundle_path, "/index.md")
  assert_eq(kb.documents[1].bundle_path, "/metrics/index.md")
  assert_eq(kb.documents[2].bundle_path, "/metrics/revenue.md")

  let revenue = kb.documents[2]
  assert_eq(revenue.title, "Revenue")
  assert_eq(revenue.concept_type, Some("Metric"))
  assert_eq(revenue.status, Some("stable"))
  assert_eq(revenue.trust_tier, HumanReviewed)
  assert_eq(revenue.tags.iter().collect(), ["finance", "revenue"])
  assert_eq(revenue.headings.length(), 2)
  assert_true(
    revenue.outgoing_links
    .iter()
    .any(l => !l.broken && l.target_doc_id == Some(kb.documents[1].id)),
  )
  assert_true(
    revenue.outgoing_links
    .iter()
    .any(l => l.broken && l.destination == "../policies/missing.md"),
  )
  assert_true(
    revenue.incoming_links
    .iter()
    .any(bl => bl.source_doc_id == kb.documents[1].id),
  )
}

///|
test "inspect_workspace_knowledge skips files escaping the bundle container" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:acme-22222222")
  let root = @core.FolderPath("/repo", Linux)
  let bundle_path = @core.FolderPath("/repo/kb", Linux)
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [
      Bundle({
        id: @app.SourceId("urn:mc:src:kb-22222222"),
        name: @app.SourceName("kb"),
        kind: Folder,
        container: Workspace,
        location: Subpath(@app.TreePath("kb")),
        path: bundle_path,
        access: ReadWrite,
        status: Available,
        found_by: [@app.StrategyId::declared()],
      }),
    ],
    problems: [],
  }
  let kb = run_kb_tree(
    [
      ("/repo/kb/safe.md", "# Safe\n\nInside workspace.\n"),
      ("/repo/kb/escape.md", "# Secret\n\nShould not be read.\n"),
    ],
    links=[("/repo/kb/escape.md", @core.FolderPath("/etc/secret.md", Linux))],
    @core.inspect_workspace_knowledge(ws_id, root, sources),
  )
  assert_eq(kb.documents.length(), 1)
  assert_eq(kb.documents[0].bundle_path, "/safe.md")
  assert_true(kb.problems.iter().any(p => p.contains("escape.md")))
}

///|
test "inspect_workspace_knowledge resolves relative links across sibling bundles" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:acme-33333333")
  let root = @core.FolderPath("/repo", Linux)
  let acme_path = @core.FolderPath("/repo/kb/acme", Linux)
  let shared_path = @core.FolderPath("/repo/kb/shared", Linux)
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [
      Bundle({
        id: @app.SourceId("urn:mc:src:acme-33333333"),
        name: @app.SourceName("acme"),
        kind: Okf(version="0.3"),
        container: Workspace,
        location: Subpath(@app.TreePath("kb/acme")),
        path: acme_path,
        access: ReadWrite,
        status: Available,
        found_by: [@app.StrategyId::okf_scan()],
      }),
      Bundle({
        id: @app.SourceId("urn:mc:src:shared-33333333"),
        name: @app.SourceName("shared"),
        kind: Okf(version="0.3"),
        container: Workspace,
        location: Subpath(@app.TreePath("kb/shared")),
        path: shared_path,
        access: ReadWrite,
        status: Available,
        found_by: [@app.StrategyId::okf_scan()],
      }),
    ],
    problems: [],
  }
  let kb = run_kb_tree(
    [
      (
        "/repo/kb/acme/index.md", "---\nokf_version: \"0.3\"\ntitle: Acme\n---\n\nSee [Shared](../shared/index.md).\n",
      ),
      (
        "/repo/kb/shared/index.md", "---\nokf_version: \"0.3\"\ntitle: Shared\n---\n\nShared definitions.\n",
      ),
    ],
    @core.inspect_workspace_knowledge(ws_id, root, sources),
  )
  assert_eq(kb.documents.length(), 2)
  let acme_doc = kb.documents.iter().find_first(d => d.title == "Acme").unwrap()
  let shared_doc = kb.documents
    .iter()
    .find_first(d => d.title == "Shared")
    .unwrap()
  assert_true(
    acme_doc.outgoing_links
    .iter()
    .any(l => !l.broken && l.target_doc_id == Some(shared_doc.id)),
  )
  assert_true(
    shared_doc.incoming_links.iter().any(bl => bl.source_doc_id == acme_doc.id),
  )
}

///|
test "inspect_workspace_knowledge splits CR-only Markdown lines identically to OKF" {
  let ws_id = @app.WorkspaceId("urn:mc:ws:cr-11111111")
  let root = @core.FolderPath("/repo", Linux)
  let kb_path = @core.FolderPath("/repo/kb/ops", Linux)
  let sources : @core.DomainWorkspaceSources = {
    workspace: ws_id,
    sources: [
      Bundle({
        id: @app.SourceId("urn:mc:src:ops-11111111"),
        name: @app.SourceName("ops"),
        kind: Okf(version="0.3"),
        container: Workspace,
        location: Subpath(@app.TreePath("kb/ops")),
        path: kb_path,
        access: ReadWrite,
        status: Available,
        found_by: [@app.StrategyId::okf_scan()],
      }),
    ],
    problems: [],
  }
  let cr_doc = "---\rtitle: [Invalid\r---\r## Notes\rFirst.\r\r## Notes\rSecond.\r"
  let kb = run_kb_tree(
    [
      ("/repo/kb/ops/index.md", "---\nokf_version: \"0.3\"\ntitle: Ops\n---\n"),
      ("/repo/kb/ops/cr.md", cr_doc),
    ],
    @core.inspect_workspace_knowledge(ws_id, root, sources),
  )
  let doc = kb.documents
    .iter()
    .find_first(d => d.bundle_path == "/cr.md")
    .unwrap()
  assert_eq(doc.source_lines.length(), 8)
  assert_eq(doc.body_lines.length(), 5)
  assert_eq(doc.headings.length(), 2)
  assert_eq(doc.headings[0].line, 4)
  assert_eq(doc.headings[1].line, 7)
}
