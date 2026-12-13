///|
/// Compact per-check status row in a `ResumeBrief`.
#derive(Eq, @debug.Debug)
pub struct BriefCheckStatus {
  priv check_name : CheckName
  priv required : Bool
  priv freshness : CheckFreshness
}

///|
/// Return the check name.
pub fn BriefCheckStatus::check_name(self : BriefCheckStatus) -> CheckName {
  self.check_name
}

///|
/// Return whether this check is in the required set.
pub fn BriefCheckStatus::is_required(self : BriefCheckStatus) -> Bool {
  self.required
}

///|
/// Return the evaluated freshness of this check.
pub fn BriefCheckStatus::freshness(self : BriefCheckStatus) -> CheckFreshness {
  self.freshness
}

///|
/// Compact handoff projection for a fresh agent context.
#derive(Eq, @debug.Debug)
pub struct ResumeBrief {
  priv state_label : String
  priv change_id : ChangeId?
  priv base_branch : BranchName?
  priv evaluated_at_ms : Int64
  priv reviews : ReadOnlyArray[RecordedReview]
  priv open_findings : ReadOnlyArray[TrackedFinding]
  priv active_situations : ReadOnlyArray[TrackedSituation]
  priv exceptions : ReadOnlyArray[EvaluatedException]
  priv checks : ReadOnlyArray[BriefCheckStatus]
  priv owner_attestations : ReadOnlyArray[String]
  priv readiness : LandingReadiness
}

///|
/// Return the lifecycle label (`Unopened`, `Open`, `Merged`, or `Abandoned`).
pub fn ResumeBrief::state_label(self : ResumeBrief) -> String {
  self.state_label
}

///|
/// Return the change identifier when opened.
pub fn ResumeBrief::change_id(self : ResumeBrief) -> ChangeId? {
  self.change_id
}

///|
/// Return the epoch millisecond timestamp used to evaluate this brief.
pub fn ResumeBrief::evaluated_at_ms(self : ResumeBrief) -> Int64 {
  self.evaluated_at_ms
}

///|
/// Return all tracked finding exceptions (active and historical) evaluated at
/// `evaluated_at_ms`.
pub fn ResumeBrief::exceptions(
  self : ResumeBrief,
) -> ReadOnlyArray[EvaluatedException] {
  self.exceptions
}

///|
/// Return the recorded reviews.
pub fn ResumeBrief::reviews(
  self : ResumeBrief,
) -> ReadOnlyArray[RecordedReview] {
  self.reviews
}

///|
/// Return the currently open findings.
pub fn ResumeBrief::open_findings(
  self : ResumeBrief,
) -> ReadOnlyArray[TrackedFinding] {
  self.open_findings
}

///|
/// Return active (open or escalated) situations.
pub fn ResumeBrief::active_situations(
  self : ResumeBrief,
) -> ReadOnlyArray[TrackedSituation] {
  self.active_situations
}

///|
/// Return the evaluated check statuses.
pub fn ResumeBrief::checks(
  self : ResumeBrief,
) -> ReadOnlyArray[BriefCheckStatus] {
  self.checks
}

///|
/// Return auditable owner override and waiver attestation lines.
pub fn ResumeBrief::owner_attestations(
  self : ResumeBrief,
) -> ReadOnlyArray[String] {
  self.owner_attestations
}

///|
/// Return the evaluated landing readiness.
pub fn ResumeBrief::readiness(self : ResumeBrief) -> LandingReadiness {
  self.readiness
}

///|
fn review_kind_label(kind : ReviewKind) -> String {
  match kind {
    Adversarial => "Adversarial"
    Code => "Code"
  }
}

///|
fn situation_kind_label(kind : SituationKind) -> String {
  match kind {
    Blocker => "Blocker"
    FlakyCheck => "FlakyCheck"
    EnvironmentFault => "EnvironmentFault"
    ExternalWait => "ExternalWait"
    ScopeConflict => "ScopeConflict"
  }
}

///|
fn required_evidence_label(
  req : RequiredEvidenceKind,
  expected_check : CheckName?,
) -> String {
  let base = match req {
    Structural => "Structural"
    Behavioral(require_reproduction=true) => "Behavioral(repro)"
    Behavioral(require_reproduction=false) => "Behavioral"
    Proof(obligation~) => "Proof(" + obligation.as_string() + ")"
  }
  match expected_check {
    Some(chk) => base + " on " + chk.as_string()
    None => base
  }
}

///|
fn freshness_label(f : CheckFreshness) -> String {
  match f {
    Missing => "MISSING"
    Failed(detail~, ..) => "FAILED(" + detail + ")"
    Unresolved(reason~, ..) => "UNRESOLVED(" + reason + ")"
    UnknownInputs(..) => "UNKNOWN_INPUTS"
    Stale(recorded_digest~, current_digest~, ..) =>
      "STALE(recorded=" +
      recorded_digest.as_string() +
      ", current=" +
      current_digest.as_string() +
      ")"
    Fresh(digest~, ..) => "FRESH(" + digest.as_string() + ")"
  }
}

