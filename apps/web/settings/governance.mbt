// Pure Rabbita views for Settings -> Attestations (Task 3.5) and
// Settings -> Feature Flags (Task 5.3).
// Zero `extern "js"`, zero DOM access, zero private key bytes in browser memory.

///|
fn gov_field_row(
  id~ : String,
  label~ : String,
  value~ : String,
  placeholder~ : String,
  on_change : (String) -> Msg,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  @html.div(
    style=[
      "display:flex;flex-direction:column;gap:0.25rem;min-width:12rem;flex:1",
    ],
    [
      @html.label(
        for_=id,
        style=["font-size:0.75rem;font-weight:600;color:var(--mc-muted)"],
        label,
      ),
      @rui.input(
        id~,
        value~,
        placeholder~,
        attrs=@html.Attrs::build().aria_label(label).spellcheck(false),
        on_input=@cmd.Emit(text => emit(on_change(text))),
      ),
    ],
  )
}

///|
fn attestation_status_label(status : @app.WireAttestationStatus) -> String {
  status.label()
}

///|
fn attestation_signature_label(sig : @app.WireAttestationSignature) -> String {
  match sig {
    Unsigned => "Unsigned"
    SshSig(key_fingerprint~, ..) => "SSH (\{key_fingerprint.to_string()})"
    CiRunJobRef(workflow_run_id~, job_id~, ..) =>
      "CI run #\{workflow_run_id} / job #\{job_id}"
    UnrecognizedSignature(raw_tag~) => "Unrecognized (\{raw_tag})"
  }
}

///|
fn smoke_platform_label(p : @app.WireSmokePlatform) -> String {
  match p {
    Macos => "macos"
    Windows => "windows"
    Linux => "linux"
    LinuxArm64 => "linux-arm64"
    DarwinX64 => "darwin-x64"
    WindowsArm64 => "windows-arm64"
  }
}

///|
fn gate_kind_label(g : @app.WireGateKind) -> String {
  match g {
    Browser => "browser"
    Release => "release"
    MooncakesPublish => "mooncakes-publish"
  }
}

///|
fn target_platform_label(p : @app.WireTargetPlatform) -> String {
  match p {
    LinuxX64 => "linux-x64"
    LinuxArm64 => "linux-arm64"
    DarwinArm64 => "darwin-arm64"
    DarwinX64 => "darwin-x64"
    WindowsX64 => "windows-x64"
    WindowsArm64 => "windows-arm64"
  }
}

///|
fn channel_grade_label(grade : @contracts.ChannelGrade) -> String {
  match grade {
    NonProduction => "NonProduction"
    Production => "Production"
  }
}

///|
fn attestation_scope_label(scope : @app.WireAttestationScope) -> String {
  match scope {
    SmokePlatform(platform~) => "smoke:\{smoke_platform_label(platform)}"
    Gate(gate~) => "gate:\{gate_kind_label(gate)}"
    ChannelPublish(channel~) => "publish:\{channel.name()}"
    ChannelPromotion(from~, to~) => "channel:\{from.name()}:\{to.name()}"
    FeatureFlag(flag_key~, rule_digest~) =>
      match rule_digest {
        Some(d) => "flag:\{flag_key.to_string()}:\{d.to_string()}"
        None => "flag:\{flag_key.to_string()}"
      }
    Custom(namespace_name~, name~) =>
      "custom:\{namespace_name.to_string()}:\{name.to_string()}"
    UnrecognizedScope(raw_tag~) => "unrecognized:\{raw_tag}"
  }
}

///|
fn flag_rule_summary(rule : @app.WireFlagRule) -> String {
  match rule {
    Disabled(reason~) => "Disabled (kill switch): \{reason.to_string()}"
    EnabledForAll => "Enabled for all channels"
    Scoped(channels~, platforms~, min_version~, require_verified_release~) => {
      let chs = channels.iter().map(c => c.name()).collect().join(", ")
      let plat = match platforms {
        None => "all platforms"
        Some(ps) => ps.iter().map(target_platform_label).collect().join(", ")
      }
      let ver = match min_version {
        None => ""
        Some(v) => " · >= \{v.to_string()}"
      }
      let req = if require_verified_release {
        " · requires verified release"
      } else {
        ""
      }
      "Scoped [\{chs}] (\{plat})\{ver}\{req}"
    }
  }
}

