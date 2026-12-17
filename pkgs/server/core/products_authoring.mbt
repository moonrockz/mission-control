// Pure four-target product authoring path validation, trash manifest/gitignore
// codecs, DTO-to-OKF conversion, active-children snapshots, and in-memory
// draft preview overlay (design SRV-BIN-1, SRV-AUTH-1, OKF-PROD-1).

///|
/// Current schema version of `.mission-control/trash/manifest.json`.
pub let product_trash_manifest_version : Int32 = 1

///|
/// Maximum allowed size of `.mission-control/trash/manifest.json` (4 MiB).
pub let max_product_trash_manifest_bytes : Int32 = 4_194_304

///|
/// Maximum allowed size of a single product Markdown payload file (2 MiB).
pub let max_product_authoring_file_bytes : Int32 = 2_097_152

///|
/// Parses and validates a workspace-relative Markdown document path for product
/// authoring or Recycle Bin records using the strictest cross-platform rules:
/// - `AuthoringRelPath(raw, Platform::Windows)` (rejects control chars, NUL,
///   backslashes, drive letters, colons/ADS, `..`/`.`, `.git`/`.git.`/`GIT~1`,
///   Windows reserved device names `CON`/`NUL`/`COM1`..`LPT9`, and trailing
///   dots or spaces)
/// - rejects any `.`-prefixed path segment at any depth (e.g. `kb/.hidden/p.md`)
/// - requires `.md` extension (case-insensitive)
/// - rejects `index.md` or `log.md` as the final filename (case-insensitive).
pub fn parse_product_authoring_rel_path(
  raw : String,
) -> Result[AuthoringRelPath, String] {
  let clean = AuthoringRelPath(raw, Windows) catch {
    err => return Err(err.message())
  }
  let segs = clean.as_str().split("/").map(s => s.to_owned()).collect()
  if segs.is_empty() {
    return Err("Path cannot be empty.")
  }
  for seg in segs {
    if seg.has_prefix(".") {
      return Err(
        "Refused path '\{raw}': hidden dot-prefixed segment '\{seg}' is not allowed.",
      )
    }
  }
  let last = segs[segs.length() - 1]
  let last_lower = last.to_lower()
  if !last_lower.has_suffix(".md") || last_lower == ".md" {
    return Err("Refused path '\{raw}': file must have a `.md` extension.")
  }
  if last_lower == "index.md" || last_lower == "log.md" {
    return Err(
      "Refused path '\{raw}': '\{last}' is reserved for OKF bundle index or log files.",
    )
  }
  Ok(clean)
}

///|
/// Validates a workspace-relative bundle directory label (`"."` for the
/// workspace root, or a portable relative folder path with no leading slash,
/// no backslashes, no dot-prefixed segments, and passing
/// `AuthoringRelPath(..., Windows)`).
pub fn parse_product_bundle_dir(raw : String) -> Result[String, String] {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() || trimmed == "." {
    return Ok(".")
  }
  if trimmed.has_prefix("/") || trimmed.contains("\\") {
    return Err(
      "Refused bundle directory '\{raw}': must be a relative POSIX path without a leading slash or backslash.",
    )
  }
  let stripped = trimmed.trim_end(chars="/").to_owned()
  if stripped.is_empty() || stripped == "." {
    return Ok(".")
  }
  let clean = AuthoringRelPath(stripped, Windows) catch {
    err => return Err(err.message())
  }
  for seg in clean.as_str().split("/") {
    if seg.has_prefix(".") {
      return Err(
        "Refused bundle directory '\{raw}': hidden dot-prefixed segment '\{seg}' is not allowed.",
      )
    }
  }
  Ok(clean.as_str())
}

///|
/// Normalizes a bundle-internal document path (leading `/`, validated POSIX
/// segments, `.md` extension, non-`index.md`/`log.md`).
pub fn normalize_product_bundle_doc_path(
  raw : String,
) -> Result[String, String] {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return Err("Document path cannot be empty.")
  }
  let stripped = trimmed.trim_start(chars="/").to_owned()
  match parse_product_authoring_rel_path(stripped) {
    Ok(clean) => Ok("/" + clean.as_str())
    Err(msg) => Err(msg)
  }
}

///|
/// Joins a bundle label (`"."` for root bundle or `"kb/billing"`) and a
/// bundle-relative document path (`"/product.md"` or `"product.md"`) into a
/// validated workspace-relative `AuthoringRelPath`.
pub fn join_bundle_and_doc_rel(
  bundle_label : String,
  doc_path : String,
) -> Result[AuthoringRelPath, String] {
  let bdir = match parse_product_bundle_dir(bundle_label) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let dpath = match normalize_product_bundle_doc_path(doc_path) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let doc_rel = dpath[1:].to_owned()
  let full = if bdir == "." { doc_rel } else { "\{bdir}/\{doc_rel}" }
  parse_product_authoring_rel_path(full)
}

///|
/// Joins a bundle directory label (`"."` or `"kb/billing"`) and `"index.md"`
/// into a validated workspace-relative `AuthoringRelPath` (allowing `index.md`
/// for bundle bootstrap).
pub fn bundle_index_rel_path(
  bundle_label : String,
) -> Result[AuthoringRelPath, String] {
  let bdir = match parse_product_bundle_dir(bundle_label) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let full = if bdir == "." { "index.md" } else { "\{bdir}/index.md" }
  let clean = AuthoringRelPath(full, Windows) catch {
    err => return Err(err.message())
  }
  Ok(clean)
}

///|
/// Resolves a bundle-relative or document-relative path string (such as a
/// linked charter or requirements path) against `(bundle_label, source_doc_path)`
/// into `(normalized_bundle_doc_path, workspace_relative_path)`.
pub fn resolve_bundle_file_ref(
  bundle_label : String,
  source_doc_path : String,
  raw_ref : String,
) -> Result[(String, AuthoringRelPath), String] {
  let trimmed = raw_ref.trim().to_owned()
  if trimmed.is_empty() {
    return Err("Referenced file path cannot be empty.")
  }
  if trimmed.contains("\\") {
    return Err(
      "Refused path '\{raw_ref}': backslashes are not allowed in OKF path references.",
    )
  }
  let candidate = if trimmed.has_prefix("/") {
    trimmed[1:].to_owned()
  } else {
    // Resolve relative to the source document's directory within the bundle.
    let norm_src = match normalize_product_bundle_doc_path(source_doc_path) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    let src_rel = norm_src[1:].to_owned()
    let dir_parts : Array[String] = match src_rel.rev_find("/") {
      Some(idx) => src_rel[:idx].split("/").map(s => s.to_owned()).collect()
      None => []
    }
    for seg in trimmed.split("/") {
      if seg.is_empty() || seg == "." {
        continue
      } else if seg == ".." {
        if dir_parts.is_empty() {
          return Err(
            "Referenced path '\{raw_ref}' escapes the target OKF bundle.",
          )
        }
        ignore(dir_parts.pop())
      } else {
        dir_parts.push(seg.to_owned())
      }
    }
    dir_parts.join("/")
  }
  let norm_doc = match normalize_product_bundle_doc_path(candidate) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let ws_rel = match join_bundle_and_doc_rel(bundle_label, norm_doc) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  Ok((norm_doc, ws_rel))
}