///|
fn exception_status_label(status : ExceptionStatus) -> String {
  match status {
    Active => "ACTIVE"
    Expired(expired_at_ms~) => "EXPIRED(at=\{expired_at_ms})"
    InvalidatedByScopeChange(recorded_digest~, current_digest~) =>
      "INVALIDATED_SCOPE_CHANGED(recorded=" +
      recorded_digest.as_string() +
      ", current=" +
      current_digest.as_string() +
      ")"
    UnknownInputs(check_name~) =>
      "UNKNOWN_INPUTS(" + check_name.as_string() + ")"
    Revoked(by~, note~) =>
      "REVOKED(by=" + by.as_string() + ": " + note.as_string() + ")"
  }
}

///|
fn encode_exception_status(status : ExceptionStatus) -> @json.Json {
  match status {
    Active => @json.Json::string("Active")
    Expired(expired_at_ms~) =>
      json_tagged(
        "Expired",
        json_obj([
          ("expired_at_ms", @json.Json::number(expired_at_ms.to_double())),
        ]),
      )
    InvalidatedByScopeChange(recorded_digest~, current_digest~) =>
      json_tagged(
        "InvalidatedByScopeChange",
        json_obj([
          ("recorded_digest", @json.Json::string(recorded_digest.as_string())),
          ("current_digest", @json.Json::string(current_digest.as_string())),
        ]),
      )
    UnknownInputs(check_name~) =>
      json_tagged(
        "UnknownInputs",
        json_obj([("check_name", @json.Json::string(check_name.as_string()))]),
      )
    Revoked(by~, note~) =>
      json_tagged(
        "Revoked",
        json_obj([
          ("by", @json.Json::string(by.as_string())),
          ("note", @json.Json::string(note.as_string())),
        ]),
      )
  }
}

///|
fn block_reason_label(r : LandingBlockReason) -> String {
  match r {
    ChangeNotOpen => "change not open"
    OpenBlockerFinding(finding_id~, ..) =>
      "open blocker finding " + finding_id.as_string()
    StaleClosureEvidence(finding_id~, check_name~, ..) =>
      "stale closure evidence for " +
      finding_id.as_string() +
      " (" +
      check_name.as_string() +
      ")"
    OpenBlockerSituation(situation_id~, ..) =>
      "open blocker situation " + situation_id.as_string()
    EscalatedSituation(situation_id~, ..) =>
      "escalated situation " + situation_id.as_string()
    RequiredCheckNotFresh(check_name~, status~) =>
      "check " + check_name.as_string() + " is " + freshness_label(status)
    ExpiredException(exception_id~, finding_id~, expired_at_ms~) =>
      "expired exception " +
      exception_id.as_string() +
      " for " +
      finding_id.as_string() +
      " (expired_at_ms=" +
      expired_at_ms.to_string() +
      ")"
    InvalidatedException(exception_id~, finding_id~, status~) =>
      "invalidated exception " +
      exception_id.as_string() +
      " for " +
      finding_id.as_string() +
      " (" +
      exception_status_label(status) +
      ")"
    ExceptionInputsUnknown(exception_id~, finding_id~, check_name~) =>
      "exception " +
      exception_id.as_string() +
      " for " +
      finding_id.as_string() +
      " has unknown inputs for " +
      check_name.as_string()
  }
}