///|
fn settings_attestations_tab(
  model : Model,
  project_name : String,
  has_project~ : Bool,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let g = model.governance()
  let header = @html.div(
    style=[
      "display:flex;justify-content:space-between;align-items:flex-start;flex-wrap:wrap;gap:0.75rem",
    ],
    [
      @html.div([
        @html.h2(
          style=["margin:0;font-size:1.125rem;font-weight:700"],
          "Attestations",
        ),
        @html.p(
          style=["margin:0.25rem 0 0;font-size:0.8125rem;color:var(--mc-muted)"],
          "Inspect, verify, author, and revoke immutable commit- and release-bound attestations for \{project_name}.",
        ),
      ]),
      @html.button(
        id="mc-attestations-refresh",
        type_="button",
        class="mc-btn",
        attrs=enabled_attrs(has_project && !g.attest_busy),
        on_click=if has_project {
          emit(Governance(RefreshAttestations))
        } else {
          @cmd.none
        },
        "Refresh",
      ),
    ],
  )

  let security_banner = @html.div(
    class="mc-card",
    attrs=@html.Attrs::build()
      .role("note")
      .aria_label("Host-side signing boundary"),
    style=[
      "padding:0.75rem 1rem;border-left:3px solid var(--mc-accent);font-size:0.8125rem",
    ],
    [
      @html.strong("Host-side SSH signing boundary: "),
      @html.text(
        "Private SSH keys never enter browser memory. Confirming a payload sends only the structured request and host key path to the local Mission Control server (`attest_record` / `attest_revoke`), which invokes `ssh-keygen -Y sign` locally.",
      ),
    ],
  )

  let status_node = match g.attest_status {
    Some(text) =>
      @html.div(
        class="mc-card",
        attrs=@html.Attrs::build().role("status"),
        style=["padding:0.65rem 0.9rem;font-size:0.8125rem"],
        text,
      )
    None => @html.nothing
  }

  let list_section = match g.attestations {
    GovIdle =>
      @html.p(
        style=["font-size:0.8125rem;color:var(--mc-muted)"],
        if has_project {
          "Click Refresh to load attestations."
        } else {
          "Open a project to inspect and author attestations."
        },
      )
    GovLoading =>
      @html.p(
        style=["font-size:0.8125rem;color:var(--mc-muted)"],
        "Loading attestations…",
      )
    GovFailed(err) =>
      @html.p(
        attrs=@html.Attrs::build().role("alert"),
        style=["font-size:0.8125rem;color:var(--mc-danger)"],
        "Failed to load attestations: \{err}",
      )
    GovReady(reply) if model.open_id() == Some(reply.project) =>
      if reply.items.is_empty() {
        @html.p(
          style=["font-size:0.8125rem;color:var(--mc-muted)"],
          "No attestations recorded yet for this project.",
        )
      } else {
        @html.div(
          style=["display:flex;flex-direction:column;gap:0.5rem"],
          attrs=@html.Attrs::build()
            .role("list")
            .aria_label("Recorded attestations"),
          reply.items
          .iter()
          .map(item => {
            let att = item.attestation
            let id_str = att.id.to_string()
            let selected = g.selected_attestation_id == Some(id_str)
            @html.div(
              class="mc-card",
              attrs=@html.Attrs::build().role("listitem"),
              style=[
                "padding:0.75rem 1rem;display:flex;flex-direction:column;gap:0.4rem",
                if selected {
                  "border-color:var(--mc-accent)"
                } else {
                  ""
                },
              ],
              [
                @html.div(
                  style=[
                    "display:flex;justify-content:space-between;align-items:center;gap:0.5rem;flex-wrap:wrap",
                  ],
                  [
                    @html.div(
                      style=[
                        "display:flex;align-items:center;gap:0.5rem;flex-wrap:wrap",
                      ],
                      [
                        @html.strong(
                          style=[
                            "font-family:var(--mc-mono);font-size:0.8125rem",
                          ],
                          id_str,
                        ),
                        @html.span(
                          style=[
                            "font-size:0.75rem;padding:0.1rem 0.4rem;border-radius:4px;background:var(--mc-surface-alt)",
                          ],
                          attestation_status_label(item.status),
                        ),
                        @html.span(
                          style=["font-size:0.75rem;color:var(--mc-muted)"],
                          attestation_scope_label(att.scope),
                        ),
                      ],
                    ),
                    @html.div(style=["display:flex;gap:0.4rem"], [
                      @html.button(
                        type_="button",
                        class="mc-btn",
                        on_click=emit(Governance(VerifyAttestation(id_str))),
                        "Verify",
                      ),
                      @html.button(
                        type_="button",
                        class="mc-btn",
                        on_click=emit(Governance(OpenRevokeDraft(id_str))),
                        "Revoke",
                      ),
                    ]),
                  ],
                ),
                @html.div(
                  style=[
                    "font-size:0.75rem;color:var(--mc-muted);font-family:var(--mc-mono);word-break:break-all",
                  ],
                  "actor=\{att.actor.to_string()} · sig=\{attestation_signature_label(att.signature)} · digest=\{att.canonical_digest.to_string()}",
                ),
                @html.div(
                  style=["font-size:0.8125rem"],
                  att.rationale.to_string(),
                ),
              ],
            )
          })
          .collect(),
        )
      }
    GovReady(_) =>
      @html.p(
        style=["font-size:0.8125rem;color:var(--mc-muted)"],
        "Loading attestations…",
      )
  }

  let verify_panel = match g.verification {
    GovIdle => @html.nothing
    GovLoading =>
      @html.div(
        class="mc-card",
        style=["padding:0.75rem 1rem;font-size:0.8125rem"],
        "Verifying attestation signature and revocation state…",
      )
    GovFailed(err) =>
      @html.div(
        class="mc-card",
        attrs=@html.Attrs::build().role("alert"),
        style=[
          "padding:0.75rem 1rem;font-size:0.8125rem;color:var(--mc-danger)",
        ],
        "Verification error: \{err}",
      )
    GovReady(v) if model.open_id() == Some(v.project) =>
      @html.div(
        class="mc-card",
        attrs=@html.Attrs::build()
          .role("status")
          .aria_label("Attestation verification result"),
        style=[
          "padding:0.75rem 1rem;display:flex;flex-direction:column;gap:0.25rem;font-size:0.8125rem",
        ],
        [
          @html.strong(
            "Verification: \{v.id.to_string()} — \{attestation_status_label(v.status)}",
          ),
          @html.span(
            style=[
              "font-family:var(--mc-mono);font-size:0.75rem;word-break:break-all",
            ],
            "Canonical digest: \{v.canonical_digest.to_string()}",
          ),
        ],
      )
    GovReady(_) => @html.nothing
  }

  let revoke_panel = match g.revoke_draft {
    None => @html.nothing
    Some(rd) =>
      @html.div(
        class="mc-card",
        attrs=@html.Attrs::build()
          .role("region")
          .aria_label("Revoke attestation"),
        style=[
          "padding:0.9rem 1rem;display:flex;flex-direction:column;gap:0.6rem",
        ],
        [
          @html.strong("Append revocation for `\{rd.replaces}`"),
          @html.div(style=["display:flex;flex-wrap:wrap;gap:0.6rem"], [
            gov_field_row(
              id="mc-revoke-id",
              label="Revocation ID",
              value=rd.id,
              placeholder="rev-att-1",
              v => Governance(UpdateRevokeDraft(RevokeId, v)),
              emit,
            ),
            gov_field_row(
              id="mc-revoke-actor",
              label="Actor identity",
              value=rd.actor,
              placeholder="github:owner",
              v => Governance(UpdateRevokeDraft(RevokeActor, v)),
              emit,
            ),
            gov_field_row(
              id="mc-revoke-key",
              label="Host SSH key path (optional)",
              value=rd.sign_key_path,
              placeholder="/path/to/id_ed25519",
              v => Governance(UpdateRevokeDraft(RevokeSignKeyPath, v)),
              emit,
            ),
          ]),
          gov_field_row(
            id="mc-revoke-rationale",
            label="Revocation rationale",
            value=rd.rationale,
            placeholder="Reason for revoking this attestation",
            v => Governance(UpdateRevokeDraft(RevokeRationale, v)),
            emit,
          ),
          match rd.error {
            Some(err) =>
              @html.p(
                attrs=@html.Attrs::build().role("alert"),
                style=["margin:0;font-size:0.8125rem;color:var(--mc-danger)"],
                err,
              )
            None => @html.nothing
          },
          @html.div(style=["display:flex;gap:0.5rem"], [
            @html.button(
              id="mc-revoke-submit",
              type_="button",
              class="mc-btn",
              attrs=enabled_attrs(!g.attest_busy),
              on_click=emit(Governance(SubmitAttestRevoke)),
              "Append Revocation",
            ),
            @html.button(
              type_="button",
              class="mc-btn",
              on_click=emit(Governance(CancelRevokeDraft)),
              "Cancel",
            ),
          ]),
        ],
      )
  }

  let d = g.attest_draft
  let author_form = @html.div(
    class="mc-card",
    attrs=@html.Attrs::build().role("region").aria_label("Author attestation"),
    style=["padding:1rem;display:flex;flex-direction:column;gap:0.75rem"],
    [
      @html.h3(
        style=["margin:0;font-size:0.9375rem;font-weight:600"],
        "Record & Host-Sign Attestation",
      ),
      @html.div(style=["display:flex;flex-wrap:wrap;gap:0.6rem"], [
        gov_field_row(
          id="mc-att-id",
          label="Attestation ID",
          value=d.id,
          placeholder="att-2026-macos-1",
          v => Governance(UpdateAttestDraft(AttestId, v)),
          emit,
        ),
        gov_field_row(
          id="mc-att-actor",
          label="Actor (lowercase principal)",
          value=d.actor,
          placeholder="github:owner",
          v => Governance(UpdateAttestDraft(AttestActor, v)),
          emit,
        ),
        gov_field_row(
          id="mc-att-scope",
          label="Scope",
          value=d.scope,
          placeholder="smoke:macos | channel:preview:stable | flag:key",
          v => Governance(UpdateAttestDraft(AttestScope, v)),
          emit,
        ),
      ]),
      @html.div(style=["display:flex;flex-wrap:wrap;gap:0.6rem"], [
        gov_field_row(
          id="mc-att-target-kind",
          label="Target kind (commit | release)",
          value=d.target_kind,
          placeholder="commit",
          v => Governance(UpdateAttestDraft(AttestTargetKind, v)),
          emit,
        ),
        gov_field_row(
          id="mc-att-commit",
          label="Commit SHA (40 hex)",
          value=d.commit_sha,
          placeholder="40-character git commit SHA",
          v => Governance(UpdateAttestDraft(AttestCommitSha, v)),
          emit,
        ),
        gov_field_row(
          id="mc-att-version",
          label="Version (optional for commit)",
          value=d.version,
          placeholder="0.19.0",
          v => Governance(UpdateAttestDraft(AttestVersion, v)),
          emit,
        ),
      ]),
      if d.target_kind == "release" {
        gov_field_row(
          id="mc-att-digest",
          label="Release checksums.txt digest (sha256:...)",
          value=d.artifact_digest,
          placeholder="sha256:...",
          v => Governance(UpdateAttestDraft(AttestArtifactDigest, v)),
          emit,
        )
      } else {
        @html.nothing
      },
      @html.div(style=["display:flex;flex-wrap:wrap;gap:0.6rem"], [
        gov_field_row(
          id="mc-att-disposition",
          label="Disposition (verified | waived | approved)",
          value=d.disposition,
          placeholder="verified",
          v => Governance(UpdateAttestDraft(AttestDisposition, v)),
          emit,
        ),
        gov_field_row(
          id="mc-att-policy",
          label="Policy context (pre-1.0 | production)",
          value=d.policy_context,
          placeholder="pre-1.0",
          v => Governance(UpdateAttestDraft(AttestPolicy, v)),
          emit,
        ),
        gov_field_row(
          id="mc-att-sign-key",
          label="Host SSH private key path (optional, never read in browser)",
          value=d.sign_key_path,
          placeholder="/Users/you/.ssh/id_ed25519",
          v => Governance(UpdateAttestDraft(AttestSignKeyPath, v)),
          emit,
        ),
      ]),
      gov_field_row(
        id="mc-att-rationale",
        label="Rationale",
        value=d.rationale,
        placeholder="Explain the verification evidence or waiver rationale",
        v => Governance(UpdateAttestDraft(AttestRationale, v)),
        emit,
      ),
      @html.div(
        style=[
          "padding:0.6rem 0.75rem;border-radius:6px;background:var(--mc-surface-alt);font-family:var(--mc-mono);font-size:0.75rem;word-break:break-all",
        ],
        @state.attestation_confirmation_summary(d),
      ),
      @html.label(
        style=[
          "display:flex;align-items:center;gap:0.5rem;font-size:0.8125rem;cursor:pointer",
        ],
        [
          @html.input(
            id="mc-att-confirm-digest",
            input_type=Checkbox,
            checked=d.digest_confirmed,
            on_change=@cmd.Emit(_ => {
              emit(Governance(ToggleAttestDigestConfirmed))
            }),
          ),
          @html.span(
            "I confirm this attestation payload and target binding for host-side recording/signing.",
          ),
        ],
      ),
      match d.error {
        Some(err) =>
          @html.p(
            attrs=@html.Attrs::build().role("alert"),
            style=["margin:0;font-size:0.8125rem;color:var(--mc-danger)"],
            err,
          )
        None => @html.nothing
      },
      @html.div([
        @html.button(
          id="mc-att-submit",
          type_="button",
          class="mc-btn",
          attrs=enabled_attrs(
            has_project && d.digest_confirmed && !g.attest_busy,
          ),
          on_click=if has_project && d.digest_confirmed {
            emit(Governance(SubmitAttestRecord))
          } else {
            @cmd.none
          },
          "Record Attestation via Host RPC",
        ),
      ]),
    ],
  )

  @html.div(style=["display:flex;flex-direction:column;gap:1rem"], [
    header, security_banner, status_node, verify_panel, revoke_panel, list_section,
    author_form,
  ])
}

