// Native OpenSSH (`ssh-keygen -Y`) implementation of `SshAttestationSigner`
// (Task 3.3, `ATT-1`, `SEC-1`, `P3-3`).
//
// Signs exact UTF-8 bytes of `"mc-attest-v1:" + canonical_digest` under
// namespace `"mission-control-attestation"`, reads `.config/mission-control-signers`
// strictly from `origin/main` (never the checked-out working tree), normalizes
// GitHub principals to lowercase, and enforces OpenSSH >= 8.2.

///|
/// Native `SshAttestationSigner` delegating to local `ssh-keygen -Y` and `git`.
pub struct NativeSshAttestationSigner {}

///|
pub fn NativeSshAttestationSigner::NativeSshAttestationSigner() -> NativeSshAttestationSigner {
  NativeSshAttestationSigner::{ }
}

///|
/// Default SSH attestation signer on native hosts.
pub fn default_ssh_attestation_signer() -> &SshAttestationSigner {
  NativeSshAttestationSigner()
}

///|
fn clean_git_env(empty_config : String) -> Map[String, String] {
  Map([
    ("GIT_CONFIG_NOSYSTEM", "1"),
    ("GIT_ATTR_NOSYSTEM", "1"),
    ("GIT_CONFIG_GLOBAL", empty_config),
    ("GIT_TERMINAL_PROMPT", "0"),
  ])
}

///|
fn isolated_git_args(
  repo_dir : @core.FolderPath,
  tail : Array[String],
) -> Array[String] {
  let args : Array[String] = ["-C", repo_dir.to_string()]
  for setting in @core.isolated_git_settings() {
    args.push("-c")
    args.push("\{setting.name}=\{setting.value}")
  }
  for a in tail {
    args.push(a)
  }
  args
}

///|
fn data_text_lossy(data : &@io.Data) -> String {
  data.text() catch {
    _ => ""
  }
}

///|
async fn make_ssh_temp_dir(prefix : String) -> String raise SshAttestationError {
  @fs.tmpdir(prefix~) catch {
    err =>
      raise SigningCommandFailed(
        command="tmpdir",
        code=1,
        detail=@debug.to_string(err),
      )
  }
}

///|
pub impl SshAttestationSigner for NativeSshAttestationSigner with fn check_openssh(
  _self,
) {
  let (code, stdout, stderr) = @process.collect_output("ssh", ["-V"]) catch {
    err =>
      raise SshUnavailable(
        target="native",
        reason="failed to run 'ssh -V': \{@debug.to_string(err)}",
      )
  }
  let combined = data_text_lossy(stdout) + "\n" + data_text_lossy(stderr)
  if code != 0 && parse_openssh_version(combined) is None {
    raise SigningCommandFailed(
      command="ssh -V",
      code~,
      detail=combined.trim().to_owned(),
    )
  }
  check_openssh_version_output(combined)
}

