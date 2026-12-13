// Layer-4 independent VerificationReport, optional ScoreDelta, and ReadOnly
// Proposal review/apply card (`UI-1`). Decouples verification display from
// `Apply proposal` eligibility so direct-write (`WorkspaceWrite` /
// `IsolatedWorktree`) and non-scoring reports never render an invalid Apply CTA.

///|
fn verification_status_badge(
  status : @app.AgentVerificationStatusDto,
) -> @html.Html {
  let (cls, label) = match status {
    Passed => ("mc-agent-badge mc-agent-badge-good", "Verified")
    PassedWithWarnings =>
      ("mc-agent-badge mc-agent-badge-warn", "Passed with warnings")
    Failed => ("mc-agent-badge mc-agent-badge-bad", "Verification failed")
  }
  @html.span(class=cls, label)
}

///|
fn domain_label(domain : @app.AgentVerificationDomainDto) -> String {
  match domain {
    Okf => "OKF"
    Ears => "EARS"
    Rdf => "RDF/SKOS"
    Rego => "Rego"
    Rubric => "Rubric"
  }
}

///|
fn score_delta_view(sd : @app.AgentScoreDeltaDto) -> @html.Html {
  @html.div(
    class="mc-agent-score-delta",
    attrs=@html.Attrs::build().data_set("score-delta", sd.delta),
    [
      @html.span(
        class="mc-agent-score-delta-main",
        "Score: \{sd.before} → \{sd.after} (\{sd.delta})",
      ),
      @html.span(
        class="mc-agent-score-delta-counts",
        "Resolved \{sd.resolved_findings}, new \{sd.new_findings}",
      ),
    ],
  )
}

///|
fn admission_badge(adm : @app.ProposalAdmissionStateDto) -> @html.Html {
  match adm {
    PendingVerification =>
      @html.span(
        class="mc-agent-badge mc-agent-badge-warn",
        "Pending verification",
      )
    Eligible =>
      @html.span(
        class="mc-agent-badge mc-agent-badge-good",
        "Eligible to apply",
      )
    BlockedByVerification(reason~) =>
      @html.span(
        class="mc-agent-badge mc-agent-badge-bad",
        title=reason,
        "Blocked: \{reason}",
      )
    Applying =>
      @html.span(class="mc-agent-badge mc-agent-badge-running", "Applying…")
    Applied => @html.span(class="mc-agent-badge mc-agent-badge-good", "Applied")
    Stale => @html.span(class="mc-agent-badge mc-agent-badge-warn", "Stale")
    Superseded =>
      @html.span(class="mc-agent-badge mc-agent-badge-muted", "Superseded")
  }
}

///|
fn apply_reply_notice(
  reply : @app.ApplyAgentProposalReply,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  match reply {
    Applied(target_path~, ..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-good",
        attrs=@html.Attrs::build().role("status"),
        "Applied proposal cleanly to \{target_path}. Workspace views refreshed.",
      )
    StaleConflict(target_path~, reason~, ..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-warn",
        attrs=@html.Attrs::build()
          .role("alert")
          .data_set("apply-reply", "stale-conflict"),
        [
          @html.div(
            class="mc-agent-alert-text",
            "File changed on disk (\{target_path}): \{reason}",
          ),
          @rui.button(
            variant=Outline,
            size=Sm,
            attrs=@html.Attrs::build().data_set("rebase-stale", target_path),
            on_click=emit(@state.AgentProposalRebaseRequested(target_path~)),
            "Rebase draft on latest file",
          ),
        ],
      )
    BlockedByVerification(reason~, ..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        "Proposal blocked by verification: \{reason}",
      )
    AlreadyApplied(target_path~, ..) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-info",
        attrs=@html.Attrs::build().role("status"),
        "Proposal was already applied to \{target_path}.",
      )
    NotFound(reason~) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        "Proposal not found: \{reason}",
      )
    OutOfScope(target_path~, reason~) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        "Target out of scope (\{target_path}): \{reason}",
      )
    ApplyFailed(reason~) =>
      @html.div(
        class="mc-agent-alert mc-agent-alert-bad",
        attrs=@html.Attrs::build().role("alert"),
        "Apply failed: \{reason}",
      )
  }
}

