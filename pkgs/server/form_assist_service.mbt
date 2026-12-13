// Imperative shell orchestration for `AssistForm` turns (`TURN-1`, `CHECK-1`,
// tasks 3.1-3.6):
// - Physical protected-root discovery (checkout, `.git`, Git common dir, mounts)
//   and nearest-existing-parent containment checks for history, run nonce,
//   Codex schema, MCP config, and `TMPDIR`/`TEMP`/`TMP` (task 3.2, P1 gate).
// - `WorkspaceBindingStamp` capture and `ProductPreviewPrecondition` enforcement
//   (tasks 3.5, 3.6).
// - Bounded turn preparation (reusing loaded products, dictionary, intent,
//   mounts) and post-turn `CHECK-1` `ProductProfile` preview verification.

///|
/// Verified private external scratch & environment bundle for one `AssistForm`
/// turn (`TURN-1`, task 3.2 P1 gate). Guarantees zero transient or persistent
/// writes inside the physical checkout, `.git` / common dir, or mounts.
pub struct VerifiedAssistScratch {
  priv protected_roots : ReadOnlyArray[@core.FolderPath]
  priv verified_store_dir : @core.FolderPath
  priv safe_scratch_dir : @core.FolderPath
  priv safe_tmp_dir : @core.FolderPath
  priv safe_env : ReadOnlyArray[(String, String)]
}

///|
pub fn VerifiedAssistScratch::verified_store_dir(
  self : VerifiedAssistScratch,
) -> @core.FolderPath {
  self.verified_store_dir
}

///|
pub fn VerifiedAssistScratch::safe_scratch_dir(
  self : VerifiedAssistScratch,
) -> @core.FolderPath {
  self.safe_scratch_dir
}

///|
pub fn VerifiedAssistScratch::safe_tmp_dir(
  self : VerifiedAssistScratch,
) -> @core.FolderPath {
  self.safe_tmp_dir
}

///|
pub fn VerifiedAssistScratch::safe_env(
  self : VerifiedAssistScratch,
) -> ReadOnlyArray[(String, String)] {
  self.safe_env
}

///|
pub fn VerifiedAssistScratch::safe_env_map(
  self : VerifiedAssistScratch,
) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for entry in self.safe_env {
    out[entry.0] = entry.1
  }
  out
}

///|
/// In-memory frozen turn snapshot held only for the lifetime of an active
/// `AssistForm` turn (never persisted in durable session events).
priv struct FormAssistTurnSnapshot {
  form : @app.ProductFormTarget
  ws_ref : @app.WorkspaceRef
  ws_folder : @core.FolderPath
  binding : @app.WorkspaceBindingStamp
  eligibility : @core.ComputedFormEligibility
  packet : @core.PackedFormAssistContext
  default_destination : @app.ProductDestinationExpectation
  target_label : @agents_core.SessionTargetLabel?
  scratch : VerifiedAssistScratch
}

///|
fn resource_kind_label(kind : @app.ProductResourceKind) -> String {
  match kind {
    Product => "Product"
    Suite => "Product Suite"
    Component => "Component"
  }
}

///|
fn is_conventional_product_filename(name : String) -> Bool {
  match name.to_lower() {
    "product.md" | "suite.md" | "component.md" | "index.md" | "readme.md" =>
      true
    _ => false
  }
}

///|
fn strip_markdown_ext(name : String) -> String {
  let lower = name.to_lower()
  if lower.has_suffix(".md") && name.length() > 3 {
    name[:name.length() - 3].to_owned()
  } else {
    name
  }
}

///|
fn stored_baseline_identity(
  bundle_label : String,
  document_path : String,
) -> String? {
  let norm = document_path.replace_all(old="\\", new="/")
  let segs : Array[String] = []
  for raw in norm.split("/") {
    let s = raw.trim().to_owned()
    if !s.is_empty() && s != "." {
      segs.push(s)
    }
  }
  let candidate : String = if segs.is_empty() {
    bundle_label.trim().to_owned()
  } else {
    let file = segs[segs.length() - 1]
    if is_conventional_product_filename(file) {
      if segs.length() >= 2 {
        let parent = segs[segs.length() - 2]
        let lower_parent = parent.to_lower()
        if lower_parent != "products" &&
          lower_parent != "components" &&
          lower_parent != "suites" &&
          lower_parent != "kb" {
          parent
        } else if !bundle_label.trim().is_empty() {
          bundle_label.trim().to_owned()
        } else {
          parent
        }
      } else {
        bundle_label.trim().to_owned()
      }
    } else {
      strip_markdown_ext(file)
    }
  }
  let trimmed = candidate.trim().to_owned()
  if trimmed.is_empty() {
    None
  } else {
    Some(trimmed)
  }
}

