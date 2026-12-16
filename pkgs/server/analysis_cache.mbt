// Two-layer in-memory worker analysis cache with open-once handle FileStamp,
// Git-style `hashed_at` racy-clean invalidation, incremental `Bundle::update`,
// and Wasm-extension Layer 2 bypass (CACHE-1, CACHE-2, INC-1, P1-2, P2-5, P2-8).

///|
/// Default maximum number of workspaces kept in one worker's LRU cache.
let default_max_cached_workspaces : Int32 = 4

///|
/// Default maximum number of per-document `ResourceView` entries kept in one
/// worker's LRU cache.
let default_max_cached_views : Int32 = 4_096

///|
/// Deterministic counters and phase timings recorded by `AnalysisCache` for
/// work-count tests (Task 5.4) and `bench:server` (Task 7.2).
priv struct AnalysisCacheStats {
  mut rule_plan_loads : Int32
  mut docs_reparsed : Int32
  mut views_built : Int32
  mut views_reused : Int32
  mut intent_computations : Int32
  mut scorecard_computations : Int32
  mut source_compositions : Int32
  mut product_bundle_loads : Int32
  mut stat_walk_ms : Int64
  mut rule_plan_ms : Int64
  mut bundle_parse_ms : Int64
  mut views_ms : Int64
  mut score_ms : Int64
}

///|
fn AnalysisCacheStats::zero() -> AnalysisCacheStats {
  {
    rule_plan_loads: 0,
    docs_reparsed: 0,
    views_built: 0,
    views_reused: 0,
    intent_computations: 0,
    scorecard_computations: 0,
    source_compositions: 0,
    product_bundle_loads: 0,
    stat_walk_ms: 0L,
    rule_plan_ms: 0L,
    bundle_parse_ms: 0L,
    views_ms: 0L,
    score_ms: 0L,
  }
}

///|
/// Formats a compact one-line summary of cache work counts and phase timings
/// for worker shutdown diagnostics.
fn AnalysisCacheStats::summary(self : AnalysisCacheStats) -> String {
  "analysis_cache_summary rule_plan_loads=\{self.rule_plan_loads} docs_reparsed=\{self.docs_reparsed} views_built=\{self.views_built} intent_computations=\{self.intent_computations} scorecard_computations=\{self.scorecard_computations} source_compositions=\{self.source_compositions} product_bundle_loads=\{self.product_bundle_loads} stat_walk_ms=\{self.stat_walk_ms} rule_plan_ms=\{self.rule_plan_ms} bundle_parse_ms=\{self.bundle_parse_ms} views_ms=\{self.views_ms} score_ms=\{self.score_ms}"
}

///|
/// Cached file entry combining handle `FileStamp`, `fnv1a64` hash, `hashed_at`
/// clock instant, and decoded UTF-8 text.
priv struct CachedDocFile {
  hash : @core.CachedFileHash
  text : String
}

///|
priv struct CachedBundleSnapshot {
  uses_openspec_profile : Bool
  truncated : Bool
  doc_hashes : ReadOnlyArray[(String, String)]
  bundle : @okf.Bundle
  plan : @packs.RulePlan
  extra_problems : ReadOnlyArray[String]
  classifier_signature : String
}

///|
priv struct CachedWorkspaceState {
  key : @core.WorkspaceCacheKey
  last_generation : @core.WorkerGeneration
  lexicon_hash : String
  has_any_wasm_extension : Bool
  loaded : LoadedWorkspaceRulePlans
  bundles : Map[String, CachedBundleSnapshot]
  files : Map[String, CachedDocFile]
  mut intent_digest : String?
  mut intent : @app.WorkspaceIntent?
  mut scorecards_digest : String?
  mut scorecards : @core.WorkspaceScorecards?
  mut last_used_seq : Int64
}

///|
priv struct CachedViewEntry {
  text : @text.DocumentText
  view : @view.ResourceView
  mut last_used_seq : Int64
}

///|
/// Cached directory metadata (`mtime`/`ctime` stamp + child folders/symlinks)
/// used by `stamp_scope_for_sources` to skip `readdir` and per-file `stat`
/// calls on unchanged directories while preserving exact Git-style racy-clean
/// invalidation (`@core.needs_rehash`).
priv struct CachedDirEntry {
  stamp : @core.CachedFileHash
  subdirs : ReadOnlyArray[String]
  symlinks : ReadOnlyArray[String]
  has_index : Bool
  root_names : ReadOnlyArray[String]
}

///|
/// Cached composed workspace sources keyed by `(workspace_id, committed_only)`,
/// validated without a TTL against fresh config/mounts plus a fast direct `@fs`
/// discovery stamp with racy-clean `FileStamp` hashing of directories and
/// `index.md` files.
priv struct CachedSourcesEntry {
  real_root : @core.FolderPath
  mounts : ReadOnlyArray[@core.EvaluatedMount]
  problems : ReadOnlyArray[@app.SourceProblem]
  plan : @core.DiscoveryPlan
  fs_digest : String
  sources_digest : String
  dirs : Map[(String, Bool), CachedDirEntry]
  index_files : Map[String, CachedDocFile]
  composed : @core.DomainWorkspaceSources
  last_generation : @core.WorkerGeneration
  last_used_seq : Int64
}

///|
/// Cached loaded OKF product bundles + raw-byte fingerprints for one workspace,
/// validated without a TTL against `sources_digest`, committed KB settings,
/// open-once `FileStamp` hashes of every Markdown file in discovered KB bundles,
/// and the types that the RDF files of the workspace declare (`loaded.types`).
priv struct CachedProductsEntry {
  real_root : @core.FolderPath
  sources_digest : String
  kb_config_digest : String
  bundle_files_digest : String
  files : Map[String, @core.CachedFileHash]
  loaded : @core.LoadedWorkspaceProducts
  raw_fingerprints : Map[(@okf.BundleLabel, String), String]
  last_generation : @core.WorkerGeneration
  last_used_seq : Int64
}

///|
/// Bounded two-layer in-memory cache owned by a single worker process (or
/// in-process executor). Never writes files to disk.
priv struct AnalysisCache {
  intent_reads : SharedReads[@app.WorkspaceIntent]
  score_reads : SharedReads[@core.WorkspaceScorecards]
  max_workspaces : Int32
  max_views : Int32
  workspaces : Map[@app.WorkspaceId, CachedWorkspaceState]
  views : Map[@core.ViewCacheKey, CachedViewEntry]
  sources : Map[(@app.WorkspaceId, Bool), CachedSourcesEntry]
  products : Map[@app.WorkspaceId, CachedProductsEntry]
  /// The statements about classes of the RDF files of the workspaces that
  /// `products` has.
  class_files : Map[@app.WorkspaceId, @core.ClassFileCache]
  mut seq : Int64
  now : () -> @app.UnixMillis
  stats : AnalysisCacheStats
}

///|
fn AnalysisCache::AnalysisCache(
  max_workspaces~ : Int32 = default_max_cached_workspaces,
  max_views~ : Int32 = default_max_cached_views,
  now~ : () -> @app.UnixMillis = system_time,
) -> AnalysisCache {
  {
    intent_reads: SharedReads::new(),
    score_reads: SharedReads::new(),
    max_workspaces,
    max_views,
    workspaces: Map([]),
    views: Map([]),
    sources: Map([]),
    products: Map([]),
    class_files: Map([]),
    seq: 0L,
    now,
    stats: AnalysisCacheStats::zero(),
  }
}

///|
fn AnalysisCache::next_seq(self : AnalysisCache) -> Int64 {
  self.seq += 1L
  self.seq
}

///|
fn AnalysisCache::evict_workspaces_if_needed(self : AnalysisCache) -> Unit {
  while self.workspaces.length() > self.max_workspaces {
    let mut oldest_key : @app.WorkspaceId? = None
    let mut oldest_seq : Int64 = 9_223_372_036_854_775_807L
    for entry in self.workspaces {
      if entry.1.last_used_seq < oldest_seq {
        oldest_seq = entry.1.last_used_seq
        oldest_key = Some(entry.0)
      }
    }
    match oldest_key {
      Some(k) => self.workspaces.remove(k)
      None => break
    }
  }
}

///|
fn AnalysisCache::evict_views_if_needed(self : AnalysisCache) -> Unit {
  while self.views.length() > self.max_views {
    let mut oldest_key : @core.ViewCacheKey? = None
    let mut oldest_seq : Int64 = 9_223_372_036_854_775_807L
    for entry in self.views {
      if entry.1.last_used_seq < oldest_seq {
        oldest_seq = entry.1.last_used_seq
        oldest_key = Some(entry.0)
      }
    }
    match oldest_key {
      Some(k) => self.views.remove(k)
      None => break
    }
  }
}

///|
fn AnalysisCache::evict_sources_if_needed(self : AnalysisCache) -> Unit {
  let limit = self.max_workspaces * 2
  while self.sources.length() > limit {
    let mut oldest_key : (@app.WorkspaceId, Bool)? = None
    let mut oldest_seq : Int64 = 9_223_372_036_854_775_807L
    for entry in self.sources {
      if entry.1.last_used_seq < oldest_seq {
        oldest_seq = entry.1.last_used_seq
        oldest_key = Some(entry.0)
      }
    }
    match oldest_key {
      Some(k) => self.sources.remove(k)
      None => break
    }
  }
}

///|
fn AnalysisCache::evict_products_if_needed(self : AnalysisCache) -> Unit {
  while self.products.length() > self.max_workspaces {
    let mut oldest_key : @app.WorkspaceId? = None
    let mut oldest_seq : Int64 = 9_223_372_036_854_775_807L
    for entry in self.products {
      if entry.1.last_used_seq < oldest_seq {
        oldest_seq = entry.1.last_used_seq
        oldest_key = Some(entry.0)
      }
    }
    match oldest_key {
      Some(k) => {
        self.products.remove(k)
        self.class_files.remove(k)
      }
      None => break
    }
  }
}

///|
priv enum HandleReadOutcome {
  ReadBytes(Bytes)
  ReadTooLarge
  ReadFailed
}

