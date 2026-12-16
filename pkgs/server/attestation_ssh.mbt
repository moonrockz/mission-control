// Open-closed detached SSH signing and verification port (`ssh-keygen -Y`) for
// first-class Mission Control Attestations (Task 3.3, `ATT-1`, `SEC-1`, `P3-3`).
//
// Pure helpers (OpenSSH >= 8.2 version check, `.config/mission-control-signers`
// parsing and lowercase principal normalization, key-path traversal check,
// public-key SHA-256 fingerprint) live here and run identically on all targets.
// Native hosts bind `NativeSshAttestationSigner`; `wasm` binds a fail-closed
// stub returning `SshUnavailable`.

///|
/// Minimum OpenSSH version required for `ssh-keygen -Y` detached signing.
pub let min_openssh_major : Int32 = 8

///|
/// Minimum OpenSSH minor version required for `ssh-keygen -Y` (`8.2`).
pub let min_openssh_minor : Int32 = 2

///|
/// Relative repository path of the trusted signers file anchored on `origin/main`.
pub let mission_control_signers_relpath : String = ".config/mission-control-signers"

///|
/// Typed failure raised by SSH signing or signer verification operations.
#derive(Eq, Debug)
pub(all) suberror SshAttestationError {
  SshUnavailable(target~ : String, reason~ : String)
  OpenSshTooOld(found~ : String, required~ : String)
  OpenSshVersionUnreadable(output~ : String)
  InvalidKeyPath(path~ : String, reason~ : String)
  SignersFileMissing(git_ref~ : String, detail~ : String)
  SigningCommandFailed(command~ : String, code~ : Int32, detail~ : String)
  InvalidPublicKey(detail~ : String)
}

///|
/// Human-readable message for an `SshAttestationError`.
pub fn SshAttestationError::message(self : SshAttestationError) -> String {
  match self {
    SshUnavailable(target~, reason~) =>
      "SSH attestation signing is unavailable on target '\{target}': \{reason}"
    OpenSshTooOld(found~, required~) =>
      "OpenSSH \{found} does not support 'ssh-keygen -Y' detached signing; upgrade to OpenSSH \{required} or newer"
    OpenSshVersionUnreadable(output~) =>
      "could not determine OpenSSH version from 'ssh -V' output: '\{output}'"
    InvalidKeyPath(path~, reason~) =>
      "invalid SSH key path '\{path}': \{reason}"
    SignersFileMissing(git_ref~, detail~) =>
      "trusted signers file '\{git_ref}:\{mission_control_signers_relpath}' is unavailable: \{detail}"
    SigningCommandFailed(command~, code~, detail~) =>
      "SSH command '\{command}' failed (exit \{code}): \{detail}"
    InvalidPublicKey(detail~) => "invalid OpenSSH public key: \{detail}"
  }
}

///|
/// Parses an OpenSSH version string such as `OpenSSH_9.9p2, LibreSSL 3.3.6` or
/// `OpenSSH_for_Windows_8.1p1, LibreSSL 3.0.2` into `(major, minor)`.
pub fn parse_openssh_version(output : String) -> (Int32, Int32)? {
  let marker = "OpenSSH_"
  guard output.find(marker) is Some(start) else { return None }
  let after = output[start + marker.length():]
  let mut idx = 0
  let chars = after.to_array()
  let len = chars.length()
  // Skip optional prefix such as "for_Windows_" until first ASCII digit.
  while idx < len && !(chars[idx] >= '0' && chars[idx] <= '9') {
    idx += 1
  }
  if idx >= len {
    return None
  }
  let mut major : Int32 = 0
  let mut has_major = false
  while idx < len && chars[idx] >= '0' && chars[idx] <= '9' {
    major = major * 10 + (chars[idx].to_int() - '0'.to_int())
    has_major = true
    idx += 1
  }
  if !has_major || idx >= len || chars[idx] != '.' {
    return None
  }
  idx += 1
  let mut minor : Int32 = 0
  let mut has_minor = false
  while idx < len && chars[idx] >= '0' && chars[idx] <= '9' {
    minor = minor * 10 + (chars[idx].to_int() - '0'.to_int())
    has_minor = true
    idx += 1
  }
  if !has_minor {
    return None
  }
  Some((major, minor))
}