///|
/// Derives a bounded, privacy-safe structural label for an `assist-form`
/// session (`F2`, `F3`):
/// - `CreateForm`: mode + resource kind alone (`New Product`,
///   `New Product Suite`, `New Component`), never unsaved titles or placements.
/// - `UpdateForm`: verified stored baseline identity only (disambiguating
///   conventional filenames via parent folder or bundle label).
fn derive_assist_form_target_label(
  mode : @app.ProductFormMode,
  stored_baseline : @core.StoredProductFormBaseline?,
) -> @agents_core.SessionTargetLabel? {
  let raw = match (mode, stored_baseline) {
    (CreateForm(draft~, ..), _) => "New \{resource_kind_label(draft.kind)}"
    (UpdateForm(..), Some(base)) => {
      let k = resource_kind_label(base.kind)
      match stored_baseline_identity(base.bundle_label, base.document_path) {
        Some(id) => "Edit \{k}: \{id}"
        None => "Edit \{k}"
      }
    }
    (UpdateForm(kind~, ..), None) => "Edit \{resource_kind_label(kind)}"
  }
  @agents_core.SessionTargetLabel::from_sanitized(raw)
}

///|
/// Resolves `candidate` through its nearest physically existing parent via
/// `machine.real_path`, rejoins any not-yet-created suffix segments, and
/// verifies it does NOT overlap any path in `protected_roots` (`TURN-1`,
/// task 3.2 P1 gate). Fails closed if containment is uncertain.
pub async fn verify_private_path_on_machine(
  machine : &Machine,
  candidate : @core.FolderPath,
  protected_roots : ReadOnlyArray[@core.FolderPath],
) -> Result[@core.FolderPath, @core.PrivatePathSafetyError] noraise {
  let ancestors = @core.ancestor_folders(candidate)
  let suffix_rev : Array[String] = []
  let mut resolved_parent : @core.FolderPath? = None
  for anc in ancestors {
    match machine.real_path(anc) {
      Resolved(real_anc) => {
        resolved_parent = Some(real_anc)
        break
      }
      Missing => {
        let s = anc.to_string().replace_all(old="\\", new="/")
        let seg = match s.rev_find("/") {
          Some(idx) if idx + 1 < s.length() => s[idx + 1:].to_owned()
          _ => s
        }
        if !seg.is_empty() && seg != "." {
          suffix_rev.push(seg)
        }
      }
      TimedOut | Failed(_) =>
        return Err(
          UncertainContainment(
            candidate=candidate.to_string(),
            reason="real_path failed on ancestor '\{anc.to_string()}'",
          ),
        )
    }
  }
  let suffix : Array[String] = []
  for i = suffix_rev.length() - 1; i >= 0; i = i - 1 {
    suffix.push(suffix_rev[i])
  }
  @core.verify_private_path_outside_protected_roots(
    candidate~,
    resolved_nearest_parent=resolved_parent,
    missing_suffix=suffix[:],
    protected_roots~,
  )
}

///|
fn push_unique_folder(
  arr : Array[@core.FolderPath],
  folder : @core.FolderPath,
) -> Unit {
  for existing in arr {
    if existing.same_folder(folder) {
      return
    }
  }
  arr.push(folder)
}