///|
pub impl SshAttestationSigner for NativeSshAttestationSigner with fn read_origin_main_signers(
  _self,
  repo_dir~ : @core.FolderPath,
) {
  let tmp = make_ssh_temp_dir("mc-attest-git-")
  defer (@async.protect_from_cancel(async fn() {
    @fs.rmdir(tmp, recursive=true) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let tmp_folder = @core.FolderPath(tmp, machine_platform()) catch {
    err =>
      raise SignersFileMissing(
        git_ref="origin/main",
        detail=@debug.to_string(err),
      )
  }
  let empty_cfg = tmp_folder.child("empty-gitconfig").to_string()
  let (code, stdout, stderr) = @process.collect_output(
    "git",
    isolated_git_args(repo_dir, [
      "show",
      "origin/main:\{mission_control_signers_relpath}",
    ]),
    extra_env=clean_git_env(empty_cfg),
    no_console_window=true,
  ) catch {
    err =>
      raise SignersFileMissing(
        git_ref="origin/main",
        detail=@debug.to_string(err),
      )
  }
  if code != 0 {
    raise SignersFileMissing(
      git_ref="origin/main",
      detail=data_text_lossy(stderr).trim().to_owned(),
    )
  }
  data_text_lossy(stdout)
}

///|
pub impl SshAttestationSigner for NativeSshAttestationSigner with fn sign(
  self,
  att~ : @state_store.Attestation,
  key_path~ : String,
) {
  let _ = SshAttestationSigner::check_openssh(self)
  validate_ssh_key_path(key_path)
  let key_exists = @fs.exists(key_path) catch {
    err => raise InvalidKeyPath(path=key_path, reason=@debug.to_string(err))
  }
  if !key_exists {
    raise InvalidKeyPath(
      path=key_path,
      reason="SSH private key file does not exist",
    )
  }
  // Extract the public key to compute its deterministic SHA-256 fingerprint.
  let (pub_code, pub_stdout, pub_stderr) = @process.collect_output(
    "ssh-keygen",
    ["-y", "-f", key_path],
  ) catch {
    err =>
      raise SigningCommandFailed(
        command="ssh-keygen -y",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  if pub_code != 0 {
    raise SigningCommandFailed(
      command="ssh-keygen -y",
      code=pub_code,
      detail=data_text_lossy(pub_stderr).trim().to_owned(),
    )
  }
  let key_fingerprint = ssh_public_key_sha256_digest(
    data_text_lossy(pub_stdout),
  )
  let tmp = make_ssh_temp_dir("mc-attest-sign-")
  defer (@async.protect_from_cancel(async fn() {
    @fs.rmdir(tmp, recursive=true) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let tmp_folder = @core.FolderPath(tmp, machine_platform()) catch {
    err =>
      raise SigningCommandFailed(
        command="tmp-dir",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  let payload_file = tmp_folder.child("payload").to_string()
  @fs.write_file(payload_file, att.signing_payload()) catch {
    err =>
      raise SigningCommandFailed(
        command="write-payload",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  let (sign_code, _sign_out, sign_err) = @process.collect_output("ssh-keygen", [
    "-Y", "sign", "-f", key_path, "-n", @app.attestation_ssh_namespace, payload_file,
  ]) catch {
    err =>
      raise SigningCommandFailed(
        command="ssh-keygen -Y sign",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  if sign_code != 0 {
    raise SigningCommandFailed(
      command="ssh-keygen -Y sign",
      code=sign_code,
      detail=data_text_lossy(sign_err).trim().to_owned(),
    )
  }
  let sig_file = payload_file + ".sig"
  let armored = @fs.read_file(sig_file).text().trim().to_owned() catch {
      err =>
        raise SigningCommandFailed(
          command="read-signature",
          code=1,
          detail=@debug.to_string(err),
        )
    }
  let principal = @state_store.NonEmptyText(
    att.body().actor().as_str(),
    field="principal",
  ) catch {
    err =>
      raise SigningCommandFailed(
        command="ssh-keygen -Y sign",
        code=1,
        detail=err.message(),
      )
  }
  let ns = @state_store.NonEmptyText(
    @app.attestation_ssh_namespace,
    field="namespace",
  ) catch {
    err =>
      raise SigningCommandFailed(
        command="ssh-keygen -Y sign",
        code=1,
        detail=err.message(),
      )
  }
  let armored_text = @state_store.NonEmptyText(armored, field="armored_sig") catch {
    err =>
      raise SigningCommandFailed(
        command="ssh-keygen -Y sign",
        code=1,
        detail=err.message(),
      )
  }
  @state_store.Attestation::with_signature(
    att.body(),
    SshSig(
      key_fingerprint~,
      principal~,
      namespace_name=ns,
      armored_sig=armored_text,
    ),
  ) catch {
    err =>
      raise SigningCommandFailed(
        command="ssh-keygen -Y sign",
        code=1,
        detail=err.message(),
      )
  }
}

///|
pub impl SshAttestationSigner for NativeSshAttestationSigner with fn verify(
  self,
  att~ : @state_store.Attestation,
  signers_content~ : String,
) {
  // Always perform pure structural, digest, unknown-variant, namespace, and
  // principal checks before invoking OpenSSH.
  let recomputed = att.body().canonical_digest() catch {
      _ => return Some(CanonicalDigestTampered)
    }
  if recomputed != att.canonical_digest() {
    return Some(CanonicalDigestTampered)
  }
  if att.body().scope() is UnrecognizedScope(raw_tag~) {
    return Some(UnrecognizedScopeRefused(raw_tag~))
  }
  guard att.signature()
    is SshSig(key_fingerprint~, principal~, namespace_name~, armored_sig~) else {
    return match att.signature() {
      Unsigned => Some(UnsignedAttestationRefused)
      UnrecognizedSignature(raw_tag~) =>
        Some(UnrecognizedSignatureRefused(raw_tag~))
      _ =>
        Some(
          SignatureVerificationFailed(
            detail="attestation signature is not an SshSig",
          ),
        )
    }
  }
  if namespace_name.as_str() != @app.attestation_ssh_namespace {
    return Some(
      NamespaceMismatch(
        expected=@app.attestation_ssh_namespace,
        actual=namespace_name.as_str(),
      ),
    )
  }
  let lowered_principal = principal.as_str().to_lower()
  if lowered_principal != att.body().actor().as_str() {
    return Some(
      PrincipalMismatch(
        actor=att.body().actor().as_str(),
        principal=principal.as_str(),
      ),
    )
  }
  let (trusted_principals, normalized_signers) = normalize_allowed_signers(
    signers_content,
  )
  match trusted_principals.get(lowered_principal) {
    None => return Some(UntrustedSigner(principal=lowered_principal))
    Some(keys) =>
      if !keys.iter().any(k => k == key_fingerprint) {
        return Some(UntrustedSigner(principal=lowered_principal))
      }
  }
  let _ = SshAttestationSigner::check_openssh(self)
  let tmp = make_ssh_temp_dir("mc-attest-verify-")
  defer (@async.protect_from_cancel(async fn() {
    @fs.rmdir(tmp, recursive=true) catch {
      _ => ()
    }
  }) catch {
    _ => ()
  })
  let tmp_folder = @core.FolderPath(tmp, machine_platform()) catch {
    err =>
      raise SigningCommandFailed(
        command="tmp-dir",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  let signers_file = tmp_folder.child("allowed_signers").to_string()
  let sig_file = tmp_folder.child("payload.sig").to_string()
  let payload_file = tmp_folder.child("payload").to_string()
  @fs.write_file(signers_file, normalized_signers) catch {
    err =>
      raise SigningCommandFailed(
        command="write-signers",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  @fs.write_file(sig_file, armored_sig.as_str() + "\n") catch {
    err =>
      raise SigningCommandFailed(
        command="write-sig",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  @fs.write_file(payload_file, att.signing_payload()) catch {
    err =>
      raise SigningCommandFailed(
        command="write-payload",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  let stdin_file = @process.redirect_from_file(payload_file) catch {
    err =>
      raise SigningCommandFailed(
        command="open-payload",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  let (code, _out, err_out) = @process.collect_output(
    "ssh-keygen",
    [
      "-Y", "verify", "-f", signers_file, "-I", lowered_principal, "-n", @app.attestation_ssh_namespace,
      "-s", sig_file,
    ],
    stdin=stdin_file,
  ) catch {
    err =>
      raise SigningCommandFailed(
        command="ssh-keygen -Y verify",
        code=1,
        detail=@debug.to_string(err),
      )
  }
  if code == 0 {
    None
  } else {
    let detail = data_text_lossy(err_out).trim().to_owned()
    if detail.to_lower().contains("no principal matched") ||
      detail.to_lower().contains("not permitted") ||
      detail.to_lower().contains("incorrect signature") {
      Some(UntrustedSigner(principal=lowered_principal))
    } else {
      Some(SignatureVerificationFailed(detail~))
    }
  }
}

///|
pub extend NativeSshAttestationSigner with SshAttestationSigner::{
  check_openssh,
  read_origin_main_signers,
  sign,
  verify,
}