///|
/// Verifies that the parsed OpenSSH version meets the `>= 8.2` minimum for
/// `ssh-keygen -Y`.
pub fn check_openssh_version_output(
  version_output : String,
) -> (Int32, Int32) raise SshAttestationError {
  match parse_openssh_version(version_output) {
    None =>
      raise OpenSshVersionUnreadable(output=version_output.trim().to_owned())
    Some((major, minor)) => {
      if major < min_openssh_major ||
        (major == min_openssh_major && minor < min_openssh_minor) {
        raise OpenSshTooOld(
          found="\{major}.\{minor}",
          required="\{min_openssh_major}.\{min_openssh_minor}",
        )
      }
      (major, minor)
    }
  }
}

///|
/// Rejects NUL bytes, empty paths, and `..` parent traversal segments in an
/// SSH key path (`Task 3.3`).
pub fn validate_ssh_key_path(path : String) -> Unit raise SshAttestationError {
  let trimmed = path.trim()
  if trimmed.length() == 0 {
    raise InvalidKeyPath(path~, reason="key path must not be empty")
  }
  for c in path {
    if c == '\u{00}' || c == '\n' || c == '\r' {
      raise InvalidKeyPath(
        path~,
        reason="key path must not contain control or NUL characters",
      )
    }
  }
  let normalized = path.replace_all(old="\\", new="/")
  for seg in normalized.split("/") {
    if seg == ".." {
      raise InvalidKeyPath(
        path~,
        reason="key path must not contain parent-directory traversal ('..')",
      )
    }
  }
}

///|
fn split_ws_tokens(text : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for c in text {
    if c == ' ' || c == '\t' || c == '\r' || c == '\n' {
      let s = buf.to_string()
      if !s.is_empty() {
        out.push(s)
        buf.reset()
      }
    } else {
      buf.write_char(c)
    }
  }
  let tail = buf.to_string()
  if !tail.is_empty() {
    out.push(tail)
  }
  out
}

///|
/// Computes a deterministic `sha256:<64 hex>` fingerprint from an OpenSSH public
/// key line (`<keytype> <base64-blob> [comment]`), ignoring trailing comments.
pub fn ssh_public_key_sha256_digest(
  pub_key_line : String,
) -> @state_store.Sha256Digest raise SshAttestationError {
  let tokens = split_ws_tokens(pub_key_line)
  if tokens.length() < 2 {
    raise InvalidPublicKey(
      detail="expected '<keytype> <base64>' OpenSSH public key format",
    )
  }
  let canonical = "\{tokens[0]} \{tokens[1]}"
  @state_store.Sha256Digest::of_bytes(@utf8.encode(canonical))
}

///|
/// Extracts the OpenSSH `<keytype> <base64>` digest from the tail of an
/// allowed-signers entry (after the principal column and optional comma-joined
/// options such as `namespaces="mission-control-attestation"`).
fn extract_signers_line_key_digest(rest : String) -> @state_store.Sha256Digest? {
  let tokens = split_ws_tokens(rest)
  for i in 0..<tokens.length() {
    let tok = tokens[i]
    let is_keytype = tok.has_prefix("ssh-") ||
      tok.has_prefix("sk-ssh-") ||
      tok.has_prefix("ecdsa-") ||
      tok.has_prefix("sk-ecdsa-")
    if is_keytype && i + 1 < tokens.length() {
      let canonical = "\{tok} \{tokens[i + 1]}"
      return Some(@state_store.Sha256Digest::of_bytes(@utf8.encode(canonical)))
    }
  }
  None
}