///|
/// Discovers all physically resolved protected roots for a registered
/// workspace: physical checkout root, `.git`, Git common dir, Git dir, and
/// every configured mount's physical root (`TURN-1`, task 3.2).
pub async fn collect_protected_roots_for_workspace(
  machine : &Machine,
  ws_id : @app.WorkspaceId,
  ws_folder : @core.FolderPath,
  host_env : @core.HostEnv,
) -> ReadOnlyArray[@core.FolderPath] noraise {
  let roots : Array[@core.FolderPath] = []
  let platform = ws_folder.platform()
  let phys_ws = match machine.real_path(ws_folder) {
    Resolved(r) => r
    _ => ws_folder
  }
  push_unique_folder(roots, ws_folder)
  push_unique_folder(roots, phys_ws)
  let dot_git = phys_ws.child(".git")
  push_unique_folder(roots, dot_git)
  if machine.real_path(dot_git) is Resolved(real_git) {
    push_unique_folder(roots, real_git)
  }
  // Discover Git toplevel, common dir, and per-worktree git dir (read-only).
  let git_ans = machine.run(
    @core.ToolCall(
      program=@core.ToolName::git(),
      args=[
        "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir",
        "--absolute-git-dir",
      ],
      cwd=phys_ws,
    ),
  )
  if git_ans is Exited(code=0, stdout~, ..) {
    for raw_line in stdout.split("\n") {
      let line = raw_line.to_owned().trim().to_owned()
      if line.is_empty() {
        continue
      }
      match (Some(@core.FolderPath(line, platform)) catch { _ => None }) {
        Some(fp) => {
          push_unique_folder(roots, fp)
          if machine.real_path(fp) is Resolved(rfp) {
            push_unique_folder(roots, rfp)
          }
        }
        None => ()
      }
    }
  }
  // Add every configured mount's physical root.
  let cfg = answer(
    @core.load_workspace_mounts(Some(ws_id), Some(ws_folder), host_env),
    machine,
  )
  for mount in cfg.mounts {
    if mount is Accepted(spec) {
      let mf_opt : @core.FolderPath? = match spec.target() {
        HostPath(fp) => Some(fp)
        Relative(tp) => {
          let mut cur = phys_ws
          for seg in tp.to_string().replace_all(old="\\", new="/").split("/") {
            let s = seg.to_owned()
            if !s.is_empty() && s != "." {
              cur = cur.child(s)
            }
          }
          Some(cur)
        }
      }
      if mf_opt is Some(mf) {
        push_unique_folder(roots, mf)
        if machine.real_path(mf) is Resolved(rmf) {
          push_unique_folder(roots, rmf)
        }
      }
    }
  }
  ReadOnlyArray::from_array(roots)
}

///|
/// Verifies that the agent session store, scratch/MCP config directory, and
/// provider temp environment variables (`TMPDIR`/`TEMP`/`TMP`) stay strictly
/// outside all protected roots BEFORE `ensure_store`, provider probes, MCP
/// config writes, or fallback (`TURN-1`, task 3.2 P1 gate).
pub async fn verify_assist_storage_and_scratch_on_machine(
  machine : &Machine,
  store_dir_raw : String,
  server_folder : @core.FolderPath,
  env_map : Map[String, String],
  protected_roots : ReadOnlyArray[@core.FolderPath],
) -> Result[VerifiedAssistScratch, String] noraise {
  let platform = server_folder.platform()
  let store_fp = @core.FolderPath(store_dir_raw, platform) catch {
    _ =>
      return Err(
        "Refused Assist form start: session storage path '\{store_dir_raw}' is not a valid absolute path.",
      )
  }
  let verified_store_dir = match
    verify_private_path_on_machine(machine, store_fp, protected_roots) {
    Ok(r) => r
    Err(err) => return Err(err.message())
  }
  // `ensure_store()` publishes `agent-run.nonce` inside `server_folder`, so
  // `server_folder` itself MUST also be outside every protected root before any
  // store creation or run-nonce write (`TURN-1`, P0/P1 zero-write boundary).
  let verified_server_folder = match
    verify_private_path_on_machine(machine, server_folder, protected_roots) {
    Ok(r) => r
    Err(err) => return Err(err.message())
  }
  let folder_scratch = verified_server_folder.child("assist-scratch")
  let safe_scratch_dir = match
    verify_private_path_on_machine(machine, folder_scratch, protected_roots) {
    Ok(r) => r
    Err(err) => return Err(err.message())
  }
  let safe_tmp_dir = safe_scratch_dir.child("tmp")
  match verify_private_path_on_machine(machine, safe_tmp_dir, protected_roots) {
    Ok(_) => ()
    Err(err) => return Err(err.message())
  }
  // Strip ALL case-insensitive TMPDIR/TEMP/TMP variants (including Windows
  // mixed-case `Temp`/`Tmp`) and always bind canonical keys to `safe_tmp_dir`
  // so neither Codex's case-insensitive temp resolver nor child processes can
  // ever touch a protected root.
  let safe_env_entries : Array[(String, String)] = []
  for k, v in env_map {
    let upper = k.to_upper()
    if upper == "TMPDIR" || upper == "TEMP" || upper == "TMP" {
      continue
    }
    safe_env_entries.push((k, v))
  }
  let safe_tmp_str = safe_tmp_dir.to_string()
  safe_env_entries.push(("TMPDIR", safe_tmp_str))
  safe_env_entries.push(("TEMP", safe_tmp_str))
  safe_env_entries.push(("TMP", safe_tmp_str))
  Ok({
    protected_roots,
    verified_store_dir,
    safe_scratch_dir,
    safe_tmp_dir,
    safe_env: ReadOnlyArray::from_array(safe_env_entries),
  })
}

