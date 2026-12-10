// Pure four-target file stamp, Git-style racy-clean invalidation predicate,
// and worker cache key domain types (CACHE-1, P1-2, P2-8). Performs no I/O.

///|
/// Racy-clean safety window in milliseconds (2 seconds, matching Git's index
/// rule for coarse 1-second filesystems such as HFS+ and FAT).
pub let racy_clean_window_ms : Int64 = 2_000L

///|
/// Closed set of nanosecond timestamp fields validated by `FileStamp`.
#derive(Eq, Debug)
pub(all) enum FileStampField {
  MtimeNsec
  CtimeNsec
}

///|
/// Raised when constructing a `FileStamp` with invalid size or nanosecond
/// components.
#derive(Eq, Debug)
pub(all) suberror FileStampError {
  NegativeSize(Int64)
  InvalidNanoseconds(field~ : FileStampField, value~ : Int32)
}

///|
/// Metadata snapshot read from an open file handle (`File::size`,
/// `File::mtime`, `File::ctime` — P2-8).
#derive(Eq, Hash, Debug)
pub struct FileStamp {
  priv size : Int64
  priv mtime_sec : Int64
  priv mtime_nsec : Int32
  priv ctime_sec : Int64
  priv ctime_nsec : Int32
}

///|
/// Constructs a validated `FileStamp`. Rejects negative sizes and nanosecond
/// components outside `0..<1_000_000_000`.
pub fn FileStamp::FileStamp(
  size~ : Int64,
  mtime_sec~ : Int64,
  mtime_nsec~ : Int32,
  ctime_sec~ : Int64,
  ctime_nsec~ : Int32,
) -> FileStamp raise FileStampError {
  if size < 0L {
    raise NegativeSize(size)
  }
  if mtime_nsec < 0 || mtime_nsec >= 1_000_000_000 {
    raise InvalidNanoseconds(field=MtimeNsec, value=mtime_nsec)
  }
  if ctime_nsec < 0 || ctime_nsec >= 1_000_000_000 {
    raise InvalidNanoseconds(field=CtimeNsec, value=ctime_nsec)
  }
  { size, mtime_sec, mtime_nsec, ctime_sec, ctime_nsec, }
}

///|
/// File size in bytes.
pub fn FileStamp::size(self : FileStamp) -> Int64 {
  self.size
}

///|
/// Modification time whole seconds since the Unix epoch.
pub fn FileStamp::mtime_sec(self : FileStamp) -> Int64 {
  self.mtime_sec
}

///|
/// Modification time sub-second nanoseconds (`0..<1_000_000_000`).
pub fn FileStamp::mtime_nsec(self : FileStamp) -> Int32 {
  self.mtime_nsec
}

///|
/// Status-change time whole seconds since the Unix epoch.
pub fn FileStamp::ctime_sec(self : FileStamp) -> Int64 {
  self.ctime_sec
}

///|
/// Status-change time sub-second nanoseconds (`0..<1_000_000_000`).
pub fn FileStamp::ctime_nsec(self : FileStamp) -> Int32 {
  self.ctime_nsec
}

///|
/// Converts `mtime` to floor Unix milliseconds.
pub fn FileStamp::mtime_millis(self : FileStamp) -> Int64 {
  self.mtime_sec * 1_000L + (self.mtime_nsec / 1_000_000).to_int64()
}

///|
/// Cached file content hash paired with the `FileStamp` and the clock instant
/// `hashed_at` at which the content bytes were hashed (P1-2).
#derive(Eq, Debug)
pub(all) struct CachedFileHash {
  stamp : FileStamp
  content_hash : String
  hashed_at : @app.UnixMillis
}

///|
/// Decides whether a worker must read and re-hash a file's bytes instead of
/// trusting its cached hash (CACHE-1, P1-2).
///
/// Follows Git's racy-clean rule: a cached entry can only be trusted once it
/// was hashed at least `racy_clean_window_ms` (2 s) *after* the file's
/// `mtime` (`hashed_at - mtime >= 2000 ms`), the current handle `FileStamp`
/// matches, and `force_rehash` is false. This guarantees that a rapid second
/// overwrite within the same coarse filesystem tick cannot become trusted
/// simply because wall-clock `now` later advances past 2 s.
pub fn needs_rehash(
  cached : CachedFileHash?,
  current_stamp : FileStamp,
  force_rehash~ : Bool,
) -> Bool {
  if force_rehash {
    return true
  }
  match cached {
    None => true
    Some(entry) => {
      if entry.stamp != current_stamp {
        return true
      }
      let mtime_ms = current_stamp.mtime_millis()
      let gap = entry.hashed_at.to_int64() - mtime_ms
      gap < racy_clean_window_ms
    }
  }
}