///|
/// Project a `ResumeBrief` from a folded `ChangeState` at `now_ms`.
pub fn project_resume_brief(
  state : ChangeState,
  current_inputs : CurrentInputs,
  extra_required_checks~ : RequiredCheckSet = RequiredCheckSet::empty(),
  now_ms~ : Int64 = 0L,
) -> ResumeBrief {
  let (label, active) = match state {
    Unopened =>
      return {
        state_label: "Unopened",
        change_id: None,
        base_branch: None,
        evaluated_at_ms: now_ms,
        reviews: [],
        open_findings: [],
        active_situations: [],
        exceptions: [],
        checks: [],
        owner_attestations: [],
        readiness: Blocked(reasons=[ChangeNotOpen]),
      }
    Open(a) => ("Open", a)
    Closed(a, Merged(..)) => ("Merged", a)
    Closed(a, Abandoned(..)) => ("Abandoned", a)
  }
  let open_findings : Array[TrackedFinding] = []
  for f in active.findings() {
    if f.status() is Open {
      open_findings.push(f)
    }
  }
  let evaluated_exceptions = evaluate_exceptions(state, current_inputs, now_ms~)
  let active_situations : Array[TrackedSituation] = []
  let attestations : Array[String] = []
  for auth in active.authorizations() {
    attestations.push(
      "review-override(" +
      review_kind_label(auth.kind()) +
      "/" +
      auth.scope_id().as_string() +
      ") by " +
      auth.authorized_by().as_string() +
      ": " +
      auth.reason().as_string(),
    )
  }
  for s in active.situations() {
    match s.status() {
      Open | Escalated(..) => active_situations.push(s)
      Resolved(resolution=WaivedByOwner(authorized_by~, reason~)) =>
        attestations.push(
          "blocker-waiver(" +
          s.situation_id().as_string() +
          ") by " +
          authorized_by.as_string() +
          ": " +
          reason.as_string(),
        )
      Resolved(_) => ()
    }
  }
  for ev_ex in evaluated_exceptions {
    let ex = ev_ex.exception()
    attestations.push(
      "finding-exception(" +
      ex.exception_id().as_string() +
      "/" +
      ex.finding_id().as_string() +
      ") by " +
      ex.authorized_by().as_string() +
      " [author=" +
      ex.author_actor().as_string() +
      ", " +
      exception_status_label(ev_ex.status()) +
      "]: " +
      ex.rationale().as_string(),
    )
  }
  let req_arr : Array[CheckName] = []
  for c in active.required_checks().checks() {
    req_arr.push(c)
  }
  for c in extra_required_checks.checks() {
    req_arr.push(c)
  }
  let req_set = RequiredCheckSet(ReadOnlyArray::from_array(req_arr))
  let all_names_arr : Array[CheckName] = req_set.checks().iter().collect()
  for ev in active.evidences() {
    all_names_arr.push(ev.check_name())
  }
  let all_names = RequiredCheckSet(ReadOnlyArray::from_array(all_names_arr))
  let check_rows : Array[BriefCheckStatus] = []
  for name in all_names.checks() {
    check_rows.push({
      check_name: name,
      required: req_set.contains(name),
      freshness: evaluate_check(state, name, current_inputs),
    })
  }
  {
    state_label: label,
    change_id: Some(active.change_id()),
    base_branch: Some(active.base_branch()),
    evaluated_at_ms: now_ms,
    reviews: active.reviews(),
    open_findings: ReadOnlyArray::from_array(open_findings),
    active_situations: ReadOnlyArray::from_array(active_situations),
    exceptions: evaluated_exceptions,
    checks: ReadOnlyArray::from_array(check_rows),
    owner_attestations: ReadOnlyArray::from_array(attestations),
    readiness: evaluate_readiness(
      state,
      current_inputs,
      extra_required_checks~,
      now_ms~,
    ),
  }
}

///|
/// Render this `ResumeBrief` as compact human- and agent-readable plain text.
pub fn ResumeBrief::to_text(self : ResumeBrief) -> String {
  let lines : Array[String] = []
  let header = match (self.change_id, self.base_branch) {
    (Some(cid), Some(base)) =>
      "Change: " +
      cid.as_string() +
      " [" +
      self.state_label +
      ", base=" +
      base.as_string() +
      "]"
    _ => "Change: <unopened>"
  }
  lines.push(header)
  lines.push("Evaluated at: " + self.evaluated_at_ms.to_string() + " ms")
  if self.reviews.length() == 0 {
    lines.push("Reviews: none")
  } else {
    let parts : Array[String] = []
    for r in self.reviews {
      parts.push(
        review_kind_label(r.kind()) +
        "(" +
        r.scope_id().as_string() +
        "@" +
        r.revision().as_string() +
        ")",
      )
    }
    lines.push("Reviews: " + parts.join(", "))
  }
  lines.push("Open findings: " + self.open_findings.length().to_string())
  for f in self.open_findings {
    let opened = f.opened()
    let sev = match opened.severity() {
      Blocker => "BLOCKER"
      Normal => "normal"
    }
    let req = required_evidence_label(
      opened.required_evidence(),
      opened.expected_check(),
    )
    lines.push(
      "  - " +
      opened.finding_id().as_string() +
      " [" +
      sev +
      ", " +
      req +
      "] " +
      opened.summary().as_string() +
      " | close: " +
      opened.closure_condition().as_string(),
    )
  }
  lines.push(
    "Active situations: " + self.active_situations.length().to_string(),
  )
  for s in self.active_situations {
    let status = match s.status() {
      Open => "OPEN"
      Escalated(reason=NonConvergingLoop(failures~, input_digest~)) =>
        "ESCALATED(NonConvergingLoop " +
        failures.to_string() +
        "x@" +
        input_digest.as_string() +
        ")"
      Escalated(reason=OwnerDecisionNeeded(..)) => "ESCALATED(OwnerDecision)"
      Escalated(reason=ExternalBlocked(..)) => "ESCALATED(ExternalBlocked)"
      Resolved(..) => "RESOLVED"
    }
    lines.push(
      "  - " +
      s.situation_id().as_string() +
      " [" +
      situation_kind_label(s.kind()) +
      "/" +
      status +
      "] " +
      s.summary().as_string(),
    )
  }
  lines.push("Checks:")
  for c in self.checks {
    let req = if c.required { "*" } else { "" }
    lines.push(
      "  - " +
      c.check_name.as_string() +
      req +
      ": " +
      freshness_label(c.freshness),
    )
  }
  if self.exceptions.length() > 0 {
    lines.push("Exceptions: " + self.exceptions.length().to_string())
    for ev_ex in self.exceptions {
      let ex = ev_ex.exception()
      let exp_part = match ex.expires_at_ms() {
        Some(ts) => ", expires=" + ts.to_string()
        None => ""
      }
      lines.push(
        "  - " +
        ex.exception_id().as_string() +
        " [finding=" +
        ex.finding_id().as_string() +
        ", " +
        exception_status_label(ev_ex.status()) +
        ", check=" +
        ex.check_name().as_string() +
        "@" +
        ex.input_digest().as_string() +
        exp_part +
        "] by " +
        ex.authorized_by().as_string() +
        " (author=" +
        ex.author_actor().as_string() +
        ", evidence=" +
        ex.evidence_ref().as_string() +
        "): " +
        ex.rationale().as_string(),
      )
    }
  }
  if self.owner_attestations.length() > 0 {
    lines.push("Owner attestations (trusted-writer):")
    for a in self.owner_attestations {
      lines.push("  - " + a)
    }
  }
  match self.readiness {
    Ready => lines.push("Landing gate: READY")
    Blocked(reasons~) => {
      let labels = reasons.iter().map(block_reason_label).collect()
      lines.push("Landing gate: BLOCKED (" + labels.join("; ") + ")")
    }
  }
  lines.join("\n")
}