///|
/// Typed error raised when parsing a Recycle Bin entry ID or manifest fails.
#derive(Eq, Debug)
pub(all) suberror TrashManifestError {
  InvalidJson(String)
  InvalidVersion(String)
  InvalidEntryId(String)
  DuplicateEntryId(String)
  InvalidField(String)
  InvalidPath(String)
  InvalidFingerprint(String)
}

///|
pub extend TrashManifestError with Eq::{not_equal, equal}

///|
pub extend TrashManifestError with @debug.Debug::{to_repr}

///|
/// Plain-English message for a `TrashManifestError`.
pub fn TrashManifestError::message(self : TrashManifestError) -> String {
  match self {
    InvalidJson(m)
    | InvalidVersion(m)
    | InvalidEntryId(m)
    | DuplicateEntryId(m)
    | InvalidField(m)
    | InvalidPath(m)
    | InvalidFingerprint(m) => m
  }
}

///|
/// Validated 26-character lowercase Crockford Base32 ULID identifying one
/// Recycle Bin entry (`^[0-9a-hjkmnp-tv-z]{26}$`).
#derive(Eq, Debug)
pub struct TrashEntryId {
  priv raw : String
}

///|
pub extend TrashEntryId with Eq::{not_equal, equal}

///|
pub extend TrashEntryId with @debug.Debug::{to_repr}

///|
/// Parses a 26-character lowercase Crockford Base32 ULID, raising
/// `TrashManifestError::InvalidEntryId` when malformed.
pub fn TrashEntryId::TrashEntryId(
  id : String,
) -> TrashEntryId raise TrashManifestError {
  if id.length() != 26 {
    raise InvalidEntryId(
      "Invalid ULID '\{id}' (must be 26 lowercase Crockford Base32 characters).",
    )
  }
  for ch in id {
    let ok = (ch >= '0' && ch <= '9') ||
      (ch >= 'a' && ch <= 'h') ||
      ch == 'j' ||
      ch == 'k' ||
      ch == 'm' ||
      ch == 'n' ||
      (ch >= 'p' && ch <= 't') ||
      (ch >= 'v' && ch <= 'z')
    if !ok {
      raise InvalidEntryId(
        "Invalid ULID '\{id}' (must be 26 lowercase Crockford Base32 characters).",
      )
    }
  }
  { raw: id, }
}

///|
/// Returns the canonical string form of a `TrashEntryId`.
pub fn TrashEntryId::as_str(self : TrashEntryId) -> String {
  self.raw
}

///|
/// Returns `true` iff `id` parses as a valid `TrashEntryId`.
pub fn is_valid_trash_ulid(id : String) -> Bool {
  try {
    ignore(TrashEntryId(id))
    true
  } catch {
    _ => false
  }
}

///|
/// One file record stored inside `.mission-control/trash/manifest.json`.
#derive(Eq, Debug)
pub(all) struct TrashFileManifestRecord {
  original_path : String
  payload_path : String
  fingerprint : String
}

///|
/// One trashed product/suite/component entry in
/// `.mission-control/trash/manifest.json`.
#derive(Eq, Debug)
pub(all) struct TrashEntryManifestRecord {
  id : String
  kind : @app.ProductResourceKind
  title : String
  bundle_label : String
  document_path : String
  was_archived : Bool
  trashed_at : String
  files : ReadOnlyArray[TrashFileManifestRecord]
}

///|
/// Validated version 1 `.mission-control/trash/manifest.json` model.
#derive(Eq, Debug)
pub(all) struct TrashManifest {
  version : Int32
  entries : ReadOnlyArray[TrashEntryManifestRecord]
}

///|
/// Empty version 1 `TrashManifest`.
pub fn TrashManifest::empty() -> TrashManifest {
  { version: product_trash_manifest_version, entries: [], }
}