///|
/// Rechecks that an already-verified scratch bundle remains strictly outside
/// all protected roots (called right before creating scratch/temp dirs,
/// writing MCP config, and MCP fallback, `TURN-1`, task 3.2).
pub async fn reverify_assist_scratch_on_machine(
  machine : &Machine,
  scratch : VerifiedAssistScratch,
) -> Result[Unit, String] noraise {
  match
    verify_private_path_on_machine(
      machine,
      scratch.verified_store_dir,
      scratch.protected_roots,
    ) {
    Err(err) => return Err(err.message())
    Ok(_) => ()
  }
  match
    verify_private_path_on_machine(
      machine,
      scratch.safe_scratch_dir,
      scratch.protected_roots,
    ) {
    Err(err) => return Err(err.message())
    Ok(_) => ()
  }
  match
    verify_private_path_on_machine(
      machine,
      scratch.safe_tmp_dir,
      scratch.protected_roots,
    ) {
    Err(err) => return Err(err.message())
    Ok(_) => ()
  }
  Ok(())
}

///|
/// Captures the server `WorkspaceBindingStamp` for a registered workspace
/// (`FORM-2`, `CHECK-1`).
async fn App::capture_workspace_binding_stamp(
  self : App,
  ws_ref : @app.WorkspaceRef,
  ws_folder : @core.FolderPath,
) -> @app.WorkspaceBindingStamp noraise {
  let platform = ws_folder.platform()
  let phys_ws = match self.machine.real_path(ws_folder) {
    Resolved(r) => r
    _ => ws_folder
  }
  let mut repo_identity = phys_ws.to_string()
  let mut branch : String? = None
  let mut head_tip : String? = None
  let git_ans = self.machine.run(
    @core.ToolCall(
      program=@core.ToolName::git(),
      args=[
        "rev-parse", "--path-format=absolute", "--git-common-dir", "HEAD", "--symbolic-full-name",
        "HEAD",
      ],
      cwd=phys_ws,
    ),
  )
  match git_ans {
    Exited(code=0, stdout~, ..) => {
      let lines : Array[String] = stdout
        .split("\n")
        .map(s => s.to_owned().trim().to_owned())
        .filter(s => !s.is_empty())
        .collect()
      if lines.length() >= 1 {
        let common_raw = lines[0]
        repo_identity = match
          (Some(@core.FolderPath(common_raw, platform)) catch { _ => None }) {
          Some(fp) =>
            match self.machine.real_path(fp) {
              Resolved(r) => "git:\{r.to_string()}"
              _ => "git:\{fp.to_string()}"
            }
          None => "git:\{common_raw}"
        }
      }
      if lines.length() >= 2 {
        head_tip = Some(lines[1])
      }
      if lines.length() >= 3 {
        let sym = lines[2]
        match sym.strip_prefix("refs/heads/") {
          Some(b) => branch = Some(b.to_owned())
          None => if sym != "HEAD" { branch = Some(sym) }
        }
      }
    }
    _ => {
      // Unborn branch or non-Git folder: try common-dir + symbolic-ref.
      let common_ans = self.machine.run(
        @core.ToolCall(
          program=@core.ToolName::git(),
          args=["rev-parse", "--path-format=absolute", "--git-common-dir"],
          cwd=phys_ws,
        ),
      )
      if common_ans is Exited(code=0, stdout~, ..) {
        let c = stdout.trim().to_owned()
        if !c.is_empty() {
          repo_identity = "git:\{c}"
        }
      }
      let sym_ans = self.machine.run(
        @core.ToolCall(
          program=@core.ToolName::git(),
          args=["symbolic-ref", "--quiet", "HEAD"],
          cwd=phys_ws,
        ),
      )
      if sym_ans is Exited(code=0, stdout~, ..) {
        match stdout.trim().strip_prefix("refs/heads/") {
          Some(b) => branch = Some(b.to_owned())
          None => ()
        }
      }
    }
  }
  let (gen, _) = self.peek_workspace_generation(ws_ref.workspace)
  {
    project: ws_ref.project,
    workspace: ws_ref.workspace,
    registered_root: ws_folder.to_string(),
    physical_root: phys_ws.to_string(),
    repo_identity,
    branch,
    head_tip,
    workspace_generation: gen.to_int64(),
  }
}

///|
fn loaded_document_exists_at(
  loaded : @core.LoadedWorkspaceProducts,
  bundle_dir : String,
  document_path : String,
) -> Bool {
  let norm_bundle = bundle_dir.trim().to_owned()
  let norm_doc = match @core.normalize_product_bundle_doc_path(document_path) {
    Ok(p) => p
    Err(_) => document_path.trim().to_owned()
  }
  for entry in loaded.bundles {
    if entry.stable_label == norm_bundle {
      for f in entry.files {
        if f.0 == norm_doc {
          return true
        }
      }
    }
  }
  false
}