///|
fn encode_check_freshness(f : CheckFreshness) -> @json.Json {
  match f {
    Missing => @json.Json::string("Missing")
    Failed(evidence_id~, detail~) =>
      json_tagged(
        "Failed",
        json_obj([
          ("evidence_id", @json.Json::string(evidence_id.as_string())),
          ("detail", @json.Json::string(detail)),
        ]),
      )
    Unresolved(evidence_id~, reason~) =>
      json_tagged(
        "Unresolved",
        json_obj([
          ("evidence_id", @json.Json::string(evidence_id.as_string())),
          ("reason", @json.Json::string(reason)),
        ]),
      )
    UnknownInputs(evidence_id~) =>
      json_tagged(
        "UnknownInputs",
        json_obj([("evidence_id", @json.Json::string(evidence_id.as_string()))]),
      )
    Stale(evidence_id~, recorded_digest~, current_digest~) =>
      json_tagged(
        "Stale",
        json_obj([
          ("evidence_id", @json.Json::string(evidence_id.as_string())),
          ("recorded_digest", @json.Json::string(recorded_digest.as_string())),
          ("current_digest", @json.Json::string(current_digest.as_string())),
        ]),
      )
    Fresh(evidence_id~, digest~) =>
      json_tagged(
        "Fresh",
        json_obj([
          ("evidence_id", @json.Json::string(evidence_id.as_string())),
          ("digest", @json.Json::string(digest.as_string())),
        ]),
      )
  }
}

///|
/// Render this `ResumeBrief` as a single JSON object.
pub fn ResumeBrief::to_json(self : ResumeBrief) -> @json.Json {
  let reviews_json = self.reviews
    .iter()
    .map(r => {
      json_obj([
        ("review_id", @json.Json::string(r.review_id().as_string())),
        ("kind", encode_review_kind(r.kind())),
        ("scope_id", @json.Json::string(r.scope_id().as_string())),
        ("revision", @json.Json::string(r.revision().as_string())),
        ("reviewer", @json.Json::string(r.reviewer().as_string())),
      ])
    })
    .collect()
  let findings_json = self.open_findings
    .iter()
    .map(f => encode_finding_opened(f.opened()))
    .collect()
  let situations_json = self.active_situations
    .iter()
    .map(s => {
      let status_json = match s.status() {
        Open => @json.Json::string("Open")
        Escalated(reason~) =>
          json_tagged("Escalated", encode_escalation_reason(reason))
        Resolved(resolution~) =>
          json_tagged("Resolved", encode_situation_resolution(resolution))
      }
      json_obj([
        ("situation_id", @json.Json::string(s.situation_id().as_string())),
        ("kind", encode_situation_kind(s.kind())),
        ("summary", @json.Json::string(s.summary().as_string())),
        ("status", status_json),
      ])
    })
    .collect()
  let exceptions_json = self.exceptions
    .iter()
    .map(ev_ex => {
      let ex = ev_ex.exception()
      json_obj([
        ("exception_id", @json.Json::string(ex.exception_id().as_string())),
        ("finding_id", @json.Json::string(ex.finding_id().as_string())),
        ("scope", @json.Json::string(ex.scope().as_string())),
        ("rationale", @json.Json::string(ex.rationale().as_string())),
        ("evidence_ref", @json.Json::string(ex.evidence_ref().as_string())),
        ("authorized_by", @json.Json::string(ex.authorized_by().as_string())),
        ("author_actor", @json.Json::string(ex.author_actor().as_string())),
        ("check_name", @json.Json::string(ex.check_name().as_string())),
        ("input_digest", @json.Json::string(ex.input_digest().as_string())),
        ("recorded_at_ms", @json.Json::number(ex.recorded_at_ms().to_double())),
        ("expires_at_ms", json_opt_int64(ex.expires_at_ms())),
        ("status", encode_exception_status(ev_ex.status())),
      ])
    })
    .collect()
  let checks_json = self.checks
    .iter()
    .map(c => {
      json_obj([
        ("check_name", @json.Json::string(c.check_name.as_string())),
        ("required", @json.Json::boolean(c.required)),
        ("freshness", encode_check_freshness(c.freshness)),
      ])
    })
    .collect()
  let attestations_json = self.owner_attestations
    .iter()
    .map(a => @json.Json::string(a))
    .collect()
  let readiness_json = match self.readiness {
    Ready => @json.Json::string("Ready")
    Blocked(reasons~) =>
      json_tagged(
        "Blocked",
        @json.Json::array(
          reasons
          .iter()
          .map(r => @json.Json::string(block_reason_label(r)))
          .collect(),
        ),
      )
  }
  json_obj([
    ("state", @json.Json::string(self.state_label)),
    ("change_id", json_opt_string(self.change_id.map(c => c.as_string()))),
    ("base_branch", json_opt_string(self.base_branch.map(b => b.as_string()))),
    ("evaluated_at_ms", @json.Json::number(self.evaluated_at_ms.to_double())),
    ("reviews", @json.Json::array(reviews_json)),
    ("open_findings", @json.Json::array(findings_json)),
    ("active_situations", @json.Json::array(situations_json)),
    ("exceptions", @json.Json::array(exceptions_json)),
    ("checks", @json.Json::array(checks_json)),
    ("owner_attestations", @json.Json::array(attestations_json)),
    ("readiness", readiness_json),
  ])
}