///|
/// Renders `VerificationReport` + optional `ScoreDelta` independently for any
/// turn, plus `ReadOnly` `Proposal` review cards whose `Apply proposal` button
/// appears strictly when `proposal.admission == Eligible`.
pub fn verification_and_proposal_card(
  session_id : String,
  turn : @app.AgentTurnViewDto,
  model : @state.Model,
  emit : @cmd.Emit[@state.Msg],
) -> @html.Html {
  let has_verification = turn.verification is Some(_)
  let has_proposals = !turn.proposals.is_empty()
  guard has_verification || has_proposals else { return @html.nothing }
  let connected = model.connection is Connected
  let apply_busy = model.agents.apply_status is ApplyInFlight(..)
  let report_block : @html.Html = match turn.verification {
    None => @html.nothing
    Some(report) =>
      @html.div(
        class="mc-agent-verify-card",
        attrs=@html.Attrs::build().data_set("verification-card", turn.turn_id),
        [
          @html.div(class="mc-agent-verify-header", [
            @html.span(class="mc-agent-verify-title", [
              @assets.decorative_icon(Shield),
              @html.span("Verification"),
            ]),
            verification_status_badge(report.status),
          ]),
          match report.score_delta {
            Some(sd) => score_delta_view(sd)
            None => @html.nothing
          },
          @html.ul(
            class="mc-agent-check-list",
            report.checks
            .iter()
            .map(chk => {
              let (icon, status_text, status_cls) = match chk.status {
                Passed =>
                  (
                    @assets.decorative_icon(Check),
                    "Passed",
                    "mc-agent-check-status mc-agent-check-status-good",
                  )
                PassedWithWarnings =>
                  (
                    @assets.decorative_icon(Warning),
                    "Warning",
                    "mc-agent-check-status mc-agent-check-status-warn",
                  )
                Failed =>
                  (
                    @assets.decorative_icon(Warning),
                    "Failed",
                    "mc-agent-check-status mc-agent-check-status-bad",
                  )
              }
              @html.li(class="mc-agent-check-item", [
                icon,
                @html.span(class=status_cls, status_text),
                @html.span(
                  class="mc-agent-check-domain",
                  domain_label(chk.domain),
                ),
                @html.span(class="mc-agent-check-msg", chk.message),
              ])
            })
            .collect(),
          ),
        ],
      )
  }
  let proposals_block : @html.Html = if turn.proposals.is_empty() {
    @html.nothing
  } else {
    @html.div(
      class="mc-agent-proposals",
      turn.proposals
      .iter()
      .map(prop => {
        let is_eligible = prop.admission is Eligible
        let can_apply = is_eligible && connected && !apply_busy
        let apply_btn : @html.Html = if is_eligible &&
          !model.agents.read_only_session(session_id) {
          @rui.button(
            variant=Default,
            size=Sm,
            attrs=@ui.enabled_attrs(can_apply).data_set(
              "apply-proposal",
              prop.proposal_id,
            ),
            on_click=if can_apply {
              emit(
                @state.AgentProposalApplyRequested(
                  session_id~,
                  turn_id=turn.turn_id,
                  proposal_id=prop.proposal_id,
                  expected_fingerprint=prop.base_fingerprint,
                ),
              )
            } else {
              @cmd.none
            },
            [@assets.decorative_icon(Check), @html.span("Apply proposal")],
          )
        } else {
          @html.nothing
        }
        @html.div(
          class="mc-agent-proposal-card",
          attrs=@html.Attrs::build().data_set("proposal-id", prop.proposal_id),
          [
            @html.div(class="mc-agent-proposal-header", [
              @html.span(class="mc-agent-proposal-path", prop.target_path),
              admission_badge(prop.admission),
            ]),
            if !prop.summary.is_empty() {
              @html.p(class="mc-agent-proposal-summary", prop.summary)
            } else {
              @html.nothing
            },
            @html.pre(
              class="mc-agent-proposal-preview",
              @html.code(prop.proposed_content),
            ),
            @html.div(class="mc-agent-proposal-actions", apply_btn),
          ],
        )
      })
      .collect(),
    )
  }
  @html.div(class="mc-agent-turn-artifacts", [report_block, proposals_block])
}