///|
/// Enforces a `ProductPreviewPrecondition` against fresh workspace binding and
/// freshly loaded product bundles + raw fingerprints (`CHECK-1`, task 3.6).
pub fn verify_product_preview_precondition(
  precondition : @app.ProductPreviewPrecondition,
  current_binding : @app.WorkspaceBindingStamp,
  loaded : @core.LoadedWorkspaceProducts,
  raw_fingerprints : Map[(@okf.BundleLabel, String), String],
  mode~ : @app.ProductSaveMode? = None,
  allow_occupied_create~ : Bool = false,
) -> Result[Unit, String] {
  if current_binding != precondition.binding {
    return Err(
      "Workspace binding changed since Assist form preview (project, branch, head, or workspace generation no longer matches).",
    )
  }
  match (mode, precondition.destination) {
    (
      Some(Create(draft)),
      CreateDestination(bundle_dir~, document_path~, bootstrap_bundle~, ..),
    ) => {
      let norm_draft_doc = match
        @core.normalize_product_bundle_doc_path(draft.document_path) {
        Ok(p) => p
        Err(msg) => return Err(msg)
      }
      let norm_pre_doc = match
        @core.normalize_product_bundle_doc_path(document_path) {
        Ok(p) => p
        Err(msg) => return Err(msg)
      }
      if draft.bundle_dir.trim().to_owned() != bundle_dir.trim().to_owned() ||
        norm_draft_doc != norm_pre_doc ||
        draft.bootstrap_bundle != bootstrap_bundle {
        return Err(
          "Create preview request destination does not match precondition destination.",
        )
      }
    }
    (
      Some(Update(patch)),
      UpdateDestination(bundle_label~, document_path~, expected_fingerprint~),
    ) => {
      let norm_patch_doc = match
        @core.normalize_product_bundle_doc_path(patch.document_path) {
        Ok(p) => p
        Err(msg) => return Err(msg)
      }
      let norm_pre_doc = match
        @core.normalize_product_bundle_doc_path(document_path) {
        Ok(p) => p
        Err(msg) => return Err(msg)
      }
      if patch.bundle_label != bundle_label ||
        norm_patch_doc != norm_pre_doc ||
        patch.expected_fingerprint != expected_fingerprint {
        return Err(
          "Update preview request destination does not match precondition destination.",
        )
      }
    }
    (Some(_), _) =>
      return Err(
        "Preview request mode does not match precondition destination mode.",
      )
    (None, _) => ()
  }
  match precondition.destination {
    CreateDestination(
      bundle_dir~,
      document_path~,
      bootstrap_bundle~,
      bundle_exists~,
      document_exists~,
    ) => {
      let cur_bundle_exists = loaded.writable_bundles
        .iter()
        .any(b => b == bundle_dir.trim().to_owned())
      if cur_bundle_exists != bundle_exists {
        return Err(
          "Create destination bundle '\{bundle_dir}' existence changed during review (expected exists=\{bundle_exists}, current exists=\{cur_bundle_exists}).",
        )
      }
      if !cur_bundle_exists && !bootstrap_bundle {
        return Err(
          "Create destination bundle '\{bundle_dir}' does not exist and bootstrap_bundle is false.",
        )
      }
      let cur_doc_exists = loaded_document_exists_at(
        loaded, bundle_dir, document_path,
      )
      if cur_doc_exists != document_exists {
        return Err(
          "Create destination path '\{bundle_dir}:\{document_path}' changed during review (newly occupied or removed).",
        )
      }
      if cur_doc_exists && !allow_occupied_create {
        return Err(
          "Create destination path '\{bundle_dir}:\{document_path}' is already occupied.",
        )
      }
      Ok(())
    }
    UpdateDestination(bundle_label~, document_path~, expected_fingerprint~) => {
      let norm_doc = match
        @core.normalize_product_bundle_doc_path(document_path) {
        Ok(p) => p
        Err(msg) => return Err(msg)
      }
      let mut found_entry : @core.LoadedProductBundleEntry? = None
      for entry in loaded.bundles {
        if entry.stable_label == bundle_label {
          found_entry = Some(entry)
          break
        }
      }
      let entry = match found_entry {
        Some(e) => e
        None =>
          return Err(
            "Target bundle '\{bundle_label}' is no longer present in the workspace.",
          )
      }
      if !(entry.source.container is Workspace) ||
        entry.source.access is ReadOnly {
        return Err("Target bundle '\{bundle_label}' is read-only.")
      }
      let key = (entry.label, norm_doc)
      let current_fp = match raw_fingerprints.get(key) {
        Some(fp) => Some(fp)
        None => loaded.text_fingerprints.get(key)
      }
      match current_fp {
        None =>
          Err(
            "Target product document '\{bundle_label}:\{norm_doc}' no longer exists.",
          )
        Some(fp) if fp != expected_fingerprint =>
          Err(
            "Target product document '\{bundle_label}:\{norm_doc}' changed on disk during review (expected '\{expected_fingerprint}', current '\{fp}').",
          )
        Some(_) => Ok(())
      }
    }
  }
}