///|
/// Compact Markdown summary for pull request descriptions and change archives.
#derive(Eq, @debug.Debug)
pub struct PrSummary {
  priv markdown : String
}

///|
/// Return the rendered Markdown text.
pub fn PrSummary::to_markdown(self : PrSummary) -> String {
  self.markdown
}

///|
/// Project a `PrSummary` from a folded `ChangeState` at `now_ms`.
pub fn project_pr_summary(
  state : ChangeState,
  current_inputs : CurrentInputs,
  extra_required_checks~ : RequiredCheckSet = RequiredCheckSet::empty(),
  now_ms~ : Int64 = 0L,
) -> PrSummary {
  let brief = project_resume_brief(
    state,
    current_inputs,
    extra_required_checks~,
    now_ms~,
  )
  let lines : Array[String] = []
  let title = match brief.change_id {
    Some(cid) => "## Verification Summary: `" + cid.as_string() + "`"
    None => "## Verification Summary: Unopened"
  }
  lines.push(title)
  lines.push("")
  lines.push(
    "- **Evaluated at:** `" + brief.evaluated_at_ms.to_string() + "` ms",
  )
  let gate_line = match brief.readiness {
    Ready => "- **Landing readiness:** Ready"
    Blocked(reasons~) => {
      let labels = reasons.iter().map(block_reason_label).collect()
      "- **Landing readiness:** Blocked (" + labels.join("; ") + ")"
    }
  }
  lines.push(gate_line)
  match state {
    Open(active) | Closed(active, _) => {
      lines.push(
        "- **Reviews completed:** " + active.reviews().length().to_string(),
      )
      for r in active.reviews() {
        lines.push(
          "  - `" +
          review_kind_label(r.kind()) +
          "` scope `" +
          r.scope_id().as_string() +
          "` at `" +
          r.revision().as_string() +
          "` by `" +
          r.reviewer().as_string() +
          "`",
        )
      }
      lines.push(
        "- **Findings:** " +
        active.findings().length().to_string() +
        " total (" +
        brief.open_findings.length().to_string() +
        " open)",
      )
      for f in active.findings() {
        let status_txt = match f.status() {
          Open => "OPEN"
          Closed(evidence_id~, ..) =>
            "closed by `" + evidence_id.as_string() + "`"
        }
        lines.push(
          "  - `" +
          f.opened().finding_id().as_string() +
          "`: " +
          f.opened().summary().as_string() +
          " (" +
          status_txt +
          ")",
        )
      }
      lines.push(
        "- **Situations:** " +
        active.situations().length().to_string() +
        " total (" +
        brief.active_situations.length().to_string() +
        " active)",
      )
      for s in active.situations() {
        let status_txt = match s.status() {
          Open => "open"
          Escalated(reason=NonConvergingLoop(failures~, ..)) =>
            "escalated: NonConvergingLoop (" + failures.to_string() + "x)"
          Escalated(reason=OwnerDecisionNeeded(..)) =>
            "escalated: OwnerDecisionNeeded"
          Escalated(reason=ExternalBlocked(..)) => "escalated: ExternalBlocked"
          Resolved(resolution=ClosedByEvidence(evidence_id~)) =>
            "resolved by `" + evidence_id.as_string() + "`"
          Resolved(resolution=Mitigated(note~)) =>
            "mitigated: " + note.as_string()
          Resolved(resolution=WaivedByOwner(authorized_by~, reason~)) =>
            "waived by `" +
            authorized_by.as_string() +
            "` (trusted-writer attestation): " +
            reason.as_string()
        }
        lines.push(
          "  - `" +
          s.situation_id().as_string() +
          "` [" +
          situation_kind_label(s.kind()) +
          "]: " +
          s.summary().as_string() +
          " (" +
          status_txt +
          ")",
        )
      }
    }
    Unopened => ()
  }
  if brief.exceptions.length() > 0 {
    lines.push(
      "- **Finding exceptions:** " + brief.exceptions.length().to_string(),
    )
    for ev_ex in brief.exceptions {
      let ex = ev_ex.exception()
      let exp_txt = match ex.expires_at_ms() {
        Some(ts) => ", expires `" + ts.to_string() + "`"
        None => ""
      }
      lines.push(
        "  - `" +
        ex.exception_id().as_string() +
        "` for `" +
        ex.finding_id().as_string() +
        "` [" +
        exception_status_label(ev_ex.status()) +
        "]: scope `" +
        ex.scope().as_string() +
        "`, check `" +
        ex.check_name().as_string() +
        "@" +
        ex.input_digest().as_string() +
        "`" +
        exp_txt +
        ", approved by `" +
        ex.authorized_by().as_string() +
        "` (author `" +
        ex.author_actor().as_string() +
        "`, evidence `" +
        ex.evidence_ref().as_string() +
        "`): " +
        ex.rationale().as_string(),
      )
    }
  }
  if brief.owner_attestations.length() > 0 {
    lines.push("- **Owner attestations (trusted-writer, non-cryptographic):**")
    for a in brief.owner_attestations {
      lines.push("  - " + a)
    }
  }
  lines.push("- **Checks:**")
  for c in brief.checks {
    let req_tag = if c.required { " (required)" } else { "" }
    lines.push(
      "  - `" +
      c.check_name.as_string() +
      "`" +
      req_tag +
      ": " +
      freshness_label(c.freshness),
    )
  }
  { markdown: lines.join("\n"), }
}