///|
fn settings_feature_flags_tab(
  model : Model,
  project_name : String,
  has_project~ : Bool,
  emit : @cmd.Emit[Msg],
) -> @html.Html {
  let g = model.governance()
  let channel_badge = match g.release_status {
    GovReady(rs) if model.open_id() == Some(rs.project) =>
      "Effective runtime channel: \{rs.effective_channel.name()} (\{channel_grade_label(rs.effective_grade)}) · version \{rs.queried_version.to_string()}"
    GovReady(_) | GovLoading => "Loading effective runtime channel…"
    GovFailed(err) => "Release channel status unavailable: \{err}"
    GovIdle => "Effective runtime channel: not loaded"
  }

  let header = @html.div(
    style=[
      "display:flex;justify-content:space-between;align-items:flex-start;flex-wrap:wrap;gap:0.75rem",
    ],
    [
      @html.div([
        @html.h2(
          style=["margin:0;font-size:1.125rem;font-weight:700"],
          "Feature Flags & Kill Switch",
        ),
        @html.p(
          style=["margin:0.25rem 0 0;font-size:0.8125rem;color:var(--mc-muted)"],
          "Manage out-of-band runtime capability rules and immediate kill switches for \{project_name} without rebuilding binaries.",
        ),
      ]),
      @html.button(
        id="mc-flags-refresh",
        type_="button",
        class="mc-btn",
        attrs=enabled_attrs(has_project && !g.flag_busy),
        on_click=if has_project {
          emit(Governance(RefreshFlags))
        } else {
          @cmd.none
        },
        "Refresh",
      ),
    ],
  )

  let channel_banner = @html.div(
    class="mc-card",
    attrs=@html.Attrs::build()
      .role("status")
      .aria_label("Effective runtime channel"),
    style=[
      "padding:0.65rem 0.9rem;font-size:0.8125rem;font-family:var(--mc-mono)",
    ],
    channel_badge,
  )

  let status_node = match g.flag_status {
    Some(text) =>
      @html.div(
        class="mc-card",
        attrs=@html.Attrs::build().role("status"),
        style=["padding:0.65rem 0.9rem;font-size:0.8125rem"],
        text,
      )
    None => @html.nothing
  }

  let eval_panel = match g.flag_evaluation {
    GovIdle => @html.nothing
    GovLoading =>
      @html.div(
        class="mc-card",
        style=["padding:0.75rem 1rem;font-size:0.8125rem"],
        "Evaluating feature flag…",
      )
    GovFailed(err) =>
      @html.div(
        class="mc-card",
        attrs=@html.Attrs::build().role("alert"),
        style=[
          "padding:0.75rem 1rem;font-size:0.8125rem;color:var(--mc-danger)",
        ],
        "Evaluation failed: \{err}",
      )
    GovReady(ev) if model.open_id() == Some(ev.project) => {
      let summary = match ev.evaluation {
        Enabled(key~, effective_channel~, source~, ..) =>
          "\{key.to_string()}: ENABLED (channel=\{effective_channel.name()}, source=\{source})"
        Disabled(key~, effective_channel~, reason~, source~, ..) =>
          "\{key.to_string()}: DISABLED (channel=\{effective_channel.name()}, source=\{source}) — \{reason}"
      }
      @html.div(
        class="mc-card",
        attrs=@html.Attrs::build()
          .role("status")
          .aria_label("Feature flag evaluation"),
        style=[
          "padding:0.75rem 1rem;font-size:0.8125rem;font-family:var(--mc-mono)",
        ],
        summary,
      )
    }
    GovReady(_) => @html.nothing
  }

  let list_section = match g.flags {
    GovIdle =>
      @html.p(
        style=["font-size:0.8125rem;color:var(--mc-muted)"],
        if has_project {
          "Click Refresh to load feature flags."
        } else {
          "Open a project to inspect and manage feature flags."
        },
      )
    GovLoading =>
      @html.p(
        style=["font-size:0.8125rem;color:var(--mc-muted)"],
        "Loading feature flags…",
      )
    GovFailed(err) =>
      @html.p(
        attrs=@html.Attrs::build().role("alert"),
        style=["font-size:0.8125rem;color:var(--mc-danger)"],
        "Failed to load feature flags: \{err}",
      )
    GovReady(reply) if model.open_id() == Some(reply.project) =>
      if reply.flags.is_empty() {
        @html.p(
          style=["font-size:0.8125rem;color:var(--mc-muted)"],
          "No feature flags configured yet. Enable a scoped flag below.",
        )
      } else {
        @html.div(
          style=["display:flex;flex-direction:column;gap:0.5rem"],
          attrs=@html.Attrs::build().role("list").aria_label("Feature flags"),
          reply.flags
          .iter()
          .map(entry => {
            let key_str = entry.key.to_string()
            @html.div(
              class="mc-card",
              attrs=@html.Attrs::build().role("listitem"),
              style=[
                "padding:0.75rem 1rem;display:flex;justify-content:space-between;align-items:center;gap:0.75rem;flex-wrap:wrap",
              ],
              [
                @html.div(
                  style=["display:flex;flex-direction:column;gap:0.25rem"],
                  [
                    @html.strong(
                      style=["font-family:var(--mc-mono);font-size:0.8125rem"],
                      key_str,
                    ),
                    @html.span(
                      style=["font-size:0.8125rem;color:var(--mc-muted)"],
                      flag_rule_summary(entry.rule),
                    ),
                  ],
                ),
                @html.div(style=["display:flex;gap:0.4rem"], [
                  @html.button(
                    type_="button",
                    class="mc-btn",
                    on_click=emit(Governance(EvaluateFlag(key_str, LinuxX64))),
                    "Evaluate",
                  ),
                  @html.button(
                    type_="button",
                    class="mc-btn",
                    attrs=enabled_attrs(!g.flag_busy),
                    on_click=emit(Governance(SubmitFlagDisable(key_str))),
                    "Kill Switch",
                  ),
                ]),
              ],
            )
          })
          .collect(),
        )
      }
    GovReady(_) =>
      @html.p(
        style=["font-size:0.8125rem;color:var(--mc-muted)"],
        "Loading feature flags…",
      )
  }

  let fd = g.flag_draft
  let edit_form = @html.div(
    class="mc-card",
    attrs=@html.Attrs::build()
      .role("region")
      .aria_label("Configure feature flag"),
    style=["padding:1rem;display:flex;flex-direction:column;gap:0.75rem"],
    [
      @html.h3(
        style=["margin:0;font-size:0.9375rem;font-weight:600"],
        "Scoped Enable & Kill-Switch Controls",
      ),
      @html.div(style=["display:flex;flex-wrap:wrap;gap:0.6rem"], [
        gov_field_row(
          id="mc-flag-key",
          label="Flag key",
          value=fd.key,
          placeholder="desktop.auto-update",
          v => Governance(UpdateFlagDraft(FlagKeyField, v)),
          emit,
        ),
        gov_field_row(
          id="mc-flag-channel",
          label="Target channel",
          value=fd.channel,
          placeholder="preview | stable",
          v => Governance(UpdateFlagDraft(FlagChannelField, v)),
          emit,
        ),
        gov_field_row(
          id="mc-flag-platform",
          label="Platform (optional)",
          value=fd.platform,
          placeholder="darwin-arm64 | windows-x64 | linux-x64",
          v => Governance(UpdateFlagDraft(FlagPlatformField, v)),
          emit,
        ),
      ]),
      @html.div(style=["display:flex;flex-wrap:wrap;gap:0.6rem"], [
        gov_field_row(
          id="mc-flag-min-version",
          label="Minimum version (optional)",
          value=fd.min_version,
          placeholder="0.19.0",
          v => Governance(UpdateFlagDraft(FlagMinVersionField, v)),
          emit,
        ),
        gov_field_row(
          id="mc-flag-attestation",
          label="Signed attestation ID (required for Production/kill switch)",
          value=fd.attestation_id,
          placeholder="att-flag-1",
          v => Governance(UpdateFlagDraft(FlagAttestationField, v)),
          emit,
        ),
        gov_field_row(
          id="mc-flag-kill-reason",
          label="Kill-switch disable reason",
          value=fd.kill_reason,
          placeholder="Reason when triggering Kill Switch",
          v => Governance(UpdateFlagDraft(FlagKillReasonField, v)),
          emit,
        ),
      ]),
      @html.label(
        style=[
          "display:flex;align-items:center;gap:0.5rem;font-size:0.8125rem;cursor:pointer",
        ],
        [
          @html.input(
            id="mc-flag-require-verified",
            input_type=Checkbox,
            checked=fd.require_verified_release,
            on_change=@cmd.Emit(_ => emit(Governance(ToggleFlagRequireVerified))),
          ),
          @html.span(
            "Require read-verified post-release verification for the running version and platform.",
          ),
        ],
      ),
      match fd.error {
        Some(err) =>
          @html.p(
            attrs=@html.Attrs::build().role("alert"),
            style=["margin:0;font-size:0.8125rem;color:var(--mc-danger)"],
            err,
          )
        None => @html.nothing
      },
      @html.div(style=["display:flex;gap:0.5rem"], [
        @html.button(
          id="mc-flag-enable-submit",
          type_="button",
          class="mc-btn",
          attrs=enabled_attrs(has_project && !g.flag_busy),
          on_click=if has_project {
            emit(Governance(SubmitFlagEnable))
          } else {
            @cmd.none
          },
          "Enable Scoped Flag",
        ),
      ]),
    ],
  )

  @html.div(style=["display:flex;flex-direction:column;gap:1rem"], [
    header, channel_banner, status_node, eval_panel, list_section, edit_form,
  ])
}