///|
/// Loads fresh workspace products + raw fingerprints (bypassing stale cache).
async fn App::load_fresh_workspace_products(
  self : App,
  ws_ref : @app.WorkspaceRef,
  ws_folder : @core.FolderPath,
) -> (@core.LoadedWorkspaceProducts, Map[(@okf.BundleLabel, String), String]) noraise {
  let rt = self.in_process_analysis_runtime(ws_ref.workspace)
  let cfg = answer(
    @core.load_workspace_mounts(
      Some(ws_ref.workspace),
      Some(ws_folder),
      rt.host_env,
    ),
    rt.machine,
  )
  rt.cache.load_workspace_products_cached(
    workspace_id=ws_ref.workspace,
    ws_root=ws_folder,
    adapters=rt.source_adapters,
    providers=rt.mount_providers,
    mounts=cfg.mounts,
    problems=cfg.source_problems(),
    plan=cfg.plan,
    generation=rt.generation,
    force_rehash=true,
    machine=rt.machine,
  )
}

///|
/// Prepares a frozen in-memory `AssistForm` turn: verifies FORM-2 eligibility,
/// collects bounded `CTX-1` workspace evidence, enriches `RDF-1` field
/// descriptions, packs the 64 KiB stdin-only context packet, and captures the
/// initial `WorkspaceBindingStamp` (`FORM-2`, `CTX-1`, `RDF-1`, `TURN-1`).
async fn App::prepare_assist_form_turn(
  self : App,
  form : @app.ProductFormTarget,
  ws_ref : @app.WorkspaceRef,
  ws_folder : @core.FolderPath,
  workspace_id : String,
  user_prompt : @agents_core.PromptText,
  scratch : VerifiedAssistScratch,
) -> (@agents_core.ContextPacket, FormAssistTurnSnapshot) raise Refusal {
  let binding = self.capture_workspace_binding_stamp(ws_ref, ws_folder)
  let (loaded, raw_fps) = self.load_fresh_workspace_products(ws_ref, ws_folder)
  let ws_products = @core.project_loaded_workspace_products(
    ws_ref.workspace,
    loaded,
    raw_fingerprints=raw_fps,
  )
  let report : @app.ProductsReport = match ws_products {
    Available(r) => r
    Unavailable(msg) =>
      raise Refusal("Workspace products are unavailable: \{msg}")
  }
  let stored_baseline : @core.StoredProductFormBaseline? = match form.mode {
    CreateForm(..) => None
    UpdateForm(kind~, patch~) =>
      Some(
        @core.find_stored_product_baseline(
          report,
          kind~,
          bundle_label=patch.bundle_label,
          document_path=patch.document_path,
        ) catch {
          err => raise Refusal(err.message())
        },
      )
  }
  let eligibility = @core.compute_product_form_eligibility(
    form,
    stored=stored_baseline,
    writable_bundles=report.writable_bundles,
  ) catch {
    err => raise Refusal(err.message())
  }
  let default_destination : @app.ProductDestinationExpectation = match
    form.mode {
    CreateForm(..) => {
      let orig = match eligibility.original_create_placement {
        Some(o) => o
        None => raise Refusal("Create form placement could not be resolved.")
      }
      CreateDestination(
        bundle_dir=orig.bundle_dir,
        document_path=orig.document_path,
        bootstrap_bundle=orig.bootstrap_bundle,
        bundle_exists=orig.bundle_exists,
        document_exists=loaded_document_exists_at(
          loaded,
          orig.bundle_dir,
          orig.document_path,
        ),
      )
    }
    UpdateForm(patch~, ..) =>
      UpdateDestination(
        bundle_label=patch.bundle_label,
        document_path=patch.document_path,
        expected_fingerprint=patch.expected_fingerprint,
      )
  }
  // Reuse workspace dictionary & intent loaders (failing open if unavailable).
  let dict_opt : @app.WorkspaceDictionary? = Some(
    self.list_workspace_dictionary(ws_ref),
  ) catch {
    _ => None
  }
  let intent_opt : @app.WorkspaceIntent? = Some(
    self.analysis_executor().list_workspace_intent(ws_ref),
  ) catch {
    _ => None
  }
  let phys_ws = match self.machine.real_path(ws_folder) {
    Resolved(r) => r
    _ => ws_folder
  }
  // Collect bounded evidence from permitted mounts (reusing already-discovered
  // mount files without walking outside permitted roots).
  let mounts : Array[@core.PermittedMountEvidenceSource] = []
  for entry in loaded.bundles {
    if entry.source.container is Mount(_) {
      let rels : Array[String] = []
      for f in entry.files {
        let p = f.0.trim().to_owned()
        let rel = if p.has_prefix("/") { p[1:].to_owned() } else { p }
        if !rel.is_empty() {
          rels.push(rel)
        }
      }
      if !rels.is_empty() {
        let root_fp = match self.machine.real_path(entry.source.path) {
          Resolved(r) => r
          _ => entry.source.path
        }
        mounts.push({
          mount_name: entry.source.name.to_string(),
          physical_root: root_fp,
          rel_paths: ReadOnlyArray::from_array(rels),
        })
      }
    }
  }
  let collected = match
    collect_form_assist_evidence(
      {
        eligibility,
        workspace_physical_root: phys_ws,
        excluded_physical_roots: [
          scratch.verified_store_dir,
          scratch.safe_scratch_dir,
        ],
        products_report: Some(report),
        loaded_products: Some(loaded),
        dictionary: dict_opt,
        intent: intent_opt,
        mounts: ReadOnlyArray::from_array(mounts),
        repo_context_paths: @core.default_repo_evidence_paths,
        max_candidates: @core.max_form_assist_candidates,
        max_excerpt_bytes: @core.max_form_assist_excerpt_bytes,
        max_total_read_bytes: @core.max_form_assist_total_read_bytes,
      },
      self.machine,
    ) {
    Ok(c) => c
    Err(Cancelled) =>
      raise Refusal("Assist form evidence collection was cancelled.")
  }
  let field_descriptions = @core.project_form_field_rdf_descriptions(
    eligibility, dict_opt,
  )
  let packet = @core.pack_form_assist_context(
    eligibility,
    user_prompt=user_prompt.as_string(),
    candidates=collected.candidates,
    collector_omissions=collected.omissions,
    field_descriptions~,
  ) catch {
    err => raise Refusal(err.message())
  }
  let live_prompt = @agents_core.PromptText(packet.prompt_body) catch {
    err =>
      raise Refusal(
        "Invalid Assist form packet prompt: \{@debug.to_string(err)}",
      )
  }
  let action_id = @agents_core.ActionId("assist-form") catch {
    _ => abort("assist-form is valid")
  }
  let live_ctx = @agents_core.ContextPacket(
    action_id~,
    target=@agents_core.SubjectRef::Workspace(workspace_id~),
    prompt=live_prompt,
    system_context=@core.assist_form_static_system_context,
    output_schema=Some(@core.assist_form_static_answer_schema()),
  )
  let target_label = derive_assist_form_target_label(form.mode, stored_baseline)
  let snap : FormAssistTurnSnapshot = {
    form,
    ws_ref,
    ws_folder,
    binding,
    eligibility,
    packet,
    default_destination,
    target_label,
    scratch,
  }
  (live_ctx, snap)
}