///|
/// Stream-faithful aggregate health metrics folded strictly from stored events.
#derive(Eq, @debug.Debug)
pub struct FactoryHealth {
  priv total_changes : Int32
  priv open_changes : Int32
  priv merged_changes : Int32
  priv abandoned_changes : Int32
  priv adversarial_reviews : Int32
  priv code_reviews : Int32
  priv findings_from_adversarial : Int32
  priv findings_from_code : Int32
  priv blocker_findings : Int32
  priv normal_findings : Int32
  priv open_findings : Int32
  priv closed_findings : Int32
  priv situations_blocker : Int32
  priv situations_flaky_check : Int32
  priv situations_environment_fault : Int32
  priv situations_external_wait : Int32
  priv situations_scope_conflict : Int32
  priv non_converging_loop_escalations : Int32
  priv review_authorizations : Int32
  priv owner_waivers : Int32
  priv exceptions_recorded : Int32
  priv exceptions_invalidated : Int32
  priv recorded_events : Int32
}

///|
/// Return zero-initialized `FactoryHealth`.
pub fn FactoryHealth::empty() -> FactoryHealth {
  {
    total_changes: 0,
    open_changes: 0,
    merged_changes: 0,
    abandoned_changes: 0,
    adversarial_reviews: 0,
    code_reviews: 0,
    findings_from_adversarial: 0,
    findings_from_code: 0,
    blocker_findings: 0,
    normal_findings: 0,
    open_findings: 0,
    closed_findings: 0,
    situations_blocker: 0,
    situations_flaky_check: 0,
    situations_environment_fault: 0,
    situations_external_wait: 0,
    situations_scope_conflict: 0,
    non_converging_loop_escalations: 0,
    review_authorizations: 0,
    owner_waivers: 0,
    exceptions_recorded: 0,
    exceptions_invalidated: 0,
    recorded_events: 0,
  }
}

///|
/// Return the total count of opened changes across folded streams.
pub fn FactoryHealth::total_changes(self : FactoryHealth) -> Int32 {
  self.total_changes
}

///|
/// Return the count of currently open changes across folded streams.
pub fn FactoryHealth::open_changes(self : FactoryHealth) -> Int32 {
  self.open_changes
}

///|
/// Return the count of merged changes across folded streams.
pub fn FactoryHealth::merged_changes(self : FactoryHealth) -> Int32 {
  self.merged_changes
}

///|
/// Return the count of abandoned changes across folded streams.
pub fn FactoryHealth::abandoned_changes(self : FactoryHealth) -> Int32 {
  self.abandoned_changes
}

///|
/// Return the count of recorded adversarial reviews.
pub fn FactoryHealth::adversarial_reviews(self : FactoryHealth) -> Int32 {
  self.adversarial_reviews
}

///|
/// Return the count of recorded code reviews.
pub fn FactoryHealth::code_reviews(self : FactoryHealth) -> Int32 {
  self.code_reviews
}