///|
/// Parses `.config/mission-control-signers` content into:
/// 1. Lowercase principal -> trusted public key SHA-256 digests lookup map, and
/// 2. Normalized allowed-signers text where every principal column is lowercased
///    so `ssh-keygen -Y verify` matches case-insensitive GitHub logins
///    deterministically (`P3-3`).
pub fn normalize_allowed_signers(
  content : String,
) -> (Map[String, Array[@state_store.Sha256Digest]], String) {
  let principals : Map[String, Array[@state_store.Sha256Digest]] = Map([])
  let out = StringBuilder()
  for raw_line in content.split("\n") {
    let line = raw_line.trim()
    if line.length() == 0 || line.has_prefix("#") {
      continue
    }
    // Split on first ASCII whitespace separating principals from options/key.
    let chars = line.to_array()
    let mut split_at : Int32 = -1
    for i, c in chars {
      if c == ' ' || c == '\t' {
        split_at = i
        break
      }
    }
    if split_at <= 0 {
      continue
    }
    let principal_field = line[:split_at].to_owned()
    let rest = line[split_at:].to_owned()
    let key_digest = extract_signers_line_key_digest(rest)
    let lowered_list : Array[String] = []
    for p in principal_field.split(",") {
      let lower = p.trim().to_owned().to_lower()
      if lower.length() > 0 {
        let arr = match principals.get(lower) {
          Some(existing) => existing
          None => {
            let fresh : Array[@state_store.Sha256Digest] = []
            principals[lower] = fresh
            fresh
          }
        }
        if key_digest is Some(d) {
          arr.push(d)
        }
        lowered_list.push(lower)
      }
    }
    if lowered_list.length() > 0 {
      out.write_string(lowered_list.join(","))
      out.write_string(rest)
      out.write_char('\n')
    }
  }
  (principals, out.to_string())
}

///|
/// Open-closed port for detached SSH attestation signing and verification.
pub(open) trait SshAttestationSigner {
  async fn check_openssh(Self) -> (Int32, Int32) raise SshAttestationError
  async fn read_origin_main_signers(Self, repo_dir~ : @core.FolderPath) -> String raise SshAttestationError
  async fn sign(Self, att~ : @state_store.Attestation, key_path~ : String) -> @state_store.Attestation raise SshAttestationError
  async fn verify(
    Self,
    att~ : @state_store.Attestation,
    signers_content~ : String,
  ) -> @state_store.AttestationRejectionReason? raise SshAttestationError
}

///|
/// Fail-closed stub SSH signer for targets without native process execution
/// (`wasm`) or tests exercising unavailability.
pub struct StubSshAttestationSigner {
  priv target : String
  priv reason : String
}

///|
pub fn StubSshAttestationSigner::StubSshAttestationSigner(
  target~ : String = "wasm",
  reason~ : String = "native OpenSSH process execution is unavailable on this target",
) -> StubSshAttestationSigner {
  { target, reason, }
}

///|
pub impl SshAttestationSigner for StubSshAttestationSigner with fn check_openssh(
  self,
) {
  raise SshUnavailable(target=self.target, reason=self.reason)
}

///|
pub impl SshAttestationSigner for StubSshAttestationSigner with fn read_origin_main_signers(
  self,
  repo_dir~ : @core.FolderPath,
) {
  ignore(repo_dir)
  raise SshUnavailable(target=self.target, reason=self.reason)
}

///|
pub impl SshAttestationSigner for StubSshAttestationSigner with fn sign(
  self,
  att~ : @state_store.Attestation,
  key_path~ : String,
) {
  ignore(att)
  ignore(key_path)
  raise SshUnavailable(target=self.target, reason=self.reason)
}

///|
pub impl SshAttestationSigner for StubSshAttestationSigner with fn verify(
  self,
  att~ : @state_store.Attestation,
  signers_content~ : String,
) {
  ignore(att)
  ignore(signers_content)
  raise SshUnavailable(target=self.target, reason=self.reason)
}

///|
pub extend StubSshAttestationSigner with SshAttestationSigner::{
  check_openssh,
  read_origin_main_signers,
  sign,
  verify,
}

///|
pub extend SshAttestationError with Eq::{equal, not_equal}

///|
pub extend SshAttestationError with @debug.Debug::{to_repr}
