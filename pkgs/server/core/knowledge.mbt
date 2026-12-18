///|
/// The most Markdown files loaded from one knowledge bundle.
pub let max_kb_files_per_bundle : Int32 = 512

///|
/// The deepest folder level entered when walking a knowledge bundle.
pub let kb_walk_depth_limit : Int32 = 16

///|
/// The most bytes read from one knowledge base Markdown file (2 MiB).
pub let max_kb_file_bytes : Int32 = 2_097_152

///|
priv struct KbBundleSpec {
  bundle : DomainBundleSource
  containment_root : FolderPath
}

///|
priv struct KbFileCandidate {
  path : FolderPath
  rel : String
}

///|
priv struct KbFileToRead {
  real : FolderPath
  rel : String
}

///|
priv struct KbWalk {
  spec : KbBundleSpec
  skip_keys : Map[String, Unit]
  problems : Array[String]
  found : Array[KbFileCandidate]
  seen : Map[String, Unit]
  mut stopped : Bool
  mut depth_reported : Bool
}

///|
fn kb_read_limit() -> ReadLimit {
  ReadLimit(max_kb_file_bytes) catch {
    _ => abort("max_kb_file_bytes is within ReadLimit bounds")
  }
}

///|
fn kb_split_lines(text : String) -> ReadOnlyArray[String] {
  ReadOnlyArray::from_array(@okf.split_lines(text).map(line => line.text))
}

///|
fn kb_doc_kind_wire(kind : @okf.DocKind) -> @app.WireKnowledgeDocKind {
  match kind {
    RootIndex => RootIndex
    SubIndex => SubIndex
    Concept => Concept
    Log => Log
    NonConcept => Document
  }
}

///|
fn kb_trust_tier_wire(tier : @okf.TrustTier) -> @app.WireKnowledgeTrustTier {
  match tier {
    Unverified => Unverified
    MachineConfirmed => MachineConfirmed
    HumanReviewed => HumanReviewed
  }
}

///|
fn KbWalk::label(self : KbWalk, rel : Array[String]) -> String {
  let base = self.spec.bundle.name.to_string()
  if rel.is_empty() {
    base
  } else {
    "\{base}/\{rel.join("/")}"
  }
}

///|
fn walk_kb_markdown_files(
  spec : KbBundleSpec,
  other_bundle_roots : ReadOnlyArray[FolderPath],
  problems : Array[String],
) -> Inquiry[Array[KbFileToRead]] {
  let skip_keys : Map[String, Unit] = Map([])
  for other in other_bundle_roots {
    if !other.same_folder(spec.bundle.path) {
      skip_keys.set(other.canonical_key(), ())
    }
  }
  let walk : KbWalk = {
    spec,
    skip_keys,
    problems,
    found: [],
    seen: Map([]),
    stopped: false,
    depth_reported: false,
  }
  RealPath(spec.bundle.path, answer => {
    walk_kb_folder(walk, [], answer).then(_ => resolve_kb_files(walk))
  })
}

///|
fn walk_kb_folder(
  walk : KbWalk,
  rel : Array[String],
  answer : RealPathAnswer,
) -> Inquiry[Unit] {
  match answer {
    Missing => Done(())
    TimedOut => {
      walk.problems.push("\{walk.label(rel)}: cannot read (timed out)")
      Done(())
    }
    Failed(reason) => {
      walk.problems.push("\{walk.label(rel)}: cannot read (\{reason})")
      Done(())
    }
    Resolved(real) => {
      if !walk.spec.containment_root.contains(real) {
        walk.problems.push(
          "\{walk.label(rel)}: skipped (outside the bundle container)",
        )
        return Done(())
      }
      let key = real.canonical_key()
      if walk.seen.contains(key) {
        return Done(())
      }
      walk.seen.set(key, ())
      Names(walk.spec.bundle.path.join(rel), listing => {
        match listing {
          Missing => Done(())
          Failed(reason) => {
            walk.problems.push("\{walk.label(rel)}: cannot read (\{reason})")
            Done(())
          }
          Entries(names) => {
            let sorted : Array[String] = names
              .iter()
              .filter(name => !is_skipped_folder(name))
              .collect()
            sorted.sort_by(compare_names)
            walk_kb_entry(walk, rel, sorted, 0)
          }
        }
      })
    }
  }
}