///|
/// Return the count of findings opened by adversarial reviews.
pub fn FactoryHealth::findings_from_adversarial(self : FactoryHealth) -> Int32 {
  self.findings_from_adversarial
}

///|
/// Return the count of findings opened by code reviews.
pub fn FactoryHealth::findings_from_code(self : FactoryHealth) -> Int32 {
  self.findings_from_code
}

///|
/// Return the count of `Blocker` findings opened across folded streams.
pub fn FactoryHealth::blocker_findings(self : FactoryHealth) -> Int32 {
  self.blocker_findings
}

///|
/// Return the count of `Normal` findings opened across folded streams.
pub fn FactoryHealth::normal_findings(self : FactoryHealth) -> Int32 {
  self.normal_findings
}

///|
/// Return the count of findings currently open across folded streams.
pub fn FactoryHealth::open_findings(self : FactoryHealth) -> Int32 {
  self.open_findings
}

///|
/// Return the count of findings closed across folded streams.
pub fn FactoryHealth::closed_findings(self : FactoryHealth) -> Int32 {
  self.closed_findings
}

///|
/// Return the count of `Blocker` situations opened across folded streams.
pub fn FactoryHealth::situations_blocker(self : FactoryHealth) -> Int32 {
  self.situations_blocker
}

///|
/// Return the count of `FlakyCheck` situations opened across folded streams.
pub fn FactoryHealth::situations_flaky_check(self : FactoryHealth) -> Int32 {
  self.situations_flaky_check
}

///|
/// Return the count of `EnvironmentFault` situations opened across folded streams.
pub fn FactoryHealth::situations_environment_fault(
  self : FactoryHealth,
) -> Int32 {
  self.situations_environment_fault
}

///|
/// Return the count of `ExternalWait` situations opened across folded streams.
pub fn FactoryHealth::situations_external_wait(self : FactoryHealth) -> Int32 {
  self.situations_external_wait
}

///|
/// Return the count of `ScopeConflict` situations opened across folded streams.
pub fn FactoryHealth::situations_scope_conflict(self : FactoryHealth) -> Int32 {
  self.situations_scope_conflict
}

///|
/// Return the count of `NonConvergingLoop` escalations across folded streams.
pub fn FactoryHealth::non_converging_loop_escalations(
  self : FactoryHealth,
) -> Int32 {
  self.non_converging_loop_escalations
}

///|
/// Return the count of owner-attested additional review authorizations.
pub fn FactoryHealth::review_authorizations(self : FactoryHealth) -> Int32 {
  self.review_authorizations
}

///|
/// Return the count of owner-attested blocker waivers.
pub fn FactoryHealth::owner_waivers(self : FactoryHealth) -> Int32 {
  self.owner_waivers
}

///|
/// Return the count of recorded finding exceptions across folded streams.
pub fn FactoryHealth::exceptions_recorded(self : FactoryHealth) -> Int32 {
  self.exceptions_recorded
}

///|
/// Return the count of explicitly invalidated finding exceptions across folded streams.
pub fn FactoryHealth::exceptions_invalidated(self : FactoryHealth) -> Int32 {
  self.exceptions_invalidated
}

///|
/// Return the total count of persisted events folded into this health summary.
pub fn FactoryHealth::recorded_events(self : FactoryHealth) -> Int32 {
  self.recorded_events
}

///|
fn evolve_factory_health(
  health : FactoryHealth,
  event : FactoryEvent,
) -> FactoryHealth {
  let base = { ..health, recorded_events: health.recorded_events + 1, }
  match event {
    ChangeOpened(..) =>
      {
        ..base,
        total_changes: base.total_changes + 1,
        open_changes: base.open_changes + 1,
      }
    ChangeClosed(outcome=Merged(..)) =>
      {
        ..base,
        open_changes: base.open_changes - 1,
        merged_changes: base.merged_changes + 1,
      }
    ChangeClosed(outcome=Abandoned(..)) =>
      {
        ..base,
        open_changes: base.open_changes - 1,
        abandoned_changes: base.abandoned_changes + 1,
      }
    ReviewRecorded(kind~, findings~, ..) => {
      let mut adv_f = base.findings_from_adversarial
      let mut code_f = base.findings_from_code
      let mut blk_f = base.blocker_findings
      let mut norm_f = base.normal_findings
      let mut open_f = base.open_findings
      for f in findings {
        match kind {
          Adversarial => adv_f += 1
          Code => code_f += 1
        }
        match f.severity() {
          Blocker => blk_f += 1
          Normal => norm_f += 1
        }
        open_f += 1
      }
      match kind {
        Adversarial =>
          {
            ..base,
            adversarial_reviews: base.adversarial_reviews + 1,
            findings_from_adversarial: adv_f,
            findings_from_code: code_f,
            blocker_findings: blk_f,
            normal_findings: norm_f,
            open_findings: open_f,
          }
        Code =>
          {
            ..base,
            code_reviews: base.code_reviews + 1,
            findings_from_adversarial: adv_f,
            findings_from_code: code_f,
            blocker_findings: blk_f,
            normal_findings: norm_f,
            open_findings: open_f,
          }
      }
    }
    AdditionalReviewAuthorized(..) =>
      { ..base, review_authorizations: base.review_authorizations + 1, }
    FindingClosed(..) =>
      {
        ..base,
        open_findings: base.open_findings - 1,
        closed_findings: base.closed_findings + 1,
      }
    EvidenceRecorded(..) => base
    SituationOpened(kind~, ..) =>
      match kind {
        Blocker => { ..base, situations_blocker: base.situations_blocker + 1, }
        FlakyCheck =>
          { ..base, situations_flaky_check: base.situations_flaky_check + 1, }
        EnvironmentFault =>
          {
            ..base,
            situations_environment_fault: base.situations_environment_fault + 1,
          }
        ExternalWait =>
          {
            ..base,
            situations_external_wait: base.situations_external_wait + 1,
          }
        ScopeConflict =>
          {
            ..base,
            situations_scope_conflict: base.situations_scope_conflict + 1,
          }
      }
    AttemptRecorded(..) => base
    SituationEscalated(reason=NonConvergingLoop(..), ..) =>
      {
        ..base,
        non_converging_loop_escalations: base.non_converging_loop_escalations +
        1,
      }
    SituationEscalated(..) => base
    SituationResolved(resolution=WaivedByOwner(..), ..) =>
      { ..base, owner_waivers: base.owner_waivers + 1, }
    SituationResolved(..) => base
    ExceptionRecorded(..) =>
      { ..base, exceptions_recorded: base.exceptions_recorded + 1, }
    ExceptionInvalidated(..) =>
      { ..base, exceptions_invalidated: base.exceptions_invalidated + 1, }
  }
}