///|
/// Content-exact signature computed over all policy inputs of a workspace
/// (committed project config files, `openspec/ears.yaml`, discovered bundle
/// roots and `index.md` files, and referenced YAML packs and `.rego` files).
#derive(Eq, Hash, Debug)
pub struct PolicySignature {
  priv digest : String
}

///|
/// Builds a `PolicySignature` deterministically from ordered `(label, hash)`
/// pairs of policy inputs using length-prefixed framing to prevent delimiter
/// collisions.
pub fn PolicySignature::from_entries(
  entries : ArrayView[(String, String)],
) -> PolicySignature {
  let sb = StringBuilder()
  for entry in entries {
    sb.write_string("\{entry.0.length()}:")
    sb.write_string(entry.0)
    sb.write_char('=')
    sb.write_string("\{entry.1.length()}:")
    sb.write_string(entry.1)
    sb.write_char('\n')
  }
  { digest: raw_byte_fingerprint(@utf8.encode(sb.to_string())), }
}

///|
/// Returns the canonical digest string of this `PolicySignature`.
pub fn PolicySignature::as_str(self : PolicySignature) -> String {
  self.digest
}

///|
/// Layer 1 workspace cache key (CACHE-1).
#derive(Eq, Hash, Debug)
pub(all) struct WorkspaceCacheKey {
  workspace_id : @app.WorkspaceId
  real_root : FolderPath
  project_extensions : ProjectExtensions
  classifier_limits_digest : String
  max_bundle_files : MaxBundleFiles
  policy_signature : PolicySignature
}

///|
/// Computes a canonical digest string for `RegoClassifierLimits` for use in
/// cache keys.
pub fn classifier_limits_key(limits : @packs.RegoClassifierLimits) -> String {
  "\{limits.per_classifier_steps()}:\{limits.total_view_steps()}:\{limits.max_fact_objects_base()}:\{limits.max_code_points_base()}"
}

///|
/// Layer 2 per-document `ResourceView` cache key (CACHE-1).
#derive(Eq, Hash, Debug)
pub(all) struct ViewCacheKey {
  workspace_id : @app.WorkspaceId
  rel_path : String
  doc_hash : String
  bundle_classifier_signature : String
  lexicon_hash : String
  classifier_limits_digest : String
  subject_key : String
  live_intent_container : Bool
}

///|
pub extend FileStampField with Eq::{not_equal, equal}

///|
pub extend FileStampField with @debug.Debug::{to_repr}

///|
pub extend FileStampError with Eq::{not_equal, equal}

///|
pub extend FileStampError with @debug.Debug::{to_repr}

///|
pub extend FileStamp with Eq::{not_equal, equal}

///|
pub extend FileStamp with Hash::{hash, hash_combine}

///|
pub extend FileStamp with @debug.Debug::{to_repr}

///|
pub extend CachedFileHash with Eq::{not_equal, equal}

///|
pub extend CachedFileHash with @debug.Debug::{to_repr}

///|
pub extend PolicySignature with Eq::{not_equal, equal}

///|
pub extend PolicySignature with Hash::{hash, hash_combine}

///|
pub extend PolicySignature with @debug.Debug::{to_repr}

///|
pub extend WorkspaceCacheKey with Eq::{not_equal, equal}

///|
pub extend WorkspaceCacheKey with Hash::{hash, hash_combine}

///|
pub extend WorkspaceCacheKey with @debug.Debug::{to_repr}

///|
pub extend ViewCacheKey with Eq::{not_equal, equal}

///|
pub extend ViewCacheKey with Hash::{hash, hash_combine}

///|
pub extend ViewCacheKey with @debug.Debug::{to_repr}