///|
/// Builds an authoritative `ProductFormAssistOutcome` for a completed
/// `AssistForm` turn (`CHECK-1`, task 3.5). Executes outside the session lock,
/// rechecks workspace binding + raw file fingerprint + candidate preview
/// without writing any file.
async fn App::verify_assist_form_turn_outcome(
  self : App,
  snap : FormAssistTurnSnapshot,
  outcome : @agents_core.TurnOutcome,
) -> (String, @app.ProductFormAssistOutcome) noraise {
  let make_outcome = (status : @app.ProductFormOutcomeStatus) => {
    let out : @app.ProductFormAssistOutcome = {
      version: @app.product_form_outcome_version,
      workspace: snap.form.workspace,
      form_id: snap.form.form_id,
      revision: snap.form.revision,
      binding: snap.binding,
      expected_fingerprint: snap.eligibility.stored_fingerprint,
      default_destination: snap.default_destination,
      sources: snap.packet.sources,
      omissions: snap.packet.omissions,
      status,
    }
    out
  }
  // 1. Decode strict `ProductFormCandidateAnswer` from turn's structured output.
  let answer : @app.ProductFormCandidateAnswer = match
    outcome.structured_output() {
    Some(json) =>
      @json.from_json(json) catch {
        err => {
          let msg = "Assist form returned an invalid structured answer: \{err}"
          return (
            msg,
            make_outcome(
              Refused(code="invalid_answer", message=msg, findings=[]),
            ),
          )
        }
      }
    None => {
      let msg = "Assist form turn completed without a verified structured answer."
      return (
        msg,
        make_outcome(Refused(code="missing_answer", message=msg, findings=[])),
      )
    }
  }
  if answer.suggestions.is_empty() {
    let msg = match answer.note {
      Some(n) if !n.trim().is_empty() => n.trim().to_owned()
      _ => "No grounded suggestions were proposed for the eligible fields."
    }
    return (msg, make_outcome(NoSuggestions(message=msg)))
  }
  // 2. Reload fresh workspace state & recheck workspace binding + target freshness.
  let fresh_binding = self.capture_workspace_binding_stamp(
    snap.ws_ref,
    snap.ws_folder,
  )
  let (fresh_loaded, fresh_fps) = self.load_fresh_workspace_products(
    snap.ws_ref,
    snap.ws_folder,
  )
  // 3. Verify every suggestion against FORM-2 and overlay onto baseline.
  let overlay = @core.verify_and_overlay_form_suggestions(
    snap.eligibility,
    answer,
    allowed_source_ids=snap.packet.allowed_source_ids,
    writable_bundles=fresh_loaded.writable_bundles,
    document_exists_at=(b, d) => loaded_document_exists_at(fresh_loaded, b, d),
  ) catch {
    err => {
      let msg = err.message()
      return (
        msg,
        make_outcome(
          Refused(code="invalid_suggestions", message=msg, findings=[]),
        ),
      )
    }
  }
  // 4. Recheck workspace binding, original target state, and any proposed
  // placement destination before releasing suggestions. When a proposed create
  // title moves away from an occupied blank-title fallback path, check that the
  // fallback state has not drifted while enforcing unoccupied existence on the
  // proposed destination.
  let proposed_moves_destination = match overlay.placement_impact {
    Some(pi) => pi.changes_destination
    None => false
  }
  match
    verify_product_preview_precondition(
      { binding: snap.binding, destination: snap.default_destination, },
      fresh_binding,
      fresh_loaded,
      fresh_fps,
      allow_occupied_create=proposed_moves_destination,
    ) {
    Err(msg) =>
      return (
        msg,
        make_outcome(Refused(code="stale_target", message=msg, findings=[])),
      )
    Ok(_) => ()
  }
  if overlay.placement_impact is Some(pi) {
    match
      verify_product_preview_precondition(
        { binding: snap.binding, destination: pi.proposed_precondition, },
        fresh_binding,
        fresh_loaded,
        fresh_fps,
      ) {
      Err(msg) =>
        return (
          msg,
          make_outcome(Refused(code="stale_target", message=msg, findings=[])),
        )
      Ok(_) => ()
    }
  }
  // 5. Check missing required input (e.g. create form still has blank title).
  if overlay.candidate_save_mode is Create(draft) &&
    draft.title.trim().is_empty() {
    let msg = "Enter a resource title before previewing and accepting suggestions."
    return (
      msg,
      make_outcome(
        MissingInput(missing_fields=[Title], findings=[], message=msg),
      ),
    )
  }
  // 6. Run full ProductProfile preview in memory (zero file writes!).
  let preview = @core.preview_product_draft_against_loaded(
    fresh_loaded,
    overlay.candidate_save_mode,
  )
  match preview {
    Unavailable(msg) =>
      (
        msg,
        make_outcome(
          Refused(code="preview_unavailable", message=msg, findings=[]),
        ),
      )
    Available(findings~, ..) => {
      let has_blocking_error = findings.iter().any(f => f.severity is Error)
      if has_blocking_error {
        let msg = "Candidate failed ProductProfile validation with blocking findings."
        (
          msg,
          make_outcome(
            Refused(code="blocking_findings", message=msg, findings~),
          ),
        )
      } else {
        let count = overlay.suggestions.length()
        let warn_count = findings.length()
        let msg = if warn_count > 0 {
          "\{count} verified suggestion(s) ready for review (\{warn_count} warning(s))."
        } else {
          "\{count} verified suggestion(s) ready for review."
        }
        (
          msg,
          make_outcome(
            SuggestionsReady(
              suggestions=overlay.suggestions,
              findings~,
              placement_impact=overlay.placement_impact,
            ),
          ),
        )
      }
    }
  }
}