///|
fn walk_kb_entry(
  walk : KbWalk,
  rel : Array[String],
  names : Array[String],
  index : Int32,
) -> Inquiry[Unit] {
  if walk.stopped || index >= names.length() {
    return Done(())
  }
  let name = names[index]
  let child_rel = rel + [name]
  let path = walk.spec.bundle.path.join(child_rel)
  let next = () => walk_kb_entry(walk, rel, names, index + 1)
  Look(path, looked => {
    match looked {
      Folder =>
        if walk.skip_keys.contains(path.canonical_key()) {
          next()
        } else if rel.length() >= kb_walk_depth_limit {
          if !walk.depth_reported {
            walk.depth_reported = true
            walk.problems.push(
              "\{walk.spec.bundle.name.to_string()}: stopped at folder depth \{kb_walk_depth_limit}",
            )
          }
          next()
        } else {
          RealPath(path, answer => walk_kb_folder(walk, child_rel, answer)).then(_ => {
              next()
            },
          )
        }
      File =>
        if !@okf.is_markdown_name(name) {
          next()
        } else if walk.found.length() >= max_kb_files_per_bundle {
          walk.stopped = true
          walk.problems.push(
            "\{walk.spec.bundle.name.to_string()}: stopped after \{max_kb_files_per_bundle} Markdown files",
          )
          Done(())
        } else {
          walk.found.push({ path, rel: child_rel.join("/"), })
          next()
        }
      Missing => next()
      TimedOut => {
        walk.problems.push("\{walk.label(child_rel)}: cannot read (timed out)")
        next()
      }
      Failed(reason) => {
        walk.problems.push("\{walk.label(child_rel)}: cannot read (\{reason})")
        next()
      }
    }
  })
}

///|
fn resolve_kb_files(walk : KbWalk) -> Inquiry[Array[KbFileToRead]] {
  let resolved : Array[KbFileToRead] = []
  let seen_files : Map[String, Unit] = Map([])
  fn step(index : Int32) -> Inquiry[Array[KbFileToRead]] {
    if index >= walk.found.length() {
      return Done(resolved)
    }
    let item = walk.found[index]
    RealPath(item.path, answer => {
      match answer {
        Resolved(real) =>
          if !walk.spec.containment_root.contains(real) {
            walk.problems.push(
              "\{walk.spec.bundle.name.to_string()}/\{item.rel}: skipped (outside the bundle container)",
            )
          } else {
            let key = real.canonical_key()
            if !seen_files.contains(key) {
              seen_files.set(key, ())
              resolved.push({ real, rel: item.rel, })
            }
          }
        Missing => ()
        TimedOut =>
          walk.problems.push(
            "\{walk.spec.bundle.name.to_string()}/\{item.rel}: cannot read (timed out)",
          )
        Failed(reason) =>
          walk.problems.push(
            "\{walk.spec.bundle.name.to_string()}/\{item.rel}: cannot read (\{reason})",
          )
      }
      step(index + 1)
    })
  }
  step(0)
}