///|
/// Construct the pure `@eventing.View` folding `ChangeState`.
pub fn change_state_view() -> @eventing.View[ChangeState, FactoryEvent] {
  @eventing.View(initial=Unopened, evolve=evolve_state)
}

///|
/// Construct the pure `@eventing.View` folding stream-faithful `FactoryHealth`.
pub fn factory_health_view() -> @eventing.View[FactoryHealth, FactoryEvent] {
  @eventing.View(initial=FactoryHealth::empty(), evolve=evolve_factory_health)
}

///|
/// Fold `FactoryHealth` across multiple change event streams without mutating
/// any stream.
pub fn fold_factory_health(
  streams : ReadOnlyArray[ReadOnlyArray[FactoryEvent]],
) -> FactoryHealth {
  let view = factory_health_view()
  let mut acc = view.initial()
  for stream in streams {
    acc = view.fold_from(acc, stream)
  }
  acc
}

///|
/// Render `FactoryHealth` as a single JSON object.
pub fn FactoryHealth::to_json(self : FactoryHealth) -> @json.Json {
  json_obj([
    ("total_changes", @json.Json::number(self.total_changes.to_double())),
    ("open_changes", @json.Json::number(self.open_changes.to_double())),
    ("merged_changes", @json.Json::number(self.merged_changes.to_double())),
    (
      "abandoned_changes",
      @json.Json::number(self.abandoned_changes.to_double()),
    ),
    (
      "adversarial_reviews",
      @json.Json::number(self.adversarial_reviews.to_double()),
    ),
    ("code_reviews", @json.Json::number(self.code_reviews.to_double())),
    (
      "findings_from_adversarial",
      @json.Json::number(self.findings_from_adversarial.to_double()),
    ),
    (
      "findings_from_code",
      @json.Json::number(self.findings_from_code.to_double()),
    ),
    ("blocker_findings", @json.Json::number(self.blocker_findings.to_double())),
    ("normal_findings", @json.Json::number(self.normal_findings.to_double())),
    ("open_findings", @json.Json::number(self.open_findings.to_double())),
    ("closed_findings", @json.Json::number(self.closed_findings.to_double())),
    (
      "situations_blocker",
      @json.Json::number(self.situations_blocker.to_double()),
    ),
    (
      "situations_flaky_check",
      @json.Json::number(self.situations_flaky_check.to_double()),
    ),
    (
      "situations_environment_fault",
      @json.Json::number(self.situations_environment_fault.to_double()),
    ),
    (
      "situations_external_wait",
      @json.Json::number(self.situations_external_wait.to_double()),
    ),
    (
      "situations_scope_conflict",
      @json.Json::number(self.situations_scope_conflict.to_double()),
    ),
    (
      "non_converging_loop_escalations",
      @json.Json::number(self.non_converging_loop_escalations.to_double()),
    ),
    (
      "review_authorizations",
      @json.Json::number(self.review_authorizations.to_double()),
    ),
    ("owner_waivers", @json.Json::number(self.owner_waivers.to_double())),
    (
      "exceptions_recorded",
      @json.Json::number(self.exceptions_recorded.to_double()),
    ),
    (
      "exceptions_invalidated",
      @json.Json::number(self.exceptions_invalidated.to_double()),
    ),
    ("recorded_events", @json.Json::number(self.recorded_events.to_double())),
  ])
}
