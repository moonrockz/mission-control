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
  mut intent_computations : Int32
  mut scorecard_computations : Int32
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
    intent_computations: 0,
    scorecard_computations: 0,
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
  "analysis_cache_summary rule_plan_loads=\{self.rule_plan_loads} docs_reparsed=\{self.docs_reparsed} views_built=\{self.views_built} intent_computations=\{self.intent_computations} scorecard_computations=\{self.scorecard_computations} stat_walk_ms=\{self.stat_walk_ms} rule_plan_ms=\{self.rule_plan_ms} bundle_parse_ms=\{self.bundle_parse_ms} views_ms=\{self.views_ms} score_ms=\{self.score_ms}"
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
/// Bounded two-layer in-memory cache owned by a single worker process (or
/// in-process executor). Never writes files to disk.
priv struct AnalysisCache {
  max_workspaces : Int32
  max_views : Int32
  workspaces : Map[@app.WorkspaceId, CachedWorkspaceState]
  views : Map[@core.ViewCacheKey, CachedViewEntry]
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
    max_workspaces,
    max_views,
    workspaces: Map([]),
    views: Map([]),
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
/// Reads a file from an already-open handle up to `limit` bytes, returning
/// `None` if the file exceeds `limit`.
async fn read_handle_limited(file : @fs.File, limit : Int64) -> Bytes? noraise {
  let limit_int = limit.to_int()
  let buf = Buffer()
  let chunk = FixedArray::make(16_384, b'\x00')
  let mut total = 0
  for ;; {
    let n = file.read(chunk) catch { _ => return None }
    if n <= 0 {
      break
    }
    total += n
    if total > limit_int {
      return None
    }
    for i in 0..<n {
      buf.write_byte(chunk[i])
    }
  }
  Some(buf.to_bytes())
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
    Some(bytes) => {
      let content_hash = @core.raw_byte_fingerprint(bytes)
      let text = @utf8.decode_lossy(bytes[:])
      let hashed_at = now()
      Some({ hash: { stamp, content_hash, hashed_at, }, text, })
    }
    None => None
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
          if name.has_suffix(".md") {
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
/// Computes a digest of all `.mission-control/workflow.toml` and committed
/// `.mission-control/dictionary/*.ttl` files for Layer 2 scorecard caching.
async fn compute_committed_scorecard_extras_digest(
  paths : CommentsPaths,
  listings : Listings,
) -> String noraise {
  let entries : Array[(String, String)] = []
  let wf_path = @resource.WorkspacePath(".mission-control/workflow.toml") catch {
    _ => abort(".mission-control/workflow.toml is valid")
  }
  match read_document(paths, listings, wf_path) {
    DocumentOf(text, _) =>
      entries.push(
        (
          "workflow.toml",
          @core.raw_byte_fingerprint(@utf8.encode(text.as_str())),
        ),
      )
    NotThere => entries.push(("workflow.toml", "missing"))
    Large => entries.push(("workflow.toml", "large"))
    Outside => entries.push(("workflow.toml", "outside"))
    Unreadable(r) => entries.push(("workflow.toml", "unreadable:\{r}"))
  }
  if listings.names_of(".mission-control/dictionary") is Listed(names) {
    let sorted = names.copy()
    sorted.sort_by((a, b) => a.lexical_compare(b))
    for name in sorted {
      if !name.has_suffix(".ttl") {
        continue
      }
      let rel = ".mission-control/dictionary/\{name}"
      if (Some(@resource.WorkspacePath(rel)) catch { _ => None }) is Some(wp) {
        match read_document(paths, listings, wp) {
          DocumentOf(text, _) =>
            entries.push(
              (rel, @core.raw_byte_fingerprint(@utf8.encode(text.as_str()))),
            )
          _ => entries.push((rel, "unreadable"))
        }
      }
    }
  }
  @core.PolicySignature::from_entries(entries[:]).as_str()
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
        let next_hashes_ro = ReadOnlyArray::from_array(hashes)
        let bundle_changed = truncated != snap.truncated ||
          next_hashes_ro != snap.doc_hashes
        let next_bundle = if !bundle_changed {
          snap.bundle
        } else {
          any_bundle_changed = true
          let t_parse = (self.now)().to_int64()
          let updated = match
            (Some(@okf.DocumentSet::of_texts(texts[:])) catch { _ => None }) {
            Some(set) => {
              let profiles : Array[&@okf.Profile] = if snap.uses_openspec_profile {
                [openspec as &@okf.Profile]
              } else {
                []
              }
              snap.bundle.update(set, profiles=profiles[:], on_parse=_ => {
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
            bundle=next_bundle,
            plan=snap.plan,
            extra_problems=snap.extra_problems[:],
          ),
        )
      }
      self.stats.stat_walk_ms += (self.now)().to_int64() - t_walk_start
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
        let profiles : Array[&@okf.Profile] = if uses_openspec_profile {
          [openspec as &@okf.Profile]
        } else {
          []
        }
        b_in.bundle.update(set, profiles=profiles[:])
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
      let live_intent_id = @core.live_intent_id_for_path(workspace, rel)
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
/// Computes a digest of all in-workspace bundles, workflow config, and
/// dictionary profile for Layer 2 scorecard caching.
fn scorecards_snapshot_digest(
  ws : CachedWorkspaceState,
  extras_digest : String,
  dict_digest : String,
) -> String {
  let entries : Array[(String, String)] = [
    ("policy", ws.key.policy_signature.as_str()),
    ("extras", extras_digest),
    ("dict", dict_digest),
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