///|
fn read_kb_files(
  bundle_name : String,
  prefix : String,
  files : Array[KbFileToRead],
  index : Int32,
  entries : Array[@okf.FileEntry],
  loaded_files : Array[(String, FolderPath, String)],
  problems : Array[String],
) -> Inquiry[Unit] {
  if index >= files.length() {
    return Done(())
  }
  let file = files[index]
  ReadFileUpTo(file.real, kb_read_limit(), answer => {
    match answer {
      Found(text) => {
        let store_path : @okf.StorePath? = Some(
          @okf.StorePath("\{prefix}/\{file.rel}"),
        ) catch {
          _ => None
        }
        match store_path {
          Some(path) => {
            entries.push({ path, content: @okf.FileContent::Text(text), })
            loaded_files.push(("/\{file.rel}", file.real, text))
          }
          None =>
            problems.push(
              "\{bundle_name}/\{file.rel}: skipped (unsupported store path)",
            )
        }
      }
      TooLarge =>
        problems.push(
          "\{bundle_name}/\{file.rel}: skipped (larger than \{max_kb_file_bytes} bytes)",
        )
      Missing => ()
      TimedOut =>
        problems.push("\{bundle_name}/\{file.rel}: cannot read (timed out)")
      Failed(reason) =>
        problems.push("\{bundle_name}/\{file.rel}: cannot read (\{reason})")
    }
    read_kb_files(
      bundle_name,
      prefix,
      files,
      index + 1,
      entries,
      loaded_files,
      problems,
    )
  })
}

///|
fn kb_mounts(sources : DomainWorkspaceSources) -> Array[DomainResolvedMount] {
  let out : Array[DomainResolvedMount] = []
  for src in sources.sources {
    match src {
      Mounted(Resolved(m)) if m.role is KnowledgeBase && m.status is Available =>
        out.push(m)
      _ => ()
    }
  }
  out
}

///|
fn kb_bundles_of(sources : DomainWorkspaceSources) -> Array[DomainBundleSource] {
  let out : Array[DomainBundleSource] = []
  for src in sources.sources {
    match src {
      Bundle(b) => out.push(b)
      _ => ()
    }
  }
  out
}

///|
fn kb_bundle_label(idx : Int32) -> @okf.BundleLabel {
  @okf.BundleLabel("bundle-\{idx}") catch {
    _ => abort("synthetic bundle label is valid")
  }
}

///|
fn kb_bundle_root_dir(idx : Int32) -> @okf.StoreDir {
  @okf.StoreDir("bundle-\{idx}") catch {
    _ => abort("synthetic bundle store dir is valid")
  }
}