///|
fn json_req_string(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[String, String] {
  match obj.get(key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err("Field '\{key}' in \{ctx} must be a string.")
    None => Err("Missing required field '\{key}' in \{ctx}.")
  }
}

///|
fn json_req_bool(
  obj : Map[String, Json],
  key : String,
  ctx : String,
) -> Result[Bool, String] {
  match obj.get(key) {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    Some(_) => Err("Field '\{key}' in \{ctx} must be a boolean.")
    None => Err("Missing required field '\{key}' in \{ctx}.")
  }
}

///|
/// Parses and strictly validates `.mission-control/trash/manifest.json` text
/// (design `SRV-BIN-1`). Rejects unknown versions, invalid ULIDs, duplicate
/// entry IDs, invalid `original_path`s (including traversal, dot segments,
/// Windows reserved names, non-`.md`), tampered `payload_path`s, or malformed
/// fingerprints.
pub fn parse_and_validate_trash_manifest(
  text : String,
) -> Result[TrashManifest, String] {
  let root = @json.parse(text) catch {
    err => return Err("Trash manifest is not valid JSON: \{err}")
  }
  guard root is Object(obj) else {
    return Err("Trash manifest root must be a JSON object.")
  }
  let version = match obj.get("version") {
    Some(Number(n, ..)) => {
      let v = n.to_int()
      if v.to_double() != n {
        return Err("Trash manifest version must be an integer.")
      }
      v
    }
    _ => return Err("Trash manifest missing integer 'version'.")
  }
  if version != product_trash_manifest_version {
    return Err(
      "Unsupported trash manifest version \{version} (expected \{product_trash_manifest_version}).",
    )
  }
  let raw_entries = match obj.get("entries") {
    Some(Array(items)) => items
    _ => return Err("Trash manifest missing 'entries' array.")
  }
  let entries : Array[TrashEntryManifestRecord] = []
  let seen_ids : Map[String, Unit] = Map([])
  for idx, item in raw_entries {
    let ctx = "entries[\{idx}]"
    guard item is Object(eobj) else {
      return Err("Trash manifest \{ctx} must be a JSON object.")
    }
    let id = match json_req_string(eobj, "id", ctx) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    if !is_valid_trash_ulid(id) {
      return Err(
        "Trash manifest \{ctx} has invalid ULID '\{id}' (must be 26 lowercase Crockford Base32 characters).",
      )
    }
    if seen_ids.contains(id) {
      return Err("Trash manifest contains duplicate entry id '\{id}'.")
    }
    seen_ids[id] = ()
    let kind_str = match json_req_string(eobj, "kind", ctx) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    let kind : @app.ProductResourceKind = match kind_str {
      "Product" => Product
      "Suite" => Suite
      "Component" => Component
      _ => return Err("Trash manifest \{ctx} has unknown kind '\{kind_str}'.")
    }
    let title = match json_req_string(eobj, "title", ctx) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    let bundle_label = match json_req_string(eobj, "bundle_label", ctx) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    match parse_product_bundle_dir(bundle_label) {
      Ok(_) => ()
      Err(msg) =>
        return Err("Trash manifest \{ctx} invalid bundle_label: \{msg}")
    }
    let document_path = match json_req_string(eobj, "document_path", ctx) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    match normalize_product_bundle_doc_path(document_path) {
      Ok(_) => ()
      Err(msg) =>
        return Err("Trash manifest \{ctx} invalid document_path: \{msg}")
    }
    let was_archived = match json_req_bool(eobj, "was_archived", ctx) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    let trashed_at = match json_req_string(eobj, "trashed_at", ctx) {
      Ok(v) => v
      Err(msg) => return Err(msg)
    }
    if trashed_at.trim().is_empty() {
      return Err("Trash manifest \{ctx} has empty 'trashed_at'.")
    }
    let raw_files = match eobj.get("files") {
      Some(Array(fs)) => fs
      _ => return Err("Trash manifest \{ctx} missing 'files' array.")
    }
    if raw_files.is_empty() {
      return Err("Trash manifest \{ctx} must record at least one trashed file.")
    }
    let files : Array[TrashFileManifestRecord] = []
    for fidx, fitem in raw_files {
      let fctx = "\{ctx}.files[\{fidx}]"
      guard fitem is Object(fobj) else {
        return Err("Trash manifest \{fctx} must be a JSON object.")
      }
      let orig_raw = match json_req_string(fobj, "original_path", fctx) {
        Ok(v) => v
        Err(msg) => return Err(msg)
      }
      let orig_clean = match parse_product_authoring_rel_path(orig_raw) {
        Ok(v) => v
        Err(msg) =>
          return Err("Trash manifest \{fctx} invalid original_path: \{msg}")
      }
      if orig_clean.as_str() != orig_raw {
        return Err(
          "Trash manifest \{fctx} original_path '\{orig_raw}' is not in canonical POSIX form.",
        )
      }
      let payload_path = match json_req_string(fobj, "payload_path", fctx) {
        Ok(v) => v
        Err(msg) => return Err(msg)
      }
      let expected_payload = "entries/\{id}/\{fidx}.md"
      if payload_path != expected_payload {
        return Err(
          "Trash manifest \{fctx} payload_path '\{payload_path}' does not match expected '\{expected_payload}'.",
        )
      }
      let fingerprint = match json_req_string(fobj, "fingerprint", fctx) {
        Ok(v) => v
        Err(msg) => return Err(msg)
      }
      if !fingerprint.has_prefix("fnv1a64:") || fingerprint.length() <= 8 {
        return Err(
          "Trash manifest \{fctx} has invalid fingerprint '\{fingerprint}'.",
        )
      }
      files.push({ original_path: orig_raw, payload_path, fingerprint, })
    }
    entries.push({
      id,
      kind,
      title,
      bundle_label,
      document_path,
      was_archived,
      trashed_at,
      files: ReadOnlyArray::from_array(files),
    })
  }
  Ok({ version, entries: ReadOnlyArray::from_array(entries), })
}

///|
/// Encodes a `TrashManifest` as deterministic UTF-8 JSON text with trailing LF.
pub fn encode_trash_manifest(manifest : TrashManifest) -> String {
  let wire_entries : Array[Json] = []
  for e in manifest.entries {
    let wire_files : Array[Json] = []
    for f in e.files {
      wire_files.push(
        Json::object({
          "original_path": Json::string(f.original_path),
          "payload_path": Json::string(f.payload_path),
          "fingerprint": Json::string(f.fingerprint),
        }),
      )
    }
    wire_entries.push(
      Json::object({
        "id": Json::string(e.id),
        "kind": Json::string(e.kind.wire_name()),
        "title": Json::string(e.title),
        "bundle_label": Json::string(e.bundle_label),
        "document_path": Json::string(e.document_path),
        "was_archived": Json::boolean(e.was_archived),
        "trashed_at": Json::string(e.trashed_at),
        "files": Json::array(wire_files),
      }),
    )
  }
  let root = Json::object({
    "version": Json::number(manifest.version.to_double()),
    "entries": Json::array(wire_entries),
  })
  root.stringify(indent=2) + "\n"
}

///|
/// Converts a validated `TrashManifest` into deterministically ordered wire
/// `TrashedProductEntry` items (newest `trashed_at` first, then `id`).
pub fn trash_entries_to_wire(
  manifest : TrashManifest,
) -> ReadOnlyArray[@app.TrashedProductEntry] {
  let out : Array[@app.TrashedProductEntry] = []
  for e in manifest.entries {
    let files : Array[@app.TrashedFileRecord] = []
    for f in e.files {
      files.push({ original_path: f.original_path, fingerprint: f.fingerprint, })
    }
    out.push({
      id: e.id,
      kind: e.kind,
      title: e.title,
      bundle_label: e.bundle_label,
      document_path: e.document_path,
      was_archived: e.was_archived,
      trashed_at: e.trashed_at,
      files: ReadOnlyArray::from_array(files),
    })
  }
  out.sort_by(@app.TrashedProductEntry::compare)
  ReadOnlyArray::from_array(out)
}

///|
/// Line-exact check for `.mission-control/.gitignore` (design `SRV-BIN-1`):
/// trims `\r`, ignores `#` comments and blank lines, and tracks active ignore
/// lines (`trash/`, `/trash/`, `trash`) versus later negation lines
/// (`!trash/`, `!/trash/`, `!trash`).
pub fn gitignore_ignores_trash(content : String) -> Bool {
  let mut ignored = false
  for raw_line in content.split("\n") {
    let line = raw_line.trim_end(chars="\r").to_owned()
    let trimmed = line.trim().to_owned()
    if trimmed.is_empty() || trimmed.has_prefix("#") {
      continue
    }
    if trimmed == "trash/" || trimmed == "/trash/" || trimmed == "trash" {
      ignored = true
    } else if trimmed == "!trash/" ||
      trimmed == "!/trash/" ||
      trimmed == "!trash" {
      ignored = false
    }
  }
  ignored
}

///|
/// Returns `.mission-control/.gitignore` content guaranteed to ignore `trash/`.
/// Leaves existing content byte-for-byte unchanged when `trash/` is already
/// effectively ignored.
pub fn ensure_gitignore_ignores_trash(content : String) -> String {
  if gitignore_ignores_trash(content) {
    return content
  }
  if content.is_empty() {
    "trash/\n"
  } else if content.has_suffix("\n") {
    content + "trash/\n"
  } else {
    content + "\ntrash/\n"
  }
}

///|
/// Maps a wire `ProductResourceKind` to `@product.ProductAuthoringKind`.
pub fn authoring_kind_of(
  kind : @app.ProductResourceKind,
) -> @product.ProductAuthoringKind {
  match kind {
    Product => Product
    Suite => ProductSuite
    Component => Component
  }
}

///|
/// Canonical YAML scalar for `@app.VersioningStrategy`.
pub fn versioning_strategy_text(strategy : @app.VersioningStrategy) -> String {
  strategy.label()
}

///|
/// Canonical YAML scalar for `@app.ProductLifecycle`.
pub fn product_lifecycle_text(lifecycle : @app.ProductLifecycle) -> String {
  lifecycle.label()
}

///|
/// Maps a `@app.ConnectionDraft` to `@product.ConnectionSpec`, computing a
/// portable `PathRef` for `Resolved` targets and passing `RawPath` through
/// unchanged.
pub fn connection_draft_to_spec(
  source_bundle : String,
  source_doc_path : String,
  draft : @app.ConnectionDraft,
) -> @product.ConnectionSpec {
  let target = match draft.target {
    Resolved(bundle_label~, document_path~) =>
      @product.compute_portable_ref(
        source_bundle~,
        source_doc_path~,
        target_bundle=bundle_label,
        target_doc_path=document_path,
      )
    RawPath(raw~) => raw
  }
  {
    target,
    relation: draft.relation,
    protocol: draft.protocol,
    description: draft.description,
  }
}

///|
/// Maps a `@app.CharterDraft` to `@product.CharterSpec`, normalizing linked
/// charter paths relative to the bundle.
pub fn charter_draft_to_spec(
  bundle_label : String,
  source_doc_path : String,
  draft : @app.CharterDraft,
) -> Result[@product.CharterSpec, String] {
  match draft {
    Inline(preamble~, why_it_exists~, who_it_serves~, what_it_does_not_do~) =>
      Ok(
        Inline(preamble~, why_it_exists~, who_it_serves~, what_it_does_not_do~),
      )
    Linked(path~, ..) =>
      match resolve_bundle_file_ref(bundle_label, source_doc_path, path) {
        Ok((norm_doc, _)) => Ok(Linked(path=norm_doc))
        Err(msg) => Err(msg)
      }
  }
}

///|
fn resolve_workspace_relative_requirement_ref(
  bundle_label : String,
  source_doc_path : String,
  raw_ref : String,
) -> Result[String, String] {
  let trimmed = raw_ref.trim().to_owned()
  if trimmed.is_empty() {
    return Err("Referenced file path cannot be empty.")
  }
  if trimmed.contains("\\") {
    return Err(
      "Refused path '\{raw_ref}': backslashes are not allowed in OKF path references.",
    )
  }
  let norm_src = match normalize_product_bundle_doc_path(source_doc_path) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let src_ws = match join_bundle_and_doc_rel(bundle_label, norm_src) {
    Ok(v) => v.as_str()
    Err(msg) => return Err(msg)
  }
  let dir_parts : Array[String] = match src_ws.rev_find("/") {
    Some(idx) => src_ws[:idx].split("/").map(s => s.to_owned()).collect()
    None => []
  }
  for seg in trimmed.split("/") {
    if seg.is_empty() || seg == "." {
      continue
    } else if seg == ".." {
      if dir_parts.is_empty() {
        return Err("Referenced path '\{raw_ref}' escapes the workspace root.")
      }
      ignore(dir_parts.pop())
    } else {
      dir_parts.push(seg.to_owned())
    }
  }
  let target_ws = dir_parts.join("/")
  match parse_product_authoring_rel_path(target_ws) {
    Ok(_) => Ok(trimmed)
    Err(msg) => Err(msg)
  }
}

///|
fn resolve_bundle_root_file_ref(
  bundle_label : String,
  raw_ref : String,
) -> Result[(String, AuthoringRelPath), String] {
  let trimmed = raw_ref.trim().to_owned()
  if trimmed.is_empty() {
    return Err("Referenced file path cannot be empty.")
  }
  if trimmed.contains("\\") {
    return Err(
      "Refused path '\{raw_ref}': backslashes are not allowed in OKF path references.",
    )
  }
  let stripped = if trimmed.has_prefix("/") {
    trimmed[1:].to_owned()
  } else {
    trimmed
  }
  let dir_parts : Array[String] = []
  for seg in stripped.split("/") {
    if seg.is_empty() || seg == "." {
      continue
    } else if seg == ".." {
      if dir_parts.is_empty() {
        return Err(
          "Referenced path '\{raw_ref}' escapes the target OKF bundle.",
        )
      }
      ignore(dir_parts.pop())
    } else {
      dir_parts.push(seg.to_owned())
    }
  }
  let norm_doc = match normalize_product_bundle_doc_path(dir_parts.join("/")) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  let ws_rel = match join_bundle_and_doc_rel(bundle_label, norm_doc) {
    Ok(v) => v
    Err(msg) => return Err(msg)
  }
  Ok((norm_doc, ws_rel))
}

///|
/// Maps a list of `@app.RequirementDraft` entries to normalized portable
/// bundle-relative (or cross-bundle workspace-confined relative) paths.
pub fn requirements_draft_to_paths(
  bundle_label : String,
  source_doc_path : String,
  reqs : ReadOnlyArray[@app.RequirementDraft],
) -> Result[ReadOnlyArray[String], String] {
  let out : Array[String] = []
  for r in reqs {
    let resolved_ref = match r {
      LinkExisting(bundle_label=Some(raw_target_bundle), path~) => {
        let target_bundle = raw_target_bundle.trim().to_owned()
        if target_bundle.is_empty() || target_bundle == bundle_label {
          match resolve_bundle_file_ref(bundle_label, source_doc_path, path) {
            Ok((norm_doc, _)) => norm_doc
            Err(msg) => return Err(msg)
          }
        } else {
          let norm_target_doc = match
            resolve_bundle_root_file_ref(target_bundle, path) {
            Ok((d, _)) => d
            Err(msg) => return Err(msg)
          }
          @product.compute_portable_ref(
            source_bundle=bundle_label,
            source_doc_path~,
            target_bundle~,
            target_doc_path=norm_target_doc,
          )
        }
      }
      LinkExisting(bundle_label=None, path~) =>
        match resolve_bundle_file_ref(bundle_label, source_doc_path, path) {
          Ok((norm_doc, _)) => norm_doc
          Err(bundle_err) =>
            if path.trim().to_owned().has_prefix("..") {
              match
                resolve_workspace_relative_requirement_ref(
                  bundle_label, source_doc_path, path,
                ) {
                Ok(rel_ref) => rel_ref
                Err(msg) => return Err(msg)
              }
            } else {
              return Err(bundle_err)
            }
        }
      ScaffoldNew(path~, ..) =>
        match resolve_bundle_file_ref(bundle_label, source_doc_path, path) {
          Ok((norm_doc, _)) => norm_doc
          Err(msg) => return Err(msg)
        }
    }
    if !out.contains(resolved_ref) {
      out.push(resolved_ref)
    }
  }
  Ok(ReadOnlyArray::from_array(out))
}

///|
/// Converts a `@app.CreateProductDraft` into a `@product.CreateProductDocSpec`
/// anchored at `(target_bundle, target_doc_path)`.
pub fn create_draft_to_spec(
  target_bundle : String,
  target_doc_path : String,
  draft : @app.CreateProductDraft,
) -> Result[@product.CreateProductDocSpec, String] {
  let suite = draft.suite.map(s => {
    @product.compute_portable_ref(
      source_bundle=target_bundle,
      source_doc_path=target_doc_path,
      target_bundle=s.bundle_label,
      target_doc_path=s.document_path,
    )
  })
  let members : Array[String] = []
  for m in draft.member_products {
    let ref_str = @product.compute_portable_ref(
      source_bundle=target_bundle,
      source_doc_path=target_doc_path,
      target_bundle=m.bundle_label,
      target_doc_path=m.document_path,
    )
    if !members.contains(ref_str) {
      members.push(ref_str)
    }
  }
  let parent_product = draft.parent_product.map(p => {
    @product.compute_portable_ref(
      source_bundle=target_bundle,
      source_doc_path=target_doc_path,
      target_bundle=p.bundle_label,
      target_doc_path=p.document_path,
    )
  })
  let charter : @product.CharterSpec? = match draft.charter {
    None => None
    Some(ch) =>
      match charter_draft_to_spec(target_bundle, target_doc_path, ch) {
        Ok(spec) => Some(spec)
        Err(msg) => return Err(msg)
      }
  }
  let requirements = match
    requirements_draft_to_paths(
      target_bundle,
      target_doc_path,
      draft.requirements,
    ) {
    Ok(paths) => paths
    Err(msg) => return Err(msg)
  }
  let connections : Array[@product.ConnectionSpec] = []
  for c in draft.connections {
    connections.push(
      connection_draft_to_spec(target_bundle, target_doc_path, c),
    )
  }
  let attributes : Array[@product.AttributeSpec] = []
  for a in draft.attributes {
    attributes.push({ key: a.key, value: a.value, })
  }
  Ok({
    kind: authoring_kind_of(draft.kind),
    title: draft.title,
    description: draft.description,
    component_kind: draft.component_kind,
    version: draft.version,
    versioning_strategy: draft.versioning_strategy.map(versioning_strategy_text),
    lifecycle: draft.lifecycle.map(product_lifecycle_text),
    owner: draft.owner,
    suite,
    member_products: ReadOnlyArray::from_array(members),
    parent_product,
    repositories: draft.repositories,
    tags: draft.tags,
    charter,
    requirements,
    connections: ReadOnlyArray::from_array(connections),
    depends_on: draft.depends_on,
    attributes: ReadOnlyArray::from_array(attributes),
  })
}

///|
fn[A, B] map_field_patch(
  p : @app.FieldPatchDto[A],
  f : (A) -> B,
) -> @product.FieldPatch[B] {
  match p {
    Keep => Keep
    Clear => Clear
    Set(v) => Set(f(v))
  }
}

///|
/// Converts a sparse `@app.UpdateProductPatch` into a `@product.ProductDocPatch`.
pub fn update_patch_to_spec(
  bundle_label : String,
  document_path : String,
  patch : @app.UpdateProductPatch,
) -> Result[@product.ProductDocPatch, String] {
  let charter : @product.FieldPatch[@product.CharterSpec] = match
    patch.charter {
    Keep => Keep
    Clear => Clear
    Set(ch) =>
      match charter_draft_to_spec(bundle_label, document_path, ch) {
        Ok(spec) => Set(spec)
        Err(msg) => return Err(msg)
      }
  }
  let requirements : @product.FieldPatch[ReadOnlyArray[String]] = match
    patch.requirements {
    Keep => Keep
    Clear => Clear
    Set(reqs) =>
      match requirements_draft_to_paths(bundle_label, document_path, reqs) {
        Ok(paths) => Set(paths)
        Err(msg) => return Err(msg)
      }
  }
  let member_products = map_field_patch(patch.member_products, items => {
    let out : Array[String] = []
    for m in items {
      let r = @product.compute_portable_ref(
        source_bundle=bundle_label,
        source_doc_path=document_path,
        target_bundle=m.bundle_label,
        target_doc_path=m.document_path,
      )
      if !out.contains(r) {
        out.push(r)
      }
    }
    ReadOnlyArray::from_array(out)
  })
  let connections = map_field_patch(patch.connections, items => {
    let out : Array[@product.ConnectionSpec] = []
    for c in items {
      out.push(connection_draft_to_spec(bundle_label, document_path, c))
    }
    ReadOnlyArray::from_array(out)
  })
  let attributes_upsert : Array[@product.AttributeSpec] = []
  for a in patch.attributes_upsert {
    if a.is_scalar {
      attributes_upsert.push({ key: a.key, value: a.value, })
    }
  }
  Ok({
    title: map_field_patch(patch.title, x => x),
    description: map_field_patch(patch.description, x => x),
    component_kind: map_field_patch(patch.component_kind, x => x),
    version: map_field_patch(patch.version, x => x),
    versioning_strategy: map_field_patch(
      patch.versioning_strategy,
      versioning_strategy_text,
    ),
    lifecycle: map_field_patch(patch.lifecycle, product_lifecycle_text),
    owner: map_field_patch(patch.owner, x => x),
    suite: map_field_patch(patch.suite, s => {
      @product.compute_portable_ref(
        source_bundle=bundle_label,
        source_doc_path=document_path,
        target_bundle=s.bundle_label,
        target_doc_path=s.document_path,
      )
    }),
    member_products,
    parent_product: map_field_patch(patch.parent_product, p => {
      @product.compute_portable_ref(
        source_bundle=bundle_label,
        source_doc_path=document_path,
        target_bundle=p.bundle_label,
        target_doc_path=p.document_path,
      )
    }),
    repositories: map_field_patch(patch.repositories, x => x),
    tags: map_field_patch(patch.tags, x => x),
    charter,
    requirements,
    connections,
    depends_on: map_field_patch(patch.depends_on, x => x),
    attributes_upsert: ReadOnlyArray::from_array(attributes_upsert),
    attributes_remove: patch.attributes_remove,
  })
}

///|
/// Resolved target placement for a `CreateProductDraft` against the workspace's
/// currently loaded local bundles (design `SRV-AUTH-1`).
#derive(Eq, Debug)
pub(all) enum CreateBundleResolution {
  /// Target lands inside an existing local writable OKF bundle (either at its
  /// root or normalized from a subfolder inside it).
  ExistingOkfBundle(
    bundle_label~ : String,
    document_path~ : String,
    existing_bundle_idx~ : Int32,
  )
  /// Target lands in an existing local writable legacy `Folder` bundle with
  /// `bootstrap_bundle == false` (write without creating/overwriting `index.md`).
  ExistingFolderBundle(
    bundle_label~ : String,
    document_path~ : String,
    existing_bundle_idx~ : Int32,
  )
  /// Target is outside all existing OKF bundles and requests zero-bundle OKF
  /// v0.3 bootstrap (`<bundle_dir>/index.md`).
  BootstrapNewBundle(bundle_label~ : String, document_path~ : String)
  /// Target violates writable/bootstrap rules.
  Refused(code~ : @app.ProductMutationRefusalCode, message~ : String)
}

///|
fn is_folder_prefix(parent : String, child : String) -> Bool {
  if parent == "." {
    true
  } else {
    child == parent || child.has_prefix(parent + "/")
  }
}

///|
fn relative_subpath_under(parent : String, child : String) -> String {
  if parent == "." {
    if child == "." {
      ""
    } else {
      child
    }
  } else if child == parent {
    ""
  } else {
    child[parent.length() + 1:].to_owned()
  }
}

///|
/// Resolves `(draft.bundle_dir, draft.document_path, draft.bootstrap_bundle)`
/// against the workspace's loaded bundles (differentiating `BundleKind::Okf(_)`
/// from `BundleKind::Folder`, normalizing subfolders inside an existing OKF
/// bundle into that bundle, and refusing `ReadOnly` / `Mount` targets).
pub fn resolve_create_bundle_target(
  loaded : LoadedWorkspaceProducts,
  draft : @app.CreateProductDraft,
) -> CreateBundleResolution {
  let req_bundle = match parse_product_bundle_dir(draft.bundle_dir) {
    Ok(v) => v
    Err(msg) => return Refused(code=InvalidPath, message=msg)
  }
  let req_doc = match normalize_product_bundle_doc_path(draft.document_path) {
    Ok(v) => v
    Err(msg) => return Refused(code=InvalidPath, message=msg)
  }
  // Check if any existing bundle matches or encloses `req_bundle`.
  // Prefer the deepest enclosing bundle (longest label, `"."` has length 0).
  let mut best_okf_idx : Int32? = None
  let mut best_okf_depth : Int32 = -1
  let mut best_folder_idx : Int32? = None
  let mut best_folder_depth : Int32 = -1
  for idx, entry in loaded.bundles {
    if !(entry.source.container is Workspace) {
      if entry.stable_label == draft.bundle_dir.trim().to_owned() {
        return Refused(
          code=ReadOnlySource,
          message="Mounted bundle '\{entry.stable_label}' is read-only and cannot be modified.",
        )
      }
      continue
    }
    let bl = entry.stable_label
    if is_folder_prefix(bl, req_bundle) {
      let depth = if bl == "." { 0 } else { bl.length() }
      match entry.source.kind {
        Okf(_) =>
          if depth > best_okf_depth {
            best_okf_depth = depth
            best_okf_idx = Some(idx)
          }
        Folder =>
          if depth > best_folder_depth {
            best_folder_depth = depth
            best_folder_idx = Some(idx)
          }
      }
    }
  }
  match best_okf_idx {
    Some(idx) => {
      let entry = loaded.bundles[idx]
      if entry.source.access is ReadOnly {
        return Refused(
          code=ReadOnlySource,
          message="Bundle '\{entry.stable_label}' is read-only and cannot be modified.",
        )
      }
      let sub = relative_subpath_under(entry.stable_label, req_bundle)
      let doc_rel = req_doc[1:].to_owned()
      let merged = if sub.is_empty() {
        "/\{doc_rel}"
      } else {
        "/\{sub}/\{doc_rel}"
      }
      match normalize_product_bundle_doc_path(merged) {
        Ok(norm_doc) =>
          ExistingOkfBundle(
            bundle_label=entry.stable_label,
            document_path=norm_doc,
            existing_bundle_idx=idx,
          )
        Err(msg) => Refused(code=InvalidPath, message=msg)
      }
    }
    None =>
      match best_folder_idx {
        Some(idx) => {
          let entry = loaded.bundles[idx]
          if entry.source.access is ReadOnly {
            return Refused(
              code=ReadOnlySource,
              message="Bundle '\{entry.stable_label}' is read-only and cannot be modified.",
            )
          }
          if draft.bootstrap_bundle {
            return Refused(
              code=BundleIndexMissingVersion,
              message="Folder '\{entry.stable_label}' already contains an index.md without okf_version; add okf_version: \"0.3\" to that index.md or save with bootstrap_bundle=false.",
            )
          }
          let sub = relative_subpath_under(entry.stable_label, req_bundle)
          let doc_rel = req_doc[1:].to_owned()
          let merged = if sub.is_empty() {
            "/\{doc_rel}"
          } else {
            "/\{sub}/\{doc_rel}"
          }
          match normalize_product_bundle_doc_path(merged) {
            Ok(norm_doc) =>
              ExistingFolderBundle(
                bundle_label=entry.stable_label,
                document_path=norm_doc,
                existing_bundle_idx=idx,
              )
            Err(msg) => Refused(code=InvalidPath, message=msg)
          }
        }
        None =>
          if draft.bootstrap_bundle {
            BootstrapNewBundle(bundle_label=req_bundle, document_path=req_doc)
          } else {
            Refused(
              code=NotFound,
              message="No existing OKF bundle found at '\{req_bundle}'. Enable bootstrap_bundle to scaffold a new OKF v0.3 bundle.",
            )
          }
      }
  }
}

///|
/// Checks whether a newly bootstrapped bundle at `bundle_label` (`"."` or
/// `"kb/foo"`) will be discovered under the workspace's effective
/// `DiscoveryPlan` (design `SRV-AUTH-1`).
pub fn bundle_dir_is_discoverable(
  bundle_label : String,
  plan : DiscoveryPlan,
) -> Bool {
  if plan.okf_scan {
    return true
  }
  for declared in plan.declared {
    if declared.path.to_string() == bundle_label {
      return true
    }
  }
  if plan.legacy {
    // LegacyStrategy discovers root (".") and depth-1 folders (no "/").
    if bundle_label == "." || !bundle_label.contains("/") {
      return true
    }
  }
  false
}

///|
/// Formats a `@product.ProductAuthoringError` as a human-readable message.
pub fn format_product_authoring_error(
  err : @product.ProductAuthoringError,
) -> String {
  match err {
    BlankTitle => "Title cannot be blank."
    ReservedAttributeKey(k) =>
      "Custom attribute key '\{k}' collides with a reserved OKF or ProductProfile key."
    InvalidAttributeKey(k) =>
      "Custom attribute key '\{k}' is not a valid YAML key."
    DuplicateAttributeKey(k) => "Duplicate custom attribute key '\{k}'."
    InvalidArchiveDate(d) =>
      "Archive date '\{d}' must use ISO format YYYY-MM-DD."
    InvalidRequirementDate(d) =>
      "Requirement date '\{d}' must use ISO format YYYY-MM-DD."
    EditFailed(e) => "Markdown edit failed: \{@debug.to_string(e)}"
  }
}

///|
/// Verifies that `existing_text` declares an editable product catalog resource
/// (`Product`, `Product Suite`, or `Component`). Refuses `Capability`
/// documents (read-only in Wave 5) and non-catalog documents before preview or
/// mutation.
pub fn check_editable_product_document(
  existing_text : String,
  document_path : String,
  types~ : @types.TypeIndex = @types.TypeIndex::empty(),
) -> Result[Unit, (@app.ProductMutationRefusalCode, String)] {
  let bp = @okf.BundlePath(document_path) catch {
    _ =>
      return Err(
        (
          InvalidPath,
          "Document path '\{document_path}' is not a valid bundle path.",
        ),
      )
  }
  let rel = if document_path.has_prefix("/") {
    document_path[1:].to_owned()
  } else {
    document_path
  }
  let sp = @okf.StorePath("check/\{rel}") catch {
    _ =>
      return Err(
        (
          InvalidPath,
          "Document path '\{document_path}' is not a valid store path.",
        ),
      )
  }
  let doc = @okf.Document(bp, sp, existing_text)
  match @product.doc_type(doc, types~) {
    Some(Product | ProductSuite | Component) => Ok(())
    Some(Capability) =>
      Err(
        (
          ReadOnlySource,
          "Capability document '\{document_path}' is read-only and cannot be updated via save_product_resource.",
        ),
      )
    _ =>
      Err(
        (
          InvalidPath,
          "Document '\{document_path}' is not an editable Product, Product Suite, or Component.",
        ),
      )
  }
}

///|
/// Pure in-memory preview of a `ProductSaveMode` (`Create` or `Update`)
/// overlaid onto `loaded` without touching disk (design `SRV-AUTH-1`).
pub fn preview_product_draft_against_loaded(
  loaded : LoadedWorkspaceProducts,
  mode : @app.ProductSaveMode,
) -> @app.ProductDraftPreview {
  preview_product_draft_with_index(loaded, mode).0
}

///|
priv enum ProductPreviewInput {
  Create(@app.CreateProductDraft, ProductCreationPlan)
  Update(@app.UpdateProductPatch)
}

///|
/// Returns the exact index text used by preview for the setup checklist.
pub fn preview_product_draft_with_index(
  loaded : LoadedWorkspaceProducts,
  mode : @app.ProductSaveMode,
) -> (@app.ProductDraftPreview, String?) {
  match mode {
    Create(draft) =>
      match plan_product_creation(loaded, draft) {
        Ok(plan) =>
          (
            preview_product_overlay(loaded, Create(draft, plan)),
            plan.index.review_text(),
          )
        Err((_, message)) => (Unavailable(message), None)
      }
    Update(patch) => (preview_product_overlay(loaded, Update(patch)), None)
  }
}

///|
fn preview_product_overlay(
  loaded : LoadedWorkspaceProducts,
  mode : ProductPreviewInput,
) -> @app.ProductDraftPreview {
  let extra_files : Array[(String, String)] = [] // (doc_path_in_bundle, content)
  let additional_paths : Array[String] = []
  let (target_bundle, target_doc_path, target_bundle_idx_opt, generated_markdown
  ) = match mode {
    Create(draft, plan) => {
      let tb = plan.bundle_label
      let td = plan.document_path.to_string()
      let idx_opt = plan.existing_bundle_idx
      let spec = match create_draft_to_spec(tb, td, draft) {
        Ok(s) => s
        Err(msg) => return Unavailable(msg)
      }
      let md = @product.new_product_document_text(spec) catch {
        err => return Unavailable(format_product_authoring_error(err))
      }
      match plan.index {
        NewIndex(path, text)
        | ExistingIndex(path, replacement=Some(text), ..) => {
          extra_files.push(("/index.md", text))
          additional_paths.push(path.as_str())
        }
        LegacyFolder | ExistingIndex(_, replacement=None, ..) => ()
      }
      if draft.charter is Some(Linked(path~, create_if_missing=true)) {
        match resolve_bundle_file_ref(tb, td, path) {
          Ok((ch_doc, ch_ws)) => {
            let ch_text = @product.new_charter_document_text(
              "\{draft.title} Charter",
              preamble="Charter for \{draft.title}.",
            ) catch {
              err => return Unavailable(format_product_authoring_error(err))
            }
            extra_files.push((ch_doc, ch_text))
            additional_paths.push(ch_ws.as_str())
          }
          Err(msg) => return Unavailable(msg)
        }
      }
      for r in draft.requirements {
        if r is ScaffoldNew(title~, path~, version~, date~, status~) {
          match resolve_bundle_file_ref(tb, td, path) {
            Ok((req_doc, req_ws)) => {
              let req_text = @product.new_requirements_document_text(
                title,
                version?,
                date?,
                status?,
              ) catch {
                err => return Unavailable(format_product_authoring_error(err))
              }
              extra_files.push((req_doc, req_text))
              additional_paths.push(req_ws.as_str())
            }
            Err(msg) => return Unavailable(msg)
          }
        }
      }
      (tb, td, idx_opt, md)
    }
    Update(patch) => {
      let norm_doc = match
        normalize_product_bundle_doc_path(patch.document_path) {
        Ok(v) => v
        Err(msg) => return Unavailable(msg)
      }
      let mut found_idx : Int32? = None
      let mut found_text : String? = None
      for idx, entry in loaded.bundles {
        if entry.stable_label == patch.bundle_label {
          if !(entry.source.container is Workspace) ||
            entry.source.access is ReadOnly {
            return Unavailable(
              "Bundle '\{entry.stable_label}' is read-only and cannot be modified.",
            )
          }
          for f in entry.files {
            if f.0 == norm_doc {
              found_idx = Some(idx)
              found_text = Some(f.2)
              break
            }
          }
          break
        }
      }
      let (idx, existing_text) = match (found_idx, found_text) {
        (Some(i), Some(t)) => (i, t)
        _ =>
          return Unavailable(
            "Product document '\{patch.bundle_label}:\{norm_doc}' was not found.",
          )
      }
      match
        check_editable_product_document(
          existing_text,
          norm_doc,
          types=loaded.types,
        ) {
        Ok(_) => ()
        Err((_, msg)) => return Unavailable(msg)
      }
      let patch_spec = match
        update_patch_to_spec(patch.bundle_label, norm_doc, patch) {
        Ok(s) => s
        Err(msg) => return Unavailable(msg)
      }
      let res = @product.patch_product_document(existing_text, patch_spec) catch {
        err => return Unavailable(format_product_authoring_error(err))
      }
      if patch.charter is Set(Linked(path~, create_if_missing=true)) {
        match resolve_bundle_file_ref(patch.bundle_label, norm_doc, path) {
          Ok((ch_doc, ch_ws)) => {
            let exists_in_bundle = loaded.bundles[idx].files
              .iter()
              .any(f => f.0 == ch_doc)
            if !exists_in_bundle {
              let ch_text = @product.new_charter_document_text(
                "Charter",
                preamble="Charter.",
              ) catch {
                err => return Unavailable(format_product_authoring_error(err))
              }
              extra_files.push((ch_doc, ch_text))
              additional_paths.push(ch_ws.as_str())
            }
          }
          Err(msg) => return Unavailable(msg)
        }
      }
      if patch.requirements is Set(reqs) {
        for r in reqs {
          if r is ScaffoldNew(title~, path~, version~, date~, status~) {
            match resolve_bundle_file_ref(patch.bundle_label, norm_doc, path) {
              Ok((req_doc, req_ws)) => {
                let req_text = @product.new_requirements_document_text(
                  title,
                  version?,
                  date?,
                  status?,
                ) catch {
                  err => return Unavailable(format_product_authoring_error(err))
                }
                extra_files.push((req_doc, req_text))
                additional_paths.push(req_ws.as_str())
              }
              Err(msg) => return Unavailable(msg)
            }
          }
        }
      }
      (patch.bundle_label, norm_doc, Some(idx), res.text)
    }
  }

  // Build overlaid `@okf.Knowledge` in memory and run `ProductProfile`.
  let overlay_bundles : Array[@okf.Bundle] = []
  let overlay_labels : Map[@okf.BundleLabel, String] = Map([])
  let mut target_okf_label : @okf.BundleLabel? = None
  for idx, entry in loaded.bundles {
    overlay_labels[entry.label] = entry.stable_label
    if target_bundle_idx_opt == Some(idx) {
      target_okf_label = Some(entry.label)
      let file_map : Map[String, String] = Map([])
      for f in entry.files {
        file_map[f.0] = f.2
      }
      file_map[target_doc_path] = generated_markdown
      for ef in extra_files {
        file_map[ef.0] = ef.1
      }
      let okf_entries : Array[@okf.FileEntry] = []
      for doc_p, text in file_map {
        let rel = if doc_p.has_prefix("/") {
          doc_p[1:].to_owned()
        } else {
          doc_p
        }
        let sp : @okf.StorePath? = Some(
          @okf.StorePath("\{entry.store_prefix}/\{rel}"),
        ) catch {
          _ => None
        }
        if sp is Some(path) {
          okf_entries.push({ path, content: @okf.FileContent::Text(text), })
        }
      }
      let set = @okf.DocumentSet(okf_entries)
      overlay_bundles.push(
        @okf.load_bundle(set, root=entry.store_root, label=entry.label),
      )
    } else {
      overlay_bundles.push(entry.bundle)
    }
  }
  if target_okf_label is None {
    let syn_label = kb_bundle_label(loaded.bundles.length())
    let syn_prefix = if target_bundle == "." {
      "ws"
    } else {
      "ws/\{target_bundle}"
    }
    let syn_root = @okf.StoreDir(syn_prefix) catch {
      _ => kb_bundle_root_dir(loaded.bundles.length())
    }
    let file_map : Map[String, String] = Map([])
    file_map[target_doc_path] = generated_markdown
    for ef in extra_files {
      file_map[ef.0] = ef.1
    }
    let okf_entries : Array[@okf.FileEntry] = []
    for doc_p, text in file_map {
      let rel = if doc_p.has_prefix("/") { doc_p[1:].to_owned() } else { doc_p }
      let sp : @okf.StorePath? = Some(@okf.StorePath("\{syn_prefix}/\{rel}")) catch {
        _ => None
      }
      if sp is Some(path) {
        okf_entries.push({ path, content: @okf.FileContent::Text(text), })
      }
    }
    let set = @okf.DocumentSet(okf_entries)
    overlay_bundles.push(@okf.load_bundle(set, root=syn_root, label=syn_label))
    overlay_labels[syn_label] = target_bundle
    target_okf_label = Some(syn_label)
  }
  let knowledge = @okf.Knowledge(overlay_bundles)
  let profile : &@knowledge.Profile = @product.ProductProfile(
    types=loaded.types,
  )
  let val_cfg = @knowledge.ValidationConfig::ValidationConfig(
    overrides=loaded.severity_overrides[:],
    disabled=loaded.disabled_rules[:],
  )
  let clock = @okf.FixedClock::FixedClock(@okf.Instant::of_millis(0L))
  let report = @knowledge.validate(knowledge, [], clock, config=val_cfg, profiles=[
    profile,
  ])
  let relevant_paths : Map[String, Unit] = Map([(target_doc_path, ())])
  for ef in extra_files {
    relevant_paths[ef.0] = ()
  }
  let findings : Array[@app.ProductFinding] = []
  for f in report.findings() {
    match f.subject {
      InBundle(label, path) => {
        let bl = overlay_labels.get(label).unwrap_or(label.to_string())
        let dp = path.to_string()
        if bl == target_bundle && relevant_paths.contains(dp) {
          findings.push({
            rule: f.rule.to_string(),
            severity: product_finding_severity_of(f.severity),
            bundle_label: bl,
            document_path: dp,
            message: f.message,
          })
        }
      }
      _ => ()
    }
  }
  findings.sort_by(compare_product_findings)
  additional_paths.sort_by(code_point_compare)
  Available(
    markdown=generated_markdown,
    target_bundle~,
    target_path=target_doc_path,
    findings=ReadOnlyArray::from_array(findings),
    additional_files=ReadOnlyArray::from_array(additional_paths),
  )
}

///|
/// Collects all active descendants of `(target_bundle, target_doc_path)` from
/// a projected `ProductsReport` using visited-set traversal so nested suites
/// (`Suite A -> Suite B -> Product C -> Component D`) are collected completely
/// and suite cycles terminate cleanly.
pub fn active_descendants_of(
  report : @app.ProductsReport,
  target_bundle : String,
  target_doc_path : String,
) -> ReadOnlyArray[@app.ChildTargetSnapshot] {
  let out : Array[@app.ChildTargetSnapshot] = []
  let seen : Map[(String, String), Unit] = Map([])
  let visited_prods : Map[(String, String), Unit] = Map([])
  let push_snap = (bl : String, dp : String, title : String, fp : String?) => {
    let key = (bl, dp)
    if (bl != target_bundle || dp != target_doc_path) && !seen.contains(key) {
      seen[key] = ()
      out.push({
        bundle_label: bl,
        document_path: dp,
        title,
        document_fingerprint: fp.unwrap_or(""),
      })
    }
  }
  let find_prod = (bl : String, dp : String) => {
    report.products
    .iter()
    .find_first(p => p.bundle_label == bl && p.document_path == dp)
  }
  match find_prod(target_bundle, target_doc_path) {
    None => []
    Some(root) => {
      let queue : Array[@app.DeclaredProduct] = [root]
      visited_prods[(root.bundle_label, root.document_path)] = ()
      let mut head = 0
      while head < queue.length() {
        let cur = queue[head]
        head += 1
        for comp in cur.components {
          push_snap(
            comp.bundle_label,
            comp.document_path,
            comp.title,
            comp.document_fingerprint,
          )
        }
        if cur.kind is Suite {
          for mref in cur.member_products {
            let mkey = (mref.bundle_label, mref.document_path)
            if !visited_prods.contains(mkey) {
              visited_prods[mkey] = ()
              if find_prod(mref.bundle_label, mref.document_path)
                is Some(member_prod) {
                push_snap(
                  member_prod.bundle_label,
                  member_prod.document_path,
                  member_prod.title,
                  member_prod.document_fingerprint,
                )
                queue.push(member_prod)
              }
            }
          }
        }
      }
      out.sort_by(@app.ChildTargetSnapshot::compare)
      ReadOnlyArray::from_array(out)
    }
  }
}

///|
/// Collects only the direct active children of `(target_bundle, target_doc_path)`
/// (member products of a suite, or components of a product) for `Detach`.
pub fn direct_active_children_of(
  report : @app.ProductsReport,
  target_bundle : String,
  target_doc_path : String,
) -> ReadOnlyArray[@app.ChildTargetSnapshot] {
  let out : Array[@app.ChildTargetSnapshot] = []
  let seen : Map[(String, String), Unit] = Map([])
  let push_snap = (bl : String, dp : String, title : String, fp : String?) => {
    let key = (bl, dp)
    if (bl != target_bundle || dp != target_doc_path) && !seen.contains(key) {
      seen[key] = ()
      out.push({
        bundle_label: bl,
        document_path: dp,
        title,
        document_fingerprint: fp.unwrap_or(""),
      })
    }
  }
  match
    report.products
    .iter()
    .find_first(p => {
      p.bundle_label == target_bundle && p.document_path == target_doc_path
    }) {
    None => []
    Some(target) => {
      for comp in target.components {
        push_snap(
          comp.bundle_label,
          comp.document_path,
          comp.title,
          comp.document_fingerprint,
        )
      }
      if target.kind is Suite {
        for mref in target.member_products {
          if report.products
            .iter()
            .find_first(p => {
              p.bundle_label == mref.bundle_label &&
              p.document_path == mref.document_path
            })
            is Some(member_prod) {
            push_snap(
              member_prod.bundle_label,
              member_prod.document_path,
              member_prod.title,
              member_prod.document_fingerprint,
            )
          }
        }
      }
      out.sort_by(@app.ChildTargetSnapshot::compare)
      ReadOnlyArray::from_array(out)
    }
  }
}