///|
/// Reads a file from an already-open handle up to `limit` bytes, distinguishing
/// size-limit exceeded (`ReadTooLarge`) from I/O read failures (`ReadFailed`).
async fn read_handle_limited(
  file : @fs.File,
  limit : Int64,
) -> HandleReadOutcome noraise {
  let limit_int = limit.to_int()
  let buf = Buffer()
  let chunk = FixedArray::make(16_384, b'\x00')
  let mut total = 0
  for ;; {
    let n = file.read(chunk) catch { _ => return ReadFailed }
    if n <= 0 {
      break
    }
    total += n
    if total > limit_int {
      return ReadTooLarge
    }
    for i in 0..<n {
      buf.write_byte(chunk[i])
    }
  }
  ReadBytes(buf.to_bytes())
}

///|
/// Opens one Markdown file once under workspace containment, reads handle
/// `FileStamp(size, mtime, ctime)`, and re-reads/hashes bytes only when
/// `@core.needs_rehash` returns `true` (P1-2, P2-8).
async fn read_markdown_handle_cached(
  paths : CommentsPaths,
  listings : Listings,
  rel : String,
  cached : CachedDocFile?,
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> CachedDocFile? noraise {
  let ws_path = match (Some(@resource.WorkspacePath(rel)) catch { _ => None }) {
    Some(p) => p
    None => return None
  }
  match listings.spelling(ws_path) {
    LeavesRoot | NotSpelled => return None
    Spelled => ()
  }
  guard machine_path_of(paths.root, ws_path.to_text()) is Some(file_path) else {
    return None
  }
  let real = real_path(file_path) catch { _ => return None }
  guard paths.real_root.contains(real) else { return None }
  let file = @fs.open(real.to_string(), mode=ReadOnly) catch {
    _ => return None
  }
  defer file.close()
  guard file.kind() is Regular else { return None }
  let size = file.size() catch { _ => return None }
  guard size <= document_size_limit else { return None }
  let (mtime_sec, mtime_nsec) = file.mtime() catch { _ => return None }
  let (ctime_sec, ctime_nsec) = file.ctime() catch { _ => return None }
  let stamp = @core.FileStamp(
    size~,
    mtime_sec~,
    mtime_nsec~,
    ctime_sec~,
    ctime_nsec~,
  ) catch {
    _ => return None
  }
  let cached_hash = cached.map(c => c.hash)
  if !@core.needs_rehash(cached_hash, stamp, force_rehash~) {
    if cached is Some(entry) {
      return Some(entry)
    }
  }
  match read_handle_limited(file, document_size_limit) {
    ReadBytes(bytes) => {
      let content_hash = @core.raw_byte_fingerprint(bytes)
      let text = @utf8.decode_lossy(bytes[:])
      let hashed_at = now()
      Some({ hash: { stamp, content_hash, hashed_at, }, text, })
    }
    ReadTooLarge | ReadFailed => None
  }
}

///|
/// Walks one bundle subtree using open-once handle `FileStamp` caching,
/// preserving the exact traversal order of `walk_bundle_markdown_subtree`.
async fn walk_bundle_markdown_subtree_cached(
  paths : CommentsPaths,
  listings : Listings,
  root_dir : String,
  start_dir : String,
  start_depth : Int32,
  skip_dirs : ArrayView[String],
  max_files : Int32,
  prior_files : Map[String, CachedDocFile],
  next_files : Map[String, CachedDocFile],
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
  out_texts : Array[(String, String)],
  out_hashes : Array[(String, String)],
  seen : Map[String, Bool],
) -> Bool noraise {
  let mut truncated = false
  let stack : Array[(String, Int32)] = [(start_dir, start_depth)]
  while !stack.is_empty() {
    guard stack.pop() is Some((dir, depth)) else { break }
    if seen.contains(dir) {
      continue
    }
    if depth > 16 {
      truncated = true
      continue
    }
    if dir != root_dir && skip_dirs.contains(dir) {
      continue
    }
    seen[dir] = true
    match listings.names_of(dir) {
      Listed(names) => {
        let sorted = names.copy()
        sorted.sort_by((a, b) => a.lexical_compare(b))
        let subdirs : Array[(String, Int32)] = []
        for name in sorted {
          if should_skip_walk_dir(name) {
            continue
          }
          let child = if dir.is_empty() { name } else { "\{dir}/\{name}" }
          if name.has_suffix(".md") || @core.is_design_input(child) {
            if out_texts.length() >= max_files {
              truncated = true
              return true
            }
            match
              read_markdown_handle_cached(
                paths,
                listings,
                child,
                prior_files.get(child),
                force_rehash~,
                now,
              ) {
              Some(entry) => {
                next_files[child] = entry
                out_texts.push((child, entry.text))
                out_hashes.push((child, entry.hash.content_hash))
              }
              None => ()
            }
          } else if listings.names_of(child) is Listed(_) {
            if !seen.contains(child) &&
              !(child != root_dir && skip_dirs.contains(child)) {
              subdirs.push((child, depth + 1))
            }
          }
        }
        let mut idx = subdirs.length() - 1
        while idx >= 0 {
          stack.push(subdirs[idx])
          idx -= 1
        }
      }
      OutsideRoot | Unlisted => ()
    }
  }
  truncated
}

///|
/// Collects one bundle's Markdown files using open-once handle `FileStamp`
/// caching in the exact order of `read_bundle_markdown_files`.
async fn read_bundle_markdown_files_cached(
  paths : CommentsPaths,
  listings : Listings,
  root_dir : String,
  skip_dirs : ArrayView[String],
  prior_files : Map[String, CachedDocFile],
  next_files : Map[String, CachedDocFile],
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
  max_files~ : Int32 = default_max_bundle_markdown_files,
) -> (Array[(String, String)], Array[(String, String)], Bool) noraise {
  let out_texts : Array[(String, String)] = []
  let out_hashes : Array[(String, String)] = []
  let seen : Map[String, Bool] = Map([])
  let mut truncated = false
  if root_dir == "openspec" {
    if listings.names_of("openspec/changes") is Listed(change_names) {
      let sorted_changes = change_names.copy()
      sorted_changes.sort_by((a, b) => a.lexical_compare(b))
      for name in sorted_changes {
        if name == "archive" || should_skip_walk_dir(name) {
          continue
        }
        let child = "openspec/changes/\{name}"
        if listings.names_of(child) is Listed(_) {
          if walk_bundle_markdown_subtree_cached(
              paths,
              listings,
              root_dir,
              child,
              2,
              skip_dirs,
              max_files,
              prior_files,
              next_files,
              force_rehash~,
              now,
              out_texts,
              out_hashes,
              seen,
            ) {
            truncated = true
          }
        }
      }
    }
  }
  if walk_bundle_markdown_subtree_cached(
      paths,
      listings,
      root_dir,
      root_dir,
      0,
      skip_dirs,
      max_files,
      prior_files,
      next_files,
      force_rehash~,
      now,
      out_texts,
      out_hashes,
      seen,
    ) {
    truncated = true
  }
  (out_texts, out_hashes, truncated)
}

///|
/// Computes a content-exact `PolicySignature` and lexicon hash by reading and
/// hashing all committed project config files, `openspec/ears.yaml`, discovered
/// bundle roots and `index.md` files, and every referenced YAML pack / `.rego`
/// file (CACHE-1). Never relies on a TTL.
async fn compute_workspace_policy_signature(
  paths : CommentsPaths,
  listings : Listings,
  has_host~ : Bool,
) -> (@core.PolicySignature, String, Bool, Array[String]) noraise {
  let entries : Array[(String, String)] = []
  entries.push(("has_host", if has_host { "1" } else { "0" }))
  // 1. Committed project config files
  let found_cfg : Array[(String, String)] = []
  for rel in @core.committed_project_config_files {
    match resolve_candidate_path(paths.root, rel) {
      Some(target) =>
        match
          read_policy_file_checked(
            display_path=rel,
            target,
            paths.root,
            paths.real_root,
          ) {
          PolicyMissing => entries.push(("cfg:\{rel}", "missing"))
          PolicyRefused(reason) =>
            entries.push(("cfg:\{rel}", "refused:\{reason}"))
          PolicyText(content) => {
            found_cfg.push((rel, content))
            entries.push(
              ("cfg:\{rel}", @core.raw_byte_fingerprint(@utf8.encode(content))),
            )
          }
        }
      None => entries.push(("cfg:\{rel}", "invalid"))
    }
  }
  // 2. OpenSpec lexicon (`openspec/ears.yaml`)
  let lexicon_hash = match
    (Some(@resource.WorkspacePath("openspec/ears.yaml")) catch { _ => None }) {
    Some(wp) =>
      match read_document(paths, listings, wp) {
        DocumentOf(text, _) =>
          @core.raw_byte_fingerprint(@utf8.encode(text.as_str()))
        NotThere => "missing"
        Large => "large"
        Outside => "outside"
        Unreadable(reason) => "unreadable:\{reason}"
      }
    None => "invalid"
  }
  entries.push(("lexicon", lexicon_hash))

  // 3. Discovered bundle roots
  let (has_openspec, okf_roots) = discover_workspace_bundles_for_scoring(
    listings,
  )
  entries.push(("has_openspec", if has_openspec { "1" } else { "0" }))
  for b_root in okf_roots {
    entries.push(("bundle_root", b_root))
  }

  // 4. Root packs referenced in committed config
  let parsed_cfg = @core.parse_committed_project_kb_settings(found_cfg[:])
  if parsed_cfg is Loaded(settings~, ..) {
    for src_ref in settings.uses {
      if src_ref is PackPath(path) {
        let h = hash_policy_candidate(path, paths.root, paths.real_root)
        entries.push(("root_pack:\{path}", h))
      }
      if src_ref is Builtin(Planning) {
        let is_file = is_planning_name_a_file(paths.root, paths.real_root)
        entries.push(("root_planning_name", is_file.to_string()))
      }
    }
    for decl in settings.extensions {
      entries.push(("ext_decl:\{decl.name.as_str()}", decl.file.as_str()))
    }
  }

  // 5. Each OKF bundle's `index.md` and referenced bundle packs
  for b_root in okf_roots {
    let index_rel = if b_root.is_empty() {
      "index.md"
    } else {
      "\{b_root}/index.md"
    }
    let idx_read = match
      (Some(@resource.WorkspacePath(index_rel)) catch { _ => None }) {
      Some(wp) => read_document(paths, listings, wp)
      None => Unreadable("invalid")
    }
    match idx_read {
      DocumentOf(text, _) => {
        entries.push(
          (
            "idx:\{index_rel}",
            @core.raw_byte_fingerprint(@utf8.encode(text.as_str())),
          ),
        )
        // Parse index frontmatter to find bundle-level packs & extensions
        if (Some(@okf.DocumentSet::of_texts([(index_rel, text.as_str())])) catch {
            _ => None
          })
          is Some(set) {
          let label_text = if b_root.is_empty() { "." } else { b_root }
          if (Some(@okf.BundleLabel(label_text)) catch { _ => None })
            is Some(label) {
            let store_dir = if b_root.is_empty() {
              @okf.StoreDir::root()
            } else {
              @okf.StoreDir(b_root) catch {
                _ => @okf.StoreDir::root()
              }
            }
            let plain = @okf.load_bundle(set, root=store_dir, label~)
            let (own, _) = @packs.KbSettings::of_bundle(plain)
            let bf = if b_root.is_empty() {
              Some(paths.root)
            } else {
              resolve_candidate_path(paths.root, b_root)
            }
            let rbr = match bf {
              Some(folder) => Some(real_path(folder)) catch { _ => None }
              None => None
            }
            for src_ref in own.uses {
              if src_ref is PackPath(p) {
                let h = match (bf, rbr) {
                  (Some(folder), Some(real_b)) =>
                    hash_policy_candidate(p, folder, real_b)
                  _ => "unresolved"
                }
                entries.push(("bpack:\{b_root}:\{p}", h))
              }
              if src_ref is Builtin(Planning) &&
                (bf, rbr) is (Some(folder), Some(real_b)) {
                let is_file = is_planning_name_a_file(folder, real_b)
                entries.push(("planning_name:\{b_root}", is_file.to_string()))
              }
            }
          }
        }
      }
      NotThere => entries.push(("idx:\{index_rel}", "missing"))
      Large => entries.push(("idx:\{index_rel}", "large"))
      Outside => entries.push(("idx:\{index_rel}", "outside"))
      Unreadable(reason) =>
        entries.push(("idx:\{index_rel}", "unreadable:\{reason}"))
    }
  }
  (
    @core.PolicySignature::from_entries(entries[:]),
    lexicon_hash,
    has_openspec,
    okf_roots,
  )
}

///|
async fn hash_policy_candidate(
  display_path : String,
  base_root : @core.FolderPath,
  real_base_root : @core.FolderPath,
) -> String noraise {
  match resolve_candidate_path(base_root, display_path) {
    None => "invalid"
    Some(target) =>
      match
        read_policy_file_checked(
          display_path~,
          target,
          base_root,
          real_base_root,
        ) {
        PolicyMissing => "missing"
        PolicyRefused(reason) => "refused:\{reason}"
        PolicyText(content) => @core.raw_byte_fingerprint(@utf8.encode(content))
      }
  }
}

///|
/// Loads or refreshes `LoadedWorkspaceRulePlans` using Layer 1 policy hashing,
/// open-once handle `FileStamp` validation, and incremental `Bundle::update`.
/// Always bypasses Layer 1 cache if `on_policy_file_read` is set (white-box
/// test hooks) or if any bundle uses a WebAssembly extension.
async fn AnalysisCache::load_or_refresh_workspace(
  self : AnalysisCache,
  workspace_id~ : @app.WorkspaceId,
  paths : CommentsPaths,
  listings : Listings,
  limits~ : @packs.RegoClassifierLimits,
  extensions~ : ServerExtensions,
  generation~ : @core.WorkerGeneration = @core.WorkerGeneration::zero(),
  force_rehash~ : Bool,
  on_policy_file_read? : (String) -> Unit,
  max_bundle_files~ : Int32 = default_max_bundle_markdown_files,
) -> (LoadedWorkspaceRulePlans, CachedWorkspaceState?) noraise {
  let empty_dict = @core.DictionaryProfile(findings=[], audited_paths=[])
  // White-box policy read hooks explicitly count raw policy reads; bypass cache.
  if on_policy_file_read is Some(_) {
    self.stats.rule_plan_loads += 1
    let loaded = load_workspace_rule_plans(
      paths,
      listings,
      dictionary=empty_dict,
      limits~,
      on_policy_file_read?,
      max_bundle_files~,
      extensions~,
    )
    return (loaded, None)
  }

  let t_walk_start = (self.now)().to_int64()
  let (policy_signature, lexicon_hash, has_openspec, okf_roots) = compute_workspace_policy_signature(
    paths,
    listings,
    has_host=extensions.host is Some(_),
  )
  let max_files_typed = @core.MaxBundleFiles(max_bundle_files) catch {
    _ =>
      @core.MaxBundleFiles(default_max_bundle_markdown_files) catch {
        _ => abort("default max_bundle_files >= 1")
      }
  }
  let key : @core.WorkspaceCacheKey = {
    workspace_id,
    real_root: paths.real_root,
    project_extensions: extensions.permit,
    classifier_limits_digest: @core.classifier_limits_key(limits),
    max_bundle_files: max_files_typed,
    policy_signature,
  }
  let all_skip : Array[String] = okf_roots.copy()
  if has_openspec {
    all_skip.push("openspec")
  }

  // Check Layer 1 cache hit (and ensure no bundle uses a Wasm extension).
  match self.workspaces.get(workspace_id) {
    Some(ws) if ws.key == key && !ws.has_any_wasm_extension => {
      ws.last_used_seq = self.next_seq()
      let effective_force_rehash = force_rehash ||
        ws.last_generation != generation
      let next_files : Map[String, CachedDocFile] = Map([])
      let next_bundles_map : Map[String, CachedBundleSnapshot] = Map([])
      let next_scoring_bundles : Array[@core.ScoringBundleInput] = []
      let openspec = @openspec.OpenSpecProfile(lexicon?=ws.loaded.lexicon)
      let mut any_bundle_changed = false
      let mut any_truncation_changed = false

      for prior_b in ws.loaded.bundles {
        guard ws.bundles.get(prior_b.root_rel) is Some(snap) else { continue }
        let (texts, hashes, truncated) = read_bundle_markdown_files_cached(
          paths,
          listings,
          prior_b.root_rel,
          all_skip[:],
          ws.files,
          next_files,
          force_rehash=effective_force_rehash,
          self.now,
          max_files=max_bundle_files,
        )
        if truncated != snap.truncated {
          any_truncation_changed = true
          break
        }
        let next_hashes_ro = ReadOnlyArray::from_array(hashes)
        let bundle_changed = next_hashes_ro != snap.doc_hashes
        let next_bundle = if !bundle_changed {
          snap.bundle
        } else {
          any_bundle_changed = true
          let t_parse = (self.now)().to_int64()
          let updated = match
            (Some(@okf.DocumentSet::of_texts(texts[:])) catch { _ => None }) {
            Some(set) => {
              let profiles : Array[&@knowledge.Profile] = if snap.uses_openspec_profile {
                [openspec as &@knowledge.Profile]
              } else {
                []
              }
              @knowledge.update_bundle(snap.bundle, set, profiles=profiles[:], on_parse=_ => {
                self.stats.docs_reparsed += 1
              })
            }
            None => snap.bundle
          }
          self.stats.bundle_parse_ms += (self.now)().to_int64() - t_parse
          updated
        }
        next_bundles_map[prior_b.root_rel] = {
          ..snap,
          truncated,
          doc_hashes: next_hashes_ro,
          bundle: next_bundle,
        }
        next_scoring_bundles.push(
          @core.ScoringBundleInput(
            root_rel=prior_b.root_rel,
            designs?=prior_b.designs.map(_ => {
              @core.DesignSelection(texts.iter())
            }),
            bundle=next_bundle,
            plan=snap.plan,
            extra_problems=snap.extra_problems[:],
          ),
        )
      }
      self.stats.stat_walk_ms += (self.now)().to_int64() - t_walk_start
      if !any_truncation_changed {
        // The input snapshot is immutable. Concurrent readers of the same
        // generation must see each other's completed projections even when
        // one reader is still checking dictionary and mount dependencies.
        if !any_bundle_changed && ws.last_generation == generation {
          return (ws.loaded, Some(ws))
        }
        let refreshed_loaded : LoadedWorkspaceRulePlans = {
          ..ws.loaded,
          bundles: next_scoring_bundles,
        }
        let next_ws : CachedWorkspaceState = {
          ..ws,
          last_generation: generation,
          loaded: refreshed_loaded,
          bundles: next_bundles_map,
          files: next_files,
          intent_digest: if any_bundle_changed {
            None
          } else {
            ws.intent_digest
          },
          intent: if any_bundle_changed {
            None
          } else {
            ws.intent
          },
          scorecards_digest: if any_bundle_changed {
            None
          } else {
            ws.scorecards_digest
          },
          scorecards: if any_bundle_changed {
            None
          } else {
            ws.scorecards
          },
        }
        self.workspaces[workspace_id] = next_ws
        return (refreshed_loaded, Some(next_ws))
      }
    }
    _ => ()
  }

  // Layer 1 miss (or Wasm extension active): compile rule plans fresh.
  let t_rp = (self.now)().to_int64()
  self.stats.rule_plan_loads += 1
  let loaded_initial = load_workspace_rule_plans(
    paths,
    listings,
    dictionary=empty_dict,
    limits~,
    max_bundle_files~,
    extensions~,
  )
  self.stats.rule_plan_ms += (self.now)().to_int64() - t_rp

  // Seed file stamps & hashes for every bundle document and align each cached
  // bundle with the exact texts read alongside those stamps (avoiding TOCTOU
  // drift if a file changed between rule-plan load and stamp capture).
  let files : Map[String, CachedDocFile] = Map([])
  let bundles_map : Map[String, CachedBundleSnapshot] = Map([])
  let aligned_scoring_bundles : Array[@core.ScoringBundleInput] = []
  let openspec = @openspec.OpenSpecProfile(lexicon?=loaded_initial.lexicon)
  let mut has_any_wasm_extension = !loaded_initial.root_uses.is_empty() ||
    !loaded_initial.extensions.declarations.is_empty()
  let prior_files = match self.workspaces.get(workspace_id) {
    Some(prev) => prev.files
    None => Map([])
  }
  for b_in in loaded_initial.bundles {
    self.stats.docs_reparsed += b_in.bundle.documents().length()
    let b_uses = loaded_initial.bundle_uses.get(b_in.root_rel).unwrap_or([])
    let uses_wasm_extension = !b_uses.is_empty()
    if uses_wasm_extension {
      has_any_wasm_extension = true
    }
    let (texts, hashes, truncated) = read_bundle_markdown_files_cached(
      paths,
      listings,
      b_in.root_rel,
      all_skip[:],
      prior_files,
      files,
      force_rehash~,
      self.now,
      max_files=max_bundle_files,
    )
    let uses_openspec_profile = b_in.root_rel == "openspec" ||
      (match loaded_initial.bundle_rule_metas.get(b_in.root_rel) {
        Some(meta) =>
          meta.own_settings.uses.iter().any(u => u is Builtin(OpenSpec))
        None => false
      })
    // Reconcile the bundle against the exact handle-read `texts` via
    // `Bundle::update`: unchanged docs are reused in O(1), while any doc that
    // raced between `load_workspace_rule_plans` and handle-read is reparsed so
    // `snap.bundle` and `snap.doc_hashes` can never disagree.
    let aligned_bundle = match
      (Some(@okf.DocumentSet::of_texts(texts[:])) catch { _ => None }) {
      Some(set) => {
        let profiles : Array[&@knowledge.Profile] = if uses_openspec_profile {
          [openspec as &@knowledge.Profile]
        } else {
          []
        }
        @knowledge.update_bundle(b_in.bundle, set, profiles=profiles[:])
      }
      None => b_in.bundle
    }
    let classifier_signature = "\{policy_signature.as_str()}:\{b_in.root_rel}"
    bundles_map[b_in.root_rel] = {
      uses_openspec_profile,
      truncated,
      doc_hashes: ReadOnlyArray::from_array(hashes),
      bundle: aligned_bundle,
      plan: b_in.plan,
      extra_problems: b_in.extra_problems,
      classifier_signature,
    }
    aligned_scoring_bundles.push(
      @core.ScoringBundleInput(
        root_rel=b_in.root_rel,
        designs?=b_in.designs.map(_ => @core.DesignSelection(texts.iter())),
        bundle=aligned_bundle,
        plan=b_in.plan,
        extra_problems=b_in.extra_problems[:],
      ),
    )
  }
  self.stats.stat_walk_ms += (self.now)().to_int64() - t_walk_start

  let loaded : LoadedWorkspaceRulePlans = {
    ..loaded_initial,
    bundles: aligned_scoring_bundles,
  }
  let ws_state : CachedWorkspaceState = {
    key,
    last_generation: generation,
    lexicon_hash,
    has_any_wasm_extension,
    loaded,
    bundles: bundles_map,
    files,
    intent_digest: None,
    intent: None,
    scorecards_digest: None,
    scorecards: None,
    last_used_seq: self.next_seq(),
  }
  self.workspaces[workspace_id] = ws_state
  self.evict_workspaces_if_needed()
  (loaded, Some(ws_state))
}

///|
/// Builds or reuses Layer 2 per-document `ResourceView`s for all bundles in
/// `loaded`. Bypasses Layer 2 view cache for any bundle whose rule plan uses a
/// WebAssembly extension or when the workspace declares any Wasm extension.
/// Preserves PR #112's `view_build_lock` + `@async.pause()` when
/// `in_process_yield == true`.
async fn AnalysisCache::prebuild_views_cached(
  self : AnalysisCache,
  workspace : @app.WorkspaceId,
  loaded : LoadedWorkspaceRulePlans,
  ws_state : CachedWorkspaceState?,
  view_build_lock : @async.Mutex,
  in_process_yield~ : Bool,
) -> Map[String, (@text.DocumentText, @view.ResourceView)] noraise {
  let t_start = (self.now)().to_int64()
  if in_process_yield {
    view_build_lock.acquire()
  }
  defer (if in_process_yield { view_build_lock.release() })
  let out : Map[String, (@text.DocumentText, @view.ResourceView)] = Map([])
  let limits_digest = @core.classifier_limits_key(loaded.limits)
  let lexicon_hash = match ws_state {
    Some(ws) => ws.lexicon_hash
    None => ""
  }
  for b_in in loaded.bundles {
    let b_uses = loaded.bundle_uses.get(b_in.root_rel).unwrap_or([])
    let bypass_view_cache = !b_uses.is_empty() ||
      (match ws_state {
        Some(ws) => ws.has_any_wasm_extension
        None => true
      })
    let classifier_sig = match ws_state {
      Some(ws) =>
        match ws.bundles.get(b_in.root_rel) {
          Some(snap) => snap.classifier_signature
          None => b_in.root_rel
        }
      None => b_in.root_rel
    }
    for doc in b_in.bundle.documents() {
      let rel = doc.store_path().to_string()
      if out.contains(rel) {
        continue
      }
      let live_intent_id = @core.live_intent_id_for_path(
        workspace,
        rel,
        designs?=b_in.designs,
      )
      let live_intent_container = live_intent_id is Some(_)
      let doc_hash = match ws_state {
        Some(ws) =>
          match ws.files.get(rel) {
            Some(cf) => cf.hash.content_hash
            None => @core.raw_byte_fingerprint(@utf8.encode(doc.text()))
          }
        None => @core.raw_byte_fingerprint(@utf8.encode(doc.text()))
      }
      let view_key : @core.ViewCacheKey = {
        workspace_id: workspace,
        rel_path: rel,
        doc_hash,
        bundle_classifier_signature: classifier_sig,
        lexicon_hash,
        classifier_limits_digest: limits_digest,
        subject_key: "unbound:\{rel}",
        live_intent_container,
      }
      if !bypass_view_cache {
        if self.views.get(view_key) is Some(hit) {
          self.stats.views_reused += 1
          hit.last_used_seq = self.next_seq()
          out[rel] = (hit.text, hit.view)
          continue
        }
      }
      if in_process_yield {
        @async.pause()
      }
      self.stats.views_built += 1
      let text = @text.document_text(doc.text())
      let wp = @resource.WorkspacePath(rel) catch {
        _ =>
          @resource.WorkspacePath("document.md") catch {
            _ => abort("fallback workspace path is invalid")
          }
      }
      let subject = @view.Subject::Unbound(
        at=@resource.Location::InWorkspace(wp),
      )
      let caller_facts : Array[(@view.Fact, @view.FactOrigin)] = match
        live_intent_id {
        Some(id) =>
          match
            (Some(@scoring.ContainerRef(id=Show::to_string(id))) catch {
              _ => None
            }) {
            Some(container) => [@scoring.containment_fact(container)]
            None => []
          }
        None => []
      }
      let extra_cls = @core.extra_classifiers_from_plan(
        b_in.plan,
        bundle=b_in.bundle,
        doc~,
        limits=loaded.limits,
        include_openspec=@core.should_include_openspec_classifiers(
          rel,
          bundle=b_in.bundle,
        ),
      )
      let ctx = @core.ViewContext(
        subject~,
        classifiers=extra_cls[:],
        lexicon?=loaded.lexicon,
        caller_facts=caller_facts[:],
        limits=loaded.limits,
        classifier_mode=PlanOrdered,
      )
      let view = match
        (Some(@core.resource_view_of(text, ctx)) catch { _ => None }) {
        Some(built) => built.view
        None => {
          let empty_ol = @view.Outline::empty_for(text)
          @view.build_view(subject~, text~, outline=empty_ol) catch {
            _ => abort("empty fallback view failed")
          }
        }
      }
      out[rel] = (text, view)
      if !bypass_view_cache {
        self.views[view_key] = { text, view, last_used_seq: self.next_seq(), }
        self.evict_views_if_needed()
      }
    }
  }
  self.stats.views_ms += (self.now)().to_int64() - t_start
  out
}

///|
/// Computes a digest of all `openspec` bundle documents for Layer 2 intent
/// caching.
fn openspec_snapshot_digest(ws : CachedWorkspaceState) -> String {
  let entries : Array[(String, String)] = [
    ("policy", ws.key.policy_signature.as_str()),
  ]
  if ws.bundles.get("openspec") is Some(snap) {
    for pair in snap.doc_hashes {
      entries.push(pair)
    }
  }
  @core.PolicySignature::from_entries(entries[:]).as_str()
}

///|
/// Computes a digest of all in-workspace bundles, workflow config,
/// dictionary profile, and the sources of the list of problems that are not
/// in a bundle (`problem_sources_digest`) for Layer 2 scorecard caching.
fn scorecards_snapshot_digest(
  ws : CachedWorkspaceState,
  extras_digest : String,
  dict_digest : String,
  problems_digest : String,
) -> String {
  let entries : Array[(String, String)] = [
    ("policy", ws.key.policy_signature.as_str()),
    ("extras", extras_digest),
    ("dict", dict_digest),
    ("problems", problems_digest),
  ]
  for b_in in ws.loaded.bundles {
    if ws.bundles.get(b_in.root_rel) is Some(snap) {
      entries.push(
        ("b:\{b_in.root_rel}", if snap.truncated { "1" } else { "0" }),
      )
      for pair in snap.doc_hashes {
        entries.push(pair)
      }
    }
  }
  @core.PolicySignature::from_entries(entries[:]).as_str()
}

///|
priv enum FileStampOutcome {
  Missing
  NotRegular
  TooLarge(Int64)
  Unreadable
  Stamped(CachedDocFile)
}

///|
/// Opens one file on disk once, reads handle `FileStamp(size, mtime, ctime)`,
/// and re-reads/hashes its bytes only when `@core.needs_rehash` returns `true`.
async fn stamp_file_outcome(
  path : @core.FolderPath,
  max_bytes : Int64,
  cached : CachedDocFile?,
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> FileStampOutcome noraise {
  let file = @fs.open(path.to_string(), mode=ReadOnly) catch {
    err if is_missing(err) => return Missing
    _ => return Unreadable
  }
  defer file.close()
  guard file.kind() is Regular else { return NotRegular }
  let size = file.size() catch { _ => return Unreadable }
  if size > max_bytes {
    return TooLarge(size)
  }
  let (mtime_sec, mtime_nsec) = file.mtime() catch { _ => return Unreadable }
  let (ctime_sec, ctime_nsec) = file.ctime() catch { _ => return Unreadable }
  let stamp = @core.FileStamp(
    size~,
    mtime_sec~,
    mtime_nsec~,
    ctime_sec~,
    ctime_nsec~,
  ) catch {
    _ => return Unreadable
  }
  let cached_hash = cached.map(c => c.hash)
  if !@core.needs_rehash(cached_hash, stamp, force_rehash~) {
    if cached is Some(entry) {
      return Stamped(entry)
    }
  }
  match read_handle_limited(file, max_bytes) {
    ReadBytes(bytes) => {
      let content_hash = @core.raw_byte_fingerprint(bytes)
      let text = @utf8.decode_lossy(bytes[:])
      let hashed_at = now()
      Stamped({ hash: { stamp, content_hash, hashed_at, }, text, })
    }
    ReadTooLarge => TooLarge(size)
    ReadFailed => Unreadable
  }
}

///|
priv enum FileHashStampOutcome {
  HashMissing
  HashNotRegular
  HashTooLarge(Int64)
  HashUnreadable
  HashStamped(@core.CachedFileHash)
}

///|
/// Hash-only variant of `stamp_file_outcome` that avoids decoding or retaining
/// UTF-8 file text when callers only need the content fingerprint.
async fn stamp_file_hash_outcome(
  path : @core.FolderPath,
  max_bytes : Int64,
  cached : @core.CachedFileHash?,
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> FileHashStampOutcome noraise {
  let file = @fs.open(path.to_string(), mode=ReadOnly) catch {
    err if is_missing(err) => return HashMissing
    _ => return HashUnreadable
  }
  defer file.close()
  guard file.kind() is Regular else { return HashNotRegular }
  let size = file.size() catch { _ => return HashUnreadable }
  if size > max_bytes {
    return HashTooLarge(size)
  }
  let (mtime_sec, mtime_nsec) = file.mtime() catch {
    _ => return HashUnreadable
  }
  let (ctime_sec, ctime_nsec) = file.ctime() catch {
    _ => return HashUnreadable
  }
  let stamp = @core.FileStamp(
    size~,
    mtime_sec~,
    mtime_nsec~,
    ctime_sec~,
    ctime_nsec~,
  ) catch {
    _ => return HashUnreadable
  }
  if !@core.needs_rehash(cached, stamp, force_rehash~) {
    if cached is Some(entry) {
      return HashStamped(entry)
    }
  }
  match read_handle_limited(file, max_bytes) {
    ReadBytes(bytes) => {
      let content_hash = @core.raw_byte_fingerprint(bytes)
      let hashed_at = now()
      HashStamped({ stamp, content_hash, hashed_at, })
    }
    ReadTooLarge => HashTooLarge(size)
    ReadFailed => HashUnreadable
  }
}

///|
fn file_hash_stamp_token(outcome : FileHashStampOutcome) -> String {
  match outcome {
    HashMissing => "missing"
    HashNotRegular => "not-regular"
    HashTooLarge(sz) => "too-large:\{sz}"
    HashUnreadable => "unreadable"
    HashStamped(entry) => entry.content_hash
  }
}

///|
fn file_stamp_token(outcome : FileStampOutcome) -> String {
  match outcome {
    Missing => "missing"
    NotRegular => "not-regular"
    TooLarge(sz) => "too-large:\{sz}"
    Unreadable => "unreadable"
    Stamped(entry) => entry.hash.content_hash
  }
}

///|
/// Probes one path's kind and canonical real path directly via `@fs` (no
/// `run_detached` overhead) for source-discovery cache validation.
async fn probe_path_token(path : @core.FolderPath) -> String noraise {
  let kind_str = match (Some(@fs.kind(path.to_string())) catch { _ => None }) {
    Some(Directory) => "dir"
    Some(Regular) => "file"
    Some(SymLink) => "link"
    Some(_) => "other"
    None => "missing"
  }
  let real_str = match (Some(real_path(path)) catch { _ => None }) {
    Some(real) => real.canonical_key()
    None => "unresolved"
  }
  "\{kind_str}:\{real_str}"
}

///|
fn join_folder_segments(
  base : @core.FolderPath,
  segs : ArrayView[String],
) -> @core.FolderPath? {
  let mut cur = base
  for seg in segs {
    let next = @core.FolderPath::resolve(seg, cur) catch { _ => return None }
    cur = next
  }
  Some(cur)
}

///|
/// Stamps one `index.md` under `folder`, checking real-path containment inside
/// `scope_real_root` and recording handle-cached content hashes.
async fn stamp_contained_index(
  folder : @core.FolderPath,
  scope_real_root : @core.FolderPath,
  prior_files : Map[String, CachedDocFile],
  next_files : Map[String, CachedDocFile],
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> (String, CachedDocFile?) noraise {
  let index_path = child_folder_path(folder, "index.md")
  let real = real_path(index_path) catch {
    err if is_missing(err) => return ("missing", None)
    _ => return ("unreadable", None)
  }
  if !scope_real_root.contains(real) {
    return ("outside:\{real.canonical_key()}", None)
  }
  let key = real.canonical_key()
  let outcome = stamp_file_outcome(
    real,
    @core.ReadLimit::standard().bytes().to_int64(),
    prior_files.get(key),
    force_rehash~,
    now,
  )
  match outcome {
    Stamped(entry) => {
      next_files[key] = entry
      ("ok:\{key}:\{entry.hash.content_hash}", Some(entry))
    }
    other => ("\{file_stamp_token(other)}:\{key}", None)
  }
}

///|
/// Maximum concurrency for direct `@fs` directory and file stamping inside
/// `stamp_scope_for_sources` and `stamp_product_bundles`.
let sources_stamp_concurrency : Int32 = 32

///|
/// Reads a directory's `(mtime, ctime)` stamp and reuses its cached child
/// folder/symlink lists whenever `@core.needs_rehash` is `false`. On a miss
/// (or inside the 2 s racy-clean window), enumerates entries once via
/// `@fs.opendir` / `Directory::next` (using kernel `d_type` for `ent.is_dir`)
/// and only probes `@fs.kind(..., follow_symlink=false)` on non-dir entries to
/// detect symlinks.
async fn read_dir_entry_cached(
  dir_real : @core.FolderPath,
  is_root : Bool,
  prior : CachedDirEntry?,
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> CachedDirEntry? noraise {
  let path_str = dir_real.to_string()
  let (mtime_sec, mtime_nsec) = @fs.mtime(path_str, follow_symlink=false) catch {
    _ => return None
  }
  let (ctime_sec, ctime_nsec) = @fs.ctime(path_str, follow_symlink=false) catch {
    _ => return None
  }
  let dir_stamp = @core.FileStamp(
    size=0L,
    mtime_sec~,
    mtime_nsec~,
    ctime_sec~,
    ctime_nsec~,
  ) catch {
    _ => return None
  }
  let cached_hash = prior.map(d => d.stamp)
  if !@core.needs_rehash(cached_hash, dir_stamp, force_rehash~) {
    if prior is Some(entry) {
      return Some(entry)
    }
  }
  let dir = @fs.opendir(path_str) catch { _ => return None }
  defer dir.close()
  let subdirs : Array[String] = []
  let symlinks : Array[String] = []
  let root_names : Array[String] = []
  let mut has_index = false
  let non_dir_candidates : Array[String] = []
  for ;; {
    let next_ent = dir.next(include_hidden=true, include_special=false) catch {
      _ => return None
    }
    guard next_ent is Some(ent) else { break }
    if is_root && !ent.name.has_prefix(".") {
      root_names.push(ent.name)
    }
    if ent.name.to_lower() == "index.md" {
      has_index = true
    }
    if !@core.is_skipped_folder(ent.name) {
      if ent.is_dir {
        subdirs.push(ent.name)
      } else {
        non_dir_candidates.push(ent.name)
      }
    }
  }
  for name in non_dir_candidates {
    let child_path = match join_folder_segments(dir_real, [name][:]) {
      Some(p) => p
      None => continue
    }
    let k = @fs.kind(child_path.to_string(), follow_symlink=false) catch {
      _ => continue
    }
    if k is SymLink {
      symlinks.push(name)
    }
  }
  subdirs.sort_by((a, b) => a.lexical_compare(b))
  symlinks.sort_by((a, b) => a.lexical_compare(b))
  if is_root {
    root_names.sort_by((a, b) => a.lexical_compare(b))
  }
  let content_hash = @core.PolicySignature::from_entries([
    ("subdirs", subdirs.join("\u{0}")),
    ("symlinks", symlinks.join("\u{0}")),
    ("has_index", if has_index { "1" } else { "0" }),
    ("root_names", root_names.join("\u{0}")),
  ]).as_str()
  Some({
    stamp: { stamp: dir_stamp, content_hash, hashed_at: now(), },
    subdirs: ReadOnlyArray::from_array(subdirs),
    symlinks: ReadOnlyArray::from_array(symlinks),
    has_index,
    root_names: ReadOnlyArray::from_array(root_names),
  })
}

///|
/// Stamps one discovery scope (workspace root or available KB mount) directly
/// via `@fs` with bounded concurrency and per-directory `(mtime, ctime)`
/// caching. Returns `false` if the walk hit `@core.okf_scan_folder_limit` (so
/// the caller bypasses the cache to preserve exact sequential truncation order).
async fn stamp_scope_for_sources(
  scope_tag : String,
  scope_root : @core.FolderPath,
  scope_real_root : @core.FolderPath,
  is_workspace : Bool,
  plan : @core.DiscoveryPlan,
  prior_dirs : Map[(String, Bool), CachedDirEntry],
  next_dirs : Map[(String, Bool), CachedDirEntry],
  prior_files : Map[String, CachedDocFile],
  next_files : Map[String, CachedDocFile],
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
  entries : Array[(String, String)],
) -> Bool noraise {
  entries.push(("\{scope_tag}:root", scope_real_root.canonical_key()))
  // 1. Declared roots (workspace scope only).
  if is_workspace {
    for d in plan.declared {
      let target = scope_root.join_tree(d.path)
      let rel = d.path.to_string()
      entries.push(("\{scope_tag}:decl:\{rel}", probe_path_token(target)))
      let (idx_tok, _) = stamp_contained_index(
        target,
        scope_real_root,
        prior_files,
        next_files,
        force_rehash~,
        now,
      )
      entries.push(("\{scope_tag}:decl_idx:\{rel}", idx_tok))
    }
  }
  // 2. Root directory entry (cached by root mtime/ctime and is_root=true).
  let root_key = scope_real_root.canonical_key()
  guard read_dir_entry_cached(
      scope_real_root,
      true,
      prior_dirs.get((root_key, true)),
      force_rehash~,
      now,
    )
    is Some(root_entry) else {
    entries.push(("\{scope_tag}:root_readdir", "failed"))
    return true
  }
  next_dirs[(root_key, true)] = root_entry
  entries.push(("\{scope_tag}:root_names", root_entry.root_names.join("\u{0}")))
  let (root_idx_tok, root_idx_entry) = if root_entry.has_index {
    stamp_contained_index(
      scope_root,
      scope_real_root,
      prior_files,
      next_files,
      force_rehash~,
      now,
    )
  } else {
    ("missing", None)
  }
  entries.push(("\{scope_tag}:root_idx", root_idx_tok))
  // 3. Legacy strategy: top-level non-hidden folders (up to legacy_folder_limit).
  if plan.legacy {
    let mut count = 0
    for name in root_entry.root_names {
      if is_workspace && name == "openspec" {
        continue
      }
      let parsed : @app.TreePath? = Some(@app.TreePath::TreePath(name)) catch {
        _ => None
      }
      guard parsed is Some(tp) else { continue }
      if count >= @core.legacy_folder_limit {
        entries.push(("\{scope_tag}:legacy_limit", "1"))
        break
      }
      count += 1
      let child_folder = scope_root.join_tree(tp)
      let (idx_tok, _) = stamp_contained_index(
        child_folder,
        scope_real_root,
        prior_files,
        next_files,
        force_rehash~,
        now,
      )
      if idx_tok != "missing" {
        entries.push(("\{scope_tag}:legacy_idx:\{name}", idx_tok))
        entries.push(
          ("\{scope_tag}:legacy_dir:\{name}", probe_path_token(child_folder)),
        )
      }
    }
  }
  // 4. OkfScanStrategy: bounded-concurrency direct `@fs` walk of non-skipped
  //    directories & symlinks.
  if !plan.okf_scan {
    return true
  }
  if root_idx_entry is Some(entry) &&
    @core.index_okf_version(entry.text) is Some(_) {
    entries.push(("\{scope_tag}:okf_root", entry.hash.content_hash))
    return true
  }
  let seen : Map[String, Bool] = Map([])
  seen[root_key] = true
  let visited = Ref(1)
  let limit_hit = Ref(false)
  let deferred_links : Array[Array[String]] = []
  let sem = @async.Semaphore(sources_stamp_concurrency)
  let walk_subtree = async fn(
    roots : Array[(Array[String], @core.FolderPath)],
  ) -> Unit noraise {
    @async.with_task_group(group => {
      fn spawn_dir(rel : Array[String], dir_real : @core.FolderPath) -> Unit {
        group.spawn_bg(() => {
          sem.acquire()
          defer sem.release()
          if limit_hit.val {
            return
          }
          let key = dir_real.canonical_key()
          if seen.contains(key) {
            return
          }
          if visited.val >= @core.okf_scan_folder_limit {
            limit_hit.val = true
            return
          }
          seen[key] = true
          visited.val += 1
          let rel_str = rel.join("/")
          let dir_entry = match
            read_dir_entry_cached(
              dir_real,
              false,
              prior_dirs.get((key, false)),
              force_rehash~,
              now,
            ) {
            Some(e) => e
            None => {
              entries.push(("\{scope_tag}:unlisted:\{rel_str}", key))
              return
            }
          }
          next_dirs[(key, false)] = dir_entry
          entries.push(
            ("\{scope_tag}:dir:\{rel_str}", dir_entry.stamp.content_hash),
          )
          if dir_entry.has_index {
            match join_folder_segments(scope_root, rel[:]) {
              Some(folder) => {
                let (idx_tok, idx_entry) = stamp_contained_index(
                  folder,
                  scope_real_root,
                  prior_files,
                  next_files,
                  force_rehash~,
                  now,
                )
                entries.push(("\{scope_tag}:idx:\{rel_str}", idx_tok))
                if idx_entry is Some(entry) &&
                  @core.index_okf_version(entry.text) is Some(_) {
                  entries.push(
                    ("\{scope_tag}:okf:\{rel_str}", entry.hash.content_hash),
                  )
                  return
                }
              }
              None => ()
            }
          }
          for sym in dir_entry.symlinks {
            let child_rel = rel + [sym]
            let c_str = child_rel.join("/")
            if join_folder_segments(scope_root, child_rel[:])
              is Some(child_path) {
              entries.push(
                ("\{scope_tag}:link:\{c_str}", probe_path_token(child_path)),
              )
            }
            if rel.length() >= @core.okf_scan_depth_limit {
              entries.push(("\{scope_tag}:depth_limit:\{rel_str}", sym))
            } else {
              deferred_links.push(child_rel)
            }
          }
          for sub in dir_entry.subdirs {
            if rel.length() >= @core.okf_scan_depth_limit {
              entries.push(("\{scope_tag}:depth_limit:\{rel_str}", sub))
            } else {
              let child_rel = rel + [sub]
              // `sub` came from `ent.is_dir` on a non-symlink directory, so
              // its canonical path is `dir_real/sub` without an extra `realpath` syscall!
              if join_folder_segments(dir_real, [sub][:]) is Some(child_real) {
                spawn_dir(child_rel, child_real)
              }
            }
          }
        })
      }
      for item in roots {
        spawn_dir(item.0, item.1)
      }
    }) catch {
      _ => ()
    }
  }
  let initial_roots : Array[(Array[String], @core.FolderPath)] = []
  for sym in root_entry.symlinks {
    if join_folder_segments(scope_root, [sym][:]) is Some(child_path) {
      entries.push(("\{scope_tag}:link:\{sym}", probe_path_token(child_path)))
    }
    deferred_links.push([sym])
  }
  for sub in root_entry.subdirs {
    if join_folder_segments(scope_real_root, [sub][:]) is Some(child_real) {
      initial_roots.push(([sub], child_real))
    }
  }
  if !initial_roots.is_empty() {
    walk_subtree(initial_roots)
  }
  let mut li = 0
  while !limit_hit.val && li < deferred_links.length() {
    let rel = deferred_links[li]
    li += 1
    guard join_folder_segments(scope_root, rel[:]) is Some(link_path) else {
      continue
    }
    let resolved_kind : @fs.FileKind? = Some(@fs.kind(link_path.to_string())) catch {
      _ => None
    }
    guard resolved_kind is Some(Directory) else { continue }
    let real = real_path(link_path) catch { _ => continue }
    if !scope_real_root.contains(real) {
      entries.push(("\{scope_tag}:out:\{rel.join("/")}", real.canonical_key()))
      continue
    }
    walk_subtree([(rel, real)])
  }
  !limit_hit.val
}

///|
/// Returns `true` only when `adapters` and `providers` contain no custom
/// extensions outside the built-in sources stamped by `compute_sources_fs_stamp`.
fn sources_stamp_supports(
  adapters : @core.SourceAdapters,
  providers : @core.MountProviders,
) -> Bool {
  for a in adapters.all() {
    let id = a.id()
    if id != @app.AdapterId::openspec() && id != @app.AdapterId::dictionary() {
      return false
    }
  }
  for p in providers.all() {
    if p.kind() != @app.MountKind::folder() {
      return false
    }
  }
  true
}

///|
/// Computes a content-exact direct-`@fs` stamp for `compose_workspace_sources`,
/// covering in-tree adapters (`openspec`, `.mission-control/dictionary`),
/// configured mounts, and all workspace + KB-mount bundle discovery scopes.
/// Returns `None` if `ws_root` does not physically exist on disk (e.g.
/// `FakeMachine` virtual paths) or if a scope hit `@core.okf_scan_folder_limit`,
/// causing the caller to bypass the cache.
async fn compute_sources_fs_stamp(
  ws_root : @core.FolderPath,
  mounts : ReadOnlyArray[@core.EvaluatedMount],
  plan : @core.DiscoveryPlan,
  prior_dirs : Map[(String, Bool), CachedDirEntry],
  next_dirs : Map[(String, Bool), CachedDirEntry],
  prior_files : Map[String, CachedDocFile],
  next_files : Map[String, CachedDocFile],
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> (@core.FolderPath, String)? noraise {
  let real_root = real_path(ws_root) catch { _ => return None }
  let root_kind = @fs.kind(real_root.to_string()) catch { _ => return None }
  guard root_kind is Directory else { return None }
  let entries : Array[(String, String)] = []
  entries.push(("ws_real_root", real_root.canonical_key()))
  // In-tree adapters: openspec and .mission-control/dictionary.
  entries.push(
    (
      "in_tree:openspec",
      probe_path_token(child_folder_path(ws_root, "openspec")),
    ),
  )
  entries.push(
    (
      "in_tree:dict",
      probe_path_token(
        child_folder_path(
          child_folder_path(ws_root, ".mission-control"),
          "dictionary",
        ),
      ),
    ),
  )
  // Configured mounts (and KB mount scopes).
  let mount_scopes : Array[(String, @core.FolderPath, @core.FolderPath)] = []
  for idx, m in mounts {
    match m {
      Refused(_) => ()
      Accepted(spec) => {
        let target_path : @core.FolderPath = match spec.target() {
          Relative(tp) => ws_root.join_tree(tp)
          HostPath(fp) => fp
        }
        let tok = probe_path_token(target_path)
        let m_name = spec.name.to_string()
        entries.push(("mount:\{idx}:\{m_name}", tok))
        if spec.role is KnowledgeBase {
          let resolved_real = real_path(target_path) catch { _ => continue }
          let allowed = match spec.grant {
            Confined(..) => real_root.contains(resolved_real)
            Trusted(..) => true
          }
          if allowed {
            let k = @fs.kind(resolved_real.to_string()) catch { _ => continue }
            if k is Directory {
              mount_scopes.push(
                ("mscope:\{idx}:\{m_name}", target_path, resolved_real),
              )
            }
          }
        }
      }
    }
  }
  // Workspace scope + KB mount scopes.
  if !stamp_scope_for_sources(
      "ws",
      ws_root,
      real_root,
      true,
      plan,
      prior_dirs,
      next_dirs,
      prior_files,
      next_files,
      force_rehash~,
      now,
      entries,
    ) {
    return None
  }
  for ms in mount_scopes {
    if !stamp_scope_for_sources(
        ms.0,
        ms.1,
        ms.2,
        false,
        plan,
        prior_dirs,
        next_dirs,
        prior_files,
        next_files,
        force_rehash~,
        now,
        entries,
      ) {
      return None
    }
  }
  // Sort entries canonically because the concurrent walk appends in completion order.
  entries.sort_by((a, b) => {
    let k_cmp = a.0.lexical_compare(b.0)
    if k_cmp != 0 {
      k_cmp
    } else {
      a.1.lexical_compare(b.1)
    }
  })
  Some((real_root, @core.PolicySignature::from_entries(entries[:]).as_str()))
}

///|
/// Composes or reuses cached `DomainWorkspaceSources` for `(workspace_id, committed_only)`,
/// revalidating without a TTL against fresh mount/config inputs and a fast
/// direct-`@fs` discovery stamp.
async fn AnalysisCache::compose_workspace_sources_cached(
  self : AnalysisCache,
  workspace_id~ : @app.WorkspaceId,
  ws_root~ : @core.FolderPath,
  adapters~ : @core.SourceAdapters,
  providers~ : @core.MountProviders,
  mounts~ : ReadOnlyArray[@core.EvaluatedMount],
  problems~ : ReadOnlyArray[@app.SourceProblem],
  plan~ : @core.DiscoveryPlan,
  committed_only~ : Bool,
  generation~ : @core.WorkerGeneration,
  force_rehash~ : Bool,
  machine~ : &Machine,
) -> (@core.DomainWorkspaceSources, String?) noraise {
  if !sources_stamp_supports(adapters, providers) {
    self.stats.source_compositions += 1
    let composed = answer(
      @core.compose_workspace_sources(
        workspace_id,
        ws_root,
        adapters,
        providers,
        mounts,
        problems,
        plan~,
      ),
      machine,
    )
    return (composed, None)
  }
  let cache_key = (workspace_id, committed_only)
  let prior = self.sources.get(cache_key)
  let prior_dirs : Map[(String, Bool), CachedDirEntry] = match prior {
    Some(p) => p.dirs
    None => Map([])
  }
  let prior_files = match prior {
    Some(p) => p.index_files
    None => Map([])
  }
  let effective_force_rehash = force_rehash ||
    (match prior {
      Some(p) => p.last_generation != generation
      None => false
    })
  let next_dirs : Map[(String, Bool), CachedDirEntry] = Map([])
  let next_files : Map[String, CachedDocFile] = Map([])
  let t_walk = (self.now)().to_int64()
  let stamp_opt = compute_sources_fs_stamp(
    ws_root,
    mounts,
    plan,
    prior_dirs,
    next_dirs,
    prior_files,
    next_files,
    force_rehash=effective_force_rehash,
    self.now,
  )
  self.stats.stat_walk_ms += (self.now)().to_int64() - t_walk
  guard stamp_opt is Some((real_root, fs_digest)) else {
    self.stats.source_compositions += 1
    let composed = answer(
      @core.compose_workspace_sources(
        workspace_id,
        ws_root,
        adapters,
        providers,
        mounts,
        problems,
        plan~,
      ),
      machine,
    )
    return (composed, None)
  }
  match prior {
    Some(hit) if hit.real_root == real_root &&
      hit.mounts == mounts &&
      hit.problems == problems &&
      hit.plan == plan &&
      hit.fs_digest == fs_digest => {
      let refreshed : CachedSourcesEntry = {
        ..hit,
        dirs: next_dirs,
        index_files: next_files,
        last_generation: generation,
        last_used_seq: self.next_seq(),
      }
      self.sources[cache_key] = refreshed
      return (hit.composed, Some(hit.sources_digest))
    }
    _ => ()
  }
  self.stats.source_compositions += 1
  let composed = answer(
    @core.compose_workspace_sources(
      workspace_id,
      ws_root,
      adapters,
      providers,
      mounts,
      problems,
      plan~,
    ),
    machine,
  )
  let sources_digest = @core.PolicySignature::from_entries([
    ("fs", fs_digest),
    ("mounts", @debug.to_string(mounts)),
    ("problems", @debug.to_string(problems)),
    ("plan", @debug.to_string(plan)),
    ("root", real_root.canonical_key()),
  ]).as_str()
  self.sources[cache_key] = {
    real_root,
    mounts,
    problems,
    plan,
    fs_digest,
    sources_digest,
    dirs: next_dirs,
    index_files: next_files,
    composed,
    last_generation: generation,
    last_used_seq: self.next_seq(),
  }
  self.evict_sources_if_needed()
  (composed, Some(sources_digest))
}

///|
/// Computes a content-exact digest of `committed_project_config_files` under
/// `ws_root` (affecting `kb.disabled` and `kb.severities` in product loading).
/// Returns `None` if a committed config file symlinks outside `real_root`,
/// causing `load_workspace_products_cached` to bypass the cache rather than
/// diverge from `read_committed_kb_files`.
async fn compute_committed_kb_config_digest(
  ws_root : @core.FolderPath,
  real_root : @core.FolderPath,
  prior_files : Map[String, @core.CachedFileHash],
  next_files : Map[String, @core.CachedFileHash],
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> String? noraise {
  let entries : Array[(String, String)] = []
  let max_bytes = @core.ReadLimit::standard().bytes().to_int64()
  for rel in @core.committed_project_config_files {
    let segs : Array[String] = rel.split("/").map(s => s.to_owned()).collect()
    guard join_folder_segments(ws_root, segs[:]) is Some(target) else {
      entries.push(("kbcfg:\{rel}", "invalid"))
      continue
    }
    let real = real_path(target) catch {
      err if is_missing(err) => {
        entries.push(("kbcfg:\{rel}", "missing"))
        continue
      }
      _ => {
        entries.push(("kbcfg:\{rel}", "unreadable"))
        continue
      }
    }
    if !real_root.contains(real) {
      return None
    }
    let key = real.canonical_key()
    let outcome = stamp_file_hash_outcome(
      real,
      max_bytes,
      prior_files.get(key),
      force_rehash~,
      now,
    )
    if outcome is HashStamped(entry) {
      next_files[key] = entry
    }
    entries.push(("kbcfg:\{rel}", file_hash_stamp_token(outcome)))
  }
  Some(@core.PolicySignature::from_entries(entries[:]).as_str())
}

///|
/// Recursively walks one KB bundle folder in interleaved sorted DFS order
/// matching `walk_kb_markdown_files` / `walk_kb_entry` (`compare_names`,
/// `kb_walk_depth_limit`, `max_kb_files_per_bundle`, nested-bundle skipping,
/// and containment), appending discovered Markdown files to `files_to_stamp`.
async fn walk_product_bundle_dir_for_stamp(
  b_tag : String,
  b_path : @core.FolderPath,
  containment_root : @core.FolderPath,
  skip_keys : Map[String, Bool],
  seen_dirs : Map[String, Bool],
  seen_files : Map[String, Bool],
  found_count : Ref[Int32],
  stopped : Ref[Bool],
  entries : Array[(String, String)],
  files_to_stamp : Array[(String, @core.FolderPath, String)],
  rel : Array[String],
  folder_path : @core.FolderPath,
) -> Unit noraise {
  if stopped.val {
    return
  }
  let rel_str = rel.join("/")
  let real_dir = real_path(folder_path) catch {
    err if is_missing(err) => return
    _ => {
      entries.push(("\{b_tag}:dir_err:\{rel_str}", "unreadable"))
      return
    }
  }
  if !containment_root.contains(real_dir) {
    entries.push(("\{b_tag}:dir_out:\{rel_str}", real_dir.canonical_key()))
    return
  }
  let dir_key = real_dir.canonical_key()
  if seen_dirs.contains(dir_key) {
    return
  }
  seen_dirs[dir_key] = true
  let names = @fs.readdir(real_dir.to_string()) catch {
    _ => {
      entries.push(("\{b_tag}:readdir_err:\{rel_str}", dir_key))
      return
    }
  }
  let eligible : Array[String] = names
    .iter()
    .filter(n => !@core.is_skipped_folder(n))
    .collect()
  eligible.sort_by(@core.compare_names)
  for name in eligible {
    if stopped.val {
      break
    }
    let child_rel = rel + [name]
    guard join_folder_segments(b_path, child_rel[:]) is Some(child_path) else {
      continue
    }
    let child_rel_str = child_rel.join("/")
    let child_kind = @fs.kind(child_path.to_string()) catch {
      err if is_missing(err) => continue
      _ => {
        entries.push(("\{b_tag}:kind_err:\{child_rel_str}", "err"))
        continue
      }
    }
    match child_kind {
      Directory =>
        if skip_keys.contains(child_path.canonical_key()) {
          continue
        } else if rel.length() >= @core.kb_walk_depth_limit {
          entries.push(("\{b_tag}:depth_limit", child_rel_str))
        } else {
          walk_product_bundle_dir_for_stamp(
            b_tag, b_path, containment_root, skip_keys, seen_dirs, seen_files, found_count,
            stopped, entries, files_to_stamp, child_rel, child_path,
          )
        }
      Regular => {
        if !@okf.is_markdown_name(name) {
          continue
        }
        if found_count.val >= @core.max_kb_files_per_bundle {
          stopped.val = true
          entries.push(("\{b_tag}:file_limit", "1"))
          break
        }
        found_count.val += 1
        let real_file = real_path(child_path) catch {
          err if is_missing(err) => continue
          _ => {
            entries.push(("\{b_tag}:file_err:\{child_rel_str}", "err"))
            continue
          }
        }
        if !containment_root.contains(real_file) {
          entries.push(
            ("\{b_tag}:file_out:\{child_rel_str}", real_file.canonical_key()),
          )
          continue
        }
        let fkey = real_file.canonical_key()
        if seen_files.contains(fkey) {
          continue
        }
        seen_files[fkey] = true
        files_to_stamp.push(("\{b_tag}:f:\{child_rel_str}", real_file, fkey))
      }
      _ => ()
    }
  }
}

///|
/// Stamps every Markdown file inside every available KB bundle of `composed`
/// using open-once handle `FileStamp` validation (no `run_detached`), matching
/// `walk_kb_markdown_files` traversal, nested-bundle skipping, and containment.
async fn stamp_product_bundles(
  real_root : @core.FolderPath,
  composed : @core.DomainWorkspaceSources,
  prior_files : Map[String, @core.CachedFileHash],
  next_files : Map[String, @core.CachedFileHash],
  stamped_bundle_files : Map[String, @core.CachedFileHash],
  force_rehash~ : Bool,
  now : () -> @app.UnixMillis,
) -> String noraise {
  let mount_roots : Map[@app.SourceId, @core.FolderPath] = Map([])
  let bundles : Array[@core.DomainBundleSource] = []
  for src in composed.sources {
    match src {
      Mounted(Resolved(m)) if m.role is KnowledgeBase && m.status is Available =>
        if (Some(real_path(m.resolved_root)) catch { _ => None }) is Some(real) {
          mount_roots[m.id] = real
        }
      Bundle(b) => bundles.push(b)
      _ => ()
    }
  }
  let all_root_keys : Array[String] = bundles.map(b => b.path.canonical_key())
  let entries : Array[(String, String)] = []
  let files_to_stamp : Array[(String, @core.FolderPath, String)] = []
  for b_idx, b in bundles {
    let b_tag = "b\{b_idx}:\{b.id.to_string()}"
    if !(b.status is Available) {
      entries.push((b_tag, "unavailable"))
      continue
    }
    let containment_opt : @core.FolderPath? = match b.container {
      Workspace => Some(real_root)
      Mount(mid) => mount_roots.get(mid)
    }
    guard containment_opt is Some(containment_root) else {
      entries.push((b_tag, "no-containment"))
      continue
    }
    let skip_keys : Map[String, Bool] = Map([])
    let own_key = b.path.canonical_key()
    for k in all_root_keys {
      if k != own_key {
        skip_keys[k] = true
      }
    }
    let seen_dirs : Map[String, Bool] = Map([])
    let seen_files : Map[String, Bool] = Map([])
    let found_count = Ref(0)
    let stopped = Ref(false)
    walk_product_bundle_dir_for_stamp(
      b_tag,
      b.path,
      containment_root,
      skip_keys,
      seen_dirs,
      seen_files,
      found_count,
      stopped,
      entries,
      files_to_stamp,
      [],
      b.path,
    )
  }
  if !files_to_stamp.is_empty() {
    let sem = @async.Semaphore(sources_stamp_concurrency)
    let max_bytes = @core.max_kb_file_bytes.to_int64()
    @async.with_task_group(group => {
      for item in files_to_stamp {
        let (entry_key, real_file, fkey) = item
        group.spawn_bg(() => {
          sem.acquire()
          defer sem.release()
          let outcome = stamp_file_hash_outcome(
            real_file,
            max_bytes,
            prior_files.get(fkey),
            force_rehash~,
            now,
          )
          if outcome is HashStamped(entry) {
            next_files[fkey] = entry
            stamped_bundle_files[fkey] = entry
          }
          entries.push((entry_key, "\{fkey}:\{file_hash_stamp_token(outcome)}"))
        })
      }
    }) catch {
      _ => ()
    }
  }
  entries.sort_by((a, b) => {
    let k_cmp = a.0.lexical_compare(b.0)
    if k_cmp != 0 {
      k_cmp
    } else {
      a.1.lexical_compare(b.1)
    }
  })
  @core.PolicySignature::from_entries(entries[:]).as_str()
}

///|
/// Reads the types that the RDF files of the workspace declare. Each call reads
/// the files, so a new declaration has an effect on the next request. Only a
/// changed file is parsed again.
async fn AnalysisCache::declared_types(
  self : AnalysisCache,
  workspace_id : @app.WorkspaceId,
  ws_root : @core.FolderPath,
  composed : @core.DomainWorkspaceSources,
  machine : &Machine,
) -> @types.TypeIndex noraise {
  let cache = self.class_files
    .get(workspace_id)
    .unwrap_or(@core.ClassFileCache())
  let types = answer(
    @core.load_declared_types(ws_root, composed, cache~),
    machine,
  )
  if self.products.contains(workspace_id) ||
    self.class_files.length() < self.max_workspaces {
    self.class_files[workspace_id] = cache
  }
  types
}

///|
/// Loads or reuses cached `LoadedWorkspaceProducts` and raw-byte fingerprints
/// for `workspace_id`, sharing cached source discovery and validating every
/// bundle Markdown file via open-once `FileStamp` + racy-clean `needs_rehash`.
async fn AnalysisCache::load_workspace_products_cached(
  self : AnalysisCache,
  workspace_id~ : @app.WorkspaceId,
  ws_root~ : @core.FolderPath,
  adapters~ : @core.SourceAdapters,
  providers~ : @core.MountProviders,
  mounts~ : ReadOnlyArray[@core.EvaluatedMount],
  problems~ : ReadOnlyArray[@app.SourceProblem],
  plan~ : @core.DiscoveryPlan,
  generation~ : @core.WorkerGeneration,
  force_rehash~ : Bool,
  machine~ : &Machine,
) -> (@core.LoadedWorkspaceProducts, Map[(@okf.BundleLabel, String), String]) noraise {
  let (composed, sources_digest_opt) = self.compose_workspace_sources_cached(
    workspace_id~,
    ws_root~,
    adapters~,
    providers~,
    mounts~,
    problems~,
    plan~,
    committed_only=false,
    generation~,
    force_rehash~,
    machine~,
  )
  let types = self.declared_types(workspace_id, ws_root, composed, machine)
  guard sources_digest_opt is Some(sources_digest) else {
    self.stats.product_bundle_loads += 1
    let loaded = answer(
      @core.load_workspace_product_bundles(ws_root, composed, types~),
      machine,
    )
    let raw_fps = compute_raw_product_fingerprints(loaded)
    return (loaded, raw_fps)
  }
  let real_root = real_path(ws_root) catch {
    _ => {
      self.stats.product_bundle_loads += 1
      let loaded = answer(
        @core.load_workspace_product_bundles(ws_root, composed, types~),
        machine,
      )
      let raw_fps = compute_raw_product_fingerprints(loaded)
      return (loaded, raw_fps)
    }
  }
  let prior = self.products.get(workspace_id)
  let prior_files : Map[String, @core.CachedFileHash] = match prior {
    Some(p) => p.files
    None => Map([])
  }
  let effective_force_rehash = force_rehash ||
    (match prior {
      Some(p) => p.last_generation != generation
      None => false
    })
  let next_files : Map[String, @core.CachedFileHash] = Map([])
  let stamped_bundle_files : Map[String, @core.CachedFileHash] = Map([])
  let t_walk = (self.now)().to_int64()
  let kb_config_digest_opt = compute_committed_kb_config_digest(
    ws_root,
    real_root,
    prior_files,
    next_files,
    force_rehash=effective_force_rehash,
    self.now,
  )
  guard kb_config_digest_opt is Some(kb_config_digest) else {
    self.stats.stat_walk_ms += (self.now)().to_int64() - t_walk
    self.stats.product_bundle_loads += 1
    let loaded = answer(
      @core.load_workspace_product_bundles(ws_root, composed, types~),
      machine,
    )
    let raw_fps = compute_raw_product_fingerprints(loaded)
    return (loaded, raw_fps)
  }
  let bundle_files_digest = stamp_product_bundles(
    real_root,
    composed,
    prior_files,
    next_files,
    stamped_bundle_files,
    force_rehash=effective_force_rehash,
    self.now,
  )
  self.stats.stat_walk_ms += (self.now)().to_int64() - t_walk
  match prior {
    Some(hit) if hit.real_root == real_root &&
      hit.sources_digest == sources_digest &&
      hit.kb_config_digest == kb_config_digest &&
      hit.bundle_files_digest == bundle_files_digest &&
      hit.loaded.types == types => {
      let refreshed : CachedProductsEntry = {
        ..hit,
        files: next_files,
        last_generation: generation,
        last_used_seq: self.next_seq(),
      }
      self.products[workspace_id] = refreshed
      return (hit.loaded, hit.raw_fingerprints)
    }
    _ => ()
  }
  self.stats.product_bundle_loads += 1
  let loaded = answer(
    @core.load_workspace_product_bundles(ws_root, composed, types~),
    machine,
  )
  let raw_fingerprints = compute_raw_product_fingerprints(loaded)
  // Verify exact agreement between stamped bundle file hashes and loaded raw
  // bytes (including detecting files added or deleted between stamp and load).
  let mut consistent = true
  let loaded_real_keys : Map[String, Bool] = Map([])
  for key, real_fp in loaded.file_paths {
    guard raw_fingerprints.get(key) is Some(loaded_fp) else {
      consistent = false
      break
    }
    let rkey = real_fp.canonical_key()
    match stamped_bundle_files.get(rkey) {
      Some(stamped) if stamped.content_hash == loaded_fp =>
        loaded_real_keys[rkey] = true
      _ => {
        consistent = false
        break
      }
    }
  }
  if consistent && loaded_real_keys.length() != stamped_bundle_files.length() {
    consistent = false
  }
  if consistent {
    self.products[workspace_id] = {
      real_root,
      sources_digest,
      kb_config_digest,
      bundle_files_digest,
      files: next_files,
      loaded,
      raw_fingerprints,
      last_generation: generation,
      last_used_seq: self.next_seq(),
    }
    self.evict_products_if_needed()
  }
  (loaded, raw_fingerprints)
}