///|
fn sanitize_kb_store_segment(raw : String) -> String {
  let buf = StringBuilder()
  for ch in raw {
    if (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') ||
      ch == '-' ||
      ch == '_' {
      buf.write_char(ch)
    } else {
      buf.write_char('-')
    }
  }
  let out = buf.to_string()
  if out.is_empty() {
    "mount"
  } else {
    out
  }
}

///|
/// Builds a container-scoped OKF `StoreDir` preserving each bundle's relative
/// location inside its container (`ws/<rel>` or `mount-<id>/<rel>`), so
/// relative cross-bundle links between sibling bundles (e.g. `../shared/index.md`)
/// resolve cleanly in `@okf.Graph::build` while keeping distinct mounts isolated.
fn kb_bundle_store_root(
  bundle : DomainBundleSource,
  fallback_index : Int32,
) -> (String, @okf.StoreDir) {
  let container_prefix = match bundle.container {
    Workspace => "ws"
    Mount(mount_id) =>
      "mount-\{sanitize_kb_store_segment(mount_id.to_string())}"
  }
  let candidate = match bundle.location {
    Root => container_prefix
    Subpath(tree_path) => "\{container_prefix}/\{tree_path.to_string()}"
  }
  let parsed : @okf.StoreDir? = Some(@okf.StoreDir(candidate)) catch {
    _ => None
  }
  match parsed {
    Some(dir) => (candidate, dir)
    None => ("bundle-\{fallback_index}", kb_bundle_root_dir(fallback_index))
  }
}

///|
fn kb_doc_sort_key(doc : @okf.Document) -> (Int32, String, Int32, String) {
  let p = doc.path()
  let path_str = p.to_string()
  match doc.kind() {
    RootIndex => (0, "", 0, path_str)
    Log if p.depth() == 0 => (2, "", 0, path_str)
    SubIndex => {
      let dir = p.directory().join("/")
      (1, dir, 0, path_str)
    }
    _ => {
      let dir = p.directory().join("/")
      (1, dir, 1, path_str)
    }
  }
}

///|
fn compare_kb_docs(a : @okf.Document, b : @okf.Document) -> Int32 {
  let ka = kb_doc_sort_key(a)
  let kb = kb_doc_sort_key(b)
  if ka.0 != kb.0 {
    return ka.0.compare(kb.0)
  }
  let dir_cmp = ka.1.lexical_compare(kb.1)
  if dir_cmp != 0 {
    return dir_cmp
  }
  if ka.2 != kb.2 {
    return ka.2.compare(kb.2)
  }
  ka.3.lexical_compare(kb.3)
}

///|
priv struct LoadedKbBundle {
  source : DomainBundleSource
  label : @okf.BundleLabel
  store_prefix : String
  store_root : @okf.StoreDir
  bundle : @okf.Bundle?
  files : ReadOnlyArray[(String, FolderPath, String)]
}

///|
fn load_kb_bundles(
  bundles : Array[DomainBundleSource],
  real_root : FolderPath?,
  mount_roots : Map[@app.SourceId, FolderPath],
  all_roots : ReadOnlyArray[FolderPath],
  index : Int32,
  loaded : Array[LoadedKbBundle],
  problems : Array[String],
) -> Inquiry[Unit] {
  if index >= bundles.length() {
    return Done(())
  }
  let b = bundles[index]
  let label = kb_bundle_label(index)
  let (store_prefix, store_root) = kb_bundle_store_root(b, index)
  if !(b.status is Available) {
    loaded.push({
      source: b,
      label,
      store_prefix,
      store_root,
      bundle: None,
      files: [],
    })
    return load_kb_bundles(
      bundles,
      real_root,
      mount_roots,
      all_roots,
      index + 1,
      loaded,
      problems,
    )
  }
  let containment : FolderPath? = match b.container {
    Workspace =>
      match real_root {
        Some(r) => Some(r)
        None => {
          problems.push(
            "\{b.name.to_string()}: skipped because workspace root canonical path could not be verified.",
          )
          None
        }
      }
    Mount(mount_id) =>
      match mount_roots.get(mount_id) {
        Some(r) => Some(r)
        None => {
          problems.push(
            "\{b.name.to_string()}: skipped because mount containment root is unavailable.",
          )
          None
        }
      }
  }
  match containment {
    None => {
      loaded.push({
        source: b,
        label,
        store_prefix,
        store_root,
        bundle: None,
        files: [],
      })
      load_kb_bundles(
        bundles,
        real_root,
        mount_roots,
        all_roots,
        index + 1,
        loaded,
        problems,
      )
    }
    Some(containment_root) => {
      let spec : KbBundleSpec = { bundle: b, containment_root, }
      walk_kb_markdown_files(spec, all_roots, problems).then(files => {
        let entries : Array[@okf.FileEntry] = []
        let loaded_files : Array[(String, FolderPath, String)] = []
        read_kb_files(
          b.name.to_string(),
          store_prefix,
          files,
          0,
          entries,
          loaded_files,
          problems,
        ).then(_ => {
          let set = @okf.DocumentSet(entries)
          let okf_bundle = @okf.load_bundle(set, root=store_root, label~)
          loaded.push({
            source: b,
            label,
            store_prefix,
            store_root,
            bundle: Some(okf_bundle),
            files: ReadOnlyArray::from_array(loaded_files),
          })
          load_kb_bundles(
            bundles,
            real_root,
            mount_roots,
            all_roots,
            index + 1,
            loaded,
            problems,
          )
        })
      })
    }
  }
}

///|
fn kb_doc_id(
  bundle_id : @app.SourceId,
  bundle_path : @okf.BundlePath,
) -> String {
  "\{bundle_id.to_string()}:\{bundle_path.to_string()}"
}

///|
fn project_workspace_knowledge(
  workspace_id : @app.WorkspaceId,
  loaded : Array[LoadedKbBundle],
  types : @types.TypeIndex,
  problems : Array[String],
) -> @app.WorkspaceKnowledge {
  let okf_bundles : Array[@okf.Bundle] = []
  let source_by_label : Map[@okf.BundleLabel, DomainBundleSource] = Map([])
  for item in loaded {
    if item.bundle is Some(b) {
      okf_bundles.push(b)
      source_by_label[item.label] = item.source
    }
  }
  let knowledge = @okf.Knowledge(okf_bundles)
  let graph = @okf.Graph::build(knowledge)
  // Build DocKey -> wire identity metadata map for resolving links and backlinks.
  let doc_meta : Map[@okf.DocKey, (String, String, String, String)] = Map([])
  for item in loaded {
    if item.bundle is Some(b) {
      for doc in b.documents() {
        let key : @okf.DocKey = { bundle: item.label, path: doc.path(), }
        let id = kb_doc_id(item.source.id, doc.path())
        doc_meta[key] = (
          id,
          doc.display_title(),
          doc.path().to_string(),
          item.source.name.to_string(),
        )
      }
    }
  }

  let wire_bundles : Array[@app.WireKnowledgeBundle] = []
  let wire_docs : Array[@app.WireKnowledgeDocument] = []
  for item in loaded {
    match item.bundle {
      None =>
        wire_bundles.push({
          source: item.source.to_wire(),
          title: item.source.name.to_string(),
          description: "",
          document_count: 0,
        })
      Some(b) => {
        let docs = b.documents().iter().collect()
        docs.sort_by(compare_kb_docs)
        let bundle_title = b.title().unwrap_or(item.source.name.to_string())
        let bundle_desc = b.description().unwrap_or("")
        wire_bundles.push({
          source: item.source.to_wire(),
          title: bundle_title,
          description: bundle_desc,
          document_count: docs.length(),
        })
        for doc in docs {
          let key : @okf.DocKey = { bundle: item.label, path: doc.path(), }
          let id = kb_doc_id(item.source.id, doc.path())
          let meta = doc.metadata()
          let outgoing : Array[@app.WireKnowledgeLink] = []
          let seen_out : Map[String, Unit] = Map([])
          for edge in graph.outbound(key) {
            match edge.target {
              Doc(target_key) =>
                if target_key != key {
                  match doc_meta.get(target_key) {
                    Some((target_id, target_title, _, _)) => {
                      let dedup_key = "ok:\{target_id}|\{edge.link.destination}"
                      if !seen_out.contains(dedup_key) {
                        seen_out.set(dedup_key, ())
                        let label = if edge.link.text.trim().is_empty() {
                          target_title
                        } else {
                          edge.link.text
                        }
                        outgoing.push({
                          label,
                          destination: edge.link.destination,
                          target_doc_id: Some(target_id),
                          target_title: Some(target_title),
                          broken: false,
                        })
                      }
                    }
                    None => ()
                  }
                }
              Broken(_) => {
                let dedup_key = "broken:\{edge.link.destination}"
                if !seen_out.contains(dedup_key) {
                  seen_out.set(dedup_key, ())
                  let label = if edge.link.text.trim().is_empty() {
                    edge.link.destination
                  } else {
                    edge.link.text
                  }
                  outgoing.push({
                    label,
                    destination: edge.link.destination,
                    target_doc_id: None,
                    target_title: None,
                    broken: true,
                  })
                }
              }
              File(_) | Uri(_) | Fragment(_) => ()
            }
          }
          let incoming : Array[@app.WireKnowledgeBacklink] = []
          let seen_in : Map[String, Unit] = Map([])
          for edge in graph.backlinks(key) {
            if edge.from != key {
              match doc_meta.get(edge.from) {
                Some((src_id, src_title, src_path, src_bundle_name)) =>
                  if !seen_in.contains(src_id) {
                    seen_in.set(src_id, ())
                    incoming.push({
                      source_doc_id: src_id,
                      source_title: src_title,
                      source_path: src_path,
                      source_bundle_name: src_bundle_name,
                      label: edge.link.text,
                    })
                  }
                None => ()
              }
            }
          }
          let headings : Array[@app.WireKnowledgeHeading] = doc
            .outline()
            .iter()
            .map(h => @app.WireKnowledgeHeading::{
              level: h.level.to_int(),
              text: h.text,
              slug: h.slug,
              line: h.line,
            })
            .collect()
          let declared = doc
            .concept_type()
            .bind(written => types.resolve(written.to_string()))
          wire_docs.push({
            id,
            bundle_id: item.source.id,
            bundle_name: item.source.name,
            bundle_path: doc.path().to_string(),
            title: doc.display_title(),
            summary: meta.description().unwrap_or(""),
            kind: kb_doc_kind_wire(doc.kind()),
            concept_type: doc.concept_type().map(ct => ct.to_string()),
            declared_type: declared.map(t => @app.DeclaredType::{
              iri: t.iri(),
              label: t.label(),
            }),
            builtin_type: declared.bind(t => builtin_type_label(t.ancestor())),
            status: meta.effective_status().map(st => st.to_string()),
            trust_tier: kb_trust_tier_wire(meta.trust_tier()),
            tags: ReadOnlyArray::from_array(meta.tags()),
            stale_after: meta.stale_after(),
            body_lines: kb_split_lines(doc.body()),
            source_lines: kb_split_lines(doc.text()),
            headings: ReadOnlyArray::from_array(headings),
            outgoing_links: ReadOnlyArray::from_array(outgoing),
            incoming_links: ReadOnlyArray::from_array(incoming),
          })
        }
      }
    }
  }
  {
    workspace: workspace_id,
    bundles: ReadOnlyArray::from_array(wire_bundles),
    documents: ReadOnlyArray::from_array(wire_docs),
    problems: ReadOnlyArray::from_array(problems),
  }
}

///|
/// Pure `Inquiry` loading all available knowledge bundles (in-tree and mounted)
/// for a workspace into OKF bundles, computing document outlines and resolved
/// outgoing/incoming link neighborhoods. `types` has the declared types of the
/// workspace when the caller already read them.
pub fn inspect_workspace_knowledge(
  workspace_id : @app.WorkspaceId,
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  types? : @types.TypeIndex,
) -> Inquiry[@app.WorkspaceKnowledge] {
  let declared = match types {
    Some(types) => Done(types)
    None => load_declared_types(workspace_root, sources)
  }
  declared.then(types => {
    inspect_knowledge_with_types(workspace_id, workspace_root, sources, types)
  })
}

///|
fn inspect_knowledge_with_types(
  workspace_id : @app.WorkspaceId,
  workspace_root : FolderPath,
  sources : DomainWorkspaceSources,
  types : @types.TypeIndex,
) -> Inquiry[@app.WorkspaceKnowledge] {
  RealPath(workspace_root, root_ans => {
    let problems : Array[String] = []
    let real_root_opt : FolderPath? = match root_ans {
      Resolved(real_root) => Some(real_root)
      Missing => {
        problems.push(
          "Workspace root missing while verifying knowledge bundle confinement.",
        )
        None
      }
      TimedOut => {
        problems.push(
          "Timed out resolving workspace root for knowledge bundle confinement.",
        )
        None
      }
      Failed(reason) => {
        problems.push(
          "Failed resolving workspace root for knowledge bundle confinement: \{reason}",
        )
        None
      }
    }
    let mount_roots : Map[@app.SourceId, FolderPath] = Map([])
    let bundles = kb_bundles_of(sources)
    let all_roots = ReadOnlyArray::from_array(
      bundles.iter().map(b => b.path).collect(),
    )
    resolve_mount_roots(kb_mounts(sources), 0, mount_roots, problems).then(_ => {
      let loaded : Array[LoadedKbBundle] = []
      load_kb_bundles(
        bundles, real_root_opt, mount_roots, all_roots, 0, loaded, problems,
      ).map(_ => {
        project_workspace_knowledge(workspace_id, loaded, types, problems)
      })
    })
  })
}
